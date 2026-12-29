//! Craft that hit each other: what one of them loses, the other one gets.
use hh_sim::craft::clash::{Memory, step_all};
use hh_sim::craft::*;
use hh_sim::rocket::Quat;
use hh_sim::strain::JointDef;

type V3 = [f64; 3];
const STRAIGHT: Quat = Quat([0.0, 0.0, 0.0, 1.0]);

/// Motors that push with a fixed torque until they turn too fast, and servos at fixed angles.
#[derive(Default, Clone)]
struct Hands {
    torque: Vec<(u32, f64)>,
    servo: Vec<(u32, f64)>,
    strained: f64,
}

impl Drive for Hands {
    fn shaft(&mut self, part: u32) -> Option<(f64, f64, f64)> {
        self.torque.iter().find(|t| t.0 == part).map(|t| (t.1, 0.0, 1e-5))
    }
    fn turned(&mut self, _: u32, _: f64) {}
    fn servo(&mut self, part: u32) -> Option<f64> {
        self.servo.iter().find(|t| t.0 == part).map(|t| t.1)
    }
    fn strained(&mut self, _: u32, torque: f64) {
        self.strained = torque;
    }
}

fn length(v: V3) -> f64 {
    v.iter().map(|x| x * x).sum::<f64>().sqrt()
}

fn less(a: V3, b: V3) -> V3 {
    [a[0] - b[0], a[1] - b[1], a[2] - b[2]]
}

fn both(a: V3, b: V3) -> V3 {
    [a[0] + b[0], a[1] + b[1], a[2] + b[2]]
}

fn ground() -> Solid {
    Solid { key: 1, shape: Shape::Plane, at: [0.0; 3], turn: STRAIGHT, vel: [0.0; 3], ground: Ground::Hard }
}

fn turned(axis: V3, deg: f64) -> Quat {
    let (s, c) = (deg.to_radians() / 2.0).sin_cos();
    Quat([axis[0] * s, axis[1] * s, axis[2] * s, c])
}

/// A block that can stand on the ground.
fn block(mass: f64, size: V3) -> CraftDef {
    let mut balls = Vec::new();
    for i in 0..8 {
        let at = [0, 1, 2].map(|k| (size[k] / 2.0 - 0.002) * if i >> k & 1 == 1 { 1.0 } else { -1.0 });
        balls.push(BallDef { piece: 0, at, r: 0.002, grip: 1.0, arm: None });
    }
    CraftDef { pieces: vec![PieceDef { mass, at: [0.0; 3], size, ..Default::default() }], balls, ..Default::default() }
}

/// 250 g of steel, 160 mm long, on a motor in front of a small body. It turns on an upright shaft.
fn spinner() -> CraftDef {
    CraftDef {
        pieces: vec![
            PieceDef { mass: 1.0, at: [0.0; 3], size: [0.16, 0.05, 0.16], ..Default::default() },
            PieceDef { mass: 0.25, at: [0.0, 0.0, -0.1], size: [0.16, 0.006, 0.025], solid: false, ..Default::default() },
        ],
        shafts: vec![ShaftDef { piece: 0, part: Some(1), axis: [0.0, 1.0, 0.0], inertia: 0.25 * 0.16 * 0.16 / 12.0, drag: 0.0, arm: None }],
        blades: vec![BladeDef {
            shaft: 0, piece: 1, at: [0.0, 0.0, -0.1], r: 0.081, wide: 0.003, bite: 0.5, heavy: 0.0, off: [0.0; 3], stops: None, drag: 0.0,
            boxes: vec![BoxDef { at: [0.04, 0.0, 0.0], size: [0.08, 0.006, 0.025], turn: STRAIGHT.0 }, BoxDef { at: [-0.04, 0.0, 0.0], size: [0.08, 0.006, 0.025], turn: STRAIGHT.0 }],
        }],
        ..Default::default()
    }
}

