//! Things that drive and fly, without any electronics on them.
use hh_sim::craft::*;
use hh_sim::devices::Env;
use hh_sim::rocket::Quat;
use hh_sim::strain::JointDef;

type V3 = [f64; 3];

/// Motors that push with a fixed torque, and servos at fixed angles.
#[derive(Default)]
struct Hands {
    torque: Vec<(u32, f64)>,
    servo: Vec<(u32, f64)>,
    speed: std::collections::HashMap<u32, f64>,
}

impl Drive for Hands {
    fn shaft(&mut self, part: u32) -> Option<(f64, f64, f64)> {
        self.torque.iter().find(|t| t.0 == part).map(|t| (t.1, 0.0, 1e-5))
    }
    fn turned(&mut self, part: u32, speed: f64) {
        self.speed.insert(part, speed);
    }
    fn servo(&mut self, part: u32) -> Option<f64> {
        self.servo.iter().find(|t| t.0 == part).map(|t| t.1)
    }
}

fn ground(kind: Ground) -> Solid {
    Solid { key: 1, shape: Shape::Plane, at: [0.0; 3], turn: Quat([0.0, 0.0, 0.0, 1.0]), vel: [0.0; 3], ground: kind }
}

fn piece(mass: f64, at: V3, size: V3) -> PieceDef {
    PieceDef { mass, at, size, turn: [0.0, 0.0, 0.0, 1.0] }
}

fn ball(piece: usize, at: V3) -> BallDef {
    BallDef { piece, at, r: 0.01, grip: 1.0, arm: None }
}

fn brick() -> CraftDef {
    let mut balls = Vec::new();
    for x in [-0.09, 0.09] {
        for z in [-0.04, 0.04] {
            for y in [-0.01, 0.01] {
                balls.push(ball(0, [x, y, z]));
            }
        }
    }
    CraftDef { pieces: vec![piece(0.5, [0.0; 3], [0.2, 0.04, 0.1])], balls, ..Default::default() }
}

fn tyre() -> TyreDef {
    TyreDef { grip: [0.95, 0.5, 0.55, 0.8, 0.2], roll: [0.02, 0.08, 0.06, 0.02, 0.02], bite: 9.0, spring: 25.0 }
}

/// Four wheels of 33 mm. Both back wheels sit on motor 1, the front ones are steered by servo 2.
fn car() -> CraftDef {
    let hub = |x: f64, z: f64| [x, 0.033, z];
    let wheel = |shaft: usize, at: V3| WheelDef { shaft, piece: 0, at, r: 0.033, w: 0.012, tyre: tyre() };
    CraftDef {
        pieces: vec![piece(1.0, [0.0, 0.05, 0.0], [0.12, 0.05, 0.22])],
        shafts: vec![
            ShaftDef { piece: 0, part: Some(1), axis: [-1.0, 0.0, 0.0], inertia: 8e-5, drag: 0.002, arm: None },
            ShaftDef { piece: 0, part: None, axis: [-1.0, 0.0, 0.0], inertia: 4e-5, drag: 0.0005, arm: Some(0) },
            ShaftDef { piece: 0, part: None, axis: [1.0, 0.0, 0.0], inertia: 4e-5, drag: 0.0005, arm: Some(1) },
        ],
        wheels: vec![wheel(0, hub(-0.08, 0.09)), wheel(0, hub(0.08, 0.09)), wheel(1, hub(-0.08, -0.09)), wheel(2, hub(0.08, -0.09))],
        arms: vec![
            ArmDef { part: 2, pivot: hub(-0.07, -0.09), axis: [0.0, 1.0, 0.0], ratio: 1.0, centre: 90.0, arm: None },
            ArmDef { part: 2, pivot: hub(0.07, -0.09), axis: [0.0, 1.0, 0.0], ratio: 1.0, centre: 90.0, arm: None },
        ],
        drag: [0.01, 0.02, 0.01],
        ..Default::default()
    }
}

fn run(c: &mut Craft, d: &mut dyn Drive, ms: usize) {
    for _ in 0..ms {
        c.step(d);
    }
}

