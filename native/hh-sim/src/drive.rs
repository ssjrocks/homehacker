//! What makes things drive and fly, as parts of a circuit: motors with their speed controllers,
//! flight batteries, a motor driver and the receiver of a remote control. A part of board.rs, so
//! that it can look into parts, with everything of it in here.

use super::{Board, Event, OFF, Part, STEP, lipo_volts};
use crate::circuit::{Circuit, Elem, Mode, Node};
use crate::craft::Drive;
use crate::mcu::{Pin, PinMode};
use std::collections::HashMap;

/// Channels of the remote control.
pub const CHANNELS: usize = 6;
/// Which of the numbers of `State::sticks` says that the receiver hears its transmitter.
const LINKED: usize = 7;
const FRAME_US: f64 = 20_000.0;

/// What a part of this file remembers.
#[derive(Default)]
pub struct State {
    /// A motor's shaft: radians a second, and newton metres that the current gives it.
    speed: f64,
    torque: f64,
    /// Milliseconds for which something outside has been turning the shaft, instead of this file.
    carried: u8,
    /// A speed controller's push from -1 to 1, and amperes it takes from its battery.
    throttle: f64,
    amps: f64,
    /// Seconds its stick has rested, and seconds since it heard a pulse.
    rested: f64,
    quiet: f64,
    armed: bool,
    /// A driver's four outputs, as a share of its supply.
    outs: [f64; 4],
    /// The receiver's clock in milliseconds, from one round of its channels to the next.
    beat: u8,
    /// What the receiver hears: channels from -1 to 1.
    pub sticks: [f64; 8],
}

impl State {
    /// How hard a strong servo is being pushed, as a share of what it can hold.
    pub(super) fn strain(&self) -> f64 {
        self.torque / 2.4
    }

    /// A millisecond later. When nobody tells it any more, nothing pushes it.
    pub(super) fn rest(&mut self) {
        self.carried = self.carried.saturating_sub(1);
        if self.carried == 0 {
            self.torque = 0.0;
        }
    }
}

/// A motor as seen at the shaft that comes out of it, behind its gears.
struct Motor {
    ohms: f64,
    /// Volts it makes for each radian a second, which is also its newton metres for each ampere.
    volts: f64,
    /// Share of the push that its gears pass on.
    good: f64,
    hold: f64,
    inertia: f64,
}

fn motor(kind: &str) -> Option<Motor> {
    Some(match kind {
        // The yellow one that toy robots have: 200 turns a minute at 6 V.
        "gearmotor" => Motor { ohms: 6.0, volts: 0.244, good: 0.45, hold: 0.012, inertia: 3e-4 },
        // 15000 turns a minute at 7.4 V, geared down 1:9 onto a car's back axle.
        "motor380" => Motor { ohms: 1.0, volts: 0.042, good: 0.75, hold: 0.012, inertia: 1.6e-4 },
        // 1000 turns a minute for each volt.
        "motor2212" => Motor { ohms: 0.1, volts: 0.00955, good: 1.0, hold: 0.004, inertia: 8e-6 },
        // Metal gears, for fighting robots: 600 turns a minute at 12 V, and half a newton metre when it is held.
        "botmotor" => Motor { ohms: 3.0, volts: 0.19, good: 0.7, hold: 0.015, inertia: 1.5e-4 },
        // 700 turns a minute for each volt, for a weapon that sits right on its shaft.
        "motor2826" => Motor { ohms: 0.07, volts: 0.01364, good: 1.0, hold: 0.006, inertia: 1.6e-5 },
        _ => return None,
    })
}

/// The motor of a mowing deck, which spins a disc with three small blades at up to 3000 turns a minute. Three cells
/// make it turn faster still.
const BLADE: Motor = Motor { ohms: 0.25, volts: 0.0235, good: 1.0, hold: 0.012, inertia: 6e-4 };
/// Amperes at which its electronics hold back.
const BLADE_AMPS: f64 = 8.0;
/// Radians a second below which blades only bend the grass.
pub const BLADE_CUTS: f64 = 140.0;
/// Joules that it takes to cut a litre of standing grass.
const GRASS: f64 = 1.25;

pub fn is(kind: &str) -> bool {
    !pins(kind).is_empty()
}

