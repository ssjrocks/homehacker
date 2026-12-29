//! Marbles that roll over a frame and through what is built on it: rails, funnels, belts and catapults. Every
//! marble is a ball of glass with a weight and a spin of its own. They move in the same millisecond as the frame
//! and the board on it, so a light barrier sees a marble at the moment that it passes, and a gate that a sketch
//! closes is closed for the next one. What pushes a marble is pushed back: a belt gets heavier for its motor,
//! and a catapult kicks the frame that it stands on.
//! Shapes are in the frame's own axes, as they are before a servo or a motor has moved anything.

use super::{Craft, DT, Drive, G, Ground, across, swing, unit};
use crate::rocket::{Quat, V3, add, cross, dot, len, mul, sub};
use serde::Deserialize;
use std::collections::VecDeque;
use std::f64::consts::{PI, TAU};

/// Rounds the touches are worked through.
const ROUNDS: usize = 12;
/// Metres from a surface at which it starts to matter.
const NEAR: f64 = 0.0004;
/// Metres that things may sink into each other without being pushed apart.
const SLACK: f64 = 0.00002;
/// How far ahead of its middle a marble's weight is held when it rolls: a slope of half a percent stops it.
const ROLL: f64 = 0.00004;
/// The same on concrete, grass, gravel, wood and slippery ground.
const ROLLS: [f64; 5] = [0.00006, 0.0025, 0.003, 0.00004, 0.00004];
/// Milliseconds of a marble's way that are remembered, to draw it evenly.
const TRACK: usize = 160;
/// Friction and bounce of glass on glass.
const GLASS: (f64, f64) = (0.12, 0.7);
/// Radians a second at which a hand pulls a catapult back.
const HAND: f64 = 3.0;

#[derive(Deserialize, Clone, Debug, Default)]
#[serde(default)]
pub struct RunDef {
    pub tracks: Vec<TrackDef>,
    pub springs: Vec<SpringDef>,
    pub beams: Vec<BeamDef>,
    pub eyes: Vec<EyeDef>,
}

#[derive(Deserialize, Clone, Debug)]
pub struct TrackDef {
    pub piece: usize,
    /// The servo's arm, or the catapult, that it goes along with.
    #[serde(default)]
    pub arm: Option<usize>,
    #[serde(default)]
    pub spring: Option<usize>,
    #[serde(default = "grip")]
    pub grip: f64,
    #[serde(default = "bounce")]
    pub bounce: f64,
    #[serde(flatten)]
    pub form: Form,
}

fn grip() -> f64 {
    0.25
}

fn bounce() -> f64 {
    0.35
}

#[derive(Deserialize, Clone, Debug)]
#[serde(tag = "form", rename_all = "lowercase")]
pub enum Form {
    /// A round bar between two points.
    Rod { a: V3, b: V3, r: f64 },
    /// A round bar that is bent: around `at`, starting at `at + from`, by `angle` round `up`, and going up by
    /// `rise` on the way.
    Arc { at: V3, up: V3, from: V3, angle: f64, rise: f64, r: f64 },
    /// What a line draws when it goes round an axis, like a funnel or a pipe: `a` and `b` are its ends, as the
    /// distance from the axis and the height along it.
    Bowl { at: V3, up: V3, a: [f64; 2], b: [f64; 2], r: f64 },
    Box { at: V3, size: V3, #[serde(default = "straight")] turn: [f64; 4] },
    /// A belt round two rollers, `long` metres apart on either side of `at`. `r` is the radius of a roller with
    /// the belt on it, `wide` half its width. It has `cleats` bars across that stand up by `high`. `way` says
    /// whether it runs along or back when its shaft turns forward.
    Belt { at: V3, along: V3, up: V3, long: f64, wide: f64, r: f64, cleats: usize, high: f64, shaft: Option<usize>, way: f64 },
}

fn straight() -> [f64; 4] {
    [0.0, 0.0, 0.0, 1.0]
}

/// The arm of a catapult with a rubber band. It rests at 0, where it hits its stop, and is pulled back round
/// `axis` to `back`.
#[derive(Deserialize, Clone, Debug)]
pub struct SpringDef {
    /// Stays the same when the frame is changed.
    pub id: u32,
    pub piece: usize,
    pub pivot: V3,
    pub axis: V3,
    pub back: f64,
    /// Kilograms, where their middle is from the pivot, and what they weigh against being turned.
    pub mass: f64,
    pub off: V3,
    pub inertia: f64,
    /// Where the rubber band is tied to the frame and to the arm, how long it is when nothing pulls, its newtons
    /// for each metre more, and the share of them that it doesn't give back.
    pub post: V3,
    pub hook: V3,
    pub free: f64,
    pub k: f64,
    pub loss: f64,
    /// The servo that holds it back, the angle at which it lets go, and whether it does so below that angle.
    #[serde(default)]
    pub latch: Option<u32>,
    #[serde(default)]
    pub opens: f64,
    #[serde(default)]
    pub below: bool,
}

/// A light barrier: a part of the board, and the two ends of its beam.
#[derive(Deserialize, Clone, Debug)]
pub struct BeamDef {
    pub part: u32,
    pub a: V3,
    pub b: V3,
}

/// A colour sensor: where it is and which way it looks.
#[derive(Deserialize, Clone, Debug)]
pub struct EyeDef {
    pub part: u32,
    pub at: V3,
    pub out: V3,
}

#[derive(Clone, Debug)]
pub struct Marble {
    pub id: u32,
    pub r: f64,
    pub mass: f64,
    /// What it throws back of red, green and blue light.
    pub tint: V3,
    pub at: V3,
    pub vel: V3,
    pub spin: V3,
    pub turn: Quat,
    track: VecDeque<(V3, Quat)>,
}

impl Marble {
    pub fn new(id: u32, r: f64, mass: f64, tint: V3, at: V3, vel: V3) -> Self {
        Self { id, r, mass, tint, at, vel, spin: [0.0; 3], turn: Quat(straight()), track: VecDeque::new() }
    }