/// Two craft and what drives them.
struct Pair {
    a: Craft,
    b: Craft,
    left: Hands,
    right: Hands,
    memory: Memory,
}

impl Pair {
    fn new(a: CraftDef, b: CraftDef) -> Self {
        Self { a: Craft::new(a), b: Craft::new(b), left: Hands::default(), right: Hands::default(), memory: Memory::default() }
    }

    fn on_ground(mut self) -> Self {
        self.a.solids.push(ground());
        self.b.solids.push(ground());
        self
    }

    fn step(&mut self) {
        step_all(&mut [&mut self.a, &mut self.b], &mut [&mut self.left, &mut self.right], &mut self.memory);
    }

    fn run(&mut self, ms: usize) {
        (0..ms).for_each(|_| self.step());
    }

    /// Momentum, and its turning about the point where the weight of both has its middle.
    fn all(&self) -> (V3, V3) {
        let whole = self.a.mass + self.b.mass;
        let middle = [0, 1, 2].map(|i| (self.a.at[i] * self.a.mass + self.b.at[i] * self.b.mass) / whole);
        let ((p, l), (q, m)) = (self.a.momentum(middle), self.b.momentum(middle));
        (both(p, q), both(l, m))
    }

    /// Lets them fall together, and checks in every millisecond that nothing but gravity changes what they have
    /// in common, and that no energy comes from nowhere. Returns the share of energy that is left.
    fn meet(&mut self, ms: usize) -> f64 {
        let (p0, l0) = self.all();
        let heavy = self.a.mass + self.b.mass;
        let (e0, big) = (self.a.energy() + self.b.energy(), length(p0).max(1.0));
        let mut e = e0;
        let rubber = self.a.def.wheels.len() + self.b.def.wheels.len() > 0;
        let both_ways = self.a.mass * length(self.a.vel) + self.b.mass * length(self.b.vel);
        for t in 1..=ms {
            self.step();
            let fallen = 9.81 * t as f64 * DT;
            let (mut p, l) = self.all();
            p[1] += heavy * fallen;
            assert!(length(less(p, p0)) < 1e-9 * big, "momentum after {t} ms: {p0:?} became {p:?}");
            // Moving them apart when they are in each other shifts where they are by some millimetres. That is the
            // only thing that changes it: without that step the allowance can be five times less.
            let near = 0.01 * both_ways;
            assert!(length(less(l, l0)) < 0.002 * length(l0) + near + 1e-9, "turning after {t} ms: {l0:?} became {l:?}");
            // As seen by somebody who falls along with them.
            let see = |c: &Craft| c.energy() + 0.5 * c.mass * (length(both(c.vel, [0.0, fallen, 0.0])).powi(2) - length(c.vel).powi(2));
            let now = see(&self.a) + see(&self.b);
            // A tyre that was pressed in gives some of it back.
            let most = if rubber { e0 } else { e };
            assert!(now < most * 1.002 + 1e-6, "energy after {t} ms: {e} became {now}");
            e = now;
        }
        e / e0
    }
}

#[test]
fn two_blocks_meet_head_on_and_go_on_together() {
    let mut p = Pair::new(block(1.0, [0.1, 0.05, 0.1]), block(1.0, [0.1, 0.05, 0.1]));
    p.a.put([-0.2, 1.0, 0.0], STRAIGHT, [3.0, 0.0, 0.0], [0.0; 3]);
    p.b.put([0.2, 1.0, 0.0], STRAIGHT, [-1.0, 0.0, 0.0], [0.0; 3]);
    let left = p.meet(150);
    // 3 against 1 with the same weight: 1 m/s for both, and (0.5 * 4) of 5 joules is left.
    assert!((p.a.vel[0] - 1.0).abs() < 0.01 && (p.b.vel[0] - 1.0).abs() < 0.01, "{:?} {:?}", p.a.vel, p.b.vel);
    assert!((left - 0.2).abs() < 0.01, "{left}");
    assert!((p.b.at[0] - p.a.at[0] - 0.1).abs() < 5e-4, "they touch: {}", p.b.at[0] - p.a.at[0]);
    let hits: Vec<_> = p.a.events().into_iter().filter_map(|e| if let Happened::Hit { speed, .. } = e { Some(speed) } else { None }).collect();
    assert!(hits.len() == 1 && (hits[0] - 4.0).abs() < 0.05, "{hits:?}");
}

