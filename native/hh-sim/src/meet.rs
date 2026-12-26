//! Craft that are close to each other and move together, though each has a board with a thread of its own.
//! Every board waits until the others are as far as it is. Then one of them works out what the craft do to
//! each other, and all go on. A board that has stopped holds nobody up: its craft goes along without its
//! motors, and the board catches up later.

use super::clash::{Memory, solve};
use super::{Craft, Drive, Loose};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::{Arc, Condvar, Mutex, Weak};
use std::time::{Duration, Instant};

/// How long the others wait for a board that is late.
const PATIENCE: Duration = Duration::from_millis(40);
/// Milliseconds that a board catches up with. What it missed beyond that is gone.
const BEHIND: u64 = 150;
/// Milliseconds without a move after which something without a board isn't worked out any more until something
/// comes near.
pub const ASLEEP: usize = 1500;

/// A craft, for whoever wants to move it or look at it.
#[derive(Default)]
pub struct Cell {
    pub craft: Mutex<Option<Craft>>,
    /// A board moves it.
    driven: AtomicBool,
    place: Mutex<Option<(Arc<Meet>, usize)>>,
}

struct Seat {
    cell: Weak<Cell>,
    /// Milliseconds that whoever moves it has done, of those of the group.
    done: u64,
    /// A board moves it. One without is moved by the others, or by `advance`.
    driven: bool,
    /// It waits for the others.
    ready: bool,
    gone: bool,
}

#[derive(Default)]
struct State {
    seats: Vec<Seat>,
    /// Milliseconds that the group has moved.
    round: u64,
    /// Its craft have gone to other groups.
    over: bool,
    memory: Memory,
    /// When it last moved.
    last: Option<Instant>,
}

/// Several craft that move together.
#[derive(Default)]
pub struct Meet {
    state: Mutex<State>,
    bell: Condvar,
}

impl Cell {
    /// Moves it by a millisecond along with those near it. `drive` is the board on it. False when there is no craft.
    pub fn step(&self, drive: &mut dyn Drive) -> bool {
        self.driven.store(true, Ordering::Relaxed);
        let place = self.place.lock().unwrap().clone();
        if let Some((meet, seat)) = place {
            if meet.step(seat, self, drive) {
                return true;
            }
        }
        // Not under the lock of the group, which may just be falling apart.
        self.craft.lock().unwrap().as_mut().map(|c| c.step(drive)).is_some()
    }

    /// Moves one without a board. Never waits.
    pub fn advance(&self, ms: usize) {
        self.driven.store(false, Ordering::Relaxed);
        let place = self.place.lock().unwrap().clone();
        for i in 0..ms {
            if let Some((meet, seat)) = &place {
                if meet.advance(*seat, (ms - i) as u64) {
                    return;
                }
            } else if let Some(c) = self.craft.lock().unwrap().as_mut() {
                c.step(&mut Loose);
            }
        }
    }

    /// Takes it out of its group at once, because somebody has picked it up.
    pub fn leave(&self) {
        if let Some((meet, seat)) = self.place.lock().unwrap().take() {
            meet.state.lock().unwrap().seats[seat].gone = true;
            meet.bell.notify_all();
        }
    }

    /// Those it moves together with, itself among them.
    pub fn company(&self) -> usize {
        self.place.lock().unwrap().as_ref().map_or(1, |(m, _)| m.state.lock().unwrap().seats.iter().filter(|s| !s.gone).count())
    }
}

impl Meet {
    /// False when the group is over and the craft has to move by itself.
    fn step(&self, me: usize, cell: &Cell, drive: &mut dyn Drive) -> bool {
        let mut s = self.state.lock().unwrap();
        if s.over || s.seats[me].gone {
            return false;
        }
        let round = s.round;
        let seat = &mut s.seats[me];
        // Whoever has a board says so by coming here.
        seat.driven = true;
        if seat.done + BEHIND < round {
            seat.done = round;
        }
        if seat.done < round {
            seat.done += 1;
            return true;
        }
        match cell.craft.lock().unwrap().as_mut() {
            Some(c) => c.begin(drive),
            None => return false,
        }
        s.seats[me].ready = true;
        let end = Instant::now() + PATIENCE;
        loop {
            // Those that are behind already are not waited for.
            let late = |x: &Seat| x.driven && !x.ready && !x.gone && x.done == round;
            let now = Instant::now();
            if !s.seats.iter().any(late) || now >= end {
                s.go();
                self.bell.notify_all();
                break;
            }
            s = self.bell.wait_timeout(s, end - now).unwrap().0;
            if s.over || s.seats[me].gone {
                drop(s);
                if let Some(c) = cell.craft.lock().unwrap().as_mut() {
                    c.settle();
                    c.finish(drive);
                }
                return true;
            }
            if s.round > round {
                break;
            }
        }
        if let Some(c) = cell.craft.lock().unwrap().as_mut() {
            c.finish(drive);
        }
        true
    }

    /// True when the rest of these milliseconds has been done.
    fn advance(&self, me: usize, ms: u64) -> bool {
        let mut s = self.state.lock().unwrap();
        if s.over || s.seats[me].gone {
            return true;
        }
        let round = s.round;
        s.seats[me].driven = false;
        if s.seats[me].done < round {
            // Others have moved it.
            s.seats[me].done = (s.seats[me].done + ms).min(round);
            return true;
        }
        // A board that is still at it will move it.
        let lately = s.last.is_some_and(|t| t.elapsed() < PATIENCE);
        if lately && s.seats.iter().any(|x| x.driven && !x.gone && x.done >= round) {
            return true;
        }
        s.go();
        s.seats[me].done = round + 1;
        false
    }
}

