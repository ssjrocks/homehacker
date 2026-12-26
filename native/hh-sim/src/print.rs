//! What a 3D printer makes of a shape. The shape is cut into layers, and from those follow the plastic and
//! the time it takes, what would be printed into thin air, and how well it holds on to the bed.
//! Everything is in millimetres, with the shape standing on z = 0 the way it is printed.

use crate::shape::{self, Slice, Tri, V3};
use std::cmp::Reverse;
use std::collections::{BinaryHeap, HashMap, HashSet};

/// One layer of a real printer.
pub const LAYER: f64 = 0.2;
/// Plastic a hot end can melt, in cubic millimetres a second.
const FLOW: f64 = 7.0;
/// Seconds that a layer costs on top, for lifting, travelling and slowing down in corners.
const HOPS: f64 = 2.0;
/// How far a line of plastic can span with support at both ends, and with support at one.
const BRIDGE: f64 = 20.0;
const LEDGE: f64 = 3.0;
/// How far each mm of height may lean out: 58 degrees.
const SLOPE: f64 = 1.6;
/// Solid layers at every top and bottom, in mm.
const SKIN: f64 = 0.8;
/// How dense supports are.
const SPARSE: f64 = 0.15;
/// How high the nozzle's pull may act for each cubic millimetre of section modulus of the foot.
const GRIP: f64 = 0.67;

#[derive(Clone, Copy, Debug)]
pub struct Settings {
    /// Share of plastic inside, 0 to 1.
    pub infill: f64,
    /// Thickness of the walls.
    pub walls: f64,
    pub supports: bool,
    /// Width of the rim around the first layer, 0 for none.
    pub brim: f64,
}

impl Default for Settings {
    fn default() -> Self {
        Self { infill: 0.15, walls: 0.8, supports: false, brim: 0.0 }
    }
}

#[derive(Clone, Debug, Default)]
pub struct Layer {
    /// Its upper side.
    pub top: f64,
    /// Plastic in it, with the supports next to it.
    pub mm3: f64,
    /// Some points of its outlines in the order in which the nozzle visits them.
    pub path: Vec<[f64; 2]>,
}

#[derive(Clone, Debug, Default)]
pub struct Plan {
    pub layers: Vec<Layer>,
    /// Plastic in the part itself, and in its supports and rim.
    pub part: f64,
    pub extra: f64,
    /// Seconds a real printer takes for one of them: for melting the plastic, and for its other moves.
    pub melting: f64,
    pub moving: f64,
    /// Square millimetres that lie on the bed.
    pub foot: f64,
    /// The height at which the pull of the nozzle tears it off a clean and level bed.
    pub hold: f64,
    /// Places without anything below them.
    pub hanging: Vec<V3>,
    /// The height at which that ruins the print.
    pub air: Option<f64>,
    /// Pillars of support: x, y, from and to.
    pub pillars: Vec<[f64; 4]>,
}

/// A sheet of squares over the shape.
struct Grid {
    low: [f64; 2],
    cell: f64,
    wide: usize,
    deep: usize,
}

impl Grid {
    fn at(&self, i: usize) -> [f64; 2] {
        [self.low[0] + ((i % self.wide) as f64 + 0.5) * self.cell, self.low[1] + ((i / self.wide) as f64 + 0.5) * self.cell]
    }

    /// The squares whose middle lies in a slice.
    fn mask(&self, cut: &Slice) -> Vec<bool> {
        let mut rows: Vec<Vec<(f64, i32)>> = vec![Vec::new(); self.deep];
        for [a, b] in cut {
            let (lo, hi, turn) = if a[1] < b[1] { (a, b, 1) } else { (b, a, -1) };
            let row = |y: f64| ((y - self.low[1]) / self.cell - 0.5).ceil().max(0.0) as usize;
            for (r, row) in rows.iter_mut().enumerate().take(row(hi[1])).skip(row(lo[1])) {
                let y = self.low[1] + (r as f64 + 0.5) * self.cell;
                row.push((lo[0] + (hi[0] - lo[0]) * (y - lo[1]) / (hi[1] - lo[1]), turn));
            }
        }
        let mut out = vec![false; self.wide * self.deep];
        for (r, marks) in rows.iter_mut().enumerate() {
            marks.sort_by(|a, b| a.0.total_cmp(&b.0));
            let mut depth = 0;
            for w in marks.windows(2) {
                depth += w[0].1;
                if depth != 0 {
                    let col = |x: f64| (((x - self.low[0]) / self.cell - 0.5).ceil().max(0.0) as usize).min(self.wide);
                    out[r * self.wide + col(w[0].0)..r * self.wide + col(w[1].0).max(col(w[0].0))].fill(true);
                }
            }
        }
        out
    }

