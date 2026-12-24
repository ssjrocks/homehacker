//! I2C parts with registers of 16 bits or a clock's: compass, ADC, current meter, real-time clock.

use super::{Env, I2cDevice, Noise};

/// Honeywell HMC5883L compass.
pub struct Hmc5883 {
    reg: [u8; 13],
    ptr: u8,
    first: bool,
    field: [f64; 3],
    noise: Noise,
}

impl Hmc5883 {
    pub fn new(seed: u64) -> Self {
        let mut d = Self { reg: [0; 13], ptr: 0, first: true, field: [0.0; 3], noise: Noise::new(seed) };
        d.power_on();
        d
    }
}

impl I2cDevice for Hmc5883 {
    fn addr(&self) -> u8 {
        0x1E
    }

    fn power_on(&mut self) {
        self.reg = [0x10, 0x20, 0x01, 0, 0, 0, 0, 0, 0, 1, b'H', b'4', b'3'];
    }

    fn start(&mut self, read: bool) {
        self.first = true;
        // Mode 0 measures all the time, 1 once; 2 and 3 are off.
        if read && self.reg[2] & 3 < 2 {
            let gain = [1370.0, 1090.0, 820.0, 660.0, 440.0, 390.0, 330.0, 230.0][(self.reg[1] >> 5) as usize];
            for (at, axis) in [(3, 0), (5, 2), (7, 1)] {
                // The world's field is in microtesla; 100 of them make a gauss.
                let v = self.field[axis] / 100.0 * gain + self.noise.normal() * 1.5;
                self.reg[at..at + 2].copy_from_slice(&(v.round().clamp(-2048.0, 2047.0) as i16).to_be_bytes());
            }
        }
    }

    fn write(&mut self, b: u8) -> bool {
        if self.first {
            self.ptr = b;
            self.first = false;
        } else {
            if self.ptr < 3 {
                self.reg[self.ptr as usize] = b;
            }
            self.ptr += 1;
        }
        true
    }

    fn read(&mut self) -> u8 {
        let v = self.reg.get(self.ptr as usize).copied().unwrap_or(0);
        self.ptr = if self.ptr >= 8 && self.ptr < 9 { 3 } else { (self.ptr + 1) % 13 };
        v
    }

    fn step(&mut self, env: &Env, _dt: f64) {
        self.field = env.mag;
    }
}

/// The two-byte registers both TI chips use: a pointer byte, then high byte first.
#[derive(Default)]
struct Words {
    ptr: u8,
    n: u8,
    high: u8,
}

impl Words {
    /// The register and value, once both bytes are in.
    fn write(&mut self, b: u8) -> Option<(u8, u16)> {
        self.n = self.n.saturating_add(1);
        match self.n {
            1 => self.ptr = b,
            2 => self.high = b,
            3 => return Some((self.ptr, u16::from_be_bytes([self.high, b]))),
            _ => {}
        }
        None
    }

    fn read(&mut self, v: u16) -> u8 {
        self.n += 1;
        if self.n % 2 == 1 { (v >> 8) as u8 } else { v as u8 }
    }
}

/// TI ADS1115: four analog inputs at 16 bits.
pub struct Ads1115 {
    w: Words,
    config: u16,
    limits: [u16; 2],
    volts: [f64; 4],
    supply: f64,
    noise: Noise,
}

impl Ads1115 {
    pub fn new(seed: u64) -> Self {
        Self {
            w: Words::default(),
            config: 0x8583,
            limits: [0x8000, 0x7FFF],
            volts: [0.0; 4],
            supply: 0.0,
            noise: Noise::new(seed),
        }
    }
}

impl I2cDevice for Ads1115 {
    fn addr(&self) -> u8 {
        0x48
    }

    fn power_on(&mut self) {
        self.config = 0x8583;
    }

    fn start(&mut self, _read: bool) {
        self.w.n = 0;
    }

    fn write(&mut self, b: u8) -> bool {
        match self.w.write(b) {
            Some((1, v)) => self.config = v | 0x8000, // the conversion is done by the time you look
            Some((r @ 2..=3, v)) => self.limits[r as usize - 2] = v,
            _ => {}
        }
        true
    }

    fn read(&mut self) -> u8 {
        let v = match self.w.ptr {
            0 => {
                let a = self.volts.map(|v| v.clamp(-0.3, self.supply + 0.3));
                let v = match self.config >> 12 & 7 {
                    0 => a[0] - a[1],
                    1 => a[0] - a[3],
                    2 => a[1] - a[3],
                    3 => a[2] - a[3],
                    n => a[n as usize - 4],
                };
                let full = [6.144, 4.096, 2.048, 1.024, 0.512, 0.256, 0.256, 0.256][(self.config >> 9 & 7) as usize];
                let noise = if self.w.n % 2 == 0 { self.noise.normal() * 0.6 } else { 0.0 };
                (v / full * 32768.0 + noise).round().clamp(-32768.0, 32767.0) as i16 as u16
            }
            1 => self.config,
            r => self.limits[(r as usize - 2).min(1)],
        };
        self.w.read(v)
    }

