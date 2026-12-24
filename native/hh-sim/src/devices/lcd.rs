//! A 16x2 character display (HD44780) behind an I2C backpack (PCF8574), the way most hobby LCDs
//! come. The backpack only sets eight wires; the display reads half bytes when E falls.

use super::I2cDevice;

const COLS: usize = 16;
/// Pixels of the picture: six for each letter with its gap, nine for each line.
pub const LCD_SIZE: (usize, usize) = (COLS * 6, 18);

pub struct Lcd1602 {
    wires: u8,
    /// Four-wire mode, and the first half of a byte in it.
    four: bool,
    half: Option<u8>,
    ram: [u8; 128],
    /// The eight letters a sketch can draw itself, a row of pixels in each byte.
    own: [u8; 64],
    at: u8,
    in_own: bool,
    on: bool,
    cursor: bool,
    backwards: bool,
    shift: usize,
}

impl Lcd1602 {
    #[allow(clippy::new_without_default)]
    pub fn new() -> Self {
        Self {
            wires: 0,
            four: false,
            half: None,
            ram: [b' '; 128],
            own: [0; 64],
            at: 0,
            in_own: false,
            on: false,
            cursor: false,
            backwards: false,
            shift: 0,
        }
    }

    fn command(&mut self, c: u8) {
        match c {
            0x80.. => (self.at, self.in_own) = (c & 0x7f, false),
            0x40.. => (self.at, self.in_own) = (c & 0x3f, true),
            0x20.. => {
                self.four = c & 0x10 == 0;
                self.half = None;
            }
            0x18 => self.shift = (self.shift + 1) % 40,
            0x1C => self.shift = (self.shift + 39) % 40,
            0x10 => self.step(true),
            0x14 => self.step(false),
            0x08..=0x0F => (self.on, self.cursor) = (c & 4 != 0, c & 2 != 0),
            0x04..=0x07 => self.backwards = c & 2 == 0,
            0x02 | 0x03 => (self.at, self.shift, self.in_own) = (0, 0, false),
            0x01 => {
                self.ram.fill(b' ');
                (self.at, self.shift, self.in_own, self.backwards) = (0, 0, false, false);
            }
            _ => {}
        }
    }

    fn step(&mut self, back: bool) {
        // The lines are 40 letters long, at 0 and 0x40.
        self.at = match (self.at & 0x7f, back) {
            (0x27, false) => 0x40,
            (0x67, false) => 0,
            (0x40, true) => 0x27,
            (0, true) => 0x67,
            (a, false) => a + 1,
            (a, true) => a - 1,
        };
    }

    fn byte(&mut self, b: u8) {
        if self.wires & 1 == 0 {
            self.command(b);
        } else if self.in_own {
            self.own[self.at as usize & 63] = b;
            self.at = (self.at + 1) & 63;
        } else {
            self.ram[self.at as usize & 127] = b;
            self.step(self.backwards);
        }
    }

    fn pixel(&self, letter: u8, x: usize, y: usize) -> bool {
        match letter {
            0..=15 => self.own[(letter as usize & 7) * 8 + y] >> (4 - x) & 1 == 1,
            0xDF => [0u8, 7, 5, 7, 0][x] >> y & 1 == 1, // the degree sign
            0xFF => true,
            0x20..=0x7F => FONT[letter as usize - 32][x] >> y & 1 == 1,
            _ => false,
        }
    }
}

impl I2cDevice for Lcd1602 {
    fn addr(&self) -> u8 {
        0x27
    }

    fn power_on(&mut self) {
        *self = Self::new();
    }

    fn start(&mut self, _read: bool) {}

    fn write(&mut self, b: u8) -> bool {
        let falls = self.wires & 4 != 0 && b & 4 == 0;
        if falls && self.wires & 2 == 0 {
            let nibble = self.wires & 0xF0;
            if !self.four {
                self.byte(nibble); // the low wires aren't connected
            } else if let Some(high) = self.half.take() {
                self.byte(high | nibble >> 4);
            } else {
                self.half = Some(nibble);
            }
        }
        self.wires = b;
        true
    }

    fn read(&mut self) -> u8 {
        // Never busy.
        self.wires & 0x0F
    }

    /// The glass as a picture of LCD_SIZE pixels, red, green and blue.
    fn frame(&self) -> Option<Vec<u8>> {
        let lit = self.wires & 8 != 0;
        let (back, ink) = if lit { ([22, 60, 225], [235, 242, 255]) } else { ([9, 15, 48], [22, 30, 70]) };
        let (w, h) = LCD_SIZE;
        let mut out = Vec::with_capacity(w * h * 3);
        for y in 0..h {
            for x in 0..w {
                let (line, row, col, dot) = (y / 9, y % 9, x / 6, x % 6);
                let at = line * 0x40 + (col + self.shift) % 40;
                let mut on = row < 8 && dot < 5 && self.pixel(self.ram[at], dot, row);
                on |= self.cursor && !self.in_own && at == self.at as usize && row == 7 && dot < 5;
                out.extend(if on && self.on { ink } else { back });
            }
        }
        Some(out)
    }
}

