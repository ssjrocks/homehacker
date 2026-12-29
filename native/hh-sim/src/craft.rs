//! What the player builds from parts and drives or flies: one stiff body with wheels, propellers
//! and wings on it. It moves a millisecond at a time, in step with the chip that steers it, so a
//! control loop on that chip feels no more delay than a real one.
//! Axes as in Godot: x to the right, y up, -z ahead.

use crate::devices::Env;
use crate::rocket::{Quat, V3, add, cross, dot, len, mul, sub};
use crate::snap::Cut;
use crate::strain::{JointDef, Loads, Strain};
use serde::Deserialize;
use std::collections::{HashMap, VecDeque};
use std::sync::atomic::{AtomicU64, Ordering};

#[path = "clash.rs"]
pub mod clash;
#[path = "meet.rs"]
pub mod meet;
#[path = "marbles.rs"]
pub mod marbles;
use clash::Lever;

pub const DT: f64 = 1e-3;
const G: f64 = 9.81;
const AIR: f64 = 1.2;
/// Rounds the contacts are worked through each step.
const ROUNDS: usize = 10;
/// Milliseconds of its way that are remembered, to draw it evenly.
const TRACK: usize = 400;

type M3 = [V3; 3];

fn apply(m: &M3, v: V3) -> V3 {
    [dot(m[0], v), dot(m[1], v), dot(m[2], v)]
}

fn inverse(m: &M3) -> M3 {
    let [a, b, c] = *m;
    let (x, y, z) = (cross(b, c), cross(c, a), cross(a, b));
    let k = 1.0 / dot(a, x);
    // The rows of the inverse are the columns of what the cross products give.
    [[x[0] * k, y[0] * k, z[0] * k], [x[1] * k, y[1] * k, z[1] * k], [x[2] * k, y[2] * k, z[2] * k]]
}

fn unit(v: V3) -> V3 {
    mul(v, 1.0 / len(v).max(1e-12))
}

/// Any direction at right angles to this one.
fn across(v: V3) -> V3 {
    unit(cross(v, if v[0].abs() < 0.7 { [1.0, 0.0, 0.0] } else { [0.0, 0.0, 1.0] }))
}

/// Turns `v` round a unit axis.
fn swing(v: V3, axis: V3, angle: f64) -> V3 {
    let (s, c) = angle.sin_cos();
    add(add(mul(v, c), mul(cross(axis, v), s)), mul(axis, dot(axis, v) * (1.0 - c)))
}

// ---- what it is made of, in its own axes

#[derive(Deserialize, Clone, Debug, Default)]
#[serde(default)]
pub struct CraftDef {
    pub pieces: Vec<PieceDef>,
    pub joints: Vec<JointDef>,
    pub balls: Vec<BallDef>,
    pub shafts: Vec<ShaftDef>,
    pub wheels: Vec<WheelDef>,
    pub props: Vec<PropDef>,
    pub wings: Vec<WingDef>,
    pub blades: Vec<BladeDef>,
    pub arms: Vec<ArmDef>,
    pub board: Option<SeatDef>,
    /// Square metres of drag seen from the side, from above and from the front.
    pub drag: V3,
    /// What is printed on it, and so neither round nor strong for certain.
    #[serde(flatten)]
    pub made: MadeDef,
    /// What marbles roll on, and what looks at them.
    pub run: marbles::RunDef,
}

#[derive(Deserialize, Clone, Debug)]
pub struct PieceDef {
    pub mass: f64,
    /// Its middle.
    pub at: V3,
    /// The box it roughly fills, and how that is turned.
    pub size: V3,
    #[serde(default = "straight")]
    pub turn: [f64; 4],
    /// The arm it goes along with.
    #[serde(default)]
    pub arm: Option<usize>,
    /// Whether other craft bump into this box. What has a shape of its own (wheels, blades) doesn't.
    #[serde(default = "yes")]
    pub solid: bool,
    /// 1 for wood and plastic, less for what things slide off.
    #[serde(default = "one")]
    pub grip: f64,
    /// The boxes that others bump into, turned like the piece, when it doesn't fill its own: the middle and the size of each.
    #[serde(default)]
    pub blocks: Vec<(V3, V3)>,
}

impl Default for PieceDef {
    fn default() -> Self {
        Self { mass: 0.0, at: [0.0; 3], size: [0.0; 3], turn: straight(), arm: None, solid: true, grip: 1.0, blocks: Vec::new() }
    }
}

fn yes() -> bool {
    true
}

fn straight() -> [f64; 4] {
    [0.0, 0.0, 0.0, 1.0]
}

/// A round spot that can touch things.
#[derive(Deserialize, Clone, Debug)]
pub struct BallDef {
    pub piece: usize,
    pub at: V3,
    pub r: f64,
    /// 1 for wood and plastic, less for what is meant to slide.
    #[serde(default = "one")]
    pub grip: f64,
    #[serde(default)]
    pub arm: Option<usize>,
}

fn one() -> f64 {
    1.0
}

fn upright() -> f64 {
    90.0
}

/// Something that turns, on a motor or freely.
#[derive(Deserialize, Clone, Debug)]
pub struct ShaftDef {
    /// The piece that holds it.
    pub piece: usize,
    /// The motor on the board that turns it.
    #[serde(default)]
    pub part: Option<u32>,
    /// Out of the motor. Seen from there, a positive speed goes round to the left.
    pub axis: V3,
    /// What is on it resists being turned, kg m^2.
    pub inertia: f64,
    /// Newton metres that hold it back when nothing drives it.
    #[serde(default)]
    pub drag: f64,
    #[serde(default)]
    pub arm: Option<usize>,
}

/// How a tyre holds on each kind of ground, in the order of `Ground`.
#[derive(Deserialize, Clone, Debug)]
pub struct TyreDef {
    pub grip: [f64; 5],
    /// Share of the weight on it that it takes to keep it rolling.
    pub roll: [f64; 5],
    /// How quickly it answers to the wheel, for each radian it is turned out of its way.
    pub bite: f64,
    /// Swings a second of the car's weight on it: soft tyres have few.
    pub spring: f64,
}

#[derive(Deserialize, Clone, Debug)]
pub struct WheelDef {
    pub shaft: usize,
    pub piece: usize,
    pub at: V3,
    pub r: f64,
    /// Half its width.
    pub w: f64,
    pub tyre: TyreDef,
}

#[derive(Deserialize, Clone, Debug)]
pub struct PropDef {
    pub shaft: usize,
    pub piece: usize,
    pub at: V3,
    /// Diameter and pitch in metres.
    pub d: f64,
    pub pitch: f64,
    /// 1 when it pushes air down turning to the left as seen from above, as most do; -1 for its mirror image.
    pub hand: f64,
}

/// A flat surface that air pushes on: a wing's half, a tail, a fin.
#[derive(Deserialize, Clone, Debug)]
pub struct WingDef {
    pub piece: usize,
    /// The middle of its front edge's quarter, where the push acts.
    pub at: V3,
    /// From one tip to the other, and to its front edge. Both unit vectors.
    pub span: V3,
    pub ahead: V3,
    /// Metres from tip to tip and from front to back.
    pub b: f64,
    pub c: f64,
    /// Span over depth of the whole wing, which says how much air slips round its ends.
    pub aspect: f64,
    /// Lift it has when it meets the air straight on, in radians it would have to be tilted for that.
    #[serde(default)]
    pub camber: f64,
    /// The flap at its back edge: which arm moves it, and its share of the depth.
    #[serde(default)]
    pub flap: Option<usize>,
    #[serde(default)]
    pub share: f64,
    /// -1 for the one of two flaps that goes up when the other goes down.
    #[serde(default = "one")]
    pub way: f64,
    #[serde(default)]
    pub arm: Option<usize>,
}

/// A weapon on a shaft: a bar, a disc with teeth, a hammer.
#[derive(Deserialize, Clone, Debug)]
pub struct BladeDef {
    pub shaft: usize,
    pub piece: usize,
    /// Its middle, on the shaft.
    pub at: V3,
    /// What it is made of, as it stands when the shaft hasn't turned: places are seen from its middle.
    pub boxes: Vec<BoxDef>,
    /// How far it reaches from the shaft, and half of how thick it is.
    pub r: f64,
    pub wide: f64,
    /// Friction where a tooth digs in.
    #[serde(default = "half")]
    pub bite: f64,
    /// Kilograms that sit to one side of the shaft, and where.
    #[serde(default)]
    pub heavy: f64,
    #[serde(default)]
    pub off: V3,
    /// Radians it can turn, from here to there.
    #[serde(default)]
    pub stops: Option<[f64; 2]>,
    /// Newton metres that the air takes from it at one radian a second. It grows with the square of the speed.
    #[serde(default)]
    pub drag: f64,
}

#[derive(Deserialize, Clone, Debug)]
pub struct BoxDef {
    pub at: V3,
    pub size: V3,
    #[serde(default = "straight")]
    pub turn: [f64; 4],
}

fn half() -> f64 {
    0.5
}

fn tiny() -> f64 {
    2e-5
}

fn brisk() -> f64 {
    14.0
}

