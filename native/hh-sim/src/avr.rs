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
    fn hh_avr_begin(s: *mut Shim);
    fn hh_avr_log(s: *mut Shim, pins: u32);
    fn hh_avr_take_log(s: *mut Shim, out: *mut u64) -> u32;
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
    trace: Trace,
    shim: Option<*mut Shim>,
}

/// The I2C pins, A5 and A4.
const SCL: u8 = 19;
const SDA: u8 = 18;

extern "C" fn on_i2c(user: *mut c_void, op: i32, addr: u8, data: u8) -> i32 {
    // SAFETY: `user` is the chip's boxed Io, alive as long as the chip, and only touched from
    // inside hh_avr_run_until, while `run` holds the chip exclusively.
    let io = unsafe { &mut *(user as *mut Io) };
    let answer = i2c(io, op, addr, data);
    if io.trace.on
        && let Some(shim) = io.shim
    {
        // SAFETY: only reads the cycle counter.
        let now = unsafe { hh_avr_cycle(shim) } * 125 / 2;
        match op {
            0 | 1 => {
                io.trace.i2c_start(now, SCL, SDA);
                io.trace.i2c_byte(now, SCL, SDA, addr << 1 | op as u8, answer != 0);
            }
            2 => io.trace.i2c_byte(now, SCL, SDA, data, answer != 0),
            3 => io.trace.i2c_stop(now, SCL, SDA),
            _ => io.trace.i2c_byte(now, SCL, SDA, answer as u8, true),
        }
    }
    answer
}

fn i2c(io: &mut Io, op: i32, addr: u8, data: u8) -> i32 {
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
    pulses: Vec<PulseLink>,
    /// Whether each pulse device's line was high when last looked at.
    heard: Vec<bool>,
    /// Levels still to be put on pins: cycle, pin, level.
    due: VecDeque<(u64, u8, bool)>,
    /// The pin of an LED strip, as a bit of the shim's log mask.
    strip: u32,
    /// When the last run began, in nanoseconds.
    began: u64,
}

/// Room for the shim's log of edges.
const LOG: usize = 8192;
/// How often pulse devices look at their line, in cycles: every 4 microseconds.
const LOOK: u64 = 64;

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

fn pin_of(index: u8) -> u8 {
    match index {
        16.. => index - 16,
        8..=15 => index - 8 + 14,
        _ => index + 8,
    }
}

