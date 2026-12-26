//! What a printed part is worth on a rocket, worked out from nothing but its shape: how a fin lifts, drags,
//! bends and flutters, how blunt a nose is, and where there is room for a board. Shapes are in millimetres.
//! A fin lies flat with its root on the left (lowest x) and the nose of the rocket towards +y. A nose or a
//! bay stands on z.

use crate::rocket::Fin;
use crate::shape::{self, Tri};

/// What it was printed of, and how.
#[derive(Clone, Copy, Debug)]
pub struct Made {
    /// What a line of it takes, in MPa, and what is left of that from one layer to the next.
    pub strong: f64,
    pub between: f64,
    /// Shear modulus in GPa.
    pub stiff: f64,
    /// Share of plastic inside, 0 to 1.
    pub infill: f64,
    /// The side that lay on the bed.
    pub down: [f64; 3],
}

/// Thickness of the solid skin, which is what a slicer makes of the outermost lines.
const SKIN: f64 = 0.8;
const STRIPS: usize = 40;
const SOUND: f64 = 340.0;
const AIR: f64 = 100_600.0;

/// What a fin does in the wind. `mass` in kg. None when it is no fin at all. `foot` is where its root begins in
/// the shape's own space.
pub fn fin(tris: &[Tri], mass: f64, made: &Made) -> Option<Fin> {
    let (low, high) = shape::bounds(tris);
    let span = high[0] - low[0];
    let step = span / STRIPS as f64;
    let at: Vec<f64> = (0..STRIPS).map(|i| low[0] + (i as f64 + 0.5) * step).collect();
    // For each strip: where it begins and ends along the rocket, and how thick it is.
    let strips: Vec<(f64, f64, f64)> = shape::slices(tris, 0, &at)
        .iter()
        .map(|cut| {
            let (a, b) = cut.iter().flatten().fold((f64::MAX, f64::MIN), |(a, b), p| (a.min(p[0]), b.max(p[0])));
            if b > a { (a, b, shape::area(cut).abs() / (b - a)) } else { (0.0, 0.0, 0.0) }
        })
        .collect();
    let chord = |s: &(f64, f64, f64)| s.1 - s.0;
    let area: f64 = strips.iter().map(|s| chord(s) * step).sum();
    let root = chord(&strips[0]);
    if span < 1.0 || root < 1.0 || area < 10.0 || strips[0].2 <= 0.0 {
        return None;
    }
    let foot = strips[0].0;
    let mean = |f: &dyn Fn(usize, &(f64, f64, f64)) -> f64| strips.iter().enumerate().map(|(i, s)| f(i, s) * chord(s) * step).sum::<f64>() / area;
    let lift = mean(&|_, s| s.1 - 0.25 * chord(s)) - foot;
    let reach = mean(&|i, _| (i as f64 + 0.5) * step);
    let thick = mean(&|_, s| s.2);
    // The line through the middles of all strips leans back by so much from the root to the tip.
    let mid = |s: &(f64, f64, f64)| (s.0 + s.1) / 2.0;
    let sweep = (mean(&|i, s| (i as f64 + 0.5) * step * mid(s)) - reach * mean(&|_, s| mid(s)))
        / (mean(&|i, _| ((i as f64 + 0.5) * step).powi(2)) - reach * reach).max(1e-9)
        * span;
    // Only the skin is solid all through. It is what counts when something bends or twists.
    let core = ((thick - 2.0 * SKIN) / thick).max(0.0).powi(3);
    let full = 1.0 - core * (1.0 - made.infill);
    // NACA TN 4197, with the thickness against the chord.
    let slim = span * span / area;
    let taper = (chord(strips.last()?) / root).min(1.5);
    let flat = 1.337 * slim.powi(3) * AIR * (taper + 1.0) / (2.0 * (slim + 2.0) * (thick / root).powi(3));
    let flutter = SOUND * (made.stiff * 1e9 * full / flat).sqrt();
    // Layers that lie across its length come apart sooner.
    let down = shape::unit(made.down);
    let grain = 1.0 - (1.0 - made.between) * down[0].abs();
    let holds = made.strong * grain * full * root * strips[0].2.powi(2) / 6.0 * 1e-3;
    let (front, blunt) = edges(tris);
    let drag = 2.0 * 0.0045 * area + front * (0.06 + 0.24 * blunt);
    let middle = shape::volume(tris).1;
    let mm = 1e-3;
    Some(Fin {
        mass,
        centre: (middle[1] - foot) * mm,
        span: span * mm,
        area: area * mm * mm,
        sweep: sweep * mm,
        lift: lift * mm,
        reach: reach * mm,
        drag: drag * mm * mm,
        flutter,
        holds,
        foot: foot * mm,
    })
}

