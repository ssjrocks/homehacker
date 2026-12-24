//! An oscilloscope: remembers what two probes saw, and finds a steady picture in it.

use std::collections::{HashMap, VecDeque};

/// Columns of a picture.
pub const COLUMNS: usize = 500;
/// Where in the picture the trigger sits.
const BEFORE: f64 = 0.2;
/// From this many seconds on, the picture just rolls by.
const ROLL: f64 = 0.95;
const MOST: usize = 300_000;

#[derive(Clone, Debug, PartialEq)]
pub struct Settings {
    /// Holes of the two probes, and of the ground clip. Without one it sits on the ground of the
    /// first chip or battery.
    pub probes: [Option<u16>; 2],
    pub ground: Option<u16>,
    /// Seconds from the left edge to the right.
    pub span: f64,
    /// Which probe the picture is lined up on, and on which way its voltage goes.
    pub source: usize,
    pub rising: bool,
    /// Only show something new when there was an edge.
    pub wait: bool,
    pub hold: bool,
}

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Stats {
    pub min: f64,
    pub max: f64,
    pub mean: f64,
    /// 0 when it doesn't repeat.
    pub hz: f64,
    pub duty: f64,
}

#[derive(Clone, Debug, Default)]
pub struct Picture {
    /// Lowest and highest volts in each column, by probe; empty for a probe that isn't used.
    pub lanes: [Vec<(f32, f32)>; 2],
    pub stats: [Option<Stats>; 2],
    pub triggered: bool,
}

/// Corners of a line, in seconds and volts.
type Points = VecDeque<(f64, f32)>;

pub struct Scope {
    pub set: Settings,
    points: [Points; 2],
    now: f64,
    /// What holds each pad at the end of the last step: the chip, and a device on it.
    pub pads: HashMap<(u32, u8), (Option<bool>, Option<bool>)>,
    last: Picture,
    /// When the last picture's trigger was, and how long it was quiet before it.
    caught: Option<(f64, f64)>,
}

enum Trigger {
    At(f64),
    /// The rest of a burst whose start is on the picture already.
    Same,
    Nothing,
}

/// Moments when a line crosses `mid`, the way it went, and how long it was quiet before.
fn crossings(p: &Points, mid: f32) -> Vec<(f64, bool, f64)> {
    let mut out: Vec<(f64, bool, f64)> = Vec::new();
    let mut last = p.front().map_or(0.0, |a| a.0);
    for (a, b) in p.iter().zip(p.iter().skip(1)) {
        if (a.1 < mid) != (b.1 < mid) {
            let t = a.0 + (b.0 - a.0) * ((mid - a.1) / (b.1 - a.1)) as f64;
            out.push((t, b.1 >= mid, t - last));
            last = t;
        }
    }
    out
}

fn range(p: &Points) -> (f32, f32) {
    p.iter().fold((f32::MAX, f32::MIN), |(lo, hi), a| (lo.min(a.1), hi.max(a.1)))
}

impl Scope {
    pub fn new(set: Settings) -> Self {
        Self { set, points: Default::default(), now: 0.0, pads: HashMap::new(), last: Picture::default(), caught: None }
    }

    pub fn change(&mut self, set: Settings) {
        if set.probes != self.set.probes || set.ground != self.set.ground {
            self.points = Default::default();
            self.last = Picture::default();
        }
        if set != self.set {
            self.caught = None;
        }
        self.set = set;
    }

    pub fn push(&mut self, t: f64, volts: [f64; 2]) {
        self.now = t;
        for i in 0..2 {
            if self.set.probes[i].is_none() {
                continue;
            }
            let (p, v) = (&mut self.points[i], volts[i] as f32);
            let n = p.len();
            if n > 1 && (p[n - 1].1 - v).abs() < 1e-4 && (p[n - 2].1 - v).abs() < 1e-4 {
                p[n - 1].0 = t;
            } else {
                p.push_back((t, v));
            }
        }
    }

    /// Forgets what no picture needs any more.
    pub fn trim(&mut self) {
        let from = self.now - (self.set.span * 2.2).max(0.05);
        for p in &mut self.points {
            while p.len() > 2 && (p[1].0 < from || p.len() > MOST) {
                p.pop_front();
            }
        }
    }

    /// The moment to line the picture up on: the latest edge that came after as much quiet as any
    /// other did. A steady signal stands still that way, and a burst shows from its start.
    fn trigger(&mut self) -> Trigger {
        let p = &self.points[self.set.source.min(1)];
        let (lo, hi) = range(p);
        if hi - lo < 0.1 || self.set.span >= ROLL {
            return Trigger::Nothing;
        }
        let last = self.now - self.set.span * (1.0 - BEFORE);
        let all: Vec<_> = crossings(p, (lo + hi) / 2.0)
            .into_iter()
            .filter(|c| c.1 == self.set.rising && c.0 <= last)
            .collect();
        let quiet = all.iter().map(|c| c.2).fold(0.0, f64::max);
        let Some(&(at, _, quiet)) = all.iter().rev().find(|c| c.2 >= quiet * 0.9) else {
            return Trigger::Nothing;
        };
        if let Some((then, before)) = self.caught
            && at > then
            && quiet < before * 0.5
            && self.now - then < 1.0
        {
            return Trigger::Same;
        }
        if self.caught.is_none_or(|c| at > c.0) {
            self.caught = Some((at, quiet));
        }
        Trigger::At(at)
    }

