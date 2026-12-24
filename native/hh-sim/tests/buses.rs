//! Parts on the SPI bus, on one wire, and those that count pulses, with real firmware. Build the
//! sketches first: tools/build_test_sketches.sh
use hh_sim::board::*;
use hh_sim::devices::Env;
use hh_sim::fat;
use std::path::PathBuf;

fn root() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../..")
}

fn board(name: &str) -> Board {
    let dir = root().join("build/board-test").join(name);
    let _ = std::fs::remove_dir_all(&dir);
    Board::new(Config {
        emulator: root().join("vendor/esp-emu/esp-emu"),
        save_dir: dir,
        ssid: "garage".into(),
        password: "solderfumes".into(),
    })
}

const PADS: [(&str, &str); 5] = [
    ("nano", "D2 D3 D4 D5 D6 D7 D8 D9 D10 D11 D12 D13 A0 A1 A2 A3 A4 A5"),
    ("esp32c3", "0 1 2 3 4 5 6 7 8 9 10 20 21"),
    ("esp32", "36 39 34 35 32 33 25 26 27 14 12 13 15 2 4 16 17 5 18 19 21 3 1 22 23"),
    ("esp32s3", "4 5 6 7 15 16 17 18 8 3 46 9 10 11 12 13 14 43 44 1 2 42 41 40 39 38 37 36 35 0 45 48 47 21 20 19"),
    ("esp32c6", "4 5 6 7 0 1 8 10 11 2 3 16 17 15 23 22 21 20 19 18 9 13 12"),
];

/// A part with each pin named after the net it is on. Every net gets a column of its own.
#[derive(Default)]
struct Nets(Vec<String>);

impl Nets {
    fn hole(&mut self, net: &str) -> u16 {
        let at = self.0.iter().position(|n| n == net).unwrap_or_else(|| {
            self.0.push(net.into());
            self.0.len() - 1
        });
        assert!(at < 120, "out of columns");
        (2 + 5 * (at / 60)) as u16 * 64 + (at % 60) as u16
    }

    fn part(&mut self, id: u32, kind: &str, value: f64, pins: &[(&str, &str)]) -> PartDef {
        PartDef {
            id,
            kind: kind.into(),
            value,
            color: "red".into(),
            pins: pins.iter().map(|(n, net)| (n.to_string(), self.hole(net))).collect(),
            place: 0,
        }
    }

    /// A board with a chip: the pins that nothing is on have holes of their own, as in the game.
    fn chip(&mut self, kind: &str, pins: &[(&str, &str)]) -> PartDef {
        let mut p = self.part(1, kind, 0.0, pins);
        let (_, all) = PADS.iter().find(|(k, _)| *k == kind).unwrap();
        for pad in all.split(' ') {
            if !pins.iter().any(|(n, _)| *n == pad) {
                p.pins.insert(pad.into(), self.hole(&format!("free {pad}")));
            }
        }
        p
    }

    fn volts(&mut self, b: &Board, net: &str) -> f64 {
        b.volts(self.hole(net), self.hole("gnd")).unwrap()
    }
}

fn run(b: &mut Board, ms: usize, env: &Env) {
    (0..ms).for_each(|_| b.step(env));
}

fn look(b: &Board, id: u32) -> Look {
    b.looks().into_iter().find(|(i, _)| *i == id).unwrap().1
}

fn boot_app0() -> PathBuf {
    std::env::home_dir()
        .unwrap()
        .join(".arduino15/packages/esp32/hardware/esp32/3.3.12/tools/partitions/boot_app0.bin")
}

/// Runs until the sketch says `word`, and gives everything it said.
fn until(b: &mut Board, word: &str, most: usize, env: &Env) -> String {
    let mut out = String::new();
    for _ in 0..most / 10 {
        run(b, 10, env);
        out += &String::from_utf8_lossy(&b.serial_take(1));
        if out.contains(word) {
            return out;
        }
    }
    panic!("no {word} in {most} ms: {out}");
}

