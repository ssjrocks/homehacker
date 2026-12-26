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
        spi: extern "C" fn(*mut c_void, u8) -> i32,
    ) -> *mut Shim;
    fn hh_avr_free(s: *mut Shim);
    fn hh_avr_load(s: *mut Shim, code: *const u8, len: u32, addr: u32);
    fn hh_avr_erase(s: *mut Shim);
    fn hh_avr_reset(s: *mut Shim);
    fn hh_avr_begin(s: *mut Shim);
    fn hh_avr_log(s: *mut Shim, pins: u32);
    fn hh_avr_take_log(s: *mut Shim, out: *mut u64) -> u32;
    fn hh_avr_run_until(s: *mut Shim, cycle: u64) -> i32;
    fn hh_avr_level(s: *mut Shim, i: i32) -> i32;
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
    /// What went to the serial device, and whether that is on D1, where USB is as well.
    device: Vec<u8>,
    on_d1: bool,
    trace: Trace,
    shim: Option<*mut Shim>,
    spi: Vec<SpiLink>,
    logic: Vec<LogicLink>,
    /// The pin of an LED strip, and the strip.
    strip: Option<PulseLink>,
}

impl Io {
    /// The pins whose every edge matters to somebody, as the shim's mask.
    fn log_mask(&self) -> u32 {
        let pins = self.logic.iter().flat_map(|l| l.pins.iter().map(|p| p.0));
        pins.chain(self.strip.iter().map(|l| l.listen)).fold(if self.trace.on { !0 } else { 0 }, |m, p| m | 1 << index(p))
    }

    /// Shows the edges so far to the parts that count them.
    fn drain(&mut self) {
        let Some(shim) = self.shim.filter(|_| self.log_mask() != 0) else { return };
        let mut log = vec![0u64; LOG];
        // SAFETY: the log holds at most LOG entries.
        let n = unsafe { hh_avr_take_log(shim, log.as_mut_ptr()) } as usize;
        for e in &log[..n] {
            let (at, i, out, level) = ((e >> 7) * 125 / 2, (e >> 2 & 31) as u8, e & 2 != 0, e & 1 == 1);
            let pin = pin_of(i);
            if let Some(l) = self.strip.as_ref().filter(|l| l.listen == pin) {
                l.slot.lock().unwrap().edge(at, level);
            }
            LogicLink::show(&self.logic, pin, level);
            self.trace.own(at, pin, out.then_some(level));
        }
    }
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

/// The SPI pins of the ATmega.
const SPI_CLOCK: u8 = 13;
const SPI_IN: u8 = 12;
const SPI_OUT: u8 = 11;

extern "C" fn on_spi(user: *mut c_void, out: u8) -> i32 {
    // SAFETY: as in on_i2c.
    let io = unsafe { &mut *(user as *mut Io) };
    if !io.logic.is_empty() {
        io.drain(); // a shift register's latch may have moved since the last byte
    }
    let Some(shim) = io.shim else { return 0xFF };
    // SAFETY: only reads.
    let (now, level) = (unsafe { hh_avr_cycle(shim) } * 125 / 2, |p: u8| unsafe { hh_avr_level(shim, index(p)) } != 0);
    let back = SpiLink::pass(&io.spi, out, level, |_| true);
    let listens = io.spi.iter().any(|l| l.to_chip.is_some());
    io.trace.spi(now, SPI_CLOCK, Some((SPI_OUT, out)), listens.then_some((SPI_IN, back)));
    back as i32
}

extern "C" fn on_uart(user: *mut c_void, byte: u8) {
    // SAFETY: as in on_i2c.
    let io = unsafe { &mut *(user as *mut Io) };
    io.serial.push(byte);
    if io.on_d1 {
        io.device.push(byte);
    }
}

/// A serial device on pins that the sketch handles itself, bit by bit (SoftwareSerial).
struct Soft {
    /// Cycles for a bit.
    bit: u64,
    to_chip: u8,
    from_chip: Option<u8>,
    queue: VecDeque<u8>,
    /// When the byte that comes from the chip began, how many bits there were, and which.
    start: Option<u64>,
    bits: u32,
    byte: u8,
    high: bool,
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
    /// The cycle at which the chip last changed that line, for each pin.
    stirred: [u64; 20],
    /// Levels still to be put on pins: cycle, pin, level.
    due: VecDeque<(u64, u8, bool)>,
    uart: Option<UartLink>,
    soft: Option<Soft>,
    /// When the last run began, in nanoseconds.
    began: u64,
}

/// Room for the shim's log of edges.
const LOG: usize = 8192;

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
        let shim = unsafe { hh_avr_new(HZ as u32, io as *mut c_void, on_i2c, on_uart, on_spi) };
        assert!(!shim.is_null(), "simavr has no ATmega328P core");
        // SAFETY: nothing else has it yet.
        unsafe { (*io).shim = Some(shim) };
        let mut chip = Self {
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
            stirred: [0; 20],
            due: VecDeque::new(),
            uart: None,
            soft: None,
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
        // How often pulse devices look at their line, in cycles.
        let answering = self.pulses.iter().filter(|l| l.answer.is_some());
        let look = answering.map(|l| l.slot.lock().unwrap().dev.look() * 2 / 125);
        let look = look.chain(self.soft.iter().filter(|s| s.from_chip.is_some()).map(|s| s.bit / 8)).min();
        // SAFETY: calls into the simulator with exclusive access.
        unsafe {
            hh_avr_begin(self.shim);
            loop {
                let now = hh_avr_cycle(self.shim);
                self.say_byte(now);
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
                if let Some(every) = look {
                    to = to.min(now + every);
                }
                if let Some(&(at, ..)) = self.due.front() {
                    to = to.min(at);
                }
                self.crashed = hh_avr_run_until(self.shim, to) != 0;
                for i in 0..self.pulses.len() {
                    self.look(i);
                }
                self.hear_bit();
            }
        }
        self.io().drain();
    }

