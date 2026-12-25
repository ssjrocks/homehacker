//! The camera on a board with an ESP32-S3: an OV2640 behind an I2C bus of its own, whose pictures go
//! into the chip's camera port. The sketch's own driver finds it, sets it up through its registers and
//! receives whole pictures, just as from a real one. What is in them comes from the game.

use crate::devices::{I2cDevice, I2cSlot, slot};
use crate::mcu::I2cLink;
use crate::pb::{self, Out};
use std::sync::{Arc, Mutex};

const ADDRESS: u8 = 0x30;
/// Where a XIAO ESP32-S3 Sense has its camera. None of these pins comes out of the board.
const SCL: u8 = 39;
const SDA: u8 = 40;
const PCLK: u64 = 13;
const VSYNC: u64 = 38;
const HREF: u64 = 47;
const XCLK: u64 = 10;
const DATA: [u64; 8] = [15, 17, 18, 16, 14, 12, 11, 48];

/// Between two pictures, in the chip's time: 12.5 a second.
const PACE_NS: u64 = 80_000_000;
/// A sketch that hasn't taken pictures for so long isn't filming any more.
const REST_NS: u64 = 1_000_000_000;

/// How a picture goes to the chip.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
pub enum Form {
    /// Brightness for every point and colour for every pair. The driver makes grey pictures of it too.
    #[default]
    Yuv,
    Jpeg,
    /// Two bytes for the colour of every point.
    Rgb565,
}

/// What a sketch asks its camera for.
#[derive(Clone, Copy, Debug, PartialEq, Eq, Default)]
pub struct Wish {
    pub width: u32,
    pub height: u32,
    pub form: Form,
    /// Mirrored, and upside down.
    pub flip: (bool, bool),
}

/// The registers of an OV2640: two banks, the second one is the sensor's.
struct Registers {
    bank: usize,
    at: u8,
    fresh: bool,
    all: [[u8; 256]; 2],
}

impl Registers {
    fn new() -> Self {
        let mut all = [[0; 256]; 2];
        for (reg, value) in [(0x0A, 0x26), (0x0B, 0x42), (0x1C, 0x7F), (0x1D, 0xA2)] {
            all[1][reg] = value; // who it is, and who made it
        }
        Self { bank: 0, at: 0, fresh: false, all }
    }

    fn wish(&self) -> Wish {
        let [dsp, sensor] = &self.all;
        let high = dsp[0x5C] as u32;
        Wish {
            width: ((high & 3) << 8 | dsp[0x5A] as u32) * 4,
            height: ((high >> 2 & 1) << 8 | dsp[0x5B] as u32) * 4,
            form: match dsp[0xDA] {
                m if m & 0x10 != 0 => Form::Jpeg,
                m if m & 0x0C == 0x08 => Form::Rgb565,
                _ => Form::Yuv,
            },
            flip: (sensor[0x04] & 0x80 != 0, sensor[0x04] & 0x40 != 0),
        }
    }
}

struct Ov2640(Arc<Mutex<Registers>>);

impl I2cDevice for Ov2640 {
    fn addr(&self) -> u8 {
        ADDRESS
    }

    fn start(&mut self, read: bool) {
        self.0.lock().unwrap().fresh = !read;
    }

    fn write(&mut self, b: u8) -> bool {
        let mut r = self.0.lock().unwrap();
        if std::mem::take(&mut r.fresh) {
            r.at = b;
            return true;
        }
        let (bank, at) = (r.bank, r.at as usize);
        match at {
            0xFF => r.bank = (b & 1) as usize,
            0x12 if bank == 1 && b & 0x80 != 0 => {
                *r = Registers::new();
                r.bank = 1;
            }
            0x0A | 0x0B | 0x1C | 0x1D if bank == 1 => {}
            _ => r.all[bank][at] = b,
        }
        true
    }

    fn read(&mut self) -> u8 {
        let r = self.0.lock().unwrap();
        if r.at == 0xFF { r.bank as u8 } else { r.all[r.bank][r.at as usize] }
    }
}

pub struct Camera {
    registers: Arc<Mutex<Registers>>,
    slot: I2cSlot,
    capturing: bool,
    session: u64,
    /// When the chip last took pictures.
    busy: Option<u64>,
    /// When the next picture is due.
    next: u64,
    /// The picture in front of it, and the wish it answers.
    picture: Option<(Wish, Vec<u8>)>,
}

impl Camera {
    pub fn new() -> Self {
        let registers = Arc::new(Mutex::new(Registers::new()));
        let slot = slot(Ov2640(registers.clone()));
        slot.lock().unwrap().alive = true;
        Self { registers, slot, capturing: false, session: 0, busy: None, next: 0, picture: None }
    }

