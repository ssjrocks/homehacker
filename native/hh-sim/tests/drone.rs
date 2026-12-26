//! A drone that flies by the game's own example sketch, on an emulated chip.
mod common;
use common::*;
use hh_sim::board::*;
use hh_sim::craft::*;
use hh_sim::devices::Env;

fn boot_app0() -> std::path::PathBuf {
    std::env::home_dir().unwrap().join(".arduino15/packages/esp32/hardware/esp32/3.3.12/tools/partitions/boot_app0.bin")
}

const RX: u32 = 2;
const PACK: u32 = 5;
/// Front left, front right, back left, back right. Those that turn right have two wires swapped.
const HANDS: [f64; 4] = [-1.0, 1.0, 1.0, -1.0];

fn electronics(rx: PartDef, n: &mut Nets) -> BoardDef {
    let chip = n.chip("esp32c3", &[("5V", "5v"), ("GND", "gnd"), ("3V3", "3v3"), ("6", "sda"), ("7", "scl"), ("10", "rx"),
        ("4", "m0"), ("3", "m1"), ("1", "m2"), ("0", "m3"), ("20", "sck"), ("5", "miso"), ("21", "mosi"), ("9", "cs")]);
    let mut parts = vec![
        chip,
        rx,
        n.part(3, "mpu6050", 0.0, &[("VCC", "3v3"), ("GND", "gnd"), ("SCL", "scl"), ("SDA", "sda")]),
        n.part(4, "bmp280", 0.0, &[("VCC", "3v3"), ("GND", "gnd"), ("SCL", "scl"), ("SDA", "sda")]),
        n.part(6, "flow", 0.0, &[("VCC", "3v3"), ("GND", "gnd"), ("SCK", "sck"), ("MISO", "miso"), ("MOSI", "mosi"), ("CS", "cs")]),
        n.part(PACK, "lipo3s", 2200.0, &[("+", "bat"), ("-", "gnd")]),
    ];
    for (i, hand) in HANDS.iter().enumerate() {
        let (sig, a, b, c) = (format!("m{i}"), format!("a{i}"), format!("b{i}"), format!("c{i}"));
        let fives = format!("5v {i}");
        parts.push(n.part(10 + i as u32, "esc", 0.0, &[("GND", "gnd"), ("5V", if i == 0 { "5v" } else { &fives }), ("SIG", &sig),
            ("BAT+", "bat"), ("BAT-", "gnd"), ("A", &a), ("B", &b), ("C", &c)]));
        let leads = if *hand > 0.0 { [&a, &b, &c] } else { [&b, &a, &c] };
        parts.push(n.part(20 + i as u32, "motor2212", 0.0, &[("A", leads[0]), ("B", leads[1]), ("C", leads[2])]));
    }
    BoardDef { parts, wires: vec![] }
}

fn airframe(off: f64) -> Craft {
    let corner = |i: usize| [if i % 2 == 0 { -0.12 } else { 0.12 }, 0.06, if i < 2 { -0.12 } else { 0.12 }];
    let piece = |mass, at, size| PieceDef { mass, at, size, turn: [0.0, 0.0, 0.0, 1.0] };
    let mut c = Craft::new(CraftDef {
        pieces: std::iter::once(piece(0.55, [off, 0.05, 0.0], [0.08, 0.05, 0.12]))
            .chain((0..4).map(|i| piece(0.08, corner(i), [0.03, 0.03, 0.03]))).collect(),
        shafts: (0..4).map(|i| ShaftDef { piece: i + 1, part: Some(20 + i as u32), axis: [0.0, 1.0, 0.0], inertia: 2e-5, drag: 0.0, arm: None }).collect(),
        props: (0..4).map(|i| PropDef { shaft: i, piece: i + 1, at: corner(i), d: 0.203, pitch: 0.114, hand: HANDS[i] }).collect(),
        drag: [0.02, 0.03, 0.02],
        board: Some(SeatDef { at: [0.0, 0.07, 0.0], turn: [0.0, 0.0, 0.0, 1.0] }),
        ..Default::default()
    });
    c.solids.push(Solid { key: 1, shape: Shape::Plane, at: [0.0; 3], turn: hh_sim::rocket::Quat([0.0, 0.0, 0.0, 1.0]), vel: [0.0; 3], ground: Ground::Hard });
    c
}

/// Degrees between its up and the world's.
fn tilt(c: &Craft) -> f64 {
    c.turn.rotate([0.0, 1.0, 0.0])[1].clamp(-1.0, 1.0).acos().to_degrees()
}

struct Flight {
    b: Board,
    c: Craft,
}