/// A dot of the colour display, in its own 16 bits.
fn dot(f: &[u8], x: usize, y: usize) -> u16 {
    let c = &f[(y * 128 + x) * 3..][..3];
    (c[0] as u16 >> 3) << 11 | (c[1] as u16 >> 2) << 5 | c[2] as u16 >> 3
}

const SHIFT_OUT: [&str; 8] = ["QA", "QB", "QC", "QD", "QE", "QF", "QG", "QH"];

/// `pins`: wire, clock, in, out, display select, data, reset, card select, latch, motor.
fn all(kind: &str, dir: &str, pins: [&str; 10], power: (&str, &str)) {
    let mut n = Nets::default();
    let mut b = board(dir);
    let nets = ["wire", "clk", "in", "out", "dcs", "dc", "res", "card", "latch", "motor"];
    let mut chip: Vec<(&str, &str)> = pins.into_iter().zip(nets).collect();
    chip.extend([(power.0, "vin"), (power.1, "v"), ("GND", "gnd")]);
    let v = [("VCC", "v"), ("GND", "gnd")];
    let with = |more: &[(&'static str, &'static str)]| [&v[..], more].concat();
    let mut one = with(&[("SER", "out"), ("SRCLK", "clk"), ("RCLK", "latch"), ("OE", "gnd"), ("CLR", "v"), ("NEXT", "next")]);
    let mut two = with(&[("SER", "next"), ("SRCLK", "clk"), ("RCLK", "latch"), ("OE", "gnd"), ("CLR", "v")]);
    const ONES: [&str; 8] = ["a0", "a1", "a2", "a3", "a4", "a5", "a6", "a7"];
    const TWOS: [&str; 8] = ["b0", "b1", "b2", "b3", "b4", "b5", "b6", "b7"];
    one.extend(SHIFT_OUT.iter().copied().zip(ONES));
    two.extend(SHIFT_OUT.iter().copied().zip(TWOS));
    let coils = [("1A", "1a"), ("1B", "1b"), ("2A", "2a"), ("2B", "2b")];
    let mut driver = with(&[("VMOT", "vm"), ("GND2", "gnd"), ("STEP", "motor"), ("RESET", "awake"), ("SLEEP", "awake")]);
    driver.extend(coils);
    let parts = vec![
        n.chip(kind, &chip),
        n.part(2, "ds18b20", 0.0, &with(&[("DATA", "wire")])),
        n.part(3, "tft", 0.0, &with(&[("SCK", "clk"), ("SDA", "out"), ("CS", "dcs"), ("DC", "dc"), ("RES", "res"), ("BL", "v")])),
        n.part(4, "sdcard", 0.0, &with(&[("SCK", "clk"), ("MOSI", "out"), ("MISO", "in"), ("CS", "card")])),
        n.part(5, "hc595", 0.0, &one),
        n.part(6, "hc595", 0.0, &two),
        n.part(7, "a4988", 0.0, &driver),
        n.part(8, "nema17", 0.0, &[("A+", "1a"), ("A-", "1b"), ("B+", "2a"), ("B-", "2b")]),
        n.part(9, "psu", 0.0, &[("+", "vm"), ("-", "gnd")]),
    ];
    b.rewire(BoardDef { parts, wires: vec![] });
    b.set_usb(1, true);
    b.set_axis(9, 1, 12.0);
    b.set_axis(9, 2, 1.0);
    b.set_input(9, 1.0);
    let env = Env { temperature: 23.5, ..Env::default() };
    run(&mut b, 300, &env);
    b.flash(1, &root().join("build/proof").join(dir), "spi_proof", &boot_app0()).unwrap();
    let supply = n.volts(&b, "v");
    let mut shown = |b: &Board, nets: [&str; 8]| {
        nets.iter().enumerate().fold(0u8, |m, (i, net)| m | ((n.volts(b, net) > supply / 2.0) as u8) << i)
    };
    let t = std::time::Instant::now();
    let mut out = until(&mut b, "\nshifted", 6000, &env);
    println!("thermometer and shifting took {:?}", t.elapsed());
    run(&mut b, 5, &env);
    assert_eq!([shown(&b, TWOS), shown(&b, ONES)], [0xA5, 0x3C], "bit by bit");
    let t = std::time::Instant::now();
    out += &until(&mut b, "spi shifted", 9000, &env);
    println!("display and card took {:?}", t.elapsed());
    run(&mut b, 5, &env);
    assert_eq!([shown(&b, TWOS), shown(&b, ONES)], [0x81, 0x7E], "on the SPI bus");
    let t = std::time::Instant::now();
    out += &until(&mut b, "done", 6000, &env);
    println!("the motor took {:?}\n{out}", t.elapsed());
    for l in out.lines().filter(|l| l.starts_with("ds ")) {
        let c: f64 = l[3..].trim().parse().unwrap();
        assert!((c - 23.5).abs() < 0.3, "{l}");
    }
    let screen = look(&b, 3);
    let f = screen.frame.unwrap();
    let dot = |x, y| dot(&f, x, y);
    assert_eq!([dot(0, 0), dot(127, 159), dot(10, 20), dot(39, 24), dot(40, 24)], [0x001F, 0x001F, 0xF800, 0xF800, 0x001F]);
    let white = (0..128 * 160).filter(|i| dot(i % 128, i / 128) == 0xFFFF).count();
    // "H" has 7 + 3 + 7 dots, "i" has 2 + 6 + 1, each of them 2 by 2.
    assert_eq!(white, (17 + 9) * 4, "the letters");
    assert!(screen.level > 0.9, "lit from behind");
    let turns = look(&b, 8).level;
    assert!((turns.abs() - 3.5).abs() < 0.02, "700 steps are 3.5 turns, not {turns}");
    let card = card_file(&root().join("build/board-test").join(dir), 4);
    if kind == "nano" {
        assert!(out.contains("card 1 1 0 0 5 0 512"), "{out}");
    } else {
        assert!(out.contains("card 1 3 128") && out.contains("lines 301"), "{out}");
        let files = fat::list(&card).unwrap();
        let names: Vec<&str> = files.iter().map(|f| f.path.as_str()).collect();
        assert_eq!(names, ["log.csv", "a folder/A longer name.txt"]);
        let log = String::from_utf8(fat::read(&card, "log.csv").unwrap()).unwrap();
        assert!(log.starts_with("n,square\r\n0,0\n") && log.ends_with("299,89401\n"), "{log}");
        assert_eq!(fat::read(&card, "a folder/A longer name.txt").unwrap(), b"hello");
    }
    assert_eq!(b.take_events(), []);
}

