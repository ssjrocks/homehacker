//! What every emulated chip looks like to the circuit.

use crate::camera::{Camera, Wish};
use crate::devices::{I2cSlot, LogicSlot, PulseSlot, SpiSlot};

/// How a chip's pin is set up, and what it is doing.
#[derive(Clone, Copy, Debug, PartialEq, Default)]
pub enum PinMode {
    /// Input with no pull: the pin only listens.
    #[default]
    Input,
    PullUp,
    PullDown,
    /// Driven by the chip.
    Output,
    /// Pulls low or lets go, as I2C lines do.
    OpenDrain,
}

#[derive(Clone, Copy, Debug, Default)]
pub struct Pin {
    pub mode: PinMode,
    /// Level at the end of the last step.
    pub level: bool,
    /// Share of the last step an output spent high (0 to 1); the duty cycle of a PWM output.
    pub duty: f64,
    /// The last whole high pulse and its repeat time in microseconds; 0 when the pin isn't pulsing.
    pub pulse_us: f64,
    pub period_us: f64,
}

/// A device wired to a chip's I2C-capable pins, by the chip's own pin numbers.
#[derive(Clone)]
pub struct I2cLink {
    pub addr: u8,
    pub scl: u8,
    pub sda: u8,
    pub slot: I2cSlot,
}

/// A serial device's data wires: `from_chip` is the pin the chip transmits on, if it is wired.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct UartLink {
    pub to_chip: u8,
    pub from_chip: Option<u8>,
    /// Bits a second.
    pub baud: u32,
    /// Pins with nothing attached, bit N = GPIO N.
    pub free: u64,
}

/// A device that talks in pulses of microseconds, by the chip's pin numbers. Too quick for the
/// circuit's steps, so the chip and the device deal with each other directly.
#[derive(Clone)]
pub struct PulseLink {
    /// The pin whose edges the device watches.
    pub listen: u8,
    /// The pin it answers on, which may be the same one.
    pub answer: Option<u8>,
    pub slot: PulseSlot,
}

/// A device on a chip's SPI bus, by the chip's pin numbers.
#[derive(Clone)]
pub struct SpiLink {
    /// None when the device always listens: wired to GND, or a part that has no such pin.
    pub select: Option<u8>,
    pub clock: u8,
    pub to_device: Option<u8>,
    pub to_chip: Option<u8>,
    /// The pin that tells a display commands from data.
    pub data: Option<u8>,
    pub slot: SpiSlot,
}

impl SpiLink {
    /// Hands a byte to everything that listens on the bus, and gives what came back.
    pub fn pass(links: &[Self], byte: u8, level: impl Fn(u8) -> bool, on: impl Fn(&Self) -> bool) -> u8 {
        let heard = links.iter().filter(|l| on(l) && l.select.is_none_or(|p| !level(p)));
        heard.fold(0xFF, |back, l| {
            let b = l.slot.lock().unwrap().byte(byte, l.data.is_some_and(&level));
            if l.to_chip.is_some() { back & b } else { back }
        })
    }

    /// What tells one wiring from another.
    pub fn key(&self) -> (Option<u8>, u8, Option<u8>, Option<u8>, Option<u8>) {
        (self.select, self.clock, self.to_device, self.to_chip, self.data)
    }
}

/// A chip that counts edges, with the pins that lead to its lines.
#[derive(Clone)]
pub struct LogicLink {
    pub pins: Vec<(u8, usize)>,
    pub slot: LogicSlot,
}

impl LogicLink {
    pub fn show(links: &[Self], pin: u8, level: bool) {
        for l in links {
            for &(_, line) in l.pins.iter().filter(|p| p.0 == pin) {
                l.slot.lock().unwrap().edge(line, level);
            }
        }
    }
}

/// A moment a pad changed, for the oscilloscope.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Edge {
    /// Nanoseconds.
    pub at: u64,
    pub gpio: u8,
    /// Where the pad is pulled; None when it is let go.
    pub level: Option<bool>,
    /// The chip itself did it, not a bus or a device wired to it.
    pub own: bool,
}

/// Collects a chip's edges while an oscilloscope looks. The emulators handle I2C and serial devices
/// byte by byte, so the bits of those are drawn here.
#[derive(Default)]
pub struct Trace {
    pub on: bool,
    edges: Vec<Edge>,
    /// When the last drawn bit ends.
    bus: u64,
    line: u64,
}

impl Trace {
    pub fn set(&mut self, on: bool) {
        if on != self.on {
            *self = Self { on, ..Default::default() };
        }
    }

    pub fn clear(&mut self) {
        *self = Self { on: self.on, ..Default::default() };
    }

    pub fn own(&mut self, at: u64, gpio: u8, level: Option<bool>) {
        if self.on {
            self.edges.push(Edge { at, gpio, level, own: true });
        }
    }

    pub fn device(&mut self, at: u64, gpio: u8, level: Option<bool>) {
        if self.on {
            self.edges.push(Edge { at, gpio, level, own: false });
        }
    }

    /// Edges before a moment, in order. Those of answers that are still running stay.
    pub fn take(&mut self, until: u64) -> Vec<Edge> {
        self.edges.sort_by_key(|e| e.at);
        let n = self.edges.partition_point(|e| e.at < until);
        self.edges.drain(..n).collect()
    }

    /// A quarter of an I2C bit: 100 kHz, or 400 kHz when that can't keep up.
    fn quarter(&self, now: u64) -> u64 {
        if self.bus > now + 1_000_000 { 625 } else { 2500 }
    }

