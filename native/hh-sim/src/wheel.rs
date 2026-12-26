//! What a printed part is worth as a wheel, worked out from nothing but its shape and its plastic: how round it
//! is about its hole, how wide it stands, what its tread digs into. Shapes are in millimetres, with the axle along
//! x through the origin; angles go from y to z. What comes out is in metres and kilograms.

use crate::printed::Made;
use crate::shape::{self, Tri};
use serde::Serialize;
use std::f64::consts::TAU;

/// Angles that the outline is known at.
pub const ROUND: usize = 120;
const LANES: usize = 48;

#[derive(Serialize, Clone, Debug)]
pub struct Tyre {
    pub grip: [f64; 5],
    pub roll: [f64; 5],
    pub bite: f64,
    pub spring: f64,
}

#[derive(Serialize, Clone, Debug)]
pub struct Wheel {
    /// Its mean radius, and half the width it stands on.
    pub r: f64,
    pub w: f64,
    /// How far a flat ground is from the axle, for each angle that points down.
    pub shape: Vec<f64>,
    /// How far the axle rises and falls in a turn, how much of that its hole is to blame for (metres that it
    /// sits off the middle), and how much is left when that is taken away.
    pub hop: f64,
    pub off: f64,
    pub oval: f64,
    pub inertia: f64,
    /// Kilograms times metres that its middle of mass is off the axle, along y and z.
    pub heavy: [f64; 2],
    /// Depth of its tread, and how well that digs in: 0 for a smooth wheel, 1 for deep knobs with room between.
    pub tread: f64,
    pub lugs: f64,
    /// 0 for hard plastic, 1 for rubber.
    pub soft: f64,
    pub tyre: Tyre,
}

/// How rubbery a plastic is, from its shear modulus in GPa.
pub fn softness(stiff: f64) -> f64 {
    (1.0 - (stiff.max(1e-3) / 0.01).ln() / 100f64.ln()).clamp(0.0, 1.0)
}

/// Moment of inertia about an axis (0 x, 1 y, 2 z) through the origin for each unit of mass, in mm2.
pub fn swing(tris: &[Tri], axis: usize) -> f64 {
    let (u, v) = ((axis + 1) % 3, (axis + 2) % 3);
    let (mut whole, mut far) = (0.0, 0.0);
    for t in tris {
        let vol = shape::dot(t[0], shape::cross(t[1], t[2])) / 6.0;
        whole += vol;
        for k in [u, v] {
            let p = t.map(|p| p[k]);
            far += vol / 10.0 * (p[0] * p[0] + p[1] * p[1] + p[2] * p[2] + p[0] * p[1] + p[1] * p[2] + p[2] * p[0]);
        }
    }
    if whole.abs() > 1e-9 { far / whole } else { 0.0 }
}

/// How far out the outline of a cut reaches at each of `n` angles, zero where there is nothing.
fn outline(cut: &shape::Slice, n: usize) -> Vec<f64> {
    let mut out = vec![0.0f64; n];
    let step = TAU / n as f64;
    for [a, b] in cut {
        let (from, to) = (a[1].atan2(a[0]), b[1].atan2(b[0]));
        let wide = (to - from + TAU * 1.5).rem_euclid(TAU) - TAU / 2.0;
        let (lo, hi) = if wide > 0.0 { (from, from + wide) } else { (from + wide, from) };
        // A corner right on a ray must not slip through between two lines.
        let mut i = (lo / step - 1e-6).ceil() as i64;
        while i as f64 * step <= hi + 1e-6 {
            let (s, c) = (i as f64 * step).sin_cos();
            // Where the ray in that direction meets the line.
            let d = [b[0] - a[0], b[1] - a[1]];
            let under = c * d[1] - s * d[0];
            if under.abs() > 1e-9 {
                let r = (a[0] * d[1] - a[1] * d[0]) / under;
                let k = &mut out[i.rem_euclid(n as i64) as usize];
                *k = k.max(r);
            }
            i += 1;
        }
    }
    out
}