#[test]
fn an_angle_is_hit_where_it_is_and_not_in_its_empty_corner() {
    // An L from the side: a floor 10 cm long, and a wall at its far end. Something flies in above the floor.
    let mut angle = block(1.0, [0.1, 0.1, 0.1]);
    angle.pieces[0].blocks = vec![([0.0, -0.045, 0.0], [0.1, 0.01, 0.1]), ([0.045, 0.005, 0.0], [0.01, 0.09, 0.1])];
    let full = block(1.0, [0.1, 0.1, 0.1]);
    let stops = |on: CraftDef| {
        let mut p = Pair::new(block(0.2, [0.02, 0.02, 0.02]), on);
        p.a.put([-0.2, 1.01, 0.0], STRAIGHT, [2.0, 0.0, 0.0], [0.0; 3]);
        p.b.put([0.0, 1.0, 0.0], STRAIGHT, [0.0; 3], [0.0; 3]);
        let mut near = f64::MIN;
        for _ in 0..200 {
            p.run(1);
            near = near.max(p.a.at[0] - p.b.at[0]);
        }
        near
    };
    let (whole, real) = (stops(full), stops(angle));
    assert!((whole + 0.06).abs() < 0.002, "a full box stops it outside: {whole}");
    assert!((real - 0.03).abs() < 0.002, "the angle lets it in as far as its wall: {real}");
}

#[test]
fn a_heavy_one_hardly_notices_a_light_one() {
    let mut p = Pair::new(block(5.0, [0.2, 0.1, 0.2]), block(0.1, [0.05, 0.05, 0.05]));
    p.a.put([-0.3, 1.0, 0.0], STRAIGHT, [4.0, 0.0, 0.0], [0.0; 3]);
    p.b.put([0.0, 1.0, 0.0], STRAIGHT, [0.0; 3], [0.0; 3]);
    p.meet(120);
    let v = 5.0 * 4.0 / 5.1;
    assert!((p.a.vel[0] - v).abs() < 0.01 && (p.b.vel[0] - v).abs() < 0.02, "{:?} {:?}", p.a.vel, p.b.vel);
}

#[test]
fn a_blow_off_the_middle_turns_both() {
    let mut p = Pair::new(block(1.0, [0.2, 0.05, 0.05]), block(1.5, [0.05, 0.05, 0.3]));
    p.a.put([-0.2, 1.0, 0.1], turned([0.0, 1.0, 0.0], 20.0), [5.0, 0.0, 0.0], [0.0, 0.0, 3.0]);
    p.b.put([0.05, 1.0, 0.0], turned([0.0, 0.0, 1.0], 10.0), [0.0; 3], [0.5, 0.0, 0.0]);
    let left = p.meet(150);
    assert!(p.b.spin[1].abs() > 2.0 && p.b.vel[0] > 0.5, "{:?} {:?}", p.b.spin, p.b.vel);
    assert!((0.2..0.98).contains(&left), "{left}");
}