impl AvrChip {
    pub fn new(flash_file: Option<PathBuf>) -> Self {
        let io = Box::into_raw(Box::<Io>::default());
        // SAFETY: plain constructor; `io` outlives the shim (see Drop).
        let shim = unsafe { hh_avr_new(HZ as u32, io as *mut c_void, on_i2c, on_uart) };
        assert!(!shim.is_null(), "simavr has no ATmega328P core");
        // SAFETY: nothing else has it yet.
        unsafe { (*io).shim = Some(shim) };
        let mut chip = Self {
            strip: 0,
            began: 0,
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
            pulses: Vec::new(),
            heard: Vec::new(),
            due: VecDeque::new(),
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

    /// Runs to a cycle, letting the pulse devices watch their lines and answer on time.
    fn run_to(&mut self, target: u64) {
        // SAFETY: calls into the simulator with exclusive access.
        unsafe {
            hh_avr_begin(self.shim);
            loop {
                let now = hh_avr_cycle(self.shim);
                while let Some(&(at, pin, level)) = self.due.front()
                    && at <= now
                {
                    self.due.pop_front();
                    self.driven[pin as usize] = Some(level);
                    hh_avr_drive(self.shim, index(pin), level as i32);
                }
                if now >= target || self.crashed {
                    break;
                }
                let mut to = target;
                if self.pulses.iter().any(|l| l.answer.is_some()) {
                    to = to.min(now + LOOK);
                }
                if let Some(&(at, ..)) = self.due.front() {
                    to = to.min(at);
                }
                self.crashed = hh_avr_run_until(self.shim, to) != 0;
                for i in 0..self.pulses.len() {
                    self.look(i);
                }
            }
        }
        if self.strip != 0 || self.io().trace.on {
            let mut log = vec![0u64; LOG];
            let n = unsafe { hh_avr_take_log(self.shim, log.as_mut_ptr()) } as usize;
            for e in &log[..n] {
                let (at, i, out, level) = ((e >> 7) * 125 / 2, (e >> 2 & 31) as u8, e & 2 != 0, e & 1 == 1);
                if self.strip >> i & 1 == 1
                    && let Some(l) = self.pulses.iter().find(|l| l.answer.is_none())
                {
                    l.slot.lock().unwrap().edge(at, level);
                }
                self.io().trace.own(at, pin_of(i), out.then_some(level));
            }
        }
    }

    /// Shows a pulse device its line, and plans its answer.
    fn look(&mut self, i: usize) {
        let (pin, Some(answer)) = (self.pulses[i].listen, self.pulses[i].answer) else { return };
        let (mut ddr, mut port, mut level) = (0, 0, 0);
        let (mut high, mut span, mut pulse, mut period, mut quiet) = (0, 0, 0, 0, 0);
        // SAFETY: as in run_to.
        let now = unsafe {
            hh_avr_pin(
                self.shim, index(pin), &mut ddr, &mut port, &mut level, &mut high, &mut span,
                &mut pulse, &mut period, &mut quiet,
            );
            hh_avr_cycle(self.shim)
        };
        // A line the chip lets go of is pulled up; one it never drove (a trigger) stays low.
        let line = if ddr == 1 { port == 1 } else { answer == pin };
        if self.heard[i] == line {
            return;
        }
        self.heard[i] = line;
        let reply = self.pulses[i].slot.lock().unwrap().edge(now * 125 / 2, line);
        if let Some(r) = reply {
            let (mut at, mut level) = (now + r.after as u64 * 2 / 125, r.first);
            for w in r.widths.iter().chain(&[0]) {
                self.due.push_back((at, answer, level));
                self.io().trace.device(at * 125 / 2, answer, Some(level));
                at += *w as u64 * 2 / 125;
                level = !level;
            }
            self.io().trace.device(at * 125 / 2, answer, None);
        }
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
        self.began = unsafe { hh_avr_cycle(self.shim) } * 125 / 2;
        let target = unsafe { hh_avr_cycle(self.shim) } + ns * (HZ / 1_000_000) / 1000;
        self.run_to(target);
        // SAFETY: calls into the simulator with exclusive access.
        unsafe {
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

    fn pad(&self, gpio: u8) -> Option<bool> {
        let p = self.pin(gpio);
        (p.mode == PinMode::Output).then_some(p.level)
    }

    fn trace(&mut self, on: bool) {
        if on != self.io().trace.on {
            self.io().trace.set(on);
            // SAFETY: as in run_to.
            unsafe { hh_avr_log(self.shim, if on { !0 } else { self.strip }) };
        }
    }

    fn edges(&mut self) -> Vec<Edge> {
        // SAFETY: only reads the cycle counter.
        let now = unsafe { hh_avr_cycle(self.shim) } * 125 / 2;
        let began = self.began;
        let mut out = self.io().trace.take(now);
        out.retain(|e| e.gpio < 20);
        out.iter_mut().for_each(|e| e.at = e.at.saturating_sub(began));
        out
    }

    fn set_volts(&mut self, gpio: u8, volts: f64) {
        if self.due.iter().any(|d| d.1 == gpio) {
            return; // a device is in the middle of an answer on it
        }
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
        self.due.clear();
        self.heard.iter_mut().zip(&self.pulses).for_each(|(h, l)| *h = l.answer == Some(l.listen));
        self.driven = [None; 20];
        self.pins = Default::default();
        unsafe { hh_avr_reset(self.shim) };
    }

    fn wire(&mut self, _pins: &[u8], i2c: Vec<I2cLink>, _uart: Option<UartLink>) {
        // The ATmega's I2C is fixed to A4 (SDA) and A5 (SCL).
        self.io().i2c = i2c.into_iter().filter(|l| l.sda == 18 && l.scl == 19).collect();
    }

    fn wire_pulses(&mut self, links: Vec<PulseLink>) {
        let links: Vec<PulseLink> = links.into_iter().filter(|l| l.listen < 20 && l.answer.is_none_or(|a| a < 20)).collect();
        self.heard = links.iter().map(|l| l.answer == Some(l.listen)).collect();
        // One LED strip at a time: the log doesn't say which pin an edge was on.
        self.strip = links.iter().find(|l| l.answer.is_none()).map_or(0, |l| 1 << index(l.listen));
        unsafe { hh_avr_log(self.shim, if self.io().trace.on { !0 } else { self.strip }) };
        self.pulses = links;
        self.due.clear();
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
        let now = unsafe { hh_avr_cycle(self.shim) } * 125 / 2;
        self.io().trace.serial(now, 0, data);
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
