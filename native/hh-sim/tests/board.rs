//! Whole boards: parts in holes, wires, power, and real firmware.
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

/// Hole by row letter and column: "+" and "-" are the top rails.
fn h(name: &str) -> u16 {
    let (row, col) = name.split_at(1);
    "+-abcdefghij".find(row).unwrap() as u16 * 64 + col.parse::<u16>().unwrap()
}

fn part(id: u32, kind: &str, value: f64, pins: &[(&str, &str)]) -> PartDef {
    PartDef {
        id,
        kind: kind.into(),
        value,
        color: "red".into(),
        pins: pins.iter().map(|(n, at)| (n.to_string(), h(at))).collect(),
        place: 0,
    }
}

fn wire(a: &str, b: &str) -> WireDef {
    WireDef { a: h(a), b: h(b) }
}

fn run(b: &mut Board, ms: usize) {
    for _ in 0..ms {
        b.step(&Env::default());
    }
}

fn look(b: &Board, id: u32) -> Look {
    b.looks().into_iter().find(|(i, _)| *i == id).unwrap().1
}

#[test]
fn battery_resistor_led() {
    let mut b = board("led");
    let parts = |ohms| {
        vec![
            part(1, "batt9v", 500.0, &[("+", "+1"), ("-", "-1")]),
            part(2, "resistor", ohms, &[("1", "a5"), ("2", "a10")]),
            part(3, "led", 0.0, &[("A", "b10"), ("K", "b11")]),
        ]
    };
    let wires = vec![wire("+3", "c5"), wire("c11", "-3")];
    b.rewire(BoardDef { parts: parts(470.0), wires: wires.clone() });
    run(&mut b, 50);
    assert_eq!(look(&b, 3).level, 0.0, "the switch is off");
    b.set_input(1, 1.0);
    run(&mut b, 50);
    let l = look(&b, 3);
    assert!((l.amps - 0.0151).abs() < 0.001, "{l:?}");
    assert!((b.volts(h("a10"), h("a11")).unwrap() - 1.93).abs() < 0.08);
    // Without enough resistance it burns out, and then the circuit is open.
    b.rewire(BoardDef { parts: parts(22.0), wires });
    run(&mut b, 3000);
    assert!(b.take_events().contains(&Event { part: 3, what: "led_burnt" }));
    assert!(look(&b, 3).broken);
    assert!(look(&b, 2).amps.abs() < 1e-6);
}

#[test]
fn shorted_battery_trips_its_protection() {
    let mut b = board("short");
    b.rewire(BoardDef {
        parts: vec![part(1, "lipo", 500.0, &[("+", "+1"), ("-", "-1")])],
        wires: vec![wire("+3", "-3")],
    });
    b.set_input(1, 1.0);
    run(&mut b, 200);
    assert!(b.take_events().contains(&Event { part: 1, what: "battery_short" }));
    assert!(!look(&b, 1).powered);
}

fn boot_app0() -> PathBuf {
    std::env::home_dir()
        .unwrap()
        .join(".arduino15/packages/esp32/hardware/esp32/3.3.12/tools/partitions/boot_app0.bin")
}

