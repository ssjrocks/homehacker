//! Motors, speed controllers and flight batteries on a board, and a car made of them.
use hh_sim::board::*;
use hh_sim::craft::*;
use hh_sim::devices::Env;
use std::path::PathBuf;

/// Things with a plug of their own meet at numbers that no hole has.
const PLUG: u16 = 4000;

fn board(name: &str) -> Board {
    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../..");
    let dir = root.join("build/drive-test").join(name);
    let _ = std::fs::remove_dir_all(&dir);
    Board::new(Config { emulator: root.join("vendor/esp-emu/esp-emu"), save_dir: dir, ssid: "garage".into(), password: "solderfumes".into() })
}

fn part(id: u32, kind: &str, pins: &[(&str, u16)]) -> PartDef {
    PartDef { id, kind: kind.into(), value: 0.0, color: String::new(), pins: pins.iter().map(|(n, h)| (n.to_string(), *h)).collect(), place: 0 }
}

fn wire(a: u16, b: u16) -> WireDef {
    WireDef { a, b }
}

fn look(b: &Board, id: u32) -> Look {
    b.looks().into_iter().find(|(i, _)| *i == id).unwrap().1
}

fn run(b: &mut Board, ms: usize) {
    for _ in 0..ms {
        b.step(&Env::default());
    }
}

/// A receiver, a speed controller with battery and motor, and a servo: what is in an RC car.
fn car_parts(motor: &str, esc: &str, swapped: bool) -> BoardDef {
    let col = |n: u16| 2 * 64 + n;
    let (a, b) = if swapped { (PLUG + 3, PLUG + 2) } else { (PLUG + 2, PLUG + 3) };
    let mut leads = vec![("A", a), ("B", b)];
    if motor == "motor2212" {
        leads.push(("C", PLUG + 4));
    }
    BoardDef {
        parts: vec![
            part(1, "rc_rx", &[("GND", col(0)), ("5V", col(1)), ("CH1", col(2)), ("CH2", col(3)), ("CH3", col(4)), ("CH4", col(5)), ("CH5", col(6)), ("CH6", col(7))]),
            part(2, esc, &[("GND", col(10)), ("5V", col(11)), ("SIG", col(12)), ("BAT+", PLUG), ("BAT-", PLUG + 1), ("A", PLUG + 2), ("B", PLUG + 3), ("C", PLUG + 4)]),
            part(3, "lipo2s", &[("+", PLUG), ("-", PLUG + 1)]),
            part(4, motor, &leads),
            part(5, "servo", &[("GND", col(15)), ("VCC", col(16)), ("SIG", col(17))]),
        ],
        wires: vec![wire(col(0) + 64, col(10) + 64), wire(col(1) + 64, col(11) + 64), wire(col(10) + 128, col(15) + 64), wire(col(11) + 128, col(16) + 64),
            wire(col(2) + 64, col(17) + 64), wire(col(3) + 64, col(12) + 64)],
    }
}

fn sticks(b: &mut Board, steer: f64, gas: f64) {
    b.set_axis(1, 0, steer);
    b.set_axis(1, 1, gas);
    b.set_axis(1, 7, 1.0);
}

#[test]
fn a_receiver_works_a_servo_and_a_motor_without_any_chip() {
    let mut b = board("rc");
    b.rewire(car_parts("motor380", "esc_car", false));
    run(&mut b, 100);
    assert_eq!(look(&b, 2).trouble, "no_battery");
    b.set_input(3, 1.0);
    run(&mut b, 200);
    assert_eq!(look(&b, 2).trouble, "no_signal", "the transmitter is off");
    sticks(&mut b, 0.5, 0.0);
    run(&mut b, 900);
    let l = look(&b, 2);
    assert!(l.powered && l.trouble.is_empty(), "{l:?}");
    // 1750 microseconds is a good way past the middle.
    assert!((look(&b, 5).level - 117.0).abs() < 1.5, "{:?}", look(&b, 5));
    sticks(&mut b, 0.0, 1.0);
    run(&mut b, 1500);
    // 8.4 V over 0.042 V for each radian a second is 31 turns a second.
    let fast = look(&b, 4).level;
    assert!((28.0..32.5).contains(&fast), "{:?}", look(&b, 4));
    sticks(&mut b, 0.0, -0.5);
    run(&mut b, 1500);
    assert!((-18.0..-13.0).contains(&look(&b, 4).level), "{:?}", look(&b, 4));
    // Out of reach of the transmitter it stops by itself.
    b.set_axis(1, 7, 0.0);
    run(&mut b, 3000);
    assert_eq!((look(&b, 2).trouble, look(&b, 4).level), ("no_signal", 0.0));
    // With its two wires swapped the motor goes the other way.
    b.rewire(car_parts("motor380", "esc_car", true));
    sticks(&mut b, 0.0, 0.0);
    run(&mut b, 900);
    sticks(&mut b, 0.0, 1.0);
    run(&mut b, 1500);
    assert!(look(&b, 4).level < -28.0, "{:?}", look(&b, 4));
}

