//! Rockets of one or more stages. In a bottle, compressed air pushes a liquid, then itself, out of
//! the neck; a cardboard tube has a hobby motor in it. Fins and weight decide whether it flies or
//! tumbles. Body axis +Y points to the nose, as in Godot.

use crate::devices::Noise;

pub const DT: f64 = 1e-3;
const G: f64 = 9.81;
const GAMMA: f64 = 1.4;
const R_AIR: f64 = 287.05;
const P_ATM: f64 = 100_600.0;

pub type V3 = [f64; 3];

pub(crate) fn add(a: V3, b: V3) -> V3 {
    [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
}
pub(crate) fn sub(a: V3, b: V3) -> V3 {
    [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
}
pub(crate) fn mul(a: V3, k: f64) -> V3 {
    [a[0] * k, a[1] * k, a[2] * k]
}
pub(crate) fn dot(a: V3, b: V3) -> f64 {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}
pub(crate) fn cross(a: V3, b: V3) -> V3 {
    [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
}
pub(crate) fn len(a: V3) -> f64 {
    dot(a, a).sqrt()
}

/// Unit quaternion, x y z w.
#[derive(Clone, Copy, Debug)]
pub struct Quat(pub [f64; 4]);

impl Quat {
    pub fn rotate(self, v: V3) -> V3 {
        let u = [self.0[0], self.0[1], self.0[2]];
        let t = mul(cross(u, v), 2.0);
        add(add(v, mul(t, self.0[3])), cross(u, t))
    }

    pub fn unrotate(self, v: V3) -> V3 {
        let [x, y, z, w] = self.0;
        Quat([-x, -y, -z, w]).rotate(v)
    }

    /// Turns by the body-frame rate `w` for `dt`.
    pub(crate) fn turned(self, w: V3, dt: f64) -> Self {
        let [x, y, z, s] = self.0;
        let h = dt / 2.0;
        let q = [
            x + h * (s * w[0] + y * w[2] - z * w[1]),
            y + h * (s * w[1] + z * w[0] - x * w[2]),
            z + h * (s * w[2] + x * w[1] - y * w[0]),
            s + h * (-x * w[0] - y * w[1] - z * w[2]),
        ];
        let n = q.iter().map(|v| v * v).sum::<f64>().sqrt();
        Quat(q.map(|v| v / n))
    }
}

/// What a bottle is filled with.
#[derive(Clone, Copy, Debug)]
pub struct Liquid {
    /// kg/m^3.
    pub density: f64,
    /// Share of the ideal speed at which it leaves the neck: thick liquids are slower.
    pub flow: f64,
    /// Share of air in what leaves the neck, for a liquid that foams.
    pub foam: f64,
}

pub const WATER: Liquid = Liquid { density: 997.0, flow: 0.97, foam: 0.0 };

/// A hobby rocket motor.
#[derive(Clone, Debug)]
pub struct Motor {
    /// Thrust in N at times in s, from 0 to 0.
    pub curve: Vec<(f64, f64)>,
    pub propellant: f64,
    /// Mass of the empty case.
    pub case: f64,
    pub length: f64,
    /// Seconds from burnout until its small charge pushes the nose off.
    pub delay: f64,
}

impl Motor {
    fn thrust(&self, t: f64) -> f64 {
        let i = self.curve.partition_point(|p| p.0 <= t);
        if i == 0 || i == self.curve.len() {
            return 0.0;
        }
        let ((t0, a), (t1, b)) = (self.curve[i - 1], self.curve[i]);
        a + (b - a) * (t - t0) / (t1 - t0)
    }

    pub fn impulse(&self) -> f64 {
        self.curve.windows(2).map(|w| (w[1].0 - w[0].0) * (w[0].1 + w[1].1) / 2.0).sum()
    }

    fn burn(&self) -> f64 {
        self.curve.last().map_or(0.0, |p| p.0)
    }
}

/// A fin of the player's own printing, see `printed.rs`. In metres and kg.
#[derive(Clone, Copy, Debug, Default)]
pub struct Fin {
    /// Of one of them.
    pub mass: f64,
    /// Where its middle is, above the lower end of its root.
    pub centre: f64,
    pub span: f64,
    /// Of one side, m^2.
    pub area: f64,
    /// How far its tip leans back.
    pub sweep: f64,
    /// Where the wind pushes on it: above the lower end of its root, and how far out.
    pub lift: f64,
    pub reach: f64,
    /// Drag area, m^2.
    pub drag: f64,
    /// The speed in m/s at which it starts to flutter, and the bending in N m that its root stands.
    pub flutter: f64,
    pub holds: f64,
    /// Where the lower end of its root is glued on, above the nozzle of its stage.
    pub foot: f64,
}

/// What the player has printed for the front of the rocket: a nose cone, a bay, or both.
#[derive(Clone, Copy, Debug, Default)]
pub struct Front {
    pub mass: f64,
    /// Above the stage below: its middle, where the wind pushes on it, and where the board sits.
    pub centre: f64,
    pub lift: f64,
    pub board: f64,
    /// How blunt it is, from 0 to 1.
    pub blunt: f64,
    /// What one sees of a straight bay from the side, m^2.
    pub side: f64,
}

#[derive(Clone, Debug)]
pub struct Stage {
    pub length: f64,
    pub diameter: f64,
    /// Mass of the empty bottle or tube, kg.
    pub shell: f64,
    /// In litres; a tube holds nothing.
    pub volume: f64,
    pub liquid: Liquid,
    pub fill: f64,
    /// Gauge pressure in bar.
    pub pressure: f64,
    pub nozzle_mm: f64,
    pub fins: u32,
    /// 1 is a fin of 9 by 10 cm.
    pub fin_scale: f64,
    /// Printed ones instead.
    pub fin: Option<Fin>,
    pub motor: Option<Motor>,
    /// Seconds from the end of its push until the stage above lets go of it.
    pub wait: f64,
}

impl Default for Stage {
    /// A 2 litre bottle, a third full.
    fn default() -> Self {
        Self {
            length: 0.34,
            diameter: 0.11,
            shell: 0.048,
            volume: 2.0,
            liquid: WATER,
            fill: 0.6,
            pressure: 5.0,
            nozzle_mm: 21.5,
            fins: 3,
            fin_scale: 1.0,
            fin: None,
            motor: None,
            wait: 0.0,
        }
    }
}

/// Something strapped to the outside, like a camera.
#[derive(Clone, Copy, Debug, Default)]
pub struct Load {
    /// kg.
    pub mass: f64,
    /// Where its middle is: above the lowest nozzle, and off the axis on both sides.
    pub at: V3,
    /// What the air meets of it, m^2.
    pub area: f64,
}

#[derive(Clone, Debug)]
pub struct Design {
    /// From the ground up.
    pub stages: Vec<Stage>,
    pub loads: Vec<Load>,
    /// Length of the nose cone; 0 for none.
    pub nose: f64,
    /// Printed, instead of the usual cone.
    pub front: Option<Front>,
    /// Electronics and ballast in the nose, kg.
    pub payload: f64,
    /// Diameter of the parachute in metres; 0 for none.
    pub chute: f64,
}

impl Default for Design {
    fn default() -> Self {
        Self { stages: vec![Stage::default()], loads: Vec::new(), nose: 0.16, front: None, payload: 0.0, chute: 0.0 }
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Phase {
    Pad,
    Water,
    Air,
    Burn,
    Coast,
    Down,
}

/// What is left in a stage.
#[derive(Clone, Copy, Debug, Default)]
struct Tank {
    liquid: f64,
    air: f64,
    temp: f64,
    /// Seconds since its motor was lit, and the impulse it has given.
    lit: f64,
    given: f64,
}

pub struct Rocket {
    pub d: Design,
    tanks: Vec<Tank>,
    pub phase: Phase,
    /// The point it turns about: `anchor` above the lowest nozzle.
    pub pos: V3,
    anchor: f64,
    pub vel: V3,
    pub rot: Quat,
    pub spin: V3,
    /// As the windsock shows it, 4 m up; higher it blows harder, and never evenly.
    pub wind: V3,
    gust: V3,
    noise: Noise,
    /// No gusts, for a forecast.
    calm: bool,
    /// What an accelerometer in the nose feels, m/s^2, body axes.
    pub felt: V3,
    pub chute_open: bool,
    /// It was opened at a speed that no cloth stands.
    pub chute_torn: bool,
    /// Parachute drag builds up as it fills.
    fill: f64,
    pub max_height: f64,
    pub time: f64,
    /// Seconds since the last push ended.
    coasting: f64,
    ejected: bool,
    start: V3,
    on_rail: bool,
    /// Stages that have dropped off, each now flying by itself. The caller takes them.
    pub dropped: Vec<Rocket>,
    /// Printed fins that have broken off, as (stage from below, which of its fins). The caller takes them.
    pub lost: Vec<(usize, usize)>,
    /// For each stage, how strong each of its printed fins is against the average, and None where one is missing.
    tough: Vec<Vec<Option<f64>>>,
    /// Seconds that they have fluttered.
    shaking: f64,
    /// Nothing breaks, for a forecast.
    sturdy: bool,
    /// What isn't quite the same in any two flights, in radians: how straight the nozzle lets go,
    /// and how straight the fins stand after the last landing.
    skew: V3,
    trim: V3,
    cant: f64,
}

/// What the workbench says about a design before it flies.
#[derive(Clone, Debug, Default)]
pub struct Forecast {
    pub height: f64,
    pub speed: f64,
    pub time: f64,
    pub peak_g: f64,
    /// How fast it hits the ground, with the parachute if it has one.
    pub landing: f64,
    /// Speed when it leaves the launch tube or rail.
    pub exit: f64,
    /// Seconds from the end of the last push to the top.
    pub coast: f64,
    /// How fast it is when its motor's charge goes off; 0 without a motor.
    pub eject: f64,
    /// Seconds each stage pushes, from the ground up.
    pub pushes: Vec<f64>,
}

/// Seconds an igniter takes.
const IGNITION: f64 = 0.12;
/// Opened faster than this, a parachute tears.
const TEAR: f64 = 50.0;
/// The ring that holds the stage above, and lets go of it.
const COUPLER: f64 = 0.03;

/// What is left of the loads, as seen from `seam`, when everything below it is gone.
fn above(loads: &[Load], seam: f64) -> Vec<Load> {
    loads.iter().filter(|l| l.at[1] >= seam).map(|l| Load { at: sub(l.at, [0.0, seam, 0.0]), ..*l }).collect()
}

/// A lump of a rocket: mass, where its middle is, and how long it is.
type Lump = (f64, f64, f64);

impl Rocket {
    /// Stands with its lowest nozzle at `at`.
    pub fn new(d: Design, at: V3, rot: Quat, wind: V3, seed: u64) -> Self {
        let mut n = Noise::new(seed);
        let temp = 293.0;
        let tanks = d
            .stages
            .iter()
            .map(|s| {
                // The gauge isn't exact, the air may still be warm from the pump, and some water
                // runs out while the rocket is put on the pad.
                let p = P_ATM + s.pressure * 1e5 * (1.0 + 0.025 * n.normal());
                let fill = s.fill.min(s.volume) * (1.0 - 0.04 * n.uniform());
                let air = (s.volume - fill).max(0.0) * 1e-3;
                Tank { liquid: fill * 1e-3 * s.liquid.density, air: p * air / (R_AIR * temp), temp, ..Default::default() }
            })
            .collect();
        let mut own = Noise::new(seed ^ 0xF175);
        let tough = d.stages.iter().map(|s| (0..if s.fin.is_some() { s.fins } else { 0 }).map(|_| Some(1.0 + 0.04 * own.normal().clamp(-2.0, 2.0))).collect()).collect();
        let mut r = Self {
            tanks,
            tough,
            lost: Vec::new(),
            shaking: 0.0,
            sturdy: false,
            gust: [0.0; 3],
            phase: Phase::Pad,
            pos: at,
            anchor: 0.0,
            vel: [0.0; 3],
            rot,
            spin: [0.0; 3],
            wind,
            felt: rot.unrotate([0.0, G, 0.0]),
            chute_open: false,
            chute_torn: false,
            fill: 0.0,
            max_height: 0.0,
            time: 0.0,
            coasting: 0.0,
            ejected: false,
            start: at,
            on_rail: true,
            dropped: Vec::new(),
            skew: [n.normal() * 0.006, 0.0, n.normal() * 0.006],
            trim: [n.normal() * 0.007, 0.0, n.normal() * 0.007],
            cant: n.normal() * 0.006,
            calm: false,
            noise: n,
            d,
        };
        r.stand_at(at);
        r.start = r.pos;
        r
    }

    /// Puts the lowest nozzle at a point.
    fn stand_at(&mut self, at: V3) {
        self.anchor = self.centre_when_empty();
        self.pos = add(at, mul(self.rot.rotate([0.0, 1.0, 0.0]), self.anchor));
    }

    /// Where the lowest nozzle is.
    pub fn nozzle(&self) -> V3 {
        sub(self.pos, mul(self.rot.rotate([0.0, 1.0, 0.0]), self.anchor))
    }

    pub fn length(&self) -> f64 {
        self.d.stages.iter().map(|s| s.length).sum::<f64>() + self.d.nose
    }

    /// The widest place, which all the sums below refer to.
    pub fn width(&self) -> f64 {
        self.d.stages.iter().map(|s| s.diameter).fold(0.01, f64::max)
    }

    /// Where each stage begins.
    fn bases(&self) -> Vec<f64> {
        let mut y = 0.0;
        self.d.stages.iter().map(|s| (y, y += s.length).0).collect()
    }

    fn lumps(&self) -> Vec<Lump> {
        let mut out = Vec::with_capacity(self.d.stages.len() * 5 + 2);
        let mut y = 0.0;
        let last = self.d.stages.len().saturating_sub(1);
        for (i, (s, t)) in self.d.stages.iter().zip(&self.tanks).enumerate() {
            out.push((s.shell, y + s.length / 2.0, s.length));
            if s.volume > 0.0 {
                let high = s.length * (t.liquid / s.liquid.density) / (s.volume * 1e-3);
                out.push((t.liquid, y + high / 2.0, high));
                out.push((t.air, y + s.length / 2.0, s.length));
            }
            out.push(match &s.fin {
                Some(f) => (s.fins as f64 * f.mass, y + f.foot + f.centre, f.area / f.span),
                None => (s.fins as f64 * 0.009 * s.fin_scale.powi(2), y + 0.05 * s.fin_scale, 0.1 * s.fin_scale),
            });
            if let Some(m) = &s.motor {
                let left = 1.0 - (t.given / m.impulse().max(1e-9)).min(1.0);
                out.push((m.case + m.propellant * left, y + m.length / 2.0, m.length));
            }
            if i < last {
                out.push((COUPLER, y + s.length, 0.05));
            }
            y += s.length;
        }
        let wide = self.d.stages.last().map_or(0.1, |s| s.diameter);
        if let Some(f) = &self.d.front {
            out.push((f.mass, y + f.centre, self.d.nose));
        } else if self.d.nose > 0.0 {
            out.push((0.035 * wide * self.d.nose / (0.11 * 0.16), y + self.d.nose * 0.4, self.d.nose));
        }
        out.push((self.d.payload + 0.03 * (self.d.chute / 0.6).powi(2), y + self.d.front.map_or(self.d.nose * 0.31, |f| f.board), 0.08));
        out.extend(self.d.loads.iter().map(|l| (l.mass, l.at[1], 0.04)));
        out
    }

    /// How far what is strapped on pulls the centre of mass off the axis.
    fn lean(&self, mass: f64) -> V3 {
        let sum = self.d.loads.iter().fold([0.0; 3], |a, l| add(a, mul([l.at[0], 0.0, l.at[2]], l.mass)));
        mul(sum, 1.0 / mass)
    }

    /// Mass, distance of its centre from the nozzle, and pitch inertia.
    pub fn balance(&self) -> (f64, f64, f64) {
        let (mut m, mut at, mut second) = (0.0, 0.0, 0.0);
        for (mass, y, size) in self.lumps() {
            m += mass;
            at += mass * y;
            second += mass * (y * y + size * size / 12.0);
        }
        let c = at / m;
        (m, c, second - m * c * c)
    }

    /// Where the centre of mass is once the lowest stage has given its push: a tenth of a second
    /// into the flight of a bottle, and what it turns about from then on.
    fn centre_when_empty(&self) -> f64 {
        let mut t = Self { tanks: self.tanks.clone(), d: self.d.clone(), dropped: Vec::new(), noise: Noise::new(1), lost: Vec::new(), tough: Vec::new(), ..*self };
        t.empty();
        t.balance().1
    }

    /// Takes the liquid or the propellant out of the lowest stage.
    fn empty(&mut self) {
        if let (Some(t), Some(s)) = (self.tanks.first_mut(), self.d.stages.first()) {
            t.liquid = 0.0;
            t.given = s.motor.as_ref().map_or(0.0, Motor::impulse);
        }
    }

    /// Force slope of one printed fin on a body of radius `r`.
    fn fin_slope(f: &Fin, r: f64, wide: f64) -> f64 {
        let slant = f.span.hypot(f.sweep) * f.span / f.area;
        (1.0 + r / (f.span + r)) * 4.0 * (f.span / wide).powi(2) / (1.0 + (1.0 + slant * slant).sqrt())
    }

    /// Barrowman's sums as single lifting places: force slope, and how far above the nozzle. The
    /// fins come first, one entry for each stage.
    fn lifting(&self) -> Vec<(f64, f64)> {
        let wide = self.width();
        let mut out = Vec::with_capacity(self.d.stages.len() * 2 + 2);
        for (s, y) in self.d.stages.iter().zip(self.bases()) {
            if let Some(f) = &s.fin {
                out.push((s.fins as f64 * Self::fin_slope(f, s.diameter / 2.0, wide) * if s.fins < 3 { 0.6 } else { 1.0 }, y + f.foot + f.lift));
                continue;
            }
            let (span, chord, n) = (0.09 * s.fin_scale, 0.10 * s.fin_scale, s.fins as f64);
            let r = s.diameter / 2.0;
            let slope = if s.fins < 3 {
                // Two fins steady only one plane; count half their effect.
                n * (span / 0.09).powi(2) * (0.11 / wide).powi(2)
            } else {
                let mid = 1.0 + (2.0 * span / (2.0 * chord)).powi(2);
                (1.0 + r / (span + r)) * 4.0 * n * (span / wide).powi(2) / (1.0 + mid.sqrt())
            };
            out.push((slope, y + 0.05 * s.fin_scale));
        }
        let mut y = 0.0;
        let mut side = 0.0;
        for (i, s) in self.d.stages.iter().enumerate() {
            y += s.length;
            side += s.length * s.diameter;
            // Where a narrow stage stands on a wide one, the shoulder lifts too.
            if let Some(up) = self.d.stages.get(i + 1) {
                out.push((2.0 * (s.diameter.powi(2) - up.diameter.powi(2)) / wide.powi(2), y - 0.02));
            } else {
                let at = if let Some(f) = &self.d.front {
                    side += f.side;
                    y + f.lift
                } else if self.d.nose > 0.0 { y + self.d.nose * 0.45 } else { y - 0.03 };
                out.push((2.0 * (s.diameter / wide).powi(2), at));
            }
        }
        // A long blunt body adds lift of its own near its middle.
        out.push(((0.194 * side / wide.powi(2)).min(1.0), y * 0.5));
        out
    }

    /// Force slope and centre of pressure from the nozzle.
    pub fn aero(&self) -> (f64, f64) {
        let all = self.lifting();
        let slope = all.iter().map(|l| l.0).sum::<f64>();
        (slope, all.iter().map(|l| l.0 * l.1).sum::<f64>() / slope)
    }

    /// Centre of pressure behind centre of mass, in widths: 1 or more flies straight.
    pub fn stability(&self) -> f64 {
        (self.balance().1 - self.aero().1) / self.width()
    }

    /// The same for every way it will fly: all of it with the lowest stage empty, then without that
    /// stage and the next one empty, and so on.
    pub fn stabilities(d: &Design) -> Vec<f64> {
        (0..d.stages.len())
            .map(|i| {
                let gone = d.stages[..i].iter().map(|s| s.length).sum::<f64>();
                let rest = Design { stages: d.stages[i..].to_vec(), loads: above(&d.loads, gone), ..d.clone() };
                let mut r = Self::new(rest, [0.0; 3], Quat([0.0, 0.0, 0.0, 1.0]), [0.0; 3], 1);
                r.empty();
                r.stability()
            })
            .collect()
    }

    /// Flies it in still air without any of the luck of a real flight.
    pub fn forecast(d: &Design) -> Forecast {
        let mut r = Self::new(d.clone(), [0.0; 3], Quat([0.0, 0.0, 0.0, 1.0]), [0.0; 3], 1);
        (r.skew, r.trim, r.cant, r.calm) = ([0.0; 3], [0.0; 3], 0.0, true);
        // The parachute stays in, so that the height is the one it could reach.
        r.ejected = true;
        r.sturdy = true;
        let delay = d.stages.last().and_then(|s| s.motor.as_ref()).map(|m| m.delay);
        for (t, s) in r.tanks.iter_mut().zip(&d.stages) {
            t.liquid = s.fill.min(s.volume) * 1e-3 * s.liquid.density;
            t.air = (P_ATM + s.pressure * 1e5) * (s.volume - s.fill).max(0.0) * 1e-3 / (R_AIR * t.temp);
        }
        let mut f = Forecast { pushes: vec![0.0; d.stages.len()], ..Default::default() };
        r.launch();
        let mut opened = false;
        while r.time < 60.0 && r.pos[1] > -1.0 && (r.vel[1] > 0.0 || r.phase != Phase::Coast || r.d.stages.len() > 1 || !opened && delay.is_some()) {
            r.step();
            r.dropped.clear();
            if r.phase != Phase::Coast {
                f.pushes[d.stages.len() - r.d.stages.len()] += DT;
            }
            f.speed = f.speed.max(len(r.vel));
            f.peak_g = f.peak_g.max(len(r.felt) / G);
            if r.on_rail {
                f.exit = len(r.vel);
            }
            let last = r.d.stages.len() == 1 && r.phase == Phase::Coast;
            if r.vel[1] > 0.0 {
                f.time = r.time;
                f.coast = if last { r.coasting } else { 0.0 };
            }
            if last && !opened && delay.is_some_and(|t| r.coasting >= t) {
                opened = true;
                f.eject = len(r.vel);
            }
        }
        f.height = r.max_height;
        let weight = r.balance().0 * G;
        let area = std::f64::consts::PI / 4.0 * r.width().powi(2);
        let boxes = r.d.loads.iter().map(|l| l.area * 1.05).sum::<f64>();
        let falls = |hold: f64| (2.0 * weight / (1.2 * hold)).sqrt();
        f.landing = if d.chute > 0.0 {
            falls(Self::cloth(d.chute))
        } else {
            falls(area * r.drag(0.0, 0.0) + boxes).min((2.0 * G * f.height).sqrt())
        };
        f
    }

    pub fn pressure_bar(&self) -> f64 {
        self.d.stages.first().zip(self.tanks.first()).filter(|(s, _)| s.volume > 0.0).map_or(0.0, |(s, t)| {
            let vol = s.volume * 1e-3 - t.liquid / s.liquid.density;
            (t.air * R_AIR * t.temp / vol - P_ATM) / 1e5
        })
    }

    pub fn launch(&mut self) {
        if self.phase == Phase::Pad {
            self.start_push();
        }
    }

    /// The lowest stage begins to push.
    fn start_push(&mut self) {
        self.coasting = 0.0;
        self.phase = match (self.d.stages.first(), self.tanks.first()) {
            (Some(s), _) if s.motor.is_some() => Phase::Burn,
            (Some(_), Some(t)) if self.pressure_bar() < 0.02 => {
                let _ = t;
                Phase::Coast
            }
            (_, Some(t)) if t.liquid > 0.0 => Phase::Water,
            _ => Phase::Air,
        };
    }

    pub fn deploy(&mut self) {
        if self.d.chute > 0.0 && self.phase != Phase::Pad && !self.chute_open {
            self.chute_open = true;
            self.chute_torn = len(sub(self.vel, self.wind)) > TEAR;
        }
    }

    /// Average thrust over `dt`, using up what is in the lowest stage.
    fn push(&mut self, dt: f64) -> f64 {
        let (Some(s), Some(t)) = (self.d.stages.first(), self.tanks.first_mut()) else { return 0.0 };
        if let Some(m) = &s.motor {
            let thrust = m.thrust(t.lit - IGNITION);
            t.lit += dt;
            t.given += thrust * dt;
            if t.lit > IGNITION + m.burn() {
                self.phase = Phase::Coast;
            }
            return thrust;
        }
        const SUB: usize = 20;
        let h = dt / SUB as f64;
        let area = std::f64::consts::PI / 4.0 * (s.nozzle_mm * 1e-3).powi(2);
        let bottle = s.volume * 1e-3;
        let mut impulse = 0.0;
        for _ in 0..SUB {
            let vol = bottle - t.liquid / s.liquid.density;
            let p = t.air * R_AIR * t.temp / vol;
            if p <= P_ATM * 1.001 {
                self.phase = Phase::Coast;
                break;
            }
            if t.liquid > 0.0 {
                // Foam is a lighter liquid: it leaves faster and lasts longer, but takes air along.
                let rho = s.liquid.density * (1.0 - s.liquid.foam);
                let ve = (2.0 * (p - P_ATM) / rho).sqrt() * s.liquid.flow;
                let dm = (rho * area * ve * h).min(t.liquid);
                t.liquid -= dm;
                impulse += dm * ve;
                // The air does work as it expands, and cools.
                let grown = dm / s.liquid.density;
                t.temp *= (vol / (vol + grown)).powf(GAMMA - 1.0);
                if s.liquid.foam > 0.0 {
                    let lost = (dm / rho * s.liquid.foam / vol).min(0.5);
                    t.air *= 1.0 - lost;
                    t.temp *= (1.0 - lost).powf(GAMMA - 1.0);
                }
                if t.liquid <= 1e-9 {
                    t.liquid = 0.0;
                    self.phase = Phase::Air;
                }
            } else {
                let temp = t.temp;
                let ratio = P_ATM / p;
                let (flow, ve, pe) = if ratio < 0.528 {
                    let flow = p * (GAMMA / (R_AIR * temp)).sqrt() * 0.5787;
                    (flow, (2.0 * GAMMA / (GAMMA + 1.0) * R_AIR * temp).sqrt(), 0.528 * p)
                } else {
                    let ve = (2.0 * GAMMA / (GAMMA - 1.0) * R_AIR * temp * (1.0 - ratio.powf((GAMMA - 1.0) / GAMMA))).sqrt();
                    let rho = p / (R_AIR * temp) * ratio.powf(1.0 / GAMMA);
                    (rho * ve, ve, P_ATM)
                };
                let dm = (flow * area * 0.9 * h).min(t.air * 0.5);
                impulse += dm * ve + (pe - P_ATM) * area * h;
                let left = t.air - dm;
                t.temp *= (left / t.air).powf(GAMMA - 1.0);
                t.air = left;
            }
        }
        impulse / dt
    }

    /// What happens by itself after a push: the next stage lets go and starts, or the motor's
    /// charge opens the parachute.
    fn after_push(&mut self) {
        self.coasting += DT;
        let Some(s) = self.d.stages.first() else { return };
        if self.d.stages.len() > 1 {
            if self.coasting >= s.wait {
                self.separate();
            }
        } else if let Some(m) = &s.motor
            && !self.ejected
            && self.coasting >= m.delay
        {
            self.ejected = true;
            self.deploy();
        }
    }

    fn separate(&mut self) {
        let up = self.rot.rotate([0.0, 1.0, 0.0]);
        let (below, seam) = (self.nozzle(), self.d.stages[0].length);
        let loads = self.d.loads.iter().filter(|l| l.at[1] < seam).copied().collect();
        let old = Design { stages: vec![self.d.stages.remove(0)], loads, nose: 0.0, front: None, payload: 0.0, chute: 0.0 };
        self.tough.remove(0);
        // The stages count from the lowest that is left.
        self.lost = self.lost.iter().filter(|l| l.0 > 0).map(|l| (l.0 - 1, l.1)).collect();
        self.d.loads = above(&self.d.loads, seam);
        let left = self.tanks.remove(0);
        let mut spent = Self::new(old, below, self.rot, self.wind, self.noise.uniform().to_bits());
        spent.tanks = vec![left];
        spent.phase = Phase::Coast;
        spent.sturdy = true; // nobody looks after its fins any more
        spent.on_rail = false;
        spent.time = self.time;
        spent.calm = self.calm;
        spent.stand_at(below);
        // It is pushed away a little, and never quite straight.
        spent.vel = add(sub(self.vel, mul(up, 0.8)), cross(self.rot.rotate(self.spin), sub(spent.pos, self.pos)));
        spent.spin = add(self.spin, [self.noise.normal() * 0.8, 0.0, self.noise.normal() * 0.8]);
        self.dropped.push(spent);
        self.stand_at(add(below, mul(up, seam)));
        self.on_rail = false;
        self.start_push();
    }

    /// The wind where the rocket is: stronger further up, and in gusts that it flies through.
    fn blow(&mut self) -> V3 {
        if self.calm {
            return self.wind;
        }
        let h = self.pos[1].max(1.0);
        let mean = mul(self.wind, (h / 4.0).powf(0.15));
        let rough = 0.1 + 0.2 * len(mean);
        // Gusts are a few metres across near the ground and some tens of metres higher up.
        let size = (h * 1.2).clamp(6.0, 60.0);
        let share = DT * len(sub(self.vel, mean)).max(2.0) / size;
        for (i, much) in [1.0, 0.5, 1.0].into_iter().enumerate() {
            self.gust[i] += -self.gust[i] * share + rough * much * (2.0 * share).sqrt() * self.noise.normal();
        }
        add(mean, self.gust)
    }

    /// Drag coefficient on the widest section, for the sine of the angle to the wind.
    fn drag(&self, sin: f64, speed: f64) -> f64 {
        let wide = self.width();
        // Half of what a rocket with the usual cone has comes from the cone.
        let mut cd = match &self.d.front {
            Some(f) => 0.17 + 0.8 * f.blunt * f.blunt,
            None if self.d.nose > 0.0 => 0.34,
            None => 0.75,
        };
        let mut side = 0.0;
        for (i, s) in self.d.stages.iter().enumerate() {
            cd += s.fins as f64
                * match &s.fin {
                    Some(f) => f.drag / (std::f64::consts::PI / 4.0 * wide * wide),
                    None => 0.02 * (s.fin_scale * 0.11 / wide).powi(2),
                };
            side += s.length * s.diameter;
            if self.d.stages.get(i + 1).is_some() {
                cd += 0.05;
            }
        }
        // Close to the speed of sound the air piles up.
        let mach = speed / 340.0;
        cd *= 1.0 + 1.1 * ((mach - 0.8) / 0.3).clamp(0.0, 1.0);
        cd + 0.42 * side / wide.powi(2) * sin * sin
    }

    /// Printed fins flutter when they are too thin for the speed, and break when the wind bends them too far.
    /// None is quite as strong as the next one, so they don't all go at once.
    fn strain(&mut self, q: f64, sin: f64, speed: f64) {
        if self.sturdy {
            return;
        }
        let mut shaken = false;
        let wide = self.width();
        for i in 0..self.d.stages.len() {
            let Some(f) = self.d.stages[i].fin else { continue };
            let slope = Self::fin_slope(&f, self.d.stages[i].diameter / 2.0, wide);
            let bent = q * std::f64::consts::PI / 4.0 * wide * wide * slope * (sin + 0.01).min(0.4) * f.reach;
            for j in 0..self.tough[i].len() {
                let Some(k) = self.tough[i][j] else { continue };
                shaken |= speed > f.flutter * k;
                if bent > f.holds * k || speed > f.flutter * k && self.shaking > 0.03 {
                    self.tough[i][j] = None;
                    self.d.stages[i].fins -= 1;
                    self.lost.push((i, j));
                    self.shaking = 0.0;
                    // What is left of it stands askew in the wind.
                    let way = std::f64::consts::TAU * j as f64 / self.tough[i].len() as f64;
                    self.trim = add(self.trim, [0.02 * way.cos(), 0.0, -0.02 * way.sin()]);
                }
            }
        }
        self.shaking = if shaken { self.shaking + DT } else { 0.0 };
    }

    /// Drag area of a parachute that has filled.
    fn cloth(size: f64) -> f64 {
        0.42 * (size / 0.6).powi(2)
    }

    /// Advances one millisecond. Ground and obstacles are the caller's business.
    pub fn step(&mut self) {
        if matches!(self.phase, Phase::Pad | Phase::Down) {
            self.felt = self.rot.unrotate([0.0, G, 0.0]);
            return;
        }
        self.time += DT;
        if self.phase == Phase::Coast {
            self.after_push();
        }
        let up = self.rot.rotate([0.0, 1.0, 0.0]);
        let thrust = if self.phase == Phase::Coast { 0.0 } else { self.push(DT) };
        let (mass, cg, inertia) = self.balance();
        let dia = self.width();
        let area = std::f64::consts::PI / 4.0 * dia * dia;
        let rho = 1.2 * (-self.pos[1].max(0.0) / 8500.0).exp();
        let wind = self.blow();
        let air = sub(self.vel, wind);
        let speed = len(air);
        let q = 0.5 * rho * speed * speed;
        let mut force = mul(up, thrust);
        let mut torque = [0.0; 3];
        if speed > 0.05 {
            let dir = mul(air, 1.0 / speed);
            let along = dot(dir, up);
            // Sideways part of the wind over the body; sin of the angle of attack.
            let side = sub(dir, mul(up, along));
            force = sub(force, mul(dir, q * area * self.drag(len(side), speed)));
            for l in &self.d.loads {
                // A small box in the wind, off to one side.
                let pull = mul(dir, -q * l.area * 1.05);
                force = add(force, pull);
                torque = add(torque, cross(self.rot.rotate(sub(l.at, [0.0, cg, 0.0])), pull));
            }
            self.strain(q, len(side), speed);
            let places = self.lifting();
            let spin_world = self.rot.rotate(self.spin);
            let roll = mul(up, dot(spin_world, up));
            let swing = sub(spin_world, roll);
            for (i, &(slope, y)) in places.iter().enumerate() {
                // The normal force acts where it arises and turns the rocket about its centre of
                // mass. Sweeping through the air, each place also resists the swing.
                let arm = y - cg;
                let normal = mul(side, -q * area * slope);
                force = add(force, normal);
                torque = add(torque, cross(mul(up, arm), normal));
                torque = sub(torque, mul(swing, 0.5 * rho * speed * area * slope.abs() * arm * arm));
                if let Some(s) = self.d.stages.get(i) {
                    // Fins that stand a little crooked push sideways and make it roll.
                    let push = mul(self.rot.rotate(self.trim), q * area * slope);
                    force = add(force, push);
                    torque = add(torque, cross(mul(up, arm), push));
                    let out = s.diameter / 2.0 + s.fin.map_or(0.045 * s.fin_scale, |f| f.reach);
                    torque = add(torque, mul(up, q * area * slope * self.cant * out));
                    torque = sub(torque, mul(roll, 0.5 * rho * speed * area * slope * out * out));
                }
            }
        }
        torque = add(torque, self.rot.rotate(cross(mul([0.0, 1.0, 0.0], -cg), mul(self.skew, thrust))));
        torque = add(torque, self.rot.rotate(cross(mul(self.lean(mass), -1.0), [0.0, thrust, 0.0])));
        if self.chute_open {
            self.fill = (self.fill + DT / 0.6).min(if self.chute_torn { 0.12 } else { 1.0 });
            // It pulls on the nose.
            let pull = mul(air, -0.5 * rho * speed * Self::cloth(self.d.chute) * self.fill);
            force = add(force, pull);
            torque = add(torque, cross(mul(up, self.length() - cg), pull));
        }
        let gravity = [0.0, -G * mass, 0.0];
        // A launch tube guides a bottle for 25 cm, the rail a motor rocket for a metre.
        let guide = if self.d.stages.first().is_some_and(|s| s.motor.is_some()) { 1.0 } else { 0.25 };
        self.on_rail &= len(sub(self.pos, self.start)) < guide;
        if self.on_rail {
            // It can only slide along the guide, and stands on its foot.
            let push = dot(add(force, gravity), up);
            let stands = dot(sub(self.pos, self.start), up) <= 0.0 && push <= 0.0;
            let acc = mul(up, if stands { 0.0 } else { push / mass });
            self.felt = self.rot.unrotate(add(acc, [0.0, G, 0.0]));
            self.vel = if stands { [0.0; 3] } else { add(self.vel, mul(acc, DT)) };
        } else {
            let acc = mul(add(force, gravity), 1.0 / mass);
            self.felt = self.rot.unrotate(mul(force, 1.0 / mass));
            self.vel = add(self.vel, mul(acc, DT));
            let t = self.rot.unrotate(torque);
            let roll = (mass * dia * dia / 8.0).max(1e-5);
            self.spin[0] += t[0] / inertia * DT;
            self.spin[1] += t[1] / roll * DT;
            self.spin[2] += t[2] / inertia * DT;
            // Keeps a badly unstable tumble inside what the step size can follow.
            let s = len(self.spin);
            if s > 60.0 {
                self.spin = mul(self.spin, 60.0 / s);
            }
            self.rot = self.rot.turned(self.spin, DT);
        }
        self.pos = add(self.pos, mul(self.vel, DT));
        self.max_height = self.max_height.max(self.pos[1] - self.start[1]);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const UP: Quat = Quat([0.0, 0.0, 0.0, 1.0]);

    fn with(change: impl Fn(&mut Stage, &mut Design)) -> Design {
        let mut d = Design { payload: 0.08, ..Default::default() };
        let mut s = Stage::default();
        change(&mut s, &mut d);
        d.stages = vec![s];
        d
    }

    /// A plate of 85 by 85 mm, leaning back, as printed, with a cone that is long and slim.
    fn printed(thick: f64) -> Design {
        let made = crate::printed::Made { strong: 50.0, between: 0.55, stiff: 1.28, infill: 0.15, down: [0.0, 0.0, -1.0] };
        let plate = crate::shape::tests::block([0.0; 3], [85.0, 85.0, thick]);
        let fin = crate::printed::fin(&plate, 85.0 * 85.0 * thick * 1.24e-6, &made).unwrap();
        let mut d = with(|s, d| {
            s.fin = Some(Fin { foot: 0.035, sweep: 0.06, lift: fin.lift - 0.03, centre: fin.centre - 0.03, ..fin });
            d.payload = 0.1;
            d.chute = 0.6;
        });
        d.nose = 0.17;
        d.front = Some(Front { mass: 0.05, centre: 0.06, lift: 0.08, board: 0.06, blunt: 0.12, side: 0.0 });
        d
    }

    /// Printed fins that are thick enough stay on, and thin ones flutter and go, one after the other.
    #[test]
    fn printed_fins() {
        let stock = with(|_, d| (d.payload, d.chute) = (0.1, 0.6));
        let (a, b) = (Rocket::forecast(&stock), Rocket::forecast(&printed(1.6)));
        assert!(b.height > a.height * 1.05, "{} m printed, {} m as it comes", b.height, a.height);
        assert!(Rocket::stabilities(&printed(1.6))[0] > 1.0, "{:?}", Rocket::stabilities(&printed(1.6)));
        let fly = |thick: f64, seed: u64| {
            let mut r = Rocket::new(printed(thick), [0.0, 0.05, 0.0], UP, [1.0, 0.0, 0.0], seed);
            r.launch();
            while r.vel[1] > -1.0 && r.time < 20.0 {
                r.step();
            }
            (r.lost.len(), r.max_height, r.d.stages[0].fins)
        };
        for seed in 1..20 {
            assert_eq!(fly(1.6, seed).0, 0);
            let (lost, height, left) = fly(0.4, seed);
            assert!(lost > 0 && left as usize == 3 - lost && height < b.height * 0.8, "{lost} lost, {height} m");
        }
        assert!(fly(0.4, 3).1 != fly(0.4, 4).1);
        // Nobody asks for a while: when the lower stage has gone, the numbers are those of what flies on.
        let mut two = printed(0.4);
        two.stages.push(two.stages[0].clone());
        let mut r = Rocket::new(two, [0.0, 0.05, 0.0], UP, [1.0, 0.0, 0.0], 5);
        r.launch();
        while r.dropped.is_empty() && r.time < 5.0 {
            r.step();
        }
        assert!(r.d.stages.len() == 1 && r.lost.iter().all(|l| l.0 == 0) && r.lost.len() == 3 - r.d.stages[0].fins as usize, "{:?}", r.lost);
    }

    /// A camera on the side costs height and pulls the rocket over, a heavy one more, and it goes
    /// down with the stage it is strapped to.
    #[test]
    fn strapped_on() {
        let height = |loads: Vec<Load>| {
            let d = Design { payload: 0.03, loads, chute: 0.6, ..Default::default() };
            let mut most = Vec::new();
            for seed in 1..40 {
                let mut r = Rocket::new(d.clone(), [0.0, 0.05, 0.0], UP, [1.0, 0.0, 0.0], seed);
                r.launch();
                while r.vel[1] > -1.0 && r.time < 20.0 {
                    r.step();
                }
                most.push(r.max_height);
            }
            most.iter().sum::<f64>() / most.len() as f64
        };
        let thumb = Load { mass: 0.027, at: [0.066, 0.30, 0.0], area: 0.00053 };
        let phone = Load { mass: 0.158, at: [0.06, 0.20, 0.0], area: 0.0013 };
        let (bare, small, large) = (height(vec![]), height(vec![thumb]), height(vec![phone]));
        println!("bare {bare:.1} m, thumb {small:.1} m, phone {large:.1} m");
        assert!(small < bare && small > bare * 0.6, "{small}");
        assert!(large < small && large > 8.0, "{large}");

        let two = Design { stages: vec![Stage::default(), Stage::default()], loads: vec![thumb, Load { at: [0.066, 0.5, 0.0], ..thumb }], ..Default::default() };
        let mut r = Rocket::new(two, [0.0; 3], UP, [0.0; 3], 1);
        r.launch();
        while r.dropped.is_empty() {
            r.step();
        }
        assert_eq!((r.d.loads.len(), r.dropped[0].d.loads.len()), (1, 1));
        assert!((r.d.loads[0].at[1] - 0.16).abs() < 1e-9);
    }

    fn fly(d: Design) -> (Rocket, f64) {
        let mut r = Rocket::new(d, [0.0, 0.05, 0.0], UP, [0.0; 3], 1);
        r.launch();
        let mut peak: f64 = 0.0;
        for _ in 0..90_000 {
            r.step();
            peak = peak.max(len(r.felt) / G);
            if r.nozzle()[1] < 0.0 {
                break;
            }
        }
        (r, peak)
    }

    /// A motor by its letter's numbers: impulse, seconds, propellant, case, delay.
    fn motor(impulse: f64, burn: f64, propellant: f64, case: f64, delay: f64) -> Motor {
        let shape = [(0.0, 0.0), (0.12, 2.6), (0.2, 1.4), (0.3, 1.0), (0.9, 0.9), (1.0, 0.0)];
        let mut m = Motor { curve: shape.map(|(t, f)| (t * burn, f)).to_vec(), propellant, case, length: 0.07, delay };
        let k = impulse / m.impulse();
        m.curve.iter_mut().for_each(|p| p.1 *= k);
        m
    }

    fn tube(m: Motor) -> Stage {
        Stage { length: 0.30, diameter: 0.025, shell: 0.022, volume: 0.0, fill: 0.0, pressure: 0.0, fin_scale: 0.45, motor: Some(m), ..Default::default() }
    }

    #[test]
    fn no_two_flights_are_the_same() {
        let d = with(|_, _| ());
        let mut tops = Vec::new();
        let mut spots: Vec<V3> = Vec::new();
        for seed in 1..=12 {
            let mut r = Rocket::new(d.clone(), [0.0, 0.05, 0.0], UP, [1.8, 0.0, 0.7], seed);
            r.launch();
            while r.pos[1] > 0.0 && r.time < 30.0 {
                r.step();
            }
            tops.push(r.max_height);
            spots.push(r.pos);
        }
        let mean = tops.iter().sum::<f64>() / 12.0;
        let spread = (tops.iter().map(|t| (t - mean).powi(2)).sum::<f64>() / 11.0).sqrt();
        println!("tops {tops:.1?}");
        println!("spots {:.0?}", spots.iter().map(|s| (s[0], s[2])).collect::<Vec<_>>());
        assert!((0.005..0.12).contains(&(spread / mean)), "{spread} of {mean}");
        let far = |a: &V3| spots.iter().map(|b| len(sub(*a, *b))).fold(0.0, f64::max);
        let widest = spots.iter().map(far).fold(0.0, f64::max);
        assert!((8.0..80.0).contains(&widest), "they come down within {widest} m");
    }

    #[test]
    fn two_litre_rocket_flies_like_a_real_one() {
        // A 2 l bottle a third full at 5 bar with 80 g of payload reaches a few tens of metres.
        let (r, peak) = fly(with(|_, _| ()));
        println!("height {:.1} m, peak {peak:.0} g, {:.1} s", r.max_height, r.time);
        assert!((35.0..90.0).contains(&r.max_height));
        assert!((20.0..120.0).contains(&peak));
        assert!((4.0..10.0).contains(&r.time));
        let f = Rocket::forecast(&with(|_, _| ()));
        println!("{f:.1?}");
        assert!((f.height / r.max_height - 1.0).abs() < 0.1);
    }

    #[test]
    fn water_helps_but_not_too_much() {
        let h = |fill| fly(with(|s, _| s.fill = fill)).0.max_height;
        let (dry, third, brim) = (h(0.0), h(0.6), h(1.8));
        println!("dry {dry:.1} third {third:.1} brim {brim:.1}");
        assert!(third > dry && third > brim);
    }

    #[test]
    fn liquids_differ() {
        let best = |l: Liquid| {
            (1..=12)
                .map(|i| {
                    let fill = i as f64 * 0.1;
                    let f = Rocket::forecast(&with(|s, _| (s.liquid, s.fill) = (l, fill)));
                    (f.height, fill, f.peak_g)
                })
                .fold((0.0, 0.0, 0.0), |a, b| if b.0 > a.0 { b } else { a })
        };
        let water = best(WATER);
        let salt = best(Liquid { density: 1180.0, ..WATER });
        let foam = best(Liquid { density: 1000.0, flow: 0.93, foam: 0.45 });
        let syrup = best(Liquid { density: 1320.0, flow: 0.8, foam: 0.0 });
        println!("height, litres, g: water {water:.1?} salt {salt:.1?} foam {foam:.1?} syrup {syrup:.1?}");
        assert!(salt.1 <= water.1, "a heavier liquid wants less of it");
        assert!(syrup.0 < water.0);
        assert!((foam.0 / water.0 - 1.0).abs() < 0.4);
    }

    #[test]
    fn energy_adds_up() {
        // Kinetic energy at burnout can't exceed the work stored in the air.
        for foam in [0.0, 0.45] {
            let d = with(|s, d| (s.liquid.foam, d.payload) = (foam, 0.0));
            let mut r = Rocket::new(d, [0.0; 3], UP, [0.0; 3], 1);
            let v = 1.4e-3;
            let p = P_ATM + 5e5;
            let work = p * v / 0.4 * (1.0 - (P_ATM / p).powf(0.4 / 1.4));
            r.launch();
            while r.phase != Phase::Coast {
                r.step();
            }
            let ke = 0.5 * r.balance().0 * len(r.vel).powi(2);
            println!("burnout {:.1} m/s after {:.0} ms: {ke:.0} J of {work:.0} J", len(r.vel), r.time * 1e3);
            assert!(ke < work * 0.8 && ke > work * 0.05);
        }
    }

    #[test]
    fn fins_and_nose_weight_keep_it_straight() {
        let bare = |s: &mut Stage, d: &mut Design| (s.fins, d.nose, d.payload) = (0, 0.0, 0.0);
        let good = Rocket::stabilities(&with(|_, _| ()))[0];
        let bad = Rocket::stabilities(&with(bare))[0];
        println!("stability {good:.2} and {bad:.2}");
        assert!(good > 1.0 && bad < 0.0);
        let a = fly(with(|_, _| ())).0.max_height;
        let b = fly(with(bare)).0.max_height;
        assert!(a > b * 1.5, "{a} against {b}");
    }

    #[test]
    fn parachute_slows_the_fall() {
        let mut r = Rocket::new(with(|_, d| d.chute = 0.6), [0.0; 3], UP, [0.0; 3], 1);
        r.launch();
        while r.vel[1] > 0.0 || r.time < 0.5 {
            r.step();
        }
        r.deploy();
        for _ in 0..4000 {
            r.step();
        }
        println!("falls at {:.1} m/s", -r.vel[1]);
        assert!((1.5..6.0).contains(&-r.vel[1]) && !r.chute_torn);
    }

    #[test]
    fn a_second_stage_goes_higher() {
        let small = Stage { length: 0.23, diameter: 0.065, shell: 0.024, volume: 0.5, fill: 0.15, fin_scale: 0.7, pressure: 8.0, ..Default::default() };
        let big = Stage { fin_scale: 1.35, pressure: 8.0, ..Default::default() };
        let one = Design { stages: vec![small.clone()], payload: 0.02, ..Default::default() };
        let two = Design { stages: vec![big.clone(), small], payload: 0.02, ..Default::default() };
        println!("stability {:.2?}", Rocket::stabilities(&two));
        let (a, b) = (Rocket::forecast(&one), Rocket::forecast(&two));
        println!("one {a:.1?}\ntwo {b:.1?}");
        assert!(b.height > a.height * 1.15, "{} against {}", b.height, a.height);
        // The lower stage falls by itself, and comes down.
        let mut r = Rocket::new(two, [0.0, 0.05, 0.0], UP, [1.0, 0.0, 0.0], 3);
        r.launch();
        while r.dropped.is_empty() && r.time < 5.0 {
            r.step();
        }
        let mut old = r.dropped.pop().expect("it let go");
        let gap = len(sub(add(old.nozzle(), mul(old.rot.rotate([0.0, 1.0, 0.0]), 0.34)), r.nozzle()));
        println!("let go after {:.2} s at {:.0} m/s, {gap:.3} m apart", r.time, r.vel[1]);
        // They were one until a millisecond ago.
        assert!(gap < 0.06 && r.d.stages.len() == 1 && r.phase == Phase::Water);
        while old.pos[1] > 0.0 && old.time < 60.0 {
            old.step();
        }
        println!("down after {:.1} s at {:.0} m/s, it had reached {:.0} m", old.time, -old.vel[1], old.pos[1].max(old.max_height));
        assert!(old.time < 20.0 && old.vel[1] > -40.0);
    }

    #[test]
    fn a_narrow_nozzle_pushes_softer_and_longer() {
        let bottle = Stage { length: 0.32, diameter: 0.09, shell: 0.040, volume: 1.5, fill: 0.5, pressure: 9.6, fins: 4, fin_scale: 0.9, ..Default::default() };
        let stack = |mm: f64| Design {
            stages: vec![Stage { fill: 0.8, pressure: 9.6, ..Default::default() }, bottle.clone(), Stage { fill: 0.4, fins: 3, ..bottle.clone() }]
                .into_iter()
                .map(|s| Stage { nozzle_mm: mm, ..s })
                .collect(),
            payload: 0.064,
            ..Default::default()
        };
        let [open, nine, seven] = [21.5, 9.0, 7.0].map(|mm| Rocket::forecast(&stack(mm)));
        for f in [&open, &nine, &seven] {
            println!("{:.0} m, {:.0} g, off the guide at {:.1} m/s, pushes {:.2?}", f.height, f.peak_g, f.exit, f.pushes);
        }
        // The same air and water through a hole of a sixth of the area take about six times as long.
        for i in 0..3 {
            let longer = nine.pushes[i] / open.pushes[i];
            assert!((4.5..7.5).contains(&longer) && seven.pushes[i] > nine.pushes[i] * 1.4, "stage {i}: {longer:.1} times");
        }
        assert!(nine.peak_g < open.peak_g / 4.0 && seven.peak_g < nine.peak_g);
        // Nothing is gained or lost but by gravity and drag.
        assert!((0.8..1.15).contains(&(nine.height / open.height)), "{} against {}", nine.height, open.height);
    }

    #[test]
    fn hobby_motors_reach_what_they_reach() {
        // Small kits with these motors fly about this high: A 50 to 120 m, B 120 to 220, C 250 to 400.
        for (name, m, lo, hi) in [
            ("A", motor(2.3, 0.73, 0.0033, 0.013, 3.0), 40.0, 130.0),
            ("B", motor(4.3, 0.86, 0.0056, 0.0125, 4.0), 110.0, 260.0),
            ("C", motor(8.8, 1.86, 0.0108, 0.013, 5.0), 220.0, 420.0),
        ] {
            let d = Design { stages: vec![tube(m)], loads: vec![], nose: 0.065, front: None, payload: 0.0, chute: 0.3 };
            let f = Rocket::forecast(&d);
            println!("{name}: {f:.1?} stability {:.2?}", Rocket::stabilities(&d));
            assert!((lo..hi).contains(&f.height), "{name} to {} m", f.height);
            // Its own charge opens the parachute.
            let mut r = Rocket::new(d, [0.0, 0.05, 0.0], UP, [2.0, 0.0, 0.0], 5);
            r.launch();
            while !r.chute_open && r.time < 30.0 {
                r.step();
            }
            println!("  opened after {:.1} s, {:.0} m up at {:.0} m/s", r.time, r.pos[1], len(r.vel));
            assert!(r.chute_open && !r.chute_torn);
        }
        // One lights the next.
        let two = Design { stages: vec![tube(motor(4.3, 0.86, 0.0056, 0.0125, 0.0)), tube(motor(4.3, 0.86, 0.0056, 0.0125, 6.0))], loads: vec![], nose: 0.065, front: None, payload: 0.0, chute: 0.3 };
        let f = Rocket::forecast(&two);
        println!("B on B: {f:.1?} stability {:.2?}", Rocket::stabilities(&two));
        assert!(f.height > 220.0);
    }

    #[test]
    fn too_heavy_stays_on_the_rail() {
        let d = Design { stages: vec![tube(motor(2.3, 0.73, 0.0033, 0.013, 3.0))], loads: vec![], nose: 0.065, front: None, payload: 3.0, chute: 0.0 };
        let mut r = Rocket::new(d, [0.0, 0.05, 0.0], UP, [2.0, 0.0, 0.0], 5);
        r.launch();
        (0..3000).for_each(|_| r.step());
        assert!(r.phase == Phase::Coast && r.max_height < 0.01 && len(r.vel) < 0.01);
    }
}