    /// Steps to all squares within a distance.
    fn around(&self, far: f64) -> Vec<[isize; 2]> {
        let n = (far / self.cell).ceil() as isize;
        let near = |x: isize, y: isize| ((x * x + y * y) as f64).sqrt() * self.cell <= far + 1e-9;
        (-n..=n).flat_map(|y| (-n..=n).map(move |x| [x, y])).filter(|[x, y]| near(*x, *y)).collect()
    }

    fn step(&self, i: usize, by: [isize; 2]) -> Option<usize> {
        let (x, y) = ((i % self.wide) as isize + by[0], (i / self.wide) as isize + by[1]);
        (x >= 0 && y >= 0 && x < self.wide as isize && y < self.deep as isize).then(|| y as usize * self.wide + x as usize)
    }
}

fn perimeter(cut: &Slice) -> f64 {
    cut.iter().map(|[a, b]| (b[0] - a[0]).hypot(b[1] - a[1])).sum()
}

/// How far plastic hangs out over what is below, at every square of a layer: `under` has it for the layer
/// before, -1 where that has nothing. Slopes add up from layer to layer, unless they are steep enough.
/// Also gives the squares that hang out too far, with those that nothing holds at all as true.
fn overhang(g: &Grid, now: &[bool], under: &[f32], dz: f64) -> (Vec<f32>, Vec<(usize, bool)>) {
    let ok = (SLOPE * dz) as f32;
    let mut out = vec![-1.0f32; now.len()];
    let mut new = Vec::new();
    let near: Vec<([isize; 2], f32)> = g.around(f64::from(ok) + g.cell).into_iter().map(|d| (d, (d[0] as f32).hypot(d[1] as f32) * g.cell as f32)).collect();
    for i in 0..now.len() {
        if now[i] {
            if under[i] >= 0.0 {
                out[i] = (under[i] - ok).max(0.0);
            } else {
                // Close enough to what is below, even where the walls of the two don't touch.
                let least = near.iter().filter_map(|(by, far)| g.step(i, *by).filter(|j| under[*j] >= 0.0).map(|j| under[j] + far - ok));
                out[i] = least.fold(f32::INFINITY, f32::min).max(0.0);
                if out[i].is_infinite() {
                    new.push(i);
                }
            }
        }
    }
    // From what is held outwards, square by square, the nearest first.
    const WAYS: [([isize; 2], f32); 8] = [([1, 0], 1.0), ([-1, 0], 1.0), ([0, 1], 1.0), ([0, -1], 1.0), ([1, 1], 1.414), ([1, -1], 1.414), ([-1, 1], 1.414), ([-1, -1], 1.414)];
    let mut is_new = vec![false; now.len()];
    new.iter().for_each(|i| is_new[*i] = true);
    let mut open = BinaryHeap::new();
    let key = |d: f32| Reverse((d * 1000.0) as u64);
    for &i in &new {
        for (by, far) in WAYS {
            if let Some(j) = g.step(i, by).filter(|j| out[*j] >= 0.0 && out[*j].is_finite() && !is_new[*j]) {
                let d = out[j] + far * g.cell as f32;
                if d < out[i] {
                    out[i] = d;
                    open.push((key(d), i));
                }
            }
        }
    }
    while let Some((k, i)) = open.pop() {
        if k != key(out[i]) {
            continue;
        }
        for (by, far) in WAYS {
            if let Some(j) = g.step(i, by).filter(|j| is_new[*j]) {
                let d = out[i] + far * g.cell as f32;
                if d < out[j] - 1e-4 {
                    out[j] = d;
                    open.push((key(d), j));
                }
            }
        }
    }
    let mut bad = vec![false; now.len()];
    new.iter().for_each(|i| bad[*i] = out[*i] > LEDGE as f32);
    // What is held at both ends of a short stretch is a bridge.
    if new.iter().any(|i| bad[*i]) {
        let mut fine = Vec::new();
        let mut run = |line: &mut dyn Iterator<Item = usize>| {
            let (mut held, mut stretch) = (false, Vec::new());
            for i in line {
                if bad[i] {
                    stretch.push(i);
                    continue;
                }
                if held && now[i] && !stretch.is_empty() && stretch.len() as f64 * g.cell + 2.0 * LEDGE <= BRIDGE {
                    fine.append(&mut stretch);
                }
                stretch.clear();
                held = now[i];
            }
        };
        (0..g.deep).for_each(|r| run(&mut (r * g.wide..(r + 1) * g.wide)));
        (0..g.wide).for_each(|c| run(&mut (c..g.wide * g.deep).step_by(g.wide)));
        for i in fine {
            bad[i] = false;
            out[i] = 0.0;
        }
    }
    let list = new.into_iter().filter(|i| bad[*i]).map(|i| (i, out[i].is_infinite())).collect::<Vec<_>>();
    list.iter().for_each(|(i, _)| out[*i] = LEDGE as f32);
    (out, list)
}

