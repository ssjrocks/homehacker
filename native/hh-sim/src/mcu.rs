//! What every emulated chip looks like to the circuit.

use crate::devices::{I2cSlot, PulseSlot};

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

/// One thing to write into flash: offset and bytes.
pub type FlashPart = (u32, Vec<u8>);

pub trait Mcu: Send {
    /// Runs the chip for `ns` of its own time.
    fn run(&mut self, ns: u64);
    fn pin(&self, gpio: u8) -> Pin;
    /// The voltage the circuit puts on a pin the chip isn't driving.
    fn set_volts(&mut self, gpio: u8, volts: f64);
    /// Power on or off. Power on boots the chip.
    fn set_power(&mut self, on: bool);
    /// Supply voltage while powered.
    fn set_supply(&mut self, volts: f64);
    /// The reset button.
    fn reset(&mut self);
    /// Tells the chip which wires exist: connected pins, I2C devices and serial devices.
    fn wire(&mut self, pins: &[u8], i2c: Vec<I2cLink>, uart: Option<UartLink>);
    /// Tells the chip which pulse devices are on its pins. Call it before `wire`.
    fn wire_pulses(&mut self, links: Vec<PulseLink>);
    fn flash(&mut self, parts: &[FlashPart]) -> Result<(), String>;
    /// Bytes the chip sent to its USB serial port since the last call.
    fn serial_take(&mut self) -> Vec<u8>;
    fn serial_send(&mut self, data: &[u8]);
    /// Bytes from a wired serial device (a GPS) to the chip.
    fn uart_feed(&mut self, data: &[u8]);
    /// Port on 127.0.0.1 that leads to the chip's web server, and its address in the game's network.
    fn web(&self) -> Option<(u16, String)> {
        None
    }
    /// Writes what must survive power-off to disk.
    fn save(&mut self) {}
}