/// Something a servo turns: what sits on it goes along.
#[derive(Deserialize, Clone, Debug)]
pub struct ArmDef {
    pub part: u32,
    pub pivot: V3,
    pub axis: V3,
    /// Turns of the arm for each of the servo.
    #[serde(default = "one")]
    pub ratio: f64,
    /// Degrees that the servo stands at when the arm is straight.
    #[serde(default = "upright")]
    pub centre: f64,
    /// The arm this one sits on.
    #[serde(default)]
    pub arm: Option<usize>,
    /// Newton metres that it pushes with at most. Without it nothing can hold it back.
    #[serde(default)]
    pub strength: Option<f64>,
    /// What rides on it resists being turned, kg m^2.
    #[serde(default = "tiny")]
    pub inertia: f64,
    /// Radians a second it can catch up with.
    #[serde(default = "brisk")]
    pub quick: f64,
    /// The piece that it turns in.
    #[serde(default)]
    pub piece: Option<usize>,
}

impl Default for ArmDef {
    fn default() -> Self {
        let (axis, centre) = ([0.0, 1.0, 0.0], upright());
        Self { part: 0, pivot: [0.0; 3], axis, ratio: 1.0, centre, arm: None, strength: None, inertia: tiny(), quick: brisk(), piece: None }
    }
}

/// Where the circuit board sits and how it is turned: that is what its sensors feel.
#[derive(Deserialize, Clone, Copy, Debug)]
pub struct SeatDef {
    pub at: V3,
    pub turn: [f64; 4],
}

/// Printed wheels, propellers and brackets, on top of what the other lists say about them.
#[derive(Deserialize, Clone, Debug, Default)]
#[serde(default)]
pub struct MadeDef {
    pub rims: Vec<RimDef>,
    pub airs: Vec<AirDef>,
    pub heavy: Vec<HeavyDef>,
    pub cuts: Vec<Cut>,
}

/// A wheel that may not be round.
#[derive(Deserialize, Clone, Debug)]
pub struct RimDef {
    pub wheel: usize,
    /// How far flat ground is from the axle, for angles that go from `up` towards `ahead`, evenly round.
    pub shape: Vec<f64>,
    pub up: V3,
    pub ahead: V3,
}

/// How a propeller compares with a bought one of its size, and what it takes, see `blade::Blade`.
#[derive(Deserialize, Clone, Debug)]
pub struct AirDef {
    pub prop: usize,
    pub lift: f64,
    pub brake: f64,
    pub burst: f64,
    pub soft: f64,
}

/// Something on a shaft whose weight isn't in the middle: kilograms times metres, as it stands at the start.
#[derive(Deserialize, Clone, Debug)]
pub struct HeavyDef {
    pub shaft: usize,
    pub piece: usize,
    pub at: V3,
    pub off: V3,
}

// ---- what is around it

/// Kinds of ground, in the order of a tyre's numbers.
#[derive(Clone, Copy, Debug, PartialEq, Default)]
pub enum Ground {
    #[default]
    Hard,
    Grass,
    Gravel,
    Wood,
    Slick,
}

impl Ground {
    pub fn from(n: usize) -> Self {
        [Self::Hard, Self::Grass, Self::Gravel, Self::Wood, Self::Slick][n.min(4)]
    }

    /// Friction against wood and plastic.
    fn grip(self) -> f64 {
        [0.55, 0.5, 0.5, 0.4, 0.08][self as usize]
    }

    /// How hard it is, as a share of concrete.
    fn hard(self) -> f64 {
        [1.0, 0.5, 0.8, 1.0, 1.0][self as usize]
    }

    /// Height of its bumps in metres, and how far apart they are.
    fn rough(self) -> (f64, f64) {
        [(0.0002, 0.05), (0.0045, 0.16), (0.004, 0.045), (0.0, 1.0), (0.0, 1.0)][self as usize]
    }
}

#[derive(Clone, Debug)]
pub enum Shape {
    /// Everything below its own y = 0.
    Plane,
    /// Half its size.
    Box(V3),
    /// Standing up: radius, and half the length between the middles of its round ends.
    Capsule(f64, f64),
    /// Behind all of these planes: normal and distance.
    Hull(Vec<(V3, f64)>),
    /// A block whose top is at its own y = 0, half its size, with a hole in it: its middle and half its
    /// size, along x and z.
    Floor(V3, [f64; 4]),
}

impl Shape {
    /// The planes round a cloud of points.
    pub fn hull(points: &[V3]) -> Self {
        let mut planes: Vec<(V3, f64)> = Vec::new();
        for i in 0..points.len() {
            for j in i + 1..points.len() {
                for k in j + 1..points.len() {
                    let n = cross(sub(points[j], points[i]), sub(points[k], points[i]));
                    if len(n) < 1e-9 {
                        continue;
                    }
                    for n in [unit(n), mul(unit(n), -1.0)] {
                        let d = dot(n, points[i]);
                        if points.iter().all(|p| dot(*p, n) < d + 1e-5) && !planes.iter().any(|p| dot(p.0, n) > 0.9999) {
                            planes.push((n, d));
                        }
                    }
                }
            }
        }
        Self::Hull(planes)
    }
}

#[derive(Clone, Debug)]
pub struct Solid {
    /// Stays the same as long as it is the same thing.
    pub key: u64,
    pub shape: Shape,
    pub at: V3,
    pub turn: Quat,
    pub vel: V3,
    pub ground: Ground,
}

impl Solid {
    /// The way out of it that is nearest to a point, and how far the point is outside.
    fn nearest(&self, p: V3) -> (V3, f64) {
        let l = self.turn.unrotate(sub(p, self.at));
        let (n, gap) = match &self.shape {
            Shape::Plane => ([0.0, 1.0, 0.0], l[1]),
            Shape::Box(h) => {
                let on = [0, 1, 2].map(|i| l[i].clamp(-h[i], h[i]));
                let d = sub(l, on);
                let gap = len(d);
                if gap > 1e-9 {
                    (mul(d, 1.0 / gap), gap)
                } else {
                    let i = (0..3).min_by(|&a, &b| (h[a] - l[a].abs()).total_cmp(&(h[b] - l[b].abs()))).unwrap();
                    let mut n = [0.0; 3];
                    n[i] = if l[i] < 0.0 { -1.0 } else { 1.0 };
                    (n, l[i].abs() - h[i])
                }
            }
            Shape::Capsule(r, h) => {
                let d = sub(l, [0.0, l[1].clamp(-h, *h), 0.0]);
                (unit(d), len(d) - r)
            }
            Shape::Hull(planes) => {
                let far = planes.iter().map(|(n, d)| (*n, dot(*n, l) - d)).max_by(|a, b| a.1.total_cmp(&b.1));
                far.unwrap_or(([0.0, 1.0, 0.0], 1e3))
            }
            Shape::Floor(h, hole) => floor(*h, *hole, l),
        };
        (self.turn.rotate(n), gap)
    }

    /// How far from its middle it reaches. The ground has no end.
    fn reach(&self) -> f64 {
        match &self.shape {
            Shape::Plane => f64::INFINITY,
            Shape::Box(h) => len(*h),
            Shape::Capsule(r, h) => r + h,
            // Hulls are few and large, so they are always looked at.
            Shape::Hull(_) | Shape::Floor(..) => f64::INFINITY,
        }
    }
}

/// See `Shape::Floor`.
fn floor(h: V3, [x, z, hx, hz]: [f64; 4], l: V3) -> (V3, f64) {
    let from = |on: V3| {
        let d = sub(l, on);
        (unit(d), len(d))
    };
    let (dx, dz) = (l[0] - x, l[2] - z);
    // How far it is from the edge of the hole, less than nothing over it, and which edge that is.
    let (ex, ez) = (dx.abs() - hx, dz.abs() - hz);
    let edge = if ex > ez { ([dx.signum(), 0.0, 0.0], ex) } else { ([0.0, 0.0, dz.signum()], ez) };
    if ex < 0.0 && ez < 0.0 {
        let rim = add([l[0], l[1].min(0.0), l[2]], mul(edge.0, -edge.1));
        return if l[1] > 0.0 { from(rim) } else { (mul(edge.0, -1.0), -edge.1) };
    }
    let on = [l[0].clamp(-h[0], h[0]), l[1].min(0.0), l[2].clamp(-h[2], h[2])];
    if len(sub(l, on)) > 1e-9 {
        return from(on);
    }
    let out = [([0.0, 1.0, 0.0], l[1]), (mul(edge.0, -1.0), -edge.1), ([l[0].signum(), 0.0, 0.0], l[0].abs() - h[0]), ([0.0, 0.0, l[2].signum()], l[2].abs() - h[2])];
    out.into_iter().max_by(|a, b| a.1.total_cmp(&b.1)).unwrap()
}

/// A stretch of other ground on the plane: a drive, a gravel track.
#[derive(Clone, Copy, Debug)]
pub struct Zone {
    pub x: f64,
    pub z: f64,
    pub hx: f64,
    pub hz: f64,
    pub yaw: f64,
    /// Zero for a rectangle. Otherwise it is an oval way around that rectangle's long middle line, this far
    /// from it, and `hz` is half as wide as the way.
    pub ring: f64,
    pub ground: Ground,
}