/// None when there is no wheel in it.
pub fn wheel(tris: &[Tri], mass: f64, made: &Made) -> Option<Wheel> {
    let (low, high) = shape::bounds(tris);
    if tris.is_empty() || high[0] - low[0] < 1.0 {
        return None;
    }
    let shape: Vec<f64> = (0..ROUND)
        .map(|i| {
            let (s, c) = (i as f64 / ROUND as f64 * TAU).sin_cos();
            tris.iter().flatten().map(|p| p[1] * c + p[2] * s).fold(f64::MIN, f64::max)
        })
        .collect();
    let mean = shape.iter().sum::<f64>() / ROUND as f64;
    if mean < 5.0 || shape.iter().any(|h| *h < 1.0) {
        return None;
    }
    // The hole that is off centre makes a plain wave of it.
    let wave = |f: fn(f64) -> f64| shape.iter().enumerate().map(|(i, h)| h * f(i as f64 / ROUND as f64 * TAU)).sum::<f64>() * 2.0 / ROUND as f64;
    let (c1, s1) = (wave(f64::cos), wave(f64::sin));
    let gap = |f: &dyn Fn(usize) -> f64| {
        let (a, b) = (0..ROUND).map(f).fold((f64::MAX, f64::MIN), |(a, b), v| (a.min(v), b.max(v)));
        b - a
    };
    let hop = gap(&|i| shape[i]);
    let oval = gap(&|i| {
        let (s, c) = (i as f64 / ROUND as f64 * TAU).sin_cos();
        shape[i] - c1 * c - s1 * s
    });
    let soft = softness(made.stiff);

    // How wide it stands, and what is cut into that.
    let lane = (high[0] - low[0]) / LANES as f64;
    let at: Vec<f64> = (0..LANES).map(|i| low[0] + (i as f64 + 0.5) * lane).collect();
    let far: Vec<Vec<f64>> = shape::slices(tris, 0, &at).iter().map(|c| outline(c, ROUND * 2)).collect();
    // The most it reaches near each angle, whichever lane that is in.
    let near = ROUND * 2 / 30;
    let top: Vec<f64> = (0..ROUND * 2).map(|i| far.iter().map(|l| (0..=2 * near).map(|k| l[(i + ROUND * 2 + k - near) % (ROUND * 2)]).fold(0.0, f64::max)).fold(0.0, f64::max)).collect();
    // A soft one flattens a little, and stands on more of itself.
    let give = 0.5 + 1.0 * soft;
    let stands: Vec<&Vec<f64>> = far.iter().filter(|l| l.iter().zip(&top).filter(|(r, t)| **t - **r < give).count() * 8 > ROUND * 2).collect();
    let wide = (stands.len() as f64 * lane).max(1.0);
    let (mut open, mut deep, mut all) = (0.0, 0.0, 0.0);
    for (r, t) in stands.iter().flat_map(|l| l.iter().zip(&top)) {
        all += 1.0;
        if t - r > 0.5 {
            open += 1.0;
            deep += (t - r).min(8.0);
        }
    }
    let tread = if open > 0.0 { deep / open } else { 0.0 };
    let open = if all > 0.0 { open / all } else { 0.0 };
    let lugs = (1.0 - (-tread / 2.0f64).exp()) * (4.0 * open * (1.0 - open)).min(1.0);

    // Soft plastic holds on to things as rubber does; what is hard slides. In soft ground it is the tread that counts.
    let cling = 0.36 + 0.38 * soft;
    let grip = [cling * (1.0 - 0.15 * lugs), 0.24 + 0.22 * cling + 0.42 * lugs, 0.26 + 0.3 * cling + 0.36 * lugs, cling * 0.92, 0.07 + 0.15 * cling];
    // A narrow or small wheel sinks in, and climbs out of its own hole all the time (Bekker).
    let sinks = (26.0 / wide).cbrt() * (65.0 / (2.0 * mean)).powf(2.0 / 3.0) * (1.0 - 0.35 * lugs);
    let smooth = 0.012 + 0.024 * soft + 0.012 * lugs;
    let roll = [smooth, 0.1 * sinks + smooth * 0.5, 0.07 * sinks + smooth * 0.5, smooth, smooth];
    let tyre = Tyre { grip, roll, bite: 12.0 - 4.0 * soft, spring: 55.0 * (1.0 - soft) + soft * (18.0 + 30.0 * made.infill) };

    // Bumps finer than the spot it stands on are not felt.
    let k = 1 + (soft * 3.0).round() as usize;
    let mm = 1e-3;
    let felt = (0..ROUND).map(|i| (0..=2 * k).map(|j| shape[(i + ROUND + j - k) % ROUND]).sum::<f64>() / (2 * k + 1) as f64 * mm).collect();
    let middle = shape::volume(tris).1;
    Some(Wheel {
        r: mean * mm,
        w: wide / 2.0 * mm,
        shape: felt,
        hop: hop * mm,
        off: c1.hypot(s1) * mm,
        oval: oval * mm,
        inertia: mass * swing(tris, 0) * mm * mm,
        heavy: [mass * middle[1] * mm, mass * middle[2] * mm],
        tread: tread * mm,
        lugs,
        soft,
        tyre,
    })
}

#[cfg(test)]
pub mod tests {
    use super::*;

    pub const PLA: Made = Made { strong: 50.0, between: 0.55, stiff: 1.28, infill: 0.2, down: [1.0, 0.0, 0.0] };
    const FLEX: Made = Made { strong: 26.0, between: 0.85, stiff: 0.012, infill: 0.2, down: [1.0, 0.0, 0.0] };