impl Flight {
    /// Sticks: right, forward, up, turn, and the switch.
    fn fly(&mut self, sticks: [f64; 5], ms: usize, mut look: impl FnMut(&Craft)) {
        for (i, s) in sticks.iter().enumerate() {
            self.b.set_axis(RX, i, *s);
        }
        self.b.set_axis(RX, 7, 1.0);
        for _ in 0..ms {
            self.c.step(&mut self.b);
            let e = self.c.env(&Env { temperature: 20.0, ..Env::default() });
            self.b.step(&e);
            look(&self.c);
        }
    }
}

#[test]
fn a_drone_hovers_by_its_sketch() {
    let mut n = Nets::default();
    let rx = n.part(RX, "rc_ibus", 0.0, &[("GND", "gnd"), ("5V", "5v"), ("IBUS", "rx")]);
    let mut b = board("drone");
    b.rewire(electronics(rx, &mut n));
    b.set_input(PACK, 1.0);
    b.set_usb(1, true);
    run(&mut b, 300, &Env::default());
    let dir = root().join("build/examples/drone");
    let start = std::time::Instant::now();
    if let Some(r) = b.upload(1, &dir, "drone", &boot_app0()) {
        r.unwrap();
    }
    b.set_usb(1, false);
    // The weight sits a little to one side, as it always does.
    let mut f = Flight { b, c: airframe(0.004) };
    f.c.put([0.0, 0.05, 0.0], hh_sim::rocket::Quat([0.0, 0.0, 0.0, 1.0]), [0.0; 3], [0.0; 3]);
    f.c.wind = [1.8, 0.0, 0.9];
    f.fly([0.0, 0.0, 0.0, 0.0, -1.0], 5000, |_| {});
    f.fly([0.0, 0.0, 0.0, 0.0, 1.0], 500, |_| {});
    let show = |w: &str, f: &Flight| println!("{w}: at {:.2?} vel {:.2?} tilt {:.1} spin {:.2?} pushes {:?}", f.c.at, f.c.vel, tilt(&f.c), f.c.spin,
        (0..4).map(|i| (f.b.looks().iter().find(|l| l.0 == 10 + i).unwrap().1.level * 100.0).round()).collect::<Vec<_>>());
    println!("upload and start {:.1} s", start.elapsed().as_secs_f64());
    show("armed", &f);
    let fly = std::time::Instant::now();
    for i in 0..6 {
        f.fly([0.0, 0.0, 1.0, 0.0, 1.0], 500, |_| {});
        show(&format!("up {i}"), &f);
    }
    let (mut low, mut high, mut most, mut from, mut off) = (9.0f64, 0.0f64, 0.0f64, None, 0.0f64);
    for i in 0..10 {
        f.fly([0.0, 0.0, 0.0, 0.0, 1.0], 1000, |c| {
            if i > 1 {
                (low, high, most) = (low.min(c.at[1]), high.max(c.at[1]), most.max(tilt(c)));
                let from = from.get_or_insert(c.at);
                off = off.max((c.at[0] - from[0]).hypot(c.at[2] - from[2]));
            }
        });
        show(&format!("hover {i}"), &f);
    }
    println!("between {low:.2} and {high:.2} m, {off:.2} m from its place, tilt up to {most:.1}, 13 s of flight took {:.1} s", fly.elapsed().as_secs_f64());
    assert!(low > 1.0 && high - low < 0.4 && most < 6.0 && off < 0.6);
}

#[test]
fn a_sketch_measures_the_receivers_pulses() {
    let mut n = Nets::default();
    let parts = vec![
        n.chip("esp32c3", &[("5V", "5v"), ("GND", "gnd"), ("4", "stick"), ("3", "lamp")]),
        n.part(RX, "rc_rx", 0.0, &[("GND", "gnd"), ("5V", "5v"), ("CH1", "1"), ("CH2", "stick"), ("CH3", "3"), ("CH4", "4"), ("CH5", "5"), ("CH6", "6")]),
    ];
    let mut b = board("remote_lamp");
    b.rewire(BoardDef { parts, wires: vec![] });
    b.set_usb(1, true);
    run(&mut b, 300, &Env::default());
    if let Some(r) = b.upload(1, &root().join("build/examples/remote_lamp"), "remote_lamp", &boot_app0()) {
        r.unwrap();
    }
    run(&mut b, 1500, &Env::default());
    let said = String::from_utf8_lossy(&b.serial_take(1)).into_owned();
    assert!(said.contains("No pulses"), "{said}");
    b.set_axis(RX, 7, 1.0);
    for stick in [0.0, 1.0, -0.5] {
        b.set_axis(RX, 1, stick);
        run(&mut b, 600, &Env::default());
        let said = String::from_utf8_lossy(&b.serial_take(1)).into_owned();
        let last: i32 = said.trim().lines().last().and_then(|l| l.trim().parse().ok()).unwrap_or_else(|| panic!("{said}"));
        println!("stick {stick}: {last}");
        assert!((last as f64 - stick * 100.0).abs() < 4.0, "stick {stick}, but it reads {last}");
    }
}