    fn lazy(&self) -> f64 {
        2.5 / (self.mass * self.r * self.r)
    }
}

#[derive(Clone, Copy, Debug, Default)]
pub struct Spring {
    pub angle: f64,
    pub rate: f64,
    /// Its latch has it.
    pub caught: bool,
    /// A hand pulls it back.
    pub pulled: bool,
}

/// Where something is: its axes, and its middle.
#[derive(Clone, Copy)]
struct Pose {
    axes: [V3; 3],
    at: V3,
}

impl Pose {
    fn turn(&self, v: V3) -> V3 {
        add(add(mul(self.axes[0], v[0]), mul(self.axes[1], v[1])), mul(self.axes[2], v[2]))
    }

    fn out(&self, p: V3) -> V3 {
        add(self.turn(p), self.at)
    }

    fn back(&self, p: V3) -> V3 {
        let d = sub(p, self.at);
        self.axes.map(|a| dot(a, d))
    }

    fn of(f: impl Fn(V3) -> V3, at: V3) -> Self {
        Self { axes: [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]].map(f), at }
    }

    /// `inner` as it is seen from outside of this one.
    fn with(&self, inner: &Pose) -> Self {
        Self { axes: inner.axes.map(|a| self.turn(a)), at: self.out(inner.at) }
    }
}

/// Something that turns and weighs little enough to feel a marble: the shaft of a belt, or a catapult.
#[derive(Clone, Copy, Default)]
struct Turner {
    speed: f64,
    lazy: f64,
}

/// One place where a marble touches something.
struct Touch {
    key: (u32, u32),
    a: usize,
    /// The other marble.
    b: Option<usize>,
    /// The piece of the frame.
    piece: Option<usize>,
    /// Towards the marble, and where it is.
    n: V3,
    at: V3,
    /// Metres that are left between them.
    gap: f64,
    /// How fast the surface moves there, without what turns, and how much more for each unit of what does.
    vel: V3,
    turner: Option<(usize, V3)>,
    grip: f64,
    bounce: f64,
    roll: f64,
    aim: f64,
    masses: (f64, f64),
    push: f64,
    drag: V3,
}

/// Something found near a marble: the way out, metres outside, and how fast the surface goes there when what
/// drives it turns by one.
type Near = (V3, f64, V3);

impl Form {
    /// Its middle, and how far it reaches from there.
    fn ball(&self) -> (V3, f64) {
        match self {
            Form::Rod { a, b, r } => (mul(add(*a, *b), 0.5), len(sub(*a, *b)) / 2.0 + r),
            Form::Arc { at, up, from, rise, r, .. } => (add(*at, mul(*up, rise / 2.0)), len(*from).hypot(rise / 2.0) + r),
            Form::Bowl { at, up, a, b, r } => {
                let half = (a[1] - b[1]).abs() / 2.0;
                (add(*at, mul(*up, (a[1] + b[1]) / 2.0)), half.hypot(a[0].max(b[0])) + r)
            }
            Form::Box { at, size, .. } => (*at, len(*size) / 2.0),
            Form::Belt { at, long, wide, r, high, .. } => (*at, (long + r + high).hypot(*wide)),
        }
    }