pub fn pins(kind: &str) -> &'static [&'static str] {
    match kind {
        "lipo2s" | "lipo3s" | "gearmotor" => &["+", "-"],
        "motor380" | "botmotor" => &["A", "B"],
        "motor2212" | "motor2826" => &["A", "B", "C"],
        "esc" | "esc_car" | "esc_bot" => &["GND", "5V", "SIG", "BAT+", "BAT-", "A", "B", "C"],
        "drv8833" => &["IN1", "IN2", "IN3", "IN4", "VM", "GND", "OUT1", "OUT2", "OUT3", "OUT4"],
        "rc_rx" => &["GND", "5V", "CH1", "CH2", "CH3", "CH4", "CH5", "CH6"],
        "rc_ibus" => &["GND", "5V", "IBUS"],
        "toy_rx" => &["VCC", "GND", "L+", "L-", "R+", "R-"],
        "deck" => &["GND", "5V", "VBAT", "BLADE", "STOP", "BAT+", "BAT-"],
        _ => &[],
    }
}

/// See `supply_pins` in board.rs. A speed controller makes 5 V of its battery.
pub fn supply(kind: &str) -> Option<(&'static str, &'static str)> {
    match kind {
        "lipo2s" | "lipo3s" => Some(("+", "-")),
        "esc" | "esc_car" | "esc_bot" | "deck" => Some(("5V", "GND")),
        _ => None,
    }
}

/// Pins of a part that current can pass between, for finding out what shares a ground.
pub fn joins(kind: &str) -> &'static [(&'static str, &'static str)] {
    match kind {
        "lipo2s" | "lipo3s" => &[("+", "-")],
        "esc" | "esc_car" | "esc_bot" => &[("5V", "GND"), ("BAT-", "GND")],
        "deck" => &[("5V", "GND"), ("BAT-", "GND"), ("VBAT", "BAT+"), ("STOP", "GND")],
        _ => &[],
    }
}

fn cells(kind: &str) -> f64 {
    if kind == "lipo3s" { 3.0 } else { 2.0 }
}

pub(super) fn is_battery(kind: &str) -> bool {
    matches!(kind, "lipo2s" | "lipo3s")
}

pub(super) fn build(c: &mut Circuit, p: &mut Part) {
    let n = |name: &str| p.nodes[name];
    let e = &mut p.elems;
    match p.def.kind.as_str() {
        "lipo2s" | "lipo3s" => e.push(c.add(Elem::Source { p: n("+"), n: n("-"), volts: 0.0, ohms: OFF })),
        "gearmotor" => e.push(c.add(Elem::Source { p: n("+"), n: n("-"), volts: 0.0, ohms: motor("gearmotor").unwrap().ohms })),
        "esc" | "esc_car" | "esc_bot" => {
            e.push(c.add(Elem::Current { from: n("BAT+"), to: n("BAT-"), amps: 0.0 }));
            e.push(c.add(Elem::Supply { p: n("5V"), n: n("GND"), volts: 0.0, amps: 0.0, mode: Mode::Idle }));
            c.add(Elem::Resistor { a: n("BAT-"), b: n("GND"), ohms: 0.005 });
            c.add(Elem::Resistor { a: n("BAT+"), b: n("BAT-"), ohms: 5000.0 });
            c.add(Elem::Resistor { a: n("SIG"), b: n("GND"), ohms: 50_000.0 });
        }
        "deck" => {
            e.push(c.add(Elem::Current { from: n("BAT+"), to: n("BAT-"), amps: 0.0 }));
            e.push(c.add(Elem::Supply { p: n("5V"), n: n("GND"), volts: 0.0, amps: 0.0, mode: Mode::Idle }));
            e.push(c.add(Elem::Resistor { a: n("STOP"), b: n("GND"), ohms: 30.0 }));
            c.add(Elem::Resistor { a: n("BAT-"), b: n("GND"), ohms: 0.005 });
            c.add(Elem::Resistor { a: n("BAT+"), b: n("BAT-"), ohms: 5000.0 });
            c.add(Elem::Resistor { a: n("VBAT"), b: n("BAT+"), ohms: 0.03 });
            c.add(Elem::Resistor { a: n("BLADE"), b: n("GND"), ohms: 50_000.0 });
        }
        "drv8833" => {
            e.push(c.add(Elem::Current { from: n("VM"), to: n("GND"), amps: 0.0 }));
            for out in ["OUT1", "OUT2", "OUT3", "OUT4"] {
                e.push(c.add(Elem::Source { p: n(out), n: n("GND"), volts: 0.0, ohms: OFF }));
            }
            for pin in ["IN1", "IN2", "IN3", "IN4"] {
                c.add(Elem::Resistor { a: n(pin), b: n("GND"), ohms: 100_000.0 });
            }
        }
        "toy_rx" => {
            e.push(c.add(Elem::Current { from: n("VCC"), to: n("GND"), amps: 0.0 }));
            for out in TOY_OUTS {
                e.push(c.add(Elem::Source { p: n(out), n: n("GND"), volts: 0.0, ohms: OFF }));
            }
            c.add(Elem::Resistor { a: n("VCC"), b: n("GND"), ohms: 1500.0 });
        }
        "rc_ibus" => {
            e.push(c.add(Elem::Resistor { a: n("5V"), b: n("GND"), ohms: 160.0 }));
            e.push(c.add(Elem::Source { p: n("IBUS"), n: n("GND"), volts: 0.0, ohms: 300.0 }));
        }
        "rc_rx" => {
            e.push(c.add(Elem::Resistor { a: n("5V"), b: n("GND"), ohms: 160.0 }));
            for i in 1..=CHANNELS {
                e.push(c.add(Elem::Source { p: n(&format!("CH{i}")), n: n("GND"), volts: 0.0, ohms: 300.0 }));
            }
        }
        _ => {}
    }
}

