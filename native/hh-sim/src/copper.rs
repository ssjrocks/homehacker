//! Printed circuit boards as copper: which pieces touch, which come too close to each other, the
//! ground fill, and a router that finds a way for the connections that are left. Lengths are in
//! millimetres, x to the right and y down from the board's top left corner.

use serde::Deserialize;
use std::cmp::Reverse;
use std::collections::{BTreeMap, BinaryHeap, VecDeque};

/// The least gap between two nets that the board maker promises to keep open.
pub const CLEAR: f64 = 0.2;
/// Closer than this, and the etching leaves the two joined.
pub const BRIDGE: f64 = 0.1;
/// How far copper has to stay away from the edge, where the board is cut.
pub const EDGE: f64 = 0.3;
/// How wide a via is.
pub const VIA: f64 = 0.8;
/// The gap the ground fill leaves around everything else.
pub const FILL_GAP: f64 = 0.3;
/// A neck of the fill narrower than twice this doesn't count as a connection.
const FILL_NECK: f64 = 0.1;
const FILL_STEP: f64 = 0.125;
/// The router's grid: an eighth of a pin's distance.
const GRID: f64 = 0.3175;

const FRONT: u8 = 1;
const BACK: u8 = 2;

#[derive(Deserialize, Clone, Debug)]
pub struct Pad {
    pub net: i32,
    pub x: f64,
    pub y: f64,
    pub w: f64,
    pub h: f64,
    #[serde(default)]
    pub round: bool,
    /// How wide the hole is. Without one the pad is on the front only.
    #[serde(default)]
    pub hole: f64,
}

#[derive(Deserialize, Clone, Debug, PartialEq)]
pub struct Track {
    pub net: i32,
    /// 0 front, 1 back.
    pub layer: u8,
    pub x1: f64,
    pub y1: f64,
    pub x2: f64,
    pub y2: f64,
    pub w: f64,
}

#[derive(Deserialize, Clone, Debug, PartialEq)]
pub struct Via {
    pub net: i32,
    pub x: f64,
    pub y: f64,
}

#[derive(Deserialize, Clone, Debug, Default)]
pub struct Layout {
    pub w: f64,
    pub h: f64,
    pub pads: Vec<Pad>,
    #[serde(default)]
    pub tracks: Vec<Track>,
    #[serde(default)]
    pub vias: Vec<Via>,
    /// The net that fills what is free on the back, if any.
    #[serde(default)]
    pub fill: Option<i32>,
}

// ---- shapes

type P = (f64, f64);

#[derive(Clone, Copy, Debug)]
enum Shape {
    /// A line with round ends, `r` to each side. A point is a disc.
    Line { a: P, b: P, r: f64 },
    Rect { c: P, half: P },
}

fn dist(a: P, b: P) -> f64 {
    (a.0 - b.0).hypot(a.1 - b.1)
}

fn middle(a: P, b: P) -> P {
    ((a.0 + b.0) / 2.0, (a.1 + b.1) / 2.0)
}

/// The point of a line that is closest to `p`.
fn nearest(p: P, a: P, b: P) -> P {
    let d = (b.0 - a.0, b.1 - a.1);
    let len = d.0 * d.0 + d.1 * d.1;
    if len < 1e-12 {
        return a;
    }
    let t = (((p.0 - a.0) * d.0 + (p.1 - a.1) * d.1) / len).clamp(0.0, 1.0);
    (a.0 + d.0 * t, a.1 + d.1 * t)
}

/// Where two lines cross.
fn crossing(a: P, b: P, c: P, d: P) -> Option<P> {
    let (u, v) = ((b.0 - a.0, b.1 - a.1), (d.0 - c.0, d.1 - c.1));
    let det = u.0 * v.1 - u.1 * v.0;
    if det.abs() < 1e-12 {
        return None;
    }
    let w = (c.0 - a.0, c.1 - a.1);
    let (s, t) = ((w.0 * v.1 - w.1 * v.0) / det, (w.0 * u.1 - w.1 * u.0) / det);
    ((0.0..=1.0).contains(&s) && (0.0..=1.0).contains(&t)).then_some((a.0 + u.0 * s, a.1 + u.1 * s))
}

