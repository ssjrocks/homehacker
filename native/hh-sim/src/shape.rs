//! Solid shapes as triangles, in millimetres and the way a 3D printer sees them: x to the right, y to
//! the back, z up. Reads and writes STL files, measures, shades, finds what a ray hits, and cuts slices.

use std::collections::HashMap;

pub type V3 = [f64; 3];
pub type Tri = [V3; 3];

/// Corners closer than this are the same one.
const WELD: f64 = 1e-3;
/// More triangles than this are no fun to work with.
pub const MOST: usize = 400_000;

pub fn sub(a: V3, b: V3) -> V3 {
    [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
}
pub fn add(a: V3, b: V3) -> V3 {
    [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
}
pub fn mul(a: V3, k: f64) -> V3 {
    [a[0] * k, a[1] * k, a[2] * k]
}
pub fn dot(a: V3, b: V3) -> f64 {
    a[0] * b[0] + a[1] * b[1] + a[2] * b[2]
}
pub fn cross(a: V3, b: V3) -> V3 {
    [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]]
}
pub fn unit(a: V3) -> V3 {
    let l = dot(a, a).sqrt();
    if l > 1e-12 { mul(a, 1.0 / l) } else { [0.0; 3] }
}

fn key(p: V3) -> [i64; 3] {
    p.map(|v| (v / WELD).round() as i64)
}

/// Twice its area, along its normal. Corners go round against the clock when seen from outside.
fn face(t: &Tri) -> V3 {
    cross(sub(t[1], t[0]), sub(t[2], t[0]))
}

// ---- STL files

/// Reads an STL file of either sort. They don't say their unit; it is taken to be millimetres.
pub fn read_stl(bytes: &[u8]) -> Result<Vec<Tri>, String> {
    let tris = if bytes.len() >= 84 && bytes.len() == 84 + 50 * u32::from_le_bytes(bytes[80..84].try_into().unwrap()) as usize {
        let n = |b: &[u8]| f32::from_le_bytes(b.try_into().unwrap()) as f64;
        let point = |b: &[u8]| [n(&b[0..4]), n(&b[4..8]), n(&b[8..12])];
        bytes[84..].chunks_exact(50).map(|c| [point(&c[12..24]), point(&c[24..36]), point(&c[36..48])]).collect()
    } else {
        let text = std::str::from_utf8(bytes).map_err(|_| "This is not an STL file, or only a part of one.")?;
        if !text.trim_start().starts_with("solid") {
            return Err("This is not an STL file, or only a part of one.".into());
        }
        let mut points = Vec::new();
        for line in text.lines() {
            if let Some(rest) = line.trim_start().strip_prefix("vertex") {
                let v: Vec<f64> = rest.split_whitespace().filter_map(|w| w.parse().ok()).collect();
                points.push(<V3>::try_from(v).map_err(|_| "A corner in this file has no three numbers.")?);
            }
        }
        points.chunks_exact(3).map(|c| [c[0], c[1], c[2]]).collect::<Vec<Tri>>()
    };
    if tris.is_empty() {
        return Err("There is no shape in this file.".into());
    }
    if tris.len() > MOST {
        return Err(format!("This shape is made of {} triangles. {MOST} are the most.", tris.len()));
    }
    if tris.iter().flatten().flatten().any(|v| !v.is_finite() || v.abs() > 1e5) {
        return Err("This file has numbers in it that can't be right.".into());
    }
    Ok(tris)
}

pub fn write_stl(tris: &[Tri]) -> Vec<u8> {
    let mut out = Vec::with_capacity(84 + tris.len() * 50);
    let mut head = b"Made in Homehacker, in millimetres".to_vec();
    head.resize(80, 0);
    out.extend(head);
    out.extend((tris.len() as u32).to_le_bytes());
    for t in tris {
        for p in std::iter::once(&unit(face(t))).chain(t) {
            p.iter().for_each(|v| out.extend((*v as f32).to_le_bytes()));
        }
        out.extend([0, 0]);
    }
    out
}

// ---- measuring

/// Edges that don't join exactly two triangles, one going each way: 0 for a skin without holes.
pub fn open_edges(tris: &[Tri]) -> usize {
    let mut seen: HashMap<([i64; 3], [i64; 3]), i32> = HashMap::new();
    for t in tris {
        let k = t.map(key);
        if k[0] == k[1] || k[1] == k[2] || k[2] == k[0] {
            continue;
        }
        for (a, b) in [(k[0], k[1]), (k[1], k[2]), (k[2], k[0])] {
            *seen.entry(if a < b { (a, b) } else { (b, a) }).or_default() += if a < b { 1 } else { -1 };
        }
    }
    seen.values().filter(|n| **n != 0).count()
}

/// Lowest and highest corner.
pub fn bounds(tris: &[Tri]) -> (V3, V3) {
    let mut lo = [f64::INFINITY; 3];
    let mut hi = [f64::NEG_INFINITY; 3];
    for p in tris.iter().flatten() {
        for i in 0..3 {
            lo[i] = lo[i].min(p[i]);
            hi[i] = hi[i].max(p[i]);
        }
    }
    if tris.is_empty() { ([0.0; 3], [0.0; 3]) } else { (lo, hi) }
}

/// Volume in cubic millimetres, and where its middle is.
pub fn volume(tris: &[Tri]) -> (f64, V3) {
    let Some(o) = tris.first().map(|t| t[0]) else { return (0.0, [0.0; 3]) };
    let (mut v, mut m) = (0.0, [0.0; 3]);
    for t in tris {
        let [a, b, c] = t.map(|p| sub(p, o));
        let six = dot(a, cross(b, c));
        v += six / 6.0;
        m = add(m, mul(add(add(a, b), c), six / 24.0));
    }
    (v, if v.abs() > 1e-9 { add(o, mul(m, 1.0 / v)) } else { o })
}

/// A normal for every corner. Faces that meet at a flat angle look round, sharper edges stay sharp.
pub fn shade(tris: &[Tri], crease_deg: f64) -> Vec<V3> {
    let least = crease_deg.to_radians().cos();
    let faces: Vec<V3> = tris.iter().map(face).collect();
    let units: Vec<V3> = faces.iter().map(|f| unit(*f)).collect();
    let mut at: HashMap<[i64; 3], Vec<usize>> = HashMap::with_capacity(tris.len());
    for (i, t) in tris.iter().enumerate() {
        t.iter().for_each(|p| at.entry(key(*p)).or_default().push(i));
    }
    let mut out = Vec::with_capacity(tris.len() * 3);
    for (i, t) in tris.iter().enumerate() {
        for k in 0..3 {
            // Each face counts by its angle at this corner, so that how a flat side was cut into
            // triangles makes no difference.
            let sum = at[&key(t[k])].iter().filter(|j| dot(units[**j], units[i]) > least).fold([0.0; 3], |s, &j| {
                let o = &tris[j];
                let c = (0..3).find(|c| key(o[*c]) == key(t[k])).unwrap_or(0);
                let (a, b) = (unit(sub(o[(c + 1) % 3], o[c])), unit(sub(o[(c + 2) % 3], o[c])));
                add(s, mul(units[j], dot(a, b).clamp(-1.0, 1.0).acos()))
            });
            out.push(if dot(sum, sum) > 1e-12 { unit(sum) } else { units[i] });
        }
    }
    out
}

/// The lines to draw a shape with: edges where its skin bends by more than `crease_deg`. Two ends each.
pub fn edges(tris: &[Tri], crease_deg: f64) -> Vec<[V3; 2]> {
    let least = crease_deg.to_radians().cos();
    let units: Vec<V3> = tris.iter().map(|t| unit(face(t))).collect();
    let mut at: HashMap<([i64; 3], [i64; 3]), Vec<usize>> = HashMap::with_capacity(tris.len() * 2);
    for (i, t) in tris.iter().enumerate() {
        for k in 0..3 {
            let (a, b) = (key(t[k]), key(t[(k + 1) % 3]));
            at.entry((a.min(b), a.max(b))).or_default().push(i);
        }
    }
    // Which way a sliver faces is anybody's guess.
    let sure: Vec<bool> = tris.iter().map(|t| {
        let long = (0..3).map(|k| sub(t[(k + 1) % 3], t[k])).map(|e| dot(e, e).sqrt()).fold(0.0, f64::max);
        dot(face(t), face(t)).sqrt() > 0.02 * long
    }).collect();
    let mut out = Vec::new();
    for (i, t) in tris.iter().enumerate() {
        for k in 0..3 {
            let (p, q) = (t[k], t[(k + 1) % 3]);
            let (a, b) = (key(p), key(q));
            let who = &at[&(a.min(b), a.max(b))];
            // Each once, by the first of its triangles.
            if who[0] == i && sure[i] && who.iter().any(|j| sure[*j] && dot(units[*j], units[i]) < least) {
                out.push([p, q]);
            }
        }
    }
    out
}

/// The first thing a ray hits: how far along it, and which triangle.
pub fn hit(tris: &[Tri], from: V3, dir: V3) -> Option<(f64, usize)> {
    let mut best: Option<(f64, usize)> = None;
    for (i, t) in tris.iter().enumerate() {
        let (e1, e2) = (sub(t[1], t[0]), sub(t[2], t[0]));
        let p = cross(dir, e2);
        let det = dot(e1, p);
        if det.abs() < 1e-12 {
            continue;
        }
        let s = sub(from, t[0]);
        let u = dot(s, p) / det;
        let q = cross(s, e1);
        let v = dot(dir, q) / det;
        let far = dot(e2, q) / det;
        if u >= 0.0 && v >= 0.0 && u + v <= 1.0 && far > 1e-6 && best.is_none_or(|b| far < b.0) {
            best = Some((far, i));
        }
    }
    best
}

pub fn normal(t: &Tri) -> V3 {
    unit(face(t))
}

// ---- roughly

/// A few boxes, from corner to corner, that fill about what a shape does. Flat sides are met exactly.
pub fn blocks(tris: &[Tri]) -> Vec<(V3, V3)> {
    let (lo, hi) = bounds(tris);
    if tris.is_empty() {
        return Vec::new();
    }
    let marks = [0, 1, 2].map(|a| {
        let side = (hi[(a + 1) % 3] - lo[(a + 1) % 3]) * (hi[(a + 2) % 3] - lo[(a + 2) % 3]);
        let mut flat: HashMap<i64, f64> = HashMap::new();
        for t in tris {
            let n = face(t);
            if n[a].abs() > 0.999 * dot(n, n).sqrt() {
                *flat.entry((t[0][a] * 10.0).round() as i64).or_default() += n[a].abs() / 2.0;
            }
        }
        let mut at: Vec<f64> = flat.iter().filter(|f| *f.1 > side * 0.04).map(|f| *f.0 as f64 / 10.0).filter(|v| *v > lo[a] + 0.5 && *v < hi[a] - 0.5).collect();
        at.extend([lo[a], hi[a]]);
        at.sort_by(f64::total_cmp);
        at.dedup_by(|b, a| *b - *a < 0.3);
        let most = (hi[a] - lo[a]) / 5.0;
        let mut out = vec![at[0]];
        for w in at.windows(2) {
            let n = ((w[1] - w[0]) / most).ceil().max(1.0);
            out.extend((1..=n as usize).map(|i| w[0] + (w[1] - w[0]) * i as f64 / n));
        }
        out
    });
    let mid = |a: usize| marks[a].windows(2).map(|w| (w[0] + w[1]) / 2.0 + 0.013).collect::<Vec<_>>();
    let (ys, zs) = (mid(1), mid(2));
    let mut full: Vec<Vec<Vec<bool>>> = slices(tris, 0, &mid(0)).iter()
        .map(|cut| zs.iter().map(|z| { let s = spans(cut, true, *z); ys.iter().map(|y| s.iter().any(|s| s.0 < *y && *y < s.1)).collect() }).collect())
        .collect();
    let (nx, ny, nz) = (full.len(), ys.len(), zs.len());
    let mut out = Vec::new();
    for x in 0..nx {
        for z in 0..nz {
            for y in 0..ny {
                if !full[x][z][y] {
                    continue;
                }
                // As far as it goes along y, then z, then x.
                let y1 = (y..ny).find(|k| !full[x][z][*k]).unwrap_or(ny);
                let row = |f: &Vec<Vec<Vec<bool>>>, x: usize, z: usize| (y..y1).all(|k| f[x][z][k]);
                let z1 = (z..nz).find(|k| !row(&full, x, *k)).unwrap_or(nz);
                let x1 = (x..nx).find(|i| !(z..z1).all(|k| row(&full, *i, k))).unwrap_or(nx);
                for f in &mut full[x..x1] {
                    for r in &mut f[z..z1] {
                        r[y..y1].fill(false);
                    }
                }
                out.push(([marks[0][x], marks[1][y], marks[2][z]], [marks[0][x1], marks[1][y1], marks[2][z1]]));
            }
        }
    }
    out
}

/// The corners that stick out furthest, each way.
pub fn corners(tris: &[Tri]) -> Vec<V3> {
    let mut out: Vec<V3> = Vec::new();
    for i in 0..27 {
        let way = [i % 3, i / 3 % 3, i / 9].map(|k| k as f64 - 1.0);
        let best = tris.iter().flatten().max_by(|a, b| dot(**a, way).total_cmp(&dot(**b, way)));
        if let Some(p) = best.filter(|p| way != [0.0; 3] && !out.contains(p)) {
            out.push(*p);
        }
    }
    out
}

// ---- slices

/// A cut across a shape: pieces of its outline, each with the solid on its left.
pub type Slice = Vec<[[f64; 2]; 2]>;

/// Cuts across an axis (0 x, 1 y, 2 z) at the given places, which must be in rising order. The two
/// numbers of a point are the next two axes in turn: y and z for a cut across x, and so on.
pub fn slices(tris: &[Tri], axis: usize, at: &[f64]) -> Vec<Slice> {
    let (u, v) = ((axis + 1) % 3, (axis + 2) % 3);
    let mut out = vec![Slice::new(); at.len()];
    for t in tris {
        let h = t.map(|p| p[axis]);
        let (lo, hi) = (h[0].min(h[1]).min(h[2]), h[0].max(h[1]).max(h[2]));
        let first = at.partition_point(|z| *z < lo);
        for (z, cut) in at[first..].iter().zip(&mut out[first..]).take_while(|(z, _)| **z < hi) {
            // A corner right on the cut counts as above it, so every cut line is closed.
            let mut ends = [None; 2];
            for i in 0..3 {
                let j = (i + 1) % 3;
                let (a, b) = (h[i] >= *z, h[j] >= *z);
                if a != b {
                    let k = (z - h[i]) / (h[j] - h[i]);
                    let p = [t[i][u] + (t[j][u] - t[i][u]) * k, t[i][v] + (t[j][v] - t[i][v]) * k];
                    ends[usize::from(b)] = Some(p);
                }
            }
            if let [Some(a), Some(b)] = ends {
                cut.push([a, b]);
            }
        }
    }
    out
}

/// Area of a slice, less its holes.
pub fn area(cut: &Slice) -> f64 {
    cut.iter().map(|[a, b]| (a[0] * b[1] - a[1] * b[0]) / 2.0).sum()
}

/// Where a line across a slice runs through the solid: along the first direction at `w` of the
/// second, or the other way round.
pub fn spans(cut: &Slice, along_first: bool, w: f64) -> Vec<(f64, f64)> {
    let (a, b) = if along_first { (0, 1) } else { (1, 0) };
    let mut marks: Vec<(f64, i32)> = cut
        .iter()
        .filter(|[p, q]| (p[b] <= w) != (q[b] <= w))
        .map(|[p, q]| (p[a] + (q[a] - p[a]) * (w - p[b]) / (q[b] - p[b]), if q[b] > p[b] { 1 } else { -1 }))
        .collect();
    marks.sort_by(|x, y| x.0.total_cmp(&y.0));
    let (mut depth, mut from, mut out) = (0, 0.0, Vec::new());
    for (x, turn) in marks {
        if depth == 0 {
            from = x;
        }
        depth += turn;
        if depth == 0 && x > from {
            out.push((from, x));
        }
    }
    out
}

/// Joins the pieces of an outline into closed lines, the longest first.
pub fn loops(cut: &Slice) -> Vec<Vec<[f64; 2]>> {
    let k = |p: [f64; 2]| p.map(|v| (v / WELD).round() as i64);
    let mut next: HashMap<[i64; 2], Vec<usize>> = HashMap::with_capacity(cut.len());
    for (i, s) in cut.iter().enumerate() {
        next.entry(k(s[0])).or_default().push(i);
    }
    let mut used = vec![false; cut.len()];
    let mut out = Vec::new();
    for i in 0..cut.len() {
        let mut line = Vec::new();
        let mut now = i;
        while !used[now] {
            used[now] = true;
            line.push(cut[now][0]);
            match next.get(&k(cut[now][1])).and_then(|l| l.iter().find(|j| !used[**j])) {
                Some(&j) => now = j,
                None => break,
            }
        }
        if line.len() > 2 {
            out.push(line);
        }
    }
    let round = |l: &Vec<[f64; 2]>| (0..l.len()).map(|i| (l[i][0] - l[(i + 1) % l.len()][0]).hypot(l[i][1] - l[(i + 1) % l.len()][1])).sum::<f64>();
    out.sort_by(|a, b| round(b).total_cmp(&round(a)));
    out
}

#[cfg(test)]
pub mod tests {
    use super::*;

    /// A box from one corner to the other.
    pub fn block(lo: V3, hi: V3) -> Vec<Tri> {
        let p = |i: usize| [if i & 1 > 0 { hi[0] } else { lo[0] }, if i & 2 > 0 { hi[1] } else { lo[1] }, if i & 4 > 0 { hi[2] } else { lo[2] }];
        [[0, 2, 3, 1], [4, 5, 7, 6], [0, 1, 5, 4], [2, 6, 7, 3], [0, 4, 6, 2], [1, 3, 7, 5]]
            .iter()
            .flat_map(|q| [[p(q[0]), p(q[1]), p(q[2])], [p(q[0]), p(q[2]), p(q[3])]])
            .collect()
    }

    /// The same turned inside out, to be a hole in something.
    pub fn hollow(lo: V3, hi: V3) -> Vec<Tri> {
        block(lo, hi).into_iter().map(|[a, b, c]| [a, c, b]).collect()
    }

    #[test]
    fn a_block_measures_what_it_should() {
        let b = block([1.0, 2.0, 3.0], [11.0, 22.0, 6.0]);
        let (v, m) = volume(&b);
        assert!((v - 600.0).abs() < 1e-9 && open_edges(&b) == 0);
        assert!(sub(m, [6.0, 12.0, 4.5]).iter().all(|d| d.abs() < 1e-9), "{m:?}");
        assert_eq!(bounds(&b), ([1.0, 2.0, 3.0], [11.0, 22.0, 6.0]));
        assert!(open_edges(&b[1..]) > 0, "a missing triangle is a hole");
        // Its edges stay sharp.
        for (n, t) in shade(&b, 30.0).chunks(3).zip(&b) {
            assert!(n.iter().all(|n| dot(*n, normal(t)) > 0.999));
        }
    }

    #[test]
    fn an_angle_is_two_boxes() {
        // An L: the lower side 40 long and 4 thick, the upright one 30 high.
        let mut l = block([0.0, 0.0, 0.0], [20.0, 40.0, 4.0]);
        l.extend(block([0.0, 0.0, 4.0], [20.0, 4.0, 30.0]));
        let b = blocks(&l);
        assert_eq!(b.len(), 2, "{b:?}");
        let full: f64 = b.iter().map(|(a, b)| (0..3).map(|i| b[i] - a[i]).product::<f64>()).sum();
        assert!((full - (20.0 * 40.0 * 4.0 + 20.0 * 4.0 * 26.0)).abs() < 1e-6, "{b:?}");
        assert!(corners(&l).contains(&[20.0, 40.0, 0.0]) && corners(&l).contains(&[0.0, 0.0, 30.0]));
    }

    #[test]
    fn stl_files_go_out_and_come_in() {
        let b = block([0.0; 3], [10.0, 20.0, 3.0]);
        let back = read_stl(&write_stl(&b)).unwrap();
        assert_eq!(back, b);
        let mut text = String::from("solid thing\n");
        for t in &b {
            text += "facet normal 0 0 0\nouter loop\n";
            t.iter().for_each(|p| text += &format!("  vertex {} {:e} {}\n", p[0], p[1], p[2]));
            text += "endloop\nendfacet\n";
        }
        assert_eq!(read_stl((text + "endsolid thing\n").as_bytes()).unwrap(), b);
        assert!(read_stl(b"solid nothing\nendsolid").is_err());
        assert!(read_stl(&write_stl(&b)[..300]).is_err() && read_stl(b"PNG").is_err());
    }

    #[test]
    fn a_block_has_twelve_edges() {
        assert_eq!(edges(&block([0.0; 3], [10.0, 20.0, 30.0]), 30.0).len(), 12);
    }

    #[test]
    fn slices_know_their_holes() {
        let mut b = block([0.0; 3], [10.0, 20.0, 30.0]);
        b.extend(hollow([2.0, 2.0, 5.0], [8.0, 18.0, 25.0]));
        let cuts = slices(&b, 2, &[1.0, 15.0]);
        assert!((area(&cuts[0]) - 200.0).abs() < 1e-9 && (area(&cuts[1]) - (200.0 - 96.0)).abs() < 1e-9);
        assert_eq!(spans(&cuts[1], true, 10.0), vec![(0.0, 2.0), (8.0, 10.0)]);
        assert_eq!(spans(&cuts[1], false, 5.0), vec![(0.0, 2.0), (18.0, 20.0)]);
        let l = loops(&cuts[1]);
        assert!(l.len() == 2 && l[0].len() >= 4);
        // Across x the first direction is y, the second z.
        let side = &slices(&b, 0, &[5.0])[0];
        assert!((area(side) - (600.0 - 320.0)).abs() < 1e-9);
        assert_eq!(spans(side, true, 15.0), vec![(0.0, 2.0), (18.0, 20.0)]);
    }

    #[test]
    fn a_ray_finds_the_near_side() {
        let b = block([0.0; 3], [10.0, 20.0, 30.0]);
        let (far, i) = hit(&b, [5.0, 5.0, 100.0], [0.0, 0.0, -1.0]).unwrap();
        assert!((far - 70.0).abs() < 1e-9 && normal(&b[i])[2] > 0.99);
        assert!(hit(&b, [50.0, 5.0, 100.0], [0.0, 0.0, -1.0]).is_none());
    }
}
