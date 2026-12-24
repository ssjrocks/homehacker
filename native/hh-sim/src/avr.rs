//! ATmega328P (Uno, Nano) on simavr: real machine code, cycle by cycle.

use crate::mcu::*;
use std::collections::VecDeque;
use std::ffi::c_void;
use std::path::PathBuf;

const HZ: u64 = 16_000_000;
/// Flash size without the bootloader region the Nano reserves is 30 KB; the chip has 32 KB.
const FLASH: usize = 32 * 1024;

#[repr(C)]
struct Shim {
    _private: [u8; 0],
}

unsafe extern "C" {
    fn hh_avr_new(
        hz: u32,
        user: *mut c_void,
        i2c: extern "C" fn(*mut c_void, i32, u8, u8) -> i32,
        uart: extern "C" fn(*mut c_void, u8),
    ) -> *mut Shim;
    fn hh_avr_free(s: *mut Shim);
    fn hh_avr_load(s: *mut Shim, code: *const u8, len: u32, addr: u32);
    fn hh_avr_erase(s: *mut Shim);
    fn hh_avr_reset(s: *mut Shim);
    fn hh_avr_run_until(s: *mut Shim, cycle: u64) -> i32;
    fn hh_avr_cycle(s: *mut Shim) -> u64;
    #[allow(clippy::too_many_arguments)]
    fn hh_avr_pin(
        s: *mut Shim, i: i32, ddr: *mut i32, port: *mut i32, level: *mut i32, high: *mut u64,
        span: *mut u64, pulse: *mut u64, period: *mut u64, quiet: *mut u64,
    );
    fn hh_avr_drive(s: *mut Shim, i: i32, level: i32);
    fn hh_avr_adc(s: *mut Shim, ch: i32, mv: u32);
    fn hh_avr_supply(s: *mut Shim, mv: u32);
    fn hh_avr_uart_in(s: *mut Shim, b: u8) -> i32;
}

/// What the C callbacks need while the chip runs. Boxed, so its address never changes.
#[derive(Default)]
struct Io {
    i2c: Vec<I2cLink>,
    serial: Vec<u8>,
}

extern "C" fn on_i2c(user: *mut c_void, op: i32, addr: u8, data: u8) -> i32 {
    // SAFETY: `user` is the chip's boxed Io, alive as long as the chip, and only touched from
    // inside hh_avr_run_until, while `run` holds the chip exclusively.
    let io = unsafe { &mut *(user as *mut Io) };
    let Some(link) = io.i2c.iter().find(|l| l.addr == addr) else { return if op == 4 { 0xff } else { 0 } };
    let mut slot = link.slot.lock().unwrap();
    if !slot.alive {
        return if op == 4 { 0xff } else { 0 };
    }
    match op {
        0 => slot.dev.start(false),
        1 => slot.dev.start(true),
        2 => return slot.dev.write(data) as i32,
        3 => slot.dev.stop(),
        _ => return slot.dev.read() as i32,
    }
    1
}

extern "C" fn on_uart(user: *mut c_void, byte: u8) {
    // SAFETY: as in on_i2c.
    unsafe { &mut *(user as *mut Io) }.serial.push(byte);
}

pub struct AvrChip {
    shim: *mut Shim,
    io: *mut Io,
    powered: bool,
    crashed: bool,
    vcc: f64,
    pins: [Pin; 20],
    driven: [Option<bool>; 20],
    rx: VecDeque<u8>,
    flash_file: Option<PathBuf>,
    blank: bool,
}

// SAFETY: the simulator state is only reached through &mut self.
unsafe impl Send for AvrChip {}

/// Arduino pin number (0-13, then A0-A5 as 14-19) to the shim's pin index.
fn index(pin: u8) -> i32 {
    match pin {
        0..=7 => 16 + pin as i32,
        8..=13 => pin as i32 - 8,
        _ => 8 + pin as i32 - 14,
    }
}