impl State {
    /// A millisecond for all of them. Those that are ready have begun it themselves and will finish it.
    fn go(&mut self) {
        let cells: Vec<(Arc<Cell>, bool, bool)> = self.seats.iter().filter(|s| !s.gone).filter_map(|s| Some((s.cell.upgrade()?, s.ready, s.driven))).collect();
        let mut locked: Vec<_> = cells.iter().map(|(c, ready, driven)| (c.craft.lock().unwrap(), *ready, *driven)).collect();
        let mut all: Vec<(&mut Craft, bool, bool)> = locked.iter_mut().filter_map(|(c, ready, driven)| Some((c.as_mut()?, *ready, *driven))).collect();
        // What lies still stays as it is until something that moves is next to it.
        let sleeps: Vec<bool> = (0..all.len()).map(|i| {
            let rests = |x: &(&mut Craft, bool, bool)| !x.1 && !x.2 && x.0.still() > ASLEEP;
            rests(&all[i]) && !(0..all.len()).any(|j| j != i && !rests(&all[j]) && all[i].0.near(all[j].0))
        }).collect();
        let mut n = 0;
        all.retain(|_| (!sleeps[n], n += 1).0);
        for (c, ready, _) in all.iter_mut().filter(|c| !c.1) {
            debug_assert!(!*ready);
            // Its own board may have stopped halfway.
            c.finish(&mut Loose);
            c.begin(&mut Loose);
        }
        let mut crafts: Vec<&mut Craft> = all.iter_mut().map(|c| &mut *c.0).collect();
        solve(&mut crafts, &mut self.memory);
        for (c, ..) in all.iter_mut().filter(|c| !c.1) {
            c.finish(&mut Loose);
        }
        self.round += 1;
        for s in self.seats.iter_mut().filter(|s| s.ready) {
            (s.ready, s.done) = (false, self.round);
        }
        self.last = Some(Instant::now());
    }
}

/// Sorts craft into groups that are close enough to touch soon. Call it every few dozen milliseconds with all that
/// are free to move. Groups that stay the same aren't disturbed.
pub fn gather(cells: &[Arc<Cell>]) {
    // Where each is, how fast, how large, and the group it is in.
    type Spot = ([f64; 3], [f64; 3], f64, Option<(Arc<Meet>, usize)>);
    let spots: Vec<Option<Spot>> = cells.iter().map(|c| {
        let place = c.place.lock().unwrap().clone();
        c.craft.lock().unwrap().as_ref().map(|c| (c.at, c.vel, c.reach(), place))
    }).collect();
    let mut group: Vec<usize> = (0..cells.len()).collect();
    for i in 0..cells.len() {
        for j in 0..i {
            let (Some(a), Some(b)) = (&spots[i], &spots[j]) else { continue };
            let together = a.3.as_ref().zip(b.3.as_ref()).is_some_and(|(x, y)| Arc::ptr_eq(&x.0, &y.0));
            let far = |u: [f64; 3], v: [f64; 3]| (0..3).map(|k| (u[k] - v[k]).powi(2)).sum::<f64>().sqrt();
            if far(a.0, b.0) - a.2 - b.2 < if together { 0.25 } else { 0.15 } + far(a.1, b.1) * 0.2 && group[i] != group[j] {
                let (from, to) = (group[i], group[j]);
                group.iter_mut().filter(|g| **g == from).for_each(|g| *g = to);
            }
        }
    }
    for g in 0..cells.len() {
        let who: Vec<usize> = (0..cells.len()).filter(|&i| group[i] == g && spots[i].is_some()).collect();
        if who.is_empty() {
            continue;
        }
        let was = |i: usize| spots[i].as_ref().and_then(|s| s.3.as_ref()).map(|p| &p.0);
        if who.len() == 1 && was(who[0]).is_none() {
            continue;
        }
        if let Some(m) = was(who[0]) {
            let same = who.iter().all(|&i| was(i).is_some_and(|o| Arc::ptr_eq(o, m)));
            let s = m.state.lock().unwrap();
            if who.len() > 1 && same && !s.over && s.seats.iter().filter(|x| !x.gone && x.cell.strong_count() > 0).count() == who.len() {
                continue;
            }
        }
        // The old groups end, and what they remember goes along.
        let mut memory = Memory::default();
        for m in who.iter().filter_map(|&i| was(i)) {
            let mut s = m.state.lock().unwrap();
            s.over = true;
            memory.join(&mut s.memory);
            drop(s);
            m.bell.notify_all();
        }
        let meet = Arc::new(Meet::default());
        let seats = who.iter().map(|&i| Seat { cell: Arc::downgrade(&cells[i]), done: 0, driven: cells[i].driven.load(Ordering::Relaxed), ready: false, gone: false }).collect();
        *meet.state.lock().unwrap() = State { seats, memory, last: Some(Instant::now()), ..Default::default() };
        for (n, &i) in who.iter().enumerate() {
            *cells[i].place.lock().unwrap() = (who.len() > 1).then(|| (meet.clone(), n));
        }
    }
}