impl Zone {
    pub fn holds(&self, p: V3) -> bool {
        let (s, c) = self.yaw.sin_cos();
        let (x, z) = (p[0] - self.x, p[2] - self.z);
        let (x, z) = (x * c - z * s, x * s + z * c);
        if self.ring > 0.0 {
            return ((x - x.clamp(-self.hx, self.hx)).hypot(z) - self.ring).abs() < self.hz;
        }
        x.abs() < self.hx && z.abs() < self.hz
    }
}

/// The height of the bumps at a spot, as a share of the highest.
fn bump(x: f64, z: f64) -> f64 {
    let (a, b, c) = ((x * 1.0 + z * 0.37) * std::f64::consts::TAU, (z * 1.13 - x * 0.41) * std::f64::consts::TAU, (x * 0.31 + z * 0.29) * std::f64::consts::TAU);
    (a.sin() + b.sin() + 1.2 * c.sin()) / 3.2
}

// ---- who turns its motors

/// The circuit on board, as far as it moves things.
pub trait Drive {
    /// What a motor does to its shaft right now: torque, the torque that holds it back, and the
    /// inertia of what turns inside it.
    fn shaft(&mut self, part: u32) -> Option<(f64, f64, f64)>;
    /// Tells a motor how fast its shaft turns, in radians a second.
    fn turned(&mut self, part: u32, speed: f64);
    /// Degrees that a servo stands at.
    fn servo(&mut self, part: u32) -> Option<f64>;
    /// Tells a servo how many newton metres it has to push with.
    fn strained(&mut self, _part: u32, _torque: f64) {}
    /// What a light barrier or a colour sensor on a marble run has in front of it: red, green, blue, and how much.
    fn sees(&mut self, _part: u32, _what: [f64; 4]) {}
}

/// No circuit at all.
pub struct Loose;

impl Drive for Loose {
    fn shaft(&mut self, _: u32) -> Option<(f64, f64, f64)> {
        None
    }
    fn turned(&mut self, _: u32, _: f64) {}
    fn servo(&mut self, _: u32) -> Option<f64> {
        None
    }
}

#[derive(Clone, Debug, PartialEq)]
pub enum Happened {
    /// A joint gave way.
    Broke(usize),
    /// It hit something at this speed, metres a second.
    Bump(f64),
    /// A spinning propeller touched something: which, and how fast its tips were.
    Strike(usize, f64),
    /// A printed piece broke in two at one of its cuts.
    Snapped(usize),
    /// A printed propeller flew apart: which, and at how many radians a second.
    Burst(usize, f64),
    /// It met another craft, or a fast blade hit something: how fast, with how many newton seconds, where,
    /// and whether it was a blade.
    Hit { speed: f64, push: f64, at: V3, blade: bool },
}

// ---- how it moves

#[derive(Clone, Copy, Debug, Default)]
struct Shaft {
    speed: f64,
    /// How far it has turned against what holds it.
    angle: f64,
    inertia: f64,
    hold: f64,
    /// What the ground takes from its wheels to keep them rolling.
    rolls: f64,
    push: f64,
    /// Drives, for the look of it.
    torque: f64,
}

#[derive(Clone, Copy, Debug, Default)]
struct Arm {
    angle: f64,
    rate: f64,
    /// For one with a limit to its strength: how fast it turns seen from outside, how fast it wants to
    /// against the body, and its push in this millisecond.
    speed: f64,
    aim: f64,
    push: f64,
}

/// One place where it touches something.
struct Touch {
    key: (usize, u64),
    /// Away from what it touches, along the wheel's way, and to its side.
    dirs: [V3; 3],
    side: clash::Side,
    masses: [f64; 3],
    gap: f64,
    hertz: f64,
    grip: f64,
    /// Seconds a metre for the tyre's give along and across: the slip it has for each unit of push.
    give: Option<(f64, f64)>,
    /// How what it touches moves.
    vel: V3,
    push: [f64; 3],
    at: V3,
}

/// A push that one of its pieces took, for the joints behind it.
struct Blow {
    piece: usize,
    at: V3,
    /// Where it goes on into the craft: what turns on an axis takes no twist along that.
    hub: V3,
    axis: Option<V3>,
    push: V3,
}

/// What holds a shaft or an arm: its axis, how much both weigh against each other, the most it can push in a
/// millisecond, and how fast it would like to turn against the body.
struct Hold {
    on: Lever,
    axis: V3,
    mass: f64,
    most: f64,
    aim: f64,
}

pub struct Craft {
    /// No other one has the same.
    pub id: u64,
    pub def: CraftDef,
    /// Metres from its middle within which all of it lies.
    size: f64,
    pub mass: f64,
    /// Its centre of mass, in its own axes.
    pub middle: V3,
    inertia: M3,
    lazy: M3,
    /// Where the centre of mass is, how it is turned, and both speeds, in the world's axes.
    pub at: V3,
    pub turn: Quat,
    pub vel: V3,
    pub spin: V3,
    shafts: Vec<Shaft>,
    arms: Vec<Arm>,
    pub solids: Vec<Solid>,
    pub zones: Vec<Zone>,
    pub wind: V3,
    kept: HashMap<(usize, u64), [f64; 3]>,
    strain: Strain,
    /// For each cut the joints beyond it, with 1 for those its piece is the first of; and how close it is to
    /// breaking, evened out, now and at most.
    beyond: Vec<Vec<(usize, f64)>>,
    snaps: Vec<(f64, f64)>,
    loads: Loads,
    events: Vec<Happened>,
    /// What belongs to the millisecond that is being worked out.
    begun: bool,
    was: (V3, V3),
    touches: Vec<Touch>,
    holds: Vec<Hold>,
    stops: Vec<f64>,
    blows: Vec<Blow>,
    /// Newton seconds that each blade's weight goes round with.
    sway: Vec<V3>,
    /// Acceleration of its middle and of its turning during the last step.
    pull: V3,
    twist: V3,
    ms: u64,
    track: VecDeque<(V3, Quat)>,
    still: usize,
    hit: f64,
    /// Newtons that press each wheel down.
    pressed: Vec<f64>,
    lift: Vec<f64>,
    /// The marbles on it.
    pub run: marbles::Run,
}