#[test]
fn all_on_a_nano() {
    all("nano", "spi_avr", ["D2", "D13", "D12", "D11", "D10", "D9", "D8", "D7", "D6", "D5"], ("VIN", "5V"));
}

#[test]
fn all_on_a_c3() {
    all("esp32c3", "spi_c3", ["0", "4", "5", "6", "7", "3", "10", "1", "21", "20"], ("5V", "3V3"));
}

#[test]
fn all_on_an_esp32() {
    all("esp32", "spi_esp32", ["27", "18", "19", "23", "5", "4", "13", "14", "25", "26"], ("VIN", "3V3"));
}

#[test]
fn all_on_an_esp32_s3() {
    all("esp32s3", "spi_s3", ["0", "4", "5", "6", "7", "3", "10", "1", "21", "2"], ("5V", "3V3"));
}

#[test]
fn all_on_an_esp32_c6() {
    all("esp32c6", "spi_c6", ["0", "4", "5", "6", "7", "3", "10", "1", "21", "2"], ("5V", "3V3"));
}

/// Espressif's driver for the ST7789, and a display that is always selected.
#[test]
fn a_real_display_driver() {
    for select in ["cs", "gnd"] {
        let mut n = Nets::default();
        let mut b = board(&format!("lcd_{select}"));
        let mut chip = vec![("4", "clk"), ("6", "out"), ("3", "dc"), ("10", "res"), ("5V", "vin"), ("3V3", "v"), ("GND", "gnd")];
        if select == "cs" {
            chip.push(("7", "cs"));
        }
        let tft = [("VCC", "v"), ("GND", "gnd"), ("SCK", "clk"), ("SDA", "out"), ("CS", select), ("DC", "dc"), ("RES", "res")];
        let parts = vec![n.chip("esp32c3", &chip), n.part(2, "tft", 0.0, &tft)];
        b.rewire(BoardDef { parts, wires: vec![] });
        b.set_usb(1, true);
        let env = Env::default();
        run(&mut b, 300, &env);
        b.flash(1, &root().join("build/proof/lcd_c3"), "lcd_proof", &boot_app0()).unwrap();
        let out = until(&mut b, "done", 5000, &env);
        assert!(!out.contains("ESP_ERR"), "{out}");
        let l = look(&b, 2);
        assert!(l.level < 0.1, "nothing on BL: dark");
        let f = l.frame.unwrap();
        let dot = |x, y| dot(&f, x, y);
        for (x, y) in [(0, 0), (127, 0), (64, 100), (5, 159), (127, 159)] {
            assert_eq!(dot(x, y), (x as u16 >> 2) << 11 | y as u16 / 40 * 16, "{select}: {x},{y}");
        }
    }
}