/// Before each solving: what the parts put on their pins.
pub(super) fn feed(c: &mut Circuit, p: &mut Part) {
    let across = |c: &Circuit, a: &str, b: &str| c.v(p.nodes[a]) - c.v(p.nodes[b]);
    let s = &mut p.mem.drive;
    match p.def.kind.as_str() {
        kind @ ("lipo2s" | "lipo3s") => {
            let on = p.mem.input[0] > 0.5 && p.mem.charge > 0.0;
            let n = cells(kind);
            if on { c.set_source(p.elems[0], n * lipo_volts(p.mem.charge), n * 0.011 + 0.008) } else { c.set_source(p.elems[0], 0.0, OFF) }
        }
        "gearmotor" => {
            let m = motor("gearmotor").unwrap();
            // Worn brushes conduct badly.
            c.set_source(p.elems[0], s.speed * m.volts, m.ohms / p.wear.left().powf(0.6));
        }
        kind @ ("esc" | "esc_car" | "esc_bot" | "deck") => {
            if kind == "deck" {
                // Closed as long as nothing pushes it, so that a wire that has come off stops the mower too.
                c.set_ohms(p.elems[2], if bumped(&p.mem.input) { 1e7 } else { 30.0 });
            }
            let v = across(c, "BAT+", "BAT-");
            let gives = c.current(p.elems[1]).clamp(0.0, 3.0);
            let volts = (v - 0.6).min(5.0);
            c.set_supply(p.elems[1], if volts > 1.0 { volts } else { 0.0 }, if volts > 1.0 { 3.0 } else { 0.0 });
            // Moves halfway each step, which settles a sagging battery instead of ringing.
            let want = if v > 1.0 { s.amps + gives * 5.0 / (0.85 * v) + 0.02 } else { 0.0 };
            let last = c.current(p.elems[0]);
            c.set_amps(p.elems[0], (last + want.max(0.0)) / 2.0);
        }
        kind @ ("drv8833" | "toy_rx") => {
            let v = if kind == "toy_rx" { across(c, "VCC", "GND") } else { across(c, "VM", "GND") };
            let on = v > 2.7 && !p.mem.broken;
            let mut takes = 0.002;
            for (e, out) in p.elems[1..].iter().zip(s.outs) {
                takes += c.current(*e).max(0.0) * out;
                c.set_source(*e, if on { v * out } else { 0.0 }, if on { 0.4 } else { OFF });
            }
            let last = c.current(p.elems[0]);
            c.set_amps(p.elems[0], if on { (last + takes) / 2.0 } else { 0.0 });
        }
        "rc_ibus" => c.set_source(p.elems[1], if p.mem.alive { 3.3 } else { 0.0 }, 300.0),
        "rc_rx" => {
            let on = p.mem.alive && s.sticks[LINKED] > 0.5;
            for i in 0..CHANNELS {
                c.set_source(p.elems[1 + i], if on { 3.3 * micros(s.sticks[i]) / FRAME_US } else { 0.0 }, 300.0);
            }
        }
        _ => {}
    }
}