    /// What of it is nearest to a point. `turned` is how far its shaft has.
    fn near(&self, p: V3, reach: f64, turned: f64, out: &mut Vec<Near>) {
        match self {
            Form::Rod { a, b, r } => {
                let d = sub(*b, *a);
                let on = add(*a, mul(d, (dot(sub(p, *a), d) / dot(d, d)).clamp(0.0, 1.0)));
                let off = sub(p, on);
                out.push((unit(off), len(off) - r, [0.0; 3]));
            }
            Form::Arc { at, up, from, angle, rise, r } => {
                let big = len(*from);
                let (x, y) = (mul(*from, 1.0 / big), cross(*up, mul(*from, 1.0 / big)));
                let d = sub(p, *at);
                let middle = angle / 2.0;
                let a = dot(d, y).atan2(dot(d, x));
                // The turn that is nearest to the bend's middle, and then a little along the slope.
                let a = middle + (a - middle + PI).rem_euclid(TAU) - PI;
                let climb = rise / angle;
                let way = |a: f64| add(mul(add(mul(y, a.cos()), mul(x, -a.sin())), big), mul(*up, climb));
                let on = |a: f64| add(mul(add(mul(x, a.cos()), mul(y, a.sin())), big), mul(*up, climb * a));
                let t = way(a);
                let a = (a + dot(sub(d, on(a)), t) / dot(t, t)).clamp(angle.min(0.0), angle.max(0.0));
                let off = sub(d, on(a));
                out.push((unit(off), len(off) - r, [0.0; 3]));
            }
            Form::Bowl { at, up, a, b, r } => {
                let d = sub(p, *at);
                let h = dot(d, *up);
                let flat = sub(d, mul(*up, h));
                let far = len(flat);
                let side = if far > 1e-9 { mul(flat, 1.0 / far) } else { across(*up) };
                let line = [b[0] - a[0], b[1] - a[1]];
                let t = ((far - a[0]) * line[0] + (h - a[1]) * line[1]) / (line[0] * line[0] + line[1] * line[1]);
                let t = t.clamp(0.0, 1.0);
                let off = [far - a[0] - line[0] * t, h - a[1] - line[1] * t];
                let gap = off[0].hypot(off[1]).max(1e-9);
                out.push((add(mul(side, off[0] / gap), mul(*up, off[1] / gap)), gap - r, [0.0; 3]));
            }
            Form::Box { at, size, turn } => {
                let q = Quat(*turn);
                let l = q.unrotate(sub(p, *at));
                let h = size.map(|s| s / 2.0);
                let d = [0, 1, 2].map(|i| l[i] - l[i].clamp(-h[i], h[i]));
                let gap = len(d);
                if gap > 1e-9 {
                    out.push((q.rotate(mul(d, 1.0 / gap)), gap, [0.0; 3]));
                } else {
                    let i = (0..3).min_by(|&a, &b| (h[a] - l[a].abs()).total_cmp(&(h[b] - l[b].abs()))).unwrap();
                    let mut n = [0.0; 3];
                    n[i] = if l[i] < 0.0 { -1.0 } else { 1.0 };
                    out.push((q.rotate(n), l[i].abs() - h[i], [0.0; 3]));
                }
            }
            Form::Belt { at, along, up, long, wide, r, cleats, high, way, .. } => {
                let d = sub(p, *at);
                let (z, y) = (dot(d, *along), dot(d, *up));
                if dot(d, cross(*up, *along)).abs() > wide + reach {
                    return;
                }
                let flat = |a: [f64; 2]| add(mul(*along, a[0]), mul(*up, a[1]));
                let off = [z - z.clamp(-long, *long), y];
                let gap = off[0].hypot(off[1]).max(1e-9);
                if gap > r + high + reach + NEAR {
                    return;
                }
                let n = [off[0] / gap, off[1] / gap];
                out.push((flat(n), gap - r, mul(flat([n[1], -n[0]]), r * way)));
                let round = 4.0 * long + TAU * r;
                for k in 0..*cleats {
                    let s = (turned * r * way + round * k as f64 / *cleats as f64).rem_euclid(round);
                    let bend = PI * r;
                    // Where it stands on the loop, and which way it points.
                    let (foot, n, bent) = if s < 2.0 * long {
                        ([s - long, 0.0], [0.0, 1.0], false)
                    } else if s < 2.0 * long + bend {
                        let a = (s - 2.0 * long) / r;
                        ([*long, 0.0], [a.sin(), a.cos()], true)
                    } else if s < 4.0 * long + bend {
                        ([3.0 * long + bend - s, 0.0], [0.0, -1.0], false)
                    } else {
                        let a = (s - 4.0 * long - bend) / r;
                        ([-long, 0.0], [-a.sin(), -a.cos()], true)
                    };
                    let l = [z - foot[0], y - foot[1]];
                    let up = (l[0] * n[0] + l[1] * n[1]).clamp(*r, r + high);
                    let off = [l[0] - n[0] * up, l[1] - n[1] * up];
                    let gap = off[0].hypot(off[1]).max(1e-9);
                    if gap < reach + 0.002 {
                        let speed = way * if bent { up } else { *r };
                        out.push((flat([off[0] / gap, off[1] / gap]), gap - 0.001, mul(flat([n[1], -n[0]]), speed)));
                    }
                }
            }
        }
    }
}

