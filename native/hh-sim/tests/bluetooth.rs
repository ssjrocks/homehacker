//! Bluetooth with real firmware: the ESP32s' own, over the game's controller, and HC-05 modules.
//! Build the sketches first: tools/build_test_sketches.sh
mod common;
use common::*;
use hh_sim::board::*;
use hh_sim::bt::{Addr, Host, Stage, bluetooth};
use hh_sim::devices::{Env, radio};
use std::sync::{Mutex, MutexGuard};

/// They all share one air and one clock, so one test at a time.
static AIR: Mutex<()> = Mutex::new(());

/// Boards that run side by side, each with a chip whose number is ten times its place and one.
struct Bench {
    first: u32,
    boards: Vec<Board>,
    logs: Vec<String>,
    ticks: usize,
    _air: MutexGuard<'static, ()>,
}

impl Bench {
    fn new(first: u32) -> Self {
        let _air = AIR.lock().unwrap_or_else(|e| e.into_inner());
        bluetooth().hosts.clear();
        *radio::ether() = Default::default();
        Self { first, boards: Vec::new(), logs: Vec::new(), ticks: 0, _air }
    }

    fn chip(&self, i: usize) -> u32 {
        self.first + 10 * i as u32 + 1
    }

    /// Adds a board, with an HC-05 if the sketch has pins for one: those it listens and talks on.
    fn add(&mut self, kind: &str, dir: &str, sketch: &str, module: Option<(&str, &str)>, key: bool) {
        let id = self.chip(self.boards.len());
        let power = if kind == "nano" || kind == "esp32" { "VIN" } else { "5V" };
        let logic = if kind == "nano" { "5V" } else { "3V3" };
        let mut n = Nets::default();
        let mut pins = vec![(power, "v"), (logic, "logic"), ("GND", "gnd")];
        if let Some((rx, tx)) = module {
            pins.extend([(rx, "rx"), (tx, "tx")]);
        }
        let mut chip = n.chip(kind, &pins);
        chip.id = id;
        let mut parts = vec![chip];
        if module.is_some() {
            // From 5 V: the Nano gives that itself, the others pass on what comes from USB.
            let supply = if kind == "nano" { "logic" } else { "v" };
            parts.push(n.part(id + 1, "hc05", 0.0, &[
                ("VCC", supply), ("GND", "gnd"), ("TXD", "rx"), ("RXD", "tx"), ("EN", if key { supply } else { "en" }), ("STATE", "state"),
            ]));
        }
        let mut b = board(&format!("bt_{id}"));
        b.rewire(BoardDef { parts, wires: vec![] });
        b.set_usb(id, true);
        run(&mut b, 300, &Env::default());
        b.flash(id, &root().join("build/proof").join(dir), sketch, &boot_app0()).unwrap();
        self.boards.push(b);
        self.logs.push(String::new());
    }

    fn say(&mut self, i: usize, text: &str) {
        let id = self.chip(i);
        self.logs[i].clear();
        self.boards[i].serial_send(id, text.as_bytes());
    }

    fn step(&mut self, ms: usize) {
        for _ in 0..ms / 10 {
            for i in 0..self.boards.len() {
                run(&mut self.boards[i], 10, &Env::default());
                let id = self.chip(i);
                self.logs[i] += &String::from_utf8_lossy(&self.boards[i].serial_take(id));
            }
            self.ticks += 1;
            if self.ticks % 20 == 0 {
                bluetooth().tick(0.2);
            }
            // What the emulators' Bluetooth says comes over a socket, in real time.
            std::thread::sleep(std::time::Duration::from_micros(500));
        }
    }

    fn wait(&mut self, what: &str, most: usize, mut there: impl FnMut(&Self) -> bool) {
        for _ in 0..most / 20 {
            self.step(20);
            if there(self) {
                return;
            }
        }
        panic!("no {what} in {most} ms:\n{}", self.logs.join("\n--\n"));
    }

    fn hears(&mut self, i: usize, word: &str, most: usize) {
        self.wait(&format!("{word:?}"), most, |b| b.logs[i].contains(word));
    }
}

/// A laptop, by its number.
fn laptop(id: u32) -> Addr {
    let addr = [0x5C, 0xF3, 0x70, 0, (id >> 8) as u8, id as u8];
    let mut h = Host::new(addr, "laptop", [0x0C, 1, 2]);
    h.pin = "1234".into();
    bluetooth().hosts.insert(id, h);
    addr
}

