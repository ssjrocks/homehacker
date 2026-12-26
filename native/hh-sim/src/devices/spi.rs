//! Parts on an SPI bus: an SD card and a colour display.

use crate::fat;
use std::collections::VecDeque;
use std::fs::File;
use std::io::{Read, Seek, SeekFrom, Write};
use std::path::PathBuf;
use std::sync::{Arc, Mutex};

pub trait SpiDevice: Send {
    /// A byte from the chip, with the level of the device's data/command pin. Gives what the
    /// device sends at the same time.
    fn byte(&mut self, out: u8, data: bool) -> u8;
    fn power_on(&mut self) {}
    /// Its select line went low (on) or high again. Only for parts whose select line is watched.
    fn select(&mut self, _on: bool) {}
    /// A moment passes. `on`: it has power.
    fn step(&mut self, _on: bool, _dt: f64) {}
    /// The same, for those that sense something.
    fn feel(&mut self, _env: &crate::devices::Env, _dt: f64) {}
    /// A display's picture: two bytes a pixel, 5 bits red, 6 green, 5 blue, low byte first.
    fn frame(&self) -> Option<Vec<u8>> {
        None
    }
}

pub struct SpiPart {
    pub dev: Box<dyn SpiDevice>,
    pub alive: bool,
}

impl SpiPart {
    pub fn byte(&mut self, out: u8, data: bool) -> u8 {
        if self.alive { self.dev.byte(out, data) } else { 0xFF }
    }
}

pub type SpiSlot = Arc<Mutex<SpiPart>>;

pub fn spi_slot(dev: impl SpiDevice + 'static) -> SpiSlot {
    Arc::new(Mutex::new(SpiPart { dev: Box::new(dev), alive: false }))
}

/// An SD card in SPI mode. Its contents are a file.
pub struct SdCard {
    path: PathBuf,
    file: Option<File>,
    cmd: Vec<u8>,
    out: VecDeque<u8>,
    ready: bool,
    /// The next command is one of the second set.
    app: bool,
    job: Job,
}

enum Job {
    None,
    /// Sends block after block until it is told to stop.
    Read(u32),
    /// Waits for blocks: the first one's number, whether more follow, and the bytes so far, once
    /// the byte that announces them has come.
    Write(u32, bool, Option<Vec<u8>>),
}

const BLOCK: usize = 512;

/// CRC-16 as cards use it.
fn crc16(data: &[u8]) -> u16 {
    data.iter().fold(0u16, |mut c, &b| {
        c ^= (b as u16) << 8;
        for _ in 0..8 {
            c = if c & 0x8000 != 0 { c << 1 ^ 0x1021 } else { c << 1 };
        }
        c
    })
}

fn crc7(data: &[u8]) -> u8 {
    let c = data.iter().fold(0u8, |mut c, &b| {
        for i in (0..8).rev() {
            let bit = c >> 6 & 1 ^ b >> i & 1;
            c = c << 1 & 0x7F ^ if bit == 1 { 0x09 } else { 0 };
        }
        c
    });
    c << 1 | 1
}

impl SdCard {
    /// A card whose contents are kept in `path`: a new one if there is no such file.
    pub fn new(path: PathBuf) -> Self {
        Self { path, file: None, cmd: Vec::new(), out: VecDeque::new(), ready: false, app: false, job: Job::None }
    }

    fn block(&mut self, n: u32) -> Option<Vec<u8>> {
        let mut b = vec![0; BLOCK];
        let f = self.file.as_mut().filter(|_| n < fat::SECTORS)?;
        f.seek(SeekFrom::Start(n as u64 * BLOCK as u64)).ok()?;
        f.read_exact(&mut b).ok()?;
        Some(b)
    }

    fn store(&mut self, n: u32, data: &[u8]) -> bool {
        let Some(f) = self.file.as_mut().filter(|_| n < fat::SECTORS) else { return false };
        f.seek(SeekFrom::Start(n as u64 * BLOCK as u64)).and_then(|_| f.write_all(data)).is_ok()
    }

    /// Sends data the way cards do: a byte that announces it, the data, and its checksum.
    fn send(&mut self, data: &[u8]) {
        self.out.extend([0xFF, 0xFE]);
        self.out.extend(data);
        self.out.extend(crc16(data).to_be_bytes());
    }