#[test]
fn nothing_slips_through_a_thin_plate() {
    for speed in [2.0, 7.0, 15.0, 40.0] {
        for tilt in [0.0, 12.0, 45.0] {
            for off in [0.0, 0.0007, 0.031] {
                // A plate of 3 mm on edge against one that stands across, and one flat on.
                let mut p = Pair::new(block(0.3, [0.1, 0.003, 0.1]), block(0.3, [0.003, 0.2, 0.2]));
                p.a.put([-0.25 - off, 1.0 + off, 0.0], turned([1.0, 0.0, 0.0], tilt), [speed, 0.0, 0.0], [0.0; 3]);
                p.b.put([0.0, 1.0, 0.0], STRAIGHT, [0.0; 3], [0.0; 3]);
                let ms = (0.3 / speed / DT) as usize + 5;
                p.run(ms);
                assert!(p.a.vel[0] < p.b.vel[0] + speed * 0.7 && p.b.vel[0] > speed * 0.2, "{speed} m/s at {tilt}, {off}: {:?} {:?}", p.a.vel, p.b.vel);
                assert!(p.a.at[0] < p.b.at[0], "{speed} m/s at {tilt}, {off}: it went through");
            }
        }
    }
}

#[test]
fn a_spinner_gives_away_what_the_other_one_gets() {
    let blow = |turns: f64, closing: f64, side: f64| {
        let mut p = Pair::new(spinner(), block(1.0, [0.12, 0.06, 0.12]));
        p.a.put([0.0, 1.0, 0.0], STRAIGHT, [0.0; 3], [0.0; 3]);
        p.b.put([side, 1.0, -0.1 - 0.081 - 0.06 - 0.004], STRAIGHT, [0.0, 0.0, closing], [0.0; 3]);
        // Up to speed, in the air and without a push on its frame.
        p.a.whirl(0, turns);
        let before = p.a.shaft_speeds().next().unwrap();
        p.meet(40);
        (before, p)
    };
    let (before, p) = blow(900.0, 3.0, 0.03);
    let after = p.a.shaft_speeds().next().unwrap();
    let inertia = 0.25 * 0.16 * 0.16 / 12.0;
    let lost = 0.5 * inertia * (before * before - after * after);
    let got = 0.5 * length(p.b.vel).powi(2);
    println!("the bar goes from {before:.0} to {after:.0} rad/s and loses {lost:.0} J; the other one flies off with {:.1} m/s, its own frame with {:.1}", length(less(p.b.vel, [0.0, -0.39, 0.0])), length(less(p.a.vel, [0.0, -0.39, 0.0])));
    assert!(after < before * 0.9 && after > 0.0, "{before} {after}");
    assert!(got > 5.0 && got < lost, "{got} of {lost}");
    // It is thrown to the side that the bar goes to there, and its own frame to the other.
    assert!(p.b.vel[0] * p.a.vel[0] < 0.0, "{:?} {:?}", p.b.vel, p.a.vel);
    // Slowly turned it does little.
    let (_, slow) = blow(60.0, 3.0, 0.03);
    assert!(length(less(slow.b.vel, [0.0, -0.39, 3.0])) < 4.0, "{:?}", slow.b.vel);
}

#[test]
fn two_spinners_meet() {
    let mut p = Pair::new(spinner(), spinner());
    p.a.put([0.0, 1.0, 0.0], STRAIGHT, [0.0, 0.0, -2.0], [0.0; 3]);
    p.b.put([0.03, 1.0, -0.37], turned([0.0, 1.0, 0.0], 180.0), [0.0; 3], [0.0; 3]);
    p.a.whirl(0, 700.0);
    p.b.whirl(0, 700.0);
    let left = p.meet(60);
    assert!(left < 0.95, "{left}");
    let speeds = [p.a.shaft_speeds().next().unwrap(), p.b.shaft_speeds().next().unwrap()];
    assert!(speeds.iter().all(|s| *s < 690.0), "{speeds:?}");
}