fn stage(id: u32) -> (Stage, String) {
    let b = bluetooth();
    (b.hosts[&id].stage, b.hosts[&id].failed.clone())
}

/// Connects a laptop to a chip or module by name.
fn connect(b: &mut Bench, pc: u32, of: u32, name: &str, le: bool) {
    let find = || bluetooth().seen(pc).into_iter().find(|s| s.id == of && s.name == name && s.le == le);
    b.wait(name, 4000, |_| find().is_some());
    let s = find().unwrap();
    assert!(s.open);
    bluetooth().connect(pc, s.addr, le);
    b.wait("connection", 6000, |_| stage(pc).0 == Stage::Ready || !stage(pc).1.is_empty());
    assert_eq!(stage(pc), (Stage::Ready, String::new()), "{}", b.logs.join("\n--\n"));
}

fn gets(b: &mut Bench, pc: u32, text: &str) {
    let mut got = String::new();
    for _ in 0..150 {
        b.step(20);
        got += &String::from_utf8_lossy(&bluetooth().with(pc, |h| h.take()).unwrap());
        if got.contains(text) {
            return;
        }
    }
    panic!("the laptop got only {got:?}, not {text:?}:\n{}", b.logs.join("\n--\n"));
}

/// The ESP32s' own Bluetooth Low Energy, with the functions for beginners.
fn low_energy(first: u32, kind: &str, dir: &str) {
    let mut b = Bench::new(first);
    b.add(kind, dir, "bt_proof", None, false);
    let (chip, pc) = (b.chip(0), first + 9);
    laptop(pc);
    b.hears(0, "ready", 5000);
    connect(&mut b, pc, chip, "proof", true);
    b.hears(0, "connected", 1000);
    assert!(bluetooth().hosts[&pc].has_serial());
    bluetooth().with(pc, |h| h.send(b"good morning\n"));
    b.hears(0, "got good morning", 2000);
    gets(&mut b, pc, "you said good morning, which is 12 letters\n");
    bluetooth().with(pc, |h| h.close());
    b.hears(0, "gone", 2000);
    // And once more, as it can be found again.
    b.logs[0].clear();
    connect(&mut b, pc, chip, "proof", true);
    b.hears(0, "connected", 1000);
    // A chip that starts anew is gone from the air.
    b.boards[0].reset_chip(chip);
    b.step(50);
    assert_eq!(stage(pc), (Stage::Idle, "It was switched off.".into()));
    // An upload of something else takes it off the air for good, and that works too.
    let other = match kind {
        "esp32c3" => "c3",
        "esp32c6" => "c6",
        "esp32s3" => "s3",
        _ => "esp32",
    };
    b.hears(0, "ready", 5000);
    b.logs[0].clear();
    b.boards[0].flash(chip, &root().join("build/proof").join(other), "esp_proof", &boot_app0()).unwrap();
    b.wait("sketch", 5000, |b| b.logs[0].contains("t=1000 "));
    assert!(bluetooth().seen(pc).is_empty() && !b.logs[0].contains("ready"), "{}", b.logs[0]);
}

#[test]
fn low_energy_on_a_c3() {
    low_energy(1000, "esp32c3", "bt_c3");
}

#[test]
fn low_energy_on_an_s3() {
    low_energy(1100, "esp32s3", "bt_s3");
}

#[test]
fn low_energy_on_a_c6() {
    low_energy(1200, "esp32c6", "bt_c6");
}

#[test]
fn low_energy_on_an_esp32() {
    low_energy(1300, "esp32", "bt_esp32");
}

/// Arduino's BluetoothSerial, which only the first ESP32 can do.
#[test]
fn a_classic_serial_port() {
    let mut b = Bench::new(1400);
    b.add("esp32", "spp_esp32", "spp_proof", None, false);
    let (chip, pc) = (b.chip(0), 1499);
    laptop(pc);
    b.hears(0, "ready", 5000);
    connect(&mut b, pc, chip, "esp proof", false);
    bluetooth().with(pc, |h| h.send(b"over the air\n"));
    b.hears(0, "over the air", 2000);
    b.say(0, "and back again\n");
    gets(&mut b, pc, "and back again\n");
    // More at once than its serial port to the computer takes. (It keeps 512 bytes; what a sketch
    // is too slow for beyond that is lost, as with a real one.)
    let long: String = (0..50).map(|i| format!("line {i}\n")).collect();
    bluetooth().with(pc, |h| h.send(long.as_bytes()));
    b.hears(0, "line 49\n", 4000);
    let clean = b.logs[0].replace('\r', "");
    assert!(clean.contains(&long), "all lines, in order");
}

