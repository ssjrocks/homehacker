//! Marbles on rails, in funnels, on belts and on catapults.
use hh_sim::craft::marbles::{BeamDef, EyeDef, Form, Marble, RunDef, SpringDef, TrackDef};
use hh_sim::craft::*;
use hh_sim::rocket::Quat;

type V3 = [f64; 3];
const STRAIGHT: Quat = Quat([0.0, 0.0, 0.0, 1.0]);
const R: f64 = 0.008;
const GLASS: f64 = 0.0054;
const UP: V3 = [0.0, 1.0, 0.0];

/// A motor, a servo, and what the sensors saw.
#[derive(Default)]
struct Hands {
    torque: f64,
    servo: Option<f64>,
    beam: f64,
    eye: [f64; 4],
}

impl Drive for Hands {
    fn shaft(&mut self, _: u32) -> Option<(f64, f64, f64)> {
        Some((self.torque, 0.0, 1e-5))
    }
    fn turned(&mut self, _: u32, _: f64) {}
    fn servo(&mut self, _: u32) -> Option<f64> {
        self.servo
    }
    fn sees(&mut self, part: u32, what: [f64; 4]) {
        if part == 1 { self.beam = what[0] } else { self.eye = what }
    }
}

fn length(v: V3) -> f64 {
    v.iter().map(|x| x * x).sum::<f64>().sqrt()
}

fn track(form: Form) -> TrackDef {
    TrackDef { piece: 0, arm: None, spring: None, grip: 0.25, bounce: 0.35, form }
}

/// A heavy block on the ground, with things on it.
fn bench(run: RunDef, shafts: Vec<ShaftDef>, mass: f64) -> Craft {
    let size = [0.4, 0.02, 0.4];
    let balls = (0..8).map(|i| BallDef { piece: 0, at: [0, 1, 2].map(|k| (size[k] / 2.0 - 0.002) * if i >> k & 1 == 1 { 1.0 } else { -1.0 }), r: 0.002, grip: 1.0, arm: None }).collect();
    let mut c = Craft::new(CraftDef { pieces: vec![PieceDef { mass, size, ..Default::default() }], balls, shafts, run, ..Default::default() });
    c.solids = vec![Solid { key: 1, shape: Shape::Plane, at: [0.0; 3], turn: STRAIGHT, vel: [0.0; 3], ground: Ground::Hard }];
    c.put([0.0, 0.01, 0.0], STRAIGHT, [0.0; 3], [0.0; 3]);
    c
}

fn drop_(c: &mut Craft, id: u32, at: V3) {
    c.run.marbles.push(Marble::new(id, R, GLASS, [1.0, 0.1, 0.1], at, [0.0; 3]));
}

/// Two rods 10 mm apart that start at `a` and end at `b`, with one on either side.
fn rail(a: V3, b: V3) -> Vec<TrackDef> {
    [(-0.005, 0.0), (0.005, 0.0), (-0.0105, 0.0085), (0.0105, 0.0085)].map(|(x, y)| track(Form::Rod { a: [a[0] + x, a[1] + y, a[2]], b: [b[0] + x, b[1] + y, b[2]], r: 0.0015 })).to_vec()
}

#[test]
fn a_marble_rolls_down_a_plank_as_the_books_say() {
    // A solid ball that rolls gets 5/7 of what one gets that slides. Two rods let it down between them, so it
    // turns faster for its way and is slower.
    let slope: f64 = 0.1;
    let (s, k) = slope.atan().sin_cos();
    let run = RunDef { tracks: vec![track(Form::Box { at: [0.0, 0.1, 0.0], size: [0.1, 0.01, 2.0], turn: [(slope.atan() / 2.0).sin(), 0.0, 0.0, (slope.atan() / 2.0).cos()] })], ..Default::default() };
    let mut c = bench(run, vec![], 2.0);
    drop_(&mut c, 1, [0.0, 0.11 + 0.8 * s + (0.005 + R) * k, -0.8 * k]);
    let from = c.run.marbles[0].at;
    let mut h = Hands::default();
    for _ in 0..1000 {
        c.step(&mut h);
    }
    let way = length([0.0, c.run.marbles[0].at[1] - from[1], c.run.marbles[0].at[2] - from[2]]);
    let want = 0.5 * 5.0 / 7.0 * 9.81 * s;
    assert!((way / want - 1.0).abs() < 0.10 && way < want, "{way:.4} m, by the books {want:.4} without anything that brakes");
}