    fn command(&mut self) {
        let (n, arg) = (self.cmd[0] & 0x3F, u32::from_be_bytes(self.cmd[1..5].try_into().unwrap()));
        let app = std::mem::take(&mut self.app);
        let idle = !self.ready as u8;
        self.out.clear();
        self.job = Job::None;
        self.out.push_back(0xFF);
        let mut say = |b: &[u8]| self.out.extend(b);
        match (n, app) {
            (0, _) => {
                self.ready = false;
                say(&[1]);
            }
            (8, _) => say(&[idle, 0, 0, arg.to_be_bytes()[2] & 0xF, arg as u8]),
            (55, _) => {
                self.app = true;
                say(&[idle]);
            }
            (41, true) | (1, _) => {
                self.ready = true;
                say(&[0]);
            }
            // Ready, addressed by blocks, 2.7 to 3.6 V.
            (58, _) => say(&[idle, 0xC0 | idle.wrapping_sub(1) & 0x80, 0xFF, 0x80, 0]),
            (59 | 16, _) | (23 | 42, true) => say(&[idle]),
            (12, _) => say(&[0xFF, 0, 0, 0xFF]),
            (13, false) => say(&[0, 0]),
            (13, true) => {
                say(&[0, 0]);
                self.send(&[0; 64]);
            }
            _ if !self.ready => say(&[idle | 4]),
            (9, _) => {
                say(&[0]);
                let size = (fat::SECTORS / 1024 - 1).to_be_bytes();
                let mut csd = [0x40, 0x0E, 0, 0x32, 0x5B, 0x59, 0, size[1], size[2], size[3], 0x7F, 0x80, 0x0A, 0x40, 0, 0];
                csd[15] = crc7(&csd[..15]);
                self.send(&csd);
            }
            (10, _) => {
                say(&[0]);
                let mut cid = *b"\x03HHCARD1\x10\0\0\x2A\x17\x01\x9C\0";
                cid[15] = crc7(&cid[..15]);
                self.send(&cid);
            }
            (51, true) => {
                say(&[0]);
                self.send(&[0x02, 0x35, 0x80, 0, 0, 0, 0, 0]);
            }
            (17, _) => match self.block(arg) {
                Some(b) => {
                    self.out.push_back(0);
                    self.send(&b);
                }
                None => self.out.push_back(0x40),
            },
            (18, _) => {
                say(&[0]);
                self.job = Job::Read(arg);
            }
            (24 | 25, _) if arg < fat::SECTORS => {
                say(&[0]);
                self.job = Job::Write(arg, n == 25, None);
            }
            (24 | 25, _) => say(&[0x40]),
            (32 | 33, _) => say(&[0]),
            (38, _) => say(&[0, 0, 0, 0xFF]),
            _ => say(&[4]),
        }
    }
}

impl SpiDevice for SdCard {
    fn byte(&mut self, b: u8, _data: bool) -> u8 {
        if let (true, &Job::Read(n)) = (self.out.is_empty(), &self.job)
            && let Some(data) = self.block(n)
        {
            self.job = Job::Read(n + 1);
            self.send(&data);
        }
        let answer = self.out.pop_front().unwrap_or(0xFF);
        if let Job::Write(at, more, got) = &mut self.job {
            let (at, more) = (*at, *more);
            match got {
                Some(data) => {
                    data.push(b);
                    if data.len() == BLOCK + 2 {
                        let data = std::mem::take(data);
                        let ok = self.store(at, &data[..BLOCK]);
                        self.job = if more { Job::Write(at + 1, true, None) } else { Job::None };
                        // Taken, and busy for a moment.
                        self.out.extend([if ok { 0xE5 } else { 0xED }, 0, 0, 0xFF]);
                    }
                    return answer;
                }
                None if b == if more { 0xFC } else { 0xFE } => {
                    *got = Some(Vec::with_capacity(BLOCK + 2));
                    return answer;
                }
                None if more && b == 0xFD => {
                    self.job = Job::None;
                    self.out.extend([0xFF, 0, 0, 0xFF]);
                    return answer;
                }
                None => {}
            }
        }
        if !self.cmd.is_empty() || b & 0xC0 == 0x40 {
            self.cmd.push(b);
            if self.cmd.len() == 6 {
                self.command();
                self.cmd.clear();
            }
        }
        answer
    }

    fn power_on(&mut self) {
        if !self.path.exists() {
            if let Some(dir) = self.path.parent() {
                let _ = std::fs::create_dir_all(dir);
            }
            let _ = fat::format(&self.path);
        }
        self.file = File::options().read(true).write(true).open(&self.path).ok();
        self.cmd.clear();
        self.out.clear();
        (self.ready, self.app, self.job) = (false, false, Job::None);
    }
}

