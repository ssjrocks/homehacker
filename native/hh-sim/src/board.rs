//! A protoboard with its parts and wires: works out what is connected, solves the circuit, and
//! runs the chips on it, one millisecond at a time.

use crate::avr::{AvrChip, parse_hex};
use crate::circuit::*;
use crate::devices::*;
use crate::esp::{EspChip, EspConfig, Model, upload_parts};
use crate::mcu::*;
use serde::Deserialize;
use std::collections::{BTreeMap, HashMap};
use std::path::{Path, PathBuf};

pub const STEP: f64 = 1e-3;
const STEP_NS: u64 = 1_000_000;

/// Holes are numbered row * 64 + column. Rows: 0 and 1 are the top rails (+ and -), 2 to 6 are
/// a to e, 7 to 11 are f to j, 12 and 13 the bottom rails (+ and -).
fn strip(hole: u16) -> u16 {
    let (row, col) = (hole / 64, hole % 64);
    match row {
        2..=6 => 1000 + col,
        7..=11 => 2000 + col,
        r => 3000 + r,
    }
}

#[derive(Deserialize, Clone, Debug)]
pub struct PartDef {
    pub id: u32,
    pub kind: String,
    /// Ohms, farads or milliamp hours, by kind.
    #[serde(default)]
    pub value: f64,
    #[serde(default)]
    pub color: String,
    /// Pin name to hole.
    #[serde(default)]
    pub pins: BTreeMap<String, u16>,
}

#[derive(Deserialize, Clone, Debug)]
pub struct WireDef {
    pub a: u16,
    pub b: u16,
}

#[derive(Deserialize, Clone, Debug, Default)]
pub struct BoardDef {
    pub parts: Vec<PartDef>,
    #[serde(default)]
    pub wires: Vec<WireDef>,
}

#[derive(Clone, Debug)]
pub struct Config {
    pub emulator: PathBuf,
    /// Where each chip's flash contents are kept.
    pub save_dir: PathBuf,
    pub ssid: String,
    pub password: String,
}

/// Something the player should see or hear about.
#[derive(Clone, Debug, PartialEq)]
pub struct Event {
    pub part: u32,
    pub what: &'static str,
}

/// How a chip board is built round its chip.
struct ChipBoard {
    /// Pin that feeds the regulator, and the volts it needs above its output.
    dropout: f64,
    regulator_from: &'static str,
    supply_pin: &'static str,
    supply: f64,
    /// The chip board's own draw while running.
    load_ohms: f64,
    power_on: f64,
    power_off: f64,
    supply_max: f64,
    input_max: f64,
    led_gpio: u8,
    led_active_low: bool,
    pin_ohms: f64,
    pull_ohms: f64,
}

fn chip_board(kind: &str) -> Option<ChipBoard> {
    let esp = ChipBoard {
        dropout: 0.2,
        regulator_from: "5V",
        supply_pin: "3V3",
        supply: 3.3,
        load_ohms: 55.0,
        power_on: 3.0,
        power_off: 2.6,
        supply_max: 4.2,
        input_max: 6.5,
        led_gpio: 8,
        led_active_low: true,
        pin_ohms: 30.0,
        pull_ohms: 45_000.0,
    };
    Some(match kind {
        // The SuperMini's regulator is happy on a single lithium cell...
        "esp32c3" => esp,
        // ...the DevKit's AMS1117 is not: it wants 1.1 V to spare.
        "esp32" => ChipBoard {
            dropout: 1.1,
            regulator_from: "VIN",
            load_ohms: 33.0,
            input_max: 15.0,
            led_gpio: 2,
            led_active_low: false,
            ..esp
        },
        "nano" => ChipBoard {
            dropout: 1.1,
            regulator_from: "VIN",
            supply_pin: "5V",
            supply: 5.0,
            load_ohms: 230.0,
            power_on: 2.9,
            power_off: 2.6,
            supply_max: 6.5,
            input_max: 20.0,
            led_gpio: 13,
            pin_ohms: 25.0,
            pull_ohms: 35_000.0,
            led_active_low: false,
        },
        _ => return None,
    })
}

/// Chip pin number behind a board's pin label, if it is an input/output pin.
pub fn gpio(kind: &str, label: &str) -> Option<u8> {
    let special = match (kind, label) {
        ("esp32", "VP") => 36,
        ("esp32", "VN") => 39,
        ("esp32", "TX0") => 1,
        ("esp32", "RX0") => 3,
        ("esp32", "TX2") => 17,
        ("esp32", "RX2") => 16,
        ("nano", "RX0") => 0,
        ("nano", "TX1") => 1,
        ("nano", "A6" | "A7") => return None, // analog only, on converter channels simavr lacks pads for
        _ => {
            if let Some(a) = label.strip_prefix('A') {
                return a.parse::<u8>().ok().map(|n| 14 + n);
            }
            return label.strip_prefix('D').unwrap_or(label).parse().ok();
        }
    };
    Some(special)
}

struct ChipPin {
    gpio: u8,
    node: Node,
    src: ElemId,
    volts: f64,
    /// Nothing else is on this pin's strip.
    alone: bool,
}