/// How far two lines are apart, and the middle between them where they are closest.
fn between(a: P, b: P, c: P, d: P) -> (f64, P) {
    if let Some(p) = crossing(a, b, c, d) {
        return (0.0, p);
    }
    let ends = [(a, nearest(a, c, d)), (b, nearest(b, c, d)), (c, nearest(c, a, b)), (d, nearest(d, a, b))];
    let (p, q) = ends.into_iter().min_by(|x, y| dist(x.0, x.1).total_cmp(&dist(y.0, y.1))).unwrap();
    (dist(p, q), middle(p, q))
}

fn corners(c: P, h: P) -> [P; 4] {
    [(c.0 - h.0, c.1 - h.1), (c.0 + h.0, c.1 - h.1), (c.0 + h.0, c.1 + h.1), (c.0 - h.0, c.1 + h.1)]
}

impl Shape {
    /// How far a point is from the copper; 0 or less inside it.
    fn away(&self, p: P) -> f64 {
        match *self {
            Shape::Line { a, b, r } => dist(p, nearest(p, a, b)) - r,
            Shape::Rect { c, half } => {
                let d = ((p.0 - c.0).abs() - half.0, (p.1 - c.1).abs() - half.1);
                d.0.max(0.0).hypot(d.1.max(0.0)) + d.0.max(d.1).min(0.0)
            }
        }
    }

    /// The gap to another piece, 0 or less when they touch, and where that is.
    fn gap(&self, other: &Shape) -> (f64, P) {
        match (*self, *other) {
            (Shape::Line { a, b, r }, Shape::Line { a: c, b: d, r: q }) => {
                let (g, at) = between(a, b, c, d);
                (g - r - q, at)
            }
            (Shape::Line { a, b, r }, Shape::Rect { c, half }) => {
                if other.away(a) <= 0.0 {
                    return (-r, a);
                }
                let k = corners(c, half);
                let (g, at) = (0..4)
                    .map(|i| between(a, b, k[i], k[(i + 1) % 4]))
                    .min_by(|x, y| x.0.total_cmp(&y.0))
                    .unwrap();
                (g - r, at)
            }
            (Shape::Rect { .. }, Shape::Line { .. }) => other.gap(self),
            (Shape::Rect { c, half: h }, Shape::Rect { c: d, half: k }) => {
                let x = (c.0 - d.0).abs() - h.0 - k.0;
                let y = (c.1 - d.1).abs() - h.1 - k.1;
                (x.max(0.0).hypot(y.max(0.0)) + x.max(y).min(0.0), middle(c, d))
            }
        }
    }

    /// Left, top, right, bottom.
    fn bounds(&self) -> [f64; 4] {
        match *self {
            Shape::Line { a, b, r } => [a.0.min(b.0) - r, a.1.min(b.1) - r, a.0.max(b.0) + r, a.1.max(b.1) + r],
            Shape::Rect { c, half } => [c.0 - half.0, c.1 - half.1, c.0 + half.0, c.1 + half.1],
        }
    }
}

#[derive(Clone, Copy, Debug)]
struct Piece {
    net: i32,
    layers: u8,
    shape: Shape,
    pad: bool,
}

impl Pad {
    fn piece(&self) -> Piece {
        let c = (self.x, self.y);
        let shape = if self.round {
            Shape::Line { a: c, b: c, r: self.w / 2.0 }
        } else {
            Shape::Rect { c, half: (self.w / 2.0, self.h / 2.0) }
        };
        Piece { net: self.net, layers: if self.hole > 0.0 { FRONT | BACK } else { FRONT }, shape, pad: true }
    }
}

impl Track {
    fn piece(&self) -> Piece {
        let shape = Shape::Line { a: (self.x1, self.y1), b: (self.x2, self.y2), r: self.w / 2.0 };
        Piece { net: self.net, layers: if self.layer == 0 { FRONT } else { BACK }, shape, pad: false }
    }
}

impl Via {
    fn piece(&self) -> Piece {
        let c = (self.x, self.y);
        Piece { net: self.net, layers: FRONT | BACK, shape: Shape::Line { a: c, b: c, r: VIA / 2.0 }, pad: false }
    }
}

impl Layout {
    /// All copper: the pads, then the tracks, then the vias.
    fn pieces(&self) -> Vec<Piece> {
        let pads = self.pads.iter().map(Pad::piece);
        pads.chain(self.tracks.iter().map(Track::piece)).chain(self.vias.iter().map(Via::piece)).collect()
    }
}

