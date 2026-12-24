//! Small I2C sensors: temperature and humidity, light, and an infrared thermometer.

use super::{Env, I2cDevice, Noise};

/// Checksum both makers use, with their own starting value and polynomial.
fn crc8(data: &[u8], start: u8, poly: u8) -> u8 {
    data.iter().fold(start, |crc, b| {
        (0..8).fold(crc ^ b, |c, _| if c & 0x80 != 0 { c << 1 ^ poly } else { c << 1 })
    })
}

/// Sensirion SHT31. Two command bytes start a measurement; six bytes come back.
pub struct Sht31 {
    cmd: [u8; 2],
    n: usize,
    out: [u8; 6],
    at: usize,
    env: Env,
    noise: Noise,
}

impl Sht31 {
    pub fn new(seed: u64) -> Self {
        Self { cmd: [0; 2], n: 0, out: [0xff; 6], at: 0, env: Env::default(), noise: Noise::new(seed) }
    }
}

impl I2cDevice for Sht31 {
    fn addr(&self) -> u8 {
        0x44
    }

    fn start(&mut self, read: bool) {
        self.n = 0;
        if read {
            self.at = 0;
        }
    }

    fn write(&mut self, b: u8) -> bool {
        if self.n < 2 {
            self.cmd[self.n] = b;
        }
        self.n += 1;
        if self.n == 2 {
            match self.cmd {
                // The high repeatability measurement in all its forms, and "fetch the last one".
                [0x24, _] | [0x2C, _] | [0x20..=0x23, _] | [0x27, _] | [0xE0, 0x00] => {
                    let t = self.env.temperature + self.noise.normal() * 0.03;
                    let h = (self.env.humidity + self.noise.normal() * 0.15).clamp(0.0, 100.0);
                    let t = (((t + 45.0) / 175.0).clamp(0.0, 1.0) * 65535.0).round() as u16;
                    let h = (h / 100.0 * 65535.0).round() as u16;
                    for (i, v) in [t, h].iter().enumerate() {
                        let b = v.to_be_bytes();
                        self.out[i * 3..i * 3 + 3].copy_from_slice(&[b[0], b[1], crc8(&b, 0xFF, 0x31)]);
                    }
                }
                [0xF3, 0x2D] => self.out = [0, 0, crc8(&[0, 0], 0xFF, 0x31), 0xff, 0xff, 0xff],
                _ => {}
            }
        }
        true
    }

    fn read(&mut self) -> u8 {
        let v = self.out.get(self.at).copied().unwrap_or(0xff);
        self.at += 1;
        v
    }

    fn step(&mut self, env: &Env, _dt: f64) {
        self.env = *env;
    }
}

/// Rohm BH1750 light meter: one command byte, two bytes back.
#[derive(Default)]
pub struct Bh1750 {
    mode: u8,
    low: Option<u8>,
    light: f64,
}

impl I2cDevice for Bh1750 {
    fn addr(&self) -> u8 {
        0x23
    }

    fn start(&mut self, _read: bool) {
        self.low = None;
    }

    fn write(&mut self, b: u8) -> bool {
        self.mode = b;
        true
    }

    fn read(&mut self) -> u8 {
        if let Some(v) = self.low.take() {
            return v;
        }
        let on = matches!(self.mode, 0x10..=0x13 | 0x20..=0x23);
        let fine = if self.mode & 3 == 1 { 2.0 } else { 1.0 };
        let v = if on { (self.light * 1.2 * fine).clamp(0.0, 65535.0) as u16 } else { 0 };
        self.low = Some(v as u8);
        (v >> 8) as u8
    }

    fn step(&mut self, env: &Env, _dt: f64) {
        self.light = env.light;
    }

    fn power_on(&mut self) {
        self.mode = 0;
    }
}

/// Melexis MLX90614: the temperature of what it points at, without touching it.
pub struct Mlx90614 {
    reg: u8,
    out: [u8; 3],
    at: usize,
    env: Env,
    noise: Noise,
}

impl Mlx90614 {
    pub fn new(seed: u64) -> Self {
        Self { reg: 0, out: [0xff; 3], at: 0, env: Env::default(), noise: Noise::new(seed) }
    }
}

impl I2cDevice for Mlx90614 {
    fn addr(&self) -> u8 {
        0x5A
    }

    fn start(&mut self, read: bool) {
        if !read {
            return;
        }
        self.at = 0;
        let c = match self.reg {
            0x06 => self.env.temperature,
            0x07 => self.env.target,
            _ => {
                self.out = [0xff; 3];
                return;
            }
        };
        let v = (((c + self.noise.normal() * 0.04) + 273.15) * 50.0).round() as u16;
        let [lo, hi] = v.to_le_bytes();
        let sum = crc8(&[0x5A << 1, self.reg, 0x5A << 1 | 1, lo, hi], 0, 0x07);
        self.out = [lo, hi, sum];
    }

    fn write(&mut self, b: u8) -> bool {
        self.reg = b;
        true
    }

    fn read(&mut self) -> u8 {
        let v = self.out.get(self.at).copied().unwrap_or(0xff);
        self.at += 1;
        v
    }

    fn step(&mut self, env: &Env, _dt: f64) {
        self.env = *env;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn checksums_match_the_datasheets() {
        assert_eq!(crc8(&[0xBE, 0xEF], 0xFF, 0x31), 0x92);
        assert_eq!(crc8(b"123456789", 0, 0x07), 0xF4);
    }

    #[test]
    fn sht31_reads_the_air() {
        let mut d = Sht31::new(1);
        d.step(&Env { temperature: 25.0, humidity: 60.0, ..Env::default() }, 1.0);
        d.start(false);
        d.write(0x24);
        d.write(0x00);
        d.start(true);
        let b: Vec<u8> = (0..6).map(|_| d.read()).collect();
        let t = -45.0 + 175.0 * u16::from_be_bytes([b[0], b[1]]) as f64 / 65535.0;
        let h = 100.0 * u16::from_be_bytes([b[3], b[4]]) as f64 / 65535.0;
        assert!((t - 25.0).abs() < 0.2 && (h - 60.0).abs() < 1.0, "{t} {h}");
    }

    #[test]
    fn light_and_heat() {
        let env = Env { light: 500.0, target: 36.0, ..Env::default() };
        let mut d = Bh1750::default();
        d.step(&env, 1.0);
        d.start(false);
        d.write(0x10);
        d.start(true);
        assert_eq!(u16::from_be_bytes([d.read(), d.read()]), 600);
        let mut d = Mlx90614::new(1);
        d.step(&env, 1.0);
        d.start(false);
        d.write(0x07);
        d.start(true);
        let c = u16::from_le_bytes([d.read(), d.read()]) as f64 * 0.02 - 273.15;
        assert!((c - 36.0).abs() < 0.3, "{c}");
    }
}