#[test]
fn one_lies_on_top_of_the_other() {
    let mut p = Pair::new(block(1.0, [0.2, 0.05, 0.2]), block(3.0, [0.15, 0.05, 0.15])).on_ground();
    p.a.put([0.0, 0.025, 0.0], STRAIGHT, [0.0; 3], [0.0; 3]);
    p.b.put([0.02, 0.09, 0.0], STRAIGHT, [0.0; 3], [0.0; 3]);
    p.run(1500);
    let (a, b) = (p.a.at, p.b.at);
    assert!((b[1] - 0.075).abs() < 0.002, "{b:?}");
    p.run(5000);
    assert!(length(less(a, p.a.at)) < 1e-3 && length(less(b, p.b.at)) < 1e-3, "they creep: {a:?} {:?}, {b:?} {:?}", p.a.at, p.b.at);
    assert!(length(p.b.vel) < 0.005 && length(p.b.spin) < 0.05, "{:?} {:?}", p.b.vel, p.b.spin);
    assert!(p.a.still() > 1000 && p.b.still() > 1000, "{} {}", p.a.still(), p.b.still());
}

#[test]
fn a_pile_of_three_stands() {
    let mut all: Vec<Craft> = (0..3).map(|i| {
        let mut c = Craft::new(block([2.0, 0.5, 1.5][i], [0.12, 0.04, 0.12]));
        c.solids.push(ground());
        c.put([0.004 * i as f64, 0.02 + 0.045 * i as f64, 0.0], turned([0.0, 1.0, 0.0], 25.0 * i as f64), [0.0; 3], [0.0; 3]);
        c
    }).collect();
    let mut memory = Memory::default();
    for _ in 0..4000 {
        let mut hands = [Hands::default(), Hands::default(), Hands::default()];
        let mut drives: Vec<&mut dyn Drive> = hands.iter_mut().map(|h| h as &mut dyn Drive).collect();
        let mut them: Vec<&mut Craft> = all.iter_mut().collect();
        step_all(&mut them, &mut drives, &mut memory);
    }
    for (i, c) in all.iter().enumerate() {
        assert!((c.at[1] - 0.02 - 0.04 * i as f64).abs() < 0.002 && length(c.vel) < 0.01, "{i}: {:?} {:?}", c.at, c.vel);
    }
}

fn tyre() -> TyreDef {
    TyreDef { grip: [0.95, 0.5, 0.55, 0.8, 0.2], roll: [0.02, 0.08, 0.06, 0.02, 0.02], bite: 9.0, spring: 25.0 }
}

/// Four driven wheels under a box. With a wedge in front it gets under things.
fn car(mass: f64, wedge: bool) -> CraftDef {
    let wheel = |shaft: usize, at: V3| WheelDef { shaft, piece: 0, at, r: 0.033, w: 0.012, tyre: tyre() };
    let mut d = CraftDef {
        pieces: vec![PieceDef { mass, at: [0.0, 0.045, 0.0], size: [0.12, 0.05, 0.22], ..Default::default() }],
        shafts: [0.09, -0.09].map(|_| ShaftDef { piece: 0, part: Some(1), axis: [-1.0, 0.0, 0.0], inertia: 8e-5, drag: 0.002, arm: None }).to_vec(),
        wheels: vec![wheel(0, [-0.08, 0.033, 0.09]), wheel(0, [0.08, 0.033, 0.09]), wheel(1, [-0.08, 0.033, -0.09]), wheel(1, [0.08, 0.033, -0.09])],
        ..Default::default()
    };
    if wedge {
        // 100 mm long and 20 degrees steep, its edge just above the ground.
        let q = turned([1.0, 0.0, 0.0], -20.0);
        d.pieces.push(PieceDef { mass: 0.1, at: [0.0, 0.0195, -0.155], size: [0.12, 0.002, 0.1], turn: q.0, grip: 0.5, ..Default::default() });
    }
    d
}

