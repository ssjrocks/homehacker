//! How hard the joints of a frame are pulled. The pieces are taken as stiff, and every screw or
//! drop of glue between two of them as a small spring, so a load finds its way through a frame by
//! all the ways there are.

use crate::rocket::{V3, add, cross, dot, len, mul, sub};
use serde::Deserialize;

/// Newtons a metre that a joint gives way by. Only how joints compare with one another matters.
const STIFF: f64 = 2e5;
/// A blow is spread over some milliseconds by what a real frame bends.
const SMOOTH: f64 = 0.25;
/// What gives way first takes the blow off the rest: those only follow when they carry this many
/// times what breaks them.
const ANYWAY: f64 = 3.0;

#[derive(Deserialize, Clone, Debug)]
pub struct JointDef {
    /// The two pieces it holds together.
    pub a: usize,
    pub b: usize,
    pub at: V3,
    /// From the first piece to the second.
    pub out: V3,
    /// Newtons it takes when the pieces are pulled apart, and when they are pushed sideways.
    pub pull: f64,
    pub shear: f64,
    /// Newton metres.
    pub bend: f64,
    /// Half the width it holds on, metres: a glued face resists bending where one screw doesn't.
    #[serde(default = "narrow")]
    pub wide: f64,
}

fn narrow() -> f64 {
    0.003
}

/// Force and torque on each piece, about its middle, in the frame's axes.
pub type Loads = Vec<(V3, V3)>;

#[derive(Default)]
pub struct Strain {
    joints: Vec<JointDef>,
    pieces: usize,
    /// For each joint six rows that turn the loads into the force and torque through it.
    ways: Vec<f64>,
    /// Force and torque through each joint, evened out.
    pub now: Vec<(V3, V3)>,
    /// The most any joint has been loaded, as a share of what breaks it.
    pub most: Vec<f64>,
    /// Which have broken. A frame is put together anew after that, so it only counts until then.
    gone: Vec<bool>,
}

impl Strain {
    /// `middles` are the pieces' centres of mass.
    pub fn new(middles: &[V3], joints: Vec<JointDef>) -> Self {
        let n = middles.len() * 6;
        let mut k = vec![0.0; n * n];
        let mut rows: Vec<Vec<(usize, f64)>> = Vec::new();
        for j in &joints {
            let (ra, rb) = (sub(j.at, middles[j.a]), sub(j.at, middles[j.b]));
            for axis in 0..3 {
                // How far apart the two ends of the joint are along this axis, by how the pieces moved.
                let mut e = [0.0; 3];
                e[axis] = 1.0;
                let mut row = vec![(j.b * 6 + axis, 1.0), (j.a * 6 + axis, -1.0)];
                let (tb, ta) = (cross(rb, e), cross(ra, e));
                for i in 0..3 {
                    row.push((j.b * 6 + 3 + i, tb[i]));
                    row.push((j.a * 6 + 3 + i, -ta[i]));
                }
                rows.push(row);
            }
            for axis in 0..3 {
                rows.push(vec![(j.b * 6 + 3 + axis, 1.0), (j.a * 6 + 3 + axis, -1.0)]);
            }
        }
        let stiff = |r: usize| if r % 6 < 3 { STIFF } else { STIFF * joints[r / 6].wide.powi(2) };
        for (r, row) in rows.iter().enumerate() {
            for &(a, x) in row {
                for &(b, y) in row {
                    k[a * n + b] += stiff(r) * x * y;
                }
            }
        }
        // The loads on a flying frame are in balance, so what holds it in place carries nothing.
        for i in 0..n {
            k[i * n + i] += if i % 6 < 3 { STIFF * 1e-4 } else { STIFF * 1e-9 };
        }
        let l = cholesky(k, n);
        let mut ways = vec![0.0; rows.len() * n];
        for (r, row) in rows.iter().enumerate() {
            let x = &mut ways[r * n..(r + 1) * n];
            for &(i, v) in row {
                x[i] += v;
            }
            solve(&l, n, x);
            x.iter_mut().for_each(|v| *v *= stiff(r));
        }
        let count = joints.len();
        Self { joints, pieces: middles.len(), ways, now: vec![([0.0; 3], [0.0; 3]); count], most: vec![0.0; count], gone: vec![false; count] }
    }

