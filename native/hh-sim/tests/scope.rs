//! The oscilloscope on real firmware, and the bench supply.
use hh_sim::board::*;
use hh_sim::devices::Env;
use hh_sim::scope::{COLUMNS, Picture, Settings};
use std::path::PathBuf;

fn root() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../..")
}

fn board(name: &str) -> Board {
    let dir = root().join("build/board-test").join(format!("scope-{name}"));
    let _ = std::fs::remove_dir_all(&dir);
    Board::new(Config {
        emulator: root().join("vendor/esp-emu/esp-emu"),
        save_dir: dir,
        ssid: "garage".into(),
        password: "solderfumes".into(),
    })
}

/// A net's hole: each has a column of its own.
fn h(net: &str) -> u16 {
    const NETS: [&str; 14] =
        ["v", "gnd", "vin", "trig", "echo", "dht", "strip", "sda", "scl", "clk", "dt", "pwm", "rc", "led"];
    2 * 64 + NETS.iter().position(|n| *n == net).unwrap() as u16
}

fn part(id: u32, kind: &str, value: f64, pins: &[(&str, &str)]) -> PartDef {
    let pins = pins.iter().map(|(n, net)| (n.to_string(), h(net))).collect();
    PartDef { id, kind: kind.into(), value, color: "red".into(), pins, place: 0 }
}

fn run(b: &mut Board, ms: usize) {
    let env = Env { temperature: 23.5, humidity: 51.0, distance: 0.75, ..Env::default() };
    (0..ms).for_each(|_| b.step(&env));
}

fn look(b: &Board, id: u32) -> Look {
    b.looks().into_iter().find(|(i, _)| *i == id).unwrap().1
}

fn probe(a: &str, other: Option<&str>, span: f64, rising: bool) -> Settings {
    Settings { probes: [Some(h(a)), other.map(h)], ground: None, span, source: 0, rising, wait: true, hold: false }
}

fn boot_app0() -> PathBuf {
    std::env::home_dir().unwrap().join(".arduino15/packages/esp32/hardware/esp32/3.3.12/tools/partitions/boot_app0.bin")
}

/// Runs of high and low in a picture, in microseconds, from the trigger on.
fn pulses(p: &Picture, lane: usize, span: f64) -> Vec<(bool, f64)> {
    let us = span * 1e6 / COLUMNS as f64;
    let l = &p.lanes[lane];
    let mid = p.stats[lane].map_or(1.0, |s| (s.min + s.max) / 2.0) as f32;
    let mut out: Vec<(bool, f64)> = Vec::new();
    for c in l[COLUMNS / 5 + 1..].iter() {
        let high = (c.0 + c.1) / 2.0 > mid;
        match out.last_mut() {
            Some(o) if o.0 == high => o.1 += us,
            _ => out.push((high, us)),
        }
    }
    out
}

/// The bytes on an I2C bus, read off a picture the way a logic analyser would.
fn decode_i2c(p: &Picture) -> Vec<u8> {
    let high = |c: (f32, f32)| (c.0 + c.1) / 2.0 > 1.6;
    let (mut bits, mut last) = (Vec::new(), true);
    for (d, c) in p.lanes[0][COLUMNS / 5 + 2..].iter().zip(&p.lanes[1][COLUMNS / 5 + 2..]) {
        if high(*c) && !last {
            bits.push(high(*d) as u8);
        }
        last = high(*c);
    }
    bits.chunks_exact(9).map(|b| b[..8].iter().fold(0, |a, x| a << 1 | x)).collect()
}

