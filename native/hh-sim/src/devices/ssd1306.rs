//! Solomon SSD1306 128x64 OLED controller.

use super::I2cDevice;

pub struct Ssd1306 {
    ram: Vec<u8>,
    on: bool,
    invert: bool,
    all_on: bool,
    flip_x: bool,
    flip_y: bool,
    start_line: u8,
    mode: u8,
    col: (u8, u8),
    page: (u8, u8),
    c: u8,
    p: u8,
    /// Bytes of the command being collected, and how many it needs.
    cmd: Vec<u8>,
    need: usize,
    /// None until the control byte; then whether the bytes are data, and whether one byte only.
    control: Option<(bool, bool)>,
}

impl Ssd1306 {
    pub fn new() -> Self {
        Self {
            ram: vec![0; 1024],
            on: false,
            invert: false,
            all_on: false,
            flip_x: false,
            flip_y: false,
            start_line: 0,
            mode: 2,
            col: (0, 127),
            page: (0, 7),
            c: 0,
            p: 0,
            cmd: Vec::new(),
            need: 0,
            control: None,
        }
    }

    fn data(&mut self, b: u8) {
        self.ram[self.p as usize * 128 + self.c as usize] = b;
        match self.mode {
            0 => {
                if self.c >= self.col.1 {
                    self.c = self.col.0;
                    self.p = if self.p >= self.page.1 { self.page.0 } else { self.p + 1 };
                } else {
                    self.c += 1;
                }
            }
            1 => {
                if self.p >= self.page.1 {
                    self.p = self.page.0;
                    self.c = if self.c >= self.col.1 { self.col.0 } else { self.c + 1 };
                } else {
                    self.p += 1;
                }
            }
            _ => self.c = (self.c + 1) & 127,
        }
    }

    fn command(&mut self, b: u8) {
        if self.need == 0 {
            self.cmd.clear();
            self.need = match b {
                0x20 | 0x81 | 0x8D | 0xA8 | 0xD3 | 0xD5 | 0xD9 | 0xDA | 0xDB => 2,
                0x21 | 0x22 | 0xA3 => 3,
                0x26 | 0x27 => 7,
                0x29 | 0x2A => 6,
                _ => 1,
            };
        }
        self.cmd.push(b);
        if self.cmd.len() < self.need {
            return;
        }
        self.need = 0;
        let a = |i: usize| self.cmd[i];
        match self.cmd[0] {
            0x00..=0x0F => self.c = (self.c & 0x70) | (b & 0x0F),
            0x10..=0x17 => self.c = (self.c & 0x0F) | (b & 7) << 4,
            0x20 => self.mode = a(1) & 3,
            0x21 => {
                self.col = (a(1) & 127, a(2) & 127);
                self.c = self.col.0;
            }
            0x22 => {
                self.page = (a(1) & 7, a(2) & 7);
                self.p = self.page.0;
            }
            0x40..=0x7F => self.start_line = b & 63,
            0xA0 | 0xA1 => self.flip_x = b & 1 == 1,
            0xA4 | 0xA5 => self.all_on = b & 1 == 1,
            0xA6 | 0xA7 => self.invert = b & 1 == 1,
            0xAE | 0xAF => self.on = b & 1 == 1,
            0xB0..=0xB7 => self.p = b & 7,
            0xC0..=0xC7 => self.flip_y = false,
            0xC8..=0xCF => self.flip_y = true,
            _ => {}
        }
    }
}

impl Default for Ssd1306 {
    fn default() -> Self {
        Self::new()
    }
}

impl I2cDevice for Ssd1306 {
    fn addr(&self) -> u8 {
        0x3C
    }

    fn power_on(&mut self) {
        *self = Self::new();
        // Real display memory wakes up holding rubbish; sketches have to clear it.
        let mut n = super::Noise::new(77);
        for b in &mut self.ram {
            *b = (n.uniform() * 256.0) as u8;
        }
    }

    fn start(&mut self, _read: bool) {
        self.control = None;
    }

    fn write(&mut self, b: u8) -> bool {
        match self.control {
            None => self.control = Some((b & 0x40 != 0, b & 0x80 != 0)),
            Some((is_data, single)) => {
                if is_data { self.data(b) } else { self.command(b) }
                if single {
                    self.control = None;
                }
            }
        }
        true
    }

    fn read(&mut self) -> u8 {
        if self.on { 0 } else { 0x40 }
    }

    /// The picture as seen with the module's pins at the top, the way up its drivers assume
    /// (segment remap A1 and scan direction C8).
    fn frame(&self) -> Option<Vec<u8>> {
        let mut out = vec![0; 1024];
        if !self.on {
            return Some(out);
        }
        for y in 0..64usize {
            for x in 0..128usize {
                let col = if self.flip_x { x } else { 127 - x };
                let row = if self.flip_y { y } else { 63 - y };
                let row = (row + self.start_line as usize) & 63;
                let bit = self.ram[row / 8 * 128 + col] >> (row % 8) & 1 == 1;
                if self.all_on || bit != self.invert {
                    out[y / 8 * 128 + x] |= 1 << (y % 8);
                }
            }
        }
        Some(out)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn draws_what_a_driver_sends() {
        let mut d = Ssd1306::new();
        d.start(false);
        for b in [0x00, 0x20, 0x00, 0xA1, 0xC8, 0x21, 0, 127, 0x22, 0, 7, 0x8D, 0x14, 0xAF] {
            d.write(b);
        }
        d.start(false);
        d.write(0x40);
        d.write(0x01);
        d.write(0x80);
        let f = d.frame().unwrap();
        assert_eq!((f[0], f[1], f[2]), (0x01, 0x80, 0));
    }

    #[test]
    fn dark_until_switched_on() {
        let mut d = Ssd1306::new();
        d.power_on();
        assert!(d.frame().unwrap().iter().all(|&b| b == 0));
    }
}