/// Whether something pushes a deck's bumper, or it isn't on the ground. The first number for a deck is the litres
/// of grass that its blades meet each second, the second one this.
fn bumped(input: &[f64]) -> bool {
    input[1] > 0.5
}

/// Whether it is a receiver that a transmitter can move.
pub fn hears(kind: &str) -> bool {
    matches!(kind, "rc_rx" | "rc_ibus" | "toy_rx")
}

/// Where the receiver board of a toy has the wires of its two motors.
const TOY_OUTS: [&str; 4] = ["L+", "L-", "R+", "R-"];

/// What such a board does with them. A toy knows only on and off, so it slows down by itself what would turn it
/// too fast to steer: both sides on the spot, and the inner one in a curve.
fn toy_outs(steer: f64, gas: f64) -> [f64; 4] {
    let push = |x: f64| if x.abs() > 0.3 { x.signum() } else { 0.0 };
    let side = |x: f64| [x.max(0.0).min(1.0), (-x).max(0.0).min(1.0)];
    let (gas, steer) = (push(gas), push(steer));
    let (left, right) = if gas == 0.0 { (0.45 * steer, -0.45 * steer) } else { (gas * (1.0 + 0.6 * steer.min(0.0)), gas * (1.0 - 0.6 * steer.max(0.0))) };
    let ([a, b], [c, d]) = (side(left), side(right));
    [a, b, c, d]
}

/// All channels in 32 bytes, as FlySky's receivers send them: two bytes to begin with, 14 channels
/// in microseconds, low byte first, and what is missing from 65535.
fn ibus(sticks: &[f64]) -> Vec<u8> {
    let mut out = vec![0x20, 0x40];
    for i in 0..14 {
        let us = if i < CHANNELS { micros(sticks[i]) as u16 } else { 1500 };
        out.extend(us.to_le_bytes());
    }
    let sum = out.iter().fold(0xFFFFu16, |s, b| s - *b as u16);
    out.extend(sum.to_le_bytes());
    out
}

/// How long a channel's pulse is, for a stick from -1 to 1.
pub fn micros(stick: f64) -> f64 {
    1500.0 + 500.0 * stick.clamp(-1.0, 1.0)
}

/// Whether a motor's leads go to a controller's outputs, and which way it turns then: with two of
/// them swapped it goes the other way.
fn way(out: &[Node], leads: &[Node]) -> Option<f64> {
    let at: Vec<usize> = leads.iter().map(|l| out.iter().position(|o| o == l)).collect::<Option<_>>()?;
    let swapped = (0..at.len()).flat_map(|i| (0..i).map(move |j| (j, i))).filter(|&(j, i)| at[j] > at[i]).count();
    Some(if swapped % 2 == 0 { 1.0 } else { -1.0 })
}