    pub fn picture(&mut self) -> &Picture {
        let span = self.set.span;
        let trigger = match self.trigger() {
            Trigger::At(t) => Some(t),
            Trigger::Same => return &self.last,
            Trigger::Nothing if self.set.wait && span < ROLL => {
                self.last.triggered = false;
                return &self.last;
            }
            Trigger::Nothing => None,
        };
        let from = trigger.map_or(self.now - span, |t| t - span * BEFORE);
        let mut out = Picture { triggered: trigger.is_some(), ..Default::default() };
        for i in 0..2 {
            if self.set.probes[i].is_some() {
                (out.lanes[i], out.stats[i]) = draw(&self.points[i], from, span);
            }
        }
        self.last = out;
        &self.last
    }
}

fn draw(p: &Points, from: f64, span: f64) -> (Vec<(f32, f32)>, Option<Stats>) {
    let mut cols = vec![(f32::MAX, f32::MIN); COLUMNS];
    let to = from + span;
    let mut seen = Points::new();
    let mut area = 0.0;
    for (a, b) in p.iter().zip(p.iter().skip(1)) {
        if b.0 < from || a.0 > to {
            continue;
        }
        let at = |t: f64| if b.0 > a.0 { a.1 + (b.1 - a.1) * ((t - a.0) / (b.0 - a.0)) as f32 } else { b.1 };
        let (s, e) = (a.0.max(from), b.0.min(to));
        let (vs, ve) = if b.0 > a.0 { (at(s), at(e)) } else { (a.1, b.1) };
        seen.push_back((s, vs));
        seen.push_back((e, ve));
        area += (vs + ve) as f64 / 2.0 * (e - s);
        let col = |t: f64| (((t - from) / span * COLUMNS as f64) as usize).min(COLUMNS - 1);
        for c in col(s)..=col(e) {
            let edge = |k: usize| from + span * k as f64 / COLUMNS as f64;
            let (x, y) = if b.0 > a.0 { (at(edge(c).max(s)), at(edge(c + 1).min(e))) } else { (vs, ve) };
            cols[c].0 = cols[c].0.min(x).min(y);
            cols[c].1 = cols[c].1.max(x).max(y);
        }
    }
    if seen.is_empty() {
        return (Vec::new(), None);
    }
    // Columns from before the first sample are empty.
    for c in &mut cols {
        if c.0 > c.1 {
            *c = (f32::NAN, f32::NAN);
        }
    }
    let (lo, hi) = range(&seen);
    let time = seen.back().unwrap().0 - seen.front().unwrap().0;
    let mut s = Stats {
        min: lo as f64,
        max: hi as f64,
        mean: if time > 0.0 { area / time } else { lo as f64 },
        ..Default::default()
    };
    if hi - lo > 0.1 {
        let x = crossings(&seen, (lo + hi) / 2.0);
        let ups: Vec<f64> = x.iter().filter(|c| c.1).map(|c| c.0).collect();
        if ups.len() > 1 {
            let (first, last) = (ups[0], ups[ups.len() - 1]);
            let high: f64 = x.iter().filter(|c| !c.1 && c.0 > first && c.0 < last).map(|c| c.2).sum();
            s.hz = (ups.len() - 1) as f64 / (last - first);
            s.duty = high / (last - first);
        }
    }
    (cols, Some(s))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn scope(span: f64) -> Scope {
        Scope::new(Settings {
            probes: [Some(0), None], ground: None, span, source: 0, rising: true, wait: false, hold: false,
        })
    }

    #[test]
    fn a_steady_square_wave_stands_still() {
        let mut s = scope(0.01);
        let mut t = 0.0;
        let mut first = None;
        for i in 0..60 {
            s.push(t, [3.3, 0.0]);
            s.push(t + 0.00025, [3.3, 0.0]);
            s.push(t + 0.00025, [0.0, 0.0]);
            t += 0.001;
            s.push(t, [0.0, 0.0]);
            s.trim();
            if i > 30 {
                let p = s.picture();
                assert!(p.triggered);
                let edge = p.lanes[0].iter().skip(80).position(|c| c.1 - c.0 > 3.0).unwrap();
                assert_eq!(*first.get_or_insert(edge), edge);
            }
        }
        let st = s.picture().stats[0].unwrap();
        assert!((st.hz - 1000.0).abs() < 1.0 && (st.duty - 0.25).abs() < 0.001, "{st:?}");
        assert!((st.mean - 0.825).abs() < 0.09 && st.max > 3.29 && st.min < 0.01, "{st:?}");
    }

    #[test]
    fn a_burst_shows_from_its_start() {
        let mut s = scope(0.002);
        let mut t = 0.0;
        for burst in 0..4 {
            s.push(t, [0.0, 0.0]);
            t = burst as f64 * 0.1 + 0.05;
            for _ in 0..6 {
                s.push(t, [0.0, 0.0]);
                s.push(t, [5.0, 0.0]);
                t += 1e-4;
                s.push(t, [5.0, 0.0]);
                s.push(t, [0.0, 0.0]);
                t += 1e-4;
            }
        }
        s.push(t + 0.01, [0.0, 0.0]);
        let p = s.picture();
        assert!(p.triggered);
        let first = p.lanes[0].iter().position(|c| c.1 > 4.0).unwrap();
        assert!((98..=101).contains(&first), "{first}");
    }

    #[test]
    fn waiting_keeps_the_last_picture() {
        let mut s = scope(0.001);
        s.set.wait = true;
        for (t, v) in [(0.0, 0.0), (0.01, 0.0), (0.01, 5.0), (0.011, 5.0), (0.02, 5.0)] {
            s.push(t, [v, 0.0]);
        }
        assert!(s.picture().triggered);
        s.push(1.0, [5.0, 0.0]);
        s.trim();
        let p = s.picture();
        assert!(!p.triggered && p.lanes[0][50].1 < 0.1 && p.lanes[0][300].0 > 4.9);
    }
}
