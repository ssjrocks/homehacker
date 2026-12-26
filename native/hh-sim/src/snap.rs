//! Where a printed part breaks when a frame pulls at it. It is cut in thought at many places, and each cut has to
//! carry whatever acts on the part beyond it. How much it can comes from what is there: its outline, the solid
//! skin, the plastic between, and how the layers lie. Shapes are in millimetres; what comes out is in metres,
//! newtons and newton metres, in the shape's own axes.

use crate::printed::Made;
use crate::rocket::{V3, add, cross, dot, len, mul, sub};
use crate::shape::{self, Tri};
use serde::{Deserialize, Serialize};

const SKIN: f64 = 0.8;
/// Corners, holes and the lines of a print gather the stress: it goes at that share of what a smooth bar takes.
const NOTCH: f64 = 1.5;
/// Places looked at along each axis, and how many of them are kept.
const FINE: usize = 5;
const KEPT: usize = 10;

#[derive(Serialize, Deserialize, Clone, Debug)]
pub struct Cut {
    /// Which piece of a frame it goes through.
    #[serde(default)]
    pub piece: usize,
    /// The middle of the cut face, the way out of it towards the part beyond, and two directions in it.
    pub at: V3,
    pub out: V3,
    pub u: V3,
    pub v: V3,
    /// What pulls it apart, shears it, and bends it round `u` and round `v`.
    pub pull: f64,
    pub shear: f64,
    pub bend: [f64; 2],
    /// Kilograms beyond, and where their middle is.
    pub mass: f64,
    pub far: V3,
    /// 1 when the layers lie right across it, so only what holds them together counts; 0 when lines run through.
    #[serde(default)]
    pub grain: f64,
    /// How thick it is there, in metres.
    #[serde(default)]
    pub thick: f64,
}

impl Cut {
    /// How close to breaking a force and a torque about its middle bring it; 1 breaks it.
    pub fn load(&self, f: V3, t: V3) -> f64 {
        let along = dot(f, self.out);
        let side = len(sub(f, mul(self.out, along)));
        // Pressed together it takes more than pulled apart.
        let pulled = along.max(0.0) / self.pull + (-along).max(0.0) / (self.pull * 1.7);
        let bent = dot(t, self.u).abs() / self.bend[0] + dot(t, self.v).abs() / self.bend[1];
        (pulled + bent).hypot(side / self.shear)
    }
}

/// Everything about one cut face, in its own two directions.
#[derive(Default, Clone, Copy)]
struct Face {
    area: f64,
    at: [f64; 2],
    /// Section moduli for bending round the first and the second direction.
    bends: [f64; 2],
    thick: f64,
}

fn face(cut: &shape::Slice) -> Face {
    let (mut a, mut c, mut i, mut round) = (0.0, [0.0; 2], [0.0; 2], 0.0);
    for [p, q] in cut {
        let k = p[0] * q[1] - q[0] * p[1];
        a += k / 2.0;
        for n in 0..2 {
            c[n] += (p[n] + q[n]) * k / 6.0;
            i[n] += (p[n] * p[n] + p[n] * q[n] + q[n] * q[n]) * k / 12.0;
        }
        round += (p[0] - q[0]).hypot(p[1] - q[1]);
    }
    if a < 0.3 {
        return Face::default();
    }
    let at = [c[0] / a, c[1] / a];
    let reach = |n: usize| cut.iter().flatten().map(|p| (p[n] - at[n]).abs()).fold(0.1, f64::max);
    // How thick a strip with this area and this outline is.
    let half = round / 2.0;
    let thick = (half - (half * half - 4.0 * a).max(0.0).sqrt()) / 2.0;
    // Bending round the first direction is resisted by what lies apart along the second.
    let z = |n: usize| ((i[n] - a * at[n] * at[n]) / reach(n)).max(1e-3);
    Face { area: a, at, bends: [z(1), z(0)], thick }
}

/// Whether pieces of the outline are missing.
fn open(cut: &shape::Slice) -> bool {
    (0..2).any(|n| cut.iter().map(|[p, q]| q[n] - p[n]).sum::<f64>().abs() > 0.05)
}