impl Craft {
    pub fn new(def: CraftDef) -> Self {
        let mass: f64 = def.pieces.iter().map(|p| p.mass).sum::<f64>().max(1e-3);
        let middle = def.pieces.iter().fold([0.0; 3], |s, p| add(s, mul(p.at, p.mass / mass)));
        let mut inertia = [[1e-7, 0.0, 0.0], [0.0, 1e-7, 0.0], [0.0, 0.0, 1e-7]];
        for p in &def.pieces {
            let [x, y, z] = p.size.map(|s| s * s / 12.0);
            let own = [y + z, x + z, x + y].map(|v| v * p.mass);
            let axes = [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]].map(|e| Quat(p.turn).rotate(e));
            let r = sub(p.at, middle);
            for i in 0..3 {
                for j in 0..3 {
                    inertia[i][j] += (0..3).map(|k| own[k] * axes[k][i] * axes[k][j]).sum::<f64>();
                    inertia[i][j] += p.mass * (if i == j { dot(r, r) } else { 0.0 } - r[i] * r[j]);
                }
            }
        }
        let shafts = def.shafts.iter().map(|s| Shaft { inertia: s.inertia, hold: s.drag, ..Default::default() }).collect();
        let beyond = def.made.cuts.iter().map(|c| {
            let far = |j: &JointDef| dot(sub(j.at, c.at), c.out) > 0.0;
            def.joints.iter().enumerate().filter(|(_, j)| (j.a == c.piece || j.b == c.piece) && far(j)).map(|(i, j)| (i, if j.a == c.piece { 1.0 } else { -1.0 })).collect()
        }).collect();
        let strain = Strain::new(&def.pieces.iter().map(|p| p.at).collect::<Vec<_>>(), def.joints.clone());
        let far = |arm: Option<usize>, at: V3, big: f64| arm.map_or(len(sub(at, middle)), |a| len(sub(def.arms[a].pivot, middle)) + len(sub(at, def.arms[a].pivot))) + big;
        let size = def.pieces.iter().map(|p| far(p.arm, p.at, len(p.size) / 2.0))
            .chain(def.blades.iter().map(|b| far(def.shafts[b.shaft].arm, b.at, b.r)))
            .fold(0.05, f64::max);
        static NEXT: AtomicU64 = AtomicU64::new(1);
        Self {
            id: NEXT.fetch_add(1, Ordering::Relaxed),
            size,
            begun: false,
            was: ([0.0; 3], [0.0; 3]),
            touches: Vec::new(),
            holds: Vec::new(),
            stops: vec![0.0; def.blades.len()],
            blows: Vec::new(),
            sway: vec![[0.0; 3]; def.blades.len()],
            mass,
            middle,
            inertia,
            lazy: inverse(&inertia),
            at: middle,
            turn: Quat(straight()),
            vel: [0.0; 3],
            spin: [0.0; 3],
            shafts,
            arms: vec![Arm::default(); def.arms.len()],
            solids: Vec::new(),
            zones: Vec::new(),
            wind: [0.0; 3],
            kept: HashMap::new(),
            strain,
            beyond,
            snaps: vec![(0.0, 0.0); def.made.cuts.len()],
            loads: vec![([0.0; 3], [0.0; 3]); def.pieces.len()],
            events: Vec::new(),
            pull: [0.0; 3],
            twist: [0.0; 3],
            ms: 0,
            track: VecDeque::new(),
            still: 0,
            hit: 0.0,
            pressed: vec![0.0; def.wheels.len()],
            lift: vec![0.0; def.wings.len()],
            run: marbles::Run::new(def.run.clone()),
            def,
        }
    }

    // ---- from outside

    /// Puts its own origin at a place.
    pub fn put(&mut self, origin: V3, turn: Quat, vel: V3, spin: V3) {
        self.run.carry((self.origin(), self.turn), (origin, turn));
        self.turn = turn;
        self.at = add(origin, turn.rotate(self.middle));
        self.vel = add(vel, cross(spin, sub(self.at, origin)));
        self.spin = spin;
        (self.pull, self.twist) = ([0.0; 3], [0.0; 3]);
        // A millisecond that it was in the middle of ends here.
        self.begun = false;
        self.touches.clear();
        self.kept.clear();
        self.track.clear();
        self.still = 0;
    }

    /// Takes over how another one moves, for one that was built anew.
    pub fn follow_on(&mut self, from: &Craft) {
        self.id = from.id;
        let origin = from.origin();
        let vel = add(from.vel, cross(from.spin, sub(origin, from.at)));
        self.put(origin, from.turn, vel, from.spin);
        self.solids = from.solids.clone();
        self.zones = from.zones.clone();
        self.wind = from.wind;
        (self.ms, self.track) = (from.ms, from.track.clone());
        self.run.follow_on(&from.run);
        for (s, d) in self.shafts.iter_mut().zip(&self.def.shafts) {
            let was = from.def.shafts.iter().zip(&from.shafts).find(|(o, _)| o.part.is_some() && o.part == d.part);
            (s.speed, s.angle) = was.map_or((0.0, 0.0), |w| (w.1.speed, w.1.angle));
        }
        for (a, d) in self.arms.iter_mut().zip(&self.def.arms) {
            *a = from.def.arms.iter().zip(&from.arms).find(|(o, _)| o.part == d.part).map_or(*a, |w| *w.1);
        }
    }

    pub fn origin(&self) -> V3 {
        sub(self.at, self.turn.rotate(self.middle))
    }

    /// A blow at a point of the world, in newton seconds.
    pub fn kick(&mut self, at: V3, push: V3) {
        let (by, turns) = (mul(push, 1.0 / self.mass), self.ease(cross(sub(at, self.at), push)));
        self.vel = add(self.vel, by);
        self.spin = add(self.spin, turns);
        self.was = (add(self.was.0, by), add(self.was.1, turns));
        self.still = 0;
    }

    /// Sets a shaft turning, radians a second.
    pub fn whirl(&mut self, shaft: usize, speed: f64) {
        self.shafts[shaft].speed = speed;
    }

    /// Milliseconds it has moved since it was built.
    pub fn clock(&self) -> u64 {
        self.ms
    }

    /// Where its origin was at one of those milliseconds, or is now if that is still to come.
    pub fn pose(&self, ms: u64) -> (V3, Quat) {
        let back = self.ms.saturating_sub(ms) as usize;
        let i = self.track.len().checked_sub(back + 1);
        i.and_then(|i| self.track.get(i)).or(self.track.front()).copied().unwrap_or((self.origin(), self.turn))
    }

    pub fn events(&mut self) -> Vec<Happened> {
        std::mem::take(&mut self.events)
    }

    /// Something about it has changed, so it has to be worked out again.
    pub fn wake(&mut self) {
        self.still = 0;
    }

    /// Milliseconds since it last moved.
    pub fn still(&self) -> usize {
        self.still
    }

    pub fn shaft_speeds(&self) -> impl Iterator<Item = f64> + '_ {
        self.shafts.iter().map(|s| s.speed)
    }

    /// How far each shaft has turned in what holds it, in radians.
    pub fn shaft_angles(&self) -> impl Iterator<Item = f64> + '_ {
        self.shafts.iter().map(|s| s.angle)
    }

    /// Radians that each blade has turned against the motor that holds it.
    pub fn blade_angles(&self) -> impl Iterator<Item = f64> + '_ {
        self.def.blades.iter().map(|b| self.shafts[b.shaft].angle)
    }

    /// Momentum in newton seconds and its turning about a point of the world, with that of everything on its shafts.
    pub fn momentum(&self, about: V3) -> (V3, V3) {
        let p = mul(self.vel, self.mass);
        let own = self.turn.rotate(apply(&self.inertia, self.turn.unrotate(self.spin)));
        let turns = self.shafts.iter().enumerate().fold(own, |t, (i, s)| add(t, mul(self.shaft_axis(i), s.speed * s.inertia)));
        (p, add(turns, cross(sub(self.at, about), p)))
    }

    /// Joules in how it moves, with what its shafts hold.
    pub fn energy(&self) -> f64 {
        let own = dot(self.spin, self.turn.rotate(apply(&self.inertia, self.turn.unrotate(self.spin))));
        let shafts: f64 = self.shafts.iter().map(|s| s.inertia * s.speed * s.speed).sum();
        (self.mass * dot(self.vel, self.vel) + own + shafts) / 2.0
    }

    pub fn arm_angles(&self) -> impl Iterator<Item = f64> + '_ {
        self.arms.iter().map(|a| a.angle)
    }

    /// Newtons on each wheel.
    pub fn pressed(&self) -> &[f64] {
        &self.pressed
    }

    /// Newtons each wing lifts with.
    pub fn lifts(&self) -> &[f64] {
        &self.lift
    }

    /// The share of its strength that each joint has been loaded with, at most.
    pub fn worst(&self) -> &[f64] {
        &self.strain.most
    }

    /// The same for each cut through a printed piece.
    pub fn snaps(&self) -> impl Iterator<Item = f64> + '_ {
        self.snaps.iter().map(|s| s.1)
    }

    /// What its board feels, on top of what the garage says about the air and the light.
    pub fn env(&self, base: &Env) -> Env {
        let seat = self.def.board.unwrap_or(SeatDef { at: self.middle, turn: straight() });
        let r = self.turn.rotate(sub(seat.at, self.middle));
        let felt = add(add(self.pull, [0.0, G, 0.0]), add(cross(self.twist, r), cross(self.spin, cross(self.spin, r))));
        let on_board = |v: V3| {
            let l = Quat(seat.turn).unrotate(self.turn.unrotate(v));
            [l[0], -l[2], l[1]]
        };
        let (at, vel) = (add(self.at, r), add(self.vel, cross(self.spin, r)));
        let speed = vel[0].hypot(vel[2]);
        let (gyro, by, far) = (on_board(self.spin), on_board(vel), self.above(at));
        Env {
            flow: if far > 0.03 { [by[0] / far - gyro[1], by[1] / far + gyro[0], far] } else { [0.0; 3] },
            altitude: at[1],
            accel: on_board(mul(felt, 1.0 / G)),
            gyro: gyro.map(f64::to_degrees),
            east: at[0],
            north: -at[2],
            speed,
            heading: if speed > 0.3 { vel[0].atan2(-vel[2]).to_degrees().rem_euclid(360.0) } else { base.heading },
            mag: on_board([0.0, -43.0, -20.0]), // the Earth's: north, and down into the ground
            ..*base
        }
    }

    /// Metres from a point down to the ground, or to a box that lies under it.
    fn above(&self, p: V3) -> f64 {
        let under = self.solids.iter().filter_map(|s| match s.shape {
            Shape::Box(half) => {
                let q = s.turn.unrotate(sub(p, s.at));
                (q[0].abs() < half[0] && q[2].abs() < half[2] && q[1] > half[1]).then(|| q[1] - half[1])
            }
            Shape::Floor(half, [x, z, hx, hz]) => {
                let q = sub(p, s.at);
                let over = q[0].abs() < half[0] && q[2].abs() < half[2] && q[1] > 0.0;
                (over && ((q[0] - x).abs() > hx || (q[2] - z).abs() > hz)).then_some(q[1])
            }
            _ => None,
        });
        under.fold(p[1], f64::min).max(0.0)
    }

    // ---- small helpers

    /// What a torque does to its turning, both in the world's axes.
    fn ease(&self, t: V3) -> V3 {
        self.turn.rotate(apply(&self.lazy, self.turn.unrotate(t)))
    }

    /// A point of its own as the servos have moved it.
    fn moved(&self, arm: Option<usize>, p: V3) -> V3 {
        let mut p = p;
        let mut next = arm;
        while let Some(i) = next {
            let d = &self.def.arms[i];
            p = add(d.pivot, swing(sub(p, d.pivot), d.axis, self.arms[i].angle));
            next = d.arm;
        }
        p
    }

    fn pointed(&self, arm: Option<usize>, v: V3) -> V3 {
        let mut v = v;
        let mut next = arm;
        while let Some(i) = next {
            v = swing(v, self.def.arms[i].axis, self.arms[i].angle);
            next = self.def.arms[i].arm;
        }
        v
    }

    /// The speed that a servo gives a point of the body on top of its own, both in its own axes.
    fn waved(&self, arm: Option<usize>, p: V3) -> V3 {
        arm.map_or([0.0; 3], |i| {
            let d = &self.def.arms[i];
            let pivot = self.moved(d.arm, d.pivot);
            add(cross(mul(self.pointed(d.arm, d.axis), self.arms[i].rate), sub(p, pivot)), self.waved(d.arm, p))
        })
    }

    fn ground_at(&self, s: &Solid, p: V3) -> Ground {
        match s.shape {
            Shape::Plane => self.zones.iter().rev().find(|z| z.holds(p)).map_or(s.ground, |z| z.ground),
            _ => s.ground,
        }
    }

    // ---- a millisecond

    pub fn step(&mut self, drive: &mut dyn Drive) {
        self.begin(drive);
        self.settle();
        self.finish(drive);
    }

    /// The first part of a step: everything that pushes it but what it touches, and what that is.
    pub fn begin(&mut self, drive: &mut dyn Drive) {
        self.was = (self.vel, self.spin);
        self.begun = true;
        self.blows.clear();
        self.loads.fill(([0.0; 3], [0.0; 3]));
        for i in 0..self.def.arms.len() {
            self.turn_arm(i, drive);
        }
        // Everything that pushes from outside, about its middle and in the world's axes.
        let mut force = [0.0, -G * self.mass, 0.0];
        let mut torque = [0.0; 3];
        self.turn_shafts(drive, &mut force, &mut torque);
        self.fly(&mut force, &mut torque);
        self.shake(&mut force, &mut torque);
        self.roll(drive, &mut force, &mut torque);
        self.drag(&mut force, &mut torque);
        self.vel = add(self.vel, mul(force, DT / self.mass));
        self.spin = add(self.spin, mul(self.ease(torque), DT));
        self.touches = self.touch();
    }

    /// The middle part, for one that is alone: finds the pushes that keep it out of things.
    pub fn settle(&mut self) {
        self.strike_ground();
        self.settle_in();
        for _ in 0..ROUNDS {
            self.settle_round();
        }
    }

    /// The last part: moves it on, and sends what it took through its joints.
    pub fn finish(&mut self, drive: &mut dyn Drive) {
        if !std::mem::take(&mut self.begun) {
            return;
        }
        let (vel, spin) = self.was;
        let touches = std::mem::take(&mut self.touches);
        self.vel = self.vel.map(|v| v.clamp(-200.0, 200.0));
        self.spin = mul(self.spin, (600.0 / len(self.spin).max(1e-9)).min(1.0));
        for i in 0..self.shafts.len() {
            let on = self.shaft_axis(i);
            let s = &mut self.shafts[i];
            s.angle = (s.angle + (s.speed - dot(on, self.spin)) * DT) % (1000.0 * std::f64::consts::TAU);
        }
        for i in 0..self.arms.len() {
            if self.def.arms[i].strength.is_some() {
                let on = self.arm_axis(i);
                let a = &mut self.arms[i];
                a.rate = a.speed - dot(on, self.spin);
                a.angle += a.rate * DT;
                drive.strained(self.def.arms[i].part, a.push / DT);
            }
        }
        self.at = add(self.at, mul(self.vel, DT));
        self.turn_on();
        self.pull = mul(sub(self.vel, vel), 1.0 / DT);
        self.twist = mul(sub(self.spin, spin), 1.0 / DT);
        self.remember(&touches);
        self.bear(&touches);
        for (i, d) in self.def.shafts.iter().enumerate() {
            if let Some(part) = d.part {
                drive.turned(part, self.shafts[i].speed - dot(self.shaft_axis(i), self.spin));
            }
        }
        self.ms += 1;
        self.run.remember();
        self.track.push_back((self.origin(), self.turn));
        if self.track.len() > TRACK {
            self.track.pop_front();
        }
        let quiet = len(self.vel) < 0.006 && len(self.spin) < 0.05 && self.shafts.iter().all(|s| s.speed.abs() < 0.3)
            && self.arms.iter().all(|a| a.rate.abs() < 1e-3) && self.run.quiet() && !(touches.is_empty() && self.blows.is_empty());
        self.still = if quiet { self.still + 1 } else { 0 };
    }

    /// Turns it for a millisecond. What it and its shafts turn with stays the same as seen from outside, so it
    /// tumbles as a body does whose weight isn't even, and one with something fast on it resists being tilted.
    fn turn_on(&mut self) {
        let whole = |c: &Self| (0..c.shafts.len()).fold([0.0; 3], |t, i| add(t, mul(c.shaft_axis(i), c.shafts[i].speed * c.shafts[i].inertia)));
        let own = self.turn.rotate(apply(&self.inertia, self.turn.unrotate(self.spin)));
        let all = add(own, whole(self));
        let from = self.turn;
        // With the spin that it has halfway, or what tumbles would get faster and faster.
        self.turn = from.turned(from.unrotate(self.spin), DT / 2.0);
        self.spin = self.ease(sub(all, whole(self)));
        self.turn = from.turned(from.unrotate(self.spin), DT);
        self.spin = self.ease(sub(all, whole(self)));
    }

    fn arm_axis(&self, i: usize) -> V3 {
        let d = &self.def.arms[i];
        self.turn.rotate(self.pointed(d.arm, d.axis))
    }

    /// Lets a servo move its arm.
    fn turn_arm(&mut self, i: usize, drive: &mut dyn Drive) {
        let d = &self.def.arms[i];
        let want = drive.servo(d.part).map(|deg| (deg - d.centre).to_radians() * d.ratio);
        let Some(strength) = d.strength else {
            let angle = want.unwrap_or(self.arms[i].angle);
            self.arms[i].rate = (angle - self.arms[i].angle) / DT;
            self.arms[i].angle = angle;
            return;
        };
        let off = want.map_or(0.0, |w| w - self.arms[i].angle);
        // Held back and let go again it catches up, but not faster than it can stop.
        let top = (strength / d.inertia * off.abs()).sqrt().min(d.quick);
        let on = self.arm_axis(i);
        let a = &mut self.arms[i];
        a.aim = (off / DT).clamp(-top, top);
        a.speed = a.rate + dot(on, self.spin);
        a.push = 0.0;
    }

    /// Lets motors push their shafts, and the frame the other way.
    fn turn_shafts(&mut self, drive: &mut dyn Drive, force: &mut V3, torque: &mut V3) {
        for k in 0..self.def.blades.len() {
            self.swing_weight(k, force, torque);
            let (d, s) = (&self.def.blades[k], &mut self.shafts[self.def.blades[k].shaft]);
            s.speed -= d.drag * s.speed * s.speed.abs() / s.inertia.max(1e-7) * DT;
        }
        for i in 0..self.shafts.len() {
            let d = &self.def.shafts[i];
            let own = d.part.and_then(|p| drive.shaft(p));
            let (push, hold, inertia) = own.unwrap_or((0.0, 0.0, 0.0));
            let axis = self.pointed(d.arm, d.axis);
            let s = &mut self.shafts[i];
            s.inertia = (d.inertia + inertia).max(1e-7);
            s.hold = d.drag + hold;
            s.torque = push;
            s.speed += push / s.inertia * DT;
            s.push = 0.0;
            let world = self.turn.rotate(axis);
            let back = mul(world, -push);
            *torque = add(*torque, back);
            // What turns fast resists being tilted, see `turn_on`.
            let tilt = mul(cross(self.spin, world), s.inertia * s.speed);
            let load = &mut self.loads[d.piece];
            load.1 = add(load.1, self.turn.unrotate(sub(back, tilt)));
        }
    }

    /// The pull of a blade that isn't balanced, like a hammer: what gravity does to it, and how it shakes the rest
    /// when it speeds up, goes round or stops.
    fn swing_weight(&mut self, k: usize, force: &mut V3, torque: &mut V3) {
        let d = &self.def.blades[k];
        if d.heavy == 0.0 {
            return;
        }
        let sd = &self.def.shafts[d.shaft];
        let axis = self.shaft_axis(d.shaft);
        let own = self.pointed(sd.arm, sd.axis);
        let s = &self.shafts[d.shaft];
        let start = self.pointed(sd.arm, d.off);
        let (first, now) = (self.turn.rotate(start), self.turn.rotate(swing(start, own, s.angle)));
        let falls = mul(sub([0.0, -G, 0.0], self.pull), d.heavy);
        let turns = dot(axis, cross(now, falls));
        let goes = mul(cross(axis, now), d.heavy * (s.speed - dot(axis, self.spin)));
        let shake = mul(sub(self.sway[k], goes), 1.0 / DT);
        let hub = self.turn.rotate(sub(self.moved(sd.arm, d.at), self.middle));
        *force = add(*force, shake);
        // Its weight was counted where it was when it hadn't turned.
        let shift = cross(sub(now, first), [0.0, -G * d.heavy, 0.0]);
        *torque = add(*torque, add(cross(hub, shake), sub(shift, mul(axis, dot(axis, shift)))));
        self.sway[k] = goes;
        let (shaft, piece) = (d.shaft, d.piece);
        self.shafts[shaft].speed += turns / self.shafts[shaft].inertia.max(1e-7) * DT;
        self.blows.push(Blow { piece, at: add(self.at, hub), hub: add(self.at, hub), axis: None, push: mul(shake, DT) });
    }

    /// The air a point of the craft moves through, in its own axes.
    fn breeze(&self, p: V3) -> V3 {
        let r = self.turn.rotate(sub(p, self.middle));
        self.turn.unrotate(sub(add(self.vel, cross(self.spin, r)), self.wind))
    }

    /// Adds a force at a point, both in its own axes, and remembers which piece takes it.
    fn shove(&mut self, piece: usize, at: V3, f: V3, t: V3, force: &mut V3, torque: &mut V3) {
        *force = add(*force, self.turn.rotate(f));
        *torque = add(*torque, self.turn.rotate(add(cross(sub(at, self.middle), f), t)));
        let own = sub(at, self.def.pieces[piece].at);
        let load = &mut self.loads[piece];
        *load = (add(load.0, f), add(add(load.1, cross(own, f)), t));
    }

    /// Propellers and wings.
    fn fly(&mut self, force: &mut V3, torque: &mut V3) {
        for i in 0..self.def.props.len() {
            let (p, lift, takes) = self.blades(i);
            let sd = &self.def.shafts[p.shaft];
            let (axis, at) = (self.pointed(sd.arm, sd.axis), self.moved(sd.arm, p.at));
            let wind = self.breeze(at);
            let height = (self.origin()[1] + self.turn.rotate(at)[1]).max(0.02);
            let up = self.turn.rotate(axis)[1];
            let speed = self.shafts[p.shaft].speed;
            let (thrust, brake) = blow(&p, speed, dot(wind, axis));
            // Close to the ground its air can't get away as quickly, which holds it up better.
            let near = (p.d / 8.0 / height).powi(2).min(0.35) * up.max(0.0);
            let (thrust, brake) = (thrust * lift * (1.0 + near / (1.0 - near)), brake * takes);
            let side = sub(wind, mul(axis, dot(wind, axis)));
            // Moving sideways, the blade that goes ahead meets more air than the other.
            let f = sub(mul(axis, thrust), mul(side, thrust.abs() * 0.018 + 1e-4 * speed.abs() * p.d));
            self.shafts[p.shaft].speed -= brake / self.shafts[p.shaft].inertia * DT;
            self.shove(p.piece, at, f, [0.0; 3], force, torque);
        }
        for i in 0..self.def.wings.len() {
            let w = self.def.wings[i].clone();
            let (at, span, ahead) = (self.moved(w.arm, w.at), self.pointed(w.arm, w.span), self.pointed(w.arm, w.ahead));
            let flap = w.flap.map_or(0.0, |a| self.arms[a].angle * w.way);
            let mut air = self.breeze(at);
            // The propeller in front blows on it.
            for (p, s) in self.def.props.iter().map(|p| (p, &self.shafts[p.shaft])) {
                let axis = self.def.shafts[p.shaft].axis;
                let r = sub(at, p.at);
                let behind = -dot(r, axis);
                // The stream gets narrower as it gets faster.
                let wide = 0.36 * p.d;
                let aside = add(r, mul(axis, behind));
                let along = dot(aside, span);
                let covers = ((along + w.b / 2.0).min(wide) - (along - w.b / 2.0).max(-wide)) / w.b;
                if behind > 0.0 && covers > 0.0 && len(sub(aside, mul(span, along))) < wide {
                    let (t, _) = blow(p, s.speed, dot(air, axis));
                    let t = t * self.def.made.airs.iter().find(|b| self.def.props[b.prop].shaft == p.shaft).map_or(1.0, |b| b.lift);
                    let v = dot(air, axis).max(0.0);
                    let wash = v * v + 2.0 * t.max(0.0) / (AIR * std::f64::consts::PI * p.d * p.d / 4.0);
                    // Only that part of the wing lies in it.
                    air = add(air, mul(axis, (covers * wash + (1.0 - covers) * v * v).sqrt() - v));
                }
            }
            let (f, lift) = push(&w, air, span, ahead, flap);
            self.lift[i] = lift;
            // Its push moves back when the air tears off, and a flap pushes at the back.
            self.shove(w.piece, at, f, [0.0; 3], force, torque);
        }
    }

    fn drag(&mut self, force: &mut V3, torque: &mut V3) {
        let air = self.breeze(self.middle);
        let k = 0.5 * AIR * len(air);
        let f = [0, 1, 2].map(|i| -k * self.def.drag[i] * air[i]);
        *force = add(*force, self.turn.rotate(f));
        let l = self.turn.unrotate(self.spin);
        let size = (self.inertia[1][1] / self.mass).sqrt();
        let area = self.def.drag.iter().sum::<f64>() / 3.0;
        let t = mul(l, -0.5 * AIR * area * size.powi(3) * 2.0 * len(l));
        *torque = add(*torque, self.turn.rotate(t));
    }

    /// Finds every place where it touches something, or soon will.
    fn touch(&mut self) -> Vec<Touch> {
        let mut out = Vec::new();
        let balls = self.def.balls.len();
        let wheels = self.def.wheels.len();
        let solids = std::mem::take(&mut self.solids);
        for s in solids.iter().filter(|s| len(sub(s.at, self.at)) < s.reach() + self.size) {
            self.touch_blades(s, &mut out);
            for i in 0..balls + wheels + self.def.props.len() {
                // Its middle, the reach towards the solid, and the wheel's axle.
                let (piece, arm, at, r, w, axle) = if let Some(b) = self.def.balls.get(i) {
                    (b.piece, b.arm, b.at, b.r, 0.0, None)
                } else if let Some(h) = self.def.wheels.get(i.wrapping_sub(balls)) {
                    let d = &self.def.shafts[h.shaft];
                    (h.piece, d.arm, h.at, h.r, h.w, Some(d.axis))
                } else {
                    let p = &self.def.props[i - balls - wheels];
                    let d = &self.def.shafts[p.shaft];
                    (p.piece, d.arm, p.at, p.d / 2.0, 0.003, Some(d.axis))
                };
                let local = self.moved(arm, at);
                let hub = add(self.at, self.turn.rotate(sub(local, self.middle)));
                let (n, dist) = s.nearest(hub);
                let (r, ahead) = self.rim(i.wrapping_sub(balls), n).unwrap_or((r, [0.0; 3]));
                if dist > r + w + 0.01 {
                    continue;
                }
                let axis = axle.map(|a| self.turn.rotate(self.pointed(arm, a)));
                let down = mul(n, -1.0);
                let reach = match axis {
                    None => mul(down, r),
                    Some(a) => {
                        let lean = dot(down, a);
                        let flat = sub(down, mul(a, lean));
                        add(add(mul(unit(flat), if len(flat) > 1e-3 { r } else { 0.0 }), ahead), mul(a, w * (lean / 0.1).clamp(-1.0, 1.0)))
                    }
                };
                let p = add(hub, reach);
                let ground = self.ground_at(s, p);
                let (high, apart) = ground.rough();
                let gap = dist - dot(reach, down) - if n[1] > 0.7 { high * (bump(p[0] / apart, p[2] / apart) + 0.3) } else { 0.0 };
                if gap > 0.0 {
                    continue;
                }
                let is_wheel = i >= balls && i < balls + wheels;
                let prop = i.checked_sub(balls + wheels);
                if let Some(k) = prop {
                    let tips = self.shafts[self.def.props[k].shaft].speed.abs() * r;
                    if tips > 5.0 {
                        self.events.push(Happened::Strike(k, tips));
                    }
                    self.shafts[self.def.props[k].shaft].hold += 0.08;
                }
                let along = axis.filter(|_| is_wheel).map(|a| cross(a, n)).filter(|t| len(*t) > 0.05).map(unit);
                let along = along.unwrap_or_else(|| across(n));
                let dirs = [n, along, cross(n, along)];
                let shaft = is_wheel.then(|| (self.def.wheels[i - balls].shaft, at));
                let mut t = Touch {
                    key: (i, s.key),
                    dirs,
                    side: self.side(0, piece, p, &dirs, arm, shaft),
                    masses: [0.0; 3],
                    gap,
                    hertz: 60.0 * ground.hard(),
                    grip: ground.grip(),
                    give: None,
                    vel: s.vel,
                    push: self.kept.get(&(i, s.key)).copied().unwrap_or_default(),
                    at: p,
                };
                t.masses = [0, 1, 2].map(|k| 1.0 / self.gives(&t.side, k));
                if let Some(b) = self.def.balls.get(i) {
                    t.grip *= b.grip;
                } else if is_wheel {
                    let w = &self.def.wheels[i - balls];
                    t.hertz = w.tyre.spring * ground.hard();
                    t.grip = w.tyre.grip[ground as usize];
                    let speed = dot(self.speed_at(hub), dirs[1]).abs();
                    if speed > 0.08 {
                        // Rolling, a tyre has to slip a little to push at all.
                        t.give = Some(((speed - 0.08) / (w.tyre.bite * 1.6), (speed - 0.08) / w.tyre.bite));
                    }
                    let load = t.push[0] / DT;
                    self.shafts[w.shaft].rolls += w.tyre.roll[ground as usize] * load * w.r;
                }
                out.push(t);
            }
        }
        self.solids = solids;
        out
    }

    /// The same for the corners of blades that don't go fast: a hammer on the ground, a bar at rest.
    fn touch_blades(&self, s: &Solid, out: &mut Vec<Touch>) {
        for k in 0..self.def.blades.len() {
            let d = &self.def.blades[k];
            let hub = self.world(self.moved(self.def.shafts[d.shaft].arm, d.at));
            if self.whirls(k) || s.nearest(hub).1 > d.r + 0.01 {
                continue;
            }
            for (n, block) in self.blade(k, self.shafts[d.shaft].angle).into_iter().enumerate() {
                for c in 0..8 {
                    let p = (0..3).fold(block.at, |p, i| add(p, mul(block.axes[i], block.half[i] * if c >> i & 1 == 1 { 1.0 } else { -1.0 })));
                    let (n_, gap) = s.nearest(p);
                    if gap > 0.0 {
                        continue;
                    }
                    let ground = self.ground_at(s, p);
                    let along = across(n_);
                    let dirs = [n_, along, cross(n_, along)];
                    let side = self.side(0, d.piece, p, &dirs, self.def.shafts[d.shaft].arm, Some((d.shaft, d.at)));
                    let key = (1000 + k * 100 + n * 8 + c, s.key);
                    let masses = [0, 1, 2].map(|i| 1.0 / self.gives(&side, i));
                    let push = self.kept.get(&key).copied().unwrap_or_default();
                    out.push(Touch { key, dirs, side, masses, gap, hertz: 60.0 * ground.hard(), grip: ground.grip(), give: None, vel: s.vel, push, at: p });
                }
            }
        }
    }

    /// Changes its speed by a push along one of a touch's ways.
    fn nudge(&mut self, t: &Touch, k: usize, push: f64) {
        self.take(&t.side, k, t.dirs[k], push);
    }

    fn slides(&self, t: &Touch, k: usize) -> f64 {
        self.goes(&t.side, k, t.dirs[k]) - dot(t.vel, t.dirs[k])
    }

    /// Gets ready to find the pushes that keep it out of things, and the grip of tyres and feet: starts from
    /// those of the last millisecond.
    fn settle_in(&mut self) {
        let touches = std::mem::take(&mut self.touches);
        let coming = touches.iter().filter(|t| t.push[0] == 0.0).map(|t| -self.slides(t, 0)).fold(0.0, f64::max);
        if coming > 0.6 && coming > self.hit {
            self.events.push(Happened::Bump(coming));
            self.hit = coming;
        }
        self.hit *= 0.99;
        for t in touches.iter() {
            for k in 0..3 {
                self.nudge(t, k, t.push[k]);
            }
        }
        self.touches = touches;
        self.stops.fill(0.0);
        let on = |i: usize, axis: V3, most: f64, aim: f64, l: fn(usize) -> Lever| {
            Hold { on: l(i), axis, mass: 1.0 / (1.0 / self.lever_inertia(l(i)) + dot(axis, self.ease(axis))), most, aim }
        };
        let holds = (0..self.shafts.len()).map(|i| on(i, self.shaft_axis(i), (self.shafts[i].hold + self.shafts[i].rolls) * DT, 0.0, Lever::Shaft))
            .chain((0..self.arms.len()).filter_map(|i| Some(on(i, self.arm_axis(i), self.def.arms[i].strength? * DT, self.arms[i].aim, Lever::Arm)))).collect();
        self.holds = holds;
    }

    /// Goes once through all of its pushes and mends each.
    fn settle_round(&mut self) {
        let holds = std::mem::take(&mut self.holds);
        for h in &holds {
            let slip = self.lever_speed(h.on) - dot(h.axis, self.spin) - h.aim;
            let was = match h.on {
                Lever::Shaft(i) => &mut self.shafts[i].push,
                Lever::Arm(i) => &mut self.arms[i].push,
            };
            let now = (*was - slip * h.mass).clamp(-h.most, h.most);
            let change = now - std::mem::replace(was, now);
            self.turn_lever(h.on, change);
            self.spin = sub(self.spin, self.ease(mul(h.axis, change)));
        }
        for k in 0..self.def.blades.len() {
            let d = &self.def.blades[k];
            let (Some([lo, hi]), i) = (d.stops, d.shaft) else { continue };
            let (axis, mass) = (holds[i].axis, holds[i].mass);
            let goes = self.shafts[i].speed - dot(axis, self.spin);
            // Holds it at the end of its way, whichever it is at.
            let (slow, fast) = ((lo - self.shafts[i].angle) / DT, (hi - self.shafts[i].angle) / DT);
            let free = goes - self.stops[k] / mass;
            let now = if free > fast { (fast.max(-20.0) - free) * mass } else if free < slow { (slow.min(20.0) - free) * mass } else { 0.0 };
            let change = now - self.stops[k];
            self.stops[k] = now;
            self.turn_lever(Lever::Shaft(i), change);
            self.spin = sub(self.spin, self.ease(mul(axis, change)));
        }
        self.holds = holds;
        let mut touches = std::mem::take(&mut self.touches);
        for t in touches.iter_mut() {
            let (a1, a2, a3) = springy(t.hertz);
            let out = (std::f64::consts::TAU * t.hertz / a1 * t.gap).max(-8.0);
            let push = (t.push[0] - t.masses[0] * a2 * a3 * (self.slides(t, 0) + out) - a3 * t.push[0]).max(0.0);
            let change = push - t.push[0];
            t.push[0] = push;
            self.nudge(t, 0, change);
            let most = t.grip * t.push[0];
            let mut want = [t.push[1], t.push[2]];
            for k in 0..2 {
                let soft = t.give.map_or(0.0, |g| if k == 0 { g.0 } else { g.1 } / t.push[0].max(1e-9));
                want[k] -= (self.slides(t, k + 1) + soft * t.push[k + 1]) / (1.0 / t.masses[k + 1] + soft);
            }
            let size = want[0].hypot(want[1]);
            let fit = if size > most { most / size.max(1e-12) } else { 1.0 };
            for k in 0..2 {
                let change = want[k] * fit - t.push[k + 1];
                t.push[k + 1] += change;
                self.nudge(t, k + 1, change);
            }
        }
        self.touches = touches;
    }

    fn remember(&mut self, touches: &[Touch]) {
        self.kept.clear();
        self.pressed.fill(0.0);
        self.shafts.iter_mut().for_each(|s| s.rolls = 0.0);
        for t in touches.iter().filter(|t| t.push[0] > 0.0) {
            self.kept.insert(t.key, t.push);
            if let Some(w) = t.key.0.checked_sub(self.def.balls.len()).filter(|w| *w < self.pressed.len()) {
                self.pressed[w] += t.push[0] / DT;
            }
        }
    }

    /// Sends what every piece takes through the joints.
    fn bear(&mut self, touches: &[Touch]) {
        if self.def.joints.is_empty() {
            return;
        }
        let mut blows = std::mem::take(&mut self.blows);
        for t in touches.iter().filter(|t| t.push[0] > 0.0) {
            let push = (0..3).fold([0.0; 3], |f, k| add(f, mul(t.dirs[k], t.push[k])));
            blows.push(Blow { piece: t.side.piece, at: t.at, hub: t.side.hub, axis: t.side.lever.map(|_| t.side.axis), push });
        }
        for b in &blows {
            let f = mul(b.push, 1.0 / DT);
            let mut twist = cross(sub(b.at, b.hub), f);
            if let Some(a) = b.axis {
                twist = sub(twist, mul(a, dot(a, twist)));
            }
            let (f, twist) = (self.turn.unrotate(f), self.turn.unrotate(twist));
            let hub = add(self.middle, self.turn.unrotate(sub(b.hub, self.at)));
            let load = &mut self.loads[b.piece];
            *load = (add(load.0, f), add(add(load.1, cross(sub(hub, self.def.pieces[b.piece].at), f)), twist));
        }
        self.blows = blows;
        for (i, d) in self.def.arms.iter().enumerate() {
            if let Some(p) = d.piece {
                let back = self.turn.unrotate(mul(self.arm_axis(i), self.arms[i].push / DT));
                self.loads[p].1 = sub(self.loads[p].1, back);
            }
        }
        for (d, s) in self.def.shafts.iter().zip(&self.shafts) {
            let back = mul(self.pointed(d.arm, d.axis), s.push / DT);
            let load = &mut self.loads[d.piece];
            load.1 = sub(load.1, back);
        }
        let (pull, twist, spin) = (self.turn.unrotate(add(self.pull, [0.0, G, 0.0])), self.turn.unrotate(self.twist), self.turn.unrotate(self.spin));
        for (p, load) in self.def.pieces.iter().zip(&mut self.loads) {
            let r = sub(p.at, self.middle);
            let a = add(pull, add(cross(twist, r), cross(spin, cross(spin, r))));
            load.0 = sub(load.0, mul(a, p.mass));
            let own = dot(p.size, p.size) / 18.0 * p.mass;
            load.1 = sub(load.1, mul(twist, own));
        }
        for j in self.strain.bear(&self.loads) {
            self.events.push(Happened::Broke(j));
        }
        self.snap(pull, twist, spin);
    }

    // ---- what is printed

    /// How a wheel that isn't round stands on ground with the normal `n`: how far that is from its axle, and
    /// the way from the spot under the axle to the one it stands on.
    fn rim(&self, wheel: usize, n: V3) -> Option<(f64, V3)> {
        let rim = self.def.made.rims.iter().find(|r| r.wheel == wheel)?;
        let s = self.def.wheels[wheel].shaft;
        let d = &self.def.shafts[s];
        let [up, ahead] = [rim.up, rim.ahead].map(|v| self.turn.rotate(self.pointed(d.arm, swing(v, d.axis, self.shafts[s].angle))));
        let turned = (-dot(n, ahead)).atan2(-dot(n, up)).rem_euclid(std::f64::consts::TAU);
        let many = rim.shape.len();
        let at = turned / std::f64::consts::TAU * many as f64;
        let (i, k) = (at as usize % many, at.fract());
        let h = |j: usize| rim.shape[(i + many + j - 1) % many];
        let step = std::f64::consts::TAU / many as f64;
        // Where a flat ground touches a round thing is where its height above it changes with the turning.
        let rise = ((h(2) - h(0)) * (1.0 - k) + (h(3) - h(1)) * k) / (2.0 * step);
        let (sin, cos) = turned.sin_cos();
        Some((h(1) * (1.0 - k) + h(2) * k, mul(sub(mul(ahead, cos), mul(up, sin)), rise)))
    }

    /// A propeller as the air meets it, with its thrust and its torque against a bought one's. Soft blades
    /// twist themselves flat, and any fly apart when they turn too fast.
    fn blades(&mut self, i: usize) -> (PropDef, f64, f64) {
        let mut p = self.def.props[i].clone();
        let Some(b) = self.def.made.airs.iter().find(|b| b.prop == i) else { return (p, 1.0, 1.0) };
        let speed = self.shafts[p.shaft].speed.abs();
        let (lift, brake) = (b.lift, b.brake);
        p.pitch /= 1.0 + (speed / b.soft).powi(2);
        if speed > b.burst && !self.events.iter().any(|e| matches!(e, Happened::Burst(k, _) if *k == i)) {
            self.events.push(Happened::Burst(i, speed));
        }
        (p, lift, brake)
    }

    /// What is heavier on one side pulls at its shaft as it goes round, and wants to hang down when it is still.
    fn shake(&mut self, force: &mut V3, torque: &mut V3) {
        for i in 0..self.def.made.heavy.len() {
            let h = self.def.made.heavy[i].clone();
            let d = &self.def.shafts[h.shaft];
            let s = self.shafts[h.shaft];
            let off = self.pointed(d.arm, swing(h.off, d.axis, s.angle));
            let (axis, at) = (self.pointed(d.arm, d.axis), self.moved(d.arm, h.at));
            let hangs = dot(self.turn.rotate(axis), cross(self.turn.rotate(off), [0.0, -G, 0.0]));
            self.shafts[h.shaft].speed += hangs / s.inertia * DT;
            self.shove(h.piece, at, mul(off, s.speed * s.speed), [0.0; 3], force, torque);
        }
    }

    /// Turns a direction of the craft back to how it lay on a wheel when that stood as it was put on.
    fn stood(&self, piece: usize) -> M3 {
        let one: M3 = [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]];
        let Some(w) = self.def.wheels.iter().find(|w| w.piece == piece) else { return one };
        let d = &self.def.shafts[w.shaft];
        // Where each of its own directions is now: turned on its shaft, and with the arms that carries it.
        one.map(|v| self.pointed(d.arm, swing(v, d.axis, self.shafts[w.shaft].angle)))
    }

    /// Looks whether a printed piece holds together: every cut through it carries what acts beyond it.
    fn snap(&mut self, pull: V3, twist: V3, spin: V3) {
        let mut worst: Option<(usize, f64)> = None;
        let (mut piece, mut on, mut rows) = (None, None, [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]]);
        for (i, c) in self.def.made.cuts.iter().enumerate() {
            // What goes round with a shaft is looked at as it stood at the start, and the loads turned back to it.
            if piece != Some(c.piece) {
                piece = Some(c.piece);
                on = self.def.wheels.iter().find(|w| w.piece == c.piece).map(|w| w.at);
                rows = self.stood(c.piece);
            }
            let back = |v: V3| apply(&rows, v);
            let (mut f, mut t) = ([0.0; 3], [0.0; 3]);
            let mut acts = |at: V3, push: V3, bend: V3| {
                f = add(f, push);
                t = add(t, add(cross(sub(at, c.at), push), bend));
            };
            for &(j, way) in &self.beyond[i] {
                let (jf, jt) = self.strain.now[j];
                acts(self.def.joints[j].at, back(mul(jf, way)), back(mul(jt, way)));
            }
            for q in self.blows.iter().filter(|q| q.piece == c.piece) {
                let at = match on {
                    Some(hub) => add(hub, back(self.turn.unrotate(sub(q.at, q.hub)))),
                    None => add(self.middle, self.turn.unrotate(sub(q.at, self.at))),
                };
                if dot(sub(at, c.at), c.out) > 0.0 {
                    acts(at, back(self.turn.unrotate(mul(q.push, 1.0 / DT))), [0.0; 3]);
                }
            }
            let r = sub(c.far, self.middle);
            let a = add(pull, add(cross(twist, r), cross(spin, cross(spin, r))));
            acts(c.far, back(mul(a, -c.mass)), [0.0; 3]);
            let s = &mut self.snaps[i];
            s.0 += (c.load(f, t) - s.0) * 0.25;
            s.1 = s.1.max(s.0);
            if s.0 > 1.0 && worst.is_none_or(|w| s.0 > w.1) {
                worst = Some((i, s.0));
            }
        }
        if let Some((i, _)) = worst {
            self.events.push(Happened::Snapped(i));
            // It is put together anew after that; until then it says so only once.
            self.snaps.iter_mut().for_each(|s| s.0 = -1e6);
        }
    }
}