    /// A0 to A3, then its supply.
    fn analog(&mut self, volts: &[f64]) {
        self.volts.copy_from_slice(&volts[..4]);
        self.supply = volts[4];
    }
}

/// TI INA219: current through its 0.1 ohm shunt, and the voltage behind it.
pub struct Ina219 {
    w: Words,
    config: u16,
    calibration: u16,
    amps: f64,
    bus: f64,
    noise: Noise,
}

impl Ina219 {
    pub fn new(seed: u64) -> Self {
        Self { w: Words::default(), config: 0x399F, calibration: 0, amps: 0.0, bus: 0.0, noise: Noise::new(seed) }
    }
}

impl I2cDevice for Ina219 {
    fn addr(&self) -> u8 {
        0x40
    }

    fn power_on(&mut self) {
        (self.config, self.calibration) = (0x399F, 0);
    }

    fn start(&mut self, _read: bool) {
        self.w.n = 0;
    }

    fn write(&mut self, b: u8) -> bool {
        match self.w.write(b) {
            Some((0, v)) if v & 0x8000 != 0 => self.power_on(),
            Some((0, v)) => self.config = v,
            Some((5, v)) => self.calibration = v & !1,
            _ => {}
        }
        true
    }

    fn read(&mut self) -> u8 {
        let limit = [4000.0, 8000.0, 16000.0, 32000.0][(self.config >> 11 & 3) as usize];
        let shunt = (self.amps * 0.1 / 10e-6).round().clamp(-limit, limit);
        let bus = (self.bus / 0.004).round().clamp(0.0, 8191.0);
        let current = (shunt * self.calibration as f64 / 4096.0).clamp(-32768.0, 32767.0);
        let v = match self.w.ptr {
            0 => self.config,
            1 => shunt as i16 as u16,
            2 => (bus as u16) << 3 | 2,
            3 => (current * bus / 5000.0).abs() as u16,
            4 => current as i16 as u16,
            _ => self.calibration,
        };
        self.w.read(v)
    }

    /// Amps through the shunt, and volts from its far side to ground.
    fn analog(&mut self, v: &[f64]) {
        self.amps = v[0] + self.noise.normal() * 5e-5;
        self.bus = v[1];
    }
}

/// Maxim DS3231 real-time clock. Its coin cell keeps it going, so it knows the time from the start.
pub struct Ds3231 {
    ptr: u8,
    first: bool,
    regs: [u8; 0x13],
    /// Seconds a sketch moved the clock by.
    offset: f64,
    set: bool,
    env: Env,
}

/// Days from 2000-01-01 to a date, and back. The chip knows no centuries either.
fn days(y: i64, m: i64, d: i64) -> i64 {
    let (y, m) = if m > 2 { (y, m - 3) } else { (y - 1, m + 9) };
    y * 365 + y.div_euclid(4) + (m * 153 + 2) / 5 + d - 1 + 60
}

fn date(mut n: i64) -> (i64, i64, i64) {
    let mut y = 0;
    let long = |y: i64| if y % 4 == 0 { 366 } else { 365 };
    while n >= long(y) {
        n -= long(y);
        y += 1;
    }
    let mut m = 1;
    loop {
        let len = match m {
            2 if y % 4 == 0 => 29,
            2 => 28,
            4 | 6 | 9 | 11 => 30,
            _ => 31,
        };
        if n < len {
            return (y, m, n + 1);
        }
        n -= len;
        m += 1;
    }
}

/// The game's first day, the same one the GPS reports.
const FIRST_DAY: (i64, i64, i64) = (26, 12, 24);

fn bcd(v: i64) -> u8 {
    (v / 10 << 4 | v % 10) as u8
}

fn from_bcd(b: u8) -> i64 {
    (b >> 4) as i64 * 10 + (b & 15) as i64
}

impl Ds3231 {
    #[allow(clippy::new_without_default)]
    pub fn new() -> Self {
        let mut regs = [0; 0x13];
        regs[0x0E] = 0x1C;
        Self { ptr: 0, first: true, regs, offset: 0.0, set: false, env: Env::default() }
    }

    fn seconds(&self) -> f64 {
        days(FIRST_DAY.0, FIRST_DAY.1, FIRST_DAY.2) as f64 * 86400.0 + self.env.clock + self.offset
    }

    fn latch(&mut self) {
        let t = self.seconds().max(0.0) as i64;
        let (y, m, d) = date(t / 86400);
        let s = t % 86400;
        // 2000-01-01 was a Saturday, day 7 when Sunday is 1.
        let week = (t / 86400 + 6) % 7 + 1;
        self.regs[..7].copy_from_slice(&[
            bcd(s % 60), bcd(s / 60 % 60), bcd(s / 3600), week as u8, bcd(d), bcd(m), bcd(y % 100),
        ]);
        let c = (self.env.temperature * 4.0).round() as i16;
        self.regs[0x11] = (c >> 2) as u8;
        self.regs[0x12] = (c << 6) as u8;
    }

