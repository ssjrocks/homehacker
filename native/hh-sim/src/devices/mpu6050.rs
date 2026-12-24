//! InvenSense MPU-6050 accelerometer and gyro.

use super::{Env, I2cDevice, Noise};

pub struct Mpu6050 {
    reg: [u8; 128],
    ptr: u8,
    first: bool,
    noise: Noise,
    env: Env,
    /// Low-pass filtered readings, as the chip's DLPF gives.
    accel: [f64; 3],
    gyro: [f64; 3],
    /// Every chip has its own offset; sketches have to calibrate it out.
    bias: [f64; 3],
}

impl Mpu6050 {
    pub fn new(seed: u64) -> Self {
        let mut noise = Noise::new(seed);
        let bias = [0; 3].map(|_| noise.normal() * 1.5);
        let mut d = Self {
            reg: [0; 128],
            ptr: 0,
            first: true,
            noise,
            env: Env::default(),
            accel: [0.0, 0.0, 1.0],
            gyro: [0.0; 3],
            bias,
        };
        d.power_on();
        d
    }

    fn sample(&mut self) {
        if self.reg[0x6B] & 0x40 != 0 {
            return; // asleep: the data registers keep their last values
        }
        let accel_lsb = 16384.0 / (1 << ((self.reg[0x1C] >> 3) & 3)) as f64;
        let gyro_lsb = 131.0 / (1 << ((self.reg[0x1B] >> 3) & 3)) as f64;
        let mut put = |at: usize, v: f64| {
            let b = (v.round().clamp(-32768.0, 32767.0) as i16).to_be_bytes();
            self.reg[at] = b[0];
            self.reg[at + 1] = b[1];
        };
        for i in 0..3 {
            put(0x3B + i * 2, (self.accel[i] + self.noise.normal() * 0.004) * accel_lsb);
            put(0x43 + i * 2, (self.gyro[i] + self.bias[i] + self.noise.normal() * 0.05) * gyro_lsb);
        }
        put(0x41, (self.env.temperature + 2.0 - 36.53) * 340.0);
    }
}

impl I2cDevice for Mpu6050 {
    fn addr(&self) -> u8 {
        0x68
    }

    fn power_on(&mut self) {
        self.reg = [0; 128];
        self.reg[0x75] = 0x68;
        self.reg[0x6B] = 0x40; // the real chip wakes up asleep
    }

    fn start(&mut self, read: bool) {
        self.first = true;
        if read && (0x3B..=0x48).contains(&self.ptr) {
            self.sample();
        }
    }

    fn write(&mut self, b: u8) -> bool {
        if self.first {
            self.ptr = b & 0x7f;
            self.first = false;
            return true;
        }
        match self.ptr {
            0x6B if b & 0x80 != 0 => self.power_on(),
            0x19..=0x1C | 0x23..=0x38 | 0x6A..=0x6C => self.reg[self.ptr as usize] = b,
            _ => {}
        }
        self.ptr = (self.ptr + 1) & 0x7f;
        true
    }

    fn read(&mut self) -> u8 {
        let v = self.reg[self.ptr as usize];
        self.ptr = (self.ptr + 1) & 0x7f;
        v
    }

    fn step(&mut self, env: &Env, dt: f64) {
        // DLPF_CFG 0 to 6: accelerometer bandwidth in hertz.
        let hz = [260.0, 184.0, 94.0, 44.0, 21.0, 10.0, 5.0, 260.0][(self.reg[0x1A] & 7) as usize];
        let k = 1.0 - (-dt * hz * std::f64::consts::TAU).exp();
        for i in 0..3 {
            self.accel[i] += (env.accel[i] - self.accel[i]) * k;
            self.gyro[i] += (env.gyro[i] - self.gyro[i]) * k;
        }
        self.env = *env;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn read_accel(d: &mut Mpu6050) -> [i16; 3] {
        d.start(false);
        d.write(0x3B);
        d.start(true);
        let b: Vec<u8> = (0..6).map(|_| d.read()).collect();
        [0, 2, 4].map(|i| i16::from_be_bytes([b[i], b[i + 1]]))
    }

    #[test]
    fn asleep_until_woken_then_reads_one_g() {
        let mut d = Mpu6050::new(3);
        assert_eq!(read_accel(&mut d), [0; 3]);
        d.start(false);
        d.write(0x6B);
        d.write(0);
        assert!((read_accel(&mut d)[2] - 16384).abs() < 500);
    }

    #[test]
    fn clips_at_its_range() {
        let mut d = Mpu6050::new(3);
        d.start(false);
        d.write(0x6B);
        d.write(0);
        d.step(&Env { accel: [0.0, 40.0, 0.0], ..Env::default() }, 1.0);
        assert_eq!(read_accel(&mut d)[1], 32767);
        d.start(false);
        d.write(0x1C);
        d.write(0x18); // +-16 g still isn't enough for a water rocket's kick
        assert_eq!(read_accel(&mut d)[1], 32767);
    }
}