/// 5x7 letters from space on, a column in each byte, lowest bit on top. The last two are the
/// arrows this display has in place of a tilde.
#[rustfmt::skip]
const FONT: [[u8; 5]; 96] = [
    [0,0,0,0,0], [0,0,0x5F,0,0], [0,7,0,7,0], [0x14,0x7F,0x14,0x7F,0x14], [0x24,0x2A,0x7F,0x2A,0x12],
    [0x23,0x13,8,0x64,0x62], [0x36,0x49,0x56,0x20,0x50], [0,8,7,3,0], [0,0x1C,0x22,0x41,0], [0,0x41,0x22,0x1C,0],
    [0x2A,0x1C,0x7F,0x1C,0x2A], [8,8,0x3E,8,8], [0,0x50,0x30,0,0], [8,8,8,8,8], [0,0x60,0x60,0,0],
    [0x20,0x10,8,4,2], [0x3E,0x51,0x49,0x45,0x3E], [0,0x42,0x7F,0x40,0], [0x42,0x61,0x51,0x49,0x46], [0x21,0x41,0x45,0x4B,0x31],
    [0x18,0x14,0x12,0x7F,0x10], [0x27,0x45,0x45,0x45,0x39], [0x3C,0x4A,0x49,0x49,0x30], [1,0x71,9,5,3], [0x36,0x49,0x49,0x49,0x36],
    [6,0x49,0x49,0x29,0x1E], [0,0x36,0x36,0,0], [0,0x56,0x36,0,0], [0,8,0x14,0x22,0x41], [0x14,0x14,0x14,0x14,0x14],
    [0,0x41,0x22,0x14,8], [2,1,0x51,9,6], [0x32,0x49,0x79,0x41,0x3E], [0x7E,0x11,0x11,0x11,0x7E], [0x7F,0x49,0x49,0x49,0x36],
    [0x3E,0x41,0x41,0x41,0x22], [0x7F,0x41,0x41,0x22,0x1C], [0x7F,0x49,0x49,0x49,0x41], [0x7F,9,9,9,1], [0x3E,0x41,0x49,0x49,0x7A],
    [0x7F,8,8,8,0x7F], [0,0x41,0x7F,0x41,0], [0x20,0x40,0x41,0x3F,1], [0x7F,8,0x14,0x22,0x41], [0x7F,0x40,0x40,0x40,0x40],
    [0x7F,2,0x0C,2,0x7F], [0x7F,4,8,0x10,0x7F], [0x3E,0x41,0x41,0x41,0x3E], [0x7F,9,9,9,6], [0x3E,0x41,0x51,0x21,0x5E],
    [0x7F,9,0x19,0x29,0x46], [0x46,0x49,0x49,0x49,0x31], [1,1,0x7F,1,1], [0x3F,0x40,0x40,0x40,0x3F], [0x1F,0x20,0x40,0x20,0x1F],
    [0x3F,0x40,0x38,0x40,0x3F], [0x63,0x14,8,0x14,0x63], [7,8,0x70,8,7], [0x61,0x51,0x49,0x45,0x43], [0,0x7F,0x41,0x41,0],
    [2,4,8,0x10,0x20], [0,0x41,0x41,0x7F,0], [4,2,1,2,4], [0x40,0x40,0x40,0x40,0x40], [0,1,2,4,0],
    [0x20,0x54,0x54,0x54,0x78], [0x7F,0x48,0x44,0x44,0x38], [0x38,0x44,0x44,0x44,0x20], [0x38,0x44,0x44,0x48,0x7F], [0x38,0x54,0x54,0x54,0x18],
    [8,0x7E,9,1,2], [0x0C,0x52,0x52,0x52,0x3E], [0x7F,8,4,4,0x78], [0,0x44,0x7D,0x40,0], [0x20,0x40,0x44,0x3D,0],
    [0x7F,0x10,0x28,0x44,0], [0,0x41,0x7F,0x40,0], [0x7C,4,0x18,4,0x78], [0x7C,8,4,4,0x78], [0x38,0x44,0x44,0x44,0x38],
    [0x7C,0x14,0x14,0x14,8], [8,0x14,0x14,0x18,0x7C], [0x7C,8,4,4,8], [0x48,0x54,0x54,0x54,0x20], [4,0x3F,0x44,0x40,0x20],
    [0x3C,0x40,0x40,0x20,0x7C], [0x1C,0x20,0x40,0x20,0x1C], [0x3C,0x40,0x30,0x40,0x3C], [0x44,0x28,0x10,0x28,0x44], [0x0C,0x50,0x50,0x50,0x3C],
    [0x44,0x64,0x54,0x4C,0x44], [0,8,0x36,0x41,0], [0,0,0x7F,0,0], [0,0x41,0x36,8,0], [8,8,0x2A,0x1C,8], [8,0x1C,0x2A,8,8],
];

#[cfg(test)]
mod tests {
    use super::*;

    /// Sends a byte in two halves, as LiquidCrystal_I2C does.
    fn send(d: &mut Lcd1602, b: u8, rs: u8) {
        for n in [b & 0xF0, b << 4] {
            for e in [0, 4, 0] {
                d.write(n | 8 | rs | e);
            }
        }
    }

    #[test]
    fn starts_up_and_writes_as_its_library_does() {
        let mut d = Lcd1602::new();
        for n in [0x30, 0x30, 0x30, 0x20] {
            for e in [0, 4, 0] {
                d.write(n | 8 | e);
            }
        }
        for c in [0x28, 0x0C, 0x06, 0x01] {
            send(&mut d, c, 0);
        }
        b"Hello".iter().for_each(|&b| send(&mut d, b, 1));
        send(&mut d, 0xC0, 0);
        b"22.5".iter().for_each(|&b| send(&mut d, b, 1));
        assert_eq!(&d.ram[..5], b"Hello");
        assert_eq!(&d.ram[0x40..0x44], b"22.5");
        let f = d.frame().unwrap();
        assert_eq!(f.len(), LCD_SIZE.0 * LCD_SIZE.1 * 3);
        assert_eq!((f[0], f[3]), (235, 22), "the left edge of an H, then its gap");
    }
}