    /// Takes in the loads of a millisecond, and gives the joints that broke under them.
    pub fn bear(&mut self, loads: &Loads) -> Vec<usize> {
        let mut bears = vec![0.0; self.joints.len()];
        let n = self.pieces * 6;
        for (j, def) in self.joints.iter().enumerate() {
            let mut got = [0.0; 6];
            for (axis, g) in got.iter_mut().enumerate() {
                let row = &self.ways[(j * 6 + axis) * n..(j * 6 + axis + 1) * n];
                for (w, (f, t)) in row.chunks_exact(6).zip(loads) {
                    *g += w[0] * f[0] + w[1] * f[1] + w[2] * f[2] + w[3] * t[0] + w[4] * t[1] + w[5] * t[2];
                }
            }
            let (f, t) = &mut self.now[j];
            *f = add(*f, mul(sub([got[0], got[1], got[2]], *f), SMOOTH));
            *t = add(*t, mul(sub([got[3], got[4], got[5]], *t), SMOOTH));
            let along = dot(*f, def.out);
            let side = len(sub(*f, mul(def.out, along)));
            let load = ((along.max(0.0) / def.pull).powi(2) + (side / def.shear).powi(2) + (len(*t) / def.bend).powi(2)).sqrt();
            bears[j] = if self.gone[j] { 0.0 } else { load };
            self.most[j] = self.most[j].max(load);
        }
        let least = if self.gone.contains(&true) { ANYWAY } else { 1.0 };
        let top = bears.iter().copied().fold(0.0, f64::max);
        let out: Vec<usize> = (0..bears.len()).filter(|&j| bears[j] > least.max((0.8 * top).min(ANYWAY))).collect();
        out.iter().for_each(|&j| self.gone[j] = true);
        out
    }
}

/// The lower half of a symmetric matrix's root.
fn cholesky(mut a: Vec<f64>, n: usize) -> Vec<f64> {
    for i in 0..n {
        for j in 0..=i {
            let mut s = a[i * n + j];
            for k in 0..j {
                s -= a[i * n + k] * a[j * n + k];
            }
            a[i * n + j] = if i == j { s.max(1e-12).sqrt() } else { s / a[j * n + j] };
        }
    }
    a
}

fn solve(l: &[f64], n: usize, x: &mut [f64]) {
    for i in 0..n {
        let s: f64 = (0..i).map(|k| l[i * n + k] * x[k]).sum();
        x[i] = (x[i] - s) / l[i * n + i];
    }
    for i in (0..n).rev() {
        let s: f64 = (i + 1..n).map(|k| l[k * n + i] * x[k]).sum();
        x[i] = (x[i] - s) / l[i * n + i];
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn joint(a: usize, b: usize, at: V3) -> JointDef {
        JointDef { a, b, at, out: [1.0, 0.0, 0.0], pull: 100.0, shear: 100.0, bend: 1.0, wide: 0.003 }
    }

    #[test]
    fn a_rope_of_two() {
        // Two pieces side by side, pulled apart with 60 N, and then with 120.
        let mut s = Strain::new(&[[0.0; 3], [0.1, 0.0, 0.0]], vec![joint(0, 1, [0.05, 0.0, 0.0])]);
        let pull = |f: f64| vec![([-f, 0.0, 0.0], [0.0; 3]), ([f, 0.0, 0.0], [0.0; 3])];
        for _ in 0..50 {
            assert!(s.bear(&pull(60.0)).is_empty());
        }
        assert!((s.now[0].0[0] - 60.0).abs() < 0.1, "{:?}", s.now);
        assert!((0..50).any(|_| s.bear(&pull(120.0)) == vec![0]));
        // Pushed together it holds whatever comes.
        let mut s = Strain::new(&[[0.0; 3], [0.1, 0.0, 0.0]], vec![joint(0, 1, [0.05, 0.0, 0.0])]);
        assert!((0..50).all(|_| s.bear(&pull(-500.0)).is_empty()));
    }

    #[test]
    fn two_screws_share_and_take_a_bend_as_a_pair() {
        // A beam on two screws 20 mm apart, pushed sideways at its far end.
        let j = vec![joint(0, 1, [0.0, 0.0, 0.0]), joint(0, 1, [0.02, 0.0, 0.0])];
        let mut s = Strain::new(&[[0.01, -0.01, 0.0], [0.05, 0.0, 0.0]], j);
        let f = 10.0;
        // Balanced by the first piece: the force back, and the bend it makes.
        let loads = vec![([0.0, 0.0, -f], [-0.01 * f, 0.04 * f, 0.0]), ([0.0, 0.0, f], [0.0; 3])];
        for _ in 0..60 {
            s.bear(&loads);
        }
        // 10 N at 50 mm on a pair at 0 and 20 mm: 15 back on the near one and 25 on the far one,
        // less what each screw takes by itself.
        let (a, b) = (s.now[0].0[2], s.now[1].0[2]);
        assert!((a + b - f).abs() < 0.2, "{a} {b}");
        assert!(a < -8.0 && b > 18.0, "{a} {b}");
    }
}
