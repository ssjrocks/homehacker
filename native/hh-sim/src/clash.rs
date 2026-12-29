//! Craft that hit one another. Those that are close move through each millisecond together: every push
//! between two of them is worked out once, with the weight of both, and goes to the one as much as to the
//! other. So nothing is won or lost, whichever is heavier or faster. A part of craft.rs.

use super::*;

/// Friction between two pieces, of tubes and plates of any kind.
const RUB: f64 = 0.35;
/// How much of its speed something hard keeps when a blade throws it back.
const SPRINGY: f64 = 0.25;
/// Metres that a blade goes at most between two looks at what it meets.
const LOOK: f64 = 0.003;
/// A blade whose tip goes further than this in a millisecond hits things. A slower one pushes them.
const FAST: f64 = 0.003;
/// A share of a wheel's box that lies within its round shape.
const ROUND: f64 = 0.85;

/// A box somewhere in the world.
#[derive(Clone, Copy, Debug)]
pub struct Block {
    pub at: V3,
    pub axes: [V3; 3],
    pub half: V3,
}

impl Block {
    /// How far it reaches from its middle, along a unit vector.
    fn reach(&self, n: V3) -> f64 {
        (0..3).map(|i| dot(self.axes[i], n).abs() * self.half[i]).sum()
    }

    /// The point of it that is nearest to `p`.
    fn closest(&self, p: V3) -> V3 {
        let d = sub(p, self.at);
        (0..3).fold(self.at, |s, i| add(s, mul(self.axes[i], dot(d, self.axes[i]).clamp(-self.half[i], self.half[i]))))
    }

    /// The way out of it that is nearest to a point, and how far outside the point is.
    fn nearest(&self, p: V3) -> (V3, f64) {
        let d = sub(p, self.closest(p));
        let gap = len(d);
        if gap > 1e-9 {
            return (mul(d, 1.0 / gap), gap);
        }
        let d = sub(p, self.at);
        let l = self.axes.map(|a| dot(d, a));
        let i = (0..3).max_by(|&a, &b| (l[a].abs() - self.half[a]).total_cmp(&(l[b].abs() - self.half[b]))).unwrap();
        (mul(self.axes[i], if l[i] < 0.0 { -1.0 } else { 1.0 }), l[i].abs() - self.half[i])
    }

    /// Its corners that reach furthest along `n`: one, two of an edge, or the four round a face, with the
    /// way that this face looks.
    fn front(&self, n: V3) -> (Vec<V3>, V3) {
        let c = self.axes.map(|a| dot(a, n));
        let flat: Vec<usize> = (0..3).filter(|&i| c[i].abs() < 0.08).collect();
        let on = (0..3).filter(|i| !flat.contains(i)).fold(self.at, |s, i| add(s, mul(self.axes[i], self.half[i] * c[i].signum())));
        let side = |i: usize, s: f64| mul(self.axes[flat[i]], s * self.half[flat[i]]);
        match flat.len() {
            0 => (vec![on], n),
            1 => (vec![add(on, side(0, 1.0)), sub(on, side(0, 1.0))], n),
            _ => {
                let k = 3 - flat[0] - flat[1];
                let round = [(1.0, 1.0), (1.0, -1.0), (-1.0, -1.0), (-1.0, 1.0)];
                (round.iter().map(|(a, b)| add(add(on, side(0, *a)), side(1, *b))).collect(), mul(self.axes[k], c[k].signum()))
            }
        }
    }

    /// What is left of a line or a surface over the face that looks along `face`.
    fn clip(&self, mut points: Vec<V3>, face: V3) -> Vec<V3> {
        for i in (0..3).filter(|&i| dot(self.axes[i], face).abs() < 0.5) {
            for s in [1.0, -1.0] {
                let out = |p: V3| dot(sub(p, self.at), self.axes[i]) * s - self.half[i];
                let mut kept = Vec::with_capacity(points.len() + 1);
                let n = points.len();
                for k in 0..if n == 2 { 1 } else { n } {
                    let (p, q) = (points[k], points[(k + 1) % n]);
                    let (a, b) = (out(p), out(q));
                    if a <= 0.0 {
                        kept.push(p);
                    }
                    if (a < 0.0 && b > 0.0) || (a > 0.0 && b < 0.0) {
                        kept.push(add(p, mul(sub(q, p), a / (a - b))));
                    }
                    if n == 2 && b <= 0.0 {
                        kept.push(q);
                    }
                }
                points = kept;
                if points.is_empty() {
                    return points;
                }
            }
        }
        points
    }
}