#[test]
fn a_brick_falls_and_lies_still() {
    let mut c = Craft::new(brick());
    c.solids.push(ground(Ground::Hard));
    let (s, k) = (0.3f64.sin(), 0.3f64.cos());
    c.put([1.0, 0.5, 2.0], Quat([s, 0.0, 0.0, k]), [0.4, 0.0, 0.0], [0.0; 3]);
    run(&mut c, &mut Loose, 400);
    let hit = c.events().iter().find_map(|e| if let Happened::Bump(v) = e { Some(*v) } else { None }).unwrap();
    assert!((2.4..3.4).contains(&hit), "it fell half a metre: {hit}");
    run(&mut c, &mut Loose, 3000);
    assert!(c.still() > 500, "{:?} {:?}", c.vel, c.spin);
    let o = c.origin();
    // It may lie on any side, but it lies on it.
    assert!(o[1] > 0.018 && o[1] < 0.11, "{o:?}");
    run(&mut c, &mut Loose, 5000);
    let p = c.origin();
    assert!((0..3).all(|i| (o[i] - p[i]).abs() < 2e-4), "it creeps: {o:?} {p:?}");
    // Its sensors feel the ground push it up with one g.
    let e = c.env(&Env::default());
    let g = e.accel.iter().map(|a| a * a).sum::<f64>().sqrt();
    assert!((g - 1.0).abs() < 0.01, "{:?}", e.accel);
}

#[test]
fn a_slope_holds_it_or_does_not() {
    let slope = |deg: f64| {
        let a = deg.to_radians() / 2.0;
        let mut c = Craft::new(brick());
        let turn = Quat([0.0, 0.0, a.sin(), a.cos()]);
        c.solids.push(Solid { shape: Shape::Box([5.0, 0.1, 1.0]), turn, ..ground(Ground::Hard) });
        c.put(turn.rotate([0.0, 0.121, 0.0]), turn, [0.0; 3], [0.0; 3]);
        run(&mut c, &mut Loose, 1500);
        let l = turn.unrotate(c.origin());
        assert!((l[1] - 0.12).abs() < 0.002, "{l:?}");
        l[0].abs()
    };
    assert!(slope(24.0) < 0.002);
    let far = slope(38.0);
    // sin 38 - 0.55 cos 38 is 0.182 g for a second and a half.
    assert!((far - 2.0).abs() < 0.35, "{far}");
}

#[test]
fn a_car_drives_steers_and_stops() {
    let mut c = Craft::new(car());
    c.solids.push(ground(Ground::Hard));
    let mut h = Hands { torque: vec![(1, 0.0)], servo: vec![(2, 90.0)], ..Default::default() };
    run(&mut c, &mut h, 500);
    assert!(c.still() > 200, "it stands: {:?} {:?}", c.vel, c.spin);
    assert!((c.pressed().iter().sum::<f64>() - 9.81).abs() < 0.2, "{:?}", c.pressed());
    // 0.05 Nm on wheels of 33 mm is 1.5 N for a kilogram, less what rolling takes.
    h.torque[0].1 = 0.05;
    run(&mut c, &mut h, 1000);
    let v = -c.vel[2];
    assert!((1.0..1.45).contains(&v), "{:?}", c.vel);
    assert!((h.speed[&1] * 0.033 - v).abs() < 0.1, "the wheels roll: {} {v}", h.speed[&1]);
    // Wheels turned to the left: to the left it goes, on the circle that they give.
    h.servo[0].1 = 110.0;
    h.torque[0].1 = 0.012;
    run(&mut c, &mut h, 400);
    let (spin, v) = (c.spin[1], c.vel[0].hypot(c.vel[2]));
    let circle = v / spin;
    // Half a metre, and somewhat more: its back wheels sit on one axle and push it straight on.
    assert!((0.45..0.8).contains(&circle), "{circle}");
    // No push: it rolls to a stop, and stays there.
    h.torque[0].1 = 0.0;
    run(&mut c, &mut h, 9000);
    assert!(c.still() > 500, "{:?} {:?}", c.vel, c.shaft_speeds().collect::<Vec<_>>());
    assert!((c.origin()[1]).abs() < 0.003 && c.turn.rotate([0.0, 1.0, 0.0])[1] > 0.999);
}

#[test]
fn ground_makes_a_difference() {
    // Full power from a stand: the tyres give what the ground lets them.
    let sprint = |kind: Ground| {
        let mut c = Craft::new(car());
        c.solids.push(ground(kind));
        let mut h = Hands { torque: vec![(1, 0.0)], servo: vec![(2, 90.0)], ..Default::default() };
        run(&mut c, &mut h, 300);
        h.torque[0].1 = 0.3;
        run(&mut c, &mut h, 700);
        -c.vel[2]
    };
    let (hard, grass, gravel) = (sprint(Ground::Hard), sprint(Ground::Grass), sprint(Ground::Gravel));
    assert!(hard > 2.5 && grass < hard * 0.7 && gravel < hard * 0.75, "{hard} {grass} {gravel}");
    // A strip of concrete in the grass counts as concrete.
    let mut c = Craft::new(car());
    c.solids.push(ground(Ground::Grass));
    c.zones.push(Zone { x: 0.0, z: 0.0, hx: 1.0, hz: 20.0, yaw: 0.0, ring: 0.0, ground: Ground::Hard });
    let mut h = Hands { torque: vec![(1, 0.0)], servo: vec![(2, 90.0)], ..Default::default() };
    run(&mut c, &mut h, 300);
    h.torque[0].1 = 0.3;
    run(&mut c, &mut h, 700);
    assert!((-c.vel[2] - hard).abs() < 0.2, "{:?} {hard}", c.vel);
}

