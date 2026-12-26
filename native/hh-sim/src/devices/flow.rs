//! ADNS-3080: the eye of an optical mouse behind a lens, which looks down from a drone and says how
//! the ground moves by.

use super::{Env, SpiDevice};

/// Counts for each radian that the picture moves, with its 8 mm lens, at the finest setting.
pub const COUNTS: f64 = 650.0;
const PRODUCT: u8 = 0x17;
const BURST: u8 = 0x50;

#[derive(Default)]
pub struct Flow {
    /// The register the chip asked for or wants to write to, and how many bytes of it have passed.
    asked: Option<(u8, usize)>,
    fine: bool,
    moved: [f64; 2],
    /// How much there is to see, from 0 to 169.
    seen: f64,
    noise: u32,
}

impl Flow {
    /// The whole counts so far, as many as fit. What is left stays for the next time.
    fn take(&mut self, i: usize) -> u8 {
        let all = self.moved[i].trunc().clamp(-127.0, 127.0);
        self.moved[i] = (self.moved[i] - all).clamp(-127.0, 127.0);
        all as i8 as u8
    }

    fn read(&mut self, register: u8) -> u8 {
        match register {
            0x00 => PRODUCT,
            0x01 => 0x01,
            0x02 => (self.moved.iter().any(|m| m.abs() >= 1.0) as u8) << 7 | self.fine as u8,
            0x03 => self.take(0),
            0x04 => self.take(1),
            0x05 => self.seen as u8,
            0x0A => (self.fine as u8) << 4,
            0x3F => !PRODUCT,
            _ => 0,
        }
    }
}

impl SpiDevice for Flow {
    fn byte(&mut self, out: u8, _data: bool) -> u8 {
        let Some((register, n)) = self.asked.take() else {
            self.asked = Some((out, 0));
            return 0;
        };
        match register {
            0x8A => self.fine = out & 0x10 != 0,
            BURST => {
                if n < 6 {
                    self.asked = Some((BURST, n + 1));
                }
                return if n < 4 { self.read(2 + n as u8) } else { 0 };
            }
            r if r < 0x80 => return self.read(r),
            _ => {}
        }
        0
    }

    fn select(&mut self, _on: bool) {
        self.asked = None;
    }

    fn power_on(&mut self) {
        *self = Self { noise: self.noise, ..Self::default() };
    }

    fn feel(&mut self, env: &Env, dt: f64) {
        let [x, y, far] = env.flow;
        // Too close it can't focus, from high up everything is one grey.
        self.seen = if far > 0.08 { 120.0 * (1.0 - far / 40.0).clamp(0.0, 1.0) } else { 0.0 };
        if self.seen < 20.0 {
            return;
        }
        let counts = COUNTS * dt * if self.fine { 1.0 } else { 0.25 };
        for (m, v) in self.moved.iter_mut().zip([x, y]) {
            self.noise = self.noise.wrapping_mul(1_664_525).wrapping_add(1_013_904_223);
            let shake = (self.noise >> 16) as f64 / 65536.0 - 0.5;
            *m = (*m + v * counts + shake * 0.15).clamp(-2000.0, 2000.0);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn it_counts_what_moves_by() {
        let mut f = Flow::default();
        f.byte(0x00, false);
        assert_eq!(f.byte(0, false), PRODUCT);
        f.byte(0x8A, false);
        f.byte(0x10, false);
        // Half a radian a second to the right, for 0.1 s.
        let env = Env { flow: [0.5, 0.0, 2.0], ..Env::default() };
        (0..100).for_each(|_| f.feel(&env, 0.001));
        let mut read = |r| {
            f.byte(r, false);
            f.byte(0, false) as i8 as f64
        };
        assert!(read(0x02) != 0.0);
        let (x, y) = (read(0x03), read(0x04));
        assert!((x - 0.05 * COUNTS).abs() < 4.0 && y.abs() < 4.0, "{x} {y}");
        assert!(read(0x03).abs() < 1.0);
    }
}