/// One module on a board of each kind, talking to a laptop, and its commands.
fn module(first: u32, kind: &str, dir: &str, pins: (&str, &str)) {
    let mut b = Bench::new(first);
    b.add(kind, dir, "hc05_proof", Some(pins), false);
    let (of, pc) = (b.chip(0) + 1, first + 9);
    laptop(pc);
    b.hears(0, "ready", 5000);
    assert_eq!(look(&b.boards[0], of).level, 1.0, "its light says that it waits");
    connect(&mut b, pc, of, "HC-05", false);
    b.step(20);
    assert_eq!(look(&b.boards[0], of).level, 2.0);
    bluetooth().with(pc, |h| h.send(b"The quick brown fox\n"));
    b.hears(0, "The quick brown fox\n", 2000);
    b.say(0, "jumps over the lazy dog\n");
    gets(&mut b, pc, "jumps over the lazy dog\n");
}

#[test]
fn a_module_on_a_nano() {
    module(1500, "nano", "hc05_avr", ("D4", "D5"));
}

/// The Nano's 5 V go through 1 and 2.2 kilohm, so that 3.4 V arrive. Swapped, it is too little.
#[test]
fn a_module_behind_two_resistors() {
    for (first, series, down) in [(2300, 1000.0, 2200.0), (2320, 2200.0, 1000.0)] {
        let mut b = Bench::new(first);
        b.add("nano", "hc05_avr", "hc05_proof", Some(("D4", "D5")), false);
        let (chip, of, pc) = (b.chip(0), b.chip(0) + 1, first + 9);
        let mut n = Nets::default();
        let mut nano = n.chip("nano", &[("VIN", "v"), ("5V", "logic"), ("GND", "gnd"), ("D4", "rx"), ("D5", "out")]);
        nano.id = chip;
        let pins = [("VCC", "logic"), ("GND", "gnd"), ("TXD", "rx"), ("RXD", "in"), ("EN", "en"), ("STATE", "state")];
        b.boards[0].rewire(BoardDef { parts: vec![
            nano,
            n.part(of, "hc05", 0.0, &pins),
            n.part(of + 1, "resistor", series, &[("1", "out"), ("2", "in")]),
            n.part(of + 2, "resistor", down, &[("1", "in"), ("2", "gnd")]),
        ], wires: vec![] });
        laptop(pc);
        b.hears(0, "ready", 5000);
        connect(&mut b, pc, of, "HC-05", false);
        b.step(20);
        b.say(0, "jumps over the lazy dog\n");
        if series < down {
            gets(&mut b, pc, "jumps over the lazy dog\n");
        } else {
            b.step(500);
            assert!(bluetooth().with(pc, |h| h.take()).unwrap().is_empty(), "1.6 V don't count as high");
        }
    }
}

#[test]
fn a_module_on_a_c3() {
    module(1600, "esp32c3", "hc05_c3", ("4", "5"));
}

#[test]
fn a_module_on_an_esp32() {
    module(1700, "esp32", "hc05_esp32", ("27", "26"));
}

#[test]
fn a_module_on_an_s3() {
    module(1800, "esp32s3", "hc05_s3", ("4", "5"));
}

#[test]
fn a_module_on_a_c6() {
    module(1900, "esp32c6", "hc05_c6", ("4", "5"));
}