#[test]
fn nano_on_a_board() {
    let mut b = board("nano");
    let nano = part(
        1, "nano", 0.0,
        &[("D13", "c1"), ("3V3", "c2"), ("A0", "c4"), ("A4", "c8"), ("A5", "c9"), ("5V", "c12"),
          ("GND", "c14"), ("VIN", "c15"), ("D9", "g4"), ("D5", "g8"), ("D2", "g11")],
    );
    b.rewire(BoardDef {
        parts: vec![
            nano,
            part(2, "resistor", 330.0, &[("1", "h8"), ("2", "h20")]),
            part(3, "led", 0.0, &[("A", "i20"), ("K", "i21")]),
            part(4, "servo", 0.0, &[("SIG", "h4"), ("VCC", "+20"), ("GND", "-20")]),
            part(5, "pot", 10_000.0, &[("1", "a20"), ("W", "a21"), ("3", "a22")]),
            part(6, "button", 0.0, &[("A1", "e25"), ("A2", "e27"), ("B1", "f25"), ("B2", "f27")]),
            part(7, "bmp280", 0.0, &[("VCC", "j25"), ("GND", "j26"), ("SCL", "j28"), ("SDA", "j29")]),
        ],
        wires: vec![
            wire("a12", "+1"), wire("a14", "-1"), wire("j21", "-5"), wire("b20", "-6"), wire("b22", "+6"),
            wire("b21", "a4"), wire("d25", "-9"), wire("h27", "h11"), wire("a2", "i25"), wire("i26", "-10"),
            wire("a8", "i29"), wire("a9", "i28"),
        ],
    });
    b.set_usb(1, true);
    run(&mut b, 50);
    assert!(look(&b, 1).powered);
    b.flash(1, &root().join("build/proof/avr"), "avr_proof", &boot_app0()).unwrap();
    b.set_input(5, 0.25);
    run(&mut b, 1300);
    b.set_input(6, 1.0);
    run(&mut b, 1000);
    let out = String::from_utf8_lossy(&b.serial_take(1)).into_owned();
    println!("{out}\n{:?}\n{:?}", look(&b, 1), look(&b, 3));
    assert!(out.contains("id=0x58"), "the barometer answers over the wires");
    assert!(out.contains("adc=25"), "a quarter turn reads a quarter of full scale");
    assert!(out.contains("btn=1") && out.contains("btn=0"));
    // 25 % PWM into 330 ohm and a red LED: about 8 mA while on, 2 mA on average.
    let led = look(&b, 3).amps;
    assert!((0.0015..0.0026).contains(&led), "{led}");
    assert!((look(&b, 4).level - 92.7).abs() < 1.0);
    // Pull a wire: the sensor vanishes while the chip keeps running.
    assert!(b.take_events().is_empty());
}

#[test]
fn lipo_runs_a_supermini_but_browns_out_a_devkit() {
    for (kind, pins, dir, runs) in [
        ("esp32c3", vec![("5V", "c1"), ("GND", "c2"), ("3V3", "c3"), ("2", "c6")], "c3", true),
        ("esp32", vec![("VIN", "c1"), ("GND", "c2"), ("3V3", "c3"), ("2", "c6")], "esp32", false),
    ] {
        let mut b = board(kind);
        b.rewire(BoardDef {
            parts: vec![part(1, kind, 0.0, &pins), part(2, "lipo", 500.0, &[("+", "+1"), ("-", "-1")])],
            wires: vec![wire("+2", "a1"), wire("-2", "a2")],
        });
        b.set_usb(1, true);
        run(&mut b, 50);
        b.flash(1, &root().join("build/proof").join(dir), "esp_proof", &boot_app0()).unwrap();
        run(&mut b, 1200);
        let out = String::from_utf8_lossy(&b.serial_take(1)).into_owned();
        assert!(out.contains("t=1000"), "{out}");
        b.set_charge(2, 0.5);
        b.set_usb(1, false);
        run(&mut b, 5);
        assert!(!look(&b, 1).powered, "no cable, battery off");
        b.set_input(2, 1.0);
        run(&mut b, 50);
        println!("{kind} on a half-full cell: {:?} V", look(&b, 1).volts);
        assert_eq!(look(&b, 1).powered, runs);
    }
}