    pub fn link(&self) -> I2cLink {
        I2cLink { addr: ADDRESS, scl: SCL, sda: SDA, slot: self.slot.clone() }
    }

    /// Tells the emulator which pins it is on.
    pub fn claim(&self) -> Out {
        let data = DATA.iter().fold(Out::new(), |o, &p| o.raw(p));
        Out::new().int(1, PCLK).int(2, VSYNC).int(3, HREF).int(5, XCLK).bytes(6, &data.0)
    }

    /// The chip's side has changed.
    pub fn on_format(&mut self, m: &[u8]) {
        self.capturing = pb::int(m, 1) != 0;
        self.session = pb::int(m, 7);
    }

    /// Power was off: everything the driver had set up is gone.
    pub fn power_on(&mut self) {
        *self.registers.lock().unwrap() = Registers::new();
        self.on_format(&[]);
        (self.busy, self.picture) = (None, None);
    }

    /// What the sketch wants to see, while it takes pictures.
    pub fn wish(&self, now: u64) -> Option<Wish> {
        self.busy.filter(|&t| now < t + REST_NS)?;
        Some(self.registers.lock().unwrap().wish()).filter(|w| w.width > 0 && w.height > 0)
    }

    /// A new picture in front of the lens: a JPEG file, or three bytes for every point.
    pub fn show(&mut self, wish: Wish, data: Vec<u8>) {
        self.picture = Some((wish, data));
    }

    /// The frame that is due now, if there is one.
    pub fn frame(&mut self, now: u64) -> Option<Out> {
        if !self.capturing {
            return None;
        }
        self.busy = Some(now);
        let wish = self.registers.lock().unwrap().wish();
        let (made_for, data) = self.picture.as_ref()?;
        if now < self.next || *made_for != wish {
            return None;
        }
        self.next = now + PACE_NS;
        let frame = |data: &[u8]| Out::new().bytes(1, data).int(2, 1).int(3, wish.width as u64).int(4, wish.height as u64);
        let f = match wish.form {
            Form::Jpeg => frame(data),
            Form::Yuv => frame(&yuyv(data)).fixed(5, u32::from_le_bytes(*b"YUYV")),
            Form::Rgb565 => frame(&rgb565(data)).fixed(5, u32::from_le_bytes(*b"RGBP")),
        };
        Some(f.int(6, self.session))
    }
}

/// Brightness for every point, and the two colour values for every pair of them.
fn yuyv(rgb: &[u8]) -> Vec<u8> {
    let part = |p: &[u8], r: i32, g: i32, b: i32, zero: i32| {
        ((r * p[0] as i32 + g * p[1] as i32 + b * p[2] as i32) / 256 + zero).clamp(0, 255) as u8
    };
    rgb.chunks_exact(6)
        .flat_map(|two| {
            let (a, b) = two.split_at(3);
            [part(a, 77, 150, 29, 0), part(a, -43, -85, 128, 128), part(b, 77, 150, 29, 0), part(a, 128, -107, -21, 128)]
        })
        .collect()
}

/// Five bits of red, six of green and five of blue, the upper byte first.
fn rgb565(rgb: &[u8]) -> Vec<u8> {
    rgb.chunks_exact(3).flat_map(|p| [p[0] & 0xF8 | p[1] >> 5, p[1] << 3 & 0xE0 | p[2] >> 3]).collect()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_driver_finds_and_sets_up_its_sensor() {
        let c = Camera::new();
        let mut s = c.slot.lock().unwrap();
        let mut set = |reg: u8, value: u8| {
            s.dev.start(false);
            s.dev.write(reg);
            s.dev.write(value);
        };
        set(0xFF, 1);
        set(0x0A, 9); // who it is can't be changed
        set(0x04, 0x80);
        set(0xFF, 0);
        for (reg, value) in [(0x5A, 160), (0x5B, 120), (0x5C, 0), (0xDA, 0x10)] {
            set(reg, value);
        }
        set(0xFF, 1);
        s.dev.start(false);
        s.dev.write(0x0A);
        s.dev.start(true);
        assert_eq!(s.dev.read(), 0x26);
        let wish = c.registers.lock().unwrap().wish();
        assert_eq!(wish, Wish { width: 640, height: 480, form: Form::Jpeg, flip: (true, false) });
    }

    #[test]
    fn colours_in_two_bytes() {
        assert_eq!(rgb565(&[255, 0, 0, 0, 255, 0, 0, 0, 255]), [0xF8, 0, 0x07, 0xE0, 0, 0x1F]);
        assert_eq!(yuyv(&[255; 6]), [255, 128, 255, 128]);
        let red = yuyv(&[200, 40, 20, 200, 40, 20]);
        assert_eq!((red[0], red[2]), (85, 85));
        assert!(red[1] < 100 && red[3] > 200, "little blue, much red: {red:?}");
    }
}
