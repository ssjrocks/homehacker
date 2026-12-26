//! Wings, flaps and tails: a small plane of a metre glides, stalls, holds itself level and follows its flaps.
use hh_sim::craft::*;
use hh_sim::rocket::{Quat, V3};

/// Somebody at the sticks: gas from 0 to 1, and how far each flap's servo is turned, in degrees.
struct Hand {
    gas: f64,
    flaps: [f64; 3],
    speed: f64,
}

impl Drive for Hand {
    fn shaft(&mut self, _: u32) -> Option<(f64, f64, f64)> {
        let amps = ((11.4 * self.gas - 0.00955 * self.speed.abs()) / 0.2).max(0.0);
        Some((0.00955 * amps * self.gas.min(1.0), 0.004, 8e-6))
    }
    fn turned(&mut self, _: u32, speed: f64) {
        self.speed = speed;
    }
    fn servo(&mut self, part: u32) -> Option<f64> {
        Some(90.0 + self.flaps[part as usize - 10])
    }
}

const ROLL: usize = 0;
const NOSE: usize = 1;
const YAW: usize = 2;

/// A stick with a wing on top, 1 m by 0.18 m, whose halves are bent up a little. The front is at -z.
fn plane() -> Craft {
    let piece = |mass: f64, at: V3, size: V3| PieceDef { mass, at, size, turn: [0.0, 0.0, 0.0, 1.0] };
    let bent = 5.0f64.to_radians();
    let half = |s: f64, from: f64, to: f64, flap: Option<usize>| WingDef {
        piece: 1,
        at: [s * (from + to) / 2.0 * bent.cos(), 0.02 + (from + to) / 2.0 * bent.sin(), -0.045],
        span: [-bent.cos(), -s * bent.sin(), 0.0],
        ahead: [0.0, 0.0, -1.0],
        b: to - from,
        c: 0.18,
        aspect: 5.5,
        camber: 0.05,
        flap,
        share: 0.22,
        way: s,
        arm: None,
    };
    let arm = |part| ArmDef { part, pivot: [0.0; 3], axis: [1.0, 0.0, 0.0], ratio: 0.5, centre: 90.0, arm: None };
    let mut tail = half(1.0, 0.0, 0.36, Some(NOSE));
    (tail.piece, tail.at, tail.span, tail.c, tail.aspect, tail.camber, tail.share) = (2, [0.0, 0.01, 0.42], [-1.0, 0.0, 0.0], 0.1, 3.5, -0.035, 0.35);
    let fin = WingDef { piece: 3, at: [0.0, 0.09, 0.43], span: [0.0, 1.0, 0.0], b: 0.15, c: 0.12, aspect: 1.5, camber: 0.0, flap: Some(YAW), share: 0.4, ..tail.clone() };
    Craft::new(CraftDef {
        pieces: vec![
            piece(0.40, [0.0, 0.0, -0.09], [0.06, 0.04, 0.3]),
            piece(0.11, [0.0, 0.03, 0.0], [1.0, 0.03, 0.18]),
            piece(0.02, [0.0, 0.01, 0.45], [0.36, 0.005, 0.1]),
            piece(0.01, [0.0, 0.08, 0.46], [0.005, 0.15, 0.12]),
        ],
        shafts: vec![ShaftDef { piece: 0, part: Some(1), axis: [0.0, 0.0, -1.0], inertia: 3e-5, drag: 0.0, arm: None }],
        props: vec![PropDef { shaft: 0, piece: 0, at: [0.0, 0.0, -0.36], d: 0.254, pitch: 0.114, hand: 1.0 }],
        wings: vec![half(-1.0, 0.0, 0.2, None), half(-1.0, 0.2, 0.5, Some(ROLL)), half(1.0, 0.0, 0.2, None), half(1.0, 0.2, 0.5, Some(ROLL)), tail, fin],
        arms: vec![arm(10), arm(11), arm(12)],
        drag: [0.03, 0.0, 0.008],
        ..Default::default()
    })
}

struct Flown {
    /// Metres it went down, and over the ground.
    down: f64,
    far: f64,
    vel: V3,
    /// Degrees that it leans to the right, that its nose is up, and that it turned to the right.
    lean: f64,
    nose: f64,
    turned: f64,
}