#[test]
fn a_gps_with_one_data_wire_is_heard() {
    // Every pin of the chip board is in a hole, as in the game: only what is wired counts as used.
    let c3 = [("5V", "c1"), ("GND", "c2"), ("3V3", "c3"), ("4", "c4"), ("3", "c5"), ("2", "c6"), ("1", "c7"),
        ("0", "c8"), ("5", "h1"), ("6", "h2"), ("7", "h3"), ("8", "h4"), ("9", "h5"), ("10", "h6"), ("20", "h7"), ("21", "h8")];
    let esp32 = [("3V3", "h1"), ("GND2", "h2"), ("15", "h3"), ("2", "h4"), ("4", "h5"), ("RX2", "h6"), ("TX2", "h7"),
        ("5", "h8"), ("18", "h9"), ("19", "h10"), ("21", "h11"), ("RX0", "h12"), ("TX0", "h13"), ("22", "h14"), ("23", "h15"), ("GND", "c2")];
    std::thread::scope(|s| {
        for (kind, dir, pins, rx, power) in
            [("esp32c3", "c3", &c3, "i6", "a3"), ("esp32", "esp32", &esp32, "i6", "i1")]
        {
            s.spawn(move || {
                let mut b = board(&format!("gps-{kind}"));
                b.rewire(BoardDef {
                    parts: vec![
                        part(1, kind, 0.0, pins),
                        part(2, "gps", 0.0, &[("VCC", "a20"), ("RX", "a21"), ("TX", "a22"), ("GND", "a23")]),
                    ],
                    wires: vec![wire(power, "b20"), wire("a2", "b23"), wire(rx, "b22")],
                });
                b.set_usb(1, true);
                run(&mut b, 50);
                b.flash(1, &root().join("build/proof").join(dir), "esp_proof", &boot_app0()).unwrap();
                run(&mut b, 2600);
                let out = String::from_utf8_lossy(&b.serial_take(1)).into_owned();
                assert!(out.contains("heard $GPRMC"), "{kind}: {out}");
            });
        }
    });
}

#[test]
fn a_battery_needs_the_ground_pin_and_the_right_way_round() {
    let c3 = [("5V", "c1"), ("GND", "c2"), ("3V3", "c3"), ("4", "c4"), ("3", "c5"), ("5", "h1"), ("6", "h2")];
    let whats = |b: &mut Board| b.take_events().iter().map(|e| e.what).collect::<Vec<_>>();
    let mut n = 0;
    let mut lay = |kind: &str, pins: &[(&str, &str)], plus: &str, minus: &str, usb: bool| {
        n += 1;
        let mut b = board(&format!("ground-{n}"));
        b.rewire(BoardDef {
            parts: vec![part(1, kind, 0.0, pins), part(2, "lipo", 500.0, &[("+", "+1"), ("-", "-1")])],
            wires: vec![wire("+2", plus), wire("-2", minus)],
        });
        b.set_charge(2, if kind == "esp32" { 0.5 } else { 1.0 });
        b.set_input(2, 1.0);
        b.set_usb(1, usb);
        run(&mut b, 1500);
        b
    };
    let mut b = lay("esp32c3", &c3, "a1", "a2", false);
    assert!(look(&b, 1).powered && whats(&mut b).is_empty(), "plus on 5V and minus on GND runs it");
    // Minus anywhere else: no way back, so it stays dark and unharmed, and the player is told once.
    for minus in ["a3", "a4", "i1", "a20"] {
        let mut b = lay("esp32c3", &c3, "a1", minus, false);
        let l = look(&b, 1);
        assert!(!l.powered && !l.broken, "minus on {minus}: {l:?}");
        assert_eq!(whats(&mut b), ["no_ground"], "minus on {minus}");
        // On USB there is a ground. Then only 3V3 is deadly: the cell on top of it puts 7.5 V on the 5V pin.
        let l = look(&lay("esp32c3", &c3, "a1", minus, true), 1);
        assert_eq!((l.powered, l.broken), if minus == "a3" { (false, true) } else { (true, false) }, "{minus}");
    }
    let mut b = lay("esp32c3", &c3, "a2", "a1", false);
    assert!(look(&b, 1).broken);
    assert_eq!(whats(&mut b), ["chip_reversed"]);
    // A half-full cell isn't enough for a DevKit (a full one just is); it says so instead of staying dark.
    let mut b = lay("esp32", &[("VIN", "c1"), ("GND", "c2"), ("3V3", "c3")], "a1", "a2", false);
    assert_eq!(whats(&mut b), ["weak_battery"]);
}

/// The same part or wire on the Nth of several joined boards.
fn on(n: u16, mut p: PartDef) -> PartDef {
    p.pins.values_mut().for_each(|h| *h += n * HOLES);
    p.place = n as usize;
    p
}

