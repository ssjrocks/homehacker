//! What a printed part is worth as a propeller, worked out from nothing but its shape and its plastic: how wide
//! and how steep its blades are at every radius, what the air makes of that, and at what speed it flies apart.
//! Shapes are in millimetres, with the shaft along y through the origin and the thrust towards +y when it turns
//! the right way. What comes out is in metres, kilograms and radians a second.

use crate::printed::Made;
use crate::shape::{self, Tri};
use crate::wheel::swing;
use serde::Serialize;
use std::f64::consts::{PI, TAU};

const AIR: f64 = 1.2;
/// Radii that are looked at, and the speed the air is worked out for.
const RINGS: usize = 30;
const SPEED: f64 = 600.0;
const SKIN: f64 = 0.8;
/// Lines and layers gather the stress: it goes at that share of what a smooth bar takes.
const NOTCH: f64 = 1.5;

#[derive(Serialize, Clone, Debug, Default)]
pub struct Blade {
    /// Diameter and pitch, and which way it has to turn: 1 to the left as seen from above, -1 for its mirror image.
    pub d: f64,
    pub pitch: f64,
    pub hand: f64,
    /// Thrust, and the torque it takes for that, against a bought one of the same diameter and pitch.
    pub lift: f64,
    pub brake: f64,
    /// Radians a second that it flies apart at, how far out it gives way, and how thick it is there.
    pub burst: f64,
    pub root: f64,
    pub thick: f64,
    /// Where that blade is, as an angle from z to x.
    pub way: f64,
    /// 1 when its layers lie across the blade that gives way.
    pub grain: f64,
    /// Radians a second at which its blades have twisted themselves flat.
    pub soft: f64,
    pub inertia: f64,
    /// Kilograms times metres that its middle of mass is off the shaft, along x and z.
    pub heavy: [f64; 2],
    pub blades: usize,
}

/// A blade cut at some radius. Lengths in millimetres.
#[derive(Clone, Copy, Debug)]
struct Section {
    r: f64,
    /// Where it is round the shaft.
    way: f64,
    chord: f64,
    /// How steeply it rises towards the left, radians.
    slope: f64,
    camber: f64,
    thick: f64,
    area: f64,
}

/// How high the top and the bottom are above each spot.
struct Map {
    n: usize,
    cell: f64,
    top: Vec<f32>,
    under: Vec<f32>,
}

impl Map {
    fn new(tris: &[Tri], reach: f64) -> Self {
        let cell = (reach / 260.0).max(0.2);
        let n = (2.0 * reach / cell).ceil() as usize + 2;
        let (mut top, mut under) = (vec![f32::MIN; n * n], vec![f32::MAX; n * n]);
        let at = |v: f64| (v + reach) / cell + 0.5;
        for t in tris {
            let p = t.map(|p| [at(p[0]), at(p[2])]);
            let lo = [0, 1].map(|k| p.iter().map(|q| q[k]).fold(f64::MAX, f64::min).ceil().max(0.0) as usize);
            let hi = [0, 1].map(|k| (p.iter().map(|q| q[k]).fold(f64::MIN, f64::max).floor().max(0.0) as usize).min(n - 1));
            let whole = (p[1][0] - p[0][0]) * (p[2][1] - p[0][1]) - (p[2][0] - p[0][0]) * (p[1][1] - p[0][1]);
            if whole.abs() < 1e-9 {
                continue;
            }
            for i in lo[0]..=hi[0] {
                for j in lo[1]..=hi[1] {
                    let q = [i as f64, j as f64];
                    let part = |a: [f64; 2], b: [f64; 2]| ((b[0] - a[0]) * (q[1] - a[1]) - (q[0] - a[0]) * (b[1] - a[1])) / whole;
                    let (w2, w0) = (part(p[0], p[1]), part(p[1], p[2]));
                    let w1 = 1.0 - w0 - w2;
                    if w0 < -1e-9 || w1 < -1e-9 || w2 < -1e-9 {
                        continue;
                    }
                    let y = (w0 * t[0][1] + w1 * t[1][1] + w2 * t[2][1]) as f32;
                    let k = i * n + j;
                    (top[k], under[k]) = (top[k].max(y), under[k].min(y));
                }
            }
        }
        Self { n, cell, top, under }
    }