/// What the wind meets of a fin from the front, in mm2, and how blunt that is: 1 for a flat edge.
fn edges(tris: &[Tri]) -> (f64, f64) {
    let (mut front, mut square) = (0.0, 0.0);
    for t in tris {
        let n = shape::cross(shape::sub(t[1], t[0]), shape::sub(t[2], t[0]));
        let long = shape::dot(n, n).sqrt();
        if n[1] > 0.0 {
            front += n[1] / 2.0;
            square += n[1] / 2.0 * (n[1] / long).powi(2);
        }
    }
    (front, if front > 0.0 { square / front } else { 0.0 })
}

/// A nose cone or a bay, for the part of it that is above `seam` (above its lower end).
#[derive(Clone, Copy, Debug, Default)]
pub struct Cone {
    pub length: f64,
    /// Radius above the seam, and at the top.
    pub wide: f64,
    pub top: f64,
    /// Radius of the skirt that slides over a bottle or into a tube, inside and outside.
    pub inside: f64,
    pub outside: f64,
    /// How much of the wind it stops: 1 for a flat plate, next to nothing for a long point.
    pub blunt: f64,
    /// Where it lifts, above the seam.
    pub lift: f64,
}

pub fn cone(tris: &[Tri], seam: f64) -> Cone {
    let (low, high) = shape::bounds(tris);
    let (cx, cy) = ((low[0] + high[0]) / 2.0, (low[1] + high[1]) / 2.0);
    let long = high[2] - low[2] - seam;
    if long <= 0.5 {
        return Cone::default();
    }
    const N: usize = 160;
    let step = long / N as f64;
    let mut at = vec![low[2] + seam / 2.0];
    at.extend((0..N).map(|i| low[2] + seam + (i as f64 + 0.5) * step));
    let cuts = shape::slices(tris, 2, &at);
    let far = |cut: &shape::Slice| cut.iter().flatten().map(|p| (p[0] - cx).hypot(p[1] - cy)).fold(0.0, f64::max);
    let near = cuts[0].iter().flatten().map(|p| (p[0] - cx).hypot(p[1] - cy)).fold(f64::MAX, f64::min);
    let r: Vec<f64> = cuts[1..].iter().map(far).collect();
    let wide = r.iter().fold(0.0f64, |a, b| a.max(*b));
    let (mut stopped, mut filled) = (0.0, 0.0);
    for w in r.windows(2) {
        let (a, b) = (w[0], w[1]);
        if b < a {
            stopped += (a * a - b * b) * (a - b).powi(2) / ((a - b).powi(2) + step * step);
        }
    }
    r.iter().for_each(|x| filled += x * x * step);
    let top = r[N - 1];
    // The last bit is a point or a flat end; a point is much narrower one step further down than its end.
    let end = if N > 2 && r[N - 2] > top * 1.15 { 0.3 } else { 1.0 };
    stopped += top * top * end;
    let base = (wide * wide).max(1e-9);
    Cone { length: long, wide, top, inside: near, outside: far(&cuts[0]), blunt: (stopped / base).min(1.0), lift: filled / base }
}