/// All marbles on a frame, and what moves them.
#[derive(Default)]
pub struct Run {
    pub def: RunDef,
    pub marbles: Vec<Marble>,
    pub springs: Vec<Spring>,
    balls: Vec<(V3, f64)>,
    /// How the touches of the last step pushed, by what touched what.
    kept: Vec<((u32, u32), f64, V3)>,
    touches: Vec<Touch>,
    /// The loudest click since somebody asked: where, and at how many metres a second.
    click: Option<(V3, f64)>,
    /// How loud they roll, evened out.
    hum: f64,
    quiet: bool,
}

impl Run {
    pub fn new(def: RunDef) -> Self {
        Self { balls: def.tracks.iter().map(|t| t.form.ball()).collect(), springs: vec![Spring::default(); def.springs.len()], def, ..Default::default() }
    }

    /// Takes over what was on the frame before it was changed.
    pub fn follow_on(&mut self, from: &Run) {
        self.marbles = from.marbles.clone();
        for (s, d) in self.springs.iter_mut().zip(&self.def.springs) {
            if let Some(i) = from.def.springs.iter().position(|o| o.id == d.id) {
                *s = Spring { pulled: false, ..from.springs[i] };
            }
        }
    }

    /// The frame was put somewhere else, and they go along.
    pub fn carry(&mut self, from: (V3, Quat), to: (V3, Quat)) {
        for m in &mut self.marbles {
            m.at = add(to.0, to.1.rotate(from.1.unrotate(sub(m.at, from.0))));
            m.vel = [0.0; 3];
            m.spin = [0.0; 3];
            m.track.clear();
        }
        self.kept.clear();
        for s in &mut self.springs {
            s.pulled = false;
        }
    }

    /// Whether nothing of it moves.
    pub fn quiet(&self) -> bool {
        self.quiet
    }

    pub fn click(&mut self) -> Option<(V3, f64)> {
        self.click.take()
    }

    pub fn hum(&self) -> f64 {
        self.hum
    }

    pub fn remember(&mut self) {
        for m in &mut self.marbles {
            m.track.push_back((m.at, m.turn));
            if m.track.len() > TRACK {
                m.track.pop_front();
            }
        }
    }

    /// Where a marble was so many milliseconds ago.
    pub fn was(&self, m: &Marble, ago: usize) -> (V3, Quat) {
        let n = m.track.len();
        if n == 0 { (m.at, m.turn) } else { m.track[(n - 1).saturating_sub(ago)] }
    }

    /// Pulls a catapult back, as far as it goes. The latch holds it there, if it is closed.
    pub fn pull(&mut self, spring: usize) {
        if let Some(s) = self.springs.get_mut(spring) {
            s.pulled = !s.caught;
        }
    }

    /// Opens a latch by hand.
    pub fn let_go(&mut self, spring: usize) {
        if let Some(s) = self.springs.get_mut(spring) {
            s.caught = false;
        }
    }