impl AvrChip {
    pub fn new(flash_file: Option<PathBuf>) -> Self {
        let io = Box::into_raw(Box::<Io>::default());
        // SAFETY: plain constructor; `io` outlives the shim (see Drop).
        let shim = unsafe { hh_avr_new(HZ as u32, io as *mut c_void, on_i2c, on_uart) };
        assert!(!shim.is_null(), "simavr has no ATmega328P core");
        let mut chip = Self {
            shim,
            io,
            powered: false,
            crashed: false,
            vcc: 5.0,
            pins: Default::default(),
            driven: [None; 20],
            rx: VecDeque::new(),
            flash_file,
            blank: true,
        };
        unsafe { hh_avr_erase(shim) };
        if let Some(code) = chip.flash_file.as_ref().and_then(|p| std::fs::read(p).ok()) {
            chip.load(0, &code);
        }
        chip
    }

    fn load(&mut self, addr: u32, code: &[u8]) {
        self.blank = code.iter().all(|&b| b == 0xff);
        // SAFETY: the shim bounds-checks the range against the flash size.
        unsafe { hh_avr_load(self.shim, code.as_ptr(), code.len() as u32, addr) };
    }

    fn io(&mut self) -> &mut Io {
        // SAFETY: see on_i2c; no callback runs outside hh_avr_run_until.
        unsafe { &mut *self.io }
    }
}

impl Drop for AvrChip {
    fn drop(&mut self) {
        // SAFETY: both came from the constructor and are freed once.
        unsafe {
            hh_avr_free(self.shim);
            drop(Box::from_raw(self.io));
        }
    }
}

impl Mcu for AvrChip {
    fn run(&mut self, ns: u64) {
        if !self.powered || self.crashed || self.blank {
            return;
        }
        while let Some(&b) = self.rx.front() {
            if unsafe { hh_avr_uart_in(self.shim, b) } == 0 {
                break;
            }
            self.rx.pop_front();
        }
        // SAFETY: calls into the simulator with exclusive access.
        unsafe {
            let target = hh_avr_cycle(self.shim) + ns * (HZ / 1_000_000) / 1000;
            self.crashed = hh_avr_run_until(self.shim, target) != 0;
            for n in 0..20u8 {
                let (mut ddr, mut port, mut level) = (0, 0, 0);
                let (mut high, mut span, mut pulse, mut period, mut quiet) = (0, 0, 0, 0, 0);
                hh_avr_pin(
                    self.shim, index(n), &mut ddr, &mut port, &mut level, &mut high, &mut span,
                    &mut pulse, &mut period, &mut quiet,
                );
                let us = 1e6 / HZ as f64;
                // A pulse train counts as live while its next edge isn't overdue.
                let live = period > 0 && quiet < period * 2;
                self.pins[n as usize] = Pin {
                    mode: match (ddr, port) {
                        (1, _) => PinMode::Output,
                        (0, 1) => PinMode::PullUp,
                        _ => PinMode::Input,
                    },
                    level: level != 0,
                    duty: if span > 0 { high as f64 / span as f64 } else { level as f64 },
                    pulse_us: if live { pulse as f64 * us } else { 0.0 },
                    period_us: if live { period as f64 * us } else { 0.0 },
                };
            }
            // The two I2C pins belong to the TWI block while it is on; simavr doesn't toggle them.
            if !self.io().i2c.is_empty() {
                for n in [18, 19] {
                    self.pins[n].mode = PinMode::PullUp;
                }
            }
        }
    }

    fn pin(&self, gpio: u8) -> Pin {
        self.pins.get(gpio as usize).copied().unwrap_or_default()
    }

