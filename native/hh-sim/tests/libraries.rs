//! Unmodified third-party libraries on the simulated parts. They aren't part of this repository, so
//! these tests only run when asked for: tools/build_library_proof.sh, then
//! cargo test -p hh-sim --test libraries -- --ignored
use hh_sim::board::*;
use hh_sim::devices::Env;
use hh_sim::fat;
use std::path::PathBuf;

fn root() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../..")
}

const PADS: [(&str, &str); 5] = [
    ("nano", "D2 D3 D4 D5 D6 D7 D8 D9 D10 D11 D12 D13 A0 A1 A2 A3 A4 A5"),
    ("esp32c3", "0 1 2 3 4 5 6 7 8 9 10 20 21"),
    ("esp32", "36 39 34 35 32 33 25 26 27 14 12 13 15 2 4 16 17 5 18 19 21 3 1 22 23"),
    ("esp32s3", "4 5 6 7 15 16 17 18 8 3 46 9 10 11 12 13 14 43 44 1 2 42 41 40 39 38 37 36 35 0 45 48 47 21 20 19"),
    ("esp32c6", "4 5 6 7 0 1 8 10 11 2 3 16 17 15 23 22 21 20 19 18 9 13 12"),
];

/// Every net gets a column of its own.
#[derive(Default)]
struct Nets(Vec<String>);

impl Nets {
    fn hole(&mut self, net: &str) -> u16 {
        let at = self.0.iter().position(|n| n == net).unwrap_or_else(|| {
            self.0.push(net.into());
            self.0.len() - 1
        });
        (2 + 5 * (at / 60)) as u16 * 64 + (at % 60) as u16
    }

    fn part(&mut self, id: u32, kind: &str, pins: &[(&str, &str)]) -> PartDef {
        let pins = pins.iter().map(|(n, net)| (n.to_string(), self.hole(net))).collect();
        PartDef { id, kind: kind.into(), value: 0.0, color: "red".into(), pins, place: 0 }
    }
}