/// The way from `b` to `a` along which two blocks touch, and the gap between them, less than nothing when
/// they are in each other. None when they don't get there within `dt` seconds, moving past each other
/// with the speed `v` of `a` as seen from `b`. `last` is the way they touched before.
fn meets(a: &Block, b: &Block, v: V3, dt: f64, last: Option<V3>) -> Option<(V3, f64)> {
    let d = sub(a.at, b.at);
    // The way that they come together on last is the one they hit on.
    let mut first: Option<(f64, V3, f64)> = None;
    let mut inside: Option<(f64, V3, f64)> = None;
    let mut look = |l: V3, less: f64| -> bool {
        let dist = dot(d, l);
        let l = if dist < 0.0 { mul(l, -1.0) } else { l };
        let gap = dist.abs() - a.reach(l) - b.reach(l);
        let closing = -dot(v, l);
        if gap > 0.0 {
            if gap > 2e-4 && closing * dt <= gap {
                return false;
            }
            let t = gap / closing.max(1e-6);
            if first.is_none_or(|f| t > f.0) {
                first = Some((t, l, gap));
            }
        } else if first.is_none() {
            let was = if last.is_some_and(|n| dot(n, l) > 0.95) { 0.002 } else { 0.0 };
            let score = gap + closing.max(0.0) * dt * 1.2 + was - less;
            if inside.is_none_or(|f| score > f.0) {
                inside = Some((score, l, gap));
            }
        }
        true
    };
    for l in a.axes.iter().chain(&b.axes) {
        if !look(*l, 0.0) {
            return None;
        }
    }
    for x in a.axes {
        for y in b.axes {
            let l = cross(x, y);
            let k = len(l);
            if k > 0.05 && !look(mul(l, 1.0 / k), 0.0003) {
                return None;
            }
        }
    }
    first.or(inside).map(|f| (f.1, f.2))
}

/// The places where two blocks touch that are `gap` apart along `n`, each with its own gap.
fn places(a: &Block, b: &Block, n: V3, gap: f64) -> Vec<(V3, f64)> {
    let ((pa, fa), (pb, fb)) = (a.front(mul(n, -1.0)), b.front(n));
    let low = dot(a.at, n) - a.reach(n);
    let high = dot(b.at, n) + b.reach(n);
    // How much further apart than at their nearest they are there.
    let above = |p: V3, q: V3| (mul(add(p, q), 0.5), gap + (dot(p, n) - low).max(0.0) + (high - dot(q, n)).max(0.0));
    let onto = |p: V3, on: V3, face: V3| add(p, mul(n, dot(sub(on, p), face) / dot(n, face)));
    let mut out: Vec<(V3, f64)> = match (pa.len(), pb.len()) {
        (1, 4) => vec![above(pa[0], onto(pa[0], pb[0], fb))],
        (4, 1) => vec![above(onto(pb[0], pa[0], fa), pb[0])],
        (1, _) => vec![(pa[0], gap)],
        (_, 1) => vec![(pb[0], gap)],
        (2, 2) => {
            let (u, w) = (sub(pa[1], pa[0]), sub(pb[1], pb[0]));
            let k = dot(cross(u, w), n);
            let to = sub(pb[0], pa[0]);
            if k.abs() > 0.1 * len(u) * len(w) {
                let s = (dot(cross(to, w), n) / k).clamp(0.0, 1.0);
                let t = (dot(cross(to, u), n) / k).clamp(0.0, 1.0);
                vec![above(add(pa[0], mul(u, s)), add(pb[0], mul(w, t)))]
            } else {
                // Side by side: from where both have begun to where one of them ends.
                let l = dot(u, u);
                let at = |p: V3| dot(sub(p, pa[0]), u) / l;
                let (x, y) = (at(pb[0]), at(pb[1]));
                let (lo, hi) = (x.min(y).max(0.0), x.max(y).min(1.0));
                let ends = if lo < hi { vec![lo, hi] } else { vec![((lo + hi) / 2.0).clamp(0.0, 1.0)] };
                let along = |s: f64| if (y - x).abs() > 1e-9 { add(pb[0], mul(w, ((s - x) / (y - x)).clamp(0.0, 1.0))) } else { pb[0] };
                ends.into_iter().map(|s| above(add(pa[0], mul(u, s)), along(s))).collect()
            }
        }
        (_, 4) => b.clip(pa, fb).into_iter().map(|p| above(p, onto(p, pb[0], fb))).collect(),
        _ => a.clip(pb, fa).into_iter().map(|q| above(onto(q, pa[0], fa), q)).collect(),
    };
    if out.is_empty() {
        let p = b.closest(a.closest(b.at));
        out.push((p, gap));
    }
    if out.len() > 4 {
        // Four that lie far apart hold it just as well.
        let u = across(n);
        let w = cross(n, u);
        let mut four: Vec<(V3, f64)> = Vec::new();
        for way in [add(u, w), sub(u, w), mul(add(u, w), -1.0), sub(w, u)] {
            let p = *out.iter().max_by(|p, q| dot(p.0, way).total_cmp(&dot(q.0, way))).unwrap();
            if !four.iter().any(|q| len(sub(q.0, p.0)) < 1e-6) {
                four.push(p);
            }
        }
        out = four;
    }
    out
}

// ---- what a craft has for others to touch

/// What turns by itself on a craft and can push or be pushed: a motor's shaft, or an arm on a servo.
#[derive(Clone, Copy, Debug, PartialEq)]
pub(super) enum Lever {
    Shaft(usize),
    Arm(usize),
}

/// A block of a craft with what it is.
#[derive(Clone, Copy)]
struct Body {
    block: Block,
    big: f64,
    pub(super) piece: usize,
    arm: Option<usize>,
    /// Which blade it is a part of, and which wheel.
    blade: Option<usize>,
    wheel: Option<usize>,
}

impl Body {
    /// The shaft that it turns on, and where.
    fn shaft(&self, c: &Craft) -> Option<(usize, V3)> {
        self.blade.map(|k| (c.def.blades[k].shaft, c.def.blades[k].at)).or(self.wheel.map(|k| (c.def.wheels[k].shaft, c.def.wheels[k].at)))
    }
}

