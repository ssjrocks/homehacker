//! Craft that move together though each has a thread of its own.
use hh_sim::craft::clash::{Memory, step_all};
use hh_sim::craft::meet::{Cell, gather};
use hh_sim::craft::*;
use hh_sim::rocket::Quat;
use std::sync::Arc;
use std::time::{Duration, Instant};

const STRAIGHT: Quat = Quat([0.0, 0.0, 0.0, 1.0]);

/// A motor on every shaft that pushes with a fixed torque.
#[derive(Clone, Copy)]
struct Push(f64);

impl Drive for Push {
    fn shaft(&mut self, _: u32) -> Option<(f64, f64, f64)> {
        Some((self.0, 0.0, 1e-5))
    }
    fn turned(&mut self, _: u32, _: f64) {}
    fn servo(&mut self, _: u32) -> Option<f64> {
        None
    }
}

fn car(at: f64, yaw: f64) -> Craft {
    let tyre = TyreDef { grip: [0.95, 0.5, 0.55, 0.8, 0.2], roll: [0.02, 0.08, 0.06, 0.02, 0.02], bite: 9.0, spring: 25.0 };
    let wheel = |shaft: usize, x: f64, z: f64| WheelDef { shaft, piece: 0, at: [x, 0.033, z], r: 0.033, w: 0.012, tyre: tyre.clone() };
    let mut c = Craft::new(CraftDef {
        pieces: vec![PieceDef { mass: 1.0, at: [0.0, 0.045, 0.0], size: [0.12, 0.05, 0.22], ..Default::default() }],
        shafts: (0..2).map(|_| ShaftDef { piece: 0, part: Some(1), axis: [-1.0, 0.0, 0.0], inertia: 8e-5, drag: 0.002, arm: None }).collect(),
        wheels: vec![wheel(0, -0.08, 0.09), wheel(0, 0.08, 0.09), wheel(1, -0.08, -0.09), wheel(1, 0.08, -0.09)],
        ..Default::default()
    });
    c.solids.push(Solid { key: 1, shape: Shape::Plane, at: [0.0; 3], turn: STRAIGHT, vel: [0.0; 3], ground: Ground::Hard });
    let (s, co) = (yaw / 2.0).sin_cos();
    c.put([0.01 * at, 0.0, at], Quat([0.0, s, 0.0, co]), [0.0; 3], [0.0; 3]);
    c
}

fn cell(c: Craft) -> Arc<Cell> {
    let cell = Cell::default();
    *cell.craft.lock().unwrap() = Some(c);
    Arc::new(cell)
}

fn see(c: &Arc<Cell>) -> ([f64; 3], u64) {
    let c = c.craft.lock().unwrap();
    let c = c.as_ref().unwrap();
    (c.at, c.clock())
}

/// A board that does `ms` milliseconds in lots of 16, each of which starts when a lot of time has gone by.
fn board(c: &Arc<Cell>, push: f64, ms: usize, real: bool) -> std::thread::JoinHandle<()> {
    let c = c.clone();
    std::thread::spawn(move || {
        let begin = Instant::now();
        let mut drive = Push(push);
        for i in 0..ms {
            if real && i % 16 == 0 {
                std::thread::sleep((begin + Duration::from_millis(i as u64)).saturating_duration_since(Instant::now()));
            }
            assert!(c.step(&mut drive));
        }
    })
}

#[test]
fn three_threads_do_what_one_does() {
    let make = || [car(0.0, 0.0), car(-0.3, 0.4), car(0.4, 0.1)];
    let mut one = make();
    let mut memory = Memory::default();
    let mut drives = [Push(0.05), Push(-0.03), Push(0.06)];
    for _ in 0..900 {
        let mut d: Vec<&mut dyn Drive> = drives.iter_mut().map(|d| d as &mut dyn Drive).collect();
        step_all(&mut one.iter_mut().collect::<Vec<_>>(), &mut d, &mut memory);
    }
    let cells = make().map(cell);
    // It has to be known who has a board before the first step, as it is in a game that has been going on.
    cells.iter().for_each(|c| assert!(c.step(&mut Push(0.0))));
    for (c, fresh) in cells.iter().zip(make()) {
        *c.craft.lock().unwrap() = Some(fresh);
    }
    gather(&cells);
    assert_eq!(cells[0].company(), 3);
    let boards: Vec<_> = cells.iter().zip(drives).map(|(c, d)| board(c, d.0, 900, false)).collect();
    boards.into_iter().for_each(|b| b.join().unwrap());
    for (c, o) in cells.iter().zip(&one) {
        assert_eq!(see(c), (o.at, 900), "one thread gets to {:?}", o.at);
    }
}