#[test]
fn nothing_makes_energy() {
    // Twenty marbles fall into a bowl, bounce, and come to rest. All along they have no more than at the start.
    let bowl = Form::Bowl { at: [0.0, 0.05, 0.0], up: UP, a: [0.0, 0.0], b: [0.12, 0.06], r: 0.0015 };
    let mut c = bench(RunDef { tracks: vec![track(bowl)], ..Default::default() }, vec![], 20.0);
    for i in 0..20 {
        drop_(&mut c, i, [0.02 * (i % 4) as f64 - 0.03, 0.15 + 0.02 * (i / 4) as f64, 0.02 * (i % 3) as f64 - 0.02]);
    }
    let energy = |c: &Craft| c.run.marbles.iter().map(|m| m.mass * (9.81 * m.at[1] + 0.5 * length(m.vel).powi(2) + 0.2 * (R * length(m.spin)).powi(2))).sum::<f64>();
    // Bounces off two others at once are not worked out to the last digit, so one looks at a tenth of a second.
    let mut before = energy(&c);
    let mut h = Hands::default();
    for i in 0..60 {
        for _ in 0..100 {
            c.step(&mut h);
        }
        let e = energy(&c);
        assert!(e < before + 1e-6, "after {i} tenths {e} J, before it was {before}");
        before = e;
    }
    assert!(c.run.marbles.iter().all(|m| length(m.vel) < 0.02 && m.at[1] > 0.05), "they lie in the bowl");
    assert!(c.run.quiet(), "and are quiet: {:?}", c.run.marbles.iter().map(|m| length(m.vel)).fold(0.0, f64::max));
    for (i, a) in c.run.marbles.iter().enumerate() {
        for b in &c.run.marbles[..i] {
            let d = length([a.at[0] - b.at[0], a.at[1] - b.at[1], a.at[2] - b.at[2]]);
            assert!(d > 2.0 * R - 0.0003, "two are {:.2} mm in each other", (2.0 * R - d) * 1e3);
        }
    }
}

#[test]
fn a_frame_takes_the_weight_of_its_marbles() {
    // On a light frame in the air, that falls: nobody pushes on it from outside but gravity.
    let bowl = Form::Bowl { at: [0.0, 0.05, 0.0], up: UP, a: [0.0, 0.0], b: [0.12, 0.06], r: 0.0015 };
    let mut c = bench(RunDef { tracks: vec![track(bowl)], ..Default::default() }, vec![], 0.3);
    c.solids.clear();
    c.put([0.0, 50.0, 0.0], STRAIGHT, [0.0; 3], [0.0; 3]);
    for i in 0..6 {
        c.run.marbles.push(Marble::new(i, R, GLASS, [1.0; 3], [0.02 * i as f64 - 0.05, 50.15, 0.0], [0.3, -2.0, 0.0]));
    }
    let all = 0.3 + 6.0 * GLASS;
    let sum = |c: &Craft| [0, 1, 2].map(|k| c.vel[k] * c.mass + c.run.marbles.iter().map(|m| m.mass * m.vel[k]).sum::<f64>());
    let was = sum(&c);
    let mut h = Hands::default();
    for _ in 0..100 {
        c.step(&mut h);
    }
    let now = sum(&c);
    assert!((now[0] - was[0]).abs() < 2e-4, "sideways {} and {}", was[0], now[0]);
    assert!((now[1] - was[1] + all * 9.81 * 0.1).abs() < 0.004, "down {} and {}", was[1] - all * 0.981, now[1]);
    assert!(c.vel[0] > 0.005, "it was pushed");
}