/// One of the two that touch at a place, or the world, which doesn't move.
#[derive(Clone, Copy)]
pub(super) struct Side {
    pub(super) craft: usize,
    pub(super) piece: usize,
    pub(super) lever: Option<Lever>,
    pub(super) hub: V3,
    pub(super) axis: V3,
    turns: [V3; 3],
    spins: [f64; 3],
    drift: V3,
}

/// A place where two craft touch.
struct Hit {
    key: (u64, u64, usize, usize),
    a: Side,
    b: Side,
    /// From the second to the first, and two ways across.
    dirs: [V3; 3],
    masses: [f64; 3],
    at: V3,
    gap: f64,
    /// Swings a second of a tyre that gives way there.
    soft: Option<f64>,
    grip: f64,
    give: Option<(f64, f64)>,
    push: [f64; 3],
}

/// What is remembered from one millisecond to the next.
#[derive(Default)]
pub struct Memory {
    kept: HashMap<(u64, u64, usize, usize), Vec<(V3, V3, [f64; 3])>>,
}

impl Memory {
    /// Takes over what another one remembers.
    pub fn join(&mut self, other: &mut Memory) {
        self.kept.extend(other.kept.drain());
    }
}

impl Craft {
    /// Metres from its middle within which all of it lies.
    pub fn reach(&self) -> f64 {
        self.size
    }

    /// Whether the two could touch in the next milliseconds.
    pub fn near(&self, other: &Craft) -> bool {
        len(sub(self.at, other.at)) < self.size + other.size + 0.02 + len(sub(self.vel, other.vel)) * DT * 2.0
    }

    pub(super) fn lever_speed(&self, l: Lever) -> f64 {
        match l {
            Lever::Shaft(i) => self.shafts[i].speed,
            Lever::Arm(i) => self.arms[i].speed,
        }
    }

    pub(super) fn lever_inertia(&self, l: Lever) -> f64 {
        match l {
            Lever::Shaft(i) => self.shafts[i].inertia,
            Lever::Arm(i) => self.def.arms[i].inertia,
        }
    }

    pub(super) fn turn_lever(&mut self, l: Lever, push: f64) {
        let by = push / self.lever_inertia(l);
        match l {
            Lever::Shaft(i) => self.shafts[i].speed += by,
            Lever::Arm(i) => self.arms[i].speed += by,
        }
    }

    pub(super) fn world(&self, p: V3) -> V3 {
        add(self.at, self.turn.rotate(sub(p, self.middle)))
    }

