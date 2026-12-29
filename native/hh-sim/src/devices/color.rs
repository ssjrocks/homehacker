//! AMS TCS34725: how much red, green, blue and light of any colour comes back from what is in front of it. Its
//! board has a white LED that lights it up.

use super::I2cDevice;

/// Counts that the brightest white gives in one step of its clock (2.4 ms), at the lowest gain.
const FULL: f64 = 160.0;
/// What a bare room throws back: hardly anything, and grey.
const ROOM: f64 = 0.02;

pub struct Tcs34725 {
    reg: u8,
    named: bool,
    /// Moves on by itself from register to register.
    onward: bool,
    regs: [u8; 32],
    seen: [f64; 4],
    /// The light of this round so far, and how long it has lasted.
    sum: [f64; 4],
    since: f64,
}

impl Default for Tcs34725 {
    fn default() -> Self {
        let mut d = Self { reg: 0, named: false, onward: false, regs: [0; 32], seen: [0.0; 4], sum: [0.0; 4], since: 0.0 };
        d.power_on();
        d
    }
}

impl I2cDevice for Tcs34725 {
    fn addr(&self) -> u8 {
        0x29
    }

    fn start(&mut self, read: bool) {
        self.named = read;
    }

    fn write(&mut self, b: u8) -> bool {
        if !self.named {
            // The top bit says that this names a register, and the next two how to go on.
            (self.reg, self.onward, self.named) = (b & 0x1f, b >> 5 & 3 != 0, true);
            return b & 0x80 != 0;
        }
        if self.reg <= 0x0f {
            self.regs[self.reg as usize] = b;
        }
        if self.reg == 0 && b & 3 != 3 {
            (self.regs[0x13], self.sum, self.since) = (0, [0.0; 4], 0.0);
        }
        if self.onward {
            self.reg = (self.reg + 1) & 0x1f;
        }
        true
    }

    fn read(&mut self) -> u8 {
        let v = self.regs[self.reg as usize];
        if self.onward {
            self.reg = (self.reg + 1) & 0x1f;
        }
        v
    }

    fn step(&mut self, _env: &super::Env, dt: f64) {
        if self.regs[0] & 3 != 3 {
            return;
        }
        for (s, v) in self.sum.iter_mut().zip(self.seen) {
            *s += (v + ROOM) * dt;
        }
        self.since += dt;
        // It collects light for 1 to 256 steps, and then gives the sum.
        let steps = 256.0 - self.regs[1] as f64;
        if self.since < steps * 0.0024 {
            return;
        }
        let gain = [1.0, 4.0, 16.0, 60.0][(self.regs[0x0f] & 3) as usize];
        let most = (steps * 1024.0).min(65535.0);
        let count = |light: f64| ((light / self.since * steps * gain * FULL).min(most) as u16).to_le_bytes();
        let [r, g, b, _] = self.sum;
        for (i, v) in [(r + g + b) / 1.2, r, g * 0.9, b * 0.8].into_iter().enumerate() {
            self.regs[0x14 + 2 * i..0x16 + 2 * i].copy_from_slice(&count(v));
        }
        self.regs[0x13] |= 1;
        (self.sum, self.since) = ([0.0; 4], 0.0);
    }

    fn power_on(&mut self) {
        self.regs = [0; 32];
        (self.regs[1], self.regs[0x12]) = (0xff, 0x44);
        (self.sum, self.since) = ([0.0; 4], 0.0);
    }

    fn sees(&mut self, what: [f64; 4]) {
        self.seen = what;
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::devices::Env;

    fn ask(d: &mut Tcs34725, reg: u8, n: usize) -> Vec<u8> {
        d.start(false);
        assert!(d.write(0xa0 | reg));
        d.start(true);
        (0..n).map(|_| d.read()).collect()
    }

    fn tell(d: &mut Tcs34725, reg: u8, v: u8) {
        d.start(false);
        d.write(0x80 | reg);
        d.write(v);
    }

    #[test]
    fn it_tells_red_from_blue_and_a_marble_from_none() {
        let mut d = Tcs34725::default();
        assert_eq!(ask(&mut d, 0x12, 1), [0x44], "it says who it is");
        tell(&mut d, 0x01, 0xf6); // ten steps
        tell(&mut d, 0x0f, 1);
        tell(&mut d, 0x00, 3);
        let mut see = |what: [f64; 4]| {
            d.sees(what);
            (0..60).for_each(|_| d.step(&Env::default(), 0.001));
            assert_eq!(ask(&mut d, 0x13, 1)[0] & 1, 1, "it has an answer");
            let b = ask(&mut d, 0x14, 8);
            [0, 2, 4, 6].map(|i| u16::from_le_bytes([b[i], b[i + 1]]))
        };
        let none = see([0.0; 4]);
        let red = see([0.35, 0.03, 0.02, 0.4]);
        let blue = see([0.02, 0.08, 0.35, 0.4]);
        println!("none {none:?}, red {red:?}, blue {blue:?}");
        assert!(red[0] > 3 * none[0] && blue[0] > 3 * none[0]);
        assert!(red[1] > 3 * red[3] && blue[3] > 3 * blue[1]);
    }
}