/// Calls `f` for every two pieces on a common layer that are less than `reach` apart.
fn neighbours(pieces: &[Piece], reach: f64, mut f: impl FnMut(usize, usize, f64, P)) {
    let bounds: Vec<[f64; 4]> = pieces.iter().map(|p| p.shape.bounds()).collect();
    let mut order: Vec<usize> = (0..pieces.len()).collect();
    order.sort_by(|&i, &j| bounds[i][0].total_cmp(&bounds[j][0]));
    for (n, &i) in order.iter().enumerate() {
        for &j in &order[n + 1..] {
            if bounds[j][0] > bounds[i][2] + reach {
                break;
            }
            if pieces[i].layers & pieces[j].layers == 0
                || bounds[j][1] > bounds[i][3] + reach
                || bounds[i][1] > bounds[j][3] + reach
            {
                continue;
            }
            let (gap, at) = pieces[i].shape.gap(&pieces[j].shape);
            if gap < reach {
                f(i.min(j), i.max(j), gap, at);
            }
        }
    }
}

/// Things that are joined into groups.
struct Groups(Vec<usize>);

impl Groups {
    fn new(n: usize) -> Self {
        Groups((0..n).collect())
    }

    fn of(&mut self, i: usize) -> usize {
        let mut r = i;
        while self.0[r] != r {
            r = self.0[r];
        }
        let mut i = i;
        while self.0[i] != r {
            (i, self.0[i]) = (self.0[i], r);
        }
        r
    }

    fn join(&mut self, a: usize, b: usize) {
        let (a, b) = (self.of(a), self.of(b));
        self.0[a.max(b)] = a.min(b);
    }

    fn add(&mut self) -> usize {
        self.0.push(self.0.len());
        self.0.len() - 1
    }
}

// ---- the ground fill

/// The copper that fills the back of the board, in small squares.
struct Fill {
    cols: usize,
    rows: usize,
    /// 0 where there is none, else the number of the stretch it belongs to.
    stretch: Vec<u32>,
    count: usize,
}

impl Fill {
    fn new(w: f64, h: f64, pieces: &[Piece], net: i32) -> Self {
        let (cols, rows) = ((w / FILL_STEP) as usize + 1, (h / FILL_STEP) as usize + 1);
        let mut f = Fill { cols, rows, stretch: vec![u32::MAX; cols * rows], count: 0 };
        let rim = ((EDGE + FILL_NECK) / FILL_STEP).ceil() as usize;
        for y in 0..rows {
            for x in 0..cols {
                if x < rim || y < rim || x + rim >= cols || y + rim >= rows {
                    f.stretch[y * cols + x] = 0;
                }
            }
        }
        for p in pieces.iter().filter(|p| p.net != net && p.layers & BACK != 0) {
            f.squares(p.shape, FILL_GAP + FILL_NECK, |s| *s = 0);
        }
        let mut todo = Vec::new();
        for start in 0..f.stretch.len() {
            if f.stretch[start] != u32::MAX {
                continue;
            }
            f.count += 1;
            let mark = f.count as u32;
            f.stretch[start] = mark;
            todo.push(start);
            while let Some(i) = todo.pop() {
                // The rim is never filled, so every square has four neighbours.
                for j in [i - 1, i + 1, i - cols, i + cols] {
                    if f.stretch[j] == u32::MAX {
                        f.stretch[j] = mark;
                        todo.push(j);
                    }
                }
            }
        }
        f
    }

    /// Every square whose middle is less than `reach` from a shape.
    fn squares(&mut self, shape: Shape, reach: f64, mut f: impl FnMut(&mut u32)) {
        let b = shape.bounds();
        let low = |v: f64| ((v - reach) / FILL_STEP).ceil().max(0.0) as usize;
        let high = |v: f64, most: usize| (((v + reach) / FILL_STEP).floor() + 1.0).clamp(0.0, most as f64) as usize;
        for y in low(b[1])..high(b[3], self.rows) {
            for x in low(b[0])..high(b[2], self.cols) {
                if shape.away((x as f64 * FILL_STEP, y as f64 * FILL_STEP)) < reach {
                    f(&mut self.stretch[y * self.cols + x]);
                }
            }
        }
    }

    fn at(&self, p: P) -> u32 {
        let (x, y) = ((p.0 / FILL_STEP).round() as usize, (p.1 / FILL_STEP).round() as usize);
        if x < self.cols && y < self.rows { self.stretch[y * self.cols + x] } else { 0 }
    }