    /// Whether the chip holds a line high, or lets go of it.
    fn line(&self, pin: u8) -> bool {
        let (mut ddr, mut port, mut level) = (0, 0, 0);
        let (mut high, mut span, mut pulse, mut period, mut quiet) = (0, 0, 0, 0, 0);
        // SAFETY: as in run_to.
        unsafe {
            hh_avr_pin(
                self.shim, index(pin), &mut ddr, &mut port, &mut level, &mut high, &mut span,
                &mut pulse, &mut period, &mut quiet,
            )
        };
        ddr == 0 || port == 1
    }

    /// Plans a level for a pin.
    fn plan(&mut self, at: u64, pin: u8, level: bool) {
        let i = self.due.partition_point(|d| d.0 <= at);
        self.due.insert(i, (at, pin, level));
    }

    /// Puts the next byte of the serial device on its line, once the last one is through.
    fn say_byte(&mut self, now: u64) {
        let Some(s) = &mut self.soft else { return };
        let (pin, bit) = (s.to_chip, s.bit);
        if s.queue.is_empty() || self.due.iter().any(|d| d.1 == pin) {
            return;
        }
        let byte = s.queue.pop_front().unwrap();
        self.plan(now, pin, false);
        for i in 0..8 {
            self.plan(now + bit * (i + 1), pin, byte >> i & 1 == 1);
        }
        self.plan(now + bit * 9, pin, true);
        self.plan(now + bit * 10, pin, true);
    }

