//! DS18B20 thermometers. Any number of them share one wire: the chip starts every bit by pulling it
//! low, and a sensor answers by holding it low for longer.

use super::{Env, Noise, PulseDevice, Reply};
use std::sync::{Arc, Mutex};

#[derive(Clone, Copy, PartialEq, Debug)]
enum State {
    /// Until the next reset pulse.
    Asleep,
    /// Collects the bits of a command that says who is meant.
    Who(u8),
    /// Compares its number with the one the chip sends: bits so far.
    Match(u8),
    /// Tells its number bit by bit while the chip looks for sensors: bit, and which third of it.
    Search(u8, u8),
    /// Collects the bits of a command that says what to do.
    What(u8),
    SendMemory(u8),
    SendNumber(u8),
    Store(u8),
    Converting,
}

pub struct Ds18b20 {
    id: [u8; 8],
    memory: [u8; 9],
    state: State,
    shift: u8,
    wait: f64,
    env: Env,
    noise: Noise,
    pub alive: bool,
}

fn crc8(data: &[u8]) -> u8 {
    data.iter().fold(0, |mut c, &b| {
        for i in 0..8 {
            let mix = (c ^ b >> i) & 1;
            c = c >> 1 ^ if mix == 1 { 0x8C } else { 0 };
        }
        c
    })
}

impl Ds18b20 {
    pub fn new(seed: u64) -> Self {
        let s = (seed as u32).wrapping_mul(0x9E37_79B9).to_le_bytes();
        let mut id = [0x28, s[0], s[1], s[2], s[3], 0x16, 0x03, 0];
        id[7] = crc8(&id[..7]);
        let mut d = Self {
            id,
            memory: [0; 9],
            state: State::Asleep,
            shift: 0,
            wait: 0.0,
            env: Env::default(),
            noise: Noise::new(seed),
            alive: false,
        };
        d.power_on();
        d
    }

    /// Before its first measurement it says 85 degrees.
    pub fn power_on(&mut self) {
        self.memory = [0x50, 0x05, 0x4B, 0x46, 0x7F, 0xFF, 0x0C, 0x10, 0];
        self.memory[8] = crc8(&self.memory[..8]);
        self.state = State::Asleep;
        self.wait = 0.0;
    }

    pub fn step(&mut self, env: &Env, dt: f64) {
        self.env = *env;
        if self.wait > 0.0 {
            self.wait -= dt;
            if self.wait <= 0.0 {
                let bits = 9 + (self.memory[4] >> 5 & 3);
                let t = self.env.temperature + self.noise.normal() * 0.04;
                let raw = (t.clamp(-55.0, 125.0) * 16.0).round() as i16 & !0 << (12 - bits);
                self.memory[..2].copy_from_slice(&raw.to_le_bytes());
                self.memory[8] = crc8(&self.memory[..8]);
            }
        }
    }

    fn sends(&self) -> bool {
        self.alive
            && matches!(
                self.state,
                State::SendMemory(_) | State::SendNumber(_) | State::Converting | State::Search(_, 0 | 1)
            )
    }

    /// The bit it sends now.
    fn read(&mut self) -> bool {
        let bit = |b: &[u8], i: u8| b[i as usize / 8] >> (i % 8) & 1 == 1;
        match self.state {
            State::SendMemory(i) => {
                self.state = if i < 71 { State::SendMemory(i + 1) } else { State::Asleep };
                bit(&self.memory, i)
            }
            State::SendNumber(i) => {
                self.state = if i < 63 { State::SendNumber(i + 1) } else { State::What(0) };
                bit(&self.id, i)
            }
            State::Search(i, third) => {
                self.state = State::Search(i, third + 1);
                bit(&self.id, i) ^ (third == 1)
            }
            State::Converting => self.wait <= 0.0,
            _ => true,
        }
    }

    fn write(&mut self, bit: bool) {
        self.shift = self.shift >> 1 | (bit as u8) << 7;
        let same = |i: u8| self.id[i as usize / 8] >> (i % 8) & 1 == bit as u8;
        self.state = match self.state {
            State::Who(7) => match self.shift {
                0x33 => State::SendNumber(0),
                0x55 => State::Match(0),
                0xCC => State::What(0),
                0xF0 => State::Search(0, 0),
                _ => State::Asleep,
            },
            State::Who(n) => State::Who(n + 1),
            State::Match(i) if same(i) => if i < 63 { State::Match(i + 1) } else { State::What(0) },
            State::Search(i, 2) if same(i) => if i < 63 { State::Search(i + 1, 0) } else { State::What(0) },
            State::What(7) => match self.shift {
                0x44 => {
                    // Twelve bits take 0.75 s, and each bit less half of that.
                    self.wait = 0.75 / (1u32 << (3 - (self.memory[4] >> 5 & 3))) as f64;
                    State::Converting
                }
                0xBE => State::SendMemory(0),
                0x4E => State::Store(0),
                _ => State::Asleep,
            },
            State::What(n) => State::What(n + 1),
            State::Store(n) => {
                if n % 8 == 7 {
                    let i = n as usize / 8;
                    self.memory[2 + i] = if i == 2 { self.shift & 0x60 | 0x1F } else { self.shift };
                    self.memory[8] = crc8(&self.memory[..8]);
                }
                if n < 23 { State::Store(n + 1) } else { State::Asleep }
            }
            _ => State::Asleep,
        };
    }
}

pub type Thermometer = Arc<Mutex<Ds18b20>>;

/// The wire with everything on it.
pub struct OneWire {
    pub on_it: Vec<Thermometer>,
    fall: Option<u64>,
    last: u64,
    /// When the last bit began.
    slot: u64,
    /// This slot is one in which the sensors talk.
    reading: bool,
}