#[test]
fn a_car_pushes_another_one_away() {
    let mut p = Pair::new(car(1.0, false), car(1.0, false)).on_ground();
    p.a.put([0.0; 3], STRAIGHT, [0.0; 3], [0.0; 3]);
    p.b.put([0.0, 0.0, -0.6], turned([0.0, 1.0, 0.0], 90.0), [0.0; 3], [0.0; 3]);
    p.left.torque = vec![(1, 0.06)];
    p.run(1500);
    // Two motors with 0.06 Nm on wheels of 33 mm: 3.6 N against tyres that hold 9.
    let stands = p.b.at;
    assert!(stands[2] > -0.8 && stands[2] < -0.55, "a car across it is hard to push: {stands:?}");
    assert!(p.a.at[2] > stands[2] + 0.1, "and it stays in front of it: {:?} {stands:?}", p.a.at);
    // The same car, with its wheels the way it goes.
    let mut p = Pair::new(car(1.0, false), car(1.0, false)).on_ground();
    p.a.put([0.0; 3], STRAIGHT, [0.0; 3], [0.0; 3]);
    p.b.put([0.0, 0.0, -0.4], STRAIGHT, [0.0; 3], [0.0; 3]);
    p.left.torque = vec![(1, 0.06)];
    p.run(1500);
    assert!(p.b.at[2] < -1.2 && (p.a.vel[2] - p.b.vel[2]).abs() < 0.1, "{:?} {:?} {:?}", p.b.at, p.a.vel, p.b.vel);
}

#[test]
fn a_wedge_lifts_what_it_runs_under() {
    let mut p = Pair::new(car(1.5, true), block(0.8, [0.14, 0.05, 0.14])).on_ground();
    p.a.put([0.0; 3], STRAIGHT, [0.0, 0.0, -2.5], [0.0; 3]);
    // Its floor is 12 mm above the ground, as that of a car would be.
    p.b.def.balls.iter_mut().for_each(|b| b.r = 0.014);
    p.b.put([0.0, 0.037, -0.45], STRAIGHT, [0.0; 3], [0.0; 3]);
    p.left.torque = vec![(1, 0.1)];
    let mut high = 0.0f64;
    for _ in 0..600 {
        p.step();
        high = high.max(p.b.at[1]);
    }
    assert!(high > 0.055, "{high}");
}

/// An arm of 100 mm in front of a box, on a servo.
fn lifter(strength: f64) -> CraftDef {
    let mut d = block(2.0, [0.14, 0.05, 0.2]);
    d.pieces.push(PieceDef { mass: 0.05, at: [0.0, -0.0185, -0.16], size: [0.08, 0.003, 0.1], arm: Some(0), grip: 0.6, ..Default::default() });
    d.arms = vec![ArmDef { part: 2, pivot: [0.0, -0.0185, -0.11], axis: [1.0, 0.0, 0.0], strength: Some(strength), inertia: 2e-4, ..Default::default() }];
    d
}

#[test]
fn a_lifter_lifts_what_its_servo_can() {
    let lift = |strength: f64, mass: f64| {
        let mut p = Pair::new(lifter(strength), block(mass, [0.1, 0.05, 0.1])).on_ground();
        p.a.put([0.0, 0.025, 0.0], STRAIGHT, [0.0; 3], [0.0; 3]);
        // It lies on the fork.
        p.b.put([0.0, 0.034, -0.165], STRAIGHT, [0.0; 3], [0.0; 3]);
        p.left.servo = vec![(2, 90.0)];
        p.run(300);
        let low = p.b.at[1];
        for i in 0..400 {
            p.left.servo[0].1 = 90.0 + (i as f64 * 0.2).min(35.0);
            p.step();
        }
        let held = p.left.strained.abs();
        (p.b.at[1] - low, p.a.arm_angles().next().unwrap(), held)
    };
    // 0.6 kg some 55 mm from the pivot want 0.33 Nm.
    let strong = lift(2.0, 0.6);
    assert!(strong.0 > 0.02 && strong.1 > 0.5 && (0.1..1.0).contains(&strong.2), "{strong:?}");
    let weak = lift(0.15, 0.6);
    assert!(weak.0 < 0.008 && weak.1 < 0.2 && weak.2 <= 0.1501, "{weak:?}");
}