/// The weakest places across x, y and z. `mass` is the whole part's, in kilograms.
pub fn cuts(tris: &[Tri], mass: f64, made: &Made) -> Vec<Cut> {
    let (low, high) = shape::bounds(tris);
    let down = shape::unit(made.down);
    let mut out = Vec::new();
    for axis in 0..3 {
        let (u, v) = ((axis + 1) % 3, (axis + 2) % 3);
        const N: usize = FINE * KEPT;
        let step = (high[axis] - low[axis]) / N as f64;
        if step < 0.02 {
            continue;
        }
        let mut at: Vec<f64> = (0..N).map(|i| low[axis] + (i as f64 + 0.5) * step).collect();
        let mut slices = shape::slices(tris, axis, &at);
        for (z, cut) in at.iter_mut().zip(&mut slices).filter(|(_, cut)| open(cut)) {
            // It ran along a wall, whose corners aren't all on the same side of it: a hair further it doesn't.
            *z += step * 0.21;
            *cut = shape::slices(tris, axis, &[*z]).pop().filter(|c| !open(c)).unwrap_or_default();
        }
        let faces: Vec<Face> = slices.iter().map(face).collect();
        let whole: f64 = faces.iter().map(|f| f.area).sum::<f64>().max(1e-9);
        let weak = |f: &Face| f.bends[0].min(f.bends[1]);
        for band in 0..KEPT {
            let Some(i) = (band * FINE..(band + 1) * FINE).filter(|i| faces[*i].area > 0.0 && *i > 0 && *i < N - 1).min_by(|a, b| weak(&faces[*a]).total_cmp(&weak(&faces[*b]))) else { continue };
            let f = faces[i];
            // Inside its skin there is only as much plastic as was asked for.
            let core = ((f.thick - 2.0 * SKIN) / f.thick).max(0.0);
            let (flat, bent) = (1.0 - core * (1.0 - made.infill), 1.0 - core.powi(3) * (1.0 - made.infill));
            let grain = down[axis].abs();
            let strong = made.strong * (1.0 - (1.0 - made.between) * grain) / NOTCH;
            let unit = |k: usize| [0, 1, 2].map(|n| if n == k { 1.0 } else { 0.0 });
            let mut middle = [0.0; 3];
            let (mut share, mut far) = (0.0, [0.0; 3]);
            (middle[axis], middle[u], middle[v]) = (at[i], f.at[0], f.at[1]);
            for (k, g) in faces.iter().enumerate().skip(i + 1) {
                let mut p = [0.0; 3];
                (p[axis], p[u], p[v]) = (at[k], g.at[0], g.at[1]);
                share += g.area;
                far = add(far, mul(p, g.area));
            }
            let mm = 1e-3;
            out.push(Cut {
                piece: 0,
                at: mul(middle, mm),
                out: unit(axis),
                u: unit(u),
                v: unit(v),
                pull: strong * f.area * flat,
                shear: 0.6 * strong * f.area * flat,
                bend: f.bends.map(|z| strong * z * bent * mm),
                mass: mass * share / whole,
                far: mul(far, mm / share.max(1e-9)),
                grain,
                thick: f.thick * mm,
            });
        }
    }
    out
}