/// The numbers of a place that gives way like a spring with a damper, so many swings a second.
fn springy(hertz: f64) -> (f64, f64, f64) {
    let w = std::f64::consts::TAU * hertz;
    let a1 = 1.4 + DT * w;
    let a2 = DT * w * a1;
    (a1, a2, 1.0 / (1.0 + a2))
}

/// Thrust along the shaft in newtons and the torque that brakes it, for a propeller that turns at
/// `speed` radians a second and meets air at `ahead` metres a second along its shaft.
pub fn blow(p: &PropDef, speed: f64, ahead: f64) -> (f64, f64) {
    let n = speed / std::f64::consts::TAU * p.hand;
    let steep = p.pitch / p.d;
    let (ct, cq) = (0.05 + 0.07 * steep, (0.05 + 0.07 * steep) * (0.045 + 0.045 * steep));
    // Metres it goes ahead in each turn, over the diameter. At this much it no longer pulls.
    let none = 1.1 * steep + 0.12;
    let j = if n.abs() > 0.5 { (ahead / (n * p.d)).clamp(-1.0, 3.0) } else { 0.0 };
    let (r, d4) = (AIR * n * n, p.d.powi(4));
    let pull = if n > 0.0 { (1.0 - j / none).max(-0.8) } else { -0.55 };
    (ct * r * d4 * pull, cq * r * d4 * p.d * (1.0 - 0.5 * (j / none).max(-1.0) * (j / none).abs()).max(0.1) * speed.signum())
}

