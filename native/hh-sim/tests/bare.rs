//! Chips without a ready-made board around them: what they need to run, and how a sketch gets in.
use hh_sim::board::*;
use hh_sim::devices::Env;
use std::collections::HashMap;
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

/// Parts whose pins are given by the names of their nets, on copper of their own.
#[derive(Default, Clone)]
struct Plan(Vec<PartDef>, HashMap<String, u16>);

impl Plan {
    fn add(mut self, id: u32, kind: &str, value: f64, pins: &[(&str, &str)]) -> Self {
        let pins = pins.iter().map(|(pin, net)| {
            let next = 1024 + self.1.len() as u16;
            (pin.to_string(), *self.1.entry(net.to_string()).or_insert(next))
        }).collect();
        self.0.retain(|p| p.id != id);
        self.0.push(PartDef { id, kind: kind.into(), value, color: "red".into(), pins, place: 0 });
        self
    }
    fn without(mut self, id: u32) -> Self {
        self.0.retain(|p| p.id != id);
        self
    }
    fn def(&self) -> BoardDef {
        BoardDef { parts: self.0.clone(), wires: Vec::new() }
    }
    fn at(&self, net: &str) -> u16 {
        self.1[net]
    }
}

fn run(b: &mut Board, ms: usize) {
    for _ in 0..ms {
        b.step(&Env::default());
    }
}

/// The same with a little real time for what goes over the computer's own network.
fn live(b: &mut Board, ms: usize) {
    for _ in 0..ms {
        run(b, 1);
        std::thread::sleep(std::time::Duration::from_micros(300));
    }
}

fn look(b: &Board, id: u32) -> Look {
    b.looks().into_iter().find(|(i, _)| *i == id).unwrap().1
}

fn boot_app0() -> PathBuf {
    std::env::home_dir().unwrap().join(".arduino15/packages/esp32/hardware/esp32/3.3.12/tools/partitions/boot_app0.bin")
}

/// Uploads, and steps until it is done or has failed.
fn upload(b: &mut Board, port: u32, dir: &str, sketch: &str) -> Result<(), String> {
    if let Some(r) = b.upload(port, &root().join("build/proof").join(dir), sketch, &boot_app0()) {
        return r;
    }
    for _ in 0..12_000 {
        run(b, 1);
        if let Some((id, r)) = b.take_flashed().pop() {
            assert_eq!(id, port);
            return r;
        }
    }
    panic!("the upload never ended");
}

fn text(b: &mut Board, port: u32) -> String {
    String::from_utf8_lossy(&b.serial_take(port)).into_owned()
}

const CHIP: u32 = 1;
const PORT: u32 = 2;

fn atmega() -> Plan {
    Plan::default()
        .add(CHIP, "atmega", 0.0, &[
            ("RESET", "reset"), ("RX0", "to chip"), ("TX1", "from chip"), ("VCC", "5V"), ("AVCC", "5V"), ("GND", "GND"), ("GND2", "GND"),
            ("XTAL1", "x1"), ("XTAL2", "x2"), ("D5", "led"), ("A0", "knob"),
        ])
        .add(PORT, "serial", 0.0, &[("DTR", "dtr"), ("RXD", "from chip"), ("TXD", "to chip"), ("5V", "5V"), ("GND", "GND")])
        .add(3, "crystal", 16e6, &[("1", "x1"), ("2", "x2")])
        .add(4, "capacitor", 22e-12, &[("1", "x1"), ("2", "GND")])
        .add(5, "capacitor", 22e-12, &[("1", "GND"), ("2", "x2")])
        .add(6, "capacitor", 1e-7, &[("1", "5V"), ("2", "GND")])
        .add(7, "resistor", 1e4, &[("1", "5V"), ("2", "reset")])
        .add(8, "capacitor", 1e-7, &[("1", "dtr"), ("2", "reset")])
        .add(9, "resistor", 330.0, &[("1", "led"), ("2", "anode")])
        .add(10, "led", 0.0, &[("A", "anode"), ("K", "GND")])
        .add(11, "pot", 1e4, &[("1", "GND"), ("W", "knob"), ("3", "5V")])
}