/// What a part remembers when the board is rewired.
#[derive(Default)]
struct Memory {
    chip: Option<Box<dyn Mcu>>,
    chip_error: Option<String>,
    slot: Option<I2cSlot>,
    gps: Option<Gps>,
    broken: bool,
    usb: bool,
    /// Button pressed, knob position, or battery switch.
    input: f64,
    /// Battery charge left, 0 to 1.
    charge: f64,
    heat: f64,
    angle: f64,
    alive: bool,
    regulator_on: bool,
    warned: bool,
    /// The chip board's GND leads back to something that can supply it.
    grounded: bool,
    /// A battery's plus reaches the pins that power the chip board.
    fed: bool,
    /// How long it has been fed and still not running, and whether the player was told why.
    dark_for: f64,
    hinted: bool,
}

struct Part {
    def: PartDef,
    mem: Memory,
    nodes: BTreeMap<String, Node>,
    elems: Vec<ElemId>,
    pins: Vec<ChipPin>,
    /// Averages over the last step.
    amps: f64,
    led_amps: f64,
}

/// What a part shows, for drawing it.
#[derive(Clone, Debug, Default)]
pub struct Look {
    pub powered: bool,
    pub broken: bool,
    /// Brightness of an LED (0 to 1), servo angle in degrees, buzzer pitch in hertz, or battery
    /// charge, by kind.
    pub level: f64,
    pub volts: f64,
    pub amps: f64,
    pub frame: Option<Vec<u8>>,
    pub web: Option<(u16, String)>,
}

pub struct Board {
    cfg: Config,
    circuit: Circuit,
    parts: Vec<Part>,
    /// Node of every strip in use.
    strips: HashMap<u16, Node>,
    events: Vec<Event>,
    noise: Noise,
    pub time: f64,
}

fn led_volts(color: &str) -> f64 {
    match color {
        "red" => 1.95,
        "yellow" => 2.05,
        "green" => 2.2,
        "blue" | "white" => 3.0,
        _ => 2.0,
    }
}

/// Resting voltage of a lithium cell by charge.
fn lipo_volts(charge: f64) -> f64 {
    const CURVE: [(f64, f64); 7] =
        [(0.0, 3.0), (0.05, 3.45), (0.2, 3.68), (0.4, 3.77), (0.6, 3.87), (0.8, 4.02), (1.0, 4.2)];
    for w in CURVE.windows(2) {
        let ((c0, v0), (c1, v1)) = (w[0], w[1]);
        if charge <= c1 {
            return v0 + (v1 - v0) * ((charge - c0) / (c1 - c0)).max(0.0);
        }
    }
    4.2
}

const LED_N: f64 = 2.0;
const LED_RS: f64 = 6.0;
const OFF: f64 = 1e9;

impl Board {
    pub fn new(cfg: Config) -> Self {
        Self {
            cfg,
            circuit: Circuit::new(),
            parts: Vec::new(),
            strips: HashMap::new(),
            events: Vec::new(),
            noise: Noise::new(4242),
            time: 0.0,
        }
    }

    fn part(&mut self, id: u32) -> Option<&mut Part> {
        self.parts.iter_mut().find(|p| p.def.id == id)
    }

    /// Applies a new layout. Parts that stay keep their state: a chip that is still powered
    /// carries on running.
    pub fn rewire(&mut self, def: BoardDef) {
        let mut old: HashMap<u32, Memory> =
            self.parts.drain(..).map(|p| (p.def.id, p.mem)).collect();
        // Join the strips that jumper wires connect.
        let mut root: HashMap<u16, u16> = HashMap::new();
        fn find(root: &mut HashMap<u16, u16>, s: u16) -> u16 {
            let p = *root.entry(s).or_insert(s);
            if p == s {
                return s;
            }
            let r = find(root, p);
            root.insert(s, r);
            r
        }
        for w in &def.wires {
            let (a, b) = (find(&mut root, strip(w.a)), find(&mut root, strip(w.b)));
            root.insert(a, b);
        }
        let mut users: HashMap<u16, usize> = HashMap::new();
        for p in &def.parts {
            for &h in p.pins.values() {
                *users.entry(find(&mut root, strip(h))).or_default() += 1;
            }
        }
        self.circuit = Circuit::new();
        self.strips.clear();
        let mut nets: HashMap<u16, Node> = HashMap::new();
        let keys: Vec<u16> = root.keys().copied().collect();
        for s in keys {
            let r = find(&mut root, s);
            let node = *nets.entry(r).or_insert_with(|| self.circuit.node());
            self.strips.insert(s, node);
        }
        for pd in def.parts {
            let mut mem = old.remove(&pd.id).unwrap_or_else(|| Memory {
                charge: 1.0,
                input: if pd.kind == "pot" { 0.5 } else { 0.0 },
                angle: 90.0,
                ..Default::default()
            });
            let seed = pd.id as u64 + 1;
            match pd.kind.as_str() {
                "bmp280" if mem.slot.is_none() => mem.slot = Some(slot(Bmp280::new(seed))),
                "mpu6050" if mem.slot.is_none() => mem.slot = Some(slot(Mpu6050::new(seed))),
                "oled" if mem.slot.is_none() => mem.slot = Some(slot(Ssd1306::new())),
                "gps" if mem.gps.is_none() => mem.gps = Some(Gps::new(seed)),
                _ => {}
            }
            let nodes: BTreeMap<String, Node> =
                pd.pins.iter().map(|(n, h)| (n.clone(), self.strips[&strip(*h)])).collect();
            let alone = |label: &str, root: &mut HashMap<u16, u16>| {
                pd.pins.get(label).is_none_or(|h| users[&find(root, strip(*h))] < 2)
            };
            let mut part = Part {
                mem,
                nodes,
                elems: Vec::new(),
                pins: Vec::new(),
                amps: 0.0,
                led_amps: 0.0,
                def: pd.clone(),
            };
            if let Some(cb) = chip_board(&pd.kind) {
                self.build_chip(&mut part, &cb, |l| alone(l, &mut root));
            } else {
                self.build_part(&mut part);
            }
            self.parts.push(part);
        }
        self.find_grounds();
        self.link_buses();
    }