/// The smallest section modulus of the foot, over all the ways it could tip.
fn modulus(g: &Grid, foot: &[bool]) -> f64 {
    let at: Vec<[f64; 2]> = (0..foot.len()).filter(|i| foot[*i]).map(|i| g.at(i)).collect();
    let n = at.len() as f64;
    if at.is_empty() {
        return 0.0;
    }
    let mid = at.iter().fold([0.0; 2], |s, p| [s[0] + p[0] / n, s[1] + p[1] / n]);
    let ways = (0..12).map(|k| f64::from(k) * std::f64::consts::PI / 12.0);
    ways.map(|a| {
        let far = |p: &[f64; 2]| (p[0] - mid[0]) * a.cos() + (p[1] - mid[1]) * a.sin();
        let bend: f64 = at.iter().map(|p| far(p).powi(2) + g.cell * g.cell / 12.0).sum::<f64>() * g.cell * g.cell;
        bend / (at.iter().map(|p| far(p).abs()).fold(0.0, f64::max) + g.cell / 2.0)
    })
    .fold(f64::INFINITY, f64::min)
}

/// Points along the outlines of a slice, for the nozzle to visit.
fn path(cut: &Slice) -> Vec<[f64; 2]> {
    let gap = (perimeter(cut) / 36.0).max(1.0);
    let mut out = Vec::new();
    for line in shape::loops(cut) {
        let mut left = 0.0;
        for i in 0..line.len() {
            let (a, b) = (line[i], line[(i + 1) % line.len()]);
            let long = (b[0] - a[0]).hypot(b[1] - a[1]);
            while left < long {
                out.push([a[0] + (b[0] - a[0]) * left / long, a[1] + (b[1] - a[1]) * left / long]);
                left += gap;
            }
            left -= long;
        }
    }
    out
}

