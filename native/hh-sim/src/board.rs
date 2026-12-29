//! A protoboard with its parts and wires: works out what is connected, solves the circuit, and
//! runs the chips on it, one millisecond at a time.

use crate::avr::{AvrChip, parse_hex};
use crate::circuit::*;
use crate::devices::*;
use crate::camera::Wish;
use crate::esp::{APP, EspChip, EspConfig, Model, upload_parts};
use crate::mcu::*;
use crate::ota;
use crate::scope::{Picture, Scope, Settings};
use crate::worn::{self, Worn};
use serde::Deserialize;
use std::collections::{BTreeMap, HashMap};
use std::path::{Path, PathBuf};
use std::sync::{Arc, Mutex};

pub const STEP: f64 = 1e-3;
const STEP_NS: u64 = 1_000_000;
/// An eye sees the average of about this many steps, 20 ms. Digits that take turns faster than that
/// look as if they were all lit.
const EYE: usize = 20;

#[path = "drive.rs"]
pub mod drive;

/// Holes on each of the boards that are joined into one circuit: board N starts at N * HOLES.
pub const HOLES: u16 = 4096;
/// As many boards as fit into a hole's number, and a strip's.
pub const BOARDS: usize = 16;
/// From this number on nothing is joined by itself: on a printed circuit board every piece of copper
/// has a number of its own.
pub const COPPER: u16 = 1024;

