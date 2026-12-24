//! Parts that talk in pulses of microseconds: a distance sensor, a DHT22 and a strip of LEDs.

use super::{Env, Noise};
use std::sync::{Arc, Mutex};

/// A waveform a part puts on its line: `after` nanoseconds from now the line goes to `first`, then
/// toggles after each width and stays there after the last one.
#[derive(Clone, Debug, PartialEq)]
pub struct Reply {
    pub after: u32,
    pub first: bool,
    pub widths: Vec<u32>,
}

pub trait PulseDevice: Send {
    /// The line changed at `t`, in the chip's nanoseconds.
    fn edge(&mut self, t: u64, level: bool) -> Option<Reply>;
    /// The longest the chip may run, in nanoseconds, before the device has to see the line again
    /// to answer in time.
    fn hurry(&self, _now: u64) -> u64 {
        u64::MAX
    }
    /// How often to look at the line, in nanoseconds, to miss none of its pulses.
    fn look(&self) -> u64 {
        4000
    }
    fn step(&mut self, _env: &Env, _dt: f64) {}
    fn power_on(&mut self) {}
    /// Red, green and blue of each LED.
    fn pixels(&self) -> Option<Vec<u8>> {
        None
    }
}

pub struct PulsePart {
    pub dev: Box<dyn PulseDevice>,
    pub alive: bool,
}

impl PulsePart {
    pub fn edge(&mut self, t: u64, level: bool) -> Option<Reply> {
        if self.alive { self.dev.edge(t, level) } else { None }
    }
}

pub type PulseSlot = Arc<Mutex<PulsePart>>;

pub fn pulse_slot(dev: impl PulseDevice + 'static) -> PulseSlot {
    Arc::new(Mutex::new(PulsePart { dev: Box::new(dev), alive: false }))
}

/// HC-SR04: a pulse of 10 microseconds on its trigger, and it answers with one as long as the sound
/// took there and back.
pub struct HcSr04 {
    rise: Option<u64>,
    env: Env,
    noise: Noise,
}

impl HcSr04 {
    pub fn new(seed: u64) -> Self {
        Self { rise: None, env: Env::default(), noise: Noise::new(seed) }
    }
}

impl PulseDevice for HcSr04 {
    fn edge(&mut self, t: u64, level: bool) -> Option<Reply> {
        if level {
            self.rise = Some(t);
            return None;
        }
        let high = t.saturating_sub(self.rise.take()?);
        if high < 8_000 {
            return None;
        }
        let metres = self.env.distance + self.noise.normal() * 0.0015;
        // Out of reach: the module gives up after 38 ms.
        let ns = if (0.02..4.2).contains(&metres) {
            metres * 2.0 / (331.3 + 0.606 * self.env.temperature) * 1e9
        } else {
            38e6
        };
        Some(Reply { after: 460_000, first: true, widths: vec![ns as u32] })
    }

    fn step(&mut self, env: &Env, _dt: f64) {
        self.env = *env;
    }
}

/// DHT22 on its single wire: the chip pulls the line low for a millisecond or more and lets go, and
/// the sensor sends 40 bits.
pub struct Dht22 {
    fall: Option<u64>,
    env: Env,
    noise: Noise,
}

impl Dht22 {
    pub fn new(seed: u64) -> Self {
        Self { fall: None, env: Env::default(), noise: Noise::new(seed) }
    }

    fn bytes(&mut self) -> [u8; 5] {
        let h = (self.env.humidity + self.noise.normal() * 0.3).clamp(0.0, 99.9);
        let t = self.env.temperature + self.noise.normal() * 0.05;
        let (h, t) = ((h * 10.0).round() as u16, (t * 10.0).round() as i32);
        let t = t.unsigned_abs() as u16 | if t < 0 { 0x8000 } else { 0 };
        let (h, t) = (h.to_be_bytes(), t.to_be_bytes());
        let sum = h.iter().chain(&t).fold(0u8, |a, b| a.wrapping_add(*b));
        [h[0], h[1], t[0], t[1], sum]
    }
}