    /// Works out which chip boards a battery can really supply. Without a way back from its GND
    /// no current flows through a board, whatever the voltages at its other pins.
    fn find_grounds(&mut self) {
        let mut root: HashMap<Node, Node> = HashMap::new();
        fn find(root: &HashMap<Node, Node>, mut n: Node) -> Node {
            while let Some(&r) = root.get(&n) {
                n = r;
            }
            n
        }
        let mut join = |a: Node, b: Node| {
            let (a, b) = (find(&root, a), find(&root, b));
            if a != b {
                root.insert(a, b);
            }
        };
        for p in &self.parts {
            let ends = match p.def.kind.as_str() {
                "resistor" if p.def.value <= 100.0 => ("1", "2"),
                "button" => ("A1", "B1"),
                "lipo" | "batt9v" => ("+", "-"),
                _ if p.nodes.contains_key("GND2") => ("GND", "GND2"),
                _ => continue,
            };
            if let (Some(&a), Some(&b)) = (p.nodes.get(ends.0), p.nodes.get(ends.1)) {
                join(a, b);
            }
        }
        let batteries: Vec<(Node, u32)> = self
            .parts
            .iter()
            .filter(|p| matches!(p.def.kind.as_str(), "lipo" | "batt9v"))
            .map(|p| (p.nodes["+"], p.def.id))
            .collect();
        // Another chip board can pass its supply on, from its USB cable for one.
        let grounds: Vec<(Node, u32)> = self
            .parts
            .iter()
            .filter(|p| chip_board(&p.def.kind).is_some())
            .map(|p| (p.nodes["GND"], p.def.id))
            .collect();
        for p in &mut self.parts {
            let Some(cb) = chip_board(&p.def.kind) else { continue };
            let gnd = find(&root, p.nodes["GND"]);
            let id = p.def.id;
            p.mem.grounded = batteries.iter().chain(&grounds).any(|&(n, of)| of != id && find(&root, n) == gnd);
            let feeds = [p.nodes[cb.regulator_from], p.nodes[cb.supply_pin], p.nodes["3V3"]];
            p.mem.fed = batteries.iter().any(|(n, _)| feeds.contains(n));
        }
    }

    fn build_chip(&mut self, p: &mut Part, cb: &ChipBoard, mut alone: impl FnMut(&str) -> bool) {
        let c = &mut self.circuit;
        for pin in ["GND", cb.regulator_from, cb.supply_pin, "3V3"] {
            p.nodes.entry(pin.into()).or_insert_with(|| c.node());
        }
        let (gnd, vin, vcc) = (p.nodes["GND"], p.nodes[cb.regulator_from], p.nodes[cb.supply_pin]);
        // A second ground pin on the chip board is the same copper.
        if let Some(&g2) = p.nodes.get("GND2") {
            c.add(Elem::Resistor { a: gnd, b: g2, ohms: 0.01 });
        }
        // 0: USB supply behind its diode. 1: regulator output. 2: what the regulator draws.
        // 3: the chip. 4: 3.3 V output of a 5 V board. 5: on-board LED.
        let usb = c.node();
        p.elems.push(c.add(Elem::Source { p: usb, n: gnd, volts: 0.0, ohms: OFF }));
        let usb_to = if p.def.kind == "nano" { vcc } else { vin };
        c.add(Elem::Diode { a: usb, k: usb_to, is: 1e-5, n: 1.05, rs: 0.05 });
        p.elems.push(c.add(Elem::Source { p: vcc, n: gnd, volts: 0.0, ohms: OFF }));
        p.elems.push(c.add(Elem::Current { from: vin, to: gnd, amps: 0.0 }));
        p.elems.push(c.add(Elem::Resistor { a: vcc, b: gnd, ohms: 1e5 }));
        let v3 = p.nodes["3V3"];
        p.elems.push(if v3 != vcc {
            c.add(Elem::Source { p: v3, n: gnd, volts: 0.0, ohms: OFF })
        } else {
            c.add(Elem::Resistor { a: v3, b: gnd, ohms: OFF })
        });
        let kind = p.def.kind.clone();
        let labels: Vec<String> = p.def.pins.keys().cloned().collect();
        for label in labels {
            let Some(g) = gpio(&kind, &label) else { continue };
            let node = p.nodes[&label];
            let src = c.add(Elem::Source { p: node, n: gnd, volts: 0.0, ohms: OFF });
            p.pins.push(ChipPin { gpio: g, node, src, volts: 0.0, alone: alone(&label) });
        }
        let led_pin = p.pins.iter().find(|x| x.gpio == cb.led_gpio).map(|x| x.node);
        if let Some(n) = led_pin {
            let mid = c.node();
            let (from, to) = if cb.led_active_low { (vcc, n) } else { (n, gnd) };
            c.add(Elem::Resistor { a: from, b: mid, ohms: 1000.0 });
            let is = led_is(led_volts(if cb.led_active_low { "blue" } else { "red" }) - 0.2, LED_N, LED_RS);
            p.elems.push(c.add(Elem::Diode { a: mid, k: to, is, n: LED_N, rs: LED_RS }));
        }
        if p.mem.chip.is_none() && p.mem.chip_error.is_none() {
            let file = self.cfg.save_dir.join(format!("chip-{}.bin", p.def.id));
            let esp = |model| {
                EspChip::new(
                    model,
                    EspConfig {
                        emulator: self.cfg.emulator.clone(),
                        flash: file.clone(),
                        ssid: self.cfg.ssid.clone(),
                        password: self.cfg.password.clone(),
                    },
                )
                .map(|c| Box::new(c) as Box<dyn Mcu>)
            };
            let made = match kind.as_str() {
                "nano" => {
                    let _ = std::fs::create_dir_all(&self.cfg.save_dir);
                    Ok(Box::new(AvrChip::new(Some(file.clone()))) as Box<dyn Mcu>)
                }
                "esp32" => esp(Model::Esp32),
                _ => esp(Model::Esp32C3),
            };
            match made {
                Ok(chip) => p.mem.chip = Some(chip),
                Err(e) => p.mem.chip_error = Some(format!("could not start the chip: {e}")),
            }
        }
    }