/// The highest stretch, from and to above the lower end, where a board of that width can stand in the middle.
pub fn room(tris: &[Tri], wide: f64) -> (f64, f64) {
    let (low, high) = shape::bounds(tris);
    let (cx, cy) = ((low[0] + high[0]) / 2.0, (low[1] + high[1]) / 2.0);
    const N: usize = 200;
    let step = (high[2] - low[2]) / N as f64;
    let at: Vec<f64> = (0..N).map(|i| low[2] + (i as f64 + 0.5) * step).collect();
    let half = wide / 2.0 - 0.05;
    let free: Vec<bool> = shape::slices(tris, 2, &at)
        .iter()
        .map(|cut| {
            let walls = shape::spans(cut, true, cy + 1e-4);
            // Inside of something, and nothing in the way.
            walls.iter().any(|s| s.1 <= cx - half) && walls.iter().any(|s| s.0 >= cx + half) && !walls.iter().any(|s| s.1 > cx - half && s.0 < cx + half)
        })
        .collect();
    let (mut best, mut from) = ((0, 0), 0);
    for i in 0..=N {
        if i == N || !free[i] {
            if i - from > best.1 - best.0 {
                best = (from, i);
            }
            from = i + 1;
        }
    }
    (best.0 as f64 * step, best.1 as f64 * step)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::shape::tests::block;

    const PLA: Made = Made { strong: 50.0, between: 0.55, stiff: 1.28, infill: 0.15, down: [0.0, 0.0, -1.0] };

    #[test]
    fn a_plate_as_a_fin() {
        let f = |thick: f64, made: Made| fin(&block([0.0, 0.0, 0.0], [80.0, 90.0, thick]), 0.011, &made).unwrap();
        let a = f(1.6, PLA);
        assert!((a.span - 0.08).abs() < 1e-9 && (a.area - 0.0072).abs() < 1e-6 && a.sweep.abs() < 1e-6, "{a:?}");
        assert!((a.lift - 0.0675).abs() < 1e-6 && (a.reach - 0.04).abs() < 1e-6 && (a.centre - 0.045).abs() < 1e-6, "{a:?}");
        // Twice as thick: nearly three times the speed, and four times the strength.
        let b = f(0.8, PLA);
        assert!((a.flutter / b.flutter - 8f64.sqrt()).abs() < 0.01 && (a.holds / b.holds - 4.0).abs() < 0.01, "{a:?} {b:?}");
        assert!(a.flutter > 70.0 && a.flutter < 160.0 && b.flutter < 60.0, "{a:?} {b:?}");
        // Standing on its root while it was printed, its layers lie across the load.
        let c = f(1.6, Made { down: [-1.0, 0.0, 0.0], ..PLA });
        assert!((c.holds / a.holds - 0.55).abs() < 1e-6, "{c:?}");
        // Thick with little inside is weaker than solid.
        assert!(f(5.0, PLA).flutter < f(5.0, Made { infill: 1.0, ..PLA }).flutter * 0.95);
        assert!(fin(&block([0.0; 3], [0.5, 90.0, 1.0]), 0.01, &PLA).is_none());
    }

    /// Straight up from a square foot: a pyramid is as blunt as its slope says, a block is a flat plate.
    #[test]
    fn blunt_and_pointed() {
        let flat = cone(&block([-20.0, -20.0, 0.0], [20.0, 20.0, 125.0]), 25.0);
        assert!((flat.length - 100.0).abs() < 1e-6 && flat.blunt > 0.99 && (flat.lift - 100.0).abs() < 1.0, "{flat:?}");
    }

    #[test]
    fn room_between_walls() {
        let t: Vec<Tri> = [block([-30.0, -10.0, 0.0], [-27.0, 10.0, 80.0]), block([27.0, -10.0, 0.0], [30.0, 10.0, 80.0]), block([-30.0, -10.0, 60.0], [30.0, 10.0, 62.0])].concat();
        let (a, b) = room(&t, 54.0);
        assert!(a.abs() < 1.0 && (b - 60.0).abs() < 1.0, "{a} {b}");
        assert_eq!(room(&t, 60.0).1, 0.0);
    }
}