    fn block(&self, at: V3, turn: [f64; 4], half: V3, arm: Option<usize>) -> Block {
        let axes = [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]];
        Block { at: self.world(self.moved(arm, at)), axes: axes.map(|e| self.turn.rotate(self.pointed(arm, Quat(turn).rotate(e)))), half }
    }

    /// Everything of it that lies within `far` of a point.
    fn bodies(&self, near: V3, far: f64) -> Vec<Body> {
        let mut out = Vec::new();
        for (i, p) in self.def.pieces.iter().enumerate().filter(|(_, p)| p.solid) {
            if len(sub(self.world(self.moved(p.arm, p.at)), near)) >= len(p.size) / 2.0 + far {
                continue;
            }
            let whole = [(p.at, p.size)];
            for &(at, size) in if p.blocks.is_empty() { &whole[..] } else { &p.blocks[..] } {
                let big = len(size) / 2.0;
                if len(sub(self.world(self.moved(p.arm, at)), near)) < big + far {
                    out.push(Body { block: self.block(at, p.turn, mul(size, 0.5), p.arm), big, piece: i, arm: p.arm, blade: None, wheel: None });
                }
            }
        }
        for (k, w) in self.def.wheels.iter().enumerate() {
            let sd = &self.def.shafts[w.shaft];
            if len(sub(self.world(self.moved(sd.arm, w.at)), near)) < w.r + w.w + far {
                let axis = self.turn.rotate(self.pointed(sd.arm, sd.axis));
                let u = across(axis);
                let half = [w.w, w.r * ROUND, w.r * ROUND];
                let block = Block { at: self.world(self.moved(sd.arm, w.at)), axes: [axis, u, cross(axis, u)], half };
                out.push(Body { block, big: len(half), piece: w.piece, arm: sd.arm, blade: None, wheel: Some(k) });
            }
        }
        for (k, b) in self.def.blades.iter().enumerate() {
            let hub = self.world(self.moved(self.def.shafts[b.shaft].arm, b.at));
            if len(sub(hub, near)) < b.r + far {
                for block in self.blade(k, self.shafts[b.shaft].angle) {
                    out.push(Body { block, big: len(block.half), piece: b.piece, arm: self.def.shafts[b.shaft].arm, blade: Some(k), wheel: None });
                }
            }
        }
        out
    }

    /// The boxes of a blade when its shaft has turned by `angle`.
    pub(super) fn blade(&self, k: usize, angle: f64) -> Vec<Block> {
        let b = &self.def.blades[k];
        let sd = &self.def.shafts[b.shaft];
        let axis = self.pointed(sd.arm, sd.axis);
        let hub = self.moved(sd.arm, b.at);
        b.boxes.iter().map(|x| {
            let on = |v: V3| self.turn.rotate(swing(self.pointed(sd.arm, v), axis, angle));
            let axes = [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]].map(|e| on(Quat(x.turn).rotate(e)));
            Block { at: add(self.world(hub), on(x.at)), axes, half: mul(x.size, 0.5) }
        }).collect()
    }

    /// Whether a blade goes so fast that it hits instead of pushing.
    pub(super) fn whirls(&self, k: usize) -> bool {
        let b = &self.def.blades[k];
        (self.shafts[b.shaft].speed - dot(self.shaft_axis(b.shaft), self.spin)).abs() * b.r * DT > FAST
    }

    pub(super) fn shaft_axis(&self, s: usize) -> V3 {
        let d = &self.def.shafts[s];
        self.turn.rotate(self.pointed(d.arm, d.axis))
    }

    /// The shaft or arm that a part of it sits on, a point of its axis, and the axis.
    pub(super) fn on_lever(&self, arm: Option<usize>, shaft: Option<(usize, V3)>) -> Option<(Lever, V3, V3)> {
        if let Some((s, at)) = shaft {
            return Some((Lever::Shaft(s), self.world(self.moved(self.def.shafts[s].arm, at)), self.shaft_axis(s)));
        }
        let i = arm.filter(|&i| self.def.arms[i].strength.is_some())?;
        let d = &self.def.arms[i];
        Some((Lever::Arm(i), self.world(self.moved(d.arm, d.pivot)), self.turn.rotate(self.pointed(d.arm, d.axis))))
    }

    /// What it is like to push this craft at a point, along three ways.
    pub(super) fn side(&self, craft: usize, piece: usize, at: V3, dirs: &[V3; 3], arm: Option<usize>, shaft: Option<(usize, V3)>) -> Side {
        let on = self.on_lever(arm, shaft);
        // A servo without a limit simply moves what is on it.
        let own = if let Some((Lever::Arm(i), ..)) = on { self.def.arms[i].arm } else { arm };
        let drift = own.map_or([0.0; 3], |_| self.turn.rotate(self.waved(own, add(self.middle, self.turn.unrotate(sub(at, self.at))))));
        let (hub, axis) = on.map_or((at, [0.0; 3]), |o| (o.1, o.2));
        let mut s = Side { craft, piece, lever: on.map(|o| o.0), hub, axis, turns: [[0.0; 3]; 3], spins: [0.0; 3], drift };
        for (k, d) in dirs.iter().enumerate() {
            let whole = cross(sub(at, self.at), *d);
            if s.lever.is_some() {
                s.spins[k] = dot(axis, cross(sub(at, hub), *d));
            }
            s.turns[k] = sub(whole, mul(axis, s.spins[k]));
        }
        s
    }

    /// How easily a side gives way along one of its ways.
    pub(super) fn gives(&self, s: &Side, k: usize) -> f64 {
        let own = s.lever.map_or(0.0, |l| s.spins[k].powi(2) / self.lever_inertia(l));
        1.0 / self.mass + dot(s.turns[k], self.ease(s.turns[k])) + own
    }

    pub(super) fn goes(&self, s: &Side, k: usize, dir: V3) -> f64 {
        let own = s.lever.map_or(0.0, |l| s.spins[k] * self.lever_speed(l));
        dot(add(self.vel, s.drift), dir) + dot(self.spin, s.turns[k]) + own
    }

    pub(super) fn take(&mut self, s: &Side, k: usize, dir: V3, push: f64) {
        self.vel = add(self.vel, mul(dir, push / self.mass));
        self.spin = add(self.spin, self.ease(mul(s.turns[k], push)));
        if let Some(l) = s.lever {
            self.turn_lever(l, s.spins[k] * push);
        }
    }

    /// Remembers a push in newton seconds, for the joints it goes through.
    fn note(&mut self, s: &Side, at: V3, push: V3) {
        self.blows.push(Blow { piece: s.piece, at, hub: s.hub, axis: s.lever.map(|_| s.axis), push });
    }

    pub(super) fn speed_at(&self, p: V3) -> V3 {
        add(self.vel, cross(self.spin, sub(p, self.at)))
    }
}

// ---- a millisecond together

/// Moves all of them by a millisecond, each with what drives it. This is what `Craft::step` does for one.
pub fn step_all(crafts: &mut [&mut Craft], drives: &mut [&mut dyn Drive], memory: &mut Memory) {
    for (c, d) in crafts.iter_mut().zip(drives.iter_mut()) {
        c.begin(*d);
    }
    solve(crafts, memory);
    for (c, d) in crafts.iter_mut().zip(drives.iter_mut()) {
        c.finish(*d);
    }
}

/// The middle part of a step, after `begin` and before `finish` of each of them: all pushes, between them and
/// from what they stand on.
pub fn solve(crafts: &mut [&mut Craft], memory: &mut Memory) {
    let mut hits = Vec::new();
    for i in 0..crafts.len() {
        for j in i + 1..crafts.len() {
            let gap = len(sub(crafts[i].at, crafts[j].at)) - crafts[i].size - crafts[j].size;
            if gap < len(sub(crafts[i].vel, crafts[j].vel)) * DT + 0.002 {
                strike(crafts, i, j);
                strike(crafts, j, i);
                find(crafts, i, j, memory, &mut hits);
            }
        }
    }
    for c in crafts.iter_mut() {
        c.strike_ground();
        c.settle_in();
    }
    for h in &mut hits {
        for k in 0..3 {
            shove(crafts, h, k, h.push[k]);
        }
    }
    // More rounds when there is more to agree on: a push goes through a pile one craft a round.
    for _ in 0..if hits.is_empty() { ROUNDS } else { ROUNDS + 6 } {
        for c in crafts.iter_mut() {
            c.settle_round();
        }
        for h in &mut hits {
            agree(crafts, h);
        }
    }
    part(crafts, &hits);
    memory.kept.clear();
    for h in &hits {
        if h.push[0] <= 0.0 {
            continue;
        }
        memory.kept.entry(h.key).or_default().push((crafts[h.b.craft].turn.unrotate(sub(h.at, crafts[h.b.craft].at)), h.dirs[0], h.push));
        let push = (0..3).fold([0.0; 3], |s, k| add(s, mul(h.dirs[k], h.push[k])));
        crafts[h.a.craft].note(&h.a, h.at, push);
        crafts[h.b.craft].note(&h.b, h.at, mul(push, -1.0));
    }
}