/// What the plastic round a hole takes before what sits in it tears out: along the hole, and sideways. `at` is
/// where it begins, `out` the way out of the shape there, `wide` its diameter, `deep` how far it goes in.
pub fn holds(tris: &[Tri], at: V3, out: V3, wide: f64, deep: f64, made: &Made) -> (f64, f64) {
    let out = shape::unit(out);
    let side = shape::unit(cross(out, if out[0].abs() < 0.7 { [1.0, 0.0, 0.0] } else { [0.0, 1.0, 0.0] }));
    let other = cross(out, side);
    let mut thin = f64::MAX;
    for h in [0.25, 0.75] {
        let from = sub(at, mul(out, deep * h));
        for i in 0..24 {
            let (s, c) = (i as f64 / 24.0 * std::f64::consts::TAU).sin_cos();
            let way = add(mul(side, c), mul(other, s));
            let Some((wall, _)) = shape::hit(tris, from, way) else { continue };
            // Open to the side here, or no wall of this hole.
            if wall > wide {
                thin = thin.min(0.0);
                continue;
            }
            let next = add(from, mul(way, wall + 1e-3));
            thin = thin.min(shape::hit(tris, next, way).map_or(0.0, |(d, _)| d));
        }
    }
    let thin = if thin == f64::MAX { 0.0 } else { thin.min(12.0) };
    let grain = 1.0 - (1.0 - made.between) * dot(shape::unit(made.down), side).abs().max(dot(shape::unit(made.down), other).abs());
    let solid = |t: f64| 1.0 - ((t - 2.0 * SKIN) / t.max(0.1)).max(0.0) * (1.0 - made.infill);
    let strong = made.strong / NOTCH;
    // Sideways it shears out two strips of the wall; along the hole a screw's head pulls through what is under it.
    let across = 2.0 * thin * deep * 0.6 * strong * grain * solid(thin);
    let through = std::f64::consts::PI * wide * 1.8 * deep.min(12.0) * 0.6 * strong * solid(deep);
    (through, across)
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::shape::tests::{block, hollow};

    const PLA: Made = Made { strong: 50.0, between: 0.55, stiff: 1.28, infill: 0.2, down: [0.0, 0.0, -1.0] };

    #[test]
    fn a_bar_breaks_as_the_books_say() {
        // 60 x 10 x 3 mm, printed solid.
        let bar = block([0.0, 0.0, 0.0], [60.0, 10.0, 3.0]);
        let c = cuts(&bar, 0.002, &Made { infill: 1.0, ..PLA });
        assert_eq!(c.len(), 30);
        let mid = c.iter().filter(|c| c.out[0] == 1.0).min_by(|a, b| (a.at[0] - 0.03).abs().total_cmp(&(b.at[0] - 0.03).abs())).unwrap();
        let strong = 50.0 / NOTCH;
        // b h2 / 6: flat 15 mm3 round y, on edge 50 mm3 round z.
        assert!((mid.bend[0] / (strong * 15e-3) - 1.0).abs() < 1e-6 && (mid.bend[1] / (strong * 50e-3) - 1.0).abs() < 1e-6, "{mid:?}");
        assert!((mid.pull / (strong * 30.0) - 1.0).abs() < 1e-6, "{mid:?}");
        assert!((mid.mass - 0.002 * (0.06 - mid.at[0]) / 0.06).abs() < 4e-5 && (mid.far[0] - (0.06 + mid.at[0]) / 2.0).abs() < 1e-3, "{mid:?}");
        // 10 N at 40 mm from it bend it round y by 0.4 Nm, which is less than it takes; 14 N are more.
        let load = |f: f64| mid.load([0.0, 0.0, f], [0.0, -0.04 * f, 0.0]);
        assert!(load(10.0) < 1.0 && load(14.0) > 1.0, "{} {}", load(10.0), load(14.0));
    }

    #[test]
    fn a_cut_along_a_ragged_wall_is_moved() {
        // Two blocks on top of each other whose shared face lies right on a cut, with one corner of it a hair off.
        let mut t = block([0.0, 0.0, 0.0], [10.0, 10.0, 60.0]);
        let z = 60.0 * 30.5 / (FINE * KEPT) as f64;
        let step = block([10.0, 0.0, 0.0], [30.0, 10.0, z]);
        t.extend(step.iter().enumerate().map(|(i, s)| s.map(|p| if p[2] == z && i % 2 == 0 { [p[0], p[1], z + 1e-9] } else { p })));
        for c in cuts(&t, 0.01, &PLA) {
            assert!((0..3).all(|k| c.at[k] >= -1e-9 && c.at[k] <= 0.0601) && c.bend[0].min(c.bend[1]) > 1e-3, "{c:?}");
        }
    }

    #[test]
    fn layers_and_what_is_inside_count() {
        let bar = block([0.0, 0.0, 0.0], [10.0, 8.0, 60.0]);
        let least = |made: Made| cuts(&bar, 0.005, &made).iter().filter(|c| c.out[2] == 1.0).map(|c| c.bend[0]).fold(f64::MAX, f64::min);
        // Printed standing up, only the layers' hold on one another is left.
        let (lying, standing) = (least(Made { down: [0.0, -1.0, 0.0], ..PLA }), least(PLA));
        assert!((standing / lying - 0.55).abs() < 1e-6);
        let full = least(Made { infill: 1.0, ..PLA });
        assert!(standing < full * 0.95 && standing > full * 0.55, "{standing} {full}");
        // Pulled, what is inside counts more than bent.
        let pull = |made: Made| cuts(&bar, 0.005, &made).iter().find(|c| c.out[2] == 1.0).unwrap().pull;
        assert!(pull(PLA) / pull(Made { infill: 1.0, ..PLA }) < standing / full);
    }

    #[test]
    fn a_hole_near_the_edge_tears_out() {
        // A plate of 4 mm with a square hole of 3 mm, 2 mm or 8 mm from the edge.
        let plate = |edge: f64| {
            let mut t = block([0.0, 0.0, 0.0], [40.0, 20.0, 4.0]);
            t.extend(hollow([edge, 8.5, -1.0], [edge + 3.0, 11.5, 5.0]));
            holds(&t, [edge + 1.5, 10.0, 4.0], [0.0, 0.0, 1.0], 3.0, 4.0, &PLA).1
        };
        let (near, far) = (plate(2.0), plate(8.0));
        assert!((200.0..500.0).contains(&near) && far > near * 1.5, "{near} {far}");
    }
}