pub const TFT_WIDTH: usize = 128;
pub const TFT_HEIGHT: usize = 160;

/// The 1.8 inch colour display with an ST7735. Its bigger brother ST7789 takes the same commands.
pub struct Tft {
    /// As the chip stores it, from its own first row and column.
    ram: Vec<u16>,
    cmd: u8,
    args: Vec<u8>,
    /// First and last column and row to fill, and where it is.
    window: [u16; 4],
    at: (u16, u16),
    turn: u8,
    bits: u8,
    awake: bool,
    on: bool,
    inverted: bool,
}

impl Default for Tft {
    fn default() -> Self {
        let mut t = Self {
            ram: vec![0; TFT_WIDTH * TFT_HEIGHT],
            cmd: 0,
            args: Vec::new(),
            window: [0; 4],
            at: (0, 0),
            turn: 0,
            bits: 6,
            awake: false,
            on: false,
            inverted: false,
        };
        t.power_on();
        t
    }
}

impl Tft {
    fn pixel(&mut self, color: u16) {
        let (c, r) = self.at;
        let [x0, x1, y0, y1] = self.window;
        // Rows and columns swapped, then each turned round.
        let (mut col, mut row) = if self.turn & 0x20 != 0 { (r as usize, c as usize) } else { (c as usize, r as usize) };
        if self.turn & 0x40 != 0 {
            col = (TFT_WIDTH - 1).wrapping_sub(col);
        }
        if self.turn & 0x80 != 0 {
            row = (TFT_HEIGHT - 1).wrapping_sub(row);
        }
        if col < TFT_WIDTH && row < TFT_HEIGHT {
            self.ram[row * TFT_WIDTH + col] = color;
        }
        self.at = if c < x1 { (c + 1, r) } else { (x0, if r < y1 { r + 1 } else { y0 }) };
    }

    fn data(&mut self, b: u8) {
        self.args.push(b);
        let a = &self.args;
        match (self.cmd, a.len()) {
            (0x2A | 0x2B, 4) => {
                let i = (self.cmd - 0x2A) as usize * 2;
                self.window[i] = u16::from_be_bytes([a[0], a[1]]);
                self.window[i + 1] = u16::from_be_bytes([a[2], a[3]]);
            }
            (0x36, 1) => self.turn = b,
            (0x3A, 1) => self.bits = b & 7,
            (0x2C | 0x3C, n) => match (self.bits, n) {
                (5, 2) => {
                    let color = u16::from_be_bytes([a[0], a[1]]);
                    self.args.clear();
                    self.pixel(color);
                }
                (6, 3) => {
                    let color = (a[0] as u16 >> 3) << 11 | (a[1] as u16 >> 2) << 5 | a[2] as u16 >> 3;
                    self.args.clear();
                    self.pixel(color);
                }
                (3, 3) => {
                    let of = |r: u8, g: u8, b: u8| (r as u16) << 12 | (g as u16) << 7 | (b as u16) << 1;
                    let two = [of(a[0] >> 4, a[0] & 15, a[1] >> 4), of(a[1] & 15, a[2] >> 4, a[2] & 15)];
                    self.args.clear();
                    two.iter().for_each(|&c| self.pixel(c));
                }
                _ => {}
            },
            (_, n) if n > 64 => self.args.clear(),
            _ => {}
        }
    }
}

impl SpiDevice for Tft {
    fn byte(&mut self, b: u8, data: bool) -> u8 {
        if data {
            self.data(b);
            return 0xFF;
        }
        self.cmd = b;
        self.args.clear();
        match b {
            0x01 => self.power_on(),
            0x10 => self.awake = false,
            0x11 => self.awake = true,
            0x20 => self.inverted = false,
            0x21 => self.inverted = true,
            0x28 => self.on = false,
            0x29 => self.on = true,
            0x2C => self.at = (self.window[0], self.window[2]),
            _ => {}
        }
        0xFF
    }

    fn power_on(&mut self) {
        // It wakes up with noise in its memory, which shows until a sketch clears it.
        let mut n = super::Noise::new(77);
        self.ram.iter_mut().for_each(|p| *p = (n.uniform() * 65536.0) as u16);
        self.window = [0, TFT_WIDTH as u16 - 1, 0, TFT_HEIGHT as u16 - 1];
        self.args.clear();
        (self.at, self.turn, self.bits) = ((0, 0), 0, 6);
        (self.awake, self.on, self.inverted) = (false, false, false);
    }