#[test]
fn an_atmega_with_what_it_needs() {
    let mut b = board("atmega");
    let plan = atmega();
    b.rewire(plan.def());
    run(&mut b, 50);
    assert_eq!(look(&b, CHIP).trouble, "no_power");
    b.set_usb(PORT, true);
    run(&mut b, 50);
    assert_eq!((look(&b, CHIP).trouble, look(&b, CHIP).powered), ("", true));
    assert_eq!((look(&b, PORT).trouble, look(&b, PORT).link), ("", Some(CHIP)));
    // The adapter pulls at DTR, the capacitor passes that on to the reset pin.
    upload(&mut b, PORT, "avr", "avr_proof").unwrap();
    b.set_input(11, 0.25);
    run(&mut b, 1500);
    let out = text(&mut b, PORT);
    assert!(out.contains("adc=25"), "{out}");
    assert!((0.0015..0.0026).contains(&look(&b, 10).amps), "{:?}", look(&b, 10));
    assert!(b.take_events().is_empty());
}

#[test]
fn an_atmega_that_misses_something() {
    let mut b = board("atmega-less");
    let start = |b: &mut Board, plan: &Plan| {
        b.set_usb(PORT, false);
        b.rewire(plan.def());
        b.set_usb(PORT, false);
        run(b, 100);
        b.set_usb(PORT, true);
        run(b, 100);
        look(b, CHIP).trouble
    };
    assert_eq!(start(&mut b, &atmega()), "");
    // Without a crystal it stands still, and with large capacitors on it too.
    assert_eq!(start(&mut b, &atmega().without(3)), "no_crystal");
    assert!(!look(&b, CHIP).powered);
    run(&mut b, 5000);
    assert_eq!(b.take_events(), [Event { part: CHIP, what: "no_crystal" }]);
    assert_eq!(start(&mut b, &atmega().add(4, "capacitor", 1e-7, &[("1", "x1"), ("2", "GND")])), "crystal_load");
    // It has a weak resistor of its own at the reset pin, so it runs without one there.
    assert_eq!(start(&mut b, &atmega().without(7)), "");
    // A reset button.
    let plan = atmega().add(12, "button", 0.0, &[("A1", "reset"), ("B1", "GND")]);
    assert_eq!(start(&mut b, &plan), "");
    b.set_input(12, 1.0);
    run(&mut b, 100);
    assert_eq!(look(&b, CHIP).trouble, "held");
    b.set_input(12, 0.0);
    run(&mut b, 100);
    assert_eq!(look(&b, CHIP).trouble, "");
    // Without the capacitor from DTR nobody resets it, so it doesn't hear the call...
    assert_eq!(start(&mut b, &atmega().without(8).add(12, "button", 0.0, &[("A1", "reset"), ("B1", "GND")])), "");
    run(&mut b, 1500);
    assert_eq!(upload(&mut b, PORT, "avr", "avr_proof"), Err("the chip doesn't answer".into()));
    // ...unless a finger does.
    b.set_input(12, 1.0);
    run(&mut b, 100);
    assert!(b.upload(PORT, &root().join("build/proof/avr"), "avr_proof", &boot_app0()).is_none());
    run(&mut b, 1000);
    b.set_input(12, 0.0);
    run(&mut b, 100);
    assert_eq!(b.take_flashed(), [(PORT, Ok(()))]);
    // The two data lines the wrong way round, one of them alone, and no common ground.
    let lines = |a, c| atmega().add(PORT, "serial", 0.0, &[("DTR", "dtr"), ("RXD", a), ("TXD", c), ("5V", "5V"), ("GND", "GND")]);
    start(&mut b, &lines("to chip", "from chip"));
    assert_eq!((look(&b, PORT).trouble, look(&b, PORT).link), ("swapped", None));
    start(&mut b, &lines("from chip", "nowhere"));
    assert_eq!(look(&b, PORT).trouble, "one_line");
    // The analog side without its supply: the chip runs, its converter reads nothing.
    let pins = atmega().0[0].pins.clone();
    let mut plan = atmega();
    plan.0.iter_mut().find(|p| p.id == CHIP).unwrap().pins = pins.into_iter().filter(|p| p.0 != "AVCC").collect();
    assert_eq!(start(&mut b, &plan), "half");
    run(&mut b, 1500);
    let out = text(&mut b, PORT);
    assert!(out.contains("adc=0"), "{out}");
    // Nothing that steadies its supply: sooner or later it starts again by itself.
    b.take_events();
    assert_eq!(start(&mut b, &atmega().without(6)), "");
    for _ in 0..200 {
        run(&mut b, 1000);
        if b.take_events().contains(&Event { part: CHIP, what: "unsteady" }) {
            return;
        }
    }
    panic!("it never stumbled");
}