    /// Top and bottom at a spot, between the cells round it.
    fn at(&self, x: f64, z: f64) -> Option<(f64, f64)> {
        let half = (self.n - 2) as f64 / 2.0 * self.cell;
        let (x, z) = ((x + half) / self.cell + 0.5, (z + half) / self.cell + 0.5);
        if x < 0.0 || z < 0.0 || x >= (self.n - 1) as f64 || z >= (self.n - 1) as f64 {
            return None;
        }
        let (i, j) = (x as usize, z as usize);
        let (a, b) = (x - i as f64, z - j as f64);
        let (mut whole, mut top, mut under) = (0.0, 0.0, 0.0);
        for (k, w) in [(0, (1.0 - a) * (1.0 - b)), (1, (1.0 - a) * b), (self.n, a * (1.0 - b)), (self.n + 1, a * b)] {
            let k = i * self.n + j + k;
            if self.top[k] > self.under[k] {
                whole += w;
                top += w * self.top[k] as f64;
                under += w * self.under[k] as f64;
            }
        }
        (whole > 0.5).then(|| (top / whole, under / whole))
    }
}

/// The blades that a circle of this radius cuts.
fn sections(map: &Map, r: f64) -> Vec<Section> {
    let n = ((TAU * r / 0.4) as usize).clamp(48, 2400);
    let step = TAU / n as f64;
    let seen: Vec<Option<(f64, f64)>> = (0..n).map(|i| { let (s, c) = (i as f64 * step).sin_cos(); map.at(r * s, r * c) }).collect();
    let Some(gap) = seen.iter().position(Option::is_none) else { return Vec::new() };
    let mut out = Vec::new();
    let mut run: Vec<(f64, f64, f64)> = Vec::new();
    for k in 1..=n {
        let i = (gap + k) % n;
        if let Some((top, under)) = seen[i] {
            run.push(((gap + k) as f64 * step, top, under));
            continue;
        }
        if run.len() > 2 {
            let ds = step * r;
            let m = run.len() as f64;
            let way = run.iter().map(|p| p.0).sum::<f64>() / m;
            let mid = |p: &(f64, f64, f64)| (p.1 + p.2) / 2.0;
            let high = run.iter().map(mid).sum::<f64>() / m;
            let (mut a, mut b) = (0.0, 0.0);
            for p in &run {
                a += (p.0 - way) * r * (mid(p) - high);
                b += ((p.0 - way) * r).powi(2);
            }
            let rise = a / b.max(1e-9);
            // How far its middle line bulges above the straight one between its edges.
            let q = run.len() / 4;
            let bulge = run[q..run.len() - q].iter().map(|p| mid(p) - high - rise * (p.0 - way) * r).sum::<f64>() / (run.len() - 2 * q) as f64;
            let flat = run.iter().map(|p| p.1 - p.2).fold(0.0, f64::max);
            let slope = rise.atan();
            let chord = m * ds / slope.cos();
            let area = run.iter().map(|p| (p.1 - p.2) * ds).sum();
            // Of a bulge the mean over the middle half, less that over all, is a quarter of its height.
            out.push(Section { r, way: way.rem_euclid(TAU), chord, slope, camber: 4.0 * bulge / chord, thick: flat * slope.cos(), area });
        }
        run.clear();
    }
    out
}

/// Thrust and torque of some blades at `SPEED`, and the thrust of each section. Lengths in metres.
fn air(rings: &[Vec<Section>], step: f64, hand: f64, tip: f64) -> (f64, f64, Vec<Vec<f64>>) {
    let (mut thrust, mut torque, mut each) = (0.0, 0.0, Vec::new());
    for ring in rings {
        let mut lifts = vec![0.0; ring.len()];
        if let Some(r) = ring.first().map(|s| s.r * 1e-3) {
            let blades = ring.len() as f64;
            // The air that is drawn in turns the wind that the blades meet; it settles where both give the same push.
            let push = |v: f64| {
                let (mut up, mut back) = (0.0, 0.0);
                let mut own = Vec::with_capacity(ring.len());
                for s in ring {
                    let turn = SPEED * r;
                    let meets = v.atan2(turn);
                    let (cl, cd) = foil(s.slope * hand - meets, s.camber, s.thick / s.chord);
                    let q = 0.5 * AIR * (turn * turn + v * v) * s.chord * 1e-3 * step;
                    let f = q * (cl * meets.cos() - cd * meets.sin());
                    up += f;
                    back += q * (cl * meets.sin() + cd * meets.cos()) * r;
                    own.push(f);
                }
                (up, back, own)
            };
            let (mut lo, mut hi) = (-0.5 * SPEED * r, SPEED * r);
            for _ in 0..30 {
                let v = (lo + hi) / 2.0;
                let turned = (v.abs() / (SPEED * r)).atan().max(0.02);
                let end = 2.0 / PI * (-blades / 2.0 * (tip - r).max(1e-4) / (r * turned.sin())).exp().acos();
                let takes = 4.0 * PI * AIR * r * v * v.abs() * step * end.max(0.05);
                if push(v).0 > takes { lo = v } else { hi = v }
            }
            let (up, back, own) = push((lo + hi) / 2.0);
            thrust += up;
            torque += back;
            lifts = own;
        }
        each.push(lifts);
    }
    (thrust, torque, each)
}