    /// Joins every piece of the fill's net to the stretches it lies in. Gives the group of the first
    /// stretch; the others follow it.
    fn join(&mut self, pieces: &[Piece], net: i32, groups: &mut Groups) -> usize {
        let first = groups.0.len();
        for _ in 0..self.count {
            groups.add();
        }
        for (i, p) in pieces.iter().enumerate().filter(|(_, p)| p.net == net && p.layers & BACK != 0) {
            self.squares(p.shape, 0.0, |s| {
                if *s > 0 {
                    groups.join(i, first + *s as usize - 1);
                }
            });
        }
        first
    }
}

// ---- checking a design

#[derive(Clone, Debug, PartialEq)]
pub struct Fault {
    /// "short", "close", "edge" or "outside".
    pub what: &'static str,
    pub at: (f64, f64),
    /// The nets it is about, the same one twice for the edge.
    pub nets: [i32; 2],
}

#[derive(Clone, Debug, Default)]
pub struct Report {
    /// Pads that belong together and aren't joined yet, the shortest way to join them all.
    pub open: Vec<[usize; 2]>,
    pub faults: Vec<Fault>,
}

/// Groups of pieces that are joined, going by the design: only what has the same net counts.
fn groups_of(l: &Layout, pieces: &[Piece]) -> (Groups, Option<(Fill, usize)>) {
    let mut groups = Groups::new(pieces.len());
    neighbours(pieces, 1e-9, |i, j, _, _| {
        if pieces[i].net == pieces[j].net && pieces[i].net >= 0 {
            groups.join(i, j);
        }
    });
    let fill = l.fill.map(|net| {
        let mut f = Fill::new(l.w, l.h, pieces, net);
        let first = f.join(pieces, net, &mut groups);
        (f, first)
    });
    (groups, fill)
}

/// The shortest set of new connections that would join all pads of each net.
fn open_ends(l: &Layout, groups: &mut Groups) -> Vec<[usize; 2]> {
    let mut nets: BTreeMap<i32, Vec<usize>> = BTreeMap::new();
    for (i, p) in l.pads.iter().enumerate().filter(|(_, p)| p.net >= 0) {
        nets.entry(p.net).or_default().push(i);
    }
    let mut out = Vec::new();
    for pads in nets.values() {
        let mut ways = Vec::new();
        for (n, &i) in pads.iter().enumerate() {
            for &j in &pads[n + 1..] {
                if groups.of(i) != groups.of(j) {
                    ways.push((dist((l.pads[i].x, l.pads[i].y), (l.pads[j].x, l.pads[j].y)), i, j));
                }
            }
        }
        ways.sort_by(|a, b| a.0.total_cmp(&b.0));
        for (_, i, j) in ways {
            if groups.of(i) != groups.of(j) {
                groups.join(i, j);
                out.push([i, j]);
            }
        }
    }
    out
}

/// What is still to do on a board, and what breaks the rules.
pub fn check(l: &Layout) -> Report {
    let pieces = l.pieces();
    let mut faults: Vec<Fault> = Vec::new();
    let mut add = |what, at: P, a: i32, b: i32| {
        let nets = [a.min(b), a.max(b)];
        // One word for one place is enough.
        if !faults.iter().any(|f| f.what == what && f.nets == nets && dist(f.at, at) < 3.0) {
            faults.push(Fault { what, at, nets });
        }
    };
    neighbours(&pieces, CLEAR - 1e-6, |i, j, gap, at| {
        let (a, b) = (pieces[i], pieces[j]);
        if a.net != b.net || a.net < 0 {
            add(if gap <= 0.0 { "short" } else { "close" }, at, a.net, b.net);
        }
    });
    for p in &pieces {
        let b = p.shape.bounds();
        let (x, y) = (b[0].min(l.w - b[2]), b[1].min(l.h - b[3]));
        if x.min(y) < EDGE - 1e-6 {
            let at = match p.shape {
                Shape::Line { a, b, .. } => {
                    if a.0.min(a.1).min(l.w - a.0).min(l.h - a.1) < b.0.min(b.1).min(l.w - b.0).min(l.h - b.1) { a } else { b }
                }
                Shape::Rect { c, .. } => c,
            };
            let out = at.0 < 0.0 || at.1 < 0.0 || at.0 > l.w || at.1 > l.h;
            add(if out { "outside" } else { "edge" }, at, p.net, p.net);
        }
    }
    let (mut groups, _) = groups_of(l, &pieces);
    Report { open: open_ends(l, &mut groups), faults }
}

// ---- the board as it comes out of the factory