    /// A ring along x: its outside by angle, a hole, and how far that hole is from its middle.
    pub fn ring(out: impl Fn(f64) -> f64, hole: f64, wide: f64, off: f64) -> Vec<Tri> {
        const N: usize = 240;
        let p = |i: usize, r: f64, x: f64, d: f64| {
            let a = i as f64 / N as f64 * TAU;
            [x, r * a.cos() - d, r * a.sin()]
        };
        let mut t = Vec::new();
        for i in 0..N {
            let (j, a, b) = (i + 1, i as f64 / N as f64 * TAU, (i + 1) as f64 / N as f64 * TAU);
            let (x0, x1) = (-wide / 2.0, wide / 2.0);
            let (o, q) = (|x| p(i, out(a), x, off), |x| p(j, out(b), x, off));
            let (h, g) = (|x| p(i, hole, x, 0.0), |x| p(j, hole, x, 0.0));
            t.extend([[o(x0), q(x0), q(x1)], [o(x0), q(x1), o(x1)]]);
            t.extend([[h(x0), g(x1), g(x0)], [h(x0), h(x1), g(x1)]]);
            t.extend([[o(x1), q(x1), g(x1)], [o(x1), g(x1), h(x1)]]);
            t.extend([[o(x0), g(x0), q(x0)], [o(x0), h(x0), g(x0)]]);
        }
        t
    }

    #[test]
    fn a_round_one() {
        let tris = ring(|_| 32.5, 2.6, 26.0, 0.0);
        assert_eq!(shape::open_edges(&tris), 0);
        assert!((shape::volume(&tris).0 / (TAU / 2.0 * (32.5f64.powi(2) - 2.6 * 2.6) * 26.0) - 1.0).abs() < 1e-3);
        let w = wheel(&tris, 0.04, &PLA).unwrap();
        assert!((w.r - 0.0325).abs() < 1e-5 && (w.w - 0.013).abs() < 1e-4 && w.hop < 2e-5, "{w:?}");
        assert!((w.inertia / (0.5 * 0.04 * (0.0325f64.powi(2) + 0.0026f64.powi(2))) - 1.0).abs() < 1e-3, "{}", w.inertia);
        assert!(w.lugs == 0.0 && w.heavy[0].abs() < 1e-9, "{w:?}");
        // Hard plastic slides where rubber holds, and rolls more easily.
        let f = wheel(&tris, 0.04, &FLEX).unwrap();
        assert!(w.tyre.grip[0] < 0.4 && f.tyre.grip[0] > 0.68 && w.tyre.roll[0] < f.tyre.roll[0], "{:?} {:?}", w.tyre, f.tyre);
        assert!(w.tyre.spring > 50.0 && f.tyre.spring < 28.0);
    }

    #[test]
    fn one_with_its_hole_off_centre_hops() {
        let w = wheel(&ring(|_| 30.0, 2.6, 20.0, 2.0), 0.04, &PLA).unwrap();
        assert!((w.off - 0.002).abs() < 2e-5 && (w.hop - 0.004).abs() < 5e-5 && w.oval < 5e-5, "{} {} {}", w.off, w.hop, w.oval);
        assert!((w.heavy[0] + 0.04 * 0.002).abs() < 2e-6, "{:?}", w.heavy);
        // An egg hops without its hole being to blame.
        let e = wheel(&ring(|a| 30.0 + 1.5 * (2.0 * a).cos(), 2.6, 20.0, 0.0), 0.04, &PLA).unwrap();
        assert!(e.off < 1e-4 && e.oval > 0.0025, "{} {}", e.off, e.oval);
    }

    #[test]
    fn a_tread_digs_in_and_a_narrow_one_sinks() {
        let smooth = wheel(&ring(|_| 33.0, 2.6, 26.0, 0.0), 0.04, &PLA).unwrap();
        let knobs = wheel(&ring(|a| if (a * 14.0).cos() > 0.0 { 33.0 } else { 29.0 }, 2.6, 26.0, 0.0), 0.04, &PLA).unwrap();
        assert!((knobs.tread - 0.004).abs() < 5e-4 && knobs.lugs > 0.7, "{} {}", knobs.tread, knobs.lugs);
        assert!(knobs.tyre.grip[1] > smooth.tyre.grip[1] * 1.8 && knobs.tyre.grip[0] < smooth.tyre.grip[0], "{:?}", knobs.tyre);
        let thin = wheel(&ring(|_| 33.0, 2.6, 5.0, 0.0), 0.02, &PLA).unwrap();
        assert!(thin.tyre.roll[1] > smooth.tyre.roll[1] * 1.5 && (thin.tyre.roll[0] - smooth.tyre.roll[0]).abs() < 1e-9);
        // Something without a rim round its hole is no wheel.
        assert!(wheel(&shape::tests::block([-5.0, 10.0, 0.0], [5.0, 40.0, 30.0]), 0.02, &PLA).is_none());
    }
}