#[test]
fn rails_and_a_bend_lead_a_marble_and_a_beam_sees_it() {
    let mut tracks = rail([0.0, 0.2, 0.2], [0.0, 0.19, 0.0]);
    // On to the left with a radius of 50 mm, going down.
    for (dx, dy) in [(-0.005, 0.0), (0.005, 0.0), (-0.0105, 0.0085), (0.0105, 0.0085)] {
        tracks.push(track(Form::Arc { at: [-0.05, 0.19 + dy, 0.0], up: UP, from: [0.05 + dx, 0.0, 0.0], angle: std::f64::consts::FRAC_PI_2, rise: -0.01, r: 0.0015 }));
    }
    let run = RunDef {
        tracks,
        beams: vec![BeamDef { part: 1, a: [-0.012, 0.202, 0.05], b: [0.012, 0.202, 0.05] }],
        eyes: vec![EyeDef { part: 2, at: [0.0, 0.214, 0.02], out: [0.0, -1.0, 0.0] }],
        ..Default::default()
    };
    let mut c = bench(run, vec![], 2.0);
    drop_(&mut c, 7, [0.0, 0.225, 0.18]);
    let mut h = Hands::default();
    let (mut cut, mut red) = (0, 0.0f64);
    for _ in 0..3000 {
        c.step(&mut h);
        cut += h.beam as usize;
        red = red.max(h.eye[0]);
        assert!(h.eye[1] <= h.eye[0] * 0.11, "it is red");
        if c.run.marbles[0].at[0] < -0.055 {
            break;
        }
    }
    let m = &c.run.marbles[0];
    assert!(m.at[0] < -0.055 && m.at[1] > 0.18 && (m.at[2] + 0.05).abs() < 0.01, "it came out of the bend at {:?}", m.at);
    assert!(m.vel[0] < -0.2 && m.vel[2].abs() < 0.1, "and goes on to the left: {:?}", m.vel);
    assert!((15..150).contains(&cut), "the beam was cut for {cut} ms");
    assert!(red > 0.6, "the sensor saw red: {red}");
}

#[test]
fn a_belt_with_bars_lifts_marbles_and_its_motor_feels_them() {
    // Up at 60 degrees. Marbles lie behind the bars.
    let (s, k) = 60f64.to_radians().sin_cos();
    let (along, up) = ([0.0, s, -k], [0.0, k, s]);
    let belt = Form::Belt { at: [0.0, 0.2, 0.0], along, up, long: 0.1, wide: 0.02, r: 0.012, cleats: 10, high: 0.009, shaft: Some(0), way: 1.0 };
    let side = |x: f64| track(Form::Box { at: [x, 0.2, 0.0], size: [0.002, 0.3, 0.3], turn: [0.0, 0.0, 0.0, 1.0] });
    let lift = |n: usize, torque: f64, ms: usize| {
        let shafts = vec![ShaftDef { piece: 0, axis: [1.0, 0.0, 0.0], inertia: 2e-5, drag: 0.0, part: Some(3), arm: None }];
        let mut c = bench(RunDef { tracks: vec![track(belt.clone()), side(-0.021), side(0.021)], ..Default::default() }, shafts, 2.0);
        for i in 0..n {
            let on = -0.06 + 0.05 * i as f64;
            drop_(&mut c, i as u32, [0.0, 0.2 + along[1] * on + up[1] * 0.021, along[2] * on + up[2] * 0.021]);
        }
        let mut h = Hands { torque, ..Default::default() };
        let mut high = vec![0.0f64; n];
        for _ in 0..ms {
            c.step(&mut h);
            for (m, t) in c.run.marbles.iter().zip(&mut high) {
                *t = t.max(m.at[1]);
            }
        }
        (c.shaft_speeds().next().unwrap(), high)
    };
    let (_, high) = lift(3, 0.004, 1500);
    assert!(high.iter().all(|h| *h > 0.29), "they came over the top: {high:?}");
    // Three marbles at 60 degrees pull with 3 m g sin 60 on a radius of 12 mm.
    let hold = 3.0 * GLASS * 9.81 * s * 0.012;
    assert!(lift(3, hold * 1.5, 150).0 > 0.0 && lift(3, hold * 0.6, 150).0 < 0.0, "too weak a motor is turned back by their weight");
}