/// Finds the places where two craft touch, or will within this millisecond.
fn find(crafts: &mut [&mut Craft], i: usize, j: usize, memory: &Memory, hits: &mut Vec<Hit>) {
    let (a, b) = (&*crafts[i], &*crafts[j]);
    let far = len(sub(a.vel, b.vel)) * DT + 0.002;
    let (ours, theirs) = (a.bodies(b.at, b.size + far), b.bodies(a.at, a.size + far));
    let mut coming: Option<(f64, V3)> = None;
    let mut made: Vec<Hit> = Vec::new();
    for x in &ours {
        for y in &theirs {
            if len(sub(x.block.at, y.block.at)) > x.big + y.big + far + 0.01 {
                continue;
            }
            // Fast blades have hit already.
            if x.blade.is_some_and(|k| a.whirls(k)) || y.blade.is_some_and(|k| b.whirls(k)) {
                continue;
            }
            let key = (a.id, b.id, x.piece * 8 + x.blade.map_or(0, |_| 1), y.piece * 8 + y.blade.map_or(0, |_| 1));
            let last = memory.kept.get(&key);
            let mut add_hit = |p: V3, n: V3, gap: f64, rolls: Option<(usize, bool)>| {
                // Along the way a wheel rolls, if it is one that touches.
                let along = rolls.map(|(k, ours)| {
                    let c = if ours { a } else { b };
                    cross(c.shaft_axis(c.def.wheels[k].shaft), n)
                }).filter(|t| len(*t) > 0.05).map(unit).unwrap_or_else(|| across(n));
                let dirs = [n, along, cross(n, along)];
                let sa = a.side(i, x.piece, p, &dirs, x.arm, x.shaft(a));
                let sb = b.side(j, y.piece, p, &dirs, y.arm, y.shaft(b));
                let mut grip = a.def.pieces[x.piece].grip.min(b.def.pieces[y.piece].grip) * RUB;
                let (mut give, mut soft) = (None, None);
                if let Some((k, ours)) = rolls {
                    let (c, s) = if ours { (a, &sa) } else { (b, &sb) };
                    let tyre = &c.def.wheels[k].tyre;
                    // Pieces are as smooth as wood, or as slippery as they say.
                    let smooth = if ours { b.def.pieces[y.piece].grip } else { a.def.pieces[x.piece].grip };
                    grip = tyre.grip[Ground::Wood as usize] * (0.4 + 0.6 * smooth);
                    // Pressed flat it gets hard: then the rim takes the blow.
                    soft = Some(tyre.spring * (1.0 + (gap.min(0.0) / (0.2 * c.def.wheels[k].r)).powi(2)));
                    let speed = dot(sub(a.speed_at(s.hub), b.speed_at(s.hub)), dirs[1]).abs();
                    if speed > 0.08 {
                        give = Some(((speed - 0.08) / (tyre.bite * 1.6), (speed - 0.08) / tyre.bite));
                    }
                }
                let masses = [0, 1, 2].map(|k| 1.0 / (a.gives(&sa, k) + b.gives(&sb, k)));
                let own = b.turn.unrotate(sub(p, b.at));
                let push = last.and_then(|l| l.iter().filter(|q| dot(q.1, n) > 0.95).map(|q| (len(sub(q.0, own)), q)).filter(|q| q.0 < 0.006).min_by(|q, r| q.0.total_cmp(&r.0)));
                let push = push.map_or([0.0; 3], |(_, q)| {
                    // The ways across may have turned since.
                    let u = across(q.1);
                    let old = if rolls.is_some() { [q.2[1], q.2[2]] } else { [q.2[1] * dot(u, along), q.2[2] * dot(cross(q.1, u), dirs[2])] };
                    [q.2[0], old[0], old[1]]
                });
                let speed = b.goes(&sb, 0, n) - a.goes(&sa, 0, n);
                if push[0] == 0.0 && speed * DT > gap && coming.is_none_or(|c| speed > c.0) {
                    coming = Some((speed, p));
                }
                made.push(Hit { key, a: sa, b: sb, dirs, masses, at: p, gap, soft, grip, give, push });
            };
            if let (Some(k), None) = (x.wheel, y.wheel) {
                if let Some((p, n, gap)) = rolls_on(a, k, &y.block, sub(a.speed_at(x.block.at), b.speed_at(x.block.at))) {
                    add_hit(p, n, gap, Some((k, true)));
                }
                continue;
            }
            if let (None, Some(k)) = (x.wheel, y.wheel) {
                if let Some((p, n, gap)) = rolls_on(b, k, &x.block, sub(b.speed_at(y.block.at), a.speed_at(y.block.at))) {
                    add_hit(p, mul(n, -1.0), gap, Some((k, false)));
                }
                continue;
            }
            let p = y.block.closest(x.block.at);
            let v = sub(a.goes_at(x, p), b.goes_at(y, p));
            let Some((n, gap)) = meets(&x.block, &y.block, v, DT, last.and_then(|l| l.first()).map(|l| l.1)) else { continue };
            for (p, gap) in places(&x.block, &y.block, n, gap) {
                add_hit(p, n, gap, None);
            }
        }
    }
    let scraped = |c: &Craft, of: fn(&Hit) -> usize| -> Vec<(usize, f64)> {
        let props = c.def.props.iter().enumerate().map(|(k, p)| (k, p.piece, c.shafts[p.shaft].speed.abs() * p.d / 2.0));
        props.filter(|p| p.2 > 5.0 && made.iter().any(|h| h.gap < 1e-3 && of(h) == p.1)).map(|p| (p.0, p.2)).collect()
    };
    let scrapes = [(i, scraped(a, |h| h.a.piece)), (j, scraped(b, |h| h.b.piece))];
    for (c, which) in scrapes {
        for (k, tips) in which {
            crafts[c].events.push(Happened::Strike(k, tips));
            let shaft = crafts[c].def.props[k].shaft;
            crafts[c].shafts[shaft].hold += 0.08;
        }
    }
    // Only the first few dozen matter.
    made.sort_by(|a, b| a.gap.total_cmp(&b.gap));
    made.truncate(40);
    hits.append(&mut made);
    if let Some((speed, at)) = coming.filter(|c| c.0 > 0.3) {
        for c in [i, j] {
            if speed > crafts[c].hit {
                crafts[c].events.push(Happened::Hit { speed, push: 0.0, at, blade: false });
                crafts[c].hit = speed;
            }
        }
    }
}

