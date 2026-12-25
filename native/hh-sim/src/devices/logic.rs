//! Chips that count every edge on their input pins: a shift register and a stepper driver.

use super::SpiDevice;
use std::sync::{Arc, Mutex};

#[derive(Default)]
pub struct Logic {
    /// The levels of its input lines as it knows them.
    levels: u32,
    pub alive: bool,
    pub chip: LogicChip,
}

pub enum LogicChip {
    Shift(Shift),
    Step(StepDriver),
    /// The lines of a radio module, by its number.
    Radio(u32),
}

impl Default for LogicChip {
    fn default() -> Self {
        LogicChip::Shift(Shift::default())
    }
}

pub type LogicSlot = Arc<Mutex<Logic>>;

/// Names of the lines that count edges, in order.
pub fn lines(kind: &str) -> &'static [&'static str] {
    match kind {
        "hc595" => &["SER", "SRCLK", "RCLK"],
        "a4988" => &["STEP", "DIR"],
        "nrf24" => &["CSN", "CE"],
        "lora" => &["CS", "RST"],
        _ => &[],
    }
}

impl Logic {
    pub fn slot(chip: LogicChip) -> LogicSlot {
        Arc::new(Mutex::new(Self { levels: 0, alive: false, chip }))
    }

    pub fn level(&self, line: usize) -> bool {
        self.levels >> line & 1 == 1
    }

    pub fn edge(&mut self, line: usize, level: bool) {
        if self.level(line) == level {
            return;
        }
        self.levels ^= 1 << line;
        let ser = self.level(0);
        match &mut self.chip {
            LogicChip::Shift(s) if level && line == 1 => s.clock(ser, self.alive),
            LogicChip::Shift(s) if level && line == 2 && self.alive => s.out = s.bits,
            LogicChip::Step(d) if level && line == 0 && self.alive && d.enabled => {
                d.at += if self.levels >> 1 & 1 == 1 { d.size } else { -d.size };
            }
            LogicChip::Radio(id) => super::radio::edge(*id, line, level),
            _ => {}
        }
    }
}

/// 74HC595: takes bits one after the other and shows eight of them at once.
#[derive(Default)]
pub struct Shift {
    pub bits: u8,
    pub out: u8,
    /// Its clear pin is low.
    pub clear: bool,
    /// The register whose serial output is this one's input.
    pub feed: Option<LogicSlot>,
    /// Clock edges seen, and the serial output before the last of them.
    pub clocks: u64,
    before: bool,
}

impl Shift {
    fn clock(&mut self, ser: bool, alive: bool) {
        let ser = match &self.feed {
            None => ser,
            Some(f) => match &f.lock().unwrap().chip {
                // Both share a clock: the one in front may have moved on already.
                LogicChip::Shift(f) if f.clocks > self.clocks => f.before,
                LogicChip::Shift(f) => f.bits & 0x80 != 0,
                _ => false,
            },
        };
        self.clocks += 1;
        self.before = self.bits & 0x80 != 0;
        if alive && !self.clear {
            self.bits = self.bits << 1 | ser as u8;
        }
    }
}

/// A row of shift registers on a chip's SPI bus: the bytes arrive whole instead of bit by bit.
pub struct ShiftBus(pub Vec<LogicSlot>);

impl SpiDevice for ShiftBus {
    fn byte(&mut self, out: u8, _data: bool) -> u8 {
        let mut back = 0;
        for i in (0..8).rev() {
            self.0[0].lock().unwrap().edge(0, out >> i & 1 == 1);
            if let LogicChip::Shift(s) = &self.0[self.0.len() - 1].lock().unwrap().chip {
                back = back << 1 | s.bits >> 7;
            }
            for level in [true, false] {
                self.0.iter().for_each(|s| s.lock().unwrap().edge(1, level));
            }
        }
        back
    }
}

/// A4988: turns each pulse on STEP into a step of the motor, or a part of one.
#[derive(Default)]
pub struct StepDriver {
    pub enabled: bool,
    /// Share of a full step that one pulse makes.
    pub size: f64,
    /// Full steps so far.
    pub at: f64,
}

/// Lets a stepper's rotor follow the field of its coils for a moment. Both count full steps; the
/// pattern of the coils repeats every four. Gives the rotor's new place.
pub fn follow(rotor: f64, field: f64, most: f64) -> f64 {
    let gap = (field - rotor + 2.0).rem_euclid(4.0) - 2.0;
    rotor + gap.clamp(-most, most)
}

/// Where the field of a four-coil motor points, in full steps, if it points anywhere.
pub fn field(coils: [bool; 4]) -> Option<f64> {
    let on = |i: usize| coils[i] as i32;
    let (x, y) = (on(0) - on(2), on(1) - on(3));
    ((x, y) != (0, 0)).then(|| (y as f64).atan2(x as f64) / std::f64::consts::FRAC_PI_2)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn out(s: &LogicSlot) -> u8 {
        let LogicChip::Shift(s) = &s.lock().unwrap().chip else { unreachable!() };
        s.out
    }

    #[test]
    fn two_registers_in_a_row_share_sixteen_bits() {
        let one = Logic::slot(LogicChip::Shift(Shift::default()));
        let two = Logic::slot(LogicChip::Shift(Shift { feed: Some(one.clone()), ..Default::default() }));
        let both = [one.clone(), two.clone()];
        both.iter().for_each(|s| s.lock().unwrap().alive = true);
        // Whichever hears of an edge first.
        for order in [[0, 1], [1, 0]] {
            for i in (0..16).rev() {
                one.lock().unwrap().edge(0, 0xA53C >> i & 1 == 1);
                for level in [true, false] {
                    order.iter().for_each(|&k| both[k].lock().unwrap().edge(1, level));
                }
            }
            assert_eq!([out(&two), out(&one)], if order == [0, 1] { [0, 0] } else { [0xA5, 0x3C] }, "not shown yet");
            both.iter().for_each(|s| s.lock().unwrap().edge(2, true));
            assert_eq!([out(&two), out(&one)], [0xA5, 0x3C]);
            both.iter().for_each(|s| s.lock().unwrap().edge(2, false));
        }
        let mut bus = ShiftBus(both.to_vec());
        assert_eq!([bus.byte(0x12, false), bus.byte(0x34, false)], [0xA5, 0x3C], "what was in them comes out");
        both.iter().for_each(|s| s.lock().unwrap().edge(2, true));
        assert_eq!([out(&two), out(&one)], [0x12, 0x34]);
    }

    #[test]
    fn a_rotor_follows_until_the_field_is_too_fast() {
        let steps = [[true, true, false, false], [false, true, true, false], [false, false, true, true], [true, false, false, true]];
        let run = |ms: usize, most: f64| {
            (0..4000).fold(0.0, |r, t| follow(r, field(steps[t / ms % 4]).unwrap(), most))
        };
        assert!((run(2, 1.0) - 1999.5).abs() < 1.0, "{}", run(2, 1.0));
        assert!((run(4, 1.0) - 999.5).abs() < 1.0);
        assert!(run(1, 0.4) < 3000.0, "it can't keep up");
        assert_eq!(field([true, false, true, false]), None);
    }
}