impl OneWire {
    pub fn new(on_it: Vec<Thermometer>) -> Self {
        Self { on_it, fall: None, last: 0, slot: 0, reading: false }
    }
}

impl PulseDevice for OneWire {
    fn edge(&mut self, t: u64, level: bool) -> Option<Reply> {
        self.last = t;
        if !level {
            self.fall = Some(t);
            self.slot = t;
            let mut bit = true;
            self.reading = false;
            for d in &self.on_it {
                let mut d = d.lock().unwrap();
                if d.sends() {
                    self.reading = true;
                    bit &= d.read();
                }
            }
            return (!bit).then(|| Reply { after: 0, first: false, widths: vec![32_000] });
        }
        let low = t.saturating_sub(self.fall.take()?);
        let mut here = self.on_it.iter().filter_map(|d| Some(d.lock().unwrap()).filter(|d| d.alive)).peekable();
        if low > 400_000 {
            let any = here.peek().is_some();
            here.for_each(|mut d| d.state = State::Who(0));
            return any.then(|| Reply { after: 28_000, first: false, widths: vec![110_000] });
        }
        if !self.reading {
            here.for_each(|mut d| d.write(low < 30_000));
        }
        None
    }

    fn look(&self) -> u64 {
        1500
    }

    fn hurry(&self, now: u64) -> u64 {
        const SOON: u64 = 5_000;
        // A reset pulse, of 480 microseconds, must never begin and end within one step: on a busy
        // computer the answer to it would come too late.
        const RESET: u64 = 250_000;
        // Every bit wants its answer within some 10 microseconds, and the first of them comes right
        // after a command.
        let soon = |d: &Thermometer| {
            let d = d.lock().unwrap();
            match d.state {
                _ if !d.alive => u64::MAX,
                State::Asleep => u64::MAX,
                State::Converting if now > self.last + 1_000_000 => u64::MAX,
                State::Who(0..7) | State::What(0..7) | State::Match(_) | State::Store(_) => 40_000,
                _ => SOON,
            }
        };
        let mut most = self.on_it.iter().map(soon).min().unwrap_or(RESET).min(RESET);
        if now > self.last + 5_000_000 {
            return RESET; // nothing is going on
        }
        if let (Some(f), false) = (self.fall, self.reading) {
            // Maybe a reset pulse, which wants an answer right after it.
            let low = now.saturating_sub(f);
            most = most.min(if low < 380_000 { 380_000 - low } else { 15_000 });
        }
        // Bits are 60 microseconds apart.
        let quiet = self.slot + 50_000;
        if self.reading && now.saturating_add(most) < quiet { quiet - now } else { most }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    struct Chip(OneWire, u64);

    impl Chip {
        fn slot(&mut self, low: u64) -> bool {
            let r = self.0.edge(self.1, false);
            self.0.edge(self.1 + low, true);
            self.1 += 70_000;
            r.is_none()
        }

        fn write(&mut self, b: u8) {
            (0..8).for_each(|i| { self.slot(if b >> i & 1 == 1 { 6_000 } else { 60_000 }); });
        }

        fn read(&mut self) -> u8 {
            (0..8).fold(0, |b, i| b | (self.slot(3_000) as u8) << i)
        }

        fn reset(&mut self) -> bool {
            self.0.edge(self.1, false);
            self.1 += 480_000;
            let r = self.0.edge(self.1, true);
            self.1 += 480_000;
            r.is_some()
        }
    }

    #[test]
    fn it_measures_and_adds_up() {
        let d = Arc::new(Mutex::new(Ds18b20::new(5)));
        let mut c = Chip(OneWire::new(vec![d.clone()]), 0);
        assert!(!c.reset(), "nobody there without power");
        d.lock().unwrap().alive = true;
        assert!(c.reset());
        [0xCC, 0x44].iter().for_each(|&b| c.write(b));
        assert!(!c.slot(3_000), "still busy");
        for _ in 0..760 {
            d.lock().unwrap().step(&Env { temperature: -10.5, ..Env::default() }, 1e-3);
        }
        assert!(c.slot(3_000), "done");
        c.reset();
        [0xCC, 0xBE].iter().for_each(|&b| c.write(b));
        let m: Vec<u8> = (0..9).map(|_| c.read()).collect();
        assert_eq!(crc8(&m[..8]), m[8]);
        let t = i16::from_le_bytes([m[0], m[1]]) as f64 / 16.0;
        assert!((t + 10.5).abs() < 0.3, "{t}");
    }

    #[test]
    fn a_search_finds_all_of_them() {
        let all: Vec<Thermometer> = (0..3).map(|i| Arc::new(Mutex::new(Ds18b20::new(i)))).collect();
        all.iter().for_each(|d| d.lock().unwrap().alive = true);
        let mut c = Chip(OneWire::new(all.clone()), 0);
        let mut found: Vec<u64> = Vec::new();
        let (mut last, mut fork) = (0u64, -1i32);
        loop {
            assert!(c.reset());
            c.write(0xF0);
            let (mut id, mut zero) = (0u64, -1);
            for i in 0..64 {
                let (a, b) = (c.slot(3_000), c.slot(3_000));
                assert!(!(a && b), "nobody answers");
                let take = if a != b { a } else { i == fork || i < fork && last >> i & 1 == 1 };
                if !a && !b && !take {
                    zero = i;
                }
                id |= (take as u64) << i;
                c.slot(if take { 6_000 } else { 60_000 });
            }
            found.push(id);
            (last, fork) = (id, zero);
            if fork < 0 {
                break;
            }
        }
        found.sort();
        let mut want: Vec<u64> = all.iter().map(|d| u64::from_le_bytes(d.lock().unwrap().id)).collect();
        want.sort();
        assert_eq!(found, want);
    }
}