impl Board {
    /// After each solving. Adds the pulses of the receiver to those of the chips, and turns motors.
    /// Returns what receivers send to chips over a serial line.
    pub(super) fn drive_on(&mut self, signals: &mut HashMap<Node, Pin>, events: &mut Vec<Event>) -> Vec<(u32, Vec<u8>)> {
        let mut says = Vec::new();
        if !self.parts.iter().any(|p| is(&p.def.kind)) {
            return says;
        }
        let c = &self.circuit;
        // What each controller does with its motor: volts, and how long they are on.
        let mut pushed: Vec<([Node; 3], f64, f64, usize, f64)> = Vec::new();
        // Pulses for the pins of chips, which are too short for the circuit's steps.
        let mut pulses: Vec<(Node, f64)> = Vec::new();
        for p in self.parts.iter_mut().filter(|p| hears(&p.def.kind)) {
            if p.def.kind == "toy_rx" {
                p.mem.alive = c.v(p.nodes["VCC"]) - c.v(p.nodes["GND"]) > 2.7;
                let s = &mut p.mem.drive;
                // Without its remote it stands still. The third stick says that it is tried on the bench, see Trial.
                let want = if !p.mem.alive || s.sticks[LINKED].max(s.sticks[2]) < 0.5 { [0.0; 4] } else { toy_outs(s.sticks[0], s.sticks[1]) };
                for (out, want) in s.outs.iter_mut().zip(want) {
                    *out += (want - *out).clamp(-STEP / 0.1, STEP / 0.3);  // starts softly, or a light car stands on its tail
                }
                continue;
            }
            p.mem.alive = c.v(p.nodes["5V"]) - c.v(p.nodes["GND"]) > 3.5;
            let s = &mut p.mem.drive;
            s.beat = if s.beat + 1 < if p.def.kind == "rc_ibus" { 7 } else { 20 } { s.beat + 1 } else { 0 };
            if !p.mem.alive || s.sticks[LINKED] < 0.5 {
                continue;
            }
            if p.def.kind == "rc_ibus" {
                if s.beat == 0 {
                    says.push((p.def.id, ibus(&s.sticks)));
                }
            } else {
                // One channel after the other, so that a sketch can measure them in turn.
                if s.beat % 3 == 0 && s.beat < 18 {
                    let i = s.beat as usize / 3;
                    pulses.push((p.nodes[&format!("CH{}", i + 1)], micros(s.sticks[i])));
                }
                for i in 0..CHANNELS {
                    let us = micros(p.mem.drive.sticks[i]);
                    let pin = Pin { mode: PinMode::Output, duty: us / FRAME_US, pulse_us: us, period_us: FRAME_US, ..Default::default() };
                    signals.entry(p.nodes[&format!("CH{}", i + 1)]).or_insert(pin);
                }
            }
        }
        for (i, p) in self.parts.iter_mut().enumerate() {
            let across = |a: &str, b: &str| c.v(p.nodes[a]) - c.v(p.nodes[b]);
            let id = p.def.id;
            let s = &mut p.mem.drive;
            match p.def.kind.as_str() {
                "lipo2s" | "lipo3s" => {
                    let mah = if p.def.value > 0.0 { p.def.value } else { 2200.0 };
                    p.mem.charge = (p.mem.charge - p.amps.max(0.0) * STEP / 3.6 / mah).max(0.0);
                    p.mem.heat = (p.mem.heat + (p.amps / 110.0 - 1.0) * STEP).clamp(0.0, 1.0);
                    if p.mem.heat > 0.03 {
                        p.mem.heat = 0.0;
                        p.mem.input[0] = 0.0;
                        events.push(Event { part: id, what: "battery_short" });
                    }
                }
                kind @ ("esc" | "esc_car" | "esc_bot") => {
                    let volts = across("BAT+", "BAT-");
                    let pulse = signals.get(&p.nodes["SIG"]).filter(|x| (800.0..2300.0).contains(&x.pulse_us) && x.period_us < 30_000.0);
                    s.quiet = if pulse.is_some() { 0.0 } else { s.quiet + STEP };
                    let (at, rests, wait) = match pulse.map(|x| x.pulse_us) {
                        None => (0.0, false, 1.0),
                        Some(us) if kind == "esc" => (((us - 1050.0) / 900.0).clamp(0.0, 1.0), us < 1090.0, 1.0),
                        Some(us) => {
                            let at = ((us - 1500.0) / 450.0).clamp(-1.0, 1.0);
                            // The one for robots doesn't wait for a stop: a hammer may rest pulled back.
                            let (rests, wait) = if kind == "esc_bot" { (true, 0.2) } else { (at.abs() < 0.08, 0.6) };
                            (if at.abs() < 0.05 { 0.0 } else { at }, rests, wait)
                        }
                    };
                    p.mem.alive = volts > 5.5;
                    s.rested = if rests && p.mem.alive { s.rested + STEP } else { 0.0 };
                    s.armed = p.mem.alive && s.quiet < 1.0 && (s.armed || s.rested > wait);
                    let want = if s.armed && s.quiet < 0.1 { at } else { 0.0 };
                    // It follows within some hundredths of a second, as they do.
                    s.throttle += (want - s.throttle).clamp(-STEP / 0.03, STEP / 0.03);
                    p.mem.trouble = if !p.mem.alive { "no_battery" } else if s.quiet > 0.5 { "no_signal" } else if !s.armed { "not_armed" } else { "" };
                    s.amps = 0.0;
                    let out = [p.nodes["A"], p.nodes["B"], p.nodes["C"]];
                    // The brushless one eases a heavy blade into turning, or a robot would throw itself over.
                    pushed.push((out, if s.armed { volts } else { 0.0 }, s.throttle, i, match kind { "esc" => 20.0, "esc_bot" => 10.0, _ => 60.0 }));
                }
                "deck" => {
                    let volts = across("BAT+", "BAT-");
                    p.mem.alive = volts > 5.5;
                    let asked = signals.get(&p.nodes["BLADE"]).map_or((across("BLADE", "GND") > 1.6) as u8 as f64, |x| x.duty);
                    let free = p.mem.alive && !bumped(&p.mem.input);
                    let want = if free && asked > 0.1 { asked } else { 0.0 };
                    // Starts softly, and brakes at once.
                    s.throttle = if want > s.throttle { (s.throttle + STEP / 0.8).min(want) } else { want };
                    let m = BLADE;
                    let back = s.speed * m.volts;
                    let amps = if s.throttle > 0.0 { ((s.throttle * volts - back) / m.ohms).clamp(0.0, BLADE_AMPS) } else { -(back / m.ohms).min(BLADE_AMPS) };
                    let grass = if s.speed > BLADE_CUTS { GRASS * p.mem.input[0].max(0.0) / s.speed } else { 0.0 };
                    let load = m.hold + 1.5e-7 * s.speed * s.speed + grass;
                    s.speed = (s.speed + (amps * m.volts - load) / m.inertia * STEP).max(0.0);
                    s.amps = s.throttle * amps.max(0.0);
                    let slow = want > 0.0 && s.throttle >= want && s.speed < BLADE_CUTS;
                    p.mem.trouble = if !p.mem.alive { "no_battery" } else if !free { "pushed" } else if slow { "blades_slow" } else { "" };
                }
                "drv8833" => {
                    let on = across("VM", "GND") > 2.7;
                    p.mem.alive = on;
                    if across("VM", "GND") > 12.0 && !p.mem.broken {
                        p.mem.broken = true;
                        events.push(Event { part: id, what: "module_burnt" });
                    }
                    for (i, pin) in ["IN1", "IN2", "IN3", "IN4"].iter().enumerate() {
                        let level = signals.get(&p.nodes[*pin]).map_or((across(pin, "GND") > 1.6) as u8 as f64, |x| x.duty);
                        s.outs[i] = if on { level } else { 0.0 };
                    }
                }
                _ => {}
            }
        }
        let mut takes: Vec<(usize, f64)> = Vec::new();
        let mut turned: Vec<usize> = Vec::new();
        for p in &mut self.parts {
            let Some(m) = motor(&p.def.kind) else { continue };
            let (left, stuck) = (p.wear.left(), p.wear.is("stuck"));
            let s = &mut p.mem.drive;
            let amps = if p.def.kind == "gearmotor" {
                -p.amps
            } else {
                let leads: Vec<Node> = pins(&p.def.kind).iter().map(|l| p.nodes[*l]).collect();
                pushed.iter().find_map(|&(out, volts, on, esc, most)| {
                    let on = on * way(&out[..leads.len()], &leads)?;
                    turned.push(esc);
                    // Switched off, it lets the motor run out. The one for robots, with a limit of 10 A, brakes.
                    let amps = if volts == 0.0 || on == 0.0 && most != 10.0 { 0.0 } else { ((on * volts - s.speed * m.volts) / m.ohms).clamp(-most, most) };
                    takes.push((esc, on * amps));
                    Some(amps)
                }).unwrap_or(0.0)
            };
            s.amps = amps;
            s.torque = amps * m.volts * m.good;
            if s.carried > 0 {
                s.carried -= 1;
            } else {
                let free = s.speed + s.torque / m.inertia * STEP;
                // Dry bearings hold it back.
                s.speed = if stuck { 0.0 } else { free.signum() * (free.abs() - m.hold * (1.3 - 0.3 * left) / m.inertia * STEP).max(0.0) };
            }
            p.mem.alive = s.speed.abs() > 0.5;
        }
        for (i, amps) in takes {
            self.parts[i].mem.drive.amps += amps.max(-3.0);
        }
        for &(.., i, _) in &pushed {
            if self.parts[i].mem.trouble.is_empty() && !turned.contains(&i) {
                self.parts[i].mem.trouble = "no_motor";
            }
        }
        for (node, us) in pulses {
            for p in self.parts.iter_mut().filter(|p| p.mem.alive) {
                let gpio = p.pins.iter().find(|x| x.node == node).map(|x| x.gpio);
                if let (Some(gpio), Some(chip)) = (gpio, &mut p.mem.chip) {
                    chip.pulse_in(gpio, (us * 1000.0) as u32);
                }
            }
        }
        says
    }

