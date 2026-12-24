//! Sensors and displays, modelled at their registers so that real driver code works with them.

mod bmp280;
mod gps;
mod mpu6050;
mod ssd1306;

pub use bmp280::Bmp280;
pub use gps::Gps;
pub use mpu6050::Mpu6050;
pub use ssd1306::Ssd1306;

use std::sync::{Arc, Mutex};

/// What the world does to a board: the sensors read this.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Env {
    /// Metres above the workshop floor.
    pub altitude: f64,
    pub temperature: f64,
    /// What an accelerometer feels, in g, in the board's own axes (x along the columns, y along
    /// the rows, z out of the component side). At rest on a table: (0, 0, 1).
    pub accel: [f64; 3],
    /// Turn rate in degrees a second, same axes.
    pub gyro: [f64; 3],
    /// Metres east and north of the workshop.
    pub east: f64,
    pub north: f64,
    pub speed: f64,
    pub heading: f64,
    /// Seconds since midnight UTC.
    pub clock: f64,
    /// A GPS needs a view of the sky.
    pub sky: bool,
}

impl Default for Env {
    fn default() -> Self {
        Self {
            altitude: 0.0,
            temperature: 21.0,
            accel: [0.0, 0.0, 1.0],
            gyro: [0.0; 3],
            east: 0.0,
            north: 0.0,
            speed: 0.0,
            heading: 0.0,
            clock: 12.0 * 3600.0,
            sky: true,
        }
    }
}

/// Air pressure in pascals at a height above the workshop (itself 60 m above the sea), from the
/// standard atmosphere.
pub fn pressure(altitude: f64) -> f64 {
    101_325.0 * (1.0 - 2.25577e-5 * (altitude + 60.0)).max(0.0).powf(5.25588)
}

/// Byte-level I2C slave.
pub trait I2cDevice: Send {
    fn addr(&self) -> u8;
    fn start(&mut self, read: bool);
    /// Returns whether the byte is acknowledged.
    fn write(&mut self, b: u8) -> bool;
    fn read(&mut self) -> u8;
    fn stop(&mut self) {}
    fn step(&mut self, _env: &Env, _dt: f64) {}
    fn power_on(&mut self) {}
    /// A 128x64 one-bit picture for displays: 1024 bytes, 8 rows per byte, lowest bit on top.
    fn frame(&self) -> Option<Vec<u8>> {
        None
    }
}

pub struct I2cPart {
    pub dev: Box<dyn I2cDevice>,
    /// Powered well enough to answer.
    pub alive: bool,
}

pub type I2cSlot = Arc<Mutex<I2cPart>>;

pub fn slot(dev: impl I2cDevice + 'static) -> I2cSlot {
    Arc::new(Mutex::new(I2cPart { dev: Box::new(dev), alive: false }))
}

/// Small repeatable noise source for the sensors.
#[derive(Clone)]
pub struct Noise(u64);

impl Noise {
    pub fn new(seed: u64) -> Self {
        Self(seed.wrapping_mul(0x9E37_79B9_7F4A_7C15) | 1)
    }

    pub fn uniform(&mut self) -> f64 {
        self.0 ^= self.0 << 13;
        self.0 ^= self.0 >> 7;
        self.0 ^= self.0 << 17;
        (self.0 >> 11) as f64 / (1u64 << 53) as f64
    }

    /// Roughly normal, standard deviation 1.
    pub fn normal(&mut self) -> f64 {
        (0..6).map(|_| self.uniform()).sum::<f64>() * 1.414 - 4.243
    }
}