pub fn plan(tris: &[Tri], s: &Settings) -> Plan {
    let mut p = Plan::default();
    let (low, high) = shape::bounds(tris);
    let tall = high[2] - low[2];
    if tris.is_empty() || tall < 1e-6 {
        return p;
    }
    // Coarser than the real layers when it is tall: their number is what costs time here.
    let count = (tall / LAYER).ceil().clamp(1.0, 170.0);
    let dz = tall / count;
    let rim = s.brim.max(0.0) + 1.0;
    let size = (high[0] - low[0]).max(high[1] - low[1]) + 2.0 * rim;
    let cell = (size / 560.0).max(0.4);
    let wide = |k: usize| ((high[k] - low[k] + 2.0 * rim) / cell).ceil() as usize + 1;
    let g = Grid { low: [low[0] - rim, low[1] - rim], cell, wide: wide(0), deep: wide(1) };
    let square = cell * cell;

    let heights: Vec<f64> = (0..count as usize).map(|i| low[2] + (i as f64 + 0.5) * dz).collect();
    let cuts = shape::slices(tris, 2, &heights);

    // The foot, and how well it holds.
    let first = &shape::slices(tris, 2, &[low[2] + (dz / 2.0).min(LAYER / 2.0)])[0];
    let mut foot = g.mask(first);
    p.foot = shape::area(first);
    if s.brim > 0.0 {
        let near = g.around(s.brim);
        let edge: Vec<usize> = (0..foot.len()).filter(|i| foot[*i] && [[1, 0], [-1, 0], [0, 1], [0, -1]].iter().any(|d| g.step(*i, *d).is_none_or(|j| !foot[j]))).collect();
        let before = foot.iter().filter(|f| **f).count();
        for i in edge {
            near.iter().filter_map(|d| g.step(i, *d)).for_each(|j| foot[j] = true);
        }
        p.extra += (foot.iter().filter(|f| **f).count() - before) as f64 * square * LAYER;
    }
    p.hold = GRIP * modulus(&g, &foot);

    let mut under: Vec<f32> = Vec::new();
    let mut last = vec![0.0; g.wide * g.deep]; // how high the part is so far, everywhere
    let mut props: HashMap<[i64; 2], [f64; 2]> = HashMap::new();
    let mut spots = HashSet::new();
    let (mut solid, mut bad) = (0.0, 0.0);
    for (i, cut) in cuts.iter().enumerate() {
        let now = g.mask(cut);
        let area = shape::area(cut).max(0.0);
        let walls = (perimeter(cut) * s.walls).min(area);
        let mut mm3 = (walls + (area - walls) * s.infill) * dz;
        solid += area * dz;
        // Solid skin wherever the part begins or ends.
        let bare = if i == 0 || i + 1 == cuts.len() { area } else { 0.0 }
            + if i > 0 { now.iter().zip(&under).filter(|(a, b)| **a != (**b >= 0.0)).count() as f64 * square } else { 0.0 };
        if area > 0.0 {
            mm3 += (bare * SKIN).min(area * 2.0 * dz.max(SKIN)) * (1.0 - walls / area) * (1.0 - s.infill);
        }
        let z = i as f64 * dz;
        let out = if i == 0 {
            now.iter().map(|n| if *n { 0.0 } else { -1.0 }).collect()
        } else {
            let (mut out, list) = overhang(&g, &now, &under, dz);
            bad *= 0.7; // a little of it is covered up again
            for (k, lost) in list {
                let at = g.at(k);
                if s.supports {
                    out[k] = 0.0;
                    p.extra += (z - last[k]).max(0.0) * square * SPARSE;
                    let prop = props.entry([(at[0] / 4.0).round() as i64, (at[1] / 4.0).round() as i64]).or_insert([last[k], z]);
                    *prop = [prop[0].min(last[k]), prop[1].max(z)];
                    continue;
                }
                bad += square * if lost { 6.0 } else { 1.0 };
                if spots.insert([(at[0] / 2.0).round() as i64, (at[1] / 2.0).round() as i64, i as i64]) {
                    p.hanging.push([at[0], at[1], low[2] + z]);
                }
            }
            if bad > 12.0 && p.air.is_none() {
                p.air = Some(z);
            }
            out
        };
        now.iter().zip(&mut last).filter(|(n, _)| **n).for_each(|(_, l)| *l = z + dz);
        p.layers.push(Layer { top: z + dz, mm3, path: path(cut) });
        under = out;
    }
    p.pillars = props.iter().map(|(k, z)| [k[0] as f64 * 4.0, k[1] as f64 * 4.0, z[0], z[1]]).filter(|q| q[3] - q[2] > 0.3).collect();
    p.pillars.sort_by(|a, b| (a[0], a[1]).partial_cmp(&(b[0], b[1])).unwrap());
    if p.air.is_none() {
        p.hanging.clear(); // here and there a line sags a little
    }
    // No more plastic than there is room for.
    p.part = p.layers.iter().map(|l| l.mm3).sum();
    if p.part > solid && p.part > 0.0 {
        let k = solid / p.part;
        p.layers.iter_mut().for_each(|l| l.mm3 *= k);
        p.part = solid;
    }
    if p.extra > 0.0 {
        let k = 1.0 + p.extra / p.part.max(1e-9);
        p.layers.iter_mut().for_each(|l| l.mm3 *= k);
    }
    p.melting = (p.part + p.extra) / FLOW;
    p.moving = tall / LAYER * HOPS;
    p
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::shape::tests::{block, hollow};

    fn with(f: impl Fn(&mut Settings)) -> Settings {
        let mut s = Settings::default();
        f(&mut s);
        s
    }

    fn near(a: f64, b: f64, by: f64) -> bool {
        (a - b).abs() <= b.abs() * by
    }

    #[test]
    fn plastic_and_time() {
        // Thin things are solid whatever the infill, thick ones mostly air.
        let sheet = plan(&block([0.0; 3], [90.0, 60.0, 1.6]), &Settings::default());
        assert!(near(sheet.part, 90.0 * 60.0 * 1.6, 0.03), "{}", sheet.part);
        let cube = block([0.0; 3], [40.0; 3]);
        let light = plan(&cube, &Settings::default());
        let full = plan(&cube, &with(|s| s.infill = 1.0));
        assert!(near(full.part, 64000.0, 0.01), "{}", full.part);
        // Walls 5 g, top and bottom 2.4 g, the rest at 15 %.
        assert!(near(light.part, 6272.0 - 1000.0 + 2560.0 + 0.15 * 55000.0, 0.12), "{}", light.part);
        let time = light.melting + light.moving;
        assert!(time > 1500.0 && time < 4500.0, "{time} s");
        assert!(light.air.is_none() && light.hanging.is_empty());
        assert!(near(light.layers.last().unwrap().top, 40.0, 1e-9) && light.layers.iter().all(|l| l.path.len() >= 30));
        assert!(near(light.layers.iter().map(|l| l.mm3).sum(), light.part, 1e-6));
    }

    #[test]
    fn into_thin_air() {
        // A table on one leg: its top hangs far out. Upside down it is fine.
        let mut table = block([-5.0, -5.0, 0.0], [5.0, 5.0, 20.0]);
        table.extend(block([-30.0, -20.0, 20.0], [30.0, 20.0, 23.0]));
        let bad = plan(&table, &Settings::default());
        assert!(near(bad.air.unwrap(), 20.0, 0.02) && bad.hanging.iter().all(|h| (h[2] - 20.0).abs() < 0.3), "{:?}", bad.air);
        let good = plan(&table, &with(|s| s.supports = true));
        assert!(good.air.is_none() && good.pillars.len() > 60, "{} pillars", good.pillars.len());
        assert!(near(good.extra, (60.0 * 40.0 - 100.0) * 20.0 * SPARSE, 0.1), "{}", good.extra);
        let turned: Vec<Tri> = table.iter().map(|t| t.map(|p| [p[0], -p[1], 23.0 - p[2]])).collect();
        assert!(plan(&turned, &Settings::default()).air.is_none());
        // Something that starts above the bed with nothing below.
        let mut lost = block([0.0; 3], [10.0, 10.0, 10.0]);
        lost.extend(block([12.0, 0.0, 5.0], [15.0, 3.0, 10.0]));
        assert!(near(plan(&lost, &Settings::default()).air.unwrap(), 5.0, 0.05));
    }

    #[test]
    fn plastic_spans_a_gap() {
        // A block with a tunnel through it: 10 mm can be bridged, 30 mm can't.
        for (wide, fine) in [(10.0, true), (30.0, false)] {
            let mut b = block([0.0; 3], [60.0, 30.0, 20.0]);
            b.extend(hollow([30.0 - wide / 2.0, -1e-9, 5.0], [30.0 + wide / 2.0, 30.0 + 1e-9, 12.0]));
            assert_eq!(plan(&b, &Settings::default()).air.is_none(), fine, "{wide} mm");
        }
    }

    #[test]
    fn slopes_hold_themselves() {
        // A wedge leaning out at 45 degrees prints, at 70 degrees it doesn't.
        for (out, fine) in [(20.0, true), (55.0, false)] {
            let lean = |p: V3| [p[0] + p[2] * out / 20.0, p[1], p[2]];
            let b: Vec<Tri> = block([0.0; 3], [20.0, 20.0, 20.0]).iter().map(|t| t.map(lean)).collect();
            let p = plan(&b, &Settings::default());
            assert_eq!(p.air.is_none(), fine, "{out} mm out: {:?} {}", p.air, p.hanging.len());
        }
    }

    #[test]
    fn a_fin_on_its_edge_needs_a_rim() {
        let fin = block([0.0; 3], [90.0, 1.6, 80.0]);
        let (thin, held) = (plan(&fin, &Settings::default()), plan(&fin, &with(|s| s.brim = 8.0)));
        assert!(thin.hold > 10.0 && thin.hold < 40.0, "{}", thin.hold);
        assert!(held.hold > 500.0 && held.extra > 100.0, "{}", held.hold);
        // Flat on the bed nothing tips it.
        assert!(plan(&block([0.0; 3], [90.0, 80.0, 1.6]), &Settings::default()).hold > 1e4);
    }
}