    /// Three bytes for each dot: red, green and blue.
    fn frame(&self) -> Option<Vec<u8>> {
        if !self.awake || !self.on {
            return Some(vec![0; self.ram.len() * 3]);
        }
        // The glass is built in upside down: its last pixel is the top left one.
        let swap = self.turn & 8 != 0;
        let show = |&p: &u16| {
            let p = if self.inverted { !p } else { p };
            let p = if swap { p << 11 | p & 0x07E0 | p >> 11 } else { p };
            let full = |v: u16, most: u16| ((v & most) as u32 * 255 / most as u32) as u8;
            [full(p >> 11, 31), full(p >> 5, 63), full(p, 31)]
        };
        Some(self.ram.iter().rev().flat_map(show).collect())
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn order(c: &mut SdCard, n: u8, arg: u32) -> u8 {
        c.byte(0xFF, false);
        c.byte(0x40 | n, false);
        arg.to_be_bytes().iter().for_each(|&b| { c.byte(b, false); });
        c.byte(0x95, false);
        (0..8).map(|_| c.byte(0xFF, false)).find(|b| b & 0x80 == 0).expect("no answer")
    }

    #[test]
    fn checksums_are_the_standard_ones() {
        assert_eq!(crc7(&[0x40, 0, 0, 0, 0]), 0x95);
        assert_eq!(crc7(&[0x48, 0, 0, 1, 0xAA]), 0x87);
        assert_eq!(crc16(&[0xFF; 512]), 0x7FA1);
    }

    #[test]
    fn a_card_wakes_up_and_keeps_a_block() {
        let p = std::env::temp_dir().join(format!("hh-sd-{}.img", std::process::id()));
        let mut c = SdCard::new(p.clone());
        c.power_on();
        assert_eq!(order(&mut c, 0, 0), 1);
        assert_eq!(order(&mut c, 8, 0x1AA), 1);
        assert_eq!([0; 4].map(|_| c.byte(0xFF, false)), [0, 0, 1, 0xAA]);
        assert_eq!(order(&mut c, 17, 0), 5, "not before it is ready");
        order(&mut c, 55, 0);
        assert_eq!(order(&mut c, 41, 0x4000_0000), 0);
        assert_eq!(order(&mut c, 58, 0), 0);
        assert_eq!(c.byte(0xFF, false), 0xC0, "ready, and addressed by blocks");
        assert_eq!(order(&mut c, 24, 70_000), 0);
        c.byte(0xFF, false);
        c.byte(0xFE, false);
        (0..514).for_each(|i| { c.byte(i as u8, false); });
        assert_eq!(c.byte(0xFF, false) & 0x1F, 5);
        while c.byte(0xFF, false) != 0xFF {}
        assert_eq!(order(&mut c, 17, 70_000), 0);
        while c.byte(0xFF, false) != 0xFE {}
        let back: Vec<u8> = (0..512).map(|_| c.byte(0xFF, false)).collect();
        assert!(back.iter().enumerate().all(|(i, &b)| b == i as u8));
        std::fs::remove_file(&p).unwrap();
    }

    #[test]
    fn a_display_fills_its_window() {
        let mut t = Tft::default();
        let mut send = |c: u8, args: &[u8]| {
            t.byte(c, false);
            args.iter().for_each(|&b| { t.byte(b, true); });
        };
        send(0x11, &[]);
        send(0x3A, &[5]);
        send(0x36, &[0xC0]);
        send(0x2A, &[0, 0, 0, 127]);
        send(0x2B, &[0, 0, 0, 159]);
        send(0x2C, &[0; 128 * 160 * 2]);
        send(0x2A, &[0, 2, 0, 3]);
        send(0x2B, &[0, 5, 0, 6]);
        send(0x2C, &[0xF8, 0, 0xF8, 0, 0xF8, 0, 0x07, 0xE0]);
        assert!(t.frame().unwrap().iter().all(|&b| b == 0), "still switched off");
        t.byte(0x29, false);
        let f = t.frame().unwrap();
        let at = |x: usize, y: usize| [f[(y * 128 + x) * 3], f[(y * 128 + x) * 3 + 1], f[(y * 128 + x) * 3 + 2]];
        let [black, red, green] = [[0; 3], [255, 0, 0], [0, 255, 0]];
        assert_eq!([at(1, 5), at(2, 5), at(3, 5), at(2, 6), at(3, 6), at(2, 7)], [black, red, red, red, green, black]);
    }
}