impl Craft {
    /// The speed of a point of one of its bodies, with what turns under it.
    fn goes_at(&self, b: &Body, p: V3) -> V3 {
        let mut v = self.speed_at(p);
        if let Some((l, hub, axis)) = self.on_lever(b.arm, b.shaft(self)) {
            v = add(v, cross(mul(axis, self.lever_speed(l) - dot(axis, self.spin)), sub(p, hub)));
        } else if b.arm.is_some() {
            v = add(v, self.turn.rotate(self.waved(b.arm, add(self.middle, self.turn.unrotate(sub(p, self.at))))));
        }
        v
    }
}

/// Where a wheel touches a block: the place, the way from the block to the wheel, and the gap.
fn rolls_on(c: &Craft, k: usize, on: &Block, v: V3) -> Option<(V3, V3, f64)> {
    let w = &c.def.wheels[k];
    let hub = c.world(c.moved(c.def.shafts[w.shaft].arm, w.at));
    let (n, dist) = on.nearest(hub);
    if dist > w.r + w.w + 0.01 + len(v) * DT {
        return None;
    }
    let a = c.shaft_axis(w.shaft);
    let down = mul(n, -1.0);
    let lean = dot(down, a);
    let flat = sub(down, mul(a, lean));
    let to = add(mul(unit(flat), if len(flat) > 1e-3 { w.r } else { 0.0 }), mul(a, w.w * (lean / 0.1).clamp(-1.0, 1.0)));
    let gap = dist - dot(to, down);
    (gap < (-dot(v, n) * DT).max(2e-4)).then(|| (add(hub, to), n, gap))
}

/// Moves those apart that have got into each other, the light one further than the heavy one. That is no push: it
/// gives them no speed.
fn part(crafts: &mut [&mut Craft], hits: &[Hit]) {
    let mut done: Vec<(usize, usize)> = Vec::new();
    let mut deep: Vec<&Hit> = hits.iter().filter(|h| h.gap < -2e-4 && h.soft.is_none()).collect();
    deep.sort_by(|a, b| a.gap.total_cmp(&b.gap));
    for h in deep {
        let (a, b) = (h.a.craft, h.b.craft);
        if done.contains(&(a, b)) {
            continue;
        }
        done.push((a, b));
        let by = ((-h.gap - 2e-4) * 0.2).min(0.001);
        let share = crafts[b].mass / (crafts[a].mass + crafts[b].mass);
        crafts[a].at = add(crafts[a].at, mul(h.dirs[0], by * share));
        crafts[b].at = sub(crafts[b].at, mul(h.dirs[0], by * (1.0 - share)));
    }
}

/// Pushes the two sides of a place apart, by as much each.
fn shove(crafts: &mut [&mut Craft], h: &Hit, k: usize, push: f64) {
    if push != 0.0 {
        crafts[h.a.craft].take(&h.a, k, h.dirs[k], push);
        crafts[h.b.craft].take(&h.b, k, h.dirs[k], -push);
    }
}

/// Mends the push at one place, so that they don't go into each other there and don't slide too easily.
fn agree(crafts: &mut [&mut Craft], h: &mut Hit) {
    let slides = |crafts: &[&mut Craft], h: &Hit, k: usize| crafts[h.a.craft].goes(&h.a, k, h.dirs[k]) - crafts[h.b.craft].goes(&h.b, k, h.dirs[k]);
    let v = slides(crafts, h, 0);
    // Those that are in each other already are moved apart afterwards, see `part`.
    let push = match h.soft {
        Some(hertz) if h.gap < 0.0 => {
            let (a1, a2, a3) = springy(hertz);
            let out = (std::f64::consts::TAU * hertz / a1 * h.gap).max(-8.0);
            h.push[0] - h.masses[0] * a2 * a3 * (v + out) - a3 * h.push[0]
        }
        _ => h.push[0] - h.masses[0] * (v + h.gap.max(0.0) / DT),
    }.max(0.0);
    let change = push - h.push[0];
    h.push[0] = push;
    shove(crafts, h, 0, change);
    let most = h.grip * push;
    let mut want = [h.push[1], h.push[2]];
    for k in 0..2 {
        let soft = h.give.map_or(0.0, |g| if k == 0 { g.0 } else { g.1 } / push.max(1e-9));
        want[k] -= (slides(crafts, h, k + 1) + soft * h.push[k + 1]) / (1.0 / h.masses[k + 1] + soft);
    }
    let size = want[0].hypot(want[1]);
    let fit = if size > most { most / size.max(1e-12) } else { 1.0 };
    for k in 0..2 {
        let change = want[k] * fit - h.push[k + 1];
        h.push[k + 1] += change;
        shove(crafts, h, k + 1, change);
    }
}