#[test]
fn a_hammer_swings_over_and_down() {
    let mut d = car(1.2, false);
    // 100 g at the end of an arm of 150 mm, lying back.
    d.pieces.push(PieceDef { mass: 0.1, at: [0.0, 0.09, 0.14], size: [0.03, 0.03, 0.03], solid: false, ..Default::default() });
    d.shafts.push(ShaftDef { piece: 0, part: Some(3), axis: [-1.0, 0.0, 0.0], inertia: 0.1 * 0.15 * 0.15, drag: 0.01, arm: None });
    d.blades.push(BladeDef {
        shaft: 2, piece: 1, at: [0.0, 0.09, -0.01], r: 0.17, wide: 0.015, bite: 0.5, heavy: 0.1, off: [0.0, 0.0, 0.15], stops: Some([-0.05, 3.9]), drag: 0.0,
        boxes: vec![BoxDef { at: [0.0, 0.0, 0.15], size: [0.03, 0.03, 0.03], turn: STRAIGHT.0 }],
    });
    let mut p = Pair::new(d, block(1.0, [0.14, 0.05, 0.14])).on_ground();
    p.a.put([0.0; 3], STRAIGHT, [0.0; 3], [0.0; 3]);
    // It rears up and rolls back a little while it swings, as a real one does.
    p.b.put([0.0, 0.025, -0.198], STRAIGHT, [0.0; 3], [0.0; 3]);
    p.left.torque = vec![(1, 0.0), (3, 0.0)];
    p.run(400);
    assert!(p.a.blade_angles().next().unwrap().abs() < 0.08, "it rests: {:?}", p.a.blade_angles().next());
    p.left.torque[1].1 = 1.0;
    let mut blow = 0.0f64;
    for _ in 0..500 {
        p.step();
        for e in p.b.events() {
            if let Happened::Hit { push, blade: true, .. } = e {
                blow = blow.max(push);
            }
        }
    }
    // 1 Nm over half a turn is 3 J, which 100 g carry at 7 m/s.
    assert!((0.3..1.6).contains(&blow), "{blow}");
    let angle = p.a.blade_angles().next().unwrap();
    assert!((2.6..3.92).contains(&angle), "it stays down in front, on its stop at most: {angle}");
    p.left.torque[1].1 = -0.4;
    p.run(700);
    assert!(p.a.blade_angles().next().unwrap() < 0.3, "and goes back");
    assert!(length(p.a.vel) < 0.3, "{:?}", p.a.vel);
}

#[test]
fn a_hard_blow_breaks_a_joint_and_a_soft_one_does_not() {
    let hit = |turns: f64| {
        let mut d = block(0.6, [0.12, 0.06, 0.12]);
        d.pieces.push(PieceDef { mass: 0.1, at: [0.0, 0.0, 0.065], size: [0.12, 0.06, 0.01], ..Default::default() });
        for x in [-0.04, 0.04] {
            d.joints.push(JointDef { a: 0, b: 1, at: [x, 0.0, 0.06], out: [0.0, 0.0, 1.0], pull: 400.0, shear: 500.0, bend: 1.6, wide: 0.003 });
        }
        let mut p = Pair::new(spinner(), d);
        p.a.put([0.0, 1.0, 0.0], STRAIGHT, [0.0; 3], [0.0; 3]);
        p.b.put([0.075, 1.0, -0.1 - 0.05 - 0.07], STRAIGHT, [0.0, 0.0, 2.0], [0.0; 3]);
        p.a.whirl(0, turns);
        p.run(60);
        (p.b.events().iter().any(|e| matches!(e, Happened::Broke(_))), p.b.worst().iter().copied().fold(0.0, f64::max))
    };
    let (hard, soft) = (hit(1100.0), hit(100.0));
    assert!(hard.0, "{hard:?}");
    assert!(!soft.0 && soft.1 > 0.02, "{soft:?}");
}