/// The part of a line that lies on the board.
fn cut(l: &Layout, a: P, b: P) -> Option<(P, P)> {
    let d = (b.0 - a.0, b.1 - a.1);
    let (mut from, mut to) = (0.0f64, 1.0f64);
    for (d, p, most) in [(d.0, a.0, l.w), (d.1, a.1, l.h)] {
        if d.abs() < 1e-12 {
            if p < 0.0 || p > most {
                return None;
            }
            continue;
        }
        let (s, t) = (-p / d, (most - p) / d);
        from = from.max(s.min(t));
        to = to.min(s.max(t));
    }
    let on = |t: f64| (a.0 + d.0 * t, a.1 + d.1 * t);
    (from <= to).then(|| (on(from), on(to)))
}

/// What is really joined on the finished board: a number for the copper that each pad, track and via
/// is part of, whatever its net should have been, and -1 for what was cut off with the edge.
pub fn made(l: &Layout) -> Vec<i32> {
    let on = |x: f64, y: f64| x >= 0.0 && y >= 0.0 && x <= l.w && y <= l.h;
    let mut pieces = l.pieces();
    let mut there: Vec<bool> = l.pads.iter().map(|p| on(p.x, p.y)).collect();
    for (i, t) in l.tracks.iter().enumerate() {
        let left = cut(l, (t.x1, t.y1), (t.x2, t.y2));
        there.push(left.is_some());
        if let Some((a, b)) = left {
            pieces[l.pads.len() + i].shape = Shape::Line { a, b, r: t.w / 2.0 };
        }
    }
    there.extend(l.vias.iter().map(|v| on(v.x, v.y)));
    let mut groups = Groups::new(pieces.len());
    neighbours(&pieces, BRIDGE, |i, j, _, _| {
        if there[i] && there[j] {
            groups.join(i, j);
        }
    });
    if let Some(net) = l.fill {
        let kept: Vec<Piece> = pieces.iter().zip(&there).map(|(p, on)| Piece { layers: if *on { p.layers } else { 0 }, ..*p }).collect();
        Fill::new(l.w, l.h, &kept, net).join(&kept, net, &mut groups);
    }
    let mut names = BTreeMap::new();
    (0..pieces.len())
        .map(|i| {
            if !there[i] {
                return -1;
            }
            let n = names.len() as i32;
            *names.entry(groups.of(i)).or_insert(n)
        })
        .collect()
}

// ---- the router

/// One connection the router has made, which it may take up again to let another one through.
#[derive(Clone, Default)]
struct Way {
    net: i32,
    tracks: Vec<Track>,
    vias: Vec<Via>,
}

impl Way {
    fn pieces(&self) -> impl Iterator<Item = Piece> + '_ {
        self.tracks.iter().map(Track::piece).chain(self.vias.iter().map(Via::piece))
    }
}

#[derive(Clone, Debug, Default)]
pub struct Routed {
    /// What is new.
    pub tracks: Vec<Track>,
    pub vias: Vec<Via>,
    /// How many connections it found no way for.
    pub left: usize,
}

const FREE: u8 = 0;
/// Another way of the router's is here: it can be moved, at a price.
const TAKEN: u8 = 1;
const SHUT: u8 = 2;

struct Router<'a> {
    l: &'a Layout,
    cols: usize,
    rows: usize,
    ways: Vec<Way>,
    /// How often each place was fought over.
    heat: Vec<u32>,
}