/// The push of the air on a wing, in the craft's axes, and its lift. `air` is how it moves through it.
fn push(w: &WingDef, air: V3, span: V3, ahead: V3, flap: f64) -> (V3, f64) {
    let up = cross(ahead, span);
    // What goes along the span does nothing.
    let flow = sub(air, mul(span, dot(air, span)));
    let v = len(flow);
    if v < 0.05 {
        return ([0.0; 3], 0.0);
    }
    let (fore, rise) = (dot(flow, ahead), dot(flow, up));
    // Falling, a wing meets the air from below.
    let alpha = (-rise).atan2(fore);
    let slope = std::f64::consts::TAU / (1.0 + 2.0 / w.aspect.max(0.3));
    // A flap works like tilting the whole wing by a part of its angle.
    let help = w.share.sqrt() * (1.0 - 0.3 * flap.abs());
    let tilt = alpha + w.camber + flap * help;
    let stall = 0.24;
    // Past the stall it is a plate held into the wind.
    let torn = ((tilt.abs() - stall) / 0.12).clamp(0.0, 1.0);
    let lift = slope * tilt.clamp(-stall, stall) * (1.0 - torn) + torn * 1.1 * (2.0 * alpha).sin();
    let sheet = 0.014 + lift * lift / (std::f64::consts::PI * w.aspect.max(0.3) * 0.8) + 0.02 * flap.abs() + torn * 1.8 * alpha.sin().powi(2);
    let q = 0.5 * AIR * v * v * w.b * w.c;
    let back = mul(flow, -1.0 / v);
    let lifted = unit(cross(flow, span));
    let lifted = if dot(lifted, up) * fore < 0.0 { mul(lifted, -1.0) } else { lifted };
    (add(mul(lifted, lift * q), mul(back, sheet * q)), lift * q)
}