    /// Looks at the line that the chip sends on.
    fn hear_bit(&mut self) {
        let Some(pin) = self.soft.as_ref().and_then(|s| s.from_chip) else { return };
        let line = self.line(pin);
        // SAFETY: only reads the cycle counter.
        let now = unsafe { hh_avr_cycle(self.shim) };
        let s = self.soft.as_mut().unwrap();
        if s.start.is_none() && s.high && !line {
            (s.start, s.bits, s.byte) = (Some(now), 0, 0);
        }
        s.high = line;
        if s.start.is_none_or(|t| now < t + s.bit * 3 / 2 + s.bit * s.bits as u64) {
            return;
        }
        if s.bits < 8 {
            s.byte |= (line as u8) << s.bits;
            s.bits += 1;
            return;
        }
        // The stop bit, or it was no byte at this speed.
        s.start = None;
        let byte = s.byte;
        if line {
            self.io().device.push(byte);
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
        self.stirred[pin as usize] = now;
        if ddr == 0
            && let Some(level) = self.driven[pin as usize]
        {
            // Once the chip lets go, the line is where the others hold it.
            // SAFETY: as in run_to.
            unsafe { hh_avr_drive(self.shim, index(pin), level as i32) };
        }
        let reply = self.pulses[i].slot.lock().unwrap().edge(now * 125 / 2, line);
        if let Some(r) = reply {
            let (mut at, mut level) = (now + r.after as u64 * 2 / 125, r.first);
            for w in r.widths.iter().chain(&[0]) {
                self.plan(at, answer, level);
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
                let live = period > 0 && quiet / 2 < period;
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
            unsafe { hh_avr_log(self.shim, self.io().log_mask()) };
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

    fn pulse_in(&mut self, gpio: u8, ns: u32) {
        // SAFETY: only reads the cycle counter.
        let now = unsafe { hh_avr_cycle(self.shim) };
        self.plan(now, gpio, true);
        self.plan(now + ns as u64 * 2 / 125, gpio, false);
    }

    fn set_volts(&mut self, gpio: u8, volts: f64) {
        if self.due.iter().any(|d| d.1 == gpio) {
            return; // a device is in the middle of an answer on it
        }
        let n = gpio as usize;
        if n >= 20 || !self.powered {
            return;
        }
        // The voltage says nothing while the chip itself pulls at a device's line.
        let now = unsafe { hh_avr_cycle(self.shim) };
        let shared = |l: &PulseLink| l.listen == gpio && l.answer == Some(gpio);
        let mut lines = self.pulses.iter().zip(&self.heard);
        if lines.any(|(l, high)| shared(l) && (!high || now < self.stirred[n] + HZ / 500)) {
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
        self.io().device.clear();
        if let Some(s) = &mut self.soft {
            (s.start, s.high) = (None, false);
            s.queue.clear();
        }
        self.heard.iter_mut().zip(&self.pulses).for_each(|(h, l)| *h = l.answer == Some(l.listen));
        self.driven = [None; 20];
        self.pins = Default::default();
        unsafe { hh_avr_reset(self.shim) };
    }

    fn wire(&mut self, _pins: &[u8], i2c: Vec<I2cLink>, uarts: Vec<UartLink>) {
        // The game follows one serial line of this chip, as SoftwareSerial listens on one at a time.
        let uart = uarts.first().copied().filter(|u| u.to_chip < 20 && u.from_chip.is_none_or(|p| p < 20));
        if uart.map(|u| UartLink { free: 0, ..u }) != self.uart {
            self.uart = uart.map(|u| UartLink { free: 0, ..u });
            self.io().on_d1 = uart.is_some_and(|u| u.from_chip == Some(1));
            // Only D0 and D1 lead to the chip's own serial port.
            self.soft = uart.filter(|u| u.to_chip != 0).map(|u| Soft {
                bit: HZ / u.baud.max(300) as u64,
                to_chip: u.to_chip,
                from_chip: u.from_chip.filter(|p| *p != 1),
                queue: VecDeque::new(),
                start: None,
                bits: 0,
                byte: 0,
                high: false,
            });
        }
        // The ATmega's I2C is fixed to A4 (SDA) and A5 (SCL).
        self.io().i2c = i2c.into_iter().filter(|l| l.sda == 18 && l.scl == 19).collect();
    }

    fn wire_spi(&mut self, links: Vec<SpiLink>, logic: Vec<LogicLink>) {
        // The ATmega's SPI pins are fixed too.
        self.io().spi = links
            .into_iter()
            .filter(|l| {
                l.clock == SPI_CLOCK
                    && l.to_device.is_none_or(|p| p == SPI_OUT)
                    && l.to_chip.is_none_or(|p| p == SPI_IN)
                    && l.select.is_none_or(|p| p < 20)
                    && l.data.is_none_or(|p| p < 20)
            })
            .collect();
        self.io().logic = logic;
        self.io().logic.iter_mut().for_each(|l| l.pins.retain(|p| p.0 < 20));
        // SAFETY: as in run_to.
        unsafe { hh_avr_log(self.shim, self.io().log_mask()) };
    }

    fn wire_pulses(&mut self, links: Vec<PulseLink>) {
        let links: Vec<PulseLink> = links.into_iter().filter(|l| l.listen < 20 && l.answer.is_none_or(|a| a < 20)).collect();
        self.heard = links.iter().map(|l| l.answer == Some(l.listen)).collect();
        self.io().strip = links.iter().find(|l| l.answer.is_none()).cloned();
        // SAFETY: as in run_to.
        unsafe { hh_avr_log(self.shim, self.io().log_mask()) };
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

    fn uart_feed(&mut self, line: usize, data: &[u8]) {
        if line > 0 {
            return;
        }
        if let Some(s) = &mut self.soft {
            s.queue.extend(data);
            let extra = s.queue.len().saturating_sub(1024);
            s.queue.drain(..extra);
            return;
        }
        let now = unsafe { hh_avr_cycle(self.shim) } * 125 / 2;
        self.io().trace.serial(now, 0, data);
        self.rx.extend(data);
    }

    fn uart_take(&mut self, line: usize) -> Vec<u8> {
        if line > 0 {
            return Vec::new();
        }
        std::mem::take(&mut self.io().device)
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
