//! Radio modules on boards with real firmware: two of them talk, until they are too far apart.
//! Build the sketches first: tools/build_test_sketches.sh
mod common;
use common::*;
use hh_sim::board::*;
use hh_sim::devices::{Env, radio};
use std::sync::Mutex;

/// Losses between the modules of the two boards of each test, at 2.4 GHz and 868 MHz. The tests
/// run side by side, and must not hear one another.
static LOSSES: Mutex<radio::Paths> = Mutex::new(radio::Paths::new());

fn apart(first: u32, near: f64, far: f64) {
    let mut l = LOSSES.lock().unwrap();
    l.insert((first + 2, first + 12), near);
    l.insert((first + 3, first + 13), far);
    radio::ether().tell(l.clone(), l.clone());
}

struct Side {
    b: Board,
    id: u32,
    log: String,
}

impl Side {
    fn new(kind: &str, dir: &str, id: u32) -> Self {
        // Clock, in, out, CE, CSN, CS, RST, as in the sketch.
        let (pins, power) = match kind {
            "nano" => (["D13", "D12", "D11", "D9", "D10", "D8", "D7"], ("VIN", "5V")),
            "esp32" => (["18", "19", "23", "4", "5", "14", "13"], ("VIN", "3V3")),
            _ => (["4", "5", "6", "3", "7", "1", "10"], ("5V", "3V3")),
        };
        let mut n = Nets::default();
        let mut chip: Vec<(&str, &str)> = pins.into_iter().zip(["clk", "in", "out", "ce", "csn", "cs", "rst"]).collect();
        chip.extend([(power.0, "vin"), (power.1, "v"), ("GND", "gnd")]);
        let bus = [("VCC", "v"), ("GND", "gnd"), ("SCK", "clk"), ("MISO", "in"), ("MOSI", "out")];
        let mut mcu = n.chip(kind, &chip);
        mcu.id = id + 1;
        let parts = vec![
            mcu,
            n.part(id + 2, "nrf24", 0.0, &[&bus[..], &[("CE", "ce"), ("CSN", "csn"), ("IRQ", "irq")]].concat()),
            n.part(id + 3, "lora", 0.0, &[&bus[..], &[("CS", "cs"), ("RST", "rst"), ("DIO0", "dio")]].concat()),
        ];
        let mut b = board(&format!("radio_{id}"));
        b.rewire(BoardDef { parts, wires: vec![] });
        b.set_usb(id + 1, true);
        run(&mut b, 300, &Env::default());
        b.flash(id + 1, &root().join("build/proof").join(dir), "radio_proof", &boot_app0()).unwrap();
        Self { b, id, log: String::new() }
    }
}

fn wait(sides: &mut [&mut Side], who: usize, word: &str, most: usize) {
    for _ in 0..most / 5 {
        for s in sides.iter_mut() {
            run(&mut s.b, 5, &Env::default());
            let id = s.id + 1;
            s.log += &String::from_utf8_lossy(&s.b.serial_take(id));
        }
        if sides[who].log.contains(word) {
            return;
        }
    }
    panic!("no {word:?} in {most} ms:\n{}\n--\n{}", sides[0].log, sides[1].log);
}

fn pair(first: u32, a: (&str, &str), b: (&str, &str)) {
    apart(first, 80.0, 120.0);
    let (mut a, mut b) = (Side::new(a.0, a.1, first), Side::new(b.0, b.1, first + 10));
    let both = &mut [&mut a, &mut b];
    wait(both, 0, "modules 11", 6000);
    wait(both, 1, "modules 11", 6000);
    both[0].b.serial_send(first + 1, b"a");
    wait(both, 0, "nrf got nrf 2 back", 3000);
    wait(both, 0, "lora got lora 2 back at -108", 3000);
    assert!(both[1].log.contains("lora got lora 1 at -108"), "17 dBm, less 5 and 120: {}", both[1].log);
    assert!(!both[0].log.contains("answered 0"), "{}", both[0].log);
    // Further away only LoRa gets through.
    apart(first, 130.0, 130.0);
    run(&mut both[0].b, 200, &Env::default());
    both[0].log.clear();
    wait(both, 0, "answered 0", 1000);
    both[0].log.clear();
    wait(both, 0, " back at -118", 3000);
    assert!(!both[0].log.contains("answered 1") && !both[0].log.contains("nrf got"), "{}", both[0].log);
    println!("{}\n--\n{}", both[0].log, both[1].log);
}

#[test]
fn a_nano_and_a_c3() {
    pair(100, ("nano", "radio_avr"), ("esp32c3", "radio_c3"));
}

#[test]
fn an_esp32_and_a_nano() {
    pair(200, ("esp32", "radio_esp32"), ("nano", "radio_avr"));
}

#[test]
fn an_s3_and_a_c6() {
    pair(300, ("esp32s3", "radio_s3"), ("esp32c6", "radio_c6"));
}