    fn step(&mut self, c: &mut Craft, drive: &mut dyn Drive, force: &mut V3, torque: &mut V3) {
        for (s, d) in self.springs.iter_mut().zip(&self.def.springs) {
            let open = d.latch.and_then(|p| drive.servo(p)).is_some_and(|deg| (deg > d.opens) != d.below);
            s.caught &= !open;
            if s.pulled && s.angle >= d.back {
                (s.pulled, s.caught, s.angle, s.rate) = (false, !open, d.back, 0.0);
            }
        }
        let tip = |s: &Spring, d: &SpringDef| s.rate.abs() * len(d.off) * 3.0;
        let top = self.marbles.iter().map(|m| len(m.vel)).chain(self.springs.iter().zip(&self.def.springs).map(|(s, d)| tip(s, d))).fold(0.0, f64::max);
        let parts = (top * DT / 0.002).ceil().clamp(1.0, 10.0);
        let was: Vec<f64> = self.springs.iter().map(|s| s.angle).collect();
        let rates: Vec<f64> = self.springs.iter().map(|s| s.rate).collect();
        for _ in 0..parts as usize {
            self.move_on(c, DT / parts, force, torque);
        }
        // What an arm gets faster by, the frame gets the other way.
        for (i, d) in self.def.springs.iter().enumerate() {
            let go = |angle: f64, rate: f64| mul(cross(d.axis, swing(d.off, d.axis, angle)), rate * d.mass);
            let s = &self.springs[i];
            let f = mul(sub(go(was[i], rates[i]), go(s.angle, s.rate)), 1.0 / DT);
            let t = mul(d.axis, d.inertia * (rates[i] - s.rate) / DT);
            if (dot(f, f) + dot(t, t)) > 0.0 && !s.pulled {
                c.shove(d.piece, d.pivot, f, t, force, torque);
            }
        }
        self.quiet = self.marbles.iter().all(|m| len(m.vel) < 0.004) && self.springs.iter().all(|s| s.rate.abs() < 0.01 && !s.pulled);
        let rolls: f64 = self.touches.iter().filter(|t| t.b.is_none() && t.push > 0.0).map(|t| len(self.marbles[t.a].vel).min(1.5)).sum();
        self.hum += (rolls / 2.0 - self.hum) * 0.02;
        self.look(c, drive);
    }

    /// Tells the sensors what is in front of them.
    fn look(&self, c: &Craft, drive: &mut dyn Drive) {
        let (at, turn) = (c.origin(), c.turn);
        let here: Vec<V3> = if self.def.beams.is_empty() && self.def.eyes.is_empty() { Vec::new() } else { self.marbles.iter().map(|m| turn.unrotate(sub(m.at, at))).collect() };
        for b in &self.def.beams {
            let d = sub(b.b, b.a);
            let cut = here.iter().zip(&self.marbles).any(|(p, m)| {
                let on = add(b.a, mul(d, (dot(sub(*p, b.a), d) / dot(d, d)).clamp(0.0, 1.0)));
                len(sub(*p, on)) < m.r * 0.95
            });
            drive.sees(b.part, [cut as u8 as f64, 0.0, 0.0, 0.0]);
        }
        for e in &self.def.eyes {
            // The nearest one in front of it, with how much of its light comes back.
            let mut best = [0.0; 4];
            for (p, m) in here.iter().zip(&self.marbles) {
                let d = sub(*p, e.at);
                let ahead = dot(d, e.out);
                let aside = len(sub(d, mul(e.out, ahead)));
                let near = (ahead - m.r).max(0.0);
                let share = (1.0 - aside / m.r).clamp(0.0, 1.0) / (1.0 + (near / 0.012).powi(2));
                if ahead > 0.0 && share > best[3] {
                    best = [m.tint[0] * share, m.tint[1] * share, m.tint[2] * share, share];
                }
            }
            drive.sees(e.part, best);
        }
    }