fn wroom() -> Plan {
    Plan::default()
        .add(CHIP, "wroom32", 0.0, &[("3V3", "3V3"), ("GND", "GND"), ("EN", "en"), ("IO0", "boot"), ("TXD", "from chip"), ("RXD", "to chip"), ("IO4", "x")])
        .add(PORT, "serial", 0.0, &[("RXD", "from chip"), ("TXD", "to chip"), ("GND", "GND"), ("5V", "5V")])
        .add(3, "ap2112", 0.0, &[("IN", "5V"), ("EN", "5V"), ("GND", "GND"), ("OUT", "3V3")])
        .add(4, "capacitor", 1e-5, &[("1", "3V3"), ("2", "GND")])
        .add(5, "resistor", 1e4, &[("1", "3V3"), ("2", "en")])
        .add(6, "capacitor", 1e-6, &[("1", "en"), ("2", "GND")])
        .add(7, "button", 0.0, &[("A1", "boot"), ("B1", "GND")])
        .add(8, "button", 0.0, &[("A1", "en"), ("B1", "GND")])
}

#[test]
fn an_esp32_module_and_its_two_buttons() {
    let mut b = board("wroom");
    let plan = wroom();
    b.rewire(plan.def());
    b.set_usb(PORT, true);
    run(&mut b, 5);
    assert!(b.volts(plan.at("3V3"), plan.at("GND")).unwrap() > 3.2, "the regulator is on at once");
    assert!(!look(&b, CHIP).powered, "but the capacitor at EN holds the chip for a moment");
    run(&mut b, 100);
    assert_eq!((look(&b, CHIP).trouble, look(&b, CHIP).powered), ("", true));
    // It runs its sketch, and doesn't listen for another.
    assert_eq!(upload(&mut b, PORT, "esp32", "esp_proof"), Err("the chip doesn't answer".into()));
    let press = |b: &mut Board, id, down| {
        b.set_input(id, if down { 1.0 } else { 0.0 });
        run(b, 60);
    };
    // Hold BOOT, press RESET, let go of both.
    press(&mut b, 7, true);
    assert_eq!(look(&b, CHIP).trouble, "", "BOOT alone does nothing");
    press(&mut b, 8, true);
    assert_eq!(look(&b, CHIP).trouble, "held");
    press(&mut b, 8, false);
    press(&mut b, 7, false);
    assert_eq!((look(&b, CHIP).trouble, look(&b, CHIP).powered), ("loader", false));
    upload(&mut b, PORT, "esp32", "esp_proof").unwrap();
    run(&mut b, 500);
    assert_eq!(look(&b, CHIP).trouble, "loader", "it still waits, until the next reset");
    press(&mut b, 8, true);
    press(&mut b, 8, false);
    run(&mut b, 1300);
    let out = text(&mut b, PORT);
    assert!(out.contains("t=1000"), "{out}");
    assert!(b.take_events().is_empty());
    // Without its resistor EN hangs in the air, and nothing starts.
    b.rewire(plan.clone().without(5).def());
    run(&mut b, 100);
    b.set_input(8, 1.0);
    run(&mut b, 10);
    b.set_input(8, 0.0);
    run(&mut b, 5000);
    assert_eq!(look(&b, CHIP).trouble, "held");
    assert_eq!(b.take_events(), [Event { part: CHIP, what: "held" }]);
    // 5 V on it is the end of it.
    b.rewire(plan.add(CHIP, "wroom32", 0.0, &[("3V3", "5V"), ("GND", "GND")]).def());
    run(&mut b, 100);
    assert!(look(&b, CHIP).broken);
}

#[test]
fn a_reset_line_of_its_own() {
    // DTR straight to IO0, and through a capacitor to EN: then no buttons are needed.
    let mut b = board("wroom-auto");
    let plan = wroom()
        .add(PORT, "serial", 0.0, &[("DTR", "boot"), ("RXD", "from chip"), ("TXD", "to chip"), ("GND", "GND"), ("5V", "5V")])
        .add(6, "capacitor", 1e-6, &[("1", "en"), ("2", "boot")]);
    b.rewire(plan.def());
    b.set_usb(PORT, true);
    run(&mut b, 300);
    assert_eq!(look(&b, CHIP).trouble, "");
    upload(&mut b, PORT, "esp32", "esp_proof").unwrap();
}