/// Finds a way for every connection that is still open. Tracks that are already there stay as they
/// are. `width` says how wide each net's tracks should be, 0.3 mm where it says nothing.
pub fn route(l: &Layout, width: &BTreeMap<i32, f64>) -> Routed {
    let (cols, rows) = ((l.w / GRID) as usize + 1, (l.h / GRID) as usize + 1);
    let mut r = Router { l, cols, rows, ways: Vec::new(), heat: vec![0; cols * rows * 2] };
    // Short connections have the fewest ways to go, so they come first, and the fill's net last.
    let mut length: BTreeMap<i32, f64> = BTreeMap::new();
    for [i, j] in check(l).open {
        let (a, b) = (&l.pads[i], &l.pads[j]);
        *length.entry(a.net).or_default() += dist((a.x, a.y), (b.x, b.y));
    }
    // The fill may join all of its pads now, and a new track can still cut one of them off.
    if let Some(net) = l.fill {
        length.entry(net).or_default();
    }
    let mut nets: Vec<i32> = length.keys().copied().collect();
    nets.sort_by(|a, b| (l.fill == Some(*a)).cmp(&(l.fill == Some(*b))).then(length[a].total_cmp(&length[b])));
    let mut fights = 60 + nets.len() * 12;
    // New tracks on the back can cut the fill in two, so look again until nothing is left to do.
    for _ in 0..5 {
        let mut queue: VecDeque<i32> = nets.iter().copied().collect();
        let mut stuck = Vec::new();
        let mut busy = false;
        while let Some(net) = queue.pop_front() {
            let want = width.get(&net).copied().unwrap_or(0.3);
            let mut found = r.search(net, want, fights > 0);
            if matches!(found, Search::NoWay) && want > 0.3 {
                found = r.search(net, 0.3, fights > 0);
            }
            match found {
                Search::Done => {}
                Search::NoWay => stuck.push(net),
                Search::Way(w) => {
                    busy = true;
                    let pushed = r.push_aside(&w);
                    fights = fights.saturating_sub(pushed.len());
                    r.ways.push(w);
                    queue.push_front(net);
                    queue.extend(pushed);
                }
            }
        }
        if !busy {
            break;
        }
    }
    let mut all = l.clone();
    for w in &r.ways {
        all.tracks.extend(w.tracks.iter().cloned());
        all.vias.extend(w.vias.iter().cloned());
    }
    Routed {
        left: check(&all).open.len(),
        tracks: all.tracks.split_off(l.tracks.len()),
        vias: all.vias.split_off(l.vias.len()),
    }
}

enum Search {
    /// Everything on this net is joined.
    Done,
    NoWay,
    Way(Way),
}