    /// The same without any power anywhere.
    pub(super) fn drive_dark(&mut self) {
        for p in self.parts.iter_mut().filter(|p| is(&p.def.kind)) {
            let s = &mut p.mem.drive;
            (s.throttle, s.amps, s.torque, s.armed, s.rested, s.quiet) = (0.0, 0.0, 0.0, false, 0.0, 9.0);
            s.outs = [0.0; 4];
            p.mem.alive = false;
            p.mem.trouble = if p.def.kind.starts_with("esc") || p.def.kind == "deck" { "no_battery" } else { "" };
            if p.def.kind == "deck" {
                s.speed = (s.speed - 0.2 / BLADE.inertia * STEP).max(0.0);
            }
            if let Some(m) = motor(&p.def.kind) {
                if s.carried > 0 {
                    s.carried -= 1;
                } else {
                    s.speed = s.speed.signum() * (s.speed.abs() - m.hold / m.inertia * STEP).max(0.0);
                }
            }
        }
    }
}

/// What a part of this file shows: a motor its turns a second, a controller its push, a battery its
/// charge, and the receiver how many channels it hears.
pub(super) fn look(p: &Part, c: &Circuit, l: &mut super::Look) {
    let across = |a: &str, b: &str| c.v(p.nodes[a]) - c.v(p.nodes[b]);
    let s = &p.mem.drive;
    match p.def.kind.as_str() {
        "lipo2s" | "lipo3s" => {
            l.level = p.mem.charge;
            l.powered = p.mem.input[0] > 0.5;
            l.volts = across("+", "-");
        }
        "esc" | "esc_car" | "esc_bot" => {
            (l.level, l.amps, l.volts) = (s.throttle, s.amps, across("BAT+", "BAT-"));
            l.powered = s.armed;
        }
        "deck" => {
            (l.level, l.amps, l.volts) = (s.speed / BLADE_CUTS, s.amps, across("BAT+", "BAT-"));
            l.powered = p.mem.alive;
        }
        "drv8833" => l.volts = across("VM", "GND"),
        "rc_rx" | "rc_ibus" | "toy_rx" => l.level = (p.mem.alive && s.sticks[LINKED] > 0.5) as u8 as f64,
        _ => (l.level, l.amps) = (s.speed / std::f64::consts::TAU, s.amps),
    }
}