// ---- blades

/// What a fast blade can meet: a block, how it moves, and whose it is.
struct Prey {
    block: Block,
    vel: V3,
    body: Option<Body>,
}

/// Follows the fast blades of one craft through the millisecond, in steps so small that nothing slips through
/// between two teeth, and lets them hit the other.
fn strike(crafts: &mut [&mut Craft], a: usize, b: usize) {
    for k in 0..crafts[a].def.blades.len() {
        if !crafts[a].whirls(k) {
            continue;
        }
        let (c, o) = (&*crafts[a], &*crafts[b]);
        let d = &c.def.blades[k];
        let hub = c.world(c.moved(c.def.shafts[d.shaft].arm, d.at));
        let round = c.sweep(k, hub);
        let far = len(sub(c.vel, o.vel)) * DT;
        let mut prey: Vec<Prey> = o.bodies(hub, d.r + far).into_iter().filter(|x| x.blade.is_none_or(|k| !o.whirls(k)))
            .map(|x| Prey { vel: o.speed_at(x.block.at), block: x.block, body: Some(x) }).collect();
        prey.retain(|p| meets(&grown(&round, far), &p.block, [0.0; 3], 0.0, None).is_some_and(|m| m.1 <= 0.0));
        // Two fast blades meet each other as well: the other one as it stands at each look.
        let other: Vec<usize> = (0..o.def.blades.len()).filter(|&m| o.whirls(m) && a < b).collect();
        cut(crafts, a, k, prey, Some(b), &other);
    }
}

fn grown(b: &Block, by: f64) -> Block {
    Block { half: b.half.map(|h| h + by), ..*b }
}

impl Craft {
    /// The flat box that a blade sweeps through.
    fn sweep(&self, k: usize, hub: V3) -> Block {
        let d = &self.def.blades[k];
        let axis = self.shaft_axis(d.shaft);
        let u = across(axis);
        Block { at: hub, axes: [axis, u, cross(axis, u)], half: [d.wide, d.r, d.r] }
    }

    /// Lets its fast blades hit the ground and what stands on it.
    pub(super) fn strike_ground(&mut self) {
        for k in 0..self.def.blades.len() {
            if !self.whirls(k) {
                continue;
            }
            let d = &self.def.blades[k];
            let hub = self.world(self.moved(self.def.shafts[d.shaft].arm, d.at));
            let round = self.sweep(k, hub);
            let axes = [[1.0, 0.0, 0.0], [0.0, 1.0, 0.0], [0.0, 0.0, 1.0]];
            let mut prey = Vec::new();
            for s in &self.solids {
                let half = match &s.shape {
                    Shape::Box(h) => *h,
                    Shape::Floor(..) | Shape::Plane => {
                        // As much of it as lies under the blade.
                        let top = s.turn.rotate([0.0, 1.0, 0.0]);
                        let high = dot(sub(hub, s.at), top);
                        if high < d.r + 0.01 && high > -0.02 && s.nearest(sub(hub, mul(top, high))).1 < 1e-6 {
                            let at = sub(hub, mul(top, high + 0.5));
                            prey.push(Prey { block: Block { at, axes: axes.map(|e| s.turn.rotate(e)), half: [0.5; 3] }, vel: [0.0; 3], body: None });
                        }
                        continue;
                    }
                    _ => continue,
                };
                prey.push(Prey { block: Block { at: s.at, axes: axes.map(|e| s.turn.rotate(e)), half }, vel: s.vel, body: None });
            }
            prey.retain(|p| meets(&grown(&round, len(self.vel) * DT), &p.block, [0.0; 3], 0.0, None).is_some_and(|m| m.1 <= 0.0));
            cut(&mut [self], 0, k, prey, None, &[]);
        }
    }
}