impl Router<'_> {
    fn place(&self, node: usize) -> P {
        let i = node % (self.cols * self.rows);
        ((i % self.cols) as f64 * GRID, (i / self.cols) as f64 * GRID)
    }

    /// Calls `f` with every grid point less than `reach` from a shape, and its distance.
    fn around(&self, shape: &Shape, reach: f64, mut f: impl FnMut(usize, f64)) {
        let b = shape.bounds();
        let low = |v: f64| ((v - reach) / GRID).ceil().max(0.0) as usize;
        let high = |v: f64, most: usize| (((v + reach) / GRID).floor() + 1.0).clamp(0.0, most as f64) as usize;
        for y in low(b[1])..high(b[3], self.rows) {
            for x in low(b[0])..high(b[2], self.cols) {
                let d = shape.away((x as f64 * GRID, y as f64 * GRID));
                if d < reach {
                    f(y * self.cols + x, d);
                }
            }
        }
    }

    /// Takes up the ways that a new one runs over. Gives their nets.
    fn push_aside(&mut self, new: &Way) -> Vec<i32> {
        let mine: Vec<Piece> = new.pieces().collect();
        let (gone, kept): (Vec<Way>, Vec<Way>) = std::mem::take(&mut self.ways).into_iter().partition(|w| {
            w.net != new.net
                && w.pieces().any(|p| {
                    mine.iter().any(|m| m.layers & p.layers != 0 && m.shape.gap(&p.shape).0 < CLEAR - 1e-6)
                })
        });
        self.ways = kept;
        let half = self.cols * self.rows;
        for p in gone.iter().flat_map(|w| w.pieces()) {
            for m in mine.iter().filter(|m| m.layers & p.layers != 0) {
                let mut hot = Vec::new();
                self.around(&m.shape, 0.4, |i, _| hot.push(i));
                hot.retain(|&i| p.shape.away(self.place(i)) < 0.6);
                for i in hot {
                    for side in 0..2 {
                        if p.layers >> side & 1 == 1 {
                            self.heat[side * half + i] += 1;
                        }
                    }
                }
            }
        }
        gone.into_iter().map(|w| w.net).collect()
    }

    /// Joins two groups of a net's pads by the cheapest way. With `push`, ways of other nets may be
    /// crossed, which are then in the wrong place.
    fn search(&self, net: i32, wide: f64, push: bool) -> Search {
        const EPS: f64 = 1e-6;
        let half = self.cols * self.rows;
        let mut l = self.l.clone();
        for w in &self.ways {
            l.tracks.extend(w.tracks.iter().cloned());
            l.vias.extend(w.vias.iter().cloned());
        }
        let pieces = l.pieces();
        // The router's own come after the player's, in both lists.
        let (pads, own) = (l.pads.len(), l.pads.len() + l.tracks.len());
        let movable = |i: usize| {
            i >= pads && i < own && i - pads >= self.l.tracks.len() || i >= own && i - own >= self.l.vias.len()
        };
        let (mut groups, fill) = groups_of(&l, &pieces);
        let mut ends = open_ends(&l, &mut Groups(groups.0.clone()));
        ends.retain(|e| l.pads[e[0]].net == net);
        let Some(&[a, b]) = ends.first() else { return Search::Done };
        // Start from the side that isn't the fill: that one is everywhere.
        let floods = |g: usize, groups: &mut Groups| {
            fill.as_ref().is_some_and(|(f, first)| (0..f.count).any(|s| groups.of(first + s) == g))
        };
        let from = if floods(groups.of(a), &mut groups) { groups.of(b) } else { groups.of(a) };

        let mut shut = vec![FREE; half * 2];
        let mut no_via = vec![FREE; half];
        let rim = |i: usize, r: f64| {
            let p = self.place(i);
            p.0.min(p.1).min(l.w - p.0).min(l.h - p.1) < EDGE + r - EPS
        };
        for i in 0..half {
            if rim(i, wide / 2.0) {
                shut[i] = SHUT;
                shut[half + i] = SHUT;
            }
            if rim(i, VIA / 2.0) {
                no_via[i] = SHUT;
            }
        }
        // Between two places a way can come closer to a corner than at either of them. Where that may
        // be, the step itself is measured against what is closest.
        let beside = (wide / 2.0 + CLEAR).hypot(GRID * std::f64::consts::FRAC_1_SQRT_2);
        let mut near = vec![(f64::MAX, 0usize); half * 2];
        for (n, p) in pieces.iter().enumerate() {
            if p.net == net {
                if p.pad {
                    self.around(&p.shape, VIA / 2.0 + 0.1, |i, _| no_via[i] = SHUT);
                }
                continue;
            }
            let how = if push && movable(n) { TAKEN } else { SHUT };
            self.around(&p.shape, (wide.max(VIA) / 2.0 + CLEAR).max(beside), |i, d| {
                if how == SHUT && d < beside {
                    for side in 0..2 {
                        if p.layers >> side & 1 == 1 && d < near[side * half + i].0 {
                            near[side * half + i] = (d, n);
                        }
                    }
                }
                if d < VIA / 2.0 + CLEAR - EPS {
                    no_via[i] = no_via[i].max(how);
                }
                if d < wide / 2.0 + CLEAR - EPS {
                    for side in 0..2 {
                        if p.layers >> side & 1 == 1 {
                            shut[side * half + i] = shut[side * half + i].max(how);
                        }
                    }
                }
            });
        }

        // Where it may begin and end: 1 and 2. Pads are met in their middle.
        let mut goal = vec![0u8; half * 2];
        let mut pad_at: BTreeMap<usize, usize> = BTreeMap::new();
        for (n, p) in pieces.iter().enumerate().filter(|(_, p)| p.net == net) {
            let mark = if groups.of(n) == from { 1 } else { 2 };
            let core = match p.shape {
                Shape::Line { a, b, .. } => Shape::Line { a, b, r: 0.0 },
                Shape::Rect { c, .. } => Shape::Line { a: c, b: c, r: 0.0 },
            };
            self.around(&core, GRID * 0.75, |i, _| {
                for side in 0..2 {
                    if p.layers >> side & 1 == 1 {
                        goal[side * half + i] = mark;
                        if n < pads {
                            pad_at.insert(side * half + i, n);
                        }
                    }
                }
            });
        }
        if let Some((f, first)) = fill.as_ref().filter(|_| l.fill == Some(net)) {
            for i in 0..half {
                let s = f.at(self.place(i));
                if s > 0 && goal[half + i] == 0 && groups.of(first + s as usize - 1) != from {
                    // Only stretches that lead to a pad are worth reaching.
                    let g = groups.of(first + s as usize - 1);
                    if (0..pads).any(|p| l.pads[p].net == net && groups.of(p) == g) {
                        goal[half + i] = 2;
                    }
                }
            }
        }

        // Dijkstra, with costs in thousandths of a millimetre.
        const STEPS: [(i32, i32); 8] = [(1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0), (-1, -1), (0, -1), (1, -1)];
        const NOWHERE: u32 = u32::MAX;
        let mut cost = vec![u32::MAX; half * 2];
        let mut came = vec![(NOWHERE, 8u8); half * 2];
        let mut heap = BinaryHeap::new();
        for i in 0..half * 2 {
            if goal[i] == 1 && shut[i] != SHUT {
                cost[i] = 0;
                heap.push(Reverse((0u32, i as u32)));
            }
        }
        let back = if l.fill.is_some() { 1.6 } else { 1.0 };  // leave the fill whole
        let mut end = None;
        while let Some(Reverse((c, i))) = heap.pop() {
            let i = i as usize;
            if c > cost[i] {
                continue;
            }
            if goal[i] == 2 {
                end = Some(i);
                break;
            }
            let (side, at) = (i / half, i % half);
            let (x, y) = ((at % self.cols) as i32, (at / self.cols) as i32);
            let dir = came[i].1;
            let fight = |i: usize| if shut[i] == TAKEN { 2500 + 1500 * self.heat[i].min(40) } else { 0 };
            for (d, (dx, dy)) in STEPS.iter().enumerate() {
                let (nx, ny) = (x + dx, y + dy);
                if nx < 0 || ny < 0 || nx >= self.cols as i32 || ny >= self.rows as i32 {
                    continue;
                }
                let bend = if dir < 8 { (d as i32 - dir as i32).rem_euclid(8).min((dir as i32 - d as i32).rem_euclid(8)) } else { 0 };
                let j = side * half + ny as usize * self.cols + nx as usize;
                if bend > 2 || shut[j] == SHUT {
                    continue;
                }
                let step = Shape::Line { a: self.place(i), b: self.place(j), r: wide / 2.0 };
                if [near[i], near[j]].iter().any(|(d, n)| *d < beside && step.gap(&pieces[*n].shape).0 < CLEAR - EPS) {
                    continue;
                }
                let len = if d % 2 == 0 { GRID } else { GRID * std::f64::consts::SQRT_2 };
                let step = (len * 1000.0 * if side == 1 { back } else { 1.0 }) as u32;
                let n = c + step + [0, 60, 500][bend as usize] + fight(j);
                if n < cost[j] {
                    cost[j] = n;
                    came[j] = (i as u32, d as u8);
                    heap.push(Reverse((n, j as u32)));
                }
            }
            let j = (1 - side) * half + at;
            if no_via[at] != SHUT && shut[j] != SHUT {
                let n = c + 5000 + fight(j) + if no_via[at] == TAKEN { 5000 } else { 0 };
                if n < cost[j] {
                    cost[j] = n;
                    came[j] = (i as u32, 8);
                    heap.push(Reverse((n, j as u32)));
                }
            }
        }
        let Some(end) = end else { return Search::NoWay };

        let mut nodes = vec![end];
        while came[*nodes.last().unwrap()].0 != NOWHERE {
            nodes.push(came[*nodes.last().unwrap()].0 as usize);
        }
        let mut way = Way { net, ..Default::default() };
        let mut line = |side: usize, a: P, b: P| {
            if dist(a, b) < 1e-6 {
                return;
            }
            // Straight on, and the last piece just gets longer.
            if let Some(t) = way.tracks.last_mut().filter(|t| t.layer as usize == side && dist((t.x2, t.y2), a) < 1e-6) {
                let (u, v) = ((t.x2 - t.x1, t.y2 - t.y1), (b.0 - a.0, b.1 - a.1));
                if (u.0 * v.1 - u.1 * v.0).abs() < 1e-6 && u.0 * v.0 + u.1 * v.1 > 0.0 {
                    (t.x2, t.y2) = b;
                    return;
                }
            }
            way.tracks.push(Track { net, layer: side as u8, x1: a.0, y1: a.1, x2: b.0, y2: b.1, w: wide });
        };
        let middle_of = |i: &usize| pad_at.get(i).map(|&n| (l.pads[n].x, l.pads[n].y));
        if let Some(c) = middle_of(&nodes[0]) {
            line(nodes[0] / half, c, self.place(nodes[0]));
        }
        let mut holes = Vec::new();
        for s in nodes.windows(2) {
            if s[0] / half == s[1] / half {
                line(s[0] / half, self.place(s[0]), self.place(s[1]));
            } else {
                holes.push(self.place(s[0]));
            }
        }
        let last = nodes[nodes.len() - 1];
        if let Some(c) = middle_of(&last) {
            line(last / half, self.place(last), c);
        }
        way.vias = holes.into_iter().map(|(x, y)| Via { net, x, y }).collect();
        Search::Way(way)
    }
}