#[test]
fn a_car_runs_into_a_wall_and_over_a_step() {
    let mut c = Craft::new(car());
    c.solids.push(ground(Ground::Hard));
    c.solids.push(Solid { key: 2, shape: Shape::Box([1.0, 0.01, 0.5]), at: [0.0, 0.0, -1.0], ..ground(Ground::Wood) });
    c.solids.push(Solid { key: 3, shape: Shape::Box([1.0, 1.0, 0.1]), at: [0.0, 1.0, -3.0], ..ground(Ground::Hard) });
    let mut h = Hands { torque: vec![(1, 0.05)], servo: vec![(2, 90.0)], ..Default::default() };
    run(&mut c, &mut h, 1500);
    let o = c.origin();
    assert!(o[2] < -0.7 && o[1] > 0.007, "it climbs the step of 10 mm: {o:?}");
    run(&mut c, &mut h, 3000);
    let o = c.origin();
    assert!((o[2] + 2.9 - 0.123).abs() < 0.02, "its front wheels touch the wall: {o:?}");
    assert!(c.events().iter().any(|e| matches!(e, Happened::Bump(v) if *v > 1.0)));
}

#[test]
fn a_joint_holds_a_small_drop_and_breaks_in_a_deep_one() {
    // Two plates of 200 g, joined at their edge by two screws.
    let def = || {
        let mut d = CraftDef { pieces: vec![piece(0.2, [-0.05, 0.0, 0.0], [0.1, 0.004, 0.1]), piece(0.2, [0.05, 0.0, 0.0], [0.1, 0.004, 0.1])], ..Default::default() };
        for z in [-0.03, 0.03] {
            d.joints.push(JointDef { a: 0, b: 1, at: [0.0, 0.0, z], out: [0.0, 1.0, 0.0], pull: 300.0, shear: 400.0, bend: 1.2, wide: 0.003 });
        }
        for (p, x) in [(0, -0.09), (1, 0.09)] {
            d.balls.extend([-0.04, 0.04].map(|z| ball(p, [x, 0.0, z])));
        }
        d
    };
    let drop = |h: f64| {
        let mut c = Craft::new(def());
        c.solids.push(ground(Ground::Hard));
        c.put([0.0, h, 0.0], Quat([0.0, 0.0, 0.0, 1.0]), [0.0; 3], [0.0; 3]);
        run(&mut c, &mut Loose, 1500);
        (c.events().iter().any(|e| matches!(e, Happened::Broke(_))), c.worst()[0])
    };
    let (low, high) = (drop(0.02), drop(1.5));
    assert!(!low.0 && low.1 > 0.01 && low.1 < 0.6, "{low:?}");
    assert!(high.0, "{high:?}");
}

#[test]
fn propellers_push_like_real_ones() {
    // A 10 x 4.5 inch propeller at 6000 turns a minute lifts some 700 g and takes 0.09 Nm.
    let p = PropDef { shaft: 0, piece: 0, at: [0.0; 3], d: 0.254, pitch: 0.114, hand: 1.0 };
    let (t, q) = blow(&p, 100.0 * std::f64::consts::TAU, 0.0);
    assert!((3.5..5.5).contains(&t) && (0.05..0.11).contains(&q), "{t} {q}");
    // Fast ahead it pulls less, and turned the other way it pushes back.
    assert!(blow(&p, 628.0, 8.0).0 < t * 0.6);
    assert!(blow(&p, -628.0, 0.0).0 < 0.0);
    let mirror = PropDef { hand: -1.0, ..p.clone() };
    assert!((blow(&mirror, -628.3, 0.0).0 - t).abs() < 0.01 && blow(&mirror, -628.3, 0.0).1 < 0.0);
}

#[test]
fn an_oval_track_is_gravel_all_along_and_nothing_inside() {
    let zone = Zone { x: 0.0, z: 48.0, hx: 22.0, hz: 2.0, yaw: 0.0, ring: 8.0, ground: Ground::Gravel };
    for (p, on) in [([0.0, 40.0], true), ([-22.0, 41.5], true), ([10.0, 56.9], true), ([30.0, 48.0], true), ([-30.0, 50.0], true), ([0.0, 48.0], false), ([0.0, 37.5], false), ([33.0, 48.0], false), ([29.0, 41.0], true), ([31.0, 39.0], false)] {
        assert_eq!(zone.holds([p[0], 0.0, p[1]]), on, "{p:?}");
    }
}
