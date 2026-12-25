//! A water bottle rocket: compressed air pushes water, then itself, out of the neck; fins and
//! weight decide whether it flies or tumbles. Body axis +Y points to the nose, as in Godot.

use crate::devices::Noise;

pub const DT: f64 = 1e-3;
const G: f64 = 9.81;
const WATER: f64 = 997.0;
const GAMMA: f64 = 1.4;
const R_AIR: f64 = 287.05;
const P_ATM: f64 = 100_600.0;

pub type V3 = [f64; 3];

fn add(a: V3, b: V3) -> V3 {
    [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
}
fn sub(a: V3, b: V3) -> V3 {
    [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
}
fn mul(a: V3, k: f64) -> V3 {
    [a[0] * k, a[1] * k, a[2] * k]
}
fn dot(a: V3, b: V3) -> f64 {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}
fn cross(a: V3, b: V3) -> V3 {
    [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
}
fn len(a: V3) -> f64 {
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
    fn turned(self, w: V3, dt: f64) -> Self {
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

#[derive(Clone, Copy, Debug)]
pub struct Design {
    /// Bottle volume in litres.
    pub bottle: f64,
    pub water: f64,
    /// Gauge pressure in bar.
    pub pressure: f64,
    pub fins: u32,
    pub nose_cone: bool,
    /// Electronics and ballast in the nose, kg.
    pub payload: f64,
    pub parachute: bool,
    pub nozzle_mm: f64,
}

impl Default for Design {
    fn default() -> Self {
        Self {
            bottle: 2.0,
            water: 0.6,
            pressure: 5.0,
            fins: 3,
            nose_cone: true,
            payload: 0.0,
            parachute: false,
            nozzle_mm: 21.5,
        }
    }
}

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Phase {
    Pad,
    Water,
    Air,
    Coast,
    Down,
}

pub struct Rocket {
    pub d: Design,
    pub phase: Phase,
    pub pos: V3,
    pub vel: V3,
    pub rot: Quat,
    pub spin: V3,
    /// As the windsock shows it, 4 m up; higher it blows harder, and never evenly.
    pub wind: V3,
    gust: V3,
    noise: Noise,
    /// What an accelerometer in the nose feels, m/s^2, body axes.
    pub felt: V3,
    pub chute_open: bool,
    /// Parachute drag builds up as it fills.
    fill: f64,
    water: f64,
    air_mass: f64,
    air_temp: f64,
    pub max_height: f64,
    pub time: f64,
    start: V3,
    /// What isn't quite the same in any two flights, in radians: how straight the nozzle lets go,
    /// and how straight the fins stand after the last landing.
    skew: V3,
    trim: V3,
    cant: f64,
}

/// Bottle shapes: volume in litres, length and diameter in metres, empty mass.
fn shell(bottle: f64) -> (f64, f64, f64) {
    if bottle < 0.8 {
        (0.23, 0.065, 0.024)
    } else if bottle < 1.7 {
        (0.32, 0.09, 0.040)
    } else {
        (0.34, 0.11, 0.048)
    }
}

const NOSE_LEN: f64 = 0.16;

impl Rocket {
    pub fn new(d: Design, pos: V3, rot: Quat, wind: V3, seed: u64) -> Self {
        let mut n = Noise::new(seed);
        let air = (d.bottle - d.water).max(0.0) * 1e-3;
        // The gauge isn't exact, the air may still be warm from the pump, and some water runs out
        // while the rocket is put on the pad.
        let p = P_ATM + d.pressure * 1e5 * (1.0 + 0.025 * n.normal());
        let water = d.water * (1.0 - 0.04 * n.uniform());
        let temp = 293.0;
        Self {
            gust: [0.0; 3],
            phase: Phase::Pad,
            pos,
            vel: [0.0; 3],
            rot,
            spin: [0.0; 3],
            wind,
            felt: rot.unrotate([0.0, G, 0.0]),
            chute_open: false,
            fill: 0.0,
            water: water * 1e-3 * WATER,
            air_mass: p * air / (R_AIR * temp),
            air_temp: temp,
            max_height: 0.0,
            time: 0.0,
            start: pos,
            skew: [n.normal() * 0.006, 0.0, n.normal() * 0.006],
            trim: [n.normal() * 0.007, 0.0, n.normal() * 0.007],
            cant: n.normal() * 0.006,
            noise: n,
            d,
        }
    }

    pub fn length(&self) -> f64 {
        shell(self.d.bottle).0 + if self.d.nose_cone { NOSE_LEN } else { 0.0 }
    }

    /// Mass, distance of its centre from the nozzle, and pitch inertia.
    pub fn balance(&self) -> (f64, f64, f64) {
        let (l, _, shell_mass) = shell(self.d.bottle);
        let water_height = l * (self.water / WATER) / (self.d.bottle * 1e-3);
        let mut m = 0.0;
        let mut at = 0.0;
        let mut second = 0.0;
        let mut put = |mass: f64, y: f64, size: f64| {
            m += mass;
            at += mass * y;
            second += mass * (y * y + size * size / 12.0);
        };
        put(shell_mass, l / 2.0, l);
        put(self.water, water_height / 2.0, water_height);
        put(self.air_mass, l / 2.0, l);
        put(self.d.fins as f64 * 0.009, 0.05, 0.1);
        if self.d.nose_cone {
            put(0.035, l + NOSE_LEN * 0.4, NOSE_LEN);
        }
        put(self.d.payload + if self.d.parachute { 0.03 } else { 0.0 }, l + 0.05, 0.08);
        let c = at / m;
        (m, c, second - m * c * c)
    }

    /// The normal force slope of the fins: 9 cm by 10 cm, at the bottle's lower end.
    fn fins(&self) -> f64 {
        let dia = shell(self.d.bottle).1;
        let n = self.d.fins as f64;
        let (span, chord): (f64, f64) = (0.09, 0.10);
        let r = dia / 2.0;
        if self.d.fins < 3 {
            // Two fins steady only one plane; count half their effect.
            n * 0.5 * 2.0
        } else {
            let mid = 1.0 + (2.0 * span / (2.0 * chord)).powi(2);
            (1.0 + r / (span + r)) * 4.0 * n * (span / dia).powi(2) / (1.0 + mid.sqrt())
        }
    }

    /// Barrowman's sums: normal force slope and centre of pressure from the nozzle.
    pub fn aero(&self) -> (f64, f64) {
        let l = shell(self.d.bottle).0;
        let nose = 2.0;
        let nose_at = if self.d.nose_cone { l + NOSE_LEN * 0.45 } else { l - 0.03 };
        let fins = self.fins();
        // A long blunt body adds lift of its own near its middle.
        let body = 0.6;
        let slope = nose + fins + body;
        (slope, (nose * nose_at + fins * 0.05 + body * l * 0.5) / slope)
    }

    /// Centre of pressure behind centre of mass, in bottle diameters: 1 or more flies straight.
    pub fn stability(&self) -> f64 {
        (self.balance().1 - self.aero().1) / shell(self.d.bottle).1
    }

    pub fn pressure_bar(&self) -> f64 {
        let vol = self.d.bottle * 1e-3 - self.water / WATER;
        (self.air_mass * R_AIR * self.air_temp / vol - P_ATM) / 1e5
    }

    pub fn launch(&mut self) {
        if self.phase == Phase::Pad {
            self.phase = if self.water > 0.0 { Phase::Water } else { Phase::Air };
        }
    }

    pub fn deploy(&mut self) {
        if self.d.parachute && self.phase != Phase::Pad {
            self.chute_open = true;
        }
    }

    /// Average thrust over `dt`, using up water and air.
    fn motor(&mut self, dt: f64) -> f64 {
        const SUB: usize = 20;
        let h = dt / SUB as f64;
        let area = std::f64::consts::PI / 4.0 * (self.d.nozzle_mm * 1e-3).powi(2);
        let bottle = self.d.bottle * 1e-3;
        let mut impulse = 0.0;
        for _ in 0..SUB {
            let vol = bottle - self.water / WATER;
            let p = self.air_mass * R_AIR * self.air_temp / vol;
            if p <= P_ATM * 1.001 {
                self.phase = Phase::Coast;
                break;
            }
            if self.water > 0.0 {
                let ve = (2.0 * (p - P_ATM) / WATER).sqrt() * 0.97;
                let dm = (WATER * area * ve * h).min(self.water);
                self.water -= dm;
                impulse += dm * ve;
                // The air does work as it expands, and cools.
                let grown = dm / WATER;
                self.air_temp *= (vol / (vol + grown)).powf(GAMMA - 1.0);
                if self.water <= 1e-9 {
                    self.water = 0.0;
                    self.phase = Phase::Air;
                }
            } else {
                let t = self.air_temp;
                let ratio = P_ATM / p;
                let (flow, ve, pe) = if ratio < 0.528 {
                    let flow = p * (GAMMA / (R_AIR * t)).sqrt() * 0.5787;
                    (flow, (2.0 * GAMMA / (GAMMA + 1.0) * R_AIR * t).sqrt(), 0.528 * p)
                } else {
                    let ve = (2.0 * GAMMA / (GAMMA - 1.0)
                        * R_AIR
                        * t
                        * (1.0 - ratio.powf((GAMMA - 1.0) / GAMMA)))
                    .sqrt();
                    let rho = p / (R_AIR * t) * ratio.powf(1.0 / GAMMA);
                    (rho * ve, ve, P_ATM)
                };
                let dm = (flow * area * 0.9 * h).min(self.air_mass * 0.5);
                impulse += dm * ve + (pe - P_ATM) * area * h;
                let left = self.air_mass - dm;
                self.air_temp *= (left / self.air_mass).powf(GAMMA - 1.0);
                self.air_mass = left;
            }
        }
        impulse / dt
    }

    /// The wind where the rocket is: stronger further up, and in gusts that it flies through.
    fn blow(&mut self) -> V3 {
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

    /// Advances one millisecond. Ground and obstacles are the caller's business.
    pub fn step(&mut self) {
        if matches!(self.phase, Phase::Pad | Phase::Down) {
            self.felt = self.rot.unrotate([0.0, G, 0.0]);
            return;
        }
        self.time += DT;
        let up = self.rot.rotate([0.0, 1.0, 0.0]);
        let thrust = if self.phase == Phase::Coast { 0.0 } else { self.motor(DT) };
        let (mass, cg, inertia) = self.balance();
        let (_, dia, _) = shell(self.d.bottle);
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
            let sin = len(side);
            let cd = if self.d.nose_cone { 0.34 } else { 0.75 } + 0.02 * self.d.fins as f64 + 1.3 * sin * sin;
            force = sub(force, mul(dir, q * area * cd));
            let (slope, cp) = self.aero();
            let normal = mul(side, -q * area * slope);
            force = add(force, normal);
            // The normal force acts at the centre of pressure and turns the rocket about its
            // centre of mass.
            torque = cross(mul(up, cp - cg), normal);
            // Fins that stand a little crooked push sideways and make it roll.
            let push = mul(self.rot.rotate(self.trim), q * area * self.fins());
            force = add(force, push);
            torque = add(torque, cross(mul(up, 0.05 - cg), push));
            torque = add(torque, mul(up, q * area * self.fins() * self.cant * dia));
            // Fins sweeping through the air damp the swing.
            let damping = rho * speed * area * (0.12 + 0.25 * self.d.fins as f64) * 0.1;
            let spin_world = self.rot.rotate(self.spin);
            torque = sub(torque, mul(spin_world, damping));
        }
        torque = add(torque, self.rot.rotate(cross(mul([0.0, 1.0, 0.0], -cg), mul(self.skew, thrust))));
        if self.chute_open {
            self.fill = (self.fill + DT / 0.6).min(1.0);
            // 60 cm canopy, pulling on the nose.
            let pull = mul(air, -0.5 * rho * speed * 0.42 * self.fill);
            force = add(force, pull);
            torque = add(torque, cross(mul(up, self.length() - cg), pull));
        }
        let gravity = [0.0, -G * mass, 0.0];
        let on_tube = len(sub(self.pos, self.start)) < 0.25 && self.time < 1.0;
        if on_tube {
            // The launch tube only lets it slide along itself, and holds it up.
            let push = (dot(add(force, gravity), up)).max(0.0);
            let acc = mul(up, push / mass);
            self.felt = self.rot.unrotate(add(acc, [0.0, G, 0.0]));
            self.vel = add(self.vel, mul(acc, DT));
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

    #[test]
    fn no_two_flights_are_the_same() {
        let d = Design { payload: 0.08, ..Default::default() };
        let mut tops = Vec::new();
        let mut spots: Vec<V3> = Vec::new();
        for seed in 1..=12 {
            let mut r = Rocket::new(d, [0.0, 0.3, 0.0], UP, [1.8, 0.0, 0.7], seed);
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

    const UP: Quat = Quat([0.0, 0.0, 0.0, 1.0]);

    fn fly(d: Design) -> (Rocket, f64) {
        let mut r = Rocket::new(d, [0.0, 0.3, 0.0], UP, [0.0; 3], 1);
        r.launch();
        let mut peak: f64 = 0.0;
        for _ in 0..30_000 {
            r.step();
            peak = peak.max(len(r.felt) / G);
            if r.pos[1] < 0.0 {
                break;
            }
        }
        (r, peak)
    }

    #[test]
    fn two_litre_rocket_flies_like_a_real_one() {
        // A 2 l bottle a third full at 5 bar with 80 g of payload reaches a few tens of metres.
        let (r, peak) = fly(Design { payload: 0.08, ..Default::default() });
        println!("height {:.1} m, peak {peak:.0} g, {:.1} s", r.max_height, r.time);
        assert!((35.0..90.0).contains(&r.max_height));
        assert!((20.0..120.0).contains(&peak));
        assert!((4.0..10.0).contains(&r.time));
    }

    #[test]
    fn water_helps_but_not_too_much() {
        let h = |water| fly(Design { water, payload: 0.08, ..Default::default() }).0.max_height;
        let (dry, third, brim) = (h(0.0), h(0.6), h(1.8));
        println!("dry {dry:.1} third {third:.1} brim {brim:.1}");
        assert!(third > dry && third > brim);
    }

    #[test]
    fn energy_adds_up() {
        // Kinetic energy at burnout can't exceed the work stored in the air.
        let mut r = Rocket::new(Design::default(), [0.0; 3], UP, [0.0; 3], 1);
        let v = (r.d.bottle - r.d.water) * 1e-3;
        let p = P_ATM + r.d.pressure * 1e5;
        let work = p * v / 0.4 * (1.0 - (P_ATM / p).powf(0.4 / 1.4));
        r.launch();
        while r.phase != Phase::Coast {
            r.step();
        }
        let ke = 0.5 * r.balance().0 * len(r.vel).powi(2);
        println!("burnout {:.1} m/s after {:.0} ms: {ke:.0} J of {work:.0} J", len(r.vel), r.time * 1e3);
        assert!(ke < work * 0.8 && ke > work * 0.05);
    }

    #[test]
    fn fins_and_nose_weight_keep_it_straight() {
        let good = Rocket::new(Design { payload: 0.08, water: 0.0, ..Default::default() }, [0.0; 3], UP, [0.0; 3], 1);
        let bad = Rocket::new(Design { fins: 0, nose_cone: false, ..Default::default() }, [0.0; 3], UP, [0.0; 3], 1);
        println!("stability {:.2} and {:.2}", good.stability(), bad.stability());
        assert!(good.stability() > 1.0 && bad.stability() < 0.0);
        let a = fly(Design { payload: 0.08, ..Default::default() }).0.max_height;
        let b = fly(Design { fins: 0, nose_cone: false, payload: 0.0, ..Default::default() }).0.max_height;
        assert!(a > b * 1.5, "{a} against {b}");
    }

    #[test]
    fn parachute_slows_the_fall() {
        let mut r = Rocket::new(Design { payload: 0.08, parachute: true, ..Default::default() }, [0.0; 3], UP, [0.0; 3], 1);
        r.launch();
        while r.vel[1] > 0.0 || r.time < 0.5 {
            r.step();
        }
        r.deploy();
        for _ in 0..4000 {
            r.step();
        }
        println!("falls at {:.1} m/s", -r.vel[1]);
        assert!((1.5..6.0).contains(&-r.vel[1]));
    }
}