    fn build_part(&mut self, p: &mut Part) {
        let c = &mut self.circuit;
        for n in ["1", "2", "3", "A", "K", "A1", "A2", "B1", "B2", "W", "+", "-", "VCC", "GND", "SIG"] {
            if !p.nodes.contains_key(n) {
                let free = c.node();
                p.nodes.insert(n.into(), free);
            }
        }
        let n = |name: &str| p.nodes[name];
        let broken = p.mem.broken;
        let e = &mut p.elems;
        match p.def.kind.as_str() {
            "resistor" => {
                e.push(c.add(Elem::Resistor { a: n("1"), b: n("2"), ohms: p.def.value.max(0.01) }))
            }
            "capacitor" => {
                e.push(c.add(Elem::Capacitor { a: n("1"), b: n("2"), farads: p.def.value.max(1e-12), v: 0.0 }))
            }
            "led" if !broken => {
                let is = led_is(led_volts(&p.def.color), LED_N, LED_RS);
                e.push(c.add(Elem::Diode { a: n("A"), k: n("K"), is, n: LED_N, rs: LED_RS }));
            }
            "button" => {
                c.add(Elem::Resistor { a: n("A1"), b: n("A2"), ohms: 0.01 });
                c.add(Elem::Resistor { a: n("B1"), b: n("B2"), ohms: 0.01 });
                let ohms = if p.mem.input > 0.5 { 0.05 } else { OFF };
                e.push(c.add(Elem::Resistor { a: n("A1"), b: n("B1"), ohms }));
            }
            "pot" => {
                e.push(c.add(Elem::Resistor { a: n("1"), b: n("W"), ohms: 1.0 }));
                e.push(c.add(Elem::Resistor { a: n("W"), b: n("3"), ohms: 1.0 }));
            }
            "buzzer" => e.push(c.add(Elem::Resistor { a: n("+"), b: n("-"), ohms: 1500.0 })),
            "lipo" | "batt9v" => {
                e.push(c.add(Elem::Source { p: n("+"), n: n("-"), volts: 0.0, ohms: OFF }))
            }
            "servo" => {
                e.push(c.add(Elem::Resistor { a: n("VCC"), b: n("GND"), ohms: 600.0 }));
                c.add(Elem::Resistor { a: n("SIG"), b: n("GND"), ohms: 100_000.0 });
            }
            "bmp280" | "mpu6050" | "oled" if !broken => {
                let ohms = if p.def.kind == "oled" { 220.0 } else { 900.0 };
                e.push(c.add(Elem::Resistor { a: n("VCC"), b: n("GND"), ohms }));
                for line in ["SCL", "SDA"] {
                    if let Some(&l) = p.nodes.get(line) {
                        c.add(Elem::Resistor { a: p.nodes["VCC"], b: l, ohms: 4700.0 });
                    }
                }
            }
            "gps" if !broken => {
                e.push(c.add(Elem::Resistor { a: n("VCC"), b: n("GND"), ohms: 75.0 }));
                if let Some(&tx) = p.nodes.get("TX") {
                    c.add(Elem::Resistor { a: p.nodes["VCC"], b: tx, ohms: 300.0 });
                }
            }
            _ => {}
        }
    }