/// With its EN pin high a module takes commands, and one can be told to look for another.
#[test]
fn two_modules_find_each_other() {
    let mut b = Bench::new(2000);
    b.add("esp32c3", "hc05_c3", "hc05_proof", Some(("4", "5")), true);
    b.add("nano", "hc05_avr", "hc05_proof", Some(("D4", "D5")), false);
    b.hears(0, "ready", 5000);
    for (ask, answer) in [
        ("AT\r\n", "OK\r\n"),
        ("AT+NAME=garage\r\n", "OK\r\n"),
        ("AT+NAME?\r\n", "+NAME:garage\r\nOK\r\n"),
        ("AT+PSWD?\r\n", "+PSWD:1234\r\nOK\r\n"),
        ("AT+UART?\r\n", "+UART:9600,0,0\r\nOK\r\n"),
        ("AT+ROLE=1\r\n", "OK\r\n"),
        ("AT+NONSENSE\r\n", "ERROR:(0)\r\n"),
    ] {
        b.say(0, ask);
        b.hears(0, answer, 1000);
    }
    // Without the wire to EN, it does what it was told.
    let mut n = Nets::default();
    let mut chip = n.chip("esp32c3", &[("5V", "v"), ("3V3", "logic"), ("GND", "gnd"), ("4", "rx"), ("5", "tx")]);
    chip.id = 2001;
    let of = |vcc| [("VCC", vcc), ("GND", "gnd"), ("TXD", "rx"), ("RXD", "tx"), ("EN", "en"), ("STATE", "state")];
    for vcc in ["nothing", "v"] {
        let parts = vec![chip.clone(), n.part(2002, "hc05", 0.0, &of(vcc))];
        b.boards[0].rewire(BoardDef { parts, wires: vec![] });
        b.step(300);
    }
    b.wait("connection", 5000, |b| look(&b.boards[1], 2012).level == 2.0);
    b.say(0, "from the C3\n");
    b.hears(1, "from the C3\n", 2000);
    b.say(1, "from the Nano\n");
    b.hears(0, "from the Nano\n", 2000);
}

/// A sketch that connects to a module by name, with its PIN.
#[test]
fn an_esp32_calls_a_module() {
    let mut b = Bench::new(2100);
    b.add("esp32", "spp_esp32", "spp_proof", None, false);
    b.add("nano", "hc05_avr", "hc05_proof", Some(("D4", "D5")), false);
    // The module is off at first: the sketch keeps looking, and finds it once it is there.
    b.boards[1].set_usb(2111, false);
    b.say(0, "m");
    b.step(200);
    assert_eq!(look(&b.boards[1], 2112).level, 0.0);
    assert!(bluetooth().seen(2101).is_empty(), "it is off the air");
    b.hears(0, "looks", 5000);
    b.step(3000);
    assert!(!b.logs[0].contains("found it"));
    b.boards[1].set_usb(2111, true);
    b.hears(0, "found it", 60000);
    b.hears(1, "hello from the esp", 3000);
    b.say(1, "and hello from the module\n");
    b.hears(0, "and hello from the module", 3000);
    // Too far apart, the link breaks, and the module waits for another one.
    let near = [((b.chip(0), b.chip(1) + 1), 300.0)].into_iter().collect();
    radio::ether().tell(near, Default::default());
    assert_eq!(look(&b.boards[1], b.chip(1) + 1).level, 2.0);
    b.step(4000);
    assert_eq!(look(&b.boards[1], b.chip(1) + 1).level, 1.0);
}

/// A sketch that uses any two pins of a Nano hears everything else with a serial port as well.
#[test]
fn a_gps_on_other_pins_of_a_nano() {
    let mut b = Bench::new(2300);
    b.add("nano", "hc05_avr", "hc05_proof", Some(("D4", "D5")), false);
    let mut n = Nets::default();
    let mut chip = n.chip("nano", &[("VIN", "v"), ("5V", "logic"), ("GND", "gnd"), ("D4", "rx"), ("D5", "tx")]);
    chip.id = b.chip(0);
    let gps = n.part(2302, "gps", 0.0, &[("VCC", "logic"), ("GND", "gnd"), ("TX", "rx"), ("RX", "tx")]);
    b.boards[0].rewire(BoardDef { parts: vec![chip, gps], wires: vec![] });
    b.hears(0, "$GPGGA,", 5000);
    b.logs[0].clear();
    b.hears(0, "$GPRMC,", 3000);
    // Every sentence is whole: its sum is right.
    b.step(2500);
    let whole = b.logs[0].split('$').skip(1).filter_map(|l| l.trim_end().split_once('*'));
    let whole: Vec<bool> = whole.map(|(t, sum)| u8::from_str_radix(&sum[..2], 16) == Ok(t.bytes().fold(0, |s, c| s ^ c))).collect();
    assert!(whole.len() >= 4 && whole.iter().all(|w| *w), "{}", b.logs[0]);
}

#[test]
fn two_chips_with_low_energy() {
    let mut b = Bench::new(2200);
    b.add("esp32c3", "both_c3", "ble_both", None, false);
    b.hears(0, "ready", 5000);
    b.add("esp32c3", "both_c3", "ble_both", None, false);
    b.say(1, "l");
    b.hears(1, "wrote it", 12000);
    assert!(b.logs[1].contains("device the value at -52") && b.logs[1].contains("read 42"), "{}", b.logs[1]);
    b.hears(0, "written hi there", 1000);
}