fn fly(c: &mut Craft, h: &mut Hand, s: f64) -> Flown {
    let from = c.at;
    for _ in 0..(s * 1000.0) as usize {
        c.step(h);
    }
    let (right, ahead) = (c.turn.rotate([1.0, 0.0, 0.0]), c.turn.rotate([0.0, 0.0, -1.0]));
    Flown {
        down: from[1] - c.at[1],
        far: (c.at[0] - from[0]).hypot(c.at[2] - from[2]),
        vel: c.vel,
        lean: -right[1].asin().to_degrees(),
        nose: ahead[1].asin().to_degrees(),
        turned: ahead[0].atan2(-ahead[2]).to_degrees(),
    }
}

fn thrown(speed: f64) -> Craft {
    let mut c = plane();
    c.put([0.0, 60.0, 0.0], Quat([0.0, 0.0, 0.0, 1.0]), [0.0, 0.0, -speed], [0.0; 3]);
    c
}

fn hand() -> Hand {
    Hand { gas: 0.0, flaps: [0.0; 3], speed: 0.0 }
}

#[test]
fn it_glides() {
    let mut c = thrown(9.0);
    let mut h = hand();
    fly(&mut c, &mut h, 6.0);
    let f = fly(&mut c, &mut h, 6.0);
    let speed = f.vel.iter().map(|v| v * v).sum::<f64>().sqrt();
    println!("glides {:.1} m for each metre it sinks, at {speed:.1} m/s, nose {:.1}, leans {:.1}", f.far / f.down, f.nose, f.lean);
    assert!((5.0..14.0).contains(&(f.far / f.down)) && (6.5..13.0).contains(&speed) && f.lean.abs() < 8.0);
}

#[test]
fn it_levels_itself() {
    // Tilted by 20 degrees, the lower half of a bent wing lifts more once it slips to that side.
    let mut c = plane();
    let a = 10.0f64.to_radians();
    c.put([0.0, 80.0, 0.0], Quat([0.0, 0.0, -a.sin(), a.cos()]), [0.0, 0.0, -9.0], [0.0; 3]);
    let mut h = hand();
    let first = fly(&mut c, &mut h, 0.05);
    let f = fly(&mut c, &mut h, 8.0);
    println!("leaned {:.1}, after 8 s {:.1}", first.lean, f.lean);
    assert!(first.lean > 15.0 && f.lean.abs() < first.lean * 0.6);
}

#[test]
fn it_follows_its_flaps() {
    for (which, much) in [(ROLL, 20.0), (NOSE, 20.0), (YAW, 30.0)] {
        let mut c = thrown(11.0);
        let mut h = hand();
        h.gas = 0.6;
        let before = fly(&mut c, &mut h, 1.0);
        h.flaps[which] = much;
        let f = fly(&mut c, &mut h, 0.5);
        println!("{which}: leans {:.1} to {:.1}, nose {:.1} to {:.1}, turned {:.1} to {:.1}", before.lean, f.lean, before.nose, f.nose, before.turned, f.turned);
        let change = [f.lean - before.lean, f.nose - before.nose, f.turned - before.turned][which].abs();
        assert!((6.0..120.0).contains(&change), "{which}: {change}");
    }
}

#[test]
fn it_climbs_with_gas_and_stalls_without_speed() {
    let mut c = thrown(10.0);
    let mut h = hand();
    h.gas = 0.9;
    let f = fly(&mut c, &mut h, 5.0);
    println!("climbs {:.1} m in 5 s", -f.down);
    assert!(f.down < -3.0);
    // Too slow to be held up: it drops, takes up speed, and flies again.
    let mut c = thrown(3.0);
    let f = fly(&mut c, &mut hand(), 1.0);
    let sinks = -f.vel[1];
    fly(&mut c, &mut hand(), 8.0);
    let g = fly(&mut c, &mut hand(), 3.0);
    println!("sinks {sinks:.1} m/s at first, {:.1} later", g.down / 3.0);
    assert!(sinks > 2.0 && g.down / 3.0 < 2.5);
}