/// Lift and drag of a small, slow blade, by the angle it meets the air at.
fn foil(alpha: f64, camber: f64, thick: f64) -> (f64, f64) {
    let tilt = alpha + 2.0 * camber.clamp(-0.12, 0.12);
    let torn = ((tilt.abs() - 0.22) / 0.12).clamp(0.0, 1.0);
    let lift = 5.5 * tilt.clamp(-0.22, 0.22) * (1.0 - torn) + torn * 1.1 * (2.0 * alpha).sin();
    let drag = 0.02 + 1.2 * (thick - 0.08).max(0.0).powi(2) + 0.02 * lift * lift + torn * 1.8 * alpha.sin().powi(2);
    (lift, drag)
}

/// Two blades as they are sold: what others are measured against. `d` and `pitch` in millimetres.
fn bought(d: f64, pitch: f64) -> Vec<Vec<Section>> {
    radii(d / 2.0).map(|r| {
        let x = 2.0 * r / d;
        let chord = d / 2.0 * (0.19 - 0.22 * (x - 0.4).powi(2));
        let one = Section { r, way: 0.0, chord, slope: (pitch / (TAU * r)).atan(), camber: 0.04, thick: 0.09 * chord, area: 0.065 * chord * chord };
        if x < 0.12 { Vec::new() } else { vec![one, Section { way: PI, ..one }] }
    }).collect()
}

fn radii(tip: f64) -> impl Iterator<Item = f64> {
    (0..RINGS).map(move |i| tip * (i as f64 + 0.5) / RINGS as f64)
}