impl Drive for Board {
    fn shaft(&mut self, part: u32) -> Option<(f64, f64, f64)> {
        let p = self.part(part)?;
        let m = motor(&p.def.kind)?;
        // One that is stuck locks its wheel, and worn bearings hold it back.
        let hold = if p.wear.is("stuck") { 2.0 } else { m.hold * (1.3 - 0.3 * p.wear.left()) };
        Some((p.mem.drive.torque, hold, m.inertia))
    }

    fn turned(&mut self, part: u32, speed: f64) {
        if let Some(p) = self.part(part) {
            (p.mem.drive.speed, p.mem.drive.carried) = (speed, 3);
        }
    }

    fn servo(&mut self, part: u32) -> Option<f64> {
        self.part(part).filter(|p| p.def.kind.starts_with("servo")).map(|p| p.mem.angle)
    }

    fn sees(&mut self, part: u32, what: [f64; 4]) {
        if let Some(p) = self.part(part) {
            if let Some(s) = &p.mem.slot {
                s.lock().unwrap().dev.sees(what);
            } else {
                p.mem.cut = if what[0] > 0.5 { 3 } else { 0 };
            }
        }
    }

    fn strained(&mut self, part: u32, torque: f64) {
        if let Some(p) = self.part(part) {
            let s = &mut p.mem.drive;
            (s.torque, s.carried) = (s.torque + (torque.abs() - s.torque) * 0.05, 3);
        }
    }
}