#[test]
fn regulators_turn_what_is_left_into_heat() {
    let mut n = Nets::default();
    let mut b = board("regulators");
    let load = |n: &mut Nets, id, net: &str, ohms| n.part(id, "resistor", ohms, &[("1", net), ("2", "gnd")]);
    let parts = vec![
        n.part(1, "psu", 0.0, &[("+", "in"), ("-", "gnd")]),
        n.part(2, "lm7805", 0.0, &[("IN", "in"), ("GND", "gnd"), ("OUT", "five")]),
        load(&mut n, 3, "five", 50.0),
        n.part(4, "ld1117", 0.0, &[("IN", "five"), ("GND", "gnd"), ("OUT", "three")]),
        load(&mut n, 5, "three", 33.0),
        n.part(6, "buck", 0.0, &[("IN+", "in"), ("IN-", "gnd"), ("OUT+", "low"), ("OUT-", "gnd")]),
        load(&mut n, 7, "low", 10.0),
    ];
    b.rewire(BoardDef { parts, wires: vec![] });
    b.set_axis(1, 1, 9.0);
    b.set_axis(1, 2, 2.0);
    b.set_input(1, 1.0);
    b.set_input(6, 3.0);
    let env = Env::default();
    run(&mut b, 200, &env);
    for (net, want) in [("five", 5.0), ("three", 3.3), ("low", 3.0)] {
        let v = n.volts(&b, net);
        assert!((v - want).abs() < 0.03, "{net}: {v}");
    }
    // The 7805 passes 0.1 + 0.1 A on, the buck converter turns 0.3 A at 3 V into a third.
    let amps = look(&b, 1).amps;
    assert!((amps - (0.21 + 0.114 + 0.01)).abs() < 0.01, "{amps}");
    b.set_axis(1, 1, 6.0);
    run(&mut b, 100, &env);
    let v = n.volts(&b, "five");
    assert!((v - 4.2).abs() < 0.05, "too little to spare: {v}");
    // Twenty volts to lose at 0.2 A is too hot to work without a heatsink.
    b.set_axis(1, 1, 25.0);
    let mut seen = Vec::new();
    for _ in 0..60 {
        run(&mut b, 200, &env);
        seen.extend(b.take_events().into_iter().filter(|e| e.what != "resistor_hot"));
    }
    assert_eq!(seen, [Event { part: 2, what: "regulator_hot" }]);
}