/// None when there is nothing on it that could move air.
pub fn blade(tris: &[Tri], mass: f64, made: &Made) -> Option<Blade> {
    let tip = tris.iter().flatten().map(|p| p[0].hypot(p[2])).fold(0.0, f64::max);
    if tip < 10.0 {
        return None;
    }
    let map = Map::new(tris, tip + 1.0);
    let rings: Vec<Vec<Section>> = radii(tip).map(|r| sections(&map, r)).collect();
    let step = tip / RINGS as f64;
    // Which way it turns, and how steep it is: the outer part of the blades counts most.
    let (mut whole, mut far) = (0.0, 0.0);
    for s in rings.iter().flatten().filter(|s| s.r > tip * 0.3) {
        let w = s.chord * s.r * s.r;
        whole += w;
        far += w * TAU * s.r * s.slope.tan();
    }
    if whole <= 0.0 {
        return None;
    }
    let (hand, pitch) = (if far < 0.0 { -1.0 } else { 1.0 }, (far / whole).abs().min(tip * 4.0));
    let mm = 1e-3;
    let (thrust, torque, each) = air(&rings, step * mm, hand, tip * mm);
    let (t0, q0, _) = air(&bought(tip * 2.0, pitch), step * mm, 1.0, tip * mm);
    let (volume, middle) = shape::volume(tris);
    let dense = mass / (volume.max(1.0) * mm * mm * mm);

    // Each blade by itself: what is on it further out pulls at it, and the air bends it up.
    let ways: Vec<f64> = rings[RINGS / 2].iter().map(|s| s.way).collect();
    let mut b = Blade { d: tip * 2.0 * mm, pitch: pitch * mm, hand, lift: (thrust / t0.max(1e-6)).clamp(0.0, 4.0), brake: (torque / q0.max(1e-9)).clamp(0.05, 12.0), burst: 1e5, soft: 1e5, blades: ways.len(), ..Default::default() };
    let down = shape::unit(made.down);
    let hub = rings.iter().position(|r| !r.is_empty()).unwrap_or(0);
    for (k, way) in ways.iter().enumerate() {
        let apart = |s: &Section| ((s.way - way + PI).rem_euclid(TAU) - PI).abs();
        // The section of this blade at each radius, with the thrust of that stretch.
        let own: Vec<Option<(Section, f64)>> = rings.iter().zip(&each)
            .map(|(ring, lift)| ring.iter().zip(lift).filter(|(s, _)| ways.iter().enumerate().all(|(j, w)| j == k || ((s.way - w + PI).rem_euclid(TAU) - PI).abs() >= apart(s)))
                .min_by(|a, b| apart(a.0).total_cmp(&apart(b.0))).map(|(s, l)| (*s, *l)))
            .collect();
        let grain = (down[0] * way.sin() + down[2] * way.cos()).abs();
        let strong = made.strong * (1.0 - (1.0 - made.between) * grain) / NOTCH * 1e6;
        let solid = |t: f64, bent: bool| {
            let core = ((t - 2.0 * SKIN) / t.max(0.1)).max(0.0);
            1.0 - core.powi(if bent { 3 } else { 1 }) * (1.0 - made.infill)
        };
        let (mut pull, mut lift, mut bend) = (0.0, 0.0, 0.0);
        let mut twist = Vec::new();
        let mut screw = 0.0;
        for i in (hub..RINGS).rev() {
            let Some((s, l)) = own[i] else { continue };
            let r = s.r * mm;
            // Turning fast also pulls a blade straight again, which takes away a good part of the bending.
            bend += lift * step * mm;
            lift += l * 0.6;
            let area = s.area * mm * mm;
            let stress = pull / (area * solid(s.thick, false)) + bend.abs() / (area * s.thick * mm / 7.0 * solid(s.thick, true));
            let most = SPEED * (strong / stress.max(1.0)).sqrt();
            if most < b.burst && i + 1 < RINGS {
                (b.burst, b.root, b.thick, b.grain, b.way) = (most, r, s.thick * mm, grain, *way);
            }
            pull += dense * area * step * mm * r * SPEED * SPEED;
            // The pull also wants to turn every slice of the blade flat, and only its stiffness keeps it up.
            screw += dense * (s.chord * mm).powi(3) * s.thick * mm / 12.0 * 0.7 * s.slope.sin() * s.slope.cos() * SPEED * SPEED * step * mm;
            let firm = made.stiff * 1e9 * s.chord * mm * (s.thick * mm).powi(3) / 3.0 * 0.6 * solid(s.thick, true);
            twist.push((s, screw / firm * step * mm));
        }
        // The hub holds what is left: a ring round the shaft, cut on both sides of it.
        let ring: f64 = [way + PI / 2.0, way - PI / 2.0].iter().map(|a| {
            (0..80).map(|i| i as f64 * 0.25).take_while(|r| *r < tip * 0.3).filter_map(|r| map.at(r * a.sin(), r * a.cos())).map(|(t, u)| (t - u) * 0.25).sum::<f64>()
        }).sum();
        let most = SPEED * (strong * ring * mm * mm / pull.max(1e-9)).sqrt();
        if most < b.burst {
            (b.burst, b.root, b.thick, b.grain, b.way) = (most, 0.0, 0.0, grain, *way);
        }
        // How flat its outer part has been turned, from the root outwards.
        let (mut turned, mut done) = (0.0, false);
        for (s, t) in twist.iter().rev() {
            turned += t;
            if s.r > tip * 0.75 && !done {
                done = true;
                b.soft = b.soft.min(SPEED * (s.slope.abs().max(0.02) / turned.abs().max(1e-9)).sqrt());
            }
        }
    }
    b.inertia = mass * swing(tris, 1) * mm * mm;
    b.heavy = [mass * middle[0] * mm, mass * middle[2] * mm];
    Some(b)
}

#[cfg(test)]
pub mod tests {
    use super::*;

    pub const PLA: Made = Made { strong: 50.0, between: 0.55, stiff: 1.28, infill: 1.0, down: [0.0, -1.0, 0.0] };

    /// Blades with a pitch, as wide as bought ones, `thick` at their roots, on a hub with a hole.
    pub fn prop(d: f64, pitch: f64, thick: f64, ways: &[f64]) -> Vec<Tri> {
        const N: usize = 24;
        const M: usize = 40;
        let tip = d / 2.0;
        let mut t = Vec::new();
        for way in ways {
            let point = |i: usize, j: usize| {
                let r = 5.0 + (tip - 5.0) * i as f64 / M as f64;
                let x = r / tip;
                let chord = tip * (0.19 - 0.22 * (x - 0.4).powi(2));
                let a = j as f64 / N as f64 * TAU;
                let k = (1.0 - a.cos()) / 2.0;
                let h = thick * (1.0 - 0.75 * x) / 2.0;
                // An oval on a bent middle line, from its back edge to its front.
                let (s, y) = ((k - 0.5) * chord, h * a.sin() + 0.04 * chord * 4.0 * k * (1.0 - k));
                let slope = (pitch / (TAU * r)).atan();
                let (s, y) = (s * slope.cos() - y * slope.sin(), s * slope.sin() + y * slope.cos());
                let w = way + s / r;
                [r * w.sin(), y, r * w.cos()]
            };
            for i in 0..M {
                for j in 0..N {
                    let (a, b, c, e) = (point(i, j), point(i + 1, j), point(i + 1, (j + 1) % N), point(i, (j + 1) % N));
                    t.extend([[a, b, c], [a, c, e]]);
                }
            }
            for i in [0, M] {
                for j in 1..N - 1 {
                    let (a, b, c) = (point(i, 0), point(i, j), point(i, j + 1));
                    t.push(if i == 0 { [a, b, c] } else { [a, c, b] });
                }
            }
        }
        // The ring round the shaft.
        for (x, y) in crate::wheel::tests::ring(|_| 7.0, 2.6, 8.0, 0.0).chunks(2).map(|c| (c[0], c[1])) {
            t.extend([x, y].map(|t| t.map(|p| [p[2], p[0], p[1]])));
        }
        t
    }