    fn move_on(&mut self, c: &mut Craft, h: f64, force: &mut V3, torque: &mut V3) {
        for m in &mut self.marbles {
            let wind = sub(m.vel, c.wind);
            let air = mul(wind, -0.5 * 1.2 * 0.47 * PI * m.r * m.r * len(wind) / m.mass);
            m.vel = add(m.vel, mul(add([0.0, -G, 0.0], air), h));
        }
        let n = self.springs.len();
        let mut turners = vec![Turner::default(); n + c.shafts.len()];
        for (i, d) in self.def.springs.iter().enumerate() {
            let s = &mut self.springs[i];
            if s.caught || s.pulled {
                s.rate = if s.pulled { HAND.min((d.back - s.angle) / h) } else { 0.0 };
                turners[i] = Turner { speed: s.rate, lazy: 0.0 };
                continue;
            }
            let off = sub(d.hook, d.pivot);
            let now = swing(off, d.axis, s.angle);
            let line = sub(sub(d.post, d.pivot), now);
            let give = if s.rate < 0.0 { 1.0 - d.loss } else { 1.0 };
            let pull = d.k * (len(line) - d.free).max(0.0) * give;
            let falls = c.turn.unrotate([0.0, -G * d.mass, 0.0]);
            let t = dot(d.axis, add(cross(now, mul(unit(line), pull)), cross(swing(d.off, d.axis, s.angle), falls)));
            s.rate += t / d.inertia * h;
            if s.angle <= 0.0 && s.rate < 0.0 {
                s.rate = 0.0;
            }
            turners[i] = Turner { speed: s.rate, lazy: 1.0 / d.inertia };
        }
        for (i, s) in c.shafts.iter().enumerate() {
            turners[n + i] = Turner { speed: s.speed - dot(c.shaft_axis(i), c.spin), lazy: 1.0 / s.inertia.max(1e-7) };
        }
        let before = turners.clone();
        if !self.marbles.is_empty() {
            self.find(c, h);
            self.solve(&mut turners, h);
        }
        for (i, d) in self.def.springs.iter().enumerate() {
            let s = &mut self.springs[i];
            s.rate = turners[i].speed;
            s.angle += s.rate * h;
            if s.angle < 0.0 {  // it hits its stop
                s.angle = 0.0;
                if s.rate < -1.0 {
                    let at = c.turn.rotate(d.pivot);
                    self.click = louder(self.click, (add(c.origin(), at), s.rate.abs() * 0.12));
                }
                s.rate = if s.rate < -1.0 { -0.2 * s.rate } else { 0.0 };
            }
            s.angle = s.angle.min(d.back);
        }
        for (i, s) in c.shafts.iter_mut().enumerate() {
            s.speed += turners[n + i].speed - before[n + i].speed;
        }
        let (origin, turn) = (c.origin(), c.turn);
        let touches = std::mem::take(&mut self.touches);
        for t in &touches {
            if let (Some(piece), true) = (t.piece, t.push > 0.0) {
                let j = turn.unrotate(mul(add(mul(t.n, t.push), t.drag), -1.0 / DT));
                c.shove(piece, turn.unrotate(sub(t.at, origin)), j, [0.0; 3], force, torque);
            }
        }
        for m in &mut self.marbles {
            m.at = add(m.at, mul(m.vel, h));
            m.turn = m.turn.turned(m.turn.unrotate(m.spin), h);
        }
        for t in &touches {
            let deep = -t.gap - SLACK;
            if deep > 0.0 {
                let by = mul(t.n, (deep * 0.2).min(0.0005) * if t.b.is_some() { 0.5 } else { 1.0 });
                self.marbles[t.a].at = add(self.marbles[t.a].at, by);
                if let Some(b) = t.b {
                    self.marbles[b].at = sub(self.marbles[b].at, by);
                }
            }
        }
        self.kept.clear();
        self.kept.extend(touches.iter().filter(|t| t.push > 0.0).map(|t| (t.key, t.push / h, mul(t.drag, 1.0 / h))));
        self.kept.sort_unstable_by_key(|k| k.0);
        self.touches = touches;
    }

