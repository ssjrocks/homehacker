//! Bosch BMP280 barometer. The trimming values are the datasheet's worked example (section 3.12);
//! raw readings come from running its compensation formula backwards.

use super::{Env, I2cDevice, Noise, pressure};

const T: [f64; 3] = [27504.0, 26435.0, -1000.0];
const P: [f64; 9] = [36477.0, -10685.0, 3024.0, 2855.0, 140.0, -7.0, 15500.0, -14600.0, 6000.0];

pub struct Bmp280 {
    reg: [u8; 256],
    ptr: u8,
    /// Writes alternate register address and value.
    expect_value: bool,
    noise: Noise,
    pressure: f64,
    temperature: f64,
}

/// Datasheet compensation, floating point version: raw counts to t_fine and degrees.
fn temperature(raw: f64) -> (f64, f64) {
    let v1 = (raw / 16384.0 - T[0] / 1024.0) * T[1];
    let d = raw / 131072.0 - T[0] / 8192.0;
    let fine = v1 + d * d * T[2];
    (fine, fine / 5120.0)
}

fn pascals(raw: f64, t_fine: f64) -> f64 {
    let mut v1 = t_fine / 2.0 - 64000.0;
    let mut v2 = v1 * v1 * P[5] / 32768.0;
    v2 += v1 * P[4] * 2.0;
    v2 = v2 / 4.0 + P[3] * 65536.0;
    v1 = (P[2] * v1 * v1 / 524288.0 + P[1] * v1) / 524288.0;
    v1 = (1.0 + v1 / 32768.0) * P[0];
    let mut p = 1048576.0 - raw;
    p = (p - v2 / 4096.0) * 6250.0 / v1;
    let a = P[8] * p * p / 2147483648.0;
    let b = p * P[7] / 32768.0;
    p + (a + b + P[6]) / 16.0
}

/// Finds the raw count that a falling or rising formula turns into `want`.
fn invert(want: f64, f: impl Fn(f64) -> f64) -> u32 {
    let (mut lo, mut hi) = (0.0, 1048575.0);
    let rising = f(hi) > f(lo);
    for _ in 0..32 {
        let mid = (lo + hi) / 2.0;
        if (f(mid) < want) == rising { lo = mid } else { hi = mid }
    }
    ((lo + hi) / 2.0).round() as u32
}

impl Bmp280 {
    pub fn new(seed: u64) -> Self {
        let mut d = Self {
            reg: [0; 256],
            ptr: 0,
            expect_value: false,
            noise: Noise::new(seed),
            pressure: pressure(0.0),
            temperature: 21.0,
        };
        d.power_on();
        d
    }

    fn convert(&mut self) {
        let ctrl = self.reg[0xF4];
        let (osrs_t, osrs_p) = (ctrl >> 5, (ctrl >> 2) & 7);
        // Skipped measurements read 0x80000, as the datasheet says.
        let mut raw_t = 0x80000;
        let mut raw_p = 0x80000;
        if osrs_t != 0 {
            let t = self.temperature + self.noise.normal() * 0.005;
            raw_t = invert(t, |r| temperature(r).1);
        }
        if osrs_p != 0 && osrs_t != 0 {
            // Noise falls with oversampling: about 3 Pa RMS at x1, 1 Pa at x16.
            let rms = 3.3 / (1u32 << (osrs_p - 1).min(4)) as f64;
            let p = self.pressure + self.noise.normal() * rms.max(0.8);
            let fine = temperature(raw_t as f64).0;
            raw_p = invert(p, |r| pascals(r, fine));
        }
        for (at, raw) in [(0xF7, raw_p), (0xFA, raw_t)] {
            self.reg[at] = (raw >> 12) as u8;
            self.reg[at + 1] = (raw >> 4) as u8;
            self.reg[at + 2] = (raw << 4) as u8;
        }
    }
}

impl I2cDevice for Bmp280 {
    fn addr(&self) -> u8 {
        0x76
    }

    fn power_on(&mut self) {
        self.reg = [0; 256];
        self.reg[0xD0] = 0x58;
        for (i, v) in T.iter().chain(P.iter()).enumerate() {
            let b = (*v as i32 as u16).to_le_bytes();
            self.reg[0x88 + i * 2] = b[0];
            self.reg[0x89 + i * 2] = b[1];
        }
        self.reg[0xF7] = 0x80;
        self.reg[0xFA] = 0x80;
    }

    fn start(&mut self, read: bool) {
        self.expect_value = false;
        // Reading the first data register latches a fresh conversion, unless the chip sleeps.
        if read && (0xF7..=0xFC).contains(&self.ptr) && self.reg[0xF4] & 3 != 0 {
            self.convert();
            if self.reg[0xF4] & 3 != 3 {
                self.reg[0xF4] &= !3; // forced mode: one shot, then sleep
            }
        }
    }

    fn write(&mut self, b: u8) -> bool {
        if self.expect_value {
            match self.ptr {
                0xF4 | 0xF5 => self.reg[self.ptr as usize] = b,
                0xE0 if b == 0xB6 => self.power_on(),
                _ => {}
            }
            self.expect_value = false;
        } else {
            self.ptr = b;
            self.expect_value = true;
        }
        true
    }

    fn read(&mut self) -> u8 {
        let v = self.reg[self.ptr as usize];
        self.ptr = self.ptr.wrapping_add(1);
        v
    }

    fn step(&mut self, env: &Env, dt: f64) {
        self.pressure = pressure(env.altitude);
        // The can around the sensor takes a few seconds to follow the air.
        self.temperature += (env.temperature - self.temperature) * (dt / 3.0).min(1.0);
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn compensation_matches_the_datasheet_example() {
        // Datasheet 3.12: UT 519888, UP 415148 give 25.08 C and 100653.27 Pa.
        let (fine, t) = temperature(519888.0);
        assert!((t - 25.08).abs() < 0.005, "{t}");
        assert!((pascals(415148.0, fine) - 100653.27).abs() < 0.1);
    }

    #[test]
    fn a_driver_reads_the_height_back() {
        let mut d = Bmp280::new(1);
        d.start(false);
        for b in [0xF4, 0x57] {
            d.write(b);
        }
        d.step(&Env { altitude: 50.0, ..Env::default() }, 60.0);
        d.start(false);
        d.write(0xF7);
        d.start(true);
        let r: Vec<u32> = (0..6).map(|_| d.read() as u32).collect();
        let raw = |i: usize| (r[i] << 12 | r[i + 1] << 4 | r[i + 2] >> 4) as f64;
        let (fine, t) = temperature(raw(3));
        let p = pascals(raw(0), fine);
        assert!((t - 21.0).abs() < 0.05, "{t}");
        assert!((p - pressure(50.0)).abs() < 5.0, "{p}");
    }
}