    /// Tells each chip which I2C and serial devices its pins lead to.
    fn link_buses(&mut self) {
        let mut i2c = Vec::new();
        let mut uarts = Vec::new();
        for p in &self.parts {
            if p.mem.broken {
                continue;
            }
            if let Some(s) = &p.mem.slot
                && let (Some(&scl), Some(&sda)) = (p.nodes.get("SCL"), p.nodes.get("SDA"))
            {
                i2c.push((s.clone(), scl, sda));
            }
            if p.mem.gps.is_some() && p.nodes.contains_key("TX") {
                uarts.push((p.nodes["TX"], p.nodes.get("RX").copied()));
            }
        }
        for p in &mut self.parts {
            let at = |node: Node| p.pins.iter().find(|x| x.node == node).map(|x| x.gpio);
            let links = i2c
                .iter()
                .filter_map(|(s, scl, sda)| {
                    let addr = s.lock().unwrap().dev.addr();
                    Some(I2cLink { addr, scl: at(*scl)?, sda: at(*sda)?, slot: s.clone() })
                })
                .collect();
            let led = chip_board(&p.def.kind).map(|b| b.led_gpio);
            let free = p.pins.iter().filter(|x| x.alone && Some(x.gpio) != led).fold(0, |m, x| m | 1u64 << x.gpio);
            let uart = uarts.iter().find_map(|(tx, rx)| {
                Some(UartLink { to_chip: at(*tx)?, from_chip: rx.and_then(at), free })
            });
            let mut pins: Vec<u8> = p.pins.iter().map(|x| x.gpio).collect();
            pins.sort();
            if let Some(chip) = &mut p.mem.chip {
                chip.wire(&pins, links, uart);
            }
        }
    }

    pub fn take_events(&mut self) -> Vec<Event> {
        std::mem::take(&mut self.events)
    }

    /// Anything that could push current?
    fn energised(&self) -> bool {
        self.parts.iter().any(|p| match p.def.kind.as_str() {
            "lipo" | "batt9v" => p.mem.input > 0.5 && p.mem.charge > 0.0,
            _ => p.mem.usb,
        })
    }

    /// Advances one millisecond.
    pub fn step(&mut self, env: &Env) {
        self.time += STEP;
        if !self.energised() {
            self.dark(env);
            return;
        }
        self.set_sources();
        // Outputs that switch during the step split it into phases, solved one by one: a PWM pin
        // at 25 % is really on a quarter of the time, not on at a quarter of the voltage.
        let mut cuts = vec![0.0, 1.0];
        for p in &self.parts {
            for x in &p.pins {
                if let Some(d) = pwm(p, x) {
                    cuts.push(d);
                }
            }
        }
        cuts.sort_by(f64::total_cmp);
        cuts.dedup_by(|a, b| (*a - *b).abs() < 0.004);
        for p in &mut self.parts {
            p.amps = 0.0;
            p.led_amps = 0.0;
            for x in &mut p.pins {
                x.volts = 0.0;
            }
        }
        for w in cuts.windows(2) {
            let (at, share) = ((w[0] + w[1]) / 2.0, w[1] - w[0]);
            for p in &self.parts {
                let Some(cb) = chip_board(&p.def.kind) else { continue };
                let vio = self.circuit.v(p.nodes[cb.supply_pin]) - self.circuit.v(p.nodes["GND"]);
                for x in &p.pins {
                    if let Some(d) = pwm(p, x) {
                        self.circuit.set_source(x.src, if at < d { vio.max(0.0) } else { 0.0 }, cb.pin_ohms);
                    }
                }
            }
            self.circuit.solve(STEP * share);
            for p in &mut self.parts {
                let gnd = p.nodes["GND"];
                for x in &mut p.pins {
                    x.volts += share * (self.circuit.v(x.node) - self.circuit.v(gnd));
                }
                let main = if p.pins.is_empty() { p.elems.first() } else { None };
                if let Some(&e) = main {
                    p.amps += share * self.circuit.current(e);
                } else if let Some(&e) = p.elems.get(5) {
                    p.led_amps += share * self.circuit.current(e).max(0.0);
                }
            }
        }
        self.after_solve(env);
        for p in &mut self.parts {
            if let Some(chip) = &mut p.mem.chip
                && p.mem.alive
            {
                chip.run(STEP_NS);
            }
        }
    }

    /// Nothing is powered: chips off, everything still.
    fn dark(&mut self, env: &Env) {
        for p in &mut self.parts {
            p.amps = 0.0;
            p.led_amps = 0.0;
            if p.mem.alive {
                p.mem.alive = false;
                if let Some(chip) = &mut p.mem.chip {
                    chip.set_power(false);
                }
            }
            if let Some(s) = &p.mem.slot {
                let mut s = s.lock().unwrap();
                s.alive = false;
                s.dev.step(env, STEP);
            }
            p.mem.regulator_on = false;
        }
    }