#[test]
fn a_floor_has_a_hole_that_things_fall_into() {
    let floor = Solid { key: 5, shape: Shape::Floor([1.5, 0.2, 1.5], [0.8, 0.8, 0.25, 0.25]), at: [0.0, 0.4, 0.0], turn: STRAIGHT, vel: [0.0; 3], ground: Ground::Wood };
    let mut c = Craft::new(block(1.0, [0.1, 0.05, 0.1]));
    c.solids = vec![ground(), floor];
    c.put([0.0, 0.43, 0.0], STRAIGHT, [0.0; 3], [0.0; 3]);
    let mut still = Hands::default();
    (0..500).for_each(|_| c.step(&mut still));
    assert!((c.at[1] - 0.425).abs() < 0.001, "{:?}", c.at);
    // Pushed into the hole it falls down to the ground, and stays between its walls.
    c.put([0.4, 0.43, 0.8], STRAIGHT, [2.4, 0.0, 0.0], [0.0; 3]);
    (0..2500).for_each(|_| c.step(&mut still));
    assert!(c.at[1] < 0.1 && (0.55..1.05).contains(&c.at[0]), "{:?}", c.at);
    // Off the edge it falls as well.
    c.put([1.3, 0.43, 0.0], STRAIGHT, [2.0, 0.0, 0.0], [0.0; 3]);
    (0..1500).for_each(|_| c.step(&mut still));
    assert!(c.at[1] < 0.1 && c.at[0] > 1.5, "{:?}", c.at);
}

/// Numbers that look random and are the same every time.
struct Dice(u64);

impl Dice {
    fn roll(&mut self, lo: f64, hi: f64) -> f64 {
        self.0 = self.0.wrapping_mul(6364136223846793005).wrapping_add(1442695040888963407);
        lo + (hi - lo) * ((self.0 >> 33) as f64 / (1u64 << 31) as f64)
    }
    fn any(&mut self, most: f64) -> V3 {
        [0; 3].map(|_| self.roll(-most, most))
    }
    fn turn(&mut self) -> Quat {
        let v = self.any(1.0);
        let l = length(v).max(1e-3);
        turned(v.map(|x| x / l), self.roll(0.0, 180.0))
    }
}

#[test]
fn whatever_meets_nothing_is_won_or_lost() {
    let (mut met, mut bad) = (0, 0);
    for seed in 0..2000 {
        let mut d = Dice(seed * 7919 + 1);
        let one = |d: &mut Dice| match (d.roll(0.0, 3.0) as usize, d.roll(0.2, 4.0)) {
            (0, _) => spinner(),
            (1, m) => car(m, true),
            (_, m) => block(m, [0; 3].map(|_| d.roll(0.004, 0.25))),
        };
        let mut p = Pair::new(one(&mut d), one(&mut d));
        let (at, turn, spin) = (d.any(0.3), d.turn(), d.any(15.0));
        // From just out of reach towards the other one, a little off its middle.
        let (off, fast) = (d.any(0.04), d.roll(1.0, 12.0));
        let far = (p.a.reach() + p.b.reach()) / length(at).max(1e-3);
        let from = both(at.map(|x| x * far), [0.0, 50.0, 0.0]);
        p.a.put(from, turn, both(at.map(|x| -x / length(at).max(1e-3) * fast), off.map(|x| x * 10.0)), spin);
        let (turn, spin) = (d.turn(), d.any(15.0));
        p.b.put([0.0, 50.0, 0.0], turn, [0.0; 3], spin);
        for c in [&mut p.a, &mut p.b] {
            if c.blade_angles().count() > 0 {
                c.whirl(0, d.roll(-900.0, 900.0));
            }
        }
        let before = p.b.vel;
        if let Err(e) = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| p.meet(120))) {
            println!("{seed} {e:?}");
            bad += 1;
        }
        met += (length(less(p.b.vel, both(before, [0.0, -9.81 * 0.12, 0.0]))) > 0.05) as usize;
    }
    assert!(bad == 0 && met > 1000, "{bad} went wrong, {met} of them met");
}