/// An arm of 120 mm with a cup at its end.
fn catapult(latch: Option<u32>) -> RunDef {
    let arm = 0.11;
    let wall = |at: V3, size: V3| TrackDef { spring: Some(0), bounce: 0.1, ..track(Form::Box { at: [at[0], 0.05 + arm + at[1], at[2]], size, turn: [0.0, 0.0, 0.0, 1.0] }) };
    RunDef {
        // Open to the front. When the arm is pulled back, that is up.
        tracks: vec![
            wall([0.0, 0.0, 0.010], [0.022, 0.022, 0.002]),
            wall([0.0, 0.010, 0.005], [0.022, 0.002, 0.012]),
            wall([0.0, -0.010, 0.005], [0.022, 0.002, 0.012]),
            wall([0.010, 0.0, 0.005], [0.002, 0.022, 0.012]),
            wall([-0.010, 0.0, 0.005], [0.002, 0.022, 0.012]),
        ],
        springs: vec![SpringDef {
            id: 1, piece: 0, pivot: [0.0, 0.05, 0.0], axis: [1.0, 0.0, 0.0], back: 1.4, mass: 0.012, off: [0.0, 0.06, 0.0], inertia: 6e-5,
            post: [0.0, 0.08, -0.06], hook: [0.0, 0.10, 0.0], free: 0.055, k: 60.0, loss: 0.15, latch, opens: 60.0, below: false,
        }],
        ..Default::default()
    }
}

#[test]
fn a_catapult_throws_no_harder_than_its_rubber_band() {
    let mut c = bench(catapult(Some(1)), vec![], 0.6);
    c.solids[0].ground = Ground::Slick;
    let mut h = Hands { servo: Some(0.0), ..Default::default() };
    c.run.pull(0);
    for _ in 0..1000 {
        c.step(&mut h);
    }
    assert!(c.run.springs[0].caught && c.run.springs[0].angle > 1.39, "pulled back and held");
    // Into the cup, that lies on its back now.
    drop_(&mut c, 1, [0.0, 0.10, 0.11]);
    for _ in 0..500 {
        c.step(&mut h);
    }
    let lies = c.run.marbles[0].at;
    assert!(lies[1] < 0.10 && lies[1] > 0.05, "in the cup at {lies:?}");
    // What the band has: from its length with the arm back to that with the arm up.
    let far = |a: f64| {
        let hook = [0.05 * a.cos() + 0.05, 0.05 * a.sin()];
        ((hook[0] - 0.08).powi(2) + (hook[1] + 0.06).powi(2)).sqrt() - 0.055
    };
    let has = 30.0 * (far(1.4).powi(2) - far(0.0).powi(2));
    h.servo = Some(90.0);
    let (mut fastest, mut recoil) = (0.0f64, 0.0f64);
    for _ in 0..700 {
        c.step(&mut h);
        fastest = fastest.max(length(c.run.marbles[0].vel));
        recoil = recoil.max(c.vel[2]);
    }
    let took = 0.5 * GLASS * fastest * fastest;
    println!("band {has:.3} J, marble {took:.3} J at {fastest:.1} m/s, frame back at {recoil:.3} m/s, it lands at {:?}", c.run.marbles[0].at);
    assert!(took < has * 0.85, "{took} J of {has}");
    assert!(took > has * 0.15 && fastest > 3.0, "{took} J of {has}, {fastest} m/s");
    assert!(c.run.marbles[0].at[2] < -0.8, "it flew ahead: {:?}", c.run.marbles[0].at);
    assert!(recoil > 0.005, "and the frame felt it");
}

#[test]
fn a_funnel_lets_marbles_out_one_after_the_other() {
    // A narrower hole is one that a ring of marbles can block when they all fall in at once, as in reality.
    for (slope, grip) in [(0.6, 0.25), (0.6, 0.15), (1.0, 0.15), (1.5, 0.2)] {
        let hole = 0.018;
        let bowl = |a: [f64; 2], b: [f64; 2]| TrackDef { grip, ..track(Form::Bowl { at: [0.0, 0.2, 0.0], up: UP, a, b, r: 0.0015 }) };
        let rim = (0.05 - hole) * slope;
        let tracks = vec![bowl([hole, 0.0], [0.05, rim]), bowl([hole, 0.0], [hole, -0.015]), bowl([0.05, rim], [0.05, 0.08])];
        let mut c = bench(RunDef { tracks, ..Default::default() }, vec![], 2.0);
        for i in 0..24u32 {
            drop_(&mut c, i, [0.018 * (i % 3) as f64 - 0.018, 0.25 + 0.018 * (i / 6) as f64, 0.018 * (i % 2) as f64 - 0.009]);
        }
        let mut h = Hands::default();
        for _ in 0..8000 {
            c.step(&mut h);
        }
        let left = c.run.marbles.iter().filter(|m| m.at[1] > 0.18).count();
        assert_eq!(left, 0, "slope {slope}, friction {grip}: some are stuck");
    }
}