    /// Takes over the time a sketch wrote.
    fn apply(&mut self) {
        let r = self.regs;
        let hour = if r[2] & 0x40 != 0 {
            from_bcd(r[2] & 0x1F) % 12 + if r[2] & 0x20 != 0 { 12 } else { 0 }
        } else {
            from_bcd(r[2] & 0x3F)
        };
        let day = days(from_bcd(r[6]), from_bcd(r[5] & 0x1F).max(1), from_bcd(r[4]).max(1));
        let t = day * 86400 + hour * 3600 + from_bcd(r[1]) * 60 + from_bcd(r[0]);
        self.offset += t as f64 - self.seconds();
        self.set = false;
    }
}

impl I2cDevice for Ds3231 {
    fn addr(&self) -> u8 {
        0x68
    }

    fn start(&mut self, read: bool) {
        self.first = true;
        if self.set {
            self.apply();
        }
        if read || self.ptr == 0 {
            self.latch();
        }
    }

    fn write(&mut self, b: u8) -> bool {
        if self.first {
            self.ptr = b;
            self.first = false;
            self.latch();
            return true;
        }
        if let Some(r) = self.regs.get_mut(self.ptr as usize) {
            *r = b;
            self.set |= self.ptr < 7;
        }
        self.ptr = (self.ptr + 1) % 0x13;
        true
    }

    fn read(&mut self) -> u8 {
        let v = self.regs[self.ptr as usize % 0x13];
        self.ptr = (self.ptr + 1) % 0x13;
        v
    }

    fn stop(&mut self) {
        if self.set {
            self.apply();
        }
    }

    fn step(&mut self, env: &Env, _dt: f64) {
        self.env = *env;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn read(d: &mut dyn I2cDevice, reg: u8, n: usize) -> Vec<u8> {
        d.start(false);
        d.write(reg);
        d.start(true);
        (0..n).map(|_| d.read()).collect()
    }

    fn write(d: &mut dyn I2cDevice, bytes: &[u8]) {
        d.start(false);
        bytes.iter().for_each(|&b| {
            d.write(b);
        });
        d.stop();
    }

    #[test]
    fn compass_knows_north() {
        let mut d = Hmc5883::new(1);
        write(&mut d, &[2, 0]);
        d.step(&Env { mag: [20.0, 0.0, -40.0], ..Env::default() }, 1.0);
        assert_eq!(read(&mut d, 10, 3), b"H43");
        let b = read(&mut d, 3, 6);
        let v: Vec<i16> = b.chunks(2).map(|c| i16::from_be_bytes([c[0], c[1]])).collect();
        assert!((v[0] - 218).abs() < 12 && (v[1] + 436).abs() < 12 && v[2].abs() < 12, "x, z, y: {v:?}");
    }

    #[test]
    fn adc_reads_its_inputs() {
        let mut d = Ads1115::new(1);
        d.analog(&[1.0, 2.5, 0.0, 0.0, 3.3]);
        write(&mut d, &[1, 0xD3, 0x83]); // A1, 4.096 V full scale, one shot
        assert_eq!(read(&mut d, 1, 1)[0] & 0x80, 0x80, "ready");
        let b = read(&mut d, 0, 2);
        let v = i16::from_be_bytes([b[0], b[1]]) as f64 * 4.096 / 32768.0;
        assert!((v - 2.5).abs() < 0.001, "{v}");
    }

    #[test]
    fn current_meter_as_its_library_uses_it() {
        let mut d = Ina219::new(1);
        d.analog(&[0.25, 3.7]);
        write(&mut d, &[5, 0x10, 0x00]); // 4096: 0.1 mA a step
        let ma = i16::from_be_bytes(read(&mut d, 4, 2).try_into().unwrap()) as f64 / 10.0;
        assert!((ma - 250.0).abs() < 1.0, "{ma}");
        let bus = (u16::from_be_bytes(read(&mut d, 2, 2).try_into().unwrap()) >> 3) as f64 * 0.004;
        assert!((bus - 3.7).abs() < 0.005, "{bus}");
        let mw = u16::from_be_bytes(read(&mut d, 3, 2).try_into().unwrap()) as f64 * 2.0;
        assert!((mw - 925.0).abs() < 5.0, "{mw}");
    }

    #[test]
    fn clock_tells_and_takes_the_time() {
        let mut d = Ds3231::new();
        d.step(&Env { clock: 45_296.0, ..Env::default() }, 1.0);
        // 2026-12-24 was a Thursday.
        assert_eq!(read(&mut d, 0, 7), [0x56, 0x34, 0x12, 5, 0x24, 0x12, 0x26]);
        write(&mut d, &[0, 0x00, 0x59, 0x23, 1, 0x28, 0x02, 0x28]);
        d.step(&Env { clock: 45_296.0 + 61.0, ..Env::default() }, 1.0);
        assert_eq!(read(&mut d, 0, 7)[..3], [0x01, 0x00, 0x00]);
        assert_eq!(read(&mut d, 4, 3), [0x29, 0x02, 0x28], "2028 is a leap year");
    }
}