    /// Finds out what every marble touches.
    fn find(&mut self, c: &Craft, h: f64) {
        self.touches.clear();
        let world = Pose::of(|e| c.turn.rotate(e), c.origin());
        let arms: Vec<Pose> = (0..c.arms.len()).map(|i| world.with(&Pose::of(|e| c.pointed(Some(i), e), c.moved(Some(i), [0.0; 3])))).collect();
        let springs: Vec<Pose> = self.def.springs.iter().zip(&self.springs).map(|(d, s)| {
            let turn = |e| swing(e, d.axis, s.angle);
            world.with(&Pose::of(turn, sub(d.pivot, turn(d.pivot))))
        }).collect();
        let moves = |at: V3| add(c.vel, cross(c.spin, sub(at, c.at)));
        let mut near: Vec<Near> = Vec::new();
        for (a, m) in self.marbles.iter().enumerate() {
            let mut last = (None, None, world.back(m.at));
            for (i, t) in self.def.tracks.iter().enumerate() {
                let pose = match (t.arm, t.spring) {
                    (Some(k), _) => &arms[k],
                    (_, Some(k)) => &springs[k],
                    _ => &world,
                };
                if (t.arm, t.spring) != (last.0, last.1) {
                    last = (t.arm, t.spring, pose.back(m.at));
                }
                let (middle, reach) = self.balls[i];
                let d = sub(last.2, middle);
                if dot(d, d) > (reach + m.r + NEAR).powi(2) {
                    continue;
                }
                let shaft = if let Form::Belt { shaft, .. } = t.form { shaft } else { None };
                near.clear();
                t.form.near(last.2, m.r, shaft.map_or(0.0, |s| c.shafts[s].angle), &mut near);
                for (k, (n, gap, goes)) in near.iter().enumerate() {
                    if gap - m.r > NEAR + dot(m.vel, m.vel).sqrt() * h {
                        continue;
                    }
                    let n = pose.turn(*n);
                    let at = sub(m.at, mul(n, m.r));
                    let mut vel = moves(at);
                    if let Some(arm) = t.arm {
                        vel = add(vel, world.turn(c.waved(Some(arm), world.back(at))));
                    }
                    let turner = match (t.spring, shaft) {
                        (Some(s), _) => {
                            let d = &self.def.springs[s];
                            Some((s, cross(world.turn(d.axis), sub(at, world.out(d.pivot)))))
                        }
                        (_, Some(s)) => Some((self.springs.len() + s, pose.turn(*goes))),
                        _ => None,
                    };
                    self.touches.push(Touch {
                        key: (m.id, (i as u32) << 6 | k as u32), a, b: None, piece: Some(t.piece), n, at, gap: gap - m.r, vel, turner,
                        grip: t.grip, bounce: t.bounce, roll: ROLL, aim: 0.0, masses: (0.0, 0.0), push: 0.0, drag: [0.0; 3],
                    });
                }
            }
            for s in &c.solids {
                if len(sub(m.at, s.at)) > s.reach() + 0.05 {
                    continue;
                }
                let (n, gap) = s.nearest(m.at);
                if gap - m.r > NEAR + len(m.vel) * h || gap < -0.05 {
                    continue;
                }
                let at = sub(m.at, mul(n, m.r));
                let ground: Ground = c.ground_at(s, at);
                self.touches.push(Touch {
                    key: (m.id, 1 << 31 | (s.key as u32 & 0x3fff_ffff)), a, b: None, piece: None, n, at, gap: gap - m.r, vel: s.vel, turner: None,
                    grip: ground.grip() * 0.7, bounce: [0.6, 0.15, 0.2, 0.45, 0.4][ground as usize], roll: ROLLS[ground as usize],
                    aim: 0.0, masses: (0.0, 0.0), push: 0.0, drag: [0.0; 3],
                });
            }
            for (b, o) in self.marbles.iter().enumerate().skip(a + 1) {
                let d = sub(m.at, o.at);
                let reach = m.r + o.r + NEAR + len(sub(m.vel, o.vel)) * h;
                if dot(d, d) > reach * reach {
                    continue;
                }
                let n = unit(d);
                self.touches.push(Touch {
                    key: (m.id, 1 << 30 | o.id), a, b: Some(b), piece: None, n, at: sub(m.at, mul(n, m.r)), gap: len(d) - m.r - o.r, vel: [0.0; 3], turner: None,
                    grip: GLASS.0, bounce: GLASS.1, roll: 0.0, aim: 0.0, masses: (0.0, 0.0), push: 0.0, drag: [0.0; 3],
                });
            }
        }
    }