    fn set_volts(&mut self, gpio: u8, volts: f64) {
        let n = gpio as usize;
        if n >= 20 || !self.powered {
            return;
        }
        // Input thresholds of the ATmega328P: 0.3 and 0.6 of the supply, with the old level between.
        let level = if volts > 0.6 * self.vcc {
            true
        } else if volts < 0.3 * self.vcc {
            false
        } else {
            self.driven[n].unwrap_or(false)
        };
        unsafe {
            if self.pins[n].mode != PinMode::Output && self.driven[n] != Some(level) {
                self.driven[n] = Some(level);
                hh_avr_drive(self.shim, index(gpio), level as i32);
            }
            if self.pins[n].mode == PinMode::Output {
                self.driven[n] = None;
            }
            if gpio >= 14 {
                hh_avr_adc(self.shim, gpio as i32 - 14, (volts.max(0.0) * 1000.0) as u32);
            }
        }
    }

    fn set_power(&mut self, on: bool) {
        if on && !self.powered {
            self.reset();
        }
        if !on {
            self.pins = Default::default();
        }
        self.powered = on;
    }

    fn set_supply(&mut self, volts: f64) {
        self.vcc = volts;
        unsafe { hh_avr_supply(self.shim, (volts * 1000.0) as u32) };
    }

    fn reset(&mut self) {
        self.crashed = false;
        self.driven = [None; 20];
        self.pins = Default::default();
        unsafe { hh_avr_reset(self.shim) };
    }

    fn wire(&mut self, _pins: &[u8], i2c: Vec<I2cLink>, _uart: Option<UartLink>) {
        // The ATmega's I2C is fixed to A4 (SDA) and A5 (SCL).
        self.io().i2c = i2c.into_iter().filter(|l| l.sda == 18 && l.scl == 19).collect();
    }

    fn flash(&mut self, parts: &[FlashPart]) -> Result<(), String> {
        let mut image = vec![0xff; FLASH];
        for (at, data) in parts {
            let at = *at as usize;
            if at + data.len() > FLASH {
                return Err(format!("sketch too big: {} bytes, the chip has {FLASH}", at + data.len()));
            }
            image[at..at + data.len()].copy_from_slice(data);
        }
        unsafe { hh_avr_erase(self.shim) };
        self.load(0, &image);
        if let Some(p) = &self.flash_file {
            std::fs::write(p, &image).map_err(|e| e.to_string())?;
        }
        self.reset();
        Ok(())
    }

    fn serial_take(&mut self) -> Vec<u8> {
        std::mem::take(&mut self.io().serial)
    }

    fn serial_send(&mut self, data: &[u8]) {
        self.rx.extend(data);
    }

    fn uart_feed(&mut self, data: &[u8]) {
        // Only the hardware serial port on D0; SoftwareSerial isn't simulated yet.
        self.rx.extend(data);
    }
}

/// Reads an Intel HEX file, as avr-gcc writes it.
pub fn parse_hex(text: &str) -> Result<Vec<FlashPart>, String> {
    let mut out: Vec<FlashPart> = Vec::new();
    let mut base = 0u32;
    for line in text.lines().map(str::trim).filter(|l| !l.is_empty()) {
        let bad = || format!("bad hex line: {line}");
        let hex = line.strip_prefix(':').ok_or_else(bad)?;
        let bytes = (0..hex.len() / 2)
            .map(|i| u8::from_str_radix(&hex[i * 2..i * 2 + 2], 16))
            .collect::<Result<Vec<_>, _>>()
            .map_err(|_| bad())?;
        if bytes.len() < 5 || bytes.len() != bytes[0] as usize + 5 {
            return Err(bad());
        }
        if bytes.iter().fold(0u8, |a, b| a.wrapping_add(*b)) != 0 {
            return Err(format!("bad checksum: {line}"));
        }
        let at = u16::from_be_bytes([bytes[1], bytes[2]]) as u32;
        let data = &bytes[4..bytes.len() - 1];
        match bytes[3] {
            0 => out.push((base + at, data.to_vec())),
            1 => break,
            2 => base = (u16::from_be_bytes([data[0], data[1]]) as u32) << 4,
            4 => base = (u16::from_be_bytes([data[0], data[1]]) as u32) << 16,
            _ => {}
        }
    }
    Ok(out)
}