fn between(a: (u16, &str), b: (u16, &str)) -> WireDef {
    WireDef { a: a.0 * HOLES + h(a.1), b: b.0 * HOLES + h(b.1) }
}

/// A battery on one board lights an LED on another, through two wires of a ribbon cable. Holes with
/// the same name on both boards stay apart, and each board feels its own surroundings.
#[test]
fn joined_boards() {
    let mut b = board("joined");
    let parts = vec![
        part(1, "batt9v", 500.0, &[("+", "+1"), ("-", "-1")]),
        on(1, part(2, "resistor", 470.0, &[("1", "a5"), ("2", "a10")])),
        on(1, part(3, "led", 0.0, &[("A", "b10"), ("K", "b11")])),
        part(4, "ldr", 0.0, &[("1", "a5"), ("2", "a6")]),
        part(5, "resistor", 10_000.0, &[("1", "c6"), ("2", "c7")]),
        on(1, part(6, "ldr", 0.0, &[("1", "a20"), ("2", "a21")])),
        on(1, part(7, "resistor", 10_000.0, &[("1", "c21"), ("2", "c22")])),
    ];
    let mut wires = vec![
        between((0, "+3"), (1, "+3")),
        between((0, "-3"), (1, "-3")),
        between((1, "+4"), (1, "c5")),
        between((1, "c11"), (1, "-4")),
        between((0, "+5"), (0, "b5")),
        between((0, "-5"), (0, "b7")),
        between((1, "+6"), (1, "b20")),
        between((1, "-6"), (1, "b22")),
    ];
    b.rewire(BoardDef { parts: parts.clone(), wires: wires.clone() });
    b.set_input(1, 1.0);
    let envs = [Env { light: 30_000.0, ..Default::default() }, Env { light: 10.0, ..Default::default() }];
    for _ in 0..50 {
        b.step_all(&envs);
    }
    assert!((look(&b, 3).amps - 0.0151).abs() < 0.001, "{:?}", look(&b, 3));
    let bright = b.volts(h("a6"), h("-1")).unwrap();
    let dim = b.volts(HOLES + h("a21"), h("-1")).unwrap();
    assert!(bright > 7.5 && dim < 4.5, "{bright} {dim}");
    // Pull the cable.
    wires.drain(..2);
    b.rewire(BoardDef { parts, wires });
    run(&mut b, 50);
    assert!(look(&b, 3).amps.abs() < 1e-6);
}

/// Chips move to another circuit, on another thread, without missing a beat.
#[test]
fn running_chips_move() {
    let mut a = board("move-a");
    let layout = |b: &mut Board| {
        b.rewire(BoardDef {
            parts: vec![
                part(1, "nano", 0.0, &[("5V", "c1"), ("GND", "c2")]),
                part(2, "esp32c3", 0.0, &[("5V", "c10"), ("GND", "c11")]),
            ],
            wires: vec![],
        })
    };
    let hello = |s: &[u8]| String::from_utf8_lossy(s).to_string();
    let boots = |s: &str| s.matches("ready").count() + s.matches("ESP-ROM").count();
    let (mut said, luggage) = std::thread::spawn(move || {
        layout(&mut a);
        for (id, dir, sketch) in [(1, "avr", "avr_proof"), (2, "c3", "esp_proof")] {
            a.set_usb(id, true);
            run(&mut a, 300);
            a.flash(id, &root().join("build/proof").join(dir), sketch, &boot_app0()).unwrap();
        }
        run(&mut a, 3000);
        let said = [1, 2].map(|id| hello(&a.serial_take(id)));
        (said, a.hand_out(&[1, 2]))
    })
    .join()
    .unwrap(); // the thread that started the emulator is gone now
    let mut b = board("move-b");
    b.take_in(luggage);
    layout(&mut b);
    let before = [1, 2].map(|i: usize| boots(&said[i - 1]));
    run(&mut b, 2500);
    for i in 0..2 {
        let more = hello(&b.serial_take(i as u32 + 1));
        assert!(!more.is_empty(), "chip {} fell silent after: {}", i + 1, said[i]);
        assert_eq!(boots(&more), 0, "chip {} started again: {more}", i + 1);
        said[i] += &more;
        assert!(look(&b, i as u32 + 1).powered);
    }
    assert!(before[1] > 0, "{}", said[1]);
}