fn proof(kind: &str, dir: &str, pins: [&str; 6], power: (&str, &str)) {
    let nets = ["trig", "echo", "dht", "strip", "sda", "scl"];
    let looks = [
        ("echo", None, 0.01, true),
        ("trig", None, 0.0001, true),
        ("dht", None, 0.005, false),
        ("sda", Some("scl"), 0.0012, false),
        ("strip", None, 0.00005, true),
    ];
    std::thread::scope(|s| {
        for (net, second, span, rising) in looks {
            s.spawn(move || {
                let mut chip: Vec<(&str, &str)> = pins.into_iter().zip(nets).collect();
                chip.extend([(power.0, "vin"), (power.1, "v"), ("GND", "gnd")]);
                let mut b = board(&format!("{dir}-{net}"));
                b.rewire(BoardDef {
                    parts: vec![
                        part(1, kind, 0.0, &chip),
                        part(2, "hcsr04", 0.0, &[("VCC", "v"), ("GND", "gnd"), ("TRIG", "trig"), ("ECHO", "echo")]),
                        part(3, "dht22", 0.0, &[("VCC", "v"), ("GND", "gnd"), ("DATA", "dht")]),
                        part(4, "ws2812", 0.0, &[("VCC", "v"), ("GND", "gnd"), ("DIN", "strip")]),
                        part(10, "sht31", 0.0, &[("VCC", "v"), ("GND", "gnd"), ("SDA", "sda"), ("SCL", "scl")]),
                    ],
                    wires: vec![],
                });
                b.set_usb(1, true);
                run(&mut b, 300);
                b.flash(1, &root().join("build/proof").join(dir), "parts_proof", &boot_app0()).unwrap();
                b.set_scope(Some(probe(net, second, span, rising)));
                let mut out = String::new();
                let mut last = Picture::default();
                let mut left = 30;
                for _ in 0..4000 {
                    run(&mut b, 1);
                    let p = b.picture().unwrap();
                    if p.triggered {
                        last = p.clone();
                    }
                    out += &String::from_utf8_lossy(&b.serial_take(1));
                    // Each line is used once, so its last picture is the one to look at, except
                    // for the bus: there the first sensor's reading is the one that is known.
                    let enough = if net == "sda" { out.contains("sht") } else { out.contains("done") };
                    left -= enough as i32 * if net == "sda" { 30 } else { 1 };
                    if left <= 0 {
                        break;
                    }
                }
                let seen = pulses(&last, 0, span);
                let st = last.stats[0].unwrap();
                println!("{dir} {net}: {st:?} {:?}", &seen[..seen.len().min(12)]);
                let volts = if dir == "parts_avr" { 4.9 } else { 3.3 };
                assert!((st.max - volts).abs() < 0.35 && st.min < 0.2, "{dir} {net}: {st:?}");
                match net {
                    "echo" => assert!((seen[0].1 - 4350.0).abs() < 90.0, "75 cm there and back"),
                    "trig" => assert!((9.0..20.0).contains(&seen[0].1), "ten microseconds"),
                    "dht" => {
                        // The answer is 80 us low, 80 high, and 40 bits whose high part tells them.
                        let at = seen.windows(2).position(|w| (w[0].1 - 80.0).abs() < 25.0 && (w[1].1 - 80.0).abs() < 25.0);
                        let bits: Vec<_> = seen[at.expect("its answer") + 3..].iter().step_by(2).take(16).collect();
                        let v = bits.iter().fold(0, |a, b| a << 1 | (b.1 > 50.0) as u32);
                        assert!((v as i32 - 510).abs() < 20, "{v} is 51 %");
                    }
                    "sda" => {
                        let bytes = decode_i2c(&last);
                        println!("{bytes:02x?}");
                        assert!([0x44 << 1, 0x44 << 1 | 1].contains(&bytes[0]), "the SHT31's address: {bytes:02x?}");
                    }
                    _ => {
                        // The first LED is (0, 255, 0): green first, so eight long pulses.
                        let ups: Vec<_> = seen.iter().filter(|p| p.0).map(|p| p.1).collect();
                        assert!(ups[..8].iter().all(|&u| u > 0.5) && ups[9..15].iter().all(|&u| u < 0.55), "{ups:?}");
                    }
                }
            });
        }
    });
}

#[test]
fn sees_a_nanos_real_edges() {
    proof("nano", "parts_avr", ["D2", "D3", "D4", "D5", "A4", "A5"], ("VIN", "5V"));
}

#[test]
fn sees_a_c3s_real_edges() {
    proof("esp32c3", "parts_c3", ["4", "3", "2", "1", "8", "9"], ("5V", "3V3"));
}