impl PulseDevice for Dht22 {
    fn edge(&mut self, t: u64, level: bool) -> Option<Reply> {
        if !level {
            self.fall = Some(t);
            return None;
        }
        let low = t.saturating_sub(self.fall.take()?);
        if low < 800_000 {
            return None;
        }
        let mut widths = vec![80_000, 80_000];
        for b in self.bytes() {
            for bit in (0..8).rev() {
                widths.push(50_000);
                widths.push(if b >> bit & 1 == 1 { 70_000 } else { 26_000 });
            }
        }
        widths.push(50_000);
        Some(Reply { after: 30_000, first: false, widths })
    }

    fn hurry(&self, now: u64) -> u64 {
        // It answers right after the chip lets go of the line.
        if self.fall.is_some_and(|t| now < t + 25_000_000) { 15_000 } else { u64::MAX }
    }

    fn step(&mut self, env: &Env, _dt: f64) {
        self.env = *env;
    }
}

/// A row of WS2812 LEDs, which take their colours from the lengths of the pulses on one wire.
pub struct Ws2812 {
    colors: Vec<[u8; 3]>,
    rise: u64,
    fall: u64,
    bits: u32,
    count: u32,
    at: usize,
}

impl Ws2812 {
    pub fn new(leds: usize) -> Self {
        Self { colors: vec![[0; 3]; leds], rise: 0, fall: 0, bits: 0, count: 0, at: 0 }
    }
}

impl PulseDevice for Ws2812 {
    fn edge(&mut self, t: u64, level: bool) -> Option<Reply> {
        if level {
            // A pause starts again from the first LED.
            if t < self.fall || t - self.fall > 50_000 {
                (self.at, self.count) = (0, 0);
            }
            self.rise = t;
            return None;
        }
        self.fall = t;
        let one = t.saturating_sub(self.rise) > 600;
        self.bits = self.bits << 1 | one as u32;
        self.count += 1;
        if self.count == 24 {
            self.count = 0;
            let [_, g, r, b] = self.bits.to_be_bytes();
            if let Some(c) = self.colors.get_mut(self.at) {
                *c = [r, g, b];
            }
            self.at += 1;
        }
        None
    }

    fn power_on(&mut self) {
        self.colors.fill([0; 3]);
        (self.at, self.count) = (0, 0);
    }

    fn pixels(&self) -> Option<Vec<u8>> {
        Some(self.colors.concat())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn echo_is_as_long_as_the_way_there_and_back() {
        let mut d = HcSr04::new(1);
        d.step(&Env { distance: 1.0, temperature: 20.0, ..Env::default() }, 1e-3);
        assert_eq!(d.edge(0, false), None, "a line that was never high is no trigger");
        d.edge(1000, true);
        assert_eq!(d.edge(3000, false), None, "2 microseconds are too short");
        d.edge(10_000, true);
        let r = d.edge(20_000, false).unwrap();
        assert!((r.widths[0] as f64 - 5.824e6).abs() < 6e4, "{r:?}");
    }

    #[test]
    fn dht_sends_forty_bits_that_add_up() {
        let mut d = Dht22::new(1);
        d.step(&Env { humidity: 45.0, temperature: -3.0, ..Env::default() }, 1e-3);
        d.edge(0, false);
        let r = d.edge(1_100_000, true).unwrap();
        assert_eq!(r.widths.len(), 83);
        let bits: Vec<u8> = r.widths[2..82].chunks(2).map(|w| (w[1] > 50_000) as u8).collect();
        let b: Vec<u8> = bits.chunks(8).map(|c| c.iter().fold(0, |a, b| a << 1 | b)).collect();
        assert_eq!(b[0].wrapping_add(b[1]).wrapping_add(b[2]).wrapping_add(b[3]), b[4]);
        assert!((u16::from_be_bytes([b[0], b[1]]) as i32 - 450).abs() < 20);
        assert!(b[2] & 0x80 != 0, "below zero");
    }

    #[test]
    fn strip_takes_green_first() {
        let mut d = Ws2812::new(2);
        let mut t = 100_000;
        for v in [0x10FF20u32, 0x000001] {
            for i in (0..24).rev() {
                d.edge(t, true);
                let high = if v >> i & 1 == 1 { 800 } else { 400 };
                d.edge(t + high, false);
                t += 1250;
            }
        }
        assert_eq!(d.pixels().unwrap(), [0xFF, 0x10, 0x20, 0, 0, 1]);
    }
}