/// Holes are numbered row * 64 + column. Rows: 0 and 1 are the top rails (+ and -), 2 to 6 are
/// a to e, 7 to 11 are f to j, 12 and 13 the bottom rails (+ and -).
fn strip(hole: u16) -> u16 {
    let (board, hole) = (hole / HOLES, hole % HOLES);
    let (row, col) = (hole / 64, hole % 64);
    board * HOLES
        + match row {
            _ if hole >= COPPER => hole,
            2..=6 => col,
            7..=11 => 64 + col,
            r => 128 + r,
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
    /// Which of the joined boards it sits on, for what it feels there.
    #[serde(default)]
    pub place: usize,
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

/// Where the contents of an SD card are kept.
pub fn card_file(save_dir: &Path, part: u32) -> PathBuf {
    save_dir.join(format!("card-{part}.img"))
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
    /// A colour LED on the board, on this pin.
    rgb_gpio: Option<u8>,
    pin_ohms: f64,
    pull_ohms: f64,
    /// Set for a chip without a board of its own around it.
    bare: Option<Bare>,
}

/// What a chip needs around it when no ready-made board has seen to that.
struct Bare {
    /// Low here holds the chip still. It has to go up, over a resistor, for the chip to start.
    reset: &'static str,
    /// What the chip has inside between that pin and its supply.
    pull: Option<f64>,
    /// Low here at the start, and the chip waits for a new sketch instead of running its own.
    boot: Option<&'static str>,
    /// The serial port it takes sketches through: the pin that sends, and the one that listens.
    uart: Option<[&'static str; 2]>,
    /// The pins for D- and D+, when it has USB inside.
    usb: Option<[&'static str; 2]>,
    crystal: Option<[&'static str; 2]>,
    /// Farads between its supply and ground that keep it steady.
    farads: f64,
}

/// What a switch box turns on, in the order of the bits it reports.
const SWITCHES: [&str; 3] = ["FAN", "HEAT", "PUMP"];
/// And of a home box. Its fourth pin tells of the bell.
const HOME: [&str; 3] = ["LIGHT", "DOOR", "BLIND"];

/// What of it is told by a pin that is HIGH: its switches.
fn switches(kind: &str) -> &'static [&'static str] {
    if kind == "homebox" { &HOME } else { &SWITCHES }
}
/// The outputs of a shift register, and the one that feeds the next.
const SHIFT_PINS: [&str; 9] = ["QA", "QB", "QC", "QD", "QE", "QF", "QG", "QH", "NEXT"];

/// No plain LED on the board.
const NO_LED: u8 = 255;

/// More than any supply has to spare, so that nothing comes out.
const NO_REGULATOR: f64 = 1e3;

/// How long an upload through a serial adapter keeps calling the chip, in seconds.
const CALLS: f64 = 10.0;

fn is_avr(kind: &str) -> bool {
    matches!(kind, "nano" | "uno" | "atmega")
}

/// The chip on an ESP board, whether its USB socket is the chip's own, and megabytes of flash.
fn esp_model(kind: &str) -> Option<(Model, bool, usize)> {
    Some(match kind {
        "esp32c3" | "xiao_c3" => (Model::Esp32C3, true, 4),
        "esp32" => (Model::Esp32, false, 4),
        "esp32s3" => (Model::Esp32S3, false, 4),
        "xiao_s3" | "xiao_sense" => (Model::Esp32S3, true, 8),
        "wroom32" => (Model::Esp32, false, 4),
        "c3wroom" => (Model::Esp32C3, true, 4),
        "esp32c6" => (Model::Esp32C6, true, 4),
        _ => return None,
    })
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
        rgb_gpio: None,
        pin_ohms: 30.0,
        pull_ohms: 45_000.0,
        bare: None,
    };
    // A module straight on a circuit board. It has no regulator: 3.3 V, and no more than 3.6.
    let module = |load_ohms, uart, usb, boot| ChipBoard {
        dropout: NO_REGULATOR,
        regulator_from: "3V3",
        load_ohms,
        supply_max: 3.9,
        input_max: 3.9,
        led_gpio: NO_LED,
        bare: Some(Bare { reset: "EN", pull: None, boot: Some(boot), uart, usb, crystal: None, farads: 4e-6 }),
        ..esp
    };
    Some(match kind {
        "wroom32" => module(47.0, Some(["TXD", "RXD"]), None, "IO0"),
        "c3wroom" => module(60.0, None, Some(["IO18", "IO19"]), "IO9"),
        "atmega" => ChipBoard {
            dropout: NO_REGULATOR,
            regulator_from: "VCC",
            supply_pin: "VCC",
            supply: 5.0,
            load_ohms: 300.0,
            power_on: 2.9,
            power_off: 2.6,
            supply_max: 6.0,
            input_max: 6.0,
            led_gpio: NO_LED,
            pin_ohms: 25.0,
            pull_ohms: 35_000.0,
            bare: Some(Bare {
                reset: "RESET",
                pull: Some(45_000.0),
                boot: None,
                uart: Some(["TX1", "RX0"]),
                usb: None,
                crystal: Some(["XTAL1", "XTAL2"]),
                farads: 4e-8,
            }),
            ..esp
        },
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
        "esp32s3" => ChipBoard { dropout: 0.4, load_ohms: 40.0, led_gpio: NO_LED, rgb_gpio: Some(48), ..esp },
        "esp32c6" => ChipBoard { dropout: 0.4, led_gpio: NO_LED, rgb_gpio: Some(8), ..esp },
        "xiao_c3" => ChipBoard { led_gpio: NO_LED, ..esp },
        "xiao_s3" => ChipBoard { load_ohms: 40.0, led_gpio: 21, ..esp },
        // The camera takes nearly as much as the chip.
        "xiao_sense" => ChipBoard { load_ohms: 25.0, led_gpio: 21, ..esp },
        "nano" | "uno" => ChipBoard {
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
            rgb_gpio: None,
            bare: None,
        },
        _ => return None,
    })
}

/// A part that needs power to work: what it draws, and the volts it lives between.
struct Module {
    ohms: f64,
    min: f64,
    max: f64,
}

fn module(kind: &str) -> Option<Module> {
    let (ohms, min, max) = match kind {
        // The bare barometer module has no regulator: 5 V kills it.
        "bmp280" => (900.0, 2.4, 4.3),
        "mpu6050" => (900.0, 2.4, 6.0),
        "oled" => (220.0, 2.4, 6.0),
        "gps" => (75.0, 2.7, 6.0),
        "rtk" => (40.0, 2.7, 6.0),
        "sht31" | "bh1750" | "ds3231" => (3000.0, 2.4, 6.0),
        "compass" | "mlx90614" => (2000.0, 2.4, 6.0),
        "ads1115" => (5000.0, 2.2, 6.0),
        "ina219" => (3000.0, 2.7, 6.0),
        "lcd1602" => (160.0, 2.7, 7.0),
        "hcsr04" => (330.0, 2.8, 6.0),
        "dht22" => (2000.0, 2.8, 6.5),
        "ws2812" => (3000.0, 2.9, 6.5),
        "pir" => (5000.0, 2.7, 13.0),
        "slot" => (600.0, 2.8, 6.0),
        "ireye" => (250.0, 2.8, 6.0),
        "tcs34725" => (400.0, 2.8, 6.0),
        "mq2" => (33.0, 4.0, 6.5),
        "touch" => (5000.0, 2.2, 6.0),
        "tmp36" => (60_000.0, 2.6, 6.0),
        "relay" => (4000.0, 3.9, 7.0),
        "ds18b20" => (4000.0, 2.8, 6.0),
        "soil" => (660.0, 2.9, 6.0),
        "switchbox" => (2000.0, 3.2, 6.5),
        "homebox" => (2000.0, 2.9, 6.5),
        "hc595" => (50_000.0, 1.9, 7.0),
        "sdcard" => (120.0, 3.0, 6.0),
        "tft" => (150.0, 2.8, 6.0),
        "stepper" => (5000.0, 3.5, 7.5),
        "a4988" => (1000.0, 2.9, 5.8),
        // Both on a small adapter that makes 3.3 V of whatever it gets.
        "hc05" => (125.0, 3.5, 6.5),
        "nrf24" => (110.0, 3.0, 6.0),
        "flow" => (110.0, 3.1, 6.0),
        "lora" => (300.0, 3.0, 6.0),
        _ => return None,
    };
    Some(Module { ohms, min, max })
}

/// Pins a part has to have; any the layout leaves out get a node of their own.
fn part_pins(kind: &str) -> &'static [&'static str] {
    match kind {
        "resistor" | "capacitor" | "ldr" | "thermistor" => &["1", "2"],
        "led" | "diode" => &["A", "K"],
        "button" => &["A1", "A2", "B1", "B2"],
        "pot" => &["1", "W", "3"],
        "switch" => &["1", "C", "3"],
        "buzzer" | "lipo" | "batt9v" | "psu" | "motor" => &["+", "-"],
        "usb" => &["VBUS", "GND"],
        "serial" => &["DTR", "RXD", "TXD", "5V", "GND", "3V3"],
        "ap2112" => &["IN", "GND", "EN", "OUT"],
        "crystal" => &["1", "2"],
        "servo" | "servo_big" => &["VCC", "GND", "SIG"],
        "npn" => &["E", "B", "C"],
        "mosfet" => &["G", "D", "S"],
        "rgbled" => &["R", "K", "G", "B"],
        "seg7" => &["A", "B", "C", "D", "E", "F", "G", "DP", "COM", "COM2"],
        "keypad" => &["R1", "R2", "R3", "R4", "C1", "C2", "C3", "C4"],
        "joystick" => &["GND", "VCC", "VRX", "VRY", "SW"],
        "encoder" => &["CLK", "DT", "SW", "VCC", "GND"],
        "relay" => &["VCC", "GND", "IN", "NC", "COM", "NO"],
        "tmp36" | "pir" | "slot" | "ireye" => &["VCC", "GND", "OUT"],
        "mq2" => &["VCC", "GND", "DO", "AO"],
        "touch" => &["VCC", "GND", "SIG"],
        "soil" => &["VCC", "GND", "AO"],
        "switchbox" => &["VCC", "GND", "FAN", "HEAT", "PUMP"],
        "homebox" => &["VCC", "GND", "LIGHT", "DOOR", "BLIND", "BELL"],
        "ina219" => &["VCC", "GND", "VIN+", "VIN-"],
        "ads1115" => &["VCC", "GND", "A0", "A1", "A2", "A3"],
        "ds18b20" => &["VCC", "GND", "DATA"],
        "hc595" => &["VCC", "GND", "SER", "SRCLK", "RCLK", "OE", "CLR", "QA", "QB", "QC", "QD", "QE", "QF", "QG", "QH", "NEXT"],
        "tft" => &["VCC", "GND", "SCK", "SDA", "RES", "DC", "CS", "BL"],
        "sdcard" => &["VCC", "GND", "SCK", "MOSI", "MISO", "CS"],
        "stepper" => &["VCC", "GND", "IN1", "IN2", "IN3", "IN4"],
        "a4988" => &["VCC", "GND", "GND2", "VMOT", "STEP", "DIR", "ENABLE", "MS1", "MS2", "MS3", "RESET", "SLEEP", "1A", "1B", "2A", "2B"],
        "hc05" => &["STATE", "RXD", "TXD", "GND", "VCC", "EN"],
        "flow" => &["VCC", "GND", "SCK", "MOSI", "MISO", "CS"],
        "nrf24" => &["VCC", "GND", "CE", "CSN", "SCK", "MOSI", "MISO", "IRQ"],
        "lora" => &["VCC", "GND", "SCK", "MISO", "MOSI", "CS", "RST", "DIO0"],
        "nema17" => &["A+", "A-", "B+", "B-"],
        "lm7805" | "ld1117" => &["IN", "GND", "OUT"],
        "buck" => &["IN+", "IN-", "OUT+", "OUT-"],
        "ribbon" => &[],
        kind if drive::is(kind) => drive::pins(kind),
        _ => &["VCC", "GND"],
    }
}

/// The two pins that a battery, a supply or a USB socket feeds a circuit through.
fn supply_pins(kind: &str) -> Option<(&'static str, &'static str)> {
    match kind {
        "lipo" | "batt9v" | "psu" => Some(("+", "-")),
        "usb" => Some(("VBUS", "GND")),
        _ => drive::supply(kind),
    }
}

/// A voltage regulator between its input and output.
struct Regulator {
    /// Volts it needs above its output.
    dropout: f64,
    volts: f64,
    amps: f64,
    max: f64,
    /// Turns what it doesn't need into heat, instead of taking less current.
    linear: bool,
}

fn regulator(kind: &str, set: f64) -> Option<Regulator> {
    Some(match kind {
        "lm7805" => Regulator { dropout: 1.8, volts: 5.0, amps: 1.5, max: 35.0, linear: true },
        "ld1117" => Regulator { dropout: 1.1, volts: 3.3, amps: 0.95, max: 15.0, linear: true },
        // Needs so little to spare that a lithium cell does.
        "ap2112" => Regulator { dropout: 0.25, volts: 3.3, amps: 0.6, max: 6.5, linear: true },
        "buck" => Regulator { dropout: 1.2, volts: set.clamp(1.25, 30.0), amps: 2.5, max: 40.0, linear: false },
        _ => return None,
    })
}

/// Pins of the supply side and the output side: plus in, minus in, plus out, minus out.
fn regulator_pins(kind: &str) -> [&'static str; 4] {
    if kind == "buck" { ["IN+", "IN-", "OUT+", "OUT-"] } else { ["IN", "GND", "OUT", "GND"] }
}

/// What a stepper driver's coil outputs do with a motor's leads: the way it turns, if it does.
fn motor_way(driver: &Part, motor: &Part) -> Option<f64> {
    let coil = |plus: &str, minus: &str| {
        let (p, m) = (motor.nodes[plus], motor.nodes[minus]);
        ["1", "2"].iter().enumerate().find_map(|(i, n)| {
            let (a, b) = (driver.nodes[&format!("{n}A")], driver.nodes[&format!("{n}B")]);
            if (p, m) == (a, b) { Some((i, 1.0)) } else if (p, m) == (b, a) { Some((i, -1.0)) } else { None }
        })
    };
    let ((i, a), (j, b)) = (coil("A+", "A-")?, coil("B+", "B-")?);
    (i != j).then_some(if i == 0 { a * b } else { -a * b })
}

/// A light resistor of the common 5528 kind: 15 k in dim light, a few hundred ohms in sunshine.
fn ldr_ohms(lux: f64) -> f64 {
    (15_000.0 * (10.0 / lux.max(0.01)).powf(0.7)).clamp(100.0, 1e6)
}

/// 10 k at 25 degrees, B 3950.
fn thermistor_ohms(c: f64) -> f64 {
    1e4 * (3950.0 * (1.0 / (c + 273.15) - 1.0 / 298.15)).exp()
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
        ("esp32s3", "TX") => 43,
        ("esp32s3", "RX") => 44,
        ("c3wroom", "TXD") => 21,
        ("c3wroom", "RXD") => 20,
        ("wroom32", "TXD") => 1,
        ("wroom32", "RXD") => 3,
        ("wroom32", "VP") => 36,
        ("wroom32", "VN") => 39,
        ("atmega", "RX0") => 0,
        ("atmega", "TX1") => 1,
        ("esp32c6", "TX") => 16,
        ("esp32c6", "RX") => 17,
        ("xiao_c3" | "xiao_s3" | "xiao_sense", _) => {
            let n: usize = label.strip_prefix('D')?.parse().ok()?;
            let map: [u8; 11] = if kind == "xiao_c3" {
                [2, 3, 4, 5, 6, 7, 21, 20, 8, 9, 10]
            } else {
                [1, 2, 3, 4, 5, 6, 43, 44, 7, 8, 9]
            };
            return map.get(n).copied();
        }
        ("nano" | "atmega", "A6" | "A7") => return None, // analog only, on converter channels simavr lacks pads for
        _ => {
            if let Some(a) = label.strip_prefix('A') {
                return a.parse::<u8>().ok().map(|n| 14 + n);
            }
            return label.trim_start_matches("IO").trim_start_matches('D').parse().ok();
        }
    };
    Some(special)
}

struct ChipPin {
    gpio: u8,
    node: Node,
    src: ElemId,
    volts: f64,
    amps: f64,
    /// Nothing else is on this pin's strip.
    alone: bool,
}

/// What a part remembers when the board is rewired.
#[derive(Default)]
struct Memory {
    chip: Option<Box<dyn Mcu>>,
    chip_error: Option<String>,
    slot: Option<I2cSlot>,
    pulse: Option<PulseSlot>,
    gps: Option<Gps>,
    rtk: Option<Rtk>,
    bt: Option<Hc05>,
    /// The serial device that a chip's wires lead to, by its number.
    serial: Vec<u32>,
    spi: Option<SpiSlot>,
    logic: Option<LogicSlot>,
    warm: Option<Thermometer>,
    /// Which stepper motor's driver this is on, and the way it turns.
    driver: Option<(u32, f64)>,
    broken: bool,
    usb: bool,
    /// Button pressed, knob position, or battery switch. Some parts have more than one.
    input: [f64; 3],
    /// Battery charge left, 0 to 1.
    charge: f64,
    heat: f64,
    angle: f64,
    /// Something is in the slot of a light barrier, for this many steps more.
    cut: u8,
    alive: bool,
    regulator_on: bool,
    warned: bool,
    /// The chip board's GND leads back to something that can supply it.
    grounded: bool,
    /// A battery's plus reaches the pins that power the chip board.
    fed: bool,
    /// How long it has been fed and still not running, and whether the player was told why.
    dark_for: f64,
    /// How long its power has been good.
    steady: f64,
    hinted: bool,
    /// How long a pin has been giving more than it can, and whether the player was told.
    strained: f64,
    strain_told: bool,
    /// Volts at a chip board's supply pins (input, chip) or across a capacitor, as last solved: a
    /// new layout starts from them, so nothing notices that the circuit was built again.
    volts: [f64; 2],
    rebuilt: bool,
    bare: BareState,
    /// For a serial adapter or a USB socket: the chip at the other end of its data lines.
    link: Option<u32>,
    /// What is wrong with those lines, or keeps a bare chip from running.
    trouble: &'static str,
    /// A sketch that waits for the chip to listen, and for how much longer it does.
    upload: Option<(Vec<FlashPart>, f64)>,
    /// For how much longer the adapter holds its DTR pin low, and whether it did before.
    dtr: f64,
    dtr_was: bool,
    /// What only the parts of drive.rs have.
    drive: drive::State,
}

/// How a chip without a board of its own is doing.
#[derive(Default)]
struct BareState {
    /// Out of reset.
    up: bool,
    /// Waiting for a sketch, because its boot pin was low when it started.
    loader: bool,
    /// Seconds since it started.
    since: f64,
    /// Lowest volts at its reset pin during the last step.
    lowest: f64,
    /// Farads at its supply pin, and what is wrong with its crystal.
    farads: f64,
    clock: &'static str,
    radio: bool,
    /// Its second supply pin, the one for the analog side, hangs in the air.
    half: bool,
    shaken: bool,
}

struct Part {
    /// What is wrong with it, if it was used before.
    wear: Worn,
    def: PartDef,
    mem: Memory,
    nodes: BTreeMap<String, Node>,
    elems: Vec<ElemId>,
    pins: Vec<ChipPin>,
    /// Averages over the last step.
    amps: f64,
    led_amps: f64,
    /// Current through each LED of a part that has several.
    glow: Vec<f64>,
    /// The same for the last steps, one after the other. A part with one LED has it here too.
    past: std::collections::VecDeque<Vec<f64>>,
}

impl Part {
    /// The current through one of its LEDs, as an eye sees it.
    fn seen(&self, i: usize) -> f64 {
        self.past.iter().filter_map(|p| p.get(i)).sum::<f64>() / self.past.len().max(1) as f64
    }

    fn env(&self, envs: &[Env]) -> Env {
        envs.get(self.def.place).or(envs.first()).copied().unwrap_or_default()
    }
}

/// Parts on their way from one circuit to another, running chips and all.
pub struct Luggage(Vec<(u32, Memory)>);

/// What a part shows, for drawing it.
#[derive(Clone, Debug, Default)]
pub struct Look {
    pub powered: bool,
    pub broken: bool,
    /// Brightness of an LED (0 to 1), servo angle in degrees, buzzer pitch in hertz, or battery
    /// charge, by kind. A motor's turns a second.
    pub level: f64,
    pub volts: f64,
    pub amps: f64,
    /// A display's picture, or the brightness of each LED of a part that has several.
    pub frame: Option<Vec<u8>>,
    pub web: Option<(u16, String)>,
    /// Its sketch takes a new one over the air.
    pub updates: bool,
    /// What its sketch wants the camera to see.
    pub camera: Option<Wish>,
    /// What keeps a bare chip from running, or an adapter from reaching one. Empty when all is well.
    pub trouble: &'static str,
    /// The chip that an adapter or a USB socket leads to.
    pub link: Option<u32>,
}

pub struct Board {
    cfg: Config,
    circuit: Circuit,
    parts: Vec<Part>,
    /// Node of every strip in use.
    strips: HashMap<u16, Node>,
    events: Vec<Event>,
    noise: Noise,
    /// The surroundings of each joined board.
    envs: Vec<Env>,
    /// Parts that arrived from another circuit and get their place with the next layout.
    arrived: Vec<(u32, Memory)>,
    /// What is wrong with the used parts among them.
    worn: HashMap<u32, Worn>,
    scope: Option<Scope>,
    /// Finished uploads that took a while.
    flashed: Vec<(u32, Result<(), String>)>,
    /// A line jumped since the last step: what a capacitor passes on of that is over in no time.
    jumped: bool,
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
            envs: Vec::new(),
            arrived: Vec::new(),
            worn: HashMap::new(),
            scope: None,
            flashed: Vec::new(),
            jumped: false,
            time: 0.0,
        }
    }

    fn part(&mut self, id: u32) -> Option<&mut Part> {
        self.parts.iter_mut().find(|p| p.def.id == id)
    }

    /// Says which parts of the layouts to come are worn, and how.
    pub fn set_worn(&mut self, worn: HashMap<u32, Worn>) {
        self.worn = worn;
    }

    /// Applies a new layout. Parts that stay keep their state: a chip that is still powered
    /// carries on running.
    pub fn rewire(&mut self, def: BoardDef) {
        let kinds: HashMap<u32, String> = def.parts.iter().map(|p| (p.id, p.kind.clone())).collect();
        // A number may have gone to something else in the meantime, which begins afresh.
        let stays = self.parts.drain(..).filter(|p| kinds.get(&p.def.id) == Some(&p.def.kind));
        let mut old: HashMap<u32, Memory> =
            stays.map(|p| (p.def.id, p.mem)).chain(self.arrived.drain(..)).collect();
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
                input: match pd.kind.as_str() {
                    "pot" => [0.5, 0.0, 0.0],
                    "psu" => [0.0, 5.0, 0.5],
                    "buck" => [5.0, 0.0, 0.0],
                    _ => [0.0; 3],
                },
                angle: if pd.kind.starts_with("servo") { 90.0 } else { 0.0 },
                ..Default::default()
            });
            mem.rebuilt = true;
            let seed = pd.id as u64 + 1;
            match pd.kind.as_str() {
                "bmp280" if mem.slot.is_none() => mem.slot = Some(slot(Bmp280::new(seed))),
                "mpu6050" if mem.slot.is_none() => mem.slot = Some(slot(Mpu6050::new(seed))),
                "oled" if mem.slot.is_none() => mem.slot = Some(slot(Ssd1306::new())),
                "sht31" if mem.slot.is_none() => mem.slot = Some(slot(Sht31::new(seed))),
                "tcs34725" if mem.slot.is_none() => mem.slot = Some(slot(Tcs34725::default())),
                "bh1750" if mem.slot.is_none() => mem.slot = Some(slot(Bh1750::default())),
                "mlx90614" if mem.slot.is_none() => mem.slot = Some(slot(Mlx90614::new(seed))),
                "compass" if mem.slot.is_none() => mem.slot = Some(slot(Hmc5883::new(seed))),
                "ds3231" if mem.slot.is_none() => mem.slot = Some(slot(Ds3231::new())),
                "ads1115" if mem.slot.is_none() => mem.slot = Some(slot(Ads1115::new(seed))),
                "ina219" if mem.slot.is_none() => mem.slot = Some(slot(Ina219::new(seed))),
                "lcd1602" if mem.slot.is_none() => mem.slot = Some(slot(Lcd1602::new())),
                "hcsr04" if mem.pulse.is_none() => mem.pulse = Some(pulse_slot(HcSr04::new(seed))),
                "dht22" if mem.pulse.is_none() => mem.pulse = Some(pulse_slot(Dht22::new(seed))),
                "ws2812" if mem.pulse.is_none() => mem.pulse = Some(pulse_slot(Ws2812::new(8))),
                "esp32s3" | "esp32c6" if mem.pulse.is_none() => mem.pulse = Some(pulse_slot(Ws2812::new(1))),
                "ds18b20" if mem.warm.is_none() => mem.warm = Some(Arc::new(Mutex::new(Ds18b20::new(seed)))),
                "flow" if mem.spi.is_none() => mem.spi = Some(spi_slot(flow::Flow::default())),
                "tft" if mem.spi.is_none() => mem.spi = Some(spi_slot(Tft::default())),
                "sdcard" if mem.spi.is_none() => mem.spi = Some(spi_slot(SdCard::new(card_file(&self.cfg.save_dir, pd.id)))),
                "hc595" if mem.logic.is_none() => mem.logic = Some(Logic::slot(LogicChip::Shift(Shift::default()))),
                "a4988" if mem.logic.is_none() => mem.logic = Some(Logic::slot(LogicChip::Step(StepDriver::default()))),
                "nrf24" | "lora" if mem.spi.is_none() => {
                    mem.spi = Some(spi_slot(RadioPort::new(&pd.kind, pd.id)));
                    mem.logic = Some(Logic::slot(LogicChip::Radio(pd.id)));
                }
                "hc05" if mem.bt.is_none() => {
                    mem.bt = Some(Hc05::new(pd.id, self.cfg.save_dir.join(format!("hc05-{}.json", pd.id))));
                }
                "gps" if mem.gps.is_none() => mem.gps = Some(Gps::new(seed)),
                "rtk" if mem.rtk.is_none() => mem.rtk = Some(Rtk::new(seed)),
                _ => {}
            }
            let wear = self.worn.get(&pd.id).cloned().unwrap_or_default();
            // A dead part sits in its holes, but its pins lead nowhere.
            let nodes: BTreeMap<String, Node> = (pd.pins.iter())
                .map(|(n, h)| (n.clone(), if wear.is("dead") { self.circuit.node() } else { self.strips[&strip(*h)] }))
                .collect();
            let alone = |label: &str, root: &mut HashMap<u16, u16>| {
                pd.pins.get(label).is_none_or(|h| users[&find(root, strip(*h))] < 2)
            };
            let mut part = Part {
                wear,
                mem,
                nodes,
                elems: Vec::new(),
                pins: Vec::new(),
                amps: 0.0,
                led_amps: 0.0,
                glow: Vec::new(),
                past: Default::default(),
                def: pd.clone(),
            };
            if let Some(cb) = chip_board(&pd.kind) {
                self.build_chip(&mut part, &cb, |l| alone(l, &mut root));
            } else {
                self.build_part(&mut part);
            }
            if let (true, Some((a, b))) = (part.wear.is("short"), worn::ends(&pd.kind)) {
                self.circuit.add(Elem::Resistor { a: part.nodes[a], b: part.nodes[b], ohms: 0.5 });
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
            let ends: &[(&str, &str)] = match p.def.kind.as_str() {
                "resistor" if p.def.value <= 100.0 => &[("1", "2")],
                "button" => &[("A1", "B1")],
                "switch" => &[("1", "C"), ("C", "3")],
                "relay" => &[("NC", "COM"), ("COM", "NO")],
                "mosfet" => &[("D", "S")],
                "npn" => &[("C", "E")],
                "ina219" => &[("VIN+", "VIN-")],
                "buck" => &[("IN-", "OUT-")],
                "lipo" | "batt9v" | "psu" => &[("+", "-")],
                "usb" => &[("VBUS", "GND")],
                "serial" => &[("5V", "GND"), ("3V3", "GND")],
                kind if drive::is(kind) => drive::joins(kind),
                _ => &[("GND", "GND2"), ("GND", "GND3"), ("GND", "GND4")],
            };
            for (a, b) in ends {
                if let (Some(&a), Some(&b)) = (p.nodes.get(*a), p.nodes.get(*b)) {
                    join(a, b);
                }
            }
        }
        let batteries: Vec<(Node, u32)> = self
            .parts
            .iter()
            .filter_map(|p| Some((p.nodes[supply_pins(&p.def.kind)?.0], p.def.id)))
            .chain(self.parts.iter().filter(|p| p.def.kind == "serial").flat_map(|p| ["5V", "3V3"].map(|n| (p.nodes[n], p.def.id))))
            .collect();
        // What a regulator gives comes from a battery too.
        let regulated: Vec<Node> = self
            .parts
            .iter()
            .filter(|p| regulator(&p.def.kind, 5.0).is_some())
            .map(|p| p.nodes[regulator_pins(&p.def.kind)[2]])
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
            p.mem.fed = batteries.iter().any(|(n, _)| feeds.contains(n)) || regulated.iter().any(|n| feeds.contains(n));
        }
        let same = |a: Node, b: Node| find(&root, a) == find(&root, b);
        self.look_around(same);
    }

    /// Looks at what is around the chips without a board of their own, and which of them an adapter
    /// or a USB socket leads to.
    fn look_around(&mut self, same_ground: impl Fn(Node, Node) -> bool) {
        let two = |p: &Part| Some((*p.nodes.get("1")?, *p.nodes.get("2")?));
        let caps: Vec<(Node, Node, f64)> =
            self.parts.iter().filter(|p| p.def.kind == "capacitor").filter_map(|p| two(p).map(|(a, b)| (a, b, p.def.value * p.wear.left()))).collect();
        let farads = |a: Node, b: Node| -> f64 { caps.iter().filter(|c| (c.0, c.1) == (a, b) || (c.1, c.0) == (a, b)).map(|c| c.2).sum() };
        let crystals: Vec<(Node, Node)> = self.parts.iter().filter(|p| p.def.kind == "crystal" && !p.mem.broken).filter_map(two).collect();
        let small: Vec<(Node, Node)> =
            self.parts.iter().filter(|p| p.def.kind == "resistor" && p.def.value <= 2200.0 && !p.mem.broken).filter_map(two).collect();
        // A line may go through a small resistor on its way.
        let line = |a: Node, b: Node| a == b || small.iter().any(|&(c, d)| (a, b) == (c, d) || (b, a) == (c, d));
        let mut chips = Vec::new();
        for p in &mut self.parts {
            let Some(cb) = chip_board(&p.def.kind) else { continue };
            let Some(bare) = cb.bare else { continue };
            let gnd = p.nodes["GND"];
            p.mem.bare.farads = farads(p.nodes[cb.supply_pin], gnd);
            p.mem.bare.clock = match bare.crystal.map(|n| n.map(|n| p.nodes[n])) {
                None => "",
                Some([a, b]) if !crystals.iter().any(|&c| c == (a, b) || c == (b, a)) => "no_crystal",
                Some([a, b]) if farads(a, gnd).max(farads(b, gnd)) > 1e-10 => "crystal_load",
                Some(_) => "",
            };
            let ends = |names: Option<[&'static str; 2]>| names.map(|n| n.map(|n| p.nodes[n]));
            chips.push((p.def.id, gnd, ends(bare.uart), ends(bare.usb)));
        }
        for p in &mut self.parts {
            let usb = match p.def.kind.as_str() {
                "serial" => false,
                "usb" => true,
                _ => continue,
            };
            // Its line that listens, and the one that talks.
            let (Some(&a), Some(&b)) = (p.nodes.get(if usb { "D-" } else { "RXD" }), p.nodes.get(if usb { "D+" } else { "TXD" })) else {
                p.mem.link = None;
                continue;
            };
            (p.mem.link, p.mem.trouble) = (None, "no_chip");
            for (id, gnd, uart, own) in &chips {
                let Some([c, d]) = (if usb { *own } else { *uart }) else { continue };
                if line(a, c) && line(b, d) {
                    (p.mem.link, p.mem.trouble) = if same_ground(p.nodes["GND"], *gnd) { (Some(*id), "") } else { (None, "no_ground") };
                    break;
                }
                if line(a, d) || line(b, c) {
                    p.mem.trouble = "swapped";
                } else if (line(a, c) || line(b, d)) && p.mem.trouble != "swapped" {
                    p.mem.trouble = "one_line";
                }
            }
        }
    }

    fn build_chip(&mut self, p: &mut Part, cb: &ChipBoard, mut alone: impl FnMut(&str) -> bool) {
        let c = &mut self.circuit;
        for pin in ["GND", cb.regulator_from, cb.supply_pin, "3V3"] {
            p.nodes.entry(pin.into()).or_insert_with(|| c.node());
        }
        if let Some(b) = &cb.bare {
            let more = [b.uart, b.usb, b.crystal].into_iter().flatten().flatten().chain(b.boot).chain(is_avr(&p.def.kind).then_some("AVCC"));
            for pin in more.chain([b.reset]) {
                p.nodes.entry(pin.into()).or_insert_with(|| c.node());
            }
            let (reset, supply) = (p.nodes[b.reset], p.nodes[cb.supply_pin]);
            match b.pull {
                Some(ohms) => c.add(Elem::Resistor { a: supply, b: reset, ohms }),
                None => c.add(Elem::Resistor { a: reset, b: p.nodes["GND"], ohms: 5e6 }),
            };
        }
        let (gnd, vin, vcc) = (p.nodes["GND"], p.nodes[cb.regulator_from], p.nodes[cb.supply_pin]);
        // Further pins for ground or 3.3 V on the chip board are the same copper.
        for (name, to) in [("GND2", gnd), ("GND3", gnd), ("GND4", gnd), ("3V32", p.nodes["3V3"]), ("VCC2", vcc)] {
            if let Some(&n) = p.nodes.get(name) {
                c.add(Elem::Resistor { a: to, b: n, ohms: 0.01 });
            }
        }
        // 0: USB supply behind its diode. 1: regulator output. 2: what the regulator draws.
        // 3: the chip. 4: 3.3 V output of a 5 V board. 5: on-board LED.
        let usb = c.node();
        p.elems.push(c.add(Elem::Source { p: usb, n: gnd, volts: 0.0, ohms: OFF }));
        let usb_to = if is_avr(&p.def.kind) { vcc } else { vin };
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
            p.pins.push(ChipPin { gpio: g, node, src, volts: 0.0, amps: 0.0, alone: alone(&label) });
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
            let made = match esp_model(&kind) {
                None => {
                    let _ = std::fs::create_dir_all(&self.cfg.save_dir);
                    Ok(Box::new(AvrChip::new(Some(file.clone()))) as Box<dyn Mcu>)
                }
                Some((model, own_usb, flash_mb)) => EspChip::new(
                    model,
                    EspConfig {
                        id: p.def.id,
                        emulator: self.cfg.emulator.clone(),
                        flash: file.clone(),
                        ssid: self.cfg.ssid.clone(),
                        password: self.cfg.password.clone(),
                        own_usb,
                        flash_mb,
                        camera: kind == "xiao_sense",
                    },
                )
                .map(|c| Box::new(c) as Box<dyn Mcu>),
            };
            match made {
                Ok(chip) => p.mem.chip = Some(chip),
                Err(e) => p.mem.chip_error = Some(format!("could not start the chip: {e}")),
            }
        }
    }

    fn build_part(&mut self, p: &mut Part) {
        let c = &mut self.circuit;
        for n in part_pins(&p.def.kind) {
            if !p.nodes.contains_key(*n) {
                let free = c.node();
                p.nodes.insert((*n).into(), free);
            }
        }
        let n = |name: &str| p.nodes[name];
        let broken = p.mem.broken;
        let e = &mut p.elems;
        match p.def.kind.as_str() {
            "resistor" => {
                e.push(c.add(Elem::Resistor { a: n("1"), b: n("2"), ohms: p.def.value.max(0.01) / p.wear.left() }))
            }
            "capacitor" => {
                e.push(c.add(Elem::Capacitor { a: n("1"), b: n("2"), farads: p.def.value.max(1e-12) * p.wear.left(), v: p.mem.volts[0] }))
            }
            "led" if !broken => {
                let is = led_is(led_volts(&p.def.color), LED_N, LED_RS);
                e.push(c.add(Elem::Diode { a: n("A"), k: n("K"), is, n: LED_N, rs: LED_RS }));
            }
            "button" => {
                c.add(Elem::Resistor { a: n("A1"), b: n("A2"), ohms: 0.01 });
                c.add(Elem::Resistor { a: n("B1"), b: n("B2"), ohms: 0.01 });
                let ohms = if p.mem.input[0] > 0.5 { 0.05 } else { OFF };
                e.push(c.add(Elem::Resistor { a: n("A1"), b: n("B1"), ohms }));
            }
            // Closed and opened in set_sources, as are the switches of the parts below.
            "switch" => {
                e.push(c.add(Elem::Resistor { a: n("1"), b: n("C"), ohms: OFF }));
                e.push(c.add(Elem::Resistor { a: n("C"), b: n("3"), ohms: OFF }));
            }
            "ldr" | "thermistor" => e.push(c.add(Elem::Resistor { a: n("1"), b: n("2"), ohms: 1e4 })),
            "keypad" => {
                for (row, col) in (0..16).map(|k| (k / 4 + 1, k % 4 + 1)) {
                    let (a, b) = (p.nodes[&format!("R{row}")], p.nodes[&format!("C{col}")]);
                    e.push(c.add(Elem::Resistor { a, b, ohms: OFF }));
                }
            }
            "joystick" => {
                for axis in ["VRX", "VRY"] {
                    e.push(c.add(Elem::Resistor { a: n("VCC"), b: n(axis), ohms: 5000.0 }));
                    e.push(c.add(Elem::Resistor { a: n(axis), b: n("GND"), ohms: 5000.0 }));
                }
                e.push(c.add(Elem::Resistor { a: n("SW"), b: n("GND"), ohms: OFF }));
            }
            "encoder" => {
                for line in ["CLK", "DT", "SW"] {
                    c.add(Elem::Resistor { a: n("VCC"), b: n(line), ohms: 10_000.0 });
                    e.push(c.add(Elem::Resistor { a: n(line), b: n("GND"), ohms: OFF }));
                }
            }
            "diode" => {
                e.push(c.add(Elem::Diode { a: n("A"), k: n("K"), is: 1e-9, n: 1.8, rs: 0.05 }));
            }
            "npn" if !broken => {
                // Lets current through once its base is at 0.6 V, and the base takes some itself.
                e.push(c.add(Elem::Nmos { d: n("C"), g: n("B"), s: n("E"), vth: 0.55, ron: 0.05 }));
                e.push(c.add(Elem::Diode { a: n("B"), k: n("E"), is: 1e-14, n: 1.0, rs: 1.0 }));
            }
            "mosfet" => {
                e.push(c.add(Elem::Nmos { d: n("D"), g: n("G"), s: n("S"), vth: 1.5, ron: 0.03 }));
                c.add(Elem::Diode { a: n("S"), k: n("D"), is: 1e-9, n: 1.5, rs: 0.05 });
            }
            "motor" => e.push(c.add(Elem::Source { p: n("+"), n: n("-"), volts: 0.0, ohms: 4.0 })),
            "rgbled" if !broken => {
                for (leg, color) in [("R", "red"), ("G", "blue"), ("B", "blue")] {
                    let is = led_is(led_volts(color), LED_N, LED_RS);
                    e.push(c.add(Elem::Diode { a: n(leg), k: n("K"), is, n: LED_N, rs: LED_RS }));
                }
                p.glow = vec![0.0; 3];
            }
            "seg7" if !broken => {
                c.add(Elem::Resistor { a: n("COM"), b: n("COM2"), ohms: 0.01 });
                let is = led_is(led_volts("red"), LED_N, LED_RS);
                for leg in ["A", "B", "C", "D", "E", "F", "G", "DP"] {
                    e.push(c.add(Elem::Diode { a: n(leg), k: n("COM"), is, n: LED_N, rs: LED_RS }));
                }
                p.glow = vec![0.0; 8];
            }
            "pot" => {
                e.push(c.add(Elem::Resistor { a: n("1"), b: n("W"), ohms: 1.0 }));
                e.push(c.add(Elem::Resistor { a: n("W"), b: n("3"), ohms: 1.0 }));
            }
            "buzzer" => e.push(c.add(Elem::Resistor { a: n("+"), b: n("-"), ohms: 1500.0 })),
            "lipo" | "batt9v" => {
                e.push(c.add(Elem::Source { p: n("+"), n: n("-"), volts: 0.0, ohms: OFF }))
            }
            "psu" => e.push(c.add(Elem::Supply { p: n("+"), n: n("-"), volts: 0.0, amps: 0.0, mode: Mode::Idle })),
            "usb" => e.push(c.add(Elem::Supply { p: n("VBUS"), n: n("GND"), volts: 0.0, amps: 0.0, mode: Mode::Idle })),
            "serial" => {
                for pin in ["5V", "3V3"] {
                    e.push(c.add(Elem::Supply { p: n(pin), n: n("GND"), volts: 0.0, amps: 0.0, mode: Mode::Idle }));
                }
                for pin in ["TXD", "DTR"] {
                    e.push(c.add(Elem::Source { p: n(pin), n: n("GND"), volts: 0.0, ohms: OFF }));
                }
                c.add(Elem::Resistor { a: n("RXD"), b: n("GND"), ohms: 1e6 });
            }
            "nema17" => {
                for (a, b) in [("A+", "A-"), ("B+", "B-")] {
                    c.add(Elem::Resistor { a: n(a), b: n(b), ohms: 1.7 });
                }
            }
            kind if regulator(kind, 5.0).is_some() => {
                let [vin, gin, out, gout] = regulator_pins(kind).map(n);
                if !broken {
                    e.push(c.add(Elem::Supply { p: out, n: gout, volts: 0.0, amps: 0.0, mode: Mode::Idle }));
                    e.push(c.add(Elem::Current { from: vin, to: gin, amps: 0.0 }));
                }
                if gin != gout {
                    c.add(Elem::Resistor { a: gin, b: gout, ohms: 0.005 });
                }
                if kind == "ap2112" {
                    c.add(Elem::Resistor { a: n("EN"), b: gin, ohms: 3e6 });
                }
            }
            kind if drive::is(kind) => drive::build(c, p),
            "servo" | "servo_big" => {
                e.push(c.add(Elem::Resistor { a: n("VCC"), b: n("GND"), ohms: 600.0 }));
                c.add(Elem::Resistor { a: n("SIG"), b: n("GND"), ohms: 100_000.0 });
            }
            kind if !broken && module(kind).is_some() => {
                let (vcc, gnd) = (n("VCC"), n("GND"));
                e.push(c.add(Elem::Resistor { a: vcc, b: gnd, ohms: module(kind).unwrap().ohms }));
                if p.mem.slot.is_some() {
                    for line in ["SCL", "SDA"] {
                        if let Some(&l) = p.nodes.get(line) {
                            c.add(Elem::Resistor { a: vcc, b: l, ohms: 4700.0 });
                        }
                    }
                }
                // What it puts on its output pins, set in set_sources.
                let mut out = |pin: &str, ohms: f64| {
                    let p = p.nodes.get(pin).copied().unwrap_or_else(|| c.node());
                    e.push(c.add(Elem::Source { p, n: gnd, volts: 0.0, ohms }));
                };
                match kind {
                    "gps" | "rtk" => out("TX", 300.0),
                    "hc05" => {
                        out("TXD", 300.0);
                        out("STATE", 300.0);
                        c.add(Elem::Resistor { a: n("EN"), b: gnd, ohms: 1e5 });
                    }
                    "tmp36" => out("OUT", 200.0),
                    "pir" | "slot" | "ireye" => out("OUT", 1000.0),
                    "touch" => out("SIG", 1000.0),
                    "hcsr04" => out("ECHO", 1000.0),
                    "soil" => out("AO", 1000.0),
                    "homebox" => {
                        out("BELL", 1000.0);
                        for pin in HOME {
                            c.add(Elem::Resistor { a: n(pin), b: gnd, ohms: 10_000.0 });
                        }
                    }
                    "switchbox" => {
                        for pin in SWITCHES {
                            c.add(Elem::Resistor { a: n(pin), b: gnd, ohms: 10_000.0 });
                        }
                        e.push(c.add(Elem::Resistor { a: vcc, b: gnd, ohms: OFF }));
                    }
                    "mq2" => {
                        out("AO", 1000.0);
                        out("DO", 1000.0);
                    }
                    "dht22" => {
                        if let Some(&d) = p.nodes.get("DATA") {
                            c.add(Elem::Resistor { a: vcc, b: d, ohms: 10_000.0 });
                        }
                    }
                    "ws2812" => e.push(c.add(Elem::Current { from: vcc, to: gnd, amps: 0.0 })),
                    "relay" => {
                        c.add(Elem::Resistor { a: n("IN"), b: gnd, ohms: 10_000.0 });
                        e.push(c.add(Elem::Resistor { a: vcc, b: gnd, ohms: OFF }));
                        e.push(c.add(Elem::Resistor { a: n("COM"), b: n("NC"), ohms: 0.05 }));
                        e.push(c.add(Elem::Resistor { a: n("COM"), b: n("NO"), ohms: OFF }));
                    }
                    "ds18b20" => drop(c.add(Elem::Resistor { a: vcc, b: n("DATA"), ohms: 4700.0 })),
                    "hc595" => {
                        // Left open these two do harm: the outputs stay off, or the bits get lost.
                        c.add(Elem::Resistor { a: vcc, b: n("OE"), ohms: 1e6 });
                        c.add(Elem::Resistor { a: n("CLR"), b: gnd, ohms: 1e6 });
                        for pin in SHIFT_PINS {
                            e.push(c.add(Elem::Source { p: n(pin), n: gnd, volts: 0.0, ohms: OFF }));
                        }
                    }
                    "tft" => {
                        c.add(Elem::Resistor { a: vcc, b: n("RES"), ohms: 10_000.0 });
                        e.push(c.add(Elem::Resistor { a: n("BL"), b: gnd, ohms: 120.0 }));
                    }
                    "sdcard" => drop(c.add(Elem::Resistor { a: vcc, b: n("CS"), ohms: 10_000.0 })),
                    "nrf24" => out("IRQ", 300.0),
                    "lora" => {
                        out("DIO0", 300.0);
                        c.add(Elem::Resistor { a: vcc, b: n("RST"), ohms: 1e5 });
                    }
                    "stepper" => {
                        for pin in ["IN1", "IN2", "IN3", "IN4"] {
                            c.add(Elem::Resistor { a: n(pin), b: gnd, ohms: 10_000.0 });
                        }
                    }
                    "a4988" => {
                        c.add(Elem::Resistor { a: gnd, b: n("GND2"), ohms: 0.01 });
                        c.add(Elem::Resistor { a: vcc, b: n("SLEEP"), ohms: 1e5 });
                        for pin in ["ENABLE", "MS1", "MS2", "MS3"] {
                            c.add(Elem::Resistor { a: n(pin), b: gnd, ohms: 1e5 });
                        }
                        c.add(Elem::Resistor { a: n("RESET"), b: gnd, ohms: 1e6 });
                        e.push(c.add(Elem::Resistor { a: n("VMOT"), b: gnd, ohms: OFF }));
                    }
                    "ina219" => e.push(c.add(Elem::Resistor { a: n("VIN+"), b: n("VIN-"), ohms: 0.1 })),
                    "ads1115" => {
                        for pin in ["A0", "A1", "A2", "A3"] {
                            c.add(Elem::Resistor { a: n(pin), b: gnd, ohms: 1e7 });
                        }
                    }
                    _ => {}
                }
            }
            _ => {}
        }
    }

    /// Puts shift registers that feed one another in order, and stepper motors on their drivers.
    fn link_parts(&mut self) {
        for i in 0..self.parts.len() {
            let p = &self.parts[i];
            if p.def.kind == "nema17" {
                let of = |d: &Part| Some((d.def.id, motor_way(d, p)?));
                let driver = self.parts.iter().filter(|d| d.def.kind == "a4988").find_map(of);
                self.parts[i].mem.driver = driver;
            } else if let (Some(l), true) = (&p.mem.logic, p.def.kind == "hc595") {
                let before = |o: &&Part| {
                    o.def.kind == "hc595" && o.def.id != p.def.id && o.nodes["NEXT"] == p.nodes["SER"] && o.nodes["SRCLK"] == p.nodes["SRCLK"]
                };
                let feed = self.parts.iter().find(before).and_then(|o| o.mem.logic.clone());
                if let LogicChip::Shift(s) = &mut l.lock().unwrap().chip {
                    (s.feed, s.clocks) = (feed, 0);
                }
            }
        }
    }

    /// The shift registers that follow this one, itself first.
    fn chain(&self, first: &Part) -> Vec<LogicSlot> {
        let mut out: Vec<LogicSlot> = first.mem.logic.iter().cloned().collect();
        let fed_by = |o: &Part, by: &LogicSlot| {
            o.mem.logic.as_ref().is_some_and(|l| match &l.lock().unwrap().chip {
                LogicChip::Shift(Shift { feed: Some(f), .. }) => Arc::ptr_eq(f, by),
                _ => false,
            })
        };
        while let Some(next) = out.last().and_then(|l| self.parts.iter().find(|o| fed_by(o, l)))
            && let Some(l) = &next.mem.logic
            && out.len() < 64
        {
            out.push(l.clone());
        }
        out
    }

    /// Tells each chip which I2C and serial devices its pins lead to.
    fn link_buses(&mut self) {
        self.link_parts();
        let mut logic = Vec::new();
        let mut spi: Vec<(SpiSlot, [Option<Node>; 5])> = Vec::new();
        let mut warm: BTreeMap<Node, Vec<Thermometer>> = BTreeMap::new();
        for p in self.parts.iter().filter(|p| !p.mem.broken) {
            let n = |name: &str| p.nodes.get(name).copied();
            // Wired to ground, a select line keeps its device listening for ever.
            let select = n(if p.def.kind == "nrf24" { "CSN" } else { "CS" }).filter(|c| Some(*c) != n("GND"));
            match p.def.kind.as_str() {
                "ds18b20" => warm.entry(p.nodes["DATA"]).or_default().extend(p.mem.warm.clone()),
                "tft" => spi.extend(p.mem.spi.clone().map(|s| (s, [select, n("SCK"), n("SDA"), None, n("DC")]))),
                "sdcard" | "nrf24" | "lora" | "flow" => spi.extend(p.mem.spi.clone().map(|s| (s, [select, n("SCK"), n("MOSI"), n("MISO"), None]))),
                "hc595" => {
                    let first = |s: &Logic| matches!(&s.chip, LogicChip::Shift(Shift { feed: None, .. }));
                    if p.mem.logic.as_ref().is_some_and(|l| first(&l.lock().unwrap())) {
                        let mut bus = SpiPart { dev: Box::new(ShiftBus(self.chain(p))), alive: true };
                        bus.dev.power_on();
                        spi.push((Arc::new(Mutex::new(bus)), [None, n("SRCLK"), n("SER"), None, None]));
                    }
                }
                _ => {}
            }
            if let Some(l) = &p.mem.logic {
                let nodes: Vec<Node> = lines(&p.def.kind).iter().map(|l| p.nodes[*l]).collect();
                logic.push((l.clone(), nodes));
            }
        }
        let mut i2c = Vec::new();
        let mut uarts = Vec::new();
        let mut pulses = Vec::new();
        for (node, sensors) in warm {
            let bus = Arc::new(Mutex::new(PulsePart { dev: Box::new(OneWire::new(sensors)), alive: true }));
            pulses.push((bus, node, Some(Some(node))));
        }
        for p in &self.parts {
            if p.mem.broken {
                continue;
            }
            let wires = match p.def.kind.as_str() {
                "hcsr04" => ("TRIG", Some("ECHO")),
                "dht22" => ("DATA", Some("DATA")),
                _ => ("DIN", None),
            };
            if let (Some(s), Some(&listen)) = (&p.mem.pulse, p.nodes.get(wires.0)) {
                pulses.push((s.clone(), listen, wires.1.map(|w| p.nodes.get(w).copied())));
            }
            if let Some(s) = &p.mem.slot
                && let (Some(&scl), Some(&sda)) = (p.nodes.get("SCL"), p.nodes.get("SDA"))
            {
                i2c.push((s.clone(), scl, sda));
            }
            if p.mem.gps.is_some() && p.nodes.contains_key("TX") {
                uarts.push((p.def.id, p.nodes["TX"], p.nodes.get("RX").copied(), 9600));
            }
            if p.mem.rtk.is_some() {
                uarts.push((p.def.id, p.nodes["TX"], p.nodes.get("RX").copied(), 115_200));
            }
            if p.def.kind == "rc_ibus" {
                uarts.push((p.def.id, p.nodes["IBUS"], None, 115_200));
            }
            if let Some(b) = &p.mem.bt {
                uarts.push((p.def.id, p.nodes["TXD"], Some(p.nodes["RXD"]), b.baud()));
            }
        }
        // A serial line may go through a resistor, like the two that make 3.3 V out of 5.
        let through: Vec<(Node, Node, f64)> = self.parts.iter()
            .filter(|p| p.def.kind == "resistor" && p.def.value <= 22_000.0 && !p.mem.broken)
            .filter_map(|p| Some((*p.nodes.get("1")?, *p.nodes.get("2")?, p.def.value)))
            .flat_map(|(a, b, ohms)| [(a, b, ohms), (b, a, ohms)])
            .collect();
        for p in &mut self.parts {
            let at = |node: Node| p.pins.iter().find(|x| x.node == node).map(|x| x.gpio);
            let links = i2c
                .iter()
                .filter_map(|(s, scl, sda)| {
                    let addr = s.lock().unwrap().dev.addr();
                    Some(I2cLink { addr, scl: at(*scl)?, sda: at(*sda)?, slot: s.clone() })
                })
                .collect();
            let cb = chip_board(&p.def.kind);
            let led = cb.as_ref().map(|b| b.led_gpio);
            let rgb = cb.as_ref().and_then(|b| b.rgb_gpio);
            let mut quick: Vec<PulseLink> = pulses
                .iter()
                .filter_map(|(s, listen, answer)| {
                    let answer = match answer {
                        None => None,
                        Some(node) => Some(at((*node)?)?),
                    };
                    Some(PulseLink { listen: at(*listen)?, answer, slot: s.clone() })
                })
                .collect();
            if let (Some(listen), Some(s)) = (rgb, &p.mem.pulse) {
                quick.push(PulseLink { listen, answer: None, slot: s.clone() });
            }
            let free = p.pins.iter().filter(|x| x.alone && Some(x.gpio) != led).fold(0, |m, x| m | 1u64 << x.gpio);
            let mut serial: Vec<(u32, UartLink)> = uarts.iter().filter_map(|&(id, tx, rx, baud)| {
                let from_chip = rx.and_then(|n| {
                    at(n).or_else(|| {
                        let there = || through.iter().filter(|r| r.0 == n);
                        let (pin, ohms) = there().find_map(|r| Some((at(r.1)?, r.2)))?;
                        // What a resistor to ground leaves of it has to count as high.
                        let gnd = p.nodes.get("GND");
                        let down: f64 = there().filter(|r| Some(&r.1) == gnd).map(|r| 1.0 / r.2).sum();
                        let volts = if is_avr(&p.def.kind) { 5.0 } else { 3.3 };
                        (volts / (1.0 + ohms * down) >= 2.0).then_some(pin)
                    })
                });
                Some((id, UartLink { to_chip: at(tx)?, from_chip, baud, free }))
            }).collect();
            // Of two that talk on one wire, the first is heard.
            let talks: Vec<u8> = serial.iter().map(|u| u.1.to_chip).collect();
            let mut i = 0..;
            serial.retain(|u| talks.iter().position(|t| *t == u.1.to_chip) == i.next());
            p.mem.serial = serial.iter().map(|u| u.0).collect();
            let mut pins: Vec<u8> = p.pins.iter().map(|x| x.gpio).collect();
            pins.extend(led.filter(|l| *l != NO_LED).into_iter().chain(rgb));
            pins.sort();
            pins.dedup();
            if let Some(chip) = &mut p.mem.chip {
                chip.wire_pulses(quick);
                let buses = spi.iter().filter_map(|(s, [select, clock, out, back, data])| {
                    let pin = |n: &Option<Node>| n.and_then(at);
                    Some(SpiLink {
                        select: match select {
                            Some(n) => Some(at(*n)?),
                            None => None,
                        },
                        clock: pin(clock)?,
                        to_device: Some(pin(out)?),
                        to_chip: pin(back),
                        data: pin(data),
                        slot: s.clone(),
                    })
                });
                let counts = logic.iter().filter_map(|(s, nodes)| {
                    let pins: Vec<(u8, usize)> = nodes.iter().enumerate().filter_map(|(i, n)| Some((at(*n)?, i))).collect();
                    (!pins.is_empty()).then(|| LogicLink { pins, slot: s.clone() })
                });
                chip.wire_spi(buses.collect(), counts.collect());
                chip.wire(&pins, links, serial.into_iter().map(|u| u.1).collect());
            }
        }
    }

    pub fn take_events(&mut self) -> Vec<Event> {
        std::mem::take(&mut self.events)
    }

    /// Anything that could push current?
    fn energised(&self) -> bool {
        self.parts.iter().any(|p| match p.def.kind.as_str() {
            "lipo" | "batt9v" => p.mem.input[0] > 0.5 && p.mem.charge > 0.0,
            "psu" => p.mem.input[0] > 0.5 && p.mem.input[1] > 0.0,
            kind if drive::is_battery(kind) => p.mem.input[0] > 0.5 && p.mem.charge > 0.0,
            _ => p.mem.usb,
        })
    }

    /// Takes parts out to move them to another circuit. A new layout has to follow.
    pub fn hand_out(&mut self, ids: &[u32]) -> Luggage {
        let (go, stay) = self.parts.drain(..).partition(|p| ids.contains(&p.def.id));
        self.parts = stay;
        let go: Vec<Part> = go;
        Luggage(go.into_iter().map(|p| (p.def.id, p.mem)).collect())
    }

    /// Parts from another circuit. They carry on when the next layout places them.
    pub fn take_in(&mut self, l: Luggage) {
        self.arrived.extend(l.0);
    }

    /// Advances one millisecond.
    pub fn step(&mut self, env: &Env) {
        self.step_all(std::slice::from_ref(env));
    }

    /// Advances one millisecond, with the surroundings of each of the joined boards.
    pub fn step_all(&mut self, envs: &[Env]) {
        self.time += STEP;
        self.envs.clear();
        self.envs.extend_from_slice(envs);
        if !self.energised() {
            self.dark(envs);
            self.record(false);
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
        if std::mem::take(&mut self.jumped) {
            cuts.insert(1, 1e-4);
        }
        for p in &mut self.parts {
            p.mem.bare.lowest = f64::MAX;
            p.amps = 0.0;
            p.led_amps = 0.0;
            p.glow.fill(0.0);
            for x in &mut p.pins {
                (x.volts, x.amps) = (0.0, 0.0);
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
                for (g, &e) in p.glow.iter_mut().zip(&p.elems) {
                    *g += share * self.circuit.current(e).max(0.0);
                }
                let gnd = p.nodes.get("GND").map_or(0.0, |&n| self.circuit.v(n));
                for x in &mut p.pins {
                    x.volts += share * (self.circuit.v(x.node) - gnd);
                    x.amps += share * self.circuit.current(x.src).abs();
                }
                if let Some(b) = chip_board(&p.def.kind).and_then(|cb| cb.bare) {
                    p.mem.bare.lowest = p.mem.bare.lowest.min(self.circuit.v(p.nodes[b.reset]) - gnd);
                }
                let main = if p.pins.is_empty() { p.elems.first() } else { None };
                if let Some(&e) = main {
                    p.amps += share * self.circuit.current(e);
                } else if let Some(&e) = p.elems.get(5) {
                    p.led_amps += share * self.circuit.current(e).max(0.0);
                }
            }
        }
        self.after_solve(envs);
        for p in &mut self.parts {
            let mut now = if p.past.len() < EYE { Vec::new() } else { p.past.pop_front().unwrap() };
            now.clear();
            if p.glow.is_empty() {
                now.push(if p.def.kind == "led" { p.amps } else { p.led_amps });
            } else {
                now.extend_from_slice(&p.glow);
            }
            p.past.push_back(now);
        }
        self.upload_on();
        for p in &mut self.parts {
            if let Some(chip) = &mut p.mem.chip
                && p.mem.alive
            {
                chip.trace(self.scope.is_some());
                chip.run(STEP_NS);
            }
        }
        self.record(true);
    }

    /// Puts the oscilloscope's probes on the board, or takes them away.
    pub fn set_scope(&mut self, set: Option<Settings>) {
        match (set, &mut self.scope) {
            (Some(s), Some(old)) => old.change(s),
            (Some(s), none) => *none = Some(Scope::new(s)),
            (None, _) => self.scope = None,
        }
    }

    pub fn picture(&mut self) -> Option<&Picture> {
        self.scope.as_mut().map(|s| s.picture())
    }

    /// Shows the oscilloscope the millisecond the chips just ran: a copy of the circuit is solved
    /// at each moment one of their pins really changed.
    fn record(&mut self, live: bool) {
        /// Long enough to settle a circuit, too short to charge a capacitor.
        const BLINK: f64 = 1e-7;
        /// With more edges than this the capacitors are taken to stand still.
        const FEW: usize = 16;
        struct Pad {
            key: (u32, u8),
            src: ElemId,
            high: f64,
            ohms: f64,
            free: (f64, f64),
            own: Option<bool>,
            device: Option<bool>,
            after: Option<bool>,
        }
        let Some(mut scope) = self.scope.take() else { return };
        if scope.set.hold {
            self.scope = Some(scope);
            return;
        }
        let t0 = self.time;
        if !live {
            scope.push(t0, [0.0; 2]);
            scope.push(t0 + STEP, [0.0; 2]);
            scope.trim();
            self.scope = Some(scope);
            return;
        }
        let mut c = self.circuit.clone();
        let mut pads: Vec<Pad> = Vec::new();
        let mut cuts: Vec<(u64, usize, bool, Option<bool>)> = Vec::new();
        for p in &mut self.parts {
            let (Some(cb), true) = (chip_board(&p.def.kind), p.mem.alive) else { continue };
            let Some(chip) = &mut p.mem.chip else { continue };
            let vio = (c.v(p.nodes[cb.supply_pin]) - c.v(p.nodes["GND"])).max(0.0);
            let edges = chip.edges();
            for x in &p.pins {
                let key = (p.def.id, x.gpio);
                let after = chip.pad(x.gpio);
                let first = edges.iter().find(|e| e.gpio == x.gpio && e.own);
                let (own, device) = scope.pads.get(&key).copied().unwrap_or((first.map_or(after, |e| e.level.map(|l| !l)), None));
                let n = pads.len();
                cuts.extend(edges.iter().filter(|e| e.gpio == x.gpio).map(|e| (e.at, n, e.own, e.level)));
                let free = match chip.pin(x.gpio).mode {
                    PinMode::PullUp => (vio, cb.pull_ohms),
                    PinMode::PullDown => (0.0, cb.pull_ohms),
                    _ => (0.0, OFF),
                };
                pads.push(Pad { key, src: x.src, high: vio, ohms: cb.pin_ohms, free, own, device, after });
            }
        }
        cuts.sort_by_key(|e| e.0);
        let ground = scope.set.ground.and_then(|h| self.strips.get(&strip(h)).copied()).or_else(|| {
            let of = |pin: &'static str| self.parts.iter().find_map(move |p| p.nodes.get(pin).copied());
            self.parts.iter().find(|p| p.mem.chip.is_some()).map(|p| p.nodes["GND"]).or_else(|| of("-"))
        });
        let ends = scope.set.probes.map(|h| h.and_then(|h| self.strips.get(&strip(h)).copied()));
        let read = |c: &Circuit| ends.map(|n| n.map_or(0.0, |n| c.v(n) - ground.map_or(0.0, |g| c.v(g))));
        let pull = |c: &mut Circuit, p: &Pad| {
            let (v, r) = match (p.device, p.own) {
                (Some(l), _) => (if l { p.high } else { 0.0 }, 1.0),
                (None, Some(l)) => (if l { p.high } else { 0.0 }, p.ohms),
                _ => p.free,
            };
            c.set_source(p.src, v, r);
        };
        for p in &pads {
            pull(&mut c, p);
        }
        c.solve(BLINK);
        scope.push(t0, read(&c));
        let many = cuts.len() > FEW;
        let mut known: HashMap<Vec<u8>, [f64; 2]> = HashMap::new();
        let mut moving: Vec<usize> = cuts.iter().map(|e| e.1).collect();
        moving.sort_unstable();
        moving.dedup();
        let mut now = read(&c);
        let (mut t, mut i) = (0u64, 0);
        loop {
            let next = cuts.get(i).map_or(STEP_NS, |e| e.0.min(STEP_NS));
            if next > t {
                let (from, long) = (t0 + t as f64 * 1e-9, (next - t) as f64 * 1e-9);
                if c.has_cap() && !many {
                    for (a, b) in [(0.0, 0.06), (0.06, 0.25), (0.25, 1.0)] {
                        c.solve(long * (b - a));
                        now = read(&c);
                        scope.push(from + long * b, now);
                    }
                } else {
                    scope.push(from + long, now);
                }
                t = next;
            }
            if i >= cuts.len() {
                break;
            }
            while i < cuts.len() && cuts[i].0.min(STEP_NS) <= t {
                let (_, n, own, level) = cuts[i];
                if own { pads[n].own = level } else { pads[n].device = level }
                i += 1;
            }
            let solve = |c: &mut Circuit| {
                moving.iter().for_each(|&n| pull(c, &pads[n]));
                c.solve(BLINK);
                read(c)
            };
            now = if many {
                let state = |o: Option<bool>| o.map_or(2, |l| l as u8);
                let key = moving.iter().map(|&n| state(pads[n].own) * 3 + state(pads[n].device)).collect();
                *known.entry(key).or_insert_with(|| solve(&mut c))
            } else {
                solve(&mut c)
            };
            scope.push(t0 + t as f64 * 1e-9, now);
        }
        scope.pads = pads.iter().map(|p| (p.key, (p.after, p.device))).collect();
        scope.trim();
        self.scope = Some(scope);
    }

    /// Nothing is powered: chips off, everything still.
    fn dark(&mut self, envs: &[Env]) {
        self.drive_dark();
        for p in &mut self.parts {
            let env = &p.env(envs);
            p.amps = 0.0;
            p.led_amps = 0.0;
            p.glow.fill(0.0);
            p.past.clear();
            if p.def.kind == "motor" {
                p.mem.angle *= 0.995;
            }
            if matches!(p.def.kind.as_str(), "relay" | "switchbox" | "homebox") {
                p.mem.angle = 0.0; // nothing holds them any more
            }
            if let Some(s) = &p.mem.pulse {
                let mut s = s.lock().unwrap();
                s.alive = false;
                s.dev.step(env, STEP);
            }
            if p.mem.alive {
                p.mem.alive = false;
                if let Some(chip) = &mut p.mem.chip {
                    chip.set_power(false);
                }
            }
            if chip_board(&p.def.kind).is_some_and(|cb| cb.bare.is_some()) {
                (p.mem.bare.up, p.mem.bare.radio, p.mem.steady) = (false, false, 0.0);
                p.mem.trouble = if p.mem.broken { "broken" } else { "no_power" };
            }
            if let Some(s) = &p.mem.slot {
                let mut s = s.lock().unwrap();
                s.alive = false;
                s.dev.step(env, STEP);
            }
            if let Some(s) = &p.mem.spi {
                let mut s = s.lock().unwrap();
                s.alive = false;
                s.dev.step(false, STEP);
            }
            if let Some(b) = &mut p.mem.bt {
                b.power(false, false);
            }
            if let Some(s) = &p.mem.logic {
                s.lock().unwrap().alive = false;
            }
            if let Some(s) = &p.mem.warm {
                s.lock().unwrap().alive = false;
            }
            p.mem.regulator_on = false;
        }
    }

    fn set_sources(&mut self) {
        for i in 0..self.parts.len() {
            let c = &mut self.circuit;
            let p = &mut self.parts[i];
            let env = p.env(&self.envs);
            if let Some(cb) = chip_board(&p.def.kind) {
                let gnd = c.v(p.nodes["GND"]);
                let (vin, vcc) = if std::mem::take(&mut p.mem.rebuilt) {
                    (p.mem.volts[0], p.mem.volts[1])
                } else {
                    (c.v(p.nodes[cb.regulator_from]) - gnd, c.v(p.nodes[cb.supply_pin]) - gnd)
                };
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
                let load = if p.mem.bare.radio { cb.load_ohms * 0.6 } else { cb.load_ohms };
                c.set_ohms(p.elems[3], if p.mem.alive || p.mem.bare.up { load } else { 1e4 });
                if is_avr(&p.def.kind) {
                    if vcc > 3.6 && grounded {
                        c.set_source(p.elems[4], 3.3, 2.0);
                    } else {
                        c.set_source(p.elems[4], 0.0, OFF);
                    }
                }
                let Some(chip) = &p.mem.chip else { continue };
                let boot = cb.bare.as_ref().and_then(|b| gpio(&p.def.kind, b.boot?));
                for x in &p.pins {
                    if !p.mem.alive || p.mem.bare.half && x.gpio >= 14 {
                        // Before it starts, a chip holds its boot pin up by itself.
                        let up = boot == Some(x.gpio) && vcc > 1.0;
                        c.set_source(x.src, if up { vcc } else { 0.0 }, if up { cb.pull_ohms } else { OFF });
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
            if let (Some(r), false) = (regulator(&p.def.kind, p.mem.input[0]), p.mem.broken) {
                let [vin, gin, ..] = regulator_pins(&p.def.kind).map(|n| p.nodes[n]);
                let v = c.v(vin) - c.v(gin);
                let volts = r.volts.min(v - r.dropout);
                let enabled = p.nodes.get("EN").is_none_or(|&n| c.v(n) - c.v(gin) > 1.5);
                let on = volts > 0.5 && !p.mem.warned && enabled;
                let gives = c.current(p.elems[0]).clamp(0.0, r.amps); // before the new volts
                c.set_supply(p.elems[0], if on { volts } else { 0.0 }, if on { r.amps } else { 0.0 });
                let takes = if r.linear { gives } else { gives * r.volts / (0.88 * v.max(1.0)) };
                let last = c.current(p.elems[1]);
                c.set_amps(p.elems[1], if v > 1.0 { (last + takes + 0.005) / 2.0 } else { 0.0 });
                continue;
            }
            let closed = |on: bool| if on { 0.05 } else { OFF };
            let vcc = match (p.nodes.get("VCC"), p.nodes.get("GND")) {
                (Some(&a), Some(&b)) => (c.v(a) - c.v(b)).max(0.0),
                _ => 0.0,
            };
            match p.def.kind.as_str() {
                kind if drive::is(kind) => drive::feed(c, p),
                // The harder it has to push, the more it takes: 2.2 A when it is held at 2.4 newton metres.
                "servo_big" => {
                    c.set_ohms(p.elems[0], 5.0 / (0.01 + 2.2 * p.mem.drive.strain().min(1.0)));
                }
                "button" => c.set_ohms(p.elems[0], closed(p.mem.input[0] > 0.5 || p.wear.is("stuck"))),
                "switch" => {
                    c.set_ohms(p.elems[0], closed(p.mem.input[0] < 0.5));
                    c.set_ohms(p.elems[1], closed(p.mem.input[0] > 0.5));
                }
                "ldr" => c.set_ohms(p.elems[0], ldr_ohms(env.light)),
                "thermistor" => c.set_ohms(p.elems[0], thermistor_ohms(env.temperature)),
                "keypad" => {
                    for k in 0..16 {
                        c.set_ohms(p.elems[k], closed(p.mem.input[0] as usize == k + 1));
                    }
                }
                "joystick" => {
                    for axis in 0..2 {
                        let at = (0.5 + p.mem.input[axis].clamp(-1.0, 1.0) * 0.5) * 10_000.0;
                        c.set_ohms(p.elems[axis * 2], (10_000.0 - at).max(20.0));
                        c.set_ohms(p.elems[axis * 2 + 1], at.max(20.0));
                    }
                    c.set_ohms(p.elems[4], closed(p.mem.input[2] > 0.5));
                }
                "encoder" => {
                    // Four steps a click, 3 ms each, as quick fingers turn it.
                    let want = p.mem.input[0].round() * 4.0;
                    p.mem.heat += STEP;
                    if p.mem.heat >= 0.003 && p.mem.angle != want {
                        p.mem.heat = 0.0;
                        p.mem.angle += (want - p.mem.angle).signum();
                    }
                    let at = (p.mem.angle as i64).rem_euclid(4);
                    c.set_ohms(p.elems[0], closed(matches!(at, 1 | 2)));
                    c.set_ohms(p.elems[1], closed(matches!(at, 2 | 3)));
                    c.set_ohms(p.elems[2], closed(p.mem.input[1] > 0.5));
                }
                "motor" => {
                    // Spinning, it makes a voltage of its own: 25 mV for each turn a second.
                    let rps = p.mem.angle;
                    p.mem.angle += (-p.amps * 1000.0 - 0.0214 * rps * rps.abs() - rps * 0.2) * STEP;
                    // Worn brushes conduct badly and dry bearings hold it back.
                    p.mem.angle -= rps * 0.2 * (1.0 / p.wear.left() - 1.0) * STEP;
                    if p.wear.is("stuck") {
                        p.mem.angle = 0.0;
                    }
                    c.set_source(p.elems[0], p.mem.angle * 0.025, 4.0 / p.wear.left().powi(2));
                }
                _ if p.mem.broken => {}
                "tmp36" => {
                    c.set_source(p.elems[1], if p.mem.alive { 0.5 + env.temperature * 0.01 } else { 0.0 }, 200.0)
                }
                "pir" => {
                    p.mem.heat = if env.motion && p.mem.alive { 2.5 } else { (p.mem.heat - STEP).max(0.0) };
                    c.set_source(p.elems[1], if p.mem.heat > 0.0 && p.mem.alive { 3.0 } else { 0.0 }, 1000.0)
                }
                // It has a small regulator of its own: 2.5 V in dry air, 1 V in water, whatever feeds it.
                "soil" => {
                    let wet = p.mem.input[0].clamp(0.0, 1.0);
                    c.set_source(p.elems[1], if p.mem.alive { vcc.min(3.3) * (0.75 - 0.45 * wet) } else { 0.0 }, 1000.0)
                }
                "homebox" => {
                    let rings = p.mem.input[0] > 0.5 && p.mem.alive;
                    c.set_source(p.elems[1], if rings { vcc.min(3.3) } else { 0.0 }, 1000.0)
                }
                "switchbox" => {
                    let on = (p.mem.angle as u32).count_ones() as f64;
                    c.set_ohms(p.elems[1], if on > 0.0 { 330.0 / on } else { OFF });
                }
                // An infrared eye pulls OUT down while something is close in front of it. The garage says so.
                "ireye" => {
                    let high = p.mem.input[0] < 0.5 && p.mem.alive;
                    c.set_source(p.elems[1], if high { vcc } else { 0.0 }, 1000.0)
                }
                // HIGH while something is between its two arms. On a frame the marbles say so, see drive.rs.
                "slot" => {
                    let cut = (p.mem.input[0] > 0.5 || p.mem.cut > 0) && p.mem.alive;
                    p.mem.cut = p.mem.cut.saturating_sub(1);
                    c.set_source(p.elems[1], if cut { vcc } else { 0.0 }, 1000.0)
                }
                "touch" => {
                    let on = p.mem.input[0] > 0.5 && p.mem.alive;
                    c.set_source(p.elems[1], if on { vcc } else { 0.0 }, 1000.0)
                }
                "mq2" => {
                    // The hot pellet follows the air with a delay of a second or two.
                    let want = if p.mem.alive {
                        0.12 + 0.75 * (1.0 - (-(env.smoke.max(0.0) / 900.0).powf(0.6)).exp())
                    } else {
                        0.0
                    };
                    p.mem.angle += (want - p.mem.angle) * STEP / 1.5;
                    c.set_source(p.elems[1], vcc * p.mem.angle, 1000.0);
                    c.set_source(p.elems[2], if p.mem.angle < 0.3 { vcc } else { 0.0 }, 1000.0);
                }
                "ws2812" => {
                    let s = p.mem.pulse.as_ref().unwrap().lock().unwrap();
                    let sum: f64 = if s.alive {
                        s.dev.pixels().unwrap_or_default().iter().map(|&v| v as f64).sum()
                    } else {
                        0.0
                    };
                    c.set_amps(p.elems[1], sum / 255.0 * 0.012);
                }
                "hc595" => {
                    let off = c.v(p.nodes["OE"]) - c.v(p.nodes["GND"]) > vcc / 2.0 || !p.mem.alive;
                    if let LogicChip::Shift(s) = &p.mem.logic.as_ref().unwrap().lock().unwrap().chip {
                        for (i, &e) in p.elems[1..].iter().enumerate() {
                            let high = if i < 8 { s.out >> i & 1 == 1 } else { s.bits & 0x80 != 0 };
                            let ohms = if i < 8 && off { OFF } else { 45.0 };
                            c.set_source(e, if high { vcc } else { 0.0 }, ohms);
                        }
                    }
                }
                "gps" | "rtk" => c.set_source(p.elems[1], if p.mem.alive { vcc.min(3.3) } else { 0.0 }, 300.0),
                "hc05" => {
                    let volts = if p.mem.alive { vcc.min(3.3) } else { 0.0 };
                    let linked = p.mem.bt.as_ref().is_some_and(|b| b.connected());
                    c.set_source(p.elems[1], volts, 300.0);
                    c.set_source(p.elems[2], if linked { volts } else { 0.0 }, 300.0);
                }
                "nrf24" | "lora" => {
                    let high = p.mem.alive && radio::ether().output(p.def.id);
                    c.set_source(p.elems[1], if high { vcc.min(3.3) } else { 0.0 }, 300.0)
                }
                "stepper" => {
                    // Each coil that is on takes some 80 mA.
                    let on = p.mem.input[2];
                    c.set_ohms(p.elems[0], if on > 0.0 { 62.0 / on } else { 5000.0 });
                }
                "a4988" => {
                    // Keeps the motor's current the same whatever the supply, so that a higher
                    // voltage takes less of it.
                    let v = c.v(p.nodes["VMOT"]) - c.v(p.nodes["GND"]);
                    let ohms = if p.mem.angle > 0.5 { (v * v / 3.0).max(4.0) } else { OFF };
                    c.set_ohms(p.elems[1], ohms);
                }
                "relay" => {
                    let on = p.mem.angle > 0.5;
                    c.set_ohms(p.elems[1], if on { 70.0 } else { OFF });
                    c.set_ohms(p.elems[2], closed(!on));
                    c.set_ohms(p.elems[3], closed(on));
                }
                "pot" => {
                    let at = p.mem.input[0].clamp(0.0, 1.0);
                    c.set_ohms(p.elems[0], (p.def.value * at).max(20.0));
                    c.set_ohms(p.elems[1], (p.def.value * (1.0 - at)).max(20.0));
                }
                "lipo" | "batt9v" => {
                    let on = p.mem.input[0] > 0.5 && p.mem.charge > 0.0;
                    let (v, r) = if p.def.kind == "lipo" {
                        (lipo_volts(p.mem.charge), 0.08 + 4.0 * (1.0 - p.wear.left()))
                    } else {
                        (6.0 + 3.2 * p.mem.charge, 1.7 + 60.0 * (1.0 - p.wear.left()))
                    };
                    if on { c.set_source(p.elems[0], v, r) } else { c.set_source(p.elems[0], 0.0, OFF) }
                }
                "psu" => {
                    let [on, volts, amps] = p.mem.input;
                    let on = on > 0.5 && volts > 0.0;
                    // The bench supply gives 3 A at most, and one out of an old PC what its value says.
                    let most = p.def.value.max(3.0);
                    c.set_supply(p.elems[0], if on { volts.min(30.0) } else { 0.0 }, if on { amps.clamp(0.001, most) } else { 0.0 });
                }
                // A computer's port gives 5 V, and shuts nothing off: it just gives no more than this.
                "usb" => c.set_supply(p.elems[0], if p.mem.usb { 5.0 } else { 0.0 }, if p.mem.usb { 0.9 } else { 0.0 }),
                "serial" => {
                    // The 3.3 V are made by its own small chip, which has little to give away.
                    for (e, volts, amps) in [(0, 5.0, 0.9), (1, 3.3, 0.1)] {
                        c.set_supply(p.elems[e], if p.mem.usb { volts } else { 0.0 }, if p.mem.usb { amps } else { 0.0 });
                    }
                    let low = p.mem.dtr > 0.0;
                    p.mem.dtr -= STEP;
                    let ohms = if p.mem.usb { 100.0 } else { OFF };
                    c.set_source(p.elems[2], if p.mem.usb { 3.3 } else { 0.0 }, ohms);
                    c.set_source(p.elems[3], if p.mem.usb && !low { 3.3 } else { 0.0 }, ohms);
                    self.jumped |= low != p.mem.dtr_was;
                    p.mem.dtr_was = low;
                }
                _ => {}
            }
        }
    }

    /// Hands the solved voltages to chips and parts, and works out what gets hot.
    fn after_solve(&mut self, envs: &[Env]) {
        let mut events = Vec::new();
        let mut signals: HashMap<Node, Pin> = HashMap::new();
        let mut pads: HashMap<Node, bool> = HashMap::new();
        let drivers: HashMap<u32, (f64, f64)> = self.parts.iter().filter_map(|p| match &p.mem.logic.as_ref()?.lock().unwrap().chip {
            LogicChip::Step(d) if p.mem.angle > 0.5 => Some((p.def.id, (d.at, self.circuit.v(p.nodes["VMOT"]) - self.circuit.v(p.nodes["GND"])))),
            _ => None,
        }).collect();
        for p in &self.parts {
            if let Some(chip) = &p.mem.chip
                && p.mem.alive
            {
                for x in &p.pins {
                    let pin = chip.pin(x.gpio);
                    if pin.mode == PinMode::Output {
                        signals.insert(x.node, pin);
                    }
                    if let Some(level) = chip.pad(x.gpio) {
                        pads.insert(x.node, level);
                    }
                }
            }
        }
        let mut uart_bytes = self.drive_on(&mut signals, &mut events);
        let (mut from_chips, mut relink) = (BTreeMap::new(), false);
        for p in &mut self.parts {
            if let Some(chip) = &mut p.mem.chip {
                from_chips.extend(p.mem.serial.iter().enumerate().map(|(i, id)| (*id, chip.uart_take(i))));
            }
        }
        let mut rewire = false;
        for p in &mut self.parts {
            let env = &p.env(envs);
            let c = &self.circuit;
            let id = p.def.id;
            let across = |a: &str, b: &str| c.v(p.nodes[a]) - c.v(p.nodes[b]);
            if let Some(cb) = chip_board(&p.def.kind) {
                let vcc = across(cb.supply_pin, "GND");
                let vin = across(cb.regulator_from, "GND");
                p.mem.volts = [vin, vcc];
                let grounded = p.mem.usb || p.mem.grounded;
                let backwards = vcc < -0.8 || vin < -0.8;
                if !p.mem.broken && grounded && (vcc > cb.supply_max || vin > cb.input_max || backwards) {
                    p.mem.broken = true;
                    events.push(Event { part: id, what: if backwards { "chip_reversed" } else { "chip_burnt" } });
                }
                let good = grounded
                    && !p.mem.broken
                    && vcc > if p.mem.alive { cb.power_off } else { cb.power_on };
                // The reset pin comes up a moment after the power.
                p.mem.steady = if good { p.mem.steady + STEP } else { 0.0 };
                let mut on = good && (p.mem.alive || p.mem.steady > 0.02);
                if let Some(b) = &cb.bare {
                    let m = &mut p.mem;
                    let at = |pin: &str| c.v(p.nodes[pin]) - c.v(p.nodes["GND"]);
                    let radio = m.alive && m.chip.as_ref().is_some_and(|c| c.web().is_some());
                    // Starting the radio takes a gulp of current, and switching pins many small ones.
                    // Without a capacitor at hand the supply dips.
                    let gulp = b.crystal.is_none() && radio && !m.bare.radio || b.crystal.is_some() && m.alive && self.noise.uniform() < STEP / 25.0;
                    let dips = gulp && m.bare.farads < b.farads;
                    m.bare.radio = radio;
                    if dips && !m.bare.shaken {
                        m.bare.shaken = true;
                        events.push(Event { part: id, what: "unsteady" });
                    }
                    if !good || m.steady < 0.02 || m.bare.lowest < 0.4 * vcc || dips {
                        (m.bare.up, m.bare.radio) = (false, false);
                    } else if !m.bare.up && at(b.reset) > 0.6 * vcc {
                        m.bare.up = true;
                        m.bare.since = 0.0;
                        m.bare.loader = b.boot.is_some_and(|pin| at(pin) < 0.4 * vcc);
                    }
                    m.bare.since += STEP;
                    m.bare.half = p.nodes.get("AVCC").is_some_and(|_| at("AVCC") < vcc - 0.7);
                    m.trouble = match () {
                        _ if m.broken => "broken",
                        _ if !grounded && vcc > 1.0 => "no_ground",
                        _ if !good => "no_power",
                        _ if !m.bare.up => "held",
                        _ if m.bare.loader => "loader",
                        _ if m.bare.half && m.bare.clock.is_empty() => "half",
                        _ => m.bare.clock,
                    };
                    on = m.bare.up && !m.bare.loader && m.bare.clock.is_empty();
                }
                let content = on || p.mem.bare.up && p.mem.bare.loader;
                // A battery is on it and nothing happens: say what is missing, once.
                if content || !p.mem.fed || p.mem.broken || p.mem.usb {
                    p.mem.dark_for = 0.0;
                    p.mem.hinted = false;
                } else if (!grounded || vin > 2.5) && !p.mem.hinted {
                    p.mem.dark_for += STEP;
                    // Someone may be holding a reset button down.
                    if p.mem.dark_for > if good { 4.0 } else { 1.2 } {
                        p.mem.hinted = true;
                        let what = if !grounded { "no_ground" } else if good { p.mem.trouble } else { "weak_battery" };
                        events.push(Event { part: id, what });
                    }
                }
                if let Some(s) = &p.mem.pulse {
                    let mut s = s.lock().unwrap();
                    if on && !s.alive {
                        s.dev.power_on();
                    }
                    s.alive = on;
                }
                if let Some(chip) = &mut p.mem.chip {
                    if on != p.mem.alive {
                        chip.set_power(on);
                        p.mem.alive = on;
                    }
                    if on {
                        chip.set_supply(vcc);
                        // Pins are good for 40 mA. A motor asks for more.
                        let most = p.pins.iter().map(|x| x.amps).fold(0.0, f64::max);
                        p.mem.strained = if most > 0.045 { p.mem.strained + STEP } else { 0.0 };
                        if p.mem.strained > 0.4 && !p.mem.strain_told {
                            p.mem.strain_told = true;
                            events.push(Event { part: id, what: "pin_overload" });
                        }
                        // A colour LED on the board has power when the chip has; a plain one that
                        // isn't on a header pin shows what the chip does with it.
                        if p.elems.len() < 6 && cb.led_gpio != NO_LED {
                            let pin = chip.pin(cb.led_gpio);
                            let lit = if cb.led_active_low { 1.0 - pin.duty } else { pin.duty };
                            p.led_amps = if pin.mode == PinMode::Output { lit * 0.002 } else { 0.0 };
                        }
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
                            chip.set_volts(x.gpio, if p.mem.bare.half && x.gpio >= 14 { 0.0 } else { x.volts });
                        }
                    }
                }
                continue;
            }
            match p.def.kind.as_str() {
                "capacitor" => p.mem.volts[0] = across("1", "2"),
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
                "rgbled" | "seg7" if !p.mem.broken => {
                    let most = p.glow.iter().copied().fold(0.0, f64::max);
                    p.mem.heat = (p.mem.heat + ((most / 0.03).powi(2) - 1.0) * STEP).clamp(0.0, 10.0);
                    if p.mem.heat > 3.0 {
                        p.mem.broken = true;
                        rewire = true;
                        events.push(Event { part: id, what: "led_burnt" });
                    }
                }
                "npn" if !p.mem.broken => {
                    let base = c.current(p.elems[1]);
                    p.mem.heat = (p.mem.heat + (base / 0.06 - 1.0) * STEP).clamp(0.0, 1.0);
                    if p.mem.heat > 0.3 {
                        p.mem.broken = true;
                        rewire = true;
                        events.push(Event { part: id, what: "transistor_burnt" });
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
                    let mah = if p.def.value > 0.0 { p.def.value } else { 500.0 } * p.wear.left();
                    p.mem.charge = (p.mem.charge - p.amps.max(0.0) * STEP / 3.6 / mah).max(0.0);
                    p.mem.heat = (p.mem.heat + (p.amps / 4.0 - 1.0) * STEP).clamp(0.0, 1.0);
                    if p.mem.heat > 0.05 {
                        // The pack's protection board cuts a short circuit off.
                        p.mem.heat = 0.0;
                        p.mem.input[0] = 0.0;
                        events.push(Event { part: id, what: "battery_short" });
                    }
                }
                kind @ ("servo" | "servo_big") => {
                    let v = across("VCC", "GND");
                    p.mem.alive = v > 3.4;
                    let pin = signals.get(&p.nodes["SIG"]);
                    if let Some(pin) = pin.filter(|x| (400.0..2700.0).contains(&x.pulse_us) && p.mem.alive) {
                        let want = ((pin.pulse_us - 544.0) / (2400.0 - 544.0) * 180.0).clamp(0.0, 180.0);
                        // 60 degrees take the small one 0.1 s at 5 V, and the strong one 0.15 s.
                        let most = if kind == "servo" { 600.0 } else { 400.0 } * STEP * (v / 5.0);
                        p.mem.angle += (want - p.mem.angle).clamp(-most, most);
                    }
                    p.mem.drive.rest();
                }
                "buzzer" => {
                    let pin = signals.get(&p.nodes["+"]).or_else(|| signals.get(&p.nodes["-"]));
                    // After a tone with an end the ESP32's PWM runs on with nothing in it, and that is silence.
                    let hz = pin.filter(|x| x.pulse_us > 0.0 && x.pulse_us < x.period_us).map_or(0.0, |x| 1e6 / x.period_us);
                    p.mem.angle = if (20.0..20_000.0).contains(&hz) { hz } else { 0.0 };
                }
                "rtk" => {
                    let v = across("VCC", "GND");
                    let on = !p.mem.broken && v > 2.7;
                    let rtk = p.mem.rtk.as_mut().unwrap();
                    if on && !p.mem.alive {
                        rtk.power_on();
                    }
                    p.mem.alive = on;
                    if on {
                        uart_bytes.push((id, rtk.step(env, STEP)));
                    }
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
                        uart_bytes.push((id, bytes));
                    }
                }
                "nema17" => {
                    let field = p.mem.driver.and_then(|(id, way)| Some((drivers.get(&id)?, way)));
                    if let Some((&(at, volts), way)) = field {
                        // Up to some 1500 full steps a second, on 12 V or more.
                        p.mem.angle = follow(p.mem.angle, at * way, 1.6 * (volts / 12.0).clamp(0.3, 1.0));
                    }
                }
                kind if let Some(r) = regulator(kind, p.mem.input[0]) => {
                    let [vin, gin, out, gout] = regulator_pins(kind);
                    let v = across(vin, gin);
                    p.mem.alive = across(out, gout) > 1.0;
                    if !p.mem.broken && (v > r.max || v < -0.8) {
                        p.mem.broken = true;
                        rewire = true;
                        events.push(Event { part: id, what: "module_burnt" });
                    }
                    // Without a heatsink it gets 65 degrees warmer for each watt, in half a minute.
                    let watts = if p.mem.broken { 0.0 } else if r.linear { (v - across(out, gout)).max(0.0) * p.amps } else { p.amps * r.volts * 0.13 };
                    p.mem.heat += (watts * if r.linear { 65.0 } else { 20.0 } - p.mem.heat) * STEP / 10.0;
                    let hot = p.mem.heat + env.temperature > if p.mem.warned { 120.0 } else { 150.0 };
                    if hot && !p.mem.warned && !p.mem.hinted {
                        p.mem.hinted = true;
                        events.push(Event { part: id, what: "regulator_hot" });
                    }
                    p.mem.warned = hot;
                }
                kind if module(kind).is_some() => {
                    let need = module(kind).unwrap();
                    let v = across("VCC", "GND");
                    if !p.mem.broken && (v > need.max || v < -0.8) {
                        p.mem.broken = true;
                        rewire = true;
                        events.push(Event { part: id, what: "module_burnt" });
                    }
                    let on = !p.mem.broken && v > need.min;
                    if kind == "relay" {
                        // Pulls in at 2 V on its input, and lets go below 1.
                        let input = across("IN", "GND");
                        let holds = on && input > if p.mem.angle > 0.5 { 1.0 } else { 2.0 };
                        p.mem.angle = holds as u8 as f64;
                    }
                    if kind == "switchbox" || kind == "homebox" {
                        let pins = switches(kind);
                        // One bit for each of its switches, which hold on like the relay's.
                        let was = p.mem.angle as u32;
                        p.mem.angle = (0..pins.len())
                            .filter(|&i| on && across(pins[i], "GND") > if was >> i & 1 == 1 { 1.0 } else { 2.0 })
                            .map(|i| 1 << i)
                            .sum::<u32>() as f64;
                    }
                    if let Some(s) = &p.mem.slot {
                        let mut s = s.lock().unwrap();
                        if on && !s.alive {
                            s.dev.power_on();
                        }
                        s.alive = on;
                        s.dev.step(env, STEP);
                        match kind {
                            "ads1115" => {
                                let at = |n: &str| across(n, "GND");
                                s.dev.analog(&[at("A0"), at("A1"), at("A2"), at("A3"), v]);
                            }
                            "ina219" if !p.mem.broken => {
                                s.dev.analog(&[across("VIN+", "VIN-") / 0.1, across("VIN-", "GND")]);
                            }
                            _ => {}
                        }
                    }
                    if let Some(s) = &p.mem.pulse {
                        let mut s = s.lock().unwrap();
                        if on && !s.alive {
                            s.dev.power_on();
                        }
                        s.alive = on;
                        s.dev.step(env, STEP);
                    }
                    let high = |n: &str| across(n, "GND") > v / 2.0;
                    if let Some(b) = &mut p.mem.bt {
                        let baud = b.baud();
                        b.power(on, high("EN"));
                        b.hear(from_chips.get(&id).map_or(&[], |d| &d[..]));
                        uart_bytes.push((id, b.step(high("EN"), STEP)));
                        relink |= b.baud() != baud;
                    }
                    if let Some(s) = &p.mem.warm {
                        let mut s = s.lock().unwrap();
                        if on && !s.alive {
                            s.power_on();
                        }
                        s.alive = on;
                        s.step(env, STEP);
                    }
                    if let Some(s) = &p.mem.spi {
                        let mut s = s.lock().unwrap();
                        let held = kind == "tft" && !high("RES");
                        if on && !held && !s.alive {
                            s.dev.power_on();
                        }
                        s.alive = on && !held;
                        s.dev.step(on, STEP);
                        if on {
                            s.dev.feel(env, STEP);
                        }
                    }
                    if let Some(s) = &p.mem.logic {
                        let mut s = s.lock().unwrap();
                        s.alive = on;
                        match &mut s.chip {
                            LogicChip::Shift(s) => {
                                s.clear = !high("CLR");
                                if s.clear || !on {
                                    s.bits = 0;
                                }
                                if !on {
                                    s.out = 0;
                                }
                            }
                            LogicChip::Step(d) => {
                                let motor = across("VMOT", "GND");
                                if !p.mem.broken && motor > 36.0 {
                                    p.mem.broken = true;
                                    rewire = true;
                                    events.push(Event { part: id, what: "module_burnt" });
                                }
                                d.enabled = on && motor > 7.8 && !high("ENABLE") && high("SLEEP") && high("RESET");
                                p.mem.angle = d.enabled as u8 as f64;
                                d.size = match (high("MS1"), high("MS2"), high("MS3")) {
                                    (false, false, false) => 1.0,
                                    (true, false, false) => 0.5,
                                    (false, true, false) => 0.25,
                                    (true, true, false) => 0.125,
                                    _ => 0.0625,
                                };
                            }
                            LogicChip::Radio(_) => {}
                        }
                        // Lines that no chip drives, and what was missed while it was off.
                        for (i, line) in lines(kind).iter().enumerate() {
                            s.edge(i, pads.get(&p.nodes[*line]).copied().unwrap_or(high(line)));
                        }
                    }
                    if kind == "stepper" {
                        let coils = ["IN1", "IN2", "IN3", "IN4"].map(|n| pads.get(&p.nodes[n]).copied().unwrap_or(across(n, "GND") > 1.6));
                        p.mem.input[2] = if on { coils.iter().filter(|c| **c).count() as f64 } else { 0.0 };
                        if let (true, Some(f)) = (on, field(coils)) {
                            p.mem.angle = follow(p.mem.angle, f, 0.9 * (v / 5.0).min(1.2));
                        }
                    }
                    p.mem.alive = on;
                }
                _ => {}
            }
        }
        for (id, bytes) in uart_bytes.into_iter().filter(|b| !b.1.is_empty()) {
            for p in self.parts.iter_mut().filter(|p| p.mem.alive) {
                if let (Some(chip), Some(line)) = (&mut p.mem.chip, p.mem.serial.iter().position(|s| *s == id)) {
                    chip.uart_feed(line, &bytes);
                }
            }
        }
        if relink && !rewire {
            self.link_buses();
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
        let hole = |s: u16| {
            s / HOLES * HOLES
                + match s % HOLES {
                    s @ 0..64 => 2 * 64 + s,
                    s @ 64..128 => 7 * 64 + s - 64,
                    s @ 128..COPPER => (s - 128) * 64,
                    s => s,
                }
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
        self.set_axis(id, 0, value);
    }

    /// One of the inputs of a part that has several: a joystick's x, y and press.
    pub fn set_axis(&mut self, id: u32, axis: usize, value: f64) {
        let Some(p) = self.part(id) else { return };
        let list = if drive::hears(&p.def.kind) { &mut p.mem.drive.sticks[..] } else { &mut p.mem.input[..] };
        if let Some(v) = list.get_mut(axis) {
            *v = value;
        }
    }

    pub fn set_charge(&mut self, id: u32, value: f64) {
        if let Some(p) = self.part(id) {
            p.mem.charge = value.clamp(0.0, 1.0);
        }
    }

    /// Breaks a part for good, as too much heat does.
    pub fn break_part(&mut self, id: u32) {
        if let Some(p) = self.part(id) {
            p.mem.broken = true;
        }
    }

    pub fn reset_chip(&mut self, id: u32) {
        if let Some(chip) = self.part(id).and_then(|p| p.mem.chip.as_mut()) {
            chip.reset();
        }
    }

    /// Carries on with uploads through serial adapters: they call, until the chip listens.
    fn upload_on(&mut self) {
        for i in 0..self.parts.len() {
            let Some((parts, left)) = self.parts[i].mem.upload.take() else { continue };
            let (id, link, there) = (self.parts[i].def.id, self.parts[i].mem.link, self.parts[i].mem.usb);
            let done = match link.and_then(|l| self.part(l)) {
                _ if !there => Some(Err("the cable came out".into())),
                None => Some(Err("the wires to the chip came off".into())),
                Some(p) => {
                    // An ESP32 listens for as long as it waits for a sketch, an ATmega for a second after a reset.
                    let b = &p.mem.bare;
                    let listens = b.up && (b.loader || is_avr(&p.def.kind) && b.clock.is_empty() && b.since < 1.0);
                    match &mut p.mem.chip {
                        Some(chip) if listens => Some(chip.flash(&parts)),
                        _ if left <= 0.0 => Some(Err("the chip doesn't answer".into())),
                        _ => None,
                    }
                }
            };
            let m = &mut self.parts[i].mem;
            if let Some(r) = done {
                self.flashed.push((id, r));
                m.dtr = 0.0;
                continue;
            }
            // Each call begins with a pull at DTR, which resets a chip that has it on its reset pin.
            if (left / 1.5).ceil() != ((left - STEP) / 1.5).ceil() {
                m.dtr = 0.2;
            }
            m.upload = Some((parts, left - STEP));
        }
    }

    /// Uploads that ended since the last call, by the adapter they went through.
    pub fn take_flashed(&mut self) -> Vec<(u32, Result<(), String>)> {
        std::mem::take(&mut self.flashed)
    }

    /// Writes a compiled sketch, from arduino-cli's output folder, into a chip. Through a serial
    /// adapter that takes a while: None, and `take_flashed` has the result later.
    pub fn upload(&mut self, id: u32, dir: &Path, sketch: &str, boot_app0: &Path) -> Option<Result<(), String>> {
        let (chip, serial) = match self.part(id) {
            Some(p) if p.def.kind == "serial" || p.def.kind == "usb" => {
                if !p.mem.usb {
                    return Some(Err("it isn't plugged in".into()));
                }
                let Some(link) = p.mem.link else { return Some(Err("no chip is wired to it".into())) };
                (link, p.def.kind == "serial")
            }
            _ => return Some(self.flash(id, dir, sketch, boot_app0)),
        };
        let Some(p) = self.part(chip) else { return Some(Err("no chip is wired to it".into())) };
        if let Some(e) = &p.mem.chip_error {
            return Some(Err(e.clone()));
        }
        if p.mem.broken || !p.mem.bare.up && p.mem.trouble != "held" {
            return Some(Err("the chip has no power".into()));
        }
        let parts = match Self::image(&p.def.kind, dir, sketch, boot_app0) {
            Ok(parts) => parts,
            Err(e) => return Some(Err(e)),
        };
        if serial {
            self.part(id)?.mem.upload = Some((parts, CALLS));
            return None;
        }
        // Its own USB: no buttons, but it does have to be awake.
        if !p.mem.bare.up {
            return Some(Err("the chip doesn't answer".into()));
        }
        p.mem.bare.loader = false;
        Some(p.mem.chip.as_mut()?.flash(&parts))
    }

    fn image(kind: &str, dir: &Path, sketch: &str, boot_app0: &Path) -> Result<Vec<FlashPart>, String> {
        match esp_model(kind) {
            Some((model, ..)) => upload_parts(model, dir, sketch, boot_app0),
            None => {
                let f = dir.join(format!("{sketch}.ino.hex"));
                parse_hex(&std::fs::read_to_string(&f).map_err(|e| format!("{}: {e}", f.display()))?)
            }
        }
    }

    /// The same for a chip with a USB socket on its board.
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
        let parts = Self::image(&p.def.kind, dir, sketch, boot_app0)?;
        p.mem.chip.as_mut().unwrap().flash(&parts)
    }

    /// Sends a compiled sketch to a chip from a laptop, through the network both are on. The sketch
    /// that runs there has to look out for updates.
    pub fn update(&mut self, id: u32, dir: &Path, sketch: &str, boot_app0: &Path, from: u32, password: &str)
    -> Result<Arc<Mutex<ota::Sending>>, String> {
        let p = self.part(id).ok_or("no such board")?;
        let (model, ..) = esp_model(&p.def.kind).ok_or("this board has no Wi-Fi")?;
        let chip = p.mem.chip.as_mut().ok_or("the board doesn't work")?;
        let (_, ip) = chip.web().ok_or("the board isn't on a network")?;
        let ip: Vec<u8> = ip.split('.').filter_map(|n| n.parse().ok()).collect();
        let ip = ip.try_into().map_err(|_| "the board isn't on a network")?;
        let parts = upload_parts(model, dir, sketch, boot_app0)?;
        chip.remember(&parts);
        let image = parts.into_iter().find(|p| p.0 == APP).unwrap().1;
        Ok(ota::send(from, id, ip, image, password.into()))
    }

    /// Serial output since the last call. Without a USB cable there is nobody to read it.
    pub fn serial_take(&mut self, id: u32) -> Vec<u8> {
        let Some(p) = self.part(id) else { return Vec::new() };
        let usb = p.mem.usb;
        if let Some(chip) = p.mem.link {
            let out = self.part(chip).and_then(|p| p.mem.chip.as_mut()).map(|c| c.serial_take()).unwrap_or_default();
            return if usb { out } else { Vec::new() };
        }
        let out = p.mem.chip.as_mut().map(|c| c.serial_take()).unwrap_or_default();
        if usb { out } else { Vec::new() }
    }

    pub fn serial_send(&mut self, id: u32, data: &[u8]) {
        let Some(p) = self.part(id).filter(|p| p.mem.usb) else { return };
        let chip = p.mem.link.unwrap_or(id);
        if let Some(chip) = self.part(chip).and_then(|p| p.mem.chip.as_mut()) {
            chip.serial_send(data);
        }
    }

    /// A new picture in front of a board's camera: a JPEG file, or three bytes for every point.
    pub fn show_camera(&mut self, id: u32, wish: Wish, data: Vec<u8>) {
        if let Some(c) = self.part(id).and_then(|p| p.mem.chip.as_mut()).and_then(|c| c.camera()) {
            c.show(wish, data);
        }
    }

    /// Everything that serial output can come out of: adapters first, then the chips.
    pub fn ports(&self) -> Vec<u32> {
        let ids = |own: bool| self.parts.iter().filter(move |p| if own { p.mem.chip.is_some() } else { p.mem.link.is_some() }).map(|p| p.def.id);
        ids(false).chain(ids(true)).collect()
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
                    trouble: p.mem.trouble,
                    link: p.mem.link,
                    // A motor counts as a source, which delivers less than nothing.
                    amps: if p.def.kind == "motor" { -p.amps } else { p.amps },
                    ..Default::default()
                };
                // Eyes see light roughly by the square root of the current.
                let glow = |amps: f64, full: f64| (amps.max(0.0) / full).sqrt().min(1.3);
                let across = |a: &str, b: &str| {
                    self.circuit.v(p.nodes[a]) - self.circuit.v(p.nodes[b])
                };
                match p.def.kind.as_str() {
                    kind if drive::is(kind) => drive::look(p, &self.circuit, &mut l),
                    "led" if !p.mem.broken => l.level = glow(p.seen(0), 0.02) * p.wear.left(),
                    "servo" | "servo_big" | "buzzer" | "motor" | "relay" | "switchbox" => l.level = p.mem.angle,
                    "soil" => l.level = p.mem.input[0],
                    "encoder" => l.level = p.mem.angle / 4.0,
                    "rgbled" | "seg7" => {
                        // Digits are made to be read at a few milliamps.
                        let full = if p.def.kind == "seg7" { 0.008 } else { 0.02 };
                        l.frame = Some((0..p.glow.len()).map(|i| (glow(p.seen(i), full) * 255.0).min(255.0) as u8).collect());
                    }
                    "pir" => l.level = (p.mem.heat > 0.0) as u8 as f64,
                    // Turns of the shaft: 32 steps and a gear of 63.7, or 200 steps.
                    "stepper" => l.level = p.mem.angle / 2037.9,
                    "nema17" => l.level = p.mem.angle / 200.0,
                    "a4988" => l.level = p.mem.angle,
                    "hc595" => {
                        let on = across("OE", "GND") < across("VCC", "GND") / 2.0;
                        if let LogicChip::Shift(s) = &p.mem.logic.as_ref().unwrap().lock().unwrap().chip {
                            l.frame = Some(vec![if on { s.out } else { 0 }]);
                            // What keeps it dark, for the inspector.
                            l.level = if s.clear { -1.0 } else { on as u8 as f64 };
                        }
                    }
                    "tft" => {
                        let s = p.mem.spi.as_ref().unwrap().lock().unwrap();
                        l.level = (across("BL", "GND") / 3.0).clamp(0.0, 1.0);
                        l.frame = if s.alive { s.dev.frame() } else { None };
                    }
                    kind if regulator(kind, 5.0).is_some() => {
                        let [vin, gin, out, gout] = regulator_pins(kind);
                        l.volts = across(out, gout);
                        // The heat of it, and what it gets, for the inspector.
                        l.level = p.mem.heat;
                        l.powered = across(vin, gin) > 1.0;
                    }
                    "mq2" => l.level = p.mem.angle,
                    "hc05" => l.level = p.mem.bt.as_ref().map_or(0.0, |b| b.light() as f64),
                    "nrf24" | "lora" => l.level = radio::ether().last_signal(p.def.id),
                    "lipo" | "batt9v" => {
                        l.level = p.mem.charge;
                        l.powered = p.mem.input[0] > 0.5;
                        l.volts = across("+", "-");
                    }
                    "psu" => {
                        l.level = self.circuit.limiting(p.elems[0]) as u8 as f64;
                        l.powered = p.mem.input[0] > 0.5;
                        l.volts = across("+", "-");
                    }
                    "usb" => {
                        l.level = self.circuit.limiting(p.elems[0]) as u8 as f64;
                        l.powered = p.mem.usb;
                        l.volts = across("VBUS", "GND");
                    }
                    "serial" => {
                        l.level = self.circuit.limiting(p.elems[1]) as u8 as f64;
                        l.powered = p.mem.usb;
                        l.volts = across("5V", "GND");
                    }
                    "button" | "pot" | "switch" | "touch" | "keypad" | "ireye" => l.level = p.mem.input[0],
                    "homebox" => l.level = p.mem.angle + if p.mem.input[0] > 0.5 { 8.0 } else { 0.0 },
                    "slot" => l.level = (p.mem.input[0] > 0.5 || p.mem.cut > 0) as u8 as f64,
                    "rtk" => l.level = p.mem.rtk.as_ref().map_or(0.0, |r| r.fix() as u8 as f64),
                    "gps" => l.level = p.mem.gps.as_ref().is_some_and(|g| g.has_fix()) as u8 as f64,
                    kind => {
                        if let Some(s) = &p.mem.slot {
                            let s = s.lock().unwrap();
                            l.frame = if s.alive { s.dev.frame() } else { None };
                        }
                        if let Some(s) = &p.mem.pulse {
                            let s = s.lock().unwrap();
                            l.frame = if s.alive { s.dev.pixels() } else { None };
                        }
                        if let Some(cb) = chip_board(kind) {
                            l.level = glow(p.seen(0), 0.002);
                            l.volts = across(cb.supply_pin, "GND");
                            l.web = p.mem.chip.as_ref().and_then(|c| c.web());
                            l.updates = p.mem.chip.as_ref().is_some_and(|c| c.updatable());
                            l.camera = p.mem.chip.as_ref().and_then(|c| c.wish());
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