#[test]
fn pwm_and_what_a_capacitor_makes_of_it() {
    // analogWrite(5, 64) on a Nano: 976 Hz, a quarter of the time; and the C3's 50 Hz servo pulse.
    for (kind, dir, sketch, pin, power, hz, duty) in [
        ("nano", "avr", "avr_proof", "D5", ("VIN", "5V"), 976.6, 0.25),
        ("esp32c3", "c3", "esp_proof", "4", ("5V", "3V3"), 50.0, 0.075),
    ] {
        let mut b = board(dir);
        b.rewire(BoardDef {
            parts: vec![
                part(1, kind, 0.0, &[(pin, "pwm"), (power.0, "vin"), (power.1, "v"), ("GND", "gnd")]),
                part(2, "resistor", 10_000.0, &[("1", "pwm"), ("2", "rc")]),
                part(3, "capacitor", 1e-6, &[("1", "rc"), ("2", "gnd")]),
            ],
            wires: vec![],
        });
        b.set_usb(1, true);
        run(&mut b, 20);
        b.flash(1, &root().join("build/proof").join(dir), sketch, &boot_app0()).unwrap();
        run(&mut b, 700);
        let t = std::time::Instant::now();
        run(&mut b, 400);
        let without = t.elapsed();
        b.set_scope(Some(Settings { wait: false, ..probe("pwm", Some("rc"), 5.0 / hz, true) }));
        let t = std::time::Instant::now();
        run(&mut b, 400);
        println!("400 ms of {kind}: {without:?} without, {:?} with the oscilloscope", t.elapsed());
        let p = b.picture().unwrap().clone();
        let (a, c) = (p.stats[0].unwrap(), p.stats[1].unwrap());
        println!("{a:?}\n{c:?}");
        assert!(p.triggered && (a.hz - hz).abs() < hz * 0.01 && (a.duty - duty).abs() < 0.01);
        assert!(a.max > 3.2 && a.min < 0.1);
        // The smoothed side: the average, with a ripple of (1 - d) * d * T / RC of the swing.
        assert!((c.mean - a.max * duty).abs() < 0.12, "{c:?}");
        let ripple = a.max * duty * (1.0 - duty) / hz / 0.01;
        if hz > 100.0 {
            assert!((c.max - c.min - ripple).abs() < ripple * 0.35, "{} and not {ripple}", c.max - c.min);
        }
    }
}

#[test]
fn bench_supply_runs_a_board_and_limits_its_current() {
    let mut b = board("psu");
    let led = |ohms: f64| BoardDef {
        parts: vec![
            part(1, "psu", 0.0, &[("+", "vin"), ("-", "gnd")]),
            part(2, "resistor", ohms, &[("1", "vin"), ("2", "led")]),
            part(3, "led", 0.0, &[("A", "led"), ("K", "gnd")]),
        ],
        wires: vec![],
    };
    b.rewire(led(330.0));
    run(&mut b, 20);
    assert_eq!(look(&b, 3).level, 0.0);
    b.set_input(1, 1.0);
    run(&mut b, 20);
    let l = look(&b, 1);
    assert!((l.volts - 5.0).abs() < 0.01 && (l.amps - 0.0092).abs() < 0.0006 && l.level == 0.0, "{l:?}");
    // Straight across an LED, held at 15 mA, it lives.
    b.set_axis(1, 2, 0.015);
    b.rewire(led(0.01));
    run(&mut b, 3000);
    let l = look(&b, 1);
    assert!((l.amps - 0.015).abs() < 1e-4 && l.level == 1.0 && l.volts < 2.3, "{l:?}");
    assert!(!look(&b, 3).broken);
    b.set_axis(1, 2, 0.5);
    run(&mut b, 3000);
    assert!(look(&b, 3).broken, "and at half an amp it doesn't");
    // A chip on it.
    b.rewire(BoardDef {
        parts: vec![
            part(1, "psu", 0.0, &[("+", "vin"), ("-", "gnd")]),
            part(5, "nano", 0.0, &[("5V", "vin"), ("GND", "gnd"), ("VIN", "v")]),
        ],
        wires: vec![],
    });
    run(&mut b, 50);
    assert!(look(&b, 5).powered, "{:?} {:?}", look(&b, 1), b.take_events());
    b.set_axis(1, 1, 9.0);
    run(&mut b, 50);
    assert!(look(&b, 5).broken, "9 V on its 5 V pin is too much");
}