#[test]
fn an_esp32_c3_with_a_usb_socket() {
    let mut b = board("c3wroom");
    let plan = |minus, plus| {
        Plan::default()
            .add(CHIP, "c3wroom", 0.0, &[("3V3", "3V3"), ("GND", "GND"), ("EN", "en"), ("IO18", "d-"), ("IO19", "d+"), ("IO9", "boot"), ("IO8", "x"), ("IO4", "y")])
            .add(PORT, "usb", 0.0, &[("VBUS", "5V"), ("GND", "GND"), ("D-", minus), ("D+", plus)])
            .add(3, "ap2112", 0.0, &[("IN", "5V"), ("EN", "5V"), ("GND", "GND"), ("OUT", "3V3")])
            .add(4, "capacitor", 1e-5, &[("1", "3V3"), ("2", "GND")])
            .add(5, "resistor", 1e4, &[("1", "3V3"), ("2", "en")])
            .add(6, "capacitor", 1e-6, &[("1", "en"), ("2", "GND")])
            .add(7, "lipo", 500.0, &[("+", "cell"), ("-", "GND")])
    };
    b.rewire(plan("d+", "d-").def());
    b.set_usb(PORT, true);
    run(&mut b, 100);
    assert_eq!(look(&b, PORT).trouble, "swapped");
    assert!(b.upload(PORT, &root().join("build/proof/c3"), "esp_proof", &boot_app0()).unwrap().is_err());
    let good = plan("d-", "d+");
    b.rewire(good.def());
    run(&mut b, 100);
    assert_eq!(look(&b, PORT).link, Some(CHIP));
    upload(&mut b, PORT, "c3", "esp_proof").unwrap();
    run(&mut b, 1300);
    let out = text(&mut b, PORT);
    assert!(out.contains("t=1000"), "{out}");
    // The same chip on a cell that is half empty: this regulator still gives enough.
    b.rewire(good.add(3, "ap2112", 0.0, &[("IN", "cell"), ("EN", "cell"), ("GND", "GND"), ("OUT", "3V3")]).def());
    b.set_usb(PORT, false);
    run(&mut b, 100);
    assert!(!look(&b, CHIP).powered);
    b.set_charge(7, 0.5);
    b.set_input(7, 1.0);
    run(&mut b, 200);
    assert_eq!((look(&b, CHIP).trouble, look(&b, CHIP).powered), ("", true), "{:?}", look(&b, CHIP));
}

#[test]
fn the_radio_takes_a_gulp() {
    const CHIP: u32 = 77; // stations go by their chip's number, and the other tests have theirs
    let mut b = board("gulp");
    let plan = Plan::default()
        .add(CHIP, "wroom32", 0.0, &[("3V3", "3V3"), ("GND", "GND"), ("EN", "en"), ("IO0", "boot"), ("TXD", "from chip"), ("RXD", "to chip")])
        .add(PORT, "serial", 0.0, &[("DTR", "boot"), ("RXD", "from chip"), ("TXD", "to chip"), ("GND", "GND"), ("5V", "5V")])
        .add(3, "ap2112", 0.0, &[("IN", "5V"), ("EN", "5V"), ("GND", "GND"), ("OUT", "3V3")])
        .add(5, "resistor", 1e4, &[("1", "3V3"), ("2", "en")])
        .add(6, "capacitor", 1e-6, &[("1", "en"), ("2", "boot")]);
    let steady = plan.clone().add(4, "capacitor", 1e-5, &[("1", "3V3"), ("2", "GND")]);
    b.rewire(steady.def());
    b.set_usb(PORT, true);
    run(&mut b, 300);
    upload(&mut b, PORT, "wifi_esp32", "wifi_proof").unwrap();
    run(&mut b, 300);
    b.set_usb(PORT, false);
    run(&mut b, 100);
    b.set_usb(PORT, true);
    run(&mut b, 1500);
    b.serial_send(PORT, b"make shed solderfumes\n");
    live(&mut b, 2000);
    assert!(look(&b, CHIP).web.is_some(), "with its capacitor it makes a network: {}", text(&mut b, PORT));
    assert!(b.take_events().is_empty());
    // Off and on again, it makes the same network again.
    let again = |b: &mut Board| {
        b.set_usb(PORT, false);
        run(b, 100);
        assert!(look(b, CHIP).web.is_none());
        b.set_usb(PORT, true);
        run(b, 1500);
        b.serial_send(PORT, b"make shed solderfumes\n");
        live(b, 2000);
        look(b, CHIP).web.is_some()
    };
    assert!(again(&mut b));
    assert!(b.take_events().is_empty());
    b.rewire(plan.def());
    assert!(!again(&mut b), "it started again");
    let events = b.take_events();
    assert!(events.contains(&Event { part: CHIP, what: "unsteady" }), "{events:?} {:?} {}", look(&b, CHIP), text(&mut b, PORT));
}
