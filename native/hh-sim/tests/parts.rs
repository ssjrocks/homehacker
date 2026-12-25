//! The parts of the shop, in circuits and with real firmware. Build the sketches first:
//! tools/build_test_sketches.sh
use hh_sim::board::*;
use hh_sim::devices::Env;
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

/// A part with each pin named after the net it is on. Every net gets a column of its own.
struct Nets(Vec<String>);

impl Nets {
    fn hole(&mut self, net: &str) -> u16 {
        let at = self.0.iter().position(|n| n == net).unwrap_or_else(|| {
            self.0.push(net.into());
            self.0.len() - 1
        });
        assert!(at < 60, "out of columns");
        (2 + 5 * (at / 30)) as u16 * 64 + (at % 30) as u16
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
}

fn run(b: &mut Board, ms: usize, env: &Env) {
    for _ in 0..ms {
        b.step(env);
    }
}

fn look(b: &Board, id: u32) -> Look {
    b.looks().into_iter().find(|(i, _)| *i == id).unwrap().1
}

fn volts(b: &Board, n: &mut Nets, net: &str) -> f64 {
    b.volts(n.hole(net), n.hole("gnd")).unwrap()
}

#[test]
fn sensors_without_a_chip() {
    let mut n = Nets(Vec::new());
    let mut b = board("analog");
    let parts = vec![
        n.part(1, "lipo", 500.0, &[("+", "v"), ("-", "gnd")]),
        n.part(2, "ldr", 0.0, &[("1", "v"), ("2", "light")]),
        n.part(3, "resistor", 10_000.0, &[("1", "light"), ("2", "gnd")]),
        n.part(4, "thermistor", 0.0, &[("1", "v"), ("2", "warm")]),
        n.part(5, "resistor", 10_000.0, &[("1", "warm"), ("2", "gnd")]),
        n.part(6, "tmp36", 0.0, &[("VCC", "v"), ("OUT", "tmp"), ("GND", "gnd")]),
        n.part(7, "joystick", 0.0, &[("VCC", "v"), ("GND", "gnd"), ("VRX", "x"), ("VRY", "y"), ("SW", "sw")]),
        n.part(8, "pir", 0.0, &[("VCC", "v"), ("OUT", "pir"), ("GND", "gnd")]),
        n.part(9, "touch", 0.0, &[("VCC", "v"), ("SIG", "touch"), ("GND", "gnd")]),
        n.part(10, "keypad", 0.0, &[("R1", "v"), ("C3", "key"), ("R2", "r2"), ("C1", "c1")]),
        n.part(11, "resistor", 10_000.0, &[("1", "key"), ("2", "gnd")]),
    ];
    b.rewire(BoardDef { parts, wires: vec![] });
    b.set_input(1, 1.0);
    let mut env = Env { light: 10.0, temperature: 25.0, ..Env::default() };
    run(&mut b, 20, &env);
    let v = volts(&b, &mut n, "v");
    assert!((volts(&b, &mut n, "light") / v - 0.4).abs() < 0.01, "15 k over 10 k");
    assert!((volts(&b, &mut n, "warm") / v - 0.5).abs() < 0.005, "10 k at 25 degrees");
    assert!((volts(&b, &mut n, "tmp") - 0.75).abs() < 0.01);
    assert!((volts(&b, &mut n, "x") / v - 0.5).abs() < 0.01);
    assert!(volts(&b, &mut n, "pir") < 0.1 && volts(&b, &mut n, "touch") < 0.1);
    (env.light, env.motion) = (1000.0, true);
    b.set_axis(7, 0, 1.0);
    b.set_axis(7, 1, -1.0);
    b.set_input(9, 1.0);
    b.set_input(10, 3.0);
    run(&mut b, 20, &env);
    assert!(volts(&b, &mut n, "light") / v > 0.9);
    assert!(volts(&b, &mut n, "x") / v > 0.99 && volts(&b, &mut n, "y") / v < 0.01);
    assert!(volts(&b, &mut n, "pir") > 2.8 && volts(&b, &mut n, "touch") > 3.5);
    assert!(volts(&b, &mut n, "key") > 3.5, "key 3 joins row 1 and column 3");
    env.motion = false;
    run(&mut b, 2000, &env);
    assert!(volts(&b, &mut n, "pir") > 2.8, "it holds on for a while");
    run(&mut b, 1000, &env);
    assert!(volts(&b, &mut n, "pir") < 0.1);
}

/// The more water, the fewer volts. The switch box turns on what gets 2 V, and nothing without power.
#[test]
fn soil_sensor_and_switch_box() {
    let mut n = Nets(Vec::new());
    let mut b = board("greenhouse");
    let parts = vec![
        n.part(1, "lipo", 500.0, &[("+", "v"), ("-", "gnd")]),
        n.part(2, "soil", 0.0, &[("VCC", "v"), ("GND", "gnd"), ("AO", "ao")]),
        n.part(3, "switchbox", 0.0, &[("VCC", "v"), ("GND", "gnd"), ("FAN", "fan"), ("HEAT", "heat"), ("PUMP", "pump")]),
        n.part(4, "button", 0.0, &[("A1", "v"), ("B1", "fan")]),
        n.part(5, "button", 0.0, &[("A1", "v"), ("B1", "pump")]),
    ];
    b.rewire(BoardDef { parts, wires: vec![] });
    b.set_input(1, 1.0);
    let env = Env::default();
    run(&mut b, 100, &env);
    let dry = volts(&b, &mut n, "ao");
    assert!((2.4..2.55).contains(&dry), "{dry}");
    b.set_input(2, 1.0);
    run(&mut b, 50, &env);
    let wet = volts(&b, &mut n, "ao");
    assert!((0.9..1.1).contains(&wet), "{wet}");
    assert!(look(&b, 3).powered && look(&b, 3).level == 0.0);
    b.set_input(4, 1.0);
    run(&mut b, 50, &env);
    assert_eq!(look(&b, 3).level, 1.0, "the fan alone");
    b.set_input(5, 1.0);
    run(&mut b, 50, &env);
    assert_eq!(look(&b, 3).level, 5.0, "fan and pump");
    b.set_input(1, 0.0);
    run(&mut b, 50, &env);
    let after = (volts(&b, &mut n, "v"), look(&b, 3).powered, look(&b, 3).level);
    assert!(!after.1 && after.2 == 0.0, "nothing without power: {after:?}");
}

#[test]
fn transistors_relay_and_motor() {
    let mut n = Nets(Vec::new());
    let mut b = board("motor");
    let parts = vec![
        n.part(1, "lipo", 500.0, &[("+", "v"), ("-", "gnd")]),
        n.part(2, "motor", 0.0, &[("+", "v"), ("-", "c")]),
        n.part(3, "npn", 0.0, &[("C", "c"), ("B", "b"), ("E", "gnd")]),
        n.part(4, "resistor", 330.0, &[("1", "go"), ("2", "b")]),
        n.part(5, "button", 0.0, &[("A1", "v"), ("B1", "go")]),
        n.part(6, "relay", 0.0, &[("VCC", "v"), ("GND", "gnd"), ("IN", "go"), ("COM", "v"), ("NO", "no"), ("NC", "nc")]),
        n.part(9, "motor", 0.0, &[("+", "v"), ("-", "d")]),
        n.part(10, "mosfet", 0.0, &[("D", "d"), ("G", "go"), ("S", "gnd")]),
        n.part(11, "resistor", 10_000.0, &[("1", "go"), ("2", "gnd")]),
        n.part(12, "rgbled", 0.0, &[("R", "r"), ("G", "g"), ("B", "bl"), ("K", "gnd")]),
        n.part(13, "resistor", 220.0, &[("1", "v"), ("2", "r")]),
        n.part(14, "seg7", 0.0, &[("A", "r"), ("B", "a"), ("COM", "gnd")]),
        n.part(15, "diode", 0.0, &[("A", "v"), ("K", "dk")]),
        n.part(16, "resistor", 1000.0, &[("1", "dk"), ("2", "gnd")]),
        n.part(17, "resistor", 1000.0, &[("1", "no"), ("2", "gnd")]),
        n.part(18, "resistor", 1000.0, &[("1", "nc"), ("2", "gnd")]),
    ];
    b.rewire(BoardDef { parts, wires: vec![] });
    b.set_input(1, 1.0);
    let env = Env::default();
    run(&mut b, 100, &env);
    assert!(look(&b, 2).level.abs() < 0.5 && look(&b, 9).level.abs() < 0.5, "nothing turns");
    assert!(volts(&b, &mut n, "nc") > 3.5 && volts(&b, &mut n, "no") < 0.1);
    let drop = volts(&b, &mut n, "v") - volts(&b, &mut n, "dk");
    assert!((0.55..0.8).contains(&drop), "a diode takes 0.7 V, not {drop}");
    let glow = look(&b, 12).frame.unwrap();
    assert!(glow[0] > 100 && glow[1] == 0, "{glow:?}");
    assert!(look(&b, 14).frame.unwrap()[0] > 60);
    b.set_input(5, 1.0);
    run(&mut b, 1500, &env);
    let (m, f) = (look(&b, 2), look(&b, 9));
    println!("transistor: {m:?}\nMOSFET: {f:?}\ncollector {:.2} V", volts(&b, &mut n, "c"));
    assert!((60.0..120.0).contains(&m.level) && f.level >= m.level, "{} and {} turns a second", m.level, f.level);
    assert!((0.1..0.5).contains(&f.amps), "{} A", f.amps);
    assert!(volts(&b, &mut n, "no") > 3.5 && volts(&b, &mut n, "nc") < 0.1, "the relay has switched");
    assert_eq!(b.take_events(), []);
}

fn boot_app0() -> PathBuf {
    std::env::home_dir()
        .unwrap()
        .join(".arduino15/packages/esp32/hardware/esp32/3.3.12/tools/partitions/boot_app0.bin")
}

/// Everything that talks to a chip, on one board, read by the library the game ships.
fn everything(kind: &str, dir: &str, pins: [&str; 8], power: (&str, &str), rgb: bool) {
    let mut n = Nets(Vec::new());
    let mut b = board(dir);
    let [trig, echo, dht, strip, sda, scl, clk, dt] = pins;
    let nets = ["trig", "echo", "dht", "strip", "sda", "scl", "clk", "dt"];
    let mut chip: Vec<(&str, &str)> = [trig, echo, dht, strip, sda, scl, clk, dt].into_iter().zip(nets).collect();
    chip.extend([(power.0, "vin"), (power.1, "v"), ("GND", "gnd")]);
    let i2c = [("VCC", "v"), ("GND", "gnd"), ("SDA", "sda"), ("SCL", "scl")];
    let mut parts = vec![
        n.part(1, kind, 0.0, &chip),
        n.part(2, "hcsr04", 0.0, &[("VCC", "v"), ("GND", "gnd"), ("TRIG", "trig"), ("ECHO", "echo")]),
        n.part(3, "dht22", 0.0, &[("VCC", "v"), ("GND", "gnd"), ("DATA", "dht")]),
        n.part(4, "ws2812", 0.0, &[("VCC", "v"), ("GND", "gnd"), ("DIN", "strip")]),
        n.part(5, "encoder", 0.0, &[("VCC", "v"), ("GND", "gnd"), ("CLK", "clk"), ("DT", "dt")]),
        n.part(6, "resistor", 100.0, &[("1", "v"), ("2", "half")]),
        n.part(7, "resistor", 100.0, &[("1", "half"), ("2", "gnd")]),
    ];
    for (i, kind) in ["sht31", "bh1750", "compass", "mlx90614", "ds3231", "lcd1602"].iter().enumerate() {
        parts.push(n.part(10 + i as u32, kind, 0.0, &i2c));
    }
    let mut more = i2c.to_vec();
    more.push(("A2", "half"));
    parts.push(n.part(20, "ads1115", 0.0, &more));
    let mut more = i2c.to_vec();
    more.extend([("VIN+", "v"), ("VIN-", "load")]);
    parts.push(n.part(21, "ina219", 0.0, &more));
    parts.push(n.part(22, "resistor", 100.0, &[("1", "load"), ("2", "gnd")]));
    b.rewire(BoardDef { parts, wires: vec![] });
    b.set_usb(1, true);
    let env = Env {
        temperature: 23.5,
        humidity: 51.0,
        light: 640.0,
        distance: 0.75,
        target: 36.6,
        clock: 15.0 * 3600.0 + 42.0 * 60.0,
        mag: [0.0, -20.0, -43.0], // x points east
        ..Env::default()
    };
    run(&mut b, 300, &env);
    b.flash(1, &root().join("build/proof").join(dir), "parts_proof", &boot_app0()).unwrap();
    let t = std::time::Instant::now();
    let mut out = String::new();
    let mut ms = 0;
    while ms < 6000 && !out.contains("done") {
        run(&mut b, 50, &env);
        ms += 50;
        out += &String::from_utf8_lossy(&b.serial_take(1));
    }
    for (at, turn) in [2.0, 1.0].into_iter().enumerate() {
        b.set_input(5, turn);
        run(&mut b, 200, &env);
        out += &String::from_utf8_lossy(&b.serial_take(1));
        assert!(out.contains(&format!("knob {}", 2 - at)), "{out}");
    }
    println!("{ms} ms of {kind} took {:?}\n{out}", t.elapsed());
    let t = std::time::Instant::now();
    run(&mut b, 1000, &env);
    println!("a second of {kind} with everything on it takes {:?}", t.elapsed());
    let number = |line: &str, at: usize| -> f64 {
        let l = out.lines().find(|l| l.starts_with(line)).unwrap_or_else(|| panic!("no {line} in {out}"));
        l.split_whitespace().nth(at).unwrap().parse().unwrap()
    };
    let near = |line: &str, at: usize, want: f64, off: f64| {
        let v = number(line, at);
        assert!((v - want).abs() <= off, "{line}: {v}, not {want}");
    };
    let supply = volts(&b, &mut n, "v");
    near("dht", 1, 1.0, 0.0);
    near("dht", 2, 23.5, 0.3);
    near("dht", 3, 51.0, 1.5);
    near("sht", 1, 1.0, 0.0);
    near("sht", 2, 23.5, 0.3);
    near("sht", 3, 51.0, 1.0);
    near("cm", 1, 75.0, 2.0);
    near("lux", 1, 640.0, 3.0);
    near("north", 1, 90.0, 3.0);
    near("object", 1, 36.6, 0.3);
    near("adc", 1, volts(&b, &mut n, "half"), 0.03);
    near("amps", 1, volts(&b, &mut n, "load") * 10.0, 1.0);
    near("amps", 2, supply, 0.1);
    near("clock", 1, 2026.0, 0.0);
    near("clock", 2, 15.0, 0.0);
    near("clock", 3, 42.0, 0.0);
    let strip = look(&b, 4).frame.unwrap();
    assert_eq!(strip.len(), 24);
    assert_eq!(strip[..6], [0, 255, 0, 30, 225, 1], "the first two LEDs of the strip");
    assert_eq!(strip[21..], [210, 45, 7], "the last one");
    let lcd = look(&b, 15).frame.unwrap();
    assert!(lcd.chunks(3).filter(|c| c[0] == 235).count() > 60, "words on the LCD");
    if rgb {
        let c = look(&b, 1).frame.unwrap();
        assert!(c[0] > 0 && c[0] == c[1] && c[1] == c[2], "the board's own colour LED is white: {c:?}");
    }
    assert_eq!(b.take_events(), []);
}

#[test]
fn everything_on_a_nano() {
    everything("nano", "parts_avr", ["D2", "D3", "D4", "D5", "A4", "A5", "D6", "D7"], ("VIN", "5V"), false);
}

#[test]
fn everything_on_an_uno() {
    let dir = root().join("build/proof");
    let _ = std::fs::create_dir_all(dir.join("parts_uno"));
    std::fs::copy(dir.join("parts_avr/parts_proof.ino.hex"), dir.join("parts_uno/parts_proof.ino.hex")).unwrap();
    everything("uno", "parts_uno", ["D2", "D3", "D4", "D5", "A4", "A5", "D6", "D7"], ("VIN", "5V"), false);
}

#[test]
fn everything_on_a_c3() {
    everything("esp32c3", "parts_c3", ["4", "3", "2", "1", "8", "9", "6", "7"], ("5V", "3V3"), false);
}

#[test]
fn everything_on_an_esp32() {
    everything("esp32", "parts_esp32", ["13", "14", "27", "26", "21", "22", "18", "19"], ("VIN", "3V3"), false);
}

#[test]
fn everything_on_an_s3() {
    everything("esp32s3", "parts_s3", ["4", "5", "6", "7", "8", "9", "10", "11"], ("5V", "3V3"), true);
}

#[test]
fn everything_on_a_c6() {
    everything("esp32c6", "parts_c6", ["4", "5", "6", "7", "0", "1", "10", "11"], ("5V", "3V3"), true);
}
