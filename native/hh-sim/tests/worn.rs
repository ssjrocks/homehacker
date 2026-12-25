//! Used parts: what their faults do in a circuit, and what a multimeter says about them.
use hh_sim::board::COPPER;
use hh_sim::worn::{Trial, read};

fn n(net: u16) -> u16 {
    COPPER + net
}

/// A layout with parts as (kind, value, pins, extra), each net a hole of its own.
fn layout(parts: &[(&str, f64, &[(&str, u16)], &str)]) -> String {
    let all: Vec<String> = (parts.iter().enumerate())
        .map(|(i, (kind, value, pins, extra))| {
            let pins: Vec<String> = pins.iter().map(|(p, at)| format!("\"{p}\":{}", n(*at))).collect();
            format!("{{\"id\":{},\"kind\":\"{kind}\",\"color\":\"red\",\"value\":{value},\"pins\":{{{}}}{extra}}}", i + 1, pins.join(","))
        })
        .collect();
    format!("{{\"parts\":[{}],\"wires\":[]}}", all.join(","))
}

fn worn(fault: &str, amount: f64) -> String {
    format!(",\"worn\":{{\"fault\":\"{fault}\",\"amount\":{amount}}}")
}

fn meter(dial: &str, kind: &str, value: f64, pins: [&str; 2], extra: &str) -> f64 {
    read(&layout(&[(kind, value, &[(pins[0], 1), (pins[1], 2)], extra)]), dial, n(1), n(2)).unwrap()
}

/// How a motor on a lithium cell gets on: turns a second, and amps.
fn motor(motor: &str, cell: &str) -> (f64, f64) {
    let cell = format!(",\"input\":[1,0,0]{cell}");
    let mut t = Trial::new(&layout(&[("lipo", 1000.0, &[("+", 1), ("-", 0)], &cell), ("motor", 0.0, &[("+", 1), ("-", 0)], motor)])).unwrap();
    t.run(1500);
    let l = t.looks().into_iter().find(|(id, _)| *id == 2).unwrap().1;
    (l.level, l.amps)
}

#[test]
fn the_meter_knows_good_parts() {
    let ohms = meter("ohms", "resistor", 4700.0, ["1", "2"], "");
    assert!((ohms - 4700.0).abs() < 5.0, "{ohms}");
    let ohms = meter("ohms", "motor", 0.0, ["+", "-"], "");
    assert!((3.0..6.0).contains(&ohms), "{ohms}");
    let ohms = meter("ohms", "resistor", 1e6, ["1", "2"], "");
    assert!((ohms / 1e6 - 1.0).abs() < 0.01, "{ohms}");
    let drop = meter("diode", "led", 0.0, ["A", "K"], "");
    assert!((1.6..2.0).contains(&drop), "{drop}");
    assert!(meter("diode", "led", 0.0, ["K", "A"], "").is_infinite(), "the wrong way round nothing gets through");
    assert!(meter("ohms", "led", 0.0, ["A", "K"], "").is_infinite());
    for c in [100e-9, 10e-6, 470e-6, 22e-12] {
        let f = meter("farads", "capacitor", c, ["1", "2"], "");
        assert!((f / c - 1.0).abs() < 0.06, "{c}: {f}");
    }
    assert!(meter("ohms", "capacitor", 100e-6, ["1", "2"], "") > 1e5, "a full capacitor lets nothing through");
    let v = meter("volts", "lipo", 1000.0, ["+", "-"], ",\"input\":[1,0,0]");
    assert!((4.0..4.25).contains(&v), "{v}");
}

#[test]
fn the_meter_finds_faults() {
    for (kind, pins) in [("resistor", ["1", "2"]), ("motor", ["+", "-"]), ("buzzer", ["+", "-"])] {
        assert!(meter("ohms", kind, 100.0, pins, &worn("dead", 1.0)).is_infinite(), "{kind}");
    }
    assert!(meter("diode", "led", 0.0, ["A", "K"], &worn("dead", 1.0)).is_infinite());
    assert!(meter("ohms", "capacitor", 100e-6, ["1", "2"], &worn("short", 1.0)) < 1.0);
    let f = meter("farads", "capacitor", 100e-6, ["1", "2"], &worn("weak", 0.8));
    assert!((f / 20e-6 - 1.0).abs() < 0.03, "{f}");
    let worn_out = meter("ohms", "motor", 0.0, ["+", "-"], &worn("weak", 0.7));
    assert!(worn_out > 25.0, "{worn_out}");
    let v = meter("volts", "lipo", 1000.0, ["+", "-"], &(worn("dead", 1.0) + ",\"input\":[1,0,0]"));
    assert!(v.abs() < 0.01, "{v}");
    // A tired cell looks fine as long as nobody asks anything of it.
    let v = meter("volts", "lipo", 1000.0, ["+", "-"], &(worn("weak", 0.6) + ",\"input\":[1,0,0]"));
    assert!(v > 4.0, "{v}");
    let pressed = meter("ohms", "button", 0.0, ["A1", "B1"], &worn("stuck", 1.0));
    assert!(pressed < 1.0 && meter("ohms", "button", 0.0, ["A1", "B1"], "").is_infinite(), "{pressed}");
}

#[test]
fn a_used_motor_shows_its_age() {
    let (fresh, amps) = motor("", "");
    assert!(fresh > 80.0 && amps > 0.1, "{fresh} {amps}");
    let (old, _) = motor(&worn("weak", 0.6), "");
    assert!(old > 10.0 && old < fresh * 0.75, "{old} of {fresh}");
    let (stuck, much) = motor(&worn("stuck", 1.0), "");
    assert!(stuck == 0.0 && much > amps * 1.5, "{stuck} {much}");
    let (dead, none) = motor(&worn("dead", 1.0), "");
    assert!(dead.abs() < 1e-6 && none.abs() < 1e-6, "{dead} {none}");
    let (tired, _) = motor("", &worn("weak", 0.8));
    assert!(tired < fresh * 0.9, "{tired} of {fresh}");
}

/// The same fault does the same thing on a board that runs in step with the game.
#[test]
fn a_shorted_capacitor_pulls_a_supply_down() {
    let supply = ",\"input\":[1,9,0]";
    let with = |cap: &str| {
        let mut t = Trial::new(&layout(&[
            ("batt9v", 500.0, &[("+", 1), ("-", 0)], supply),
            ("lm7805", 0.0, &[("IN", 1), ("GND", 0), ("OUT", 2)], ""),
            ("capacitor", 100e-6, &[("1", 2), ("2", 0)], cap),
            ("resistor", 330.0, &[("1", 2), ("2", 3)], ""),
            ("led", 0.0, &[("A", 3), ("K", 0)], ""),
        ]))
        .unwrap();
        t.run(300);
        (t.volts(n(2), n(0)).unwrap(), t.looks().into_iter().find(|(id, _)| *id == 5).unwrap().1.level)
    };
    let (v, lit) = with("");
    assert!((v - 5.0).abs() < 0.1 && lit > 0.3, "{v} {lit}");
    let (v, lit) = with(&worn("short", 1.0));
    assert!(v < 1.0 && lit < 0.05, "{v} {lit}");
}