#[test]
fn a_flight_controller_wants_low_gas_first() {
    let mut b = board("arm");
    b.rewire(car_parts("motor2212", "esc", false));
    b.set_input(3, 1.0);
    sticks(&mut b, 0.0, 0.3);
    run(&mut b, 2000);
    assert_eq!((look(&b, 2).trouble, look(&b, 4).level), ("not_armed", 0.0));
    sticks(&mut b, 0.0, -1.0);
    run(&mut b, 1200);
    assert!(look(&b, 2).powered);
    sticks(&mut b, 0.0, 0.0);
    run(&mut b, 1000);
    // Half of 8.4 V at 1000 turns a minute for each volt.
    assert!((60.0..75.0).contains(&look(&b, 4).level), "{:?}", look(&b, 4));
    let charge = look(&b, 3).level;
    assert!(charge < 1.0 && charge > 0.99);
}

#[test]
fn what_a_fighting_robot_runs_on() {
    let mut b = board("bot");
    // Its controller goes at once, forward or back, without a stop first.
    let mut parts = car_parts("botmotor", "esc_bot", false);
    parts.parts[2].kind = "lipo3s".into();
    parts.parts[4].kind = "servo_big".into();
    b.rewire(parts);
    b.set_input(3, 1.0);
    sticks(&mut b, 0.0, -1.0);
    run(&mut b, 1500);
    // 12.6 V over 0.19 V for each radian a second.
    assert!((-10.6..-9.5).contains(&look(&b, 4).level), "{:?}", look(&b, 4));
    sticks(&mut b, 0.0, 1.0);
    run(&mut b, 1000);
    // Held still: 12.4 V through 3 ohms, and half a newton metre.
    for _ in 0..200 {
        b.turned(4, 0.0);
        b.step(&Env::default());
    }
    let (torque, l) = (b.shaft(4).unwrap().0, look(&b, 4));
    assert!((0.5..0.6).contains(&torque) && (3.8..4.3).contains(&l.amps), "{torque} {l:?}");
    // The strong servo follows its pulses, and takes two amperes when something holds it.
    sticks(&mut b, 1.0, 0.0);
    run(&mut b, 1000);
    assert!((look(&b, 5).level - 141.0).abs() < 2.0 && look(&b, 5).amps < 0.05, "{:?}", look(&b, 5));
    for _ in 0..200 {
        b.strained(5, -2.4);
        b.step(&Env::default());
    }
    assert!((1.9..2.4).contains(&look(&b, 5).amps), "{:?}", look(&b, 5));
    run(&mut b, 50);
    assert!(look(&b, 5).amps < 0.05, "{:?}", look(&b, 5));
    // The motor for weapons goes with the controller for propellers.
    let mut parts = car_parts("motor2212", "esc", false);
    (parts.parts[2].kind, parts.parts[3].kind) = ("lipo3s".into(), "motor2826".into());
    b.rewire(parts);
    b.set_input(3, 1.0);
    sticks(&mut b, 0.0, -1.0);
    run(&mut b, 1500);
    sticks(&mut b, 0.0, 1.0);
    run(&mut b, 1500);
    assert!((135.0..148.0).contains(&look(&b, 4).level), "{:?}", look(&b, 4));
}

#[test]
fn a_gear_motor_on_a_driver() {
    let col = |n: u16| 2 * 64 + n;
    let mut b = board("gear");
    let mut lipo = part(1, "lipo", &[("+", col(0)), ("-", col(1))]);
    lipo.value = 500.0;
    b.rewire(BoardDef {
        parts: vec![
            lipo,
            part(2, "drv8833", &[("IN1", col(5)), ("IN2", col(6)), ("IN3", col(7)), ("IN4", col(8)), ("VM", col(9)), ("GND", col(10)),
                ("OUT1", col(12)), ("OUT2", col(13)), ("OUT3", col(14)), ("OUT4", col(15))]),
            part(3, "gearmotor", &[("+", col(12) + 64), ("-", col(13) + 64)]),
        ],
        // IN1 is held high, IN2 stays low.
        wires: vec![wire(col(0) + 64, col(9) + 64), wire(col(1) + 64, col(10) + 64), wire(col(0) + 128, col(5) + 64)],
    });
    b.set_input(1, 1.0);
    run(&mut b, 1500);
    let l = look(&b, 3);
    // 200 turns a minute at 6 V: some 2.2 a second at 4.1.
    assert!((1.9..2.7).contains(&l.level), "{l:?}");
    assert!(l.amps > 0.05 && l.amps < 0.25, "{l:?}");
    // Held still it takes all that its winding lets through, and pushes as hard as it can.
    for _ in 0..200 {
        b.turned(3, 0.0);
        b.step(&Env::default());
    }
    let l = look(&b, 3);
    assert!((0.5..0.72).contains(&l.amps), "{l:?}");
    assert!((0.05..0.08).contains(&b.shaft(3).unwrap().0));
}