    fn set_sources(&mut self) {
        for i in 0..self.parts.len() {
            let c = &mut self.circuit;
            let p = &mut self.parts[i];
            if let Some(cb) = chip_board(&p.def.kind) {
                let gnd = c.v(p.nodes["GND"]);
                let vin = c.v(p.nodes[cb.regulator_from]) - gnd;
                let vcc = c.v(p.nodes[cb.supply_pin]) - gnd;
                if p.mem.usb && !p.mem.broken {
                    c.set_source(p.elems[0], 5.1, 0.25);
                } else {
                    c.set_source(p.elems[0], 0.0, OFF);
                }
                // The regulator only pushes: it lets go when something else holds its output up.
                let target = cb.supply.min(vin - cb.dropout);
                let out = c.current(p.elems[1]);
                let grounded = p.mem.usb || p.mem.grounded;
                p.mem.regulator_on = target > 1.0
                    && !p.mem.broken
                    && grounded
                    && if p.mem.regulator_on { out > -1e-3 } else { vcc < target - 0.02 };
                if p.mem.regulator_on {
                    // Move halfway each step, which settles a sagging supply instead of ringing.
                    c.set_source(p.elems[1], target, 0.15);
                    let last = c.current(p.elems[2]);
                    c.set_amps(p.elems[2], (last + out.max(0.0)) / 2.0);
                } else {
                    c.set_source(p.elems[1], 0.0, OFF);
                    c.set_amps(p.elems[2], 0.0);
                }
                c.set_ohms(p.elems[3], if p.mem.alive { cb.load_ohms } else { 1e4 });
                if p.def.kind == "nano" {
                    if vcc > 3.6 && grounded {
                        c.set_source(p.elems[4], 3.3, 2.0);
                    } else {
                        c.set_source(p.elems[4], 0.0, OFF);
                    }
                }
                let Some(chip) = &p.mem.chip else { continue };
                for x in &p.pins {
                    if !p.mem.alive {
                        c.set_source(x.src, 0.0, OFF);
                        continue;
                    }
                    let pin = chip.pin(x.gpio);
                    let (v, r) = match pin.mode {
                        PinMode::Output if pin.duty > 0.5 => (vcc, cb.pin_ohms),
                        PinMode::Output => (0.0, cb.pin_ohms),
                        PinMode::PullUp => (vcc, cb.pull_ohms),
                        PinMode::PullDown => (0.0, cb.pull_ohms),
                        PinMode::OpenDrain if !pin.level => (0.0, cb.pin_ohms),
                        _ => (0.0, OFF),
                    };
                    c.set_source(x.src, v, r);
                }
                continue;
            }
            match p.def.kind.as_str() {
                "button" => c.set_ohms(p.elems[0], if p.mem.input > 0.5 { 0.05 } else { OFF }),
                "pot" => {
                    let at = p.mem.input.clamp(0.0, 1.0);
                    c.set_ohms(p.elems[0], (p.def.value * at).max(20.0));
                    c.set_ohms(p.elems[1], (p.def.value * (1.0 - at)).max(20.0));
                }
                "lipo" | "batt9v" => {
                    let on = p.mem.input > 0.5 && p.mem.charge > 0.0;
                    let (v, r) = if p.def.kind == "lipo" {
                        (lipo_volts(p.mem.charge), 0.08)
                    } else {
                        (6.0 + 3.2 * p.mem.charge, 1.7)
                    };
                    if on { c.set_source(p.elems[0], v, r) } else { c.set_source(p.elems[0], 0.0, OFF) }
                }
                _ => {}
            }
        }
    }