/// A supply that gives less than a board asks for sags; it must not run away.
#[test]
fn a_low_limit_starves_a_board_gently() {
    let mut n = Nets::default();
    let mut b = board("starved");
    let parts = vec![
        n.part(1, "esp32", 0.0, &[("VIN", "in"), ("GND", "gnd"), ("3V3", "v")]),
        n.part(2, "psu", 0.0, &[("+", "in"), ("-", "gnd")]),
        n.part(3, "ws2812", 0.0, &[("VCC", "in"), ("GND", "gnd")]),
    ];
    b.rewire(BoardDef { parts, wires: vec![] });
    b.set_axis(2, 2, 0.02);
    b.set_input(2, 1.0);
    for _ in 0..500 {
        run(&mut b, 1, &Env::default());
        let v = n.volts(&b, "in");
        assert!((-0.1..5.1).contains(&v), "{v}");
    }
    assert!(!look(&b, 1).broken && !look(&b, 3).broken);
    b.set_axis(2, 2, 0.5);
    run(&mut b, 300, &Env::default());
    assert!(look(&b, 1).powered, "with enough it starts");
}

#[test]
fn a_small_stepper_turns_and_takes_current() {
    let mut n = Nets::default();
    let mut b = board("stepper");
    let parts = vec![
        n.part(1, "psu", 0.0, &[("+", "v"), ("-", "gnd")]),
        n.part(2, "stepper", 0.0, &[("VCC", "v"), ("GND", "gnd"), ("IN1", "i1"), ("IN2", "i2"), ("IN3", "i3"), ("IN4", "i4")]),
        n.part(3, "keypad", 0.0, &[("R1", "v"), ("C1", "i1"), ("C2", "i2"), ("C3", "i3"), ("C4", "i4")]),
    ];
    b.rewire(BoardDef { parts, wires: vec![] });
    b.set_input(1, 1.0);
    // One coil after the other, by hand.
    for step in 0..40 {
        b.set_input(3, (step % 4 + 1) as f64);
        run(&mut b, 5, &Env::default());
    }
    let l = look(&b, 2);
    assert!((l.level * 2037.9 - 39.0).abs() < 0.1, "{}", l.level * 2037.9);
    assert!((look(&b, 1).amps - 0.08).abs() < 0.01, "{}", look(&b, 1).amps);
}

/// What the game held a pin at is gone with the wire.
#[test]
fn a_wire_taken_away_lets_go_of_the_pin() {
    let mut n = Nets::default();
    let mut b = board("pin_c3");
    let chip = [("4", "a"), ("5", "b"), ("5V", "vin"), ("3V3", "v"), ("GND", "gnd")];
    let bare = n.chip("esp32c3", &chip);
    let wired = n.part(1, "esp32c3", 0.0, &[("4", "gnd"), ("5", "v"), ("5V", "vin"), ("3V3", "v"), ("GND", "gnd")]);
    b.rewire(BoardDef { parts: vec![bare.clone()], wires: vec![] });
    b.set_usb(1, true);
    let env = Env::default();
    run(&mut b, 300, &env);
    b.flash(1, &root().join("build/proof/pin_c3"), "pin_proof", &boot_app0()).unwrap();
    run(&mut b, 500, &env);
    for (def, want) in [(&bare, "10"), (&wired, "1"), (&bare, "10"), (&wired, "1")] {
        b.rewire(BoardDef { parts: vec![def.clone()], wires: vec![] });
        run(&mut b, 100, &env);
        b.serial_take(1);
        run(&mut b, 100, &env);
        let out = String::from_utf8_lossy(&b.serial_take(1)).into_owned();
        assert_eq!(out.lines().last(), Some(want), "{out}");
    }
}