    pub fn i2c_start(&mut self, now: u64, scl: u8, sda: u8) {
        let q = self.quarter(now);
        let t = self.bus.max(now);
        self.device(t, sda, None);
        self.device(t + q, scl, None);
        self.device(t + 2 * q, sda, Some(false));
        self.device(t + 3 * q, scl, Some(false));
        self.bus = t + 4 * q;
    }

    pub fn i2c_byte(&mut self, now: u64, scl: u8, sda: u8, byte: u8, ack: bool) {
        let q = self.quarter(now);
        for bit in (0..8).rev().map(|i| byte >> i & 1 == 1).chain([!ack]) {
            let t = self.bus.max(now);
            self.device(t, sda, if bit { None } else { Some(false) });
            self.device(t + q, scl, None);
            self.device(t + 3 * q, scl, Some(false));
            self.bus = t + 4 * q;
        }
    }

    pub fn i2c_stop(&mut self, now: u64, scl: u8, sda: u8) {
        let q = self.quarter(now);
        let t = self.bus.max(now);
        self.device(t, sda, Some(false));
        self.device(t + q, scl, None);
        self.device(t + 2 * q, sda, None);
        self.bus = t + 4 * q;
    }

    /// A byte on an SPI bus at 4 MHz: clock, the chip's data line and what it sent, the device's.
    pub fn spi(&mut self, now: u64, clock: u8, out: Option<(u8, u8)>, back: Option<(u8, u8)>) {
        const BIT: u64 = 250;
        // A long transfer goes by quicker than this; what doesn't fit isn't drawn.
        if !self.on || self.bus > now + 200_000 {
            return;
        }
        let t = self.bus.max(now);
        for i in 0..8 {
            for (pin, byte) in [out, back].into_iter().flatten() {
                self.device(t + BIT * i, pin, Some(byte >> (7 - i) & 1 == 1));
            }
            self.device(t + BIT * i + BIT / 2, clock, Some(true));
            self.device(t + BIT * (i + 1), clock, Some(false));
        }
        self.bus = t + BIT * 9;
    }

    /// Bytes on a serial line at 9600 baud: a start bit, eight bits from the lowest, a stop bit.
    pub fn serial(&mut self, now: u64, gpio: u8, bytes: &[u8]) {
        const BIT: u64 = 1_000_000_000 / 9600;
        for &b in if self.on { bytes } else { &[] } {
            let t = self.line.max(now);
            self.device(t, gpio, Some(false));
            for i in 0..8 {
                self.device(t + BIT * (i + 1), gpio, Some(b >> i & 1 == 1));
            }
            self.device(t + BIT * 9, gpio, Some(true));
            self.line = t + BIT * 10;
        }
    }
}

/// One thing to write into flash: offset and bytes.
pub type FlashPart = (u32, Vec<u8>);

pub trait Mcu: Send {
    /// Runs the chip for `ns` of its own time.
    fn run(&mut self, ns: u64);
    fn pin(&self, gpio: u8) -> Pin;
    /// Where the chip itself pulls a pin; None when it leaves it alone.
    fn pad(&self, gpio: u8) -> Option<bool>;
    /// Starts or stops collecting edges for `edges`.
    fn trace(&mut self, on: bool);
    /// What happened on the pins in the last run, in order. Times count from its start.
    fn edges(&mut self) -> Vec<Edge>;
    /// Something outside makes a pin high for so many nanoseconds, from now on.
    fn pulse_in(&mut self, gpio: u8, ns: u32);
    /// The voltage the circuit puts on a pin the chip isn't driving.
    fn set_volts(&mut self, gpio: u8, volts: f64);
    /// Power on or off. Power on boots the chip.
    fn set_power(&mut self, on: bool);
    /// Supply voltage while powered.
    fn set_supply(&mut self, volts: f64);
    /// The reset button.
    fn reset(&mut self);
    /// Tells the chip which wires exist: connected pins, I2C devices and serial devices.
    fn wire(&mut self, pins: &[u8], i2c: Vec<I2cLink>, uarts: Vec<UartLink>);
    /// Tells the chip which pulse devices are on its pins. Call it before `wire`.
    fn wire_pulses(&mut self, links: Vec<PulseLink>);
    /// The same for the devices on its SPI bus and the chips that count edges.
    fn wire_spi(&mut self, links: Vec<SpiLink>, logic: Vec<LogicLink>);
    fn flash(&mut self, parts: &[FlashPart]) -> Result<(), String>;
    /// Notes a program that the chip is about to get in another way than through `flash`.
    fn remember(&mut self, _parts: &[FlashPart]) {}
    /// Bytes the chip sent to its USB serial port since the last call.
    fn serial_take(&mut self) -> Vec<u8>;
    fn serial_send(&mut self, data: &[u8]);
    /// Bytes to the chip from a wired serial device (a GPS), by its place in the list given to `wire`.
    fn uart_feed(&mut self, line: usize, data: &[u8]);
    /// Bytes from the chip to it since the last call.
    fn uart_take(&mut self, line: usize) -> Vec<u8>;
    /// Port on 127.0.0.1 that leads to the chip's web server, and its address in the game's network.
    fn web(&self) -> Option<(u16, String)> {
        None
    }
    /// True when the sketch in it looks out for a new one over the air.
    fn updatable(&self) -> bool {
        false
    }
    /// The camera on its board, if it has one.
    fn camera(&mut self) -> Option<&mut Camera> {
        None
    }
    /// What the sketch wants its camera to see, while it takes pictures.
    fn wish(&self) -> Option<Wish> {
        None
    }
    /// Writes what must survive power-off to disk.
    fn save(&mut self) {}
}