/// `pins`: wire, clock, in, out, display select, data, card select, step, direction, four coils.
fn all(kind: &str, dir: &str, pins: [&str; 13], power: (&str, &str)) {
    let save_dir = root().join("build/board-test").join(dir);
    let _ = std::fs::remove_dir_all(&save_dir);
    let mut b = Board::new(Config {
        emulator: root().join("vendor/esp-emu/esp-emu"),
        save_dir: save_dir.clone(),
        ssid: "garage".into(),
        password: "solderfumes".into(),
    });
    let mut n = Nets::default();
    let nets = ["wire", "clk", "in", "out", "dcs", "dc", "card", "step", "dir", "i1", "i2", "i3", "i4"];
    let mut chip: Vec<(&str, &str)> = pins.into_iter().zip(nets).collect();
    let free: Vec<String> = PADS.iter().find(|p| p.0 == kind).unwrap().1.split(' ').map(|p| format!("free {p}")).collect();
    chip.extend(free.iter().map(|f| (&f[5..], f.as_str())).filter(|f| !pins.contains(&f.0)));
    chip.extend([(power.0, "vin"), (power.1, "v"), ("GND", "gnd")]);
    let with = |more: &[(&'static str, &'static str)]| [&[("VCC", "v"), ("GND", "gnd")][..], more].concat();
    let coils = [("1A", "1a"), ("1B", "1b"), ("2A", "2a"), ("2B", "2b")];
    let mut driver = with(&[("VMOT", "vm"), ("GND2", "gnd"), ("STEP", "step"), ("DIR", "dir"), ("RESET", "awake"), ("SLEEP", "awake")]);
    driver.extend(coils);
    let parts = vec![
        n.part(1, kind, &chip),
        n.part(2, "ds18b20", &with(&[("DATA", "wire")])),
        n.part(3, "tft", &with(&[("SCK", "clk"), ("SDA", "out"), ("CS", "dcs"), ("DC", "dc"), ("RES", "v"), ("BL", "v")])),
        n.part(4, "sdcard", &with(&[("SCK", "clk"), ("MOSI", "out"), ("MISO", "in"), ("CS", "card")])),
        n.part(5, "ds18b20", &with(&[("DATA", "wire")])),
        n.part(7, "a4988", &driver),
        n.part(8, "nema17", &[("A+", "1a"), ("A-", "1b"), ("B+", "2a"), ("B-", "2b")]),
        n.part(9, "psu", &[("+", "vm"), ("-", "gnd")]),
        n.part(10, "stepper", &[("VCC", if kind == "nano" { "v" } else { "vin" }), ("GND", "gnd"), ("IN1", "i1"), ("IN2", "i2"), ("IN3", "i3"), ("IN4", "i4")]),
    ];
    b.rewire(BoardDef { parts, wires: vec![] });
    b.set_usb(1, true);
    b.set_axis(9, 1, 12.0);
    b.set_axis(9, 2, 1.0);
    b.set_input(9, 1.0);
    let env = Env { temperature: 23.5, ..Env::default() };
    let mut run = |b: &mut Board, ms: usize| (0..ms).for_each(|_| b.step(&env));
    run(&mut b, 300);
    let boot = std::env::home_dir().unwrap().join(".arduino15/packages/esp32/hardware/esp32/3.3.12/tools/partitions/boot_app0.bin");
    b.flash(1, &root().join("build/proof").join(dir), "libs_proof", &boot).unwrap();
    let mut out = String::new();
    for _ in 0..3000 {
        run(&mut b, 10);
        out += &String::from_utf8_lossy(&b.serial_take(1));
        if out.contains("done") {
            break;
        }
    }
    println!("{out}");
    if kind != "esp32c6" {
        assert!(out.contains("found 2"), "both thermometers");
        for l in out.lines().filter(|l| l.starts_with("ds ")) {
            let c: f64 = l.strip_prefix("ds 1 ").expect(l).trim().parse().unwrap();
            assert!((c - 23.5).abs() < 0.6, "{l}");
        }
        assert_eq!(out.matches("ds 1 ").count(), 2);
    }
    assert!(out.contains("card 1") && out.contains("lines 100 ") && out.contains("exists 10"));
    let card = card_file(&save_dir, 4);
    let log = String::from_utf8(fat::read(&card, "LOGS/FLIGHT.CSV").unwrap()).unwrap();
    assert!(log.starts_with("0,0\r\n1,1\r\n") && log.ends_with("99,9801\r\n"), "{log}");
    let look = |id| b.looks().into_iter().find(|(i, _)| *i == id).unwrap().1;
    let f = look(3).frame.unwrap();
    let dot = |x: usize, y: usize| <[u8; 3]>::try_from(&f[(y * 128 + x) * 3..][..3]).unwrap().map(|c| c > 127);
    let (red, green, blue, white) = ([true, false, false], [false, true, false], [false, false, true], [true; 3]);
    assert_eq!([dot(0, 0), dot(127, 158), dot(10, 20), dot(39, 24), dot(40, 24)], [blue, blue, red, red, blue]);
    assert_eq!([dot(0, 159), dot(127, 159)], [green; 2]);
    assert_eq!((0..128 * 160).filter(|i| dot(i % 128, i / 128) == white).count(), (17 + 9) * 4, "the letters");
    // 400 steps there and 100 back, 200 to a turn; and 200 of the small one's 2037.9.
    assert!((look(8).level.abs() - 1.5).abs() < 0.02, "{}", look(8).level);
    assert!((look(10).level.abs() * 2037.9 - 200.0).abs() < 2.1, "{}", look(10).level * 2037.9);
    assert_eq!(b.take_events(), []);
}

#[test]
#[ignore = "needs downloaded libraries"]
fn on_a_nano() {
    all("nano", "libs_avr", ["D2", "D13", "D12", "D11", "D10", "D9", "D7", "D5", "D4", "A0", "A1", "A2", "A3"], ("VIN", "5V"));
}

#[test]
#[ignore = "needs downloaded libraries"]
fn on_a_c3() {
    all("esp32c3", "libs_c3", ["0", "4", "5", "6", "7", "3", "1", "20", "9", "2", "8", "10", "21"], ("5V", "3V3"));
}

#[test]
#[ignore = "needs downloaded libraries"]
fn on_an_esp32() {
    all("esp32", "libs_esp32", ["27", "18", "19", "23", "5", "4", "14", "26", "25", "32", "33", "13", "22"], ("VIN", "3V3"));
}

#[test]
#[ignore = "needs downloaded libraries"]
fn on_an_esp32_s3() {
    all("esp32s3", "libs_s3", ["0", "4", "5", "6", "7", "3", "1", "20", "9", "2", "8", "10", "21"], ("5V", "3V3"));
}

#[test]
#[ignore = "needs downloaded libraries"]
fn on_an_esp32_c6() {
    all("esp32c6", "libs_c6", ["0", "4", "5", "6", "7", "3", "1", "20", "9", "2", "8", "10", "21"], ("5V", "3V3"));
}