    fn grams(t: &[Tri]) -> f64 {
        shape::volume(t).0 * 1.24e-6
    }

    #[test]
    fn a_copy_of_a_bought_one() {
        let t = prop(254.0, 114.0, 4.0, &[0.0, PI]);
        let start = std::time::Instant::now();
        let b = blade(&t, grams(&t), &PLA).unwrap();
        println!("{b:#?}\n{:?}, {:.1} g", start.elapsed(), grams(&t) * 1e3);
        assert!((b.d - 0.254).abs() < 1e-3 && (b.pitch - 0.114).abs() < 0.006 && b.hand == 1.0 && b.blades == 2, "{b:?}");
        assert!((0.88..1.12).contains(&b.lift) && (0.85..1.25).contains(&b.brake), "{} {}", b.lift, b.brake);
        assert!(b.heavy[0].hypot(b.heavy[1]) < 1e-7, "{:?}", b.heavy);
        // It takes a hovering drone's 6000 turns a minute, and the 10000 of full power.
        assert!(b.burst > 1100.0 && b.soft > 1500.0, "{} {}", b.burst, b.soft);
        // Its mirror image turns the other way, and pushes as well.
        let m: Vec<Tri> = t.iter().map(|t| [t[0], t[2], t[1]].map(|p| [-p[0], p[1], p[2]])).collect();
        let c = blade(&m, grams(&t), &PLA).unwrap();
        assert!(c.hand == -1.0 && (c.lift / b.lift - 1.0).abs() < 0.03 && (c.pitch / b.pitch - 1.0).abs() < 0.03, "{c:?}");
    }

    #[test]
    fn thin_soft_and_standing_ones_give_way() {
        let of = |thick: f64, made: &Made| {
            let t = prop(254.0, 114.0, thick, &[0.0, PI]);
            blade(&t, grams(&t), made).unwrap()
        };
        let good = of(4.0, &PLA);
        let thin = of(1.4, &PLA);
        println!("{} {}", good.burst, thin.burst);
        assert!(thin.burst < 750.0 && thin.burst < good.burst * 0.65);
        // Printed standing on a tip, the layers lie across the blades.
        let standing = of(4.0, &Made { down: [0.0, 0.0, 1.0], ..PLA });
        assert!((standing.burst / good.burst - 0.55f64.sqrt()).abs() < 0.05 && standing.grain > 0.9, "{standing:?}");
        let rubber = of(4.0, &Made { stiff: 0.012, strong: 26.0, ..PLA });
        assert!(rubber.soft < 700.0 && good.soft > rubber.soft * 5.0, "{} {}", rubber.soft, good.soft);
    }

    #[test]
    fn one_blade_shakes_and_a_plate_does_nothing() {
        let t = prop(200.0, 100.0, 4.0, &[0.0]);
        let b = blade(&t, grams(&t), &PLA).unwrap();
        assert!(b.blades == 1 && b.lift < 0.75 && b.heavy[1] > grams(&t) * 0.02, "{b:?}");
        // Three blades push more, and take more for it.
        let t = prop(200.0, 100.0, 4.0, &[0.0, TAU / 3.0, 2.0 * TAU / 3.0]);
        let c = blade(&t, grams(&t), &PLA).unwrap();
        assert!(c.blades == 3 && c.lift > 1.1 && c.brake > 1.2, "{c:?}");
        let bar = shape::tests::block([-100.0, -1.0, -8.0], [100.0, 1.0, 8.0]);
        let p = blade(&bar, 0.004, &PLA).unwrap();
        assert!(p.pitch < 0.004 && p.lift < 0.3, "{p:?}");
    }
}
