//! What several of the tests with real firmware need.
#![allow(dead_code)]
use hh_sim::board::*;
use hh_sim::devices::Env;
use std::path::PathBuf;

pub fn root() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../..")
}

pub fn board(name: &str) -> Board {
    let dir = root().join("build/board-test").join(name);
    let _ = std::fs::remove_dir_all(&dir);
    Board::new(Config {
        emulator: root().join("vendor/esp-emu/esp-emu"),
        save_dir: dir,
        ssid: "garage".into(),
        password: "solderfumes".into(),
    })
}

pub const PADS: [(&str, &str); 5] = [
    ("nano", "D2 D3 D4 D5 D6 D7 D8 D9 D10 D11 D12 D13 A0 A1 A2 A3 A4 A5"),
    ("esp32c3", "0 1 2 3 4 5 6 7 8 9 10 20 21"),
    ("esp32", "36 39 34 35 32 33 25 26 27 14 12 13 15 2 4 16 17 5 18 19 21 3 1 22 23"),
    ("esp32s3", "4 5 6 7 15 16 17 18 8 3 46 9 10 11 12 13 14 43 44 1 2 42 41 40 39 38 37 36 35 0 45 48 47 21 20 19"),
    ("esp32c6", "4 5 6 7 0 1 8 10 11 2 3 16 17 15 23 22 21 20 19 18 9 13 12"),
];

/// A part with each pin named after the net it is on. Every net gets a column of its own.
#[derive(Default)]
pub struct Nets(pub Vec<String>);

impl Nets {
    pub fn hole(&mut self, net: &str) -> u16 {
        let at = self.0.iter().position(|n| n == net).unwrap_or_else(|| {
            self.0.push(net.into());
            self.0.len() - 1
        });
        assert!(at < 120, "out of columns");
        (2 + 5 * (at / 60)) as u16 * 64 + (at % 60) as u16
    }

    pub fn part(&mut self, id: u32, kind: &str, value: f64, pins: &[(&str, &str)]) -> PartDef {
        PartDef {
            id,
            kind: kind.into(),
            value,
            color: "red".into(),
            pins: pins.iter().map(|(n, net)| (n.to_string(), self.hole(net))).collect(),
            place: 0,
        }
    }

    /// A board with a chip: the pins that nothing is on have holes of their own, as in the game.
    pub fn chip(&mut self, kind: &str, pins: &[(&str, &str)]) -> PartDef {
        let mut p = self.part(1, kind, 0.0, pins);
        let (_, all) = PADS.iter().find(|(k, _)| *k == kind).unwrap();
        for pad in all.split(' ') {
            if !pins.iter().any(|(n, _)| *n == pad) {
                p.pins.insert(pad.into(), self.hole(&format!("free {pad}")));
            }
        }
        p
    }

    pub fn volts(&mut self, b: &Board, net: &str) -> f64 {
        b.volts(self.hole(net), self.hole("gnd")).unwrap()
    }
}

pub fn run(b: &mut Board, ms: usize, env: &Env) {
    (0..ms).for_each(|_| b.step(env));
}

pub fn look(b: &Board, id: u32) -> Look {
    b.looks().into_iter().find(|(i, _)| *i == id).unwrap().1
}

pub fn boot_app0() -> PathBuf {
    std::env::home_dir()
        .unwrap()
        .join(".arduino15/packages/esp32/hardware/esp32/3.3.12/tools/partitions/boot_app0.bin")
}

/// Runs until the sketch says `word`, and gives everything it said.
pub fn until(b: &mut Board, word: &str, most: usize, env: &Env) -> String {
    let mut out = String::new();
    for _ in 0..most / 10 {
        run(b, 10, env);
        out += &String::from_utf8_lossy(&b.serial_take(1));
        if out.contains(word) {
            return out;
        }
    }
    panic!("no {word} in {most} ms: {out}");
}