/// Wiring something else on the board leaves a running chip and a charged capacitor alone, as on a
/// real bench.
#[test]
fn a_new_wire_disturbs_nothing() {
    let mut b = board("rewire");
    let layout = |b: &mut Board, wires: Vec<WireDef>| {
        let mut w = vec![wire("a10", "+1"), wire("a11", "-1"), wire("+2", "e20"), wire("e22", "-2")];
        w.extend(wires);
        b.rewire(BoardDef {
            parts: vec![
                part(1, "lipo", 500.0, &[("+", "+5"), ("-", "-5")]),
                part(2, "esp32c3", 0.0, &[("5V", "c10"), ("GND", "c11")]),
                part(3, "resistor", 100_000.0, &[("1", "a20"), ("2", "a21")]),
                part(4, "capacitor", 100e-6, &[("1", "b21"), ("2", "b22")]),
            ],
            wires: w,
        })
    };
    layout(&mut b, vec![]);
    b.set_input(1, 1.0);
    b.set_usb(2, true);
    run(&mut b, 300);
    b.flash(2, &root().join("build/proof/c3"), "esp_proof", &boot_app0()).unwrap();
    run(&mut b, 3000);
    let first = String::from_utf8_lossy(&b.serial_take(2)).to_string();
    let charged = b.volts(h("a21"), h("a22")).unwrap();
    for n in 0..5 {
        let charged = b.volts(h("a21"), h("a22")).unwrap();
        layout(&mut b, vec![wire("a1", &format!("a{}", n + 2))]);
        run(&mut b, 1);
        assert!((b.volts(h("a21"), h("a22")).unwrap() - charged).abs() < 0.02);
        run(&mut b, 300);
    }
    let then = String::from_utf8_lossy(&b.serial_take(2)).to_string();
    assert!(first.contains("ESP-ROM") && charged > 0.5, "{charged} {first}");
    assert!(!then.contains("ESP-ROM") && !then.is_empty(), "started again: {then}");
}

/// A socket on the player's own board gives 5 V while a cable is in it, and no more than a port can.
#[test]
fn a_usb_socket_feeds_a_board() {
    let mut b = board("usb");
    let def = |ohms| BoardDef {
        parts: vec![
            part(1, "usb", 0.0, &[("VBUS", "+1"), ("GND", "-1")]),
            part(2, "resistor", ohms, &[("1", "a5"), ("2", "a10")]),
            part(3, "led", 0.0, &[("A", "b10"), ("K", "b11")]),
        ],
        wires: vec![wire("+3", "c5"), wire("c11", "-3")],
    };
    b.rewire(def(470.0));
    run(&mut b, 50);
    assert_eq!(look(&b, 3).level, 0.0, "no cable");
    b.set_usb(1, true);
    run(&mut b, 50);
    let l = look(&b, 1);
    assert!(l.powered && (l.volts - 5.0).abs() < 0.05, "{l:?}");
    assert!((look(&b, 3).amps - 0.0065).abs() < 0.001);
    // Too much hot air on the LED: from then on it stays dark.
    b.break_part(3);
    b.rewire(def(470.0));
    run(&mut b, 50);
    assert!(look(&b, 3).broken && look(&b, 3).amps.abs() < 1e-6);
    // A short circuit gets what the port can give.
    b.rewire(BoardDef { parts: vec![part(1, "usb", 0.0, &[("VBUS", "+1"), ("GND", "-1")])], wires: vec![wire("+3", "-3")] });
    run(&mut b, 50);
    let l = look(&b, 1);
    assert!(l.level > 0.5 && l.volts < 0.1, "{l:?}");
}