#[test]
fn a_whole_car_drives_on_its_own_battery() {
    let mut b = board("car");
    b.rewire(car_parts("motor380", "esc_car", false));
    b.set_input(3, 1.0);
    let hub = |x: f64, z: f64| [x, 0.033, z];
    let tyre = || TyreDef { grip: [0.95, 0.5, 0.55, 0.8, 0.2], roll: [0.02, 0.08, 0.06, 0.02, 0.02], bite: 9.0, spring: 25.0 };
    let wheel = |shaft: usize, at: [f64; 3]| WheelDef { shaft, piece: 0, at, r: 0.033, w: 0.013, tyre: tyre() };
    let shaft = |part: Option<u32>, x: f64, arm: Option<usize>| ShaftDef { piece: 0, part, axis: [x, 0.0, 0.0], inertia: 5e-5, drag: 0.0005, arm };
    let arm = |x: f64| ArmDef { part: 5, pivot: hub(x, -0.09), axis: [0.0, 1.0, 0.0], ratio: -0.6, centre: 92.7, ..Default::default() };
    let mut c = Craft::new(CraftDef {
        pieces: vec![PieceDef { mass: 0.9, at: [0.0, 0.045, 0.0], size: [0.12, 0.04, 0.24], ..Default::default() }],
        shafts: vec![shaft(Some(4), -1.0, None), shaft(None, -1.0, Some(0)), shaft(None, 1.0, Some(1))],
        wheels: vec![wheel(0, hub(-0.08, 0.09)), wheel(0, hub(0.08, 0.09)), wheel(1, hub(-0.08, -0.09)), wheel(2, hub(0.08, -0.09))],
        arms: vec![arm(-0.07), arm(0.07)],
        drag: [0.01, 0.02, 0.01],
        board: Some(SeatDef { at: [0.0, 0.05, 0.0], turn: [0.0, 0.0, 0.0, 1.0] }),
        ..Default::default()
    });
    c.solids.push(Solid { key: 1, shape: Shape::Plane, at: [0.0; 3], turn: hh_sim::rocket::Quat([0.0, 0.0, 0.0, 1.0]), vel: [0.0; 3], ground: Ground::Hard });
    let ride = |b: &mut Board, c: &mut Craft, ms: usize| {
        for _ in 0..ms {
            c.step(b);
            let e = c.env(&Env::default());
            b.step(&e);
        }
    };
    sticks(&mut b, 0.0, 0.0);
    ride(&mut b, &mut c, 1000);
    sticks(&mut b, 0.0, 1.0);
    ride(&mut b, &mut c, 3000);
    let v = -c.vel[2];
    assert!((4.5..6.6).contains(&v), "top speed {v}, {:?}", look(&b, 3));
    // Stick to the right, and it goes right.
    sticks(&mut b, 1.0, 0.3);
    ride(&mut b, &mut c, 700);
    assert!(c.spin[1] < -0.8, "{:?}", c.spin);
}

/// Two gear motors on the receiver board of a toy car, the second one worn.
#[test]
fn a_toy_receiver_drives_worn_motors() {
    use hh_sim::worn::Trial;
    let turns = |sticks: &str, worn: &str| -> (f64, f64) {
        let mut t = Trial::new(&format!(
            r#"{{"parts": [
            {{"id": 1, "kind": "lipo", "value": 900, "pins": {{"+": 3000, "-": 3001}}, "input": [1, 0, 0], "charge": 0.9}},
            {{"id": 2, "kind": "toy_rx", "pins": {{"VCC": 3000, "GND": 3001, "L+": 3002, "L-": 3003, "R+": 3004, "R-": 3005}}, "input": {sticks}}},
            {{"id": 3, "kind": "gearmotor", "pins": {{"+": 3002, "-": 3003}}}},
            {{"id": 4, "kind": "gearmotor", "pins": {{"+": 3004, "-": 3005}}, "worn": {worn}}}], "wires": []}}"#
        ))
        .unwrap();
        t.run(1500);
        let l = t.looks();
        let at = |id| l.iter().find(|(i, _)| *i == id).unwrap().1.level;
        (at(3), at(4))
    };
    let good = r#"{"fault": "", "amount": 0}"#;
    let (l, r) = turns("[0, 1, 1]", good);
    assert!(l > 1.8 && (l - r).abs() < 0.01, "ahead: {l} {r}");
    let (l, r) = turns("[1, 0, 1]", good);
    assert!(l > 1.8 && r < -1.8, "round to the right: {l} {r}");
    let (l, r) = turns("[0, 1, 0]", good);
    assert!(l == 0.0 && r == 0.0, "nobody has its remote: {l} {r}");
    let (l, r) = turns("[0, 1, 1]", r#"{"fault": "weak", "amount": 0.5}"#);
    assert!(r > 0.5 && r < l * 0.95, "a weak one is slower: {l} {r}");
    let (l, r) = turns("[0, 1, 1]", r#"{"fault": "stuck", "amount": 1}"#);
    assert!(l > 1.5 && r == 0.0, "a stuck one stands still: {l} {r}");
}