/// Turns blade `k` of craft `a` through the millisecond and hits what is in its way.
fn cut(crafts: &mut [&mut Craft], a: usize, k: usize, prey: Vec<Prey>, b: Option<usize>, other: &[usize]) {
    if prey.is_empty() && other.is_empty() {
        return;
    }
    let shaft = crafts[a].def.blades[k].shaft;
    let hub0 = crafts[a].def.blades[k].at;
    let r = crafts[a].def.blades[k].r;
    let turning = |c: &Craft, s: usize| c.shafts[s].speed - dot(c.shaft_axis(s), c.spin);
    let fastest = other.iter().map(|&m| turning(crafts[b.unwrap()], crafts[b.unwrap()].def.blades[m].shaft).abs() * crafts[b.unwrap()].def.blades[m].r).fold(turning(crafts[a], shaft).abs() * r, f64::max);
    let looks = (fastest * DT / LOOK).ceil().clamp(1.0, 60.0) as usize;
    let dt = DT / looks as f64;
    let mut angle = crafts[a].shafts[shaft].angle;
    let mut angles: Vec<f64> = other.iter().map(|&m| crafts[b.unwrap()].shafts[crafts[b.unwrap()].def.blades[m].shaft].angle).collect();
    for s in 0..looks {
        let now = (s + 1) as f64 * dt;
        angle += turning(crafts[a], shaft) * dt;
        let mut all: Vec<(Block, Option<Body>, V3)> = prey.iter().map(|p| {
            let vel = p.body.map_or(p.vel, |x| crafts[b.unwrap()].speed_at(x.block.at));
            (Block { at: add(p.block.at, mul(vel, now)), ..p.block }, p.body, p.vel)
        }).collect();
        for (n, &m) in other.iter().enumerate() {
            let o = &crafts[b.unwrap()];
            let d = &o.def.blades[m];
            angles[n] += turning(o, d.shaft) * dt;
            let hub = o.world(o.moved(o.def.shafts[d.shaft].arm, d.at));
            if len(sub(hub, crafts[a].at)) < d.r + r + crafts[a].size {
                all.extend(o.blade(m, angles[n]).into_iter().map(|block| (block, Some(Body { block, big: d.r, piece: d.piece, arm: o.def.shafts[d.shaft].arm, blade: Some(m), wheel: None }), [0.0; 3])));
            }
        }
        for tooth in crafts[a].blade(k, angle) {
            let tooth = Block { at: add(tooth.at, mul(crafts[a].vel, now)), ..tooth };
            for (block, body, moves) in &all {
                if len(sub(tooth.at, block.at)) > len(tooth.half) + len(block.half) {
                    continue;
                }
                let c = &*crafts[a];
                let me = Body { block: tooth, big: 0.0, piece: c.def.blades[k].piece, arm: c.def.shafts[shaft].arm, blade: Some(k), wheel: None };
                let near = tooth.closest(block.closest(tooth.at));
                let theirs = |crafts: &[&mut Craft], p: V3| body.map_or(*moves, |x| crafts[b.unwrap()].goes_at(&x, p));
                let v = sub(c.goes_at(&me, near), theirs(crafts, near));
                let Some((n, gap)) = meets(&tooth, block, v, dt, None).filter(|m| m.1 <= 0.0) else { continue };
                let (p, _) = places(&tooth, block, n, gap).into_iter().min_by(|x, y| x.1.total_cmp(&y.1)).unwrap();
                // A tyre is round: whatever hits it from outside pushes straight at its axle.
                let n = body.and_then(|x| x.wheel).map_or(n, |w| {
                    let o = &crafts[b.unwrap()];
                    let (sd, at) = (&o.def.shafts[o.def.wheels[w].shaft], o.def.wheels[w].at);
                    let (axis, out) = (o.shaft_axis(o.def.wheels[w].shaft), sub(p, o.world(o.moved(sd.arm, at))));
                    if dot(n, axis).abs() > 0.7 { mul(axis, dot(n, axis).signum()) } else { unit(sub(out, mul(axis, dot(out, axis)))) }
                });
                let v = sub(crafts[a].goes_at(&me, p), theirs(crafts, p));
                let slip = sub(v, mul(n, dot(v, n)));
                let along = if len(slip) > 1e-6 { unit(slip) } else { across(n) };
                let dirs = [n, along, cross(n, along)];
                let one = crafts[a].side(a, me.piece, p, &dirs, me.arm, Some((shaft, hub0)));
                let two = body.map(|x| {
                    let o = &crafts[b.unwrap()];
                    o.side(b.unwrap(), x.piece, p, &dirs, x.arm, x.shaft(o))
                });
                let past = |crafts: &[&mut Craft], i: usize| crafts[a].goes(&one, i, dirs[i]) - two.map_or(dot(*moves, dirs[i]), |t| crafts[t.craft].goes(&t, i, dirs[i]));
                let deep = past(crafts, 0);
                if deep > -0.05 {
                    continue;
                }
                let gives = |crafts: &[&mut Craft], i: usize| crafts[a].gives(&one, i) + two.map_or(0.0, |t| crafts[t.craft].gives(&t, i));
                let both = |crafts: &mut [&mut Craft], i: usize, push: f64| {
                    crafts[a].take(&one, i, dirs[i], push);
                    if let Some(t) = two {
                        crafts[t.craft].take(&t, i, dirs[i], -push);
                    }
                };
                let push = -deep * (1.0 + SPRINGY) / gives(crafts, 0);
                both(crafts, 0, push);
                // Teeth dig in, so they hold better than smooth pieces. That can stop them there, not turn them round.
                let hold = (past(crafts, 1) / gives(crafts, 1)).clamp(-push * crafts[a].def.blades[k].bite, push * crafts[a].def.blades[k].bite);
                both(crafts, 1, -hold);
                let all_ = sub(mul(n, push), mul(along, hold));
                crafts[a].note(&one, p, all_);
                crafts[a].events.push(Happened::Hit { speed: -deep, push: len(all_), at: p, blade: true });
                if let Some(t) = two {
                    crafts[t.craft].note(&t, p, mul(all_, -1.0));
                    crafts[t.craft].events.push(Happened::Hit { speed: -deep, push: len(all_), at: p, blade: true });
                }
                if !turning(crafts[a], shaft).is_finite() {
                    return;
                }
            }
        }
    }
}