    /// Finds the pushes that keep marbles out of things and out of each other. What touches can't make energy: should
    /// a tangle of marbles come out faster than it went in, it is worked out again without any bounce.
    fn solve(&mut self, turners: &mut [Turner], h: f64) {
        let mut touches = std::mem::take(&mut self.touches);
        let first: Vec<(V3, V3)> = self.marbles.iter().map(|m| (m.vel, m.spin)).collect();
        let speeds: Vec<f64> = turners.iter().map(|t| t.speed).collect();
        let before: Vec<V3> = touches.iter().map(|t| slide(&self.marbles, turners, t)).collect();
        for (t, v) in touches.iter_mut().zip(&before) {
            let v = dot(*v, t.n);
            t.aim = if v < -0.1 && t.gap + v * h < 0.0 { -t.bounce * v } else { -t.gap.max(0.0) / h };
            if v < -0.12 && t.gap + v * h < 0.0 {
                self.click = louder(self.click, (t.at, -v));
            }
            let other = t.b.map_or(0.0, |b| 1.0 / self.marbles[b].mass);
            let m = &self.marbles[t.a];
            let (mut n, mut s) = (1.0 / m.mass + other, 3.5 / m.mass + 3.5 * other);
            if let Some((i, lever)) = t.turner {
                let along = dot(lever, t.n);
                n += along * along * turners[i].lazy;
                s += dot(lever, lever) * turners[i].lazy;
            }
            t.masses = (1.0 / n, 1.0 / s);
        }
        let ms = &mut self.marbles;
        for t in &mut touches {
            if let Ok(i) = self.kept.binary_search_by_key(&t.key, |k| k.0) {
                let (_, push, drag) = self.kept[i];
                t.push = push * h * 0.9;
                t.drag = mul(sub(drag, mul(t.n, dot(drag, t.n))), h * 0.9);
                give(ms, turners, t, add(mul(t.n, t.push), t.drag));
            }
        }
        work_out(ms, turners, &mut touches);
        let lost: f64 = touches.iter().zip(&before).map(|(t, v)| {
            let j = add(mul(t.n, t.push), t.drag);
            -0.5 * dot(j, add(*v, slide(ms, turners, t)))
        }).sum();
        if lost < 0.0 {
            for (m, (vel, spin)) in ms.iter_mut().zip(first) {
                (m.vel, m.spin) = (vel, spin);
            }
            for (t, speed) in turners.iter_mut().zip(speeds) {
                t.speed = speed;
            }
            for t in &mut touches {
                (t.push, t.drag, t.aim) = (0.0, [0.0; 3], t.aim.min(0.0));
            }
            work_out(ms, turners, &mut touches);
        }
        for t in &touches {
            if t.roll > 0.0 && t.push > 0.0 {
                let m = &mut ms[t.a];
                let less = t.roll * t.push * m.lazy();
                m.spin = mul(m.spin, (1.0 - less / len(m.spin).max(1e-9)).max(0.0));
            }
        }
        self.touches = touches;
    }
}

fn work_out(ms: &mut [Marble], turners: &mut [Turner], touches: &mut [Touch]) {
    for _ in 0..ROUNDS {
        for t in touches.iter_mut() {
            let v = dot(slide(ms, turners, t), t.n);
            let push = (t.push + (t.aim - v) * t.masses.0).max(0.0);
            let more = push - t.push;
            t.push = push;
            give(ms, turners, t, mul(t.n, more));
            let v = slide(ms, turners, t);
            let along = sub(v, mul(t.n, dot(v, t.n)));
            let want = sub(t.drag, mul(along, t.masses.1));
            let most = t.grip * t.push;
            let drag = mul(want, (most / len(want).max(1e-15)).min(1.0));
            let more = sub(drag, t.drag);
            t.drag = drag;
            give(ms, turners, t, more);
        }
    }
}

fn louder(was: Option<(V3, f64)>, now: (V3, f64)) -> Option<(V3, f64)> {
    Some(was.filter(|w| w.1 > now.1).unwrap_or(now))
}

/// How fast a marble's surface moves against what it touches.
fn slide(ms: &[Marble], turners: &[Turner], t: &Touch) -> V3 {
    let m = &ms[t.a];
    let own = sub(m.vel, mul(cross(m.spin, t.n), m.r));
    let other = match (t.b, t.turner) {
        (Some(b), _) => add(ms[b].vel, mul(cross(ms[b].spin, t.n), ms[b].r)),
        (_, Some((i, lever))) => add(t.vel, mul(lever, turners[i].speed)),
        _ => t.vel,
    };
    sub(own, other)
}

/// Pushes a marble, and what it touches the other way.
fn give(ms: &mut [Marble], turners: &mut [Turner], t: &Touch, j: V3) {
    let m = &mut ms[t.a];
    m.vel = add(m.vel, mul(j, 1.0 / m.mass));
    m.spin = sub(m.spin, mul(cross(t.n, j), m.r * m.lazy()));
    if let Some(b) = t.b {
        let o = &mut ms[b];
        o.vel = sub(o.vel, mul(j, 1.0 / o.mass));
        o.spin = sub(o.spin, mul(cross(t.n, j), o.r * o.lazy()));
    } else if let Some((i, lever)) = t.turner {
        turners[i].speed -= dot(lever, j) * turners[i].lazy;
    }
}

impl Craft {
    /// A millisecond of everything that rolls on it.
    pub(super) fn roll(&mut self, drive: &mut dyn Drive, force: &mut V3, torque: &mut V3) {
        if self.run.marbles.is_empty() && self.run.def.springs.is_empty() && self.run.def.beams.is_empty() && self.run.def.eyes.is_empty() {
            self.run.quiet = true;
            return;
        }
        let mut run = std::mem::take(&mut self.run);
        run.step(self, drive, force, torque);
        self.run = run;
    }
}