    /// Hands the solved voltages to chips and parts, and works out what gets hot.
    fn after_solve(&mut self, env: &Env) {
        let mut events = Vec::new();
        let mut signals: HashMap<Node, Pin> = HashMap::new();
        for p in &self.parts {
            if let Some(chip) = &p.mem.chip
                && p.mem.alive
            {
                for x in &p.pins {
                    let pin = chip.pin(x.gpio);
                    if pin.mode == PinMode::Output {
                        signals.insert(x.node, pin);
                    }
                }
            }
        }
        let mut uart_bytes: Vec<(Node, Vec<u8>)> = Vec::new();
        let mut rewire = false;
        for p in &mut self.parts {
            let c = &self.circuit;
            let id = p.def.id;
            let across = |a: &str, b: &str| c.v(p.nodes[a]) - c.v(p.nodes[b]);
            if let Some(cb) = chip_board(&p.def.kind) {
                let vcc = across(cb.supply_pin, "GND");
                let vin = across(cb.regulator_from, "GND");
                let grounded = p.mem.usb || p.mem.grounded;
                let backwards = vcc < -0.8 || vin < -0.8;
                if !p.mem.broken && grounded && (vcc > cb.supply_max || vin > cb.input_max || backwards) {
                    p.mem.broken = true;
                    events.push(Event { part: id, what: if backwards { "chip_reversed" } else { "chip_burnt" } });
                }
                let on = grounded
                    && !p.mem.broken
                    && vcc > if p.mem.alive { cb.power_off } else { cb.power_on };
                // A battery is on it and nothing happens: say what is missing, once.
                if on || !p.mem.fed || p.mem.broken || p.mem.usb {
                    p.mem.dark_for = 0.0;
                    p.mem.hinted = false;
                } else if (!grounded || vin > 2.5) && !p.mem.hinted {
                    p.mem.dark_for += STEP;
                    if p.mem.dark_for > 1.2 {
                        p.mem.hinted = true;
                        events.push(Event { part: id, what: if grounded { "weak_battery" } else { "no_ground" } });
                    }
                }
                if let Some(chip) = &mut p.mem.chip {
                    if on != p.mem.alive {
                        chip.set_power(on);
                        p.mem.alive = on;
                    }
                    if on {
                        chip.set_supply(vcc);
                        for x in &mut p.pins {
                            let mode = chip.pin(x.gpio).mode;
                            if x.alone {
                                // An unconnected input picks up whatever is in the air.
                                x.volts = match mode {
                                    PinMode::PullUp => vcc,
                                    PinMode::PullDown => 0.0,
                                    PinMode::Input => {
                                        let v = x.volts.clamp(0.0, vcc);
                                        (v + self.noise.normal() * 0.12 + (vcc * 0.4 - v) * 0.02).clamp(0.0, vcc)
                                    }
                                    _ => x.volts,
                                };
                            }
                            if x.volts > cb.supply + 0.7 && !p.mem.warned {
                                p.mem.warned = true;
                                events.push(Event { part: id, what: "pin_overvoltage" });
                            }
                            chip.set_volts(x.gpio, x.volts);
                        }
                    }
                }
                continue;
            }
            match p.def.kind.as_str() {
                "led" if !p.mem.broken => {
                    // Rated 20 mA; survives 30. Past that it heats with the square of the excess.
                    let over = (p.amps / 0.03).powi(2) - 1.0;
                    p.mem.heat = (p.mem.heat + over * STEP).clamp(0.0, 10.0);
                    if p.mem.heat > 3.0 {
                        p.mem.broken = true;
                        rewire = true;
                        events.push(Event { part: id, what: "led_burnt" });
                    }
                }
                "resistor" => {
                    // Quarter-watt parts.
                    let watts = p.amps * p.amps * p.def.value;
                    p.mem.heat = (p.mem.heat + (watts / 0.5 - 1.0) * STEP).clamp(0.0, 10.0);
                    if p.mem.heat > 2.0 && !p.mem.warned {
                        p.mem.warned = true;
                        events.push(Event { part: id, what: "resistor_hot" });
                    }
                }
                "lipo" | "batt9v" => {
                    let mah = if p.def.value > 0.0 { p.def.value } else { 500.0 };
                    p.mem.charge = (p.mem.charge - p.amps.max(0.0) * STEP / 3.6 / mah).max(0.0);
                    p.mem.heat = (p.mem.heat + (p.amps / 4.0 - 1.0) * STEP).clamp(0.0, 1.0);
                    if p.mem.heat > 0.05 {
                        // The pack's protection board cuts a short circuit off.
                        p.mem.heat = 0.0;
                        p.mem.input = 0.0;
                        events.push(Event { part: id, what: "battery_short" });
                    }
                }
                "servo" => {
                    let v = across("VCC", "GND");
                    p.mem.alive = v > 3.4;
                    let pin = signals.get(&p.nodes["SIG"]);
                    if let Some(pin) = pin.filter(|x| (400.0..2700.0).contains(&x.pulse_us) && p.mem.alive) {
                        let want = ((pin.pulse_us - 544.0) / (2400.0 - 544.0) * 180.0).clamp(0.0, 180.0);
                        let most = 600.0 * STEP * (v / 5.0); // 0.1 s for 60 degrees at 5 V
                        p.mem.angle += (want - p.mem.angle).clamp(-most, most);
                    }
                }
                "buzzer" => {
                    let pin = signals.get(&p.nodes["+"]).or_else(|| signals.get(&p.nodes["-"]));
                    let hz = pin.filter(|x| x.period_us > 0.0).map_or(0.0, |x| 1e6 / x.period_us);
                    p.mem.angle = if (20.0..20_000.0).contains(&hz) { hz } else { 0.0 };
                }
                "gps" => {
                    let v = across("VCC", "GND");
                    let on = !p.mem.broken && v > 2.7;
                    let gps = p.mem.gps.as_mut().unwrap();
                    if on && !p.mem.alive {
                        gps.power_on();
                    }
                    p.mem.alive = on;
                    if on {
                        let bytes = gps.step(env, STEP);
                        if !bytes.is_empty() && p.nodes.contains_key("TX") {
                            uart_bytes.push((p.nodes["TX"], bytes));
                        }
                    }
                }
                "bmp280" | "mpu6050" | "oled" => {
                    let v = across("VCC", "GND");
                    // The bare barometer module has no regulator: 5 V kills it.
                    let max = if p.def.kind == "bmp280" { 4.3 } else { 6.0 };
                    if !p.mem.broken && (v > max || v < -0.8) {
                        p.mem.broken = true;
                        rewire = true;
                        events.push(Event { part: id, what: "module_burnt" });
                    }
                    let on = !p.mem.broken && v > 2.4;
                    let mut s = p.mem.slot.as_ref().unwrap().lock().unwrap();
                    if on && !s.alive {
                        s.dev.power_on();
                    }
                    s.alive = on;
                    p.mem.alive = on;
                    s.dev.step(env, STEP);
                }
                _ => {}
            }
        }
        for (node, bytes) in uart_bytes {
            for p in &mut self.parts {
                let hit = p.pins.iter().any(|x| x.node == node && (p.def.kind != "nano" || x.gpio == 0));
                if let (true, true, Some(chip)) = (hit, p.mem.alive, &mut p.mem.chip) {
                    chip.uart_feed(&bytes);
                }
            }
        }
        self.events.extend(events);
        if rewire {
            // A burnt part leaves the circuit.
            let parts = self.parts.iter().map(|p| p.def.clone()).collect();
            let wires = self.wires_now();
            self.rewire(BoardDef { parts, wires });
        }
    }

    /// Rebuilds wires that give the present connections, for a rebuild without a new layout.
    fn wires_now(&self) -> Vec<WireDef> {
        let hole = |s: u16| match s {
            1000..2000 => 2 * 64 + s - 1000,
            2000..3000 => 7 * 64 + s - 2000,
            _ => (s - 3000) * 64,
        };
        let mut first: HashMap<Node, u16> = HashMap::new();
        let mut out = Vec::new();
        for (&s, &n) in &self.strips {
            let a = *first.entry(n).or_insert(s);
            if a != s {
                out.push(WireDef { a: hole(a), b: hole(s) });
            }
        }
        out
    }