#[test]
fn a_board_that_stops_holds_nobody_up() {
    let cells = [cell(car(0.0, 0.0)), cell(car(-0.35, 0.0))];
    for c in &cells {
        c.step(&mut Push(0.0));
    }
    gather(&cells);
    let boards = [board(&cells[0], 0.06, 1200, true), board(&cells[1], 0.0, 160, true)];
    let t = Instant::now();
    boards.into_iter().for_each(|b| b.join().unwrap());
    assert!(t.elapsed() < Duration::from_millis(1500), "{:?}", t.elapsed());
    // The first one has pushed the second one along, which has stopped to think.
    let (a, b) = (see(&cells[0]), see(&cells[1]));
    assert!(a.1 == 1201 && b.1 == 1201, "{a:?} {b:?}");
    assert!(b.0[2] < -0.45 && a.0[2] > b.0[2] + 0.2, "{a:?} {b:?}");
    // It comes back after a long time and drives on from there.
    board(&cells[1], -0.06, 300, true).join().unwrap();
    assert_eq!(see(&cells[1]).1, 1501);
}

#[test]
fn loose_things_go_along_and_rest_again() {
    // A driven one, and two that have no board. Whoever is there moves them.
    let cells = [cell(car(0.0, 0.0)), cell(car(-0.35, 0.0)), cell(car(-0.7, 0.0))];
    cells[0].step(&mut Push(0.0));
    gather(&cells);
    let b = board(&cells[0], 0.08, 800, true);
    let begin = Instant::now();
    for i in 0..50 {
        std::thread::sleep((begin + Duration::from_millis(i * 16)).saturating_duration_since(Instant::now()));
        cells[1].advance(16);
        cells[2].advance(16);
    }
    b.join().unwrap();
    let moved = see(&cells[1]);
    assert!(moved.0[2] < -0.4, "{moved:?}");
    assert!((800..840).contains(&moved.1), "it moves once for each of them, not twice: {moved:?}");
    // Its board stops for good. The main thread moves what is left, without waiting.
    std::thread::sleep(Duration::from_millis(60));
    let t = Instant::now();
    (0..100).for_each(|_| cells[1..].iter().for_each(|c| c.advance(16)));
    let now = see(&cells[1]);
    assert!((1550..1660).contains(&(now.1 - moved.1)) && now.1.abs_diff(see(&cells[2]).1) < 40, "{now:?} {:?}", see(&cells[2]));
    assert!(t.elapsed() < Duration::from_millis(900), "{:?}", t.elapsed());
}

#[test]
fn groups_come_and_go() {
    let cells: Vec<_> = [0.0, -0.3, 3.0, 3.3, 9.0].iter().map(|z| cell(car(*z, 0.0))).collect();
    gather(&cells);
    let sizes = |c: &[Arc<Cell>]| c.iter().map(|c| c.company()).collect::<Vec<_>>();
    assert_eq!(sizes(&cells), [2, 2, 2, 2, 1]);
    // Fast towards each other they are put together in time.
    cells[4].craft.lock().unwrap().as_mut().unwrap().kick([0.09, 0.05, 9.0], [0.0, 0.0, -40.0]);
    gather(&cells);
    assert_eq!(sizes(&cells), [2, 2, 3, 3, 3]);
    // Taken away, one leaves the others at once, even while its board is at work.
    let boards = [board(&cells[2], 0.02, 600, true), board(&cells[3], 0.02, 600, true)];
    std::thread::sleep(Duration::from_millis(100));
    cells[2].leave();
    let t = Instant::now();
    boards.into_iter().for_each(|b| b.join().unwrap());
    assert!(t.elapsed() < Duration::from_millis(700), "{:?}", t.elapsed());
    // Regrouped all the time, nothing is moved twice and nothing gets stuck.
    let boards: Vec<_> = cells.iter().map(|c| board(c, 0.03, 600, true)).collect();
    let before: Vec<u64> = cells.iter().map(|c| see(c).1).collect();
    for i in 0..60 {
        std::thread::sleep(Duration::from_millis(9));
        gather(if i % 2 == 0 { &cells } else { &cells[1..] });
    }
    boards.into_iter().for_each(|b| b.join().unwrap());
    for (c, b) in cells.iter().zip(before) {
        let did = see(c).1 - b;
        assert!((570..=700).contains(&did), "{did} of 600");
    }
}

/// How long a millisecond of a fight takes. Run it with `--release -- --ignored --nocapture`.
#[test]
#[ignore]
fn what_it_costs() {
    for n in [1usize, 2, 4, 6] {
        let cells: Vec<_> = (0..n).map(|i| cell(car(0.24 * i as f64, 0.0))).collect();
        cells.iter().for_each(|c| assert!(c.step(&mut Push(0.0))));
        gather(&cells);
        let t = Instant::now();
        let boards: Vec<_> = cells.iter().enumerate().map(|(i, c)| board(c, if i % 2 == 0 { 0.05 } else { -0.05 }, 5000, false)).collect();
        boards.into_iter().for_each(|b| b.join().unwrap());
        println!("{n} cars that push each other: {:.1} us a millisecond", t.elapsed().as_secs_f64() * 1e6 / 5000.0);
    }
}