    /// Plugs a USB cable into a chip board, or pulls it.
    pub fn set_usb(&mut self, id: u32, on: bool) {
        if let Some(p) = self.part(id) {
            p.mem.usb = on;
        }
    }

    pub fn set_input(&mut self, id: u32, value: f64) {
        if let Some(p) = self.part(id) {
            p.mem.input = value;
        }
    }

    pub fn set_charge(&mut self, id: u32, value: f64) {
        if let Some(p) = self.part(id) {
            p.mem.charge = value.clamp(0.0, 1.0);
        }
    }

    pub fn reset_chip(&mut self, id: u32) {
        if let Some(chip) = self.part(id).and_then(|p| p.mem.chip.as_mut()) {
            chip.reset();
        }
    }

    /// Writes a compiled sketch, from arduino-cli's output folder, into a chip.
    pub fn flash(&mut self, id: u32, dir: &Path, sketch: &str, boot_app0: &Path) -> Result<(), String> {
        let p = self.part(id).ok_or("no such board")?;
        if let Some(e) = &p.mem.chip_error {
            return Err(e.clone());
        }
        if !p.mem.usb {
            return Err("the board isn't plugged in".into());
        }
        if !p.mem.alive {
            return Err("the board has no power".into());
        }
        let parts = match p.def.kind.as_str() {
            "nano" => {
                let f = dir.join(format!("{sketch}.ino.hex"));
                parse_hex(&std::fs::read_to_string(&f).map_err(|e| format!("{}: {e}", f.display()))?)?
            }
            "esp32" => upload_parts(Model::Esp32, dir, sketch, boot_app0)?,
            _ => upload_parts(Model::Esp32C3, dir, sketch, boot_app0)?,
        };
        p.mem.chip.as_mut().unwrap().flash(&parts)
    }

    /// Serial output since the last call. Without a USB cable there is nobody to read it.
    pub fn serial_take(&mut self, id: u32) -> Vec<u8> {
        let Some(p) = self.part(id) else { return Vec::new() };
        let usb = p.mem.usb;
        let out = p.mem.chip.as_mut().map(|c| c.serial_take()).unwrap_or_default();
        if usb { out } else { Vec::new() }
    }

    pub fn serial_send(&mut self, id: u32, data: &[u8]) {
        if let Some(p) = self.part(id).filter(|p| p.mem.usb)
            && let Some(chip) = &mut p.mem.chip
        {
            chip.serial_send(data);
        }
    }

    pub fn chip_ids(&self) -> Vec<u32> {
        self.parts.iter().filter(|p| p.mem.chip.is_some()).map(|p| p.def.id).collect()
    }

    /// A multimeter across two holes.
    pub fn volts(&self, red: u16, black: u16) -> Option<f64> {
        let v = |h| self.strips.get(&strip(h)).map(|&n| self.circuit.v(n));
        Some(v(red)? - v(black)?)
    }

    pub fn save(&mut self) {
        for p in &mut self.parts {
            if let Some(c) = &mut p.mem.chip {
                c.save();
            }
        }
    }

    pub fn looks(&self) -> Vec<(u32, Look)> {
        self.parts
            .iter()
            .map(|p| {
                let mut l = Look {
                    powered: p.mem.alive,
                    broken: p.mem.broken,
                    amps: p.amps,
                    ..Default::default()
                };
                // Eyes see light roughly by the square root of the current.
                let glow = |amps: f64, full: f64| (amps.max(0.0) / full).sqrt().min(1.3);
                let across = |a: &str, b: &str| {
                    self.circuit.v(p.nodes[a]) - self.circuit.v(p.nodes[b])
                };
                match p.def.kind.as_str() {
                    "led" if !p.mem.broken => l.level = glow(p.amps, 0.02),
                    "servo" | "buzzer" => l.level = p.mem.angle,
                    "lipo" | "batt9v" => {
                        l.level = p.mem.charge;
                        l.powered = p.mem.input > 0.5;
                        l.volts = across("+", "-");
                    }
                    "button" | "pot" => l.level = p.mem.input,
                    "gps" => l.level = p.mem.gps.as_ref().is_some_and(|g| g.has_fix()) as u8 as f64,
                    kind => {
                        if let Some(s) = &p.mem.slot {
                            let s = s.lock().unwrap();
                            l.frame = if s.alive { s.dev.frame() } else { None };
                        }
                        if let Some(cb) = chip_board(kind) {
                            l.level = glow(p.led_amps, 0.002);
                            l.volts = across(cb.supply_pin, "GND");
                            l.web = p.mem.chip.as_ref().and_then(|c| c.web());
                        }
                    }
                }
                (p.def.id, l)
            })
            .collect()
    }
}

/// Duty of a pin that switches within the step.
fn pwm(p: &Part, x: &ChipPin) -> Option<f64> {
    if x.alone || !p.mem.alive {
        return None;
    }
    let pin = p.mem.chip.as_ref()?.pin(x.gpio);
    (pin.mode == PinMode::Output && pin.duty > 0.004 && pin.duty < 0.996).then_some(pin.duty)
}
