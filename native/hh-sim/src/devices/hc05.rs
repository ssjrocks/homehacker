//! HC-05: a serial cable without the cable. What a chip sends it comes out of the serial port of
//! the laptop, chip or other module it is connected to over Bluetooth, and the other way round.

use crate::bt::{Addr, Host, LOST, Stage, bluetooth};
use serde::{Deserialize, Serialize};
use std::path::PathBuf;

/// What it keeps when its power is off.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(default)]
struct Settings {
    name: String,
    pin: String,
    baud: u32,
    /// It connects to another module by itself, instead of waiting for somebody.
    master: bool,
    /// Which one: that with this address, or any.
    bind: Option<Addr>,
}

impl Default for Settings {
    fn default() -> Self {
        Self { name: "HC-05".into(), pin: "1234".into(), baud: 9600, master: false, bind: None }
    }
}

pub struct Hc05 {
    id: u32,
    file: PathBuf,
    set: Settings,
    on: bool,
    /// It takes commands, and does so at 38400 baud because its EN pin was high from the start.
    commands: bool,
    fixed: bool,
    baud: u32,
    line: Vec<u8>,
    out: Vec<u8>,
    /// Bytes that fit through its wire by now.
    room: f64,
    wait: f64,
}

fn short(a: Addr) -> String {
    format!("{:x}:{:x}:{:x}", u16::from_be_bytes([a[0], a[1]]), a[2], u32::from_be_bytes([0, a[3], a[4], a[5]]))
}

fn parse(text: &str) -> Option<Addr> {
    let n: Vec<u32> = text.split([',', ':']).map(|p| u32::from_str_radix(p.trim(), 16).ok()).collect::<Option<_>>()?;
    let [a, b, c] = n[..] else { return None };
    let ([_, _, a, b1], [_, x, y, z]) = (a.to_be_bytes(), c.to_be_bytes());
    Some([a, b1, b as u8, x, y, z])
}

impl Hc05 {
    pub fn new(id: u32, file: PathBuf) -> Self {
        let set: Settings = std::fs::read(&file).ok().and_then(|b| serde_json::from_slice(&b).ok()).unwrap_or_default();
        let baud = set.baud;
        Self { id, file, set, on: false, commands: false, fixed: false, baud, line: Vec::new(), out: Vec::new(), room: 0.0, wait: 0.0 }
    }

    fn addr(&self) -> Addr {
        let [_, a, b, c] = self.id.to_be_bytes();
        [0x98, 0xD3, 0x31, a, b, c]
    }

    /// Bits a second on its wires.
    pub fn baud(&self) -> u32 {
        self.baud
    }

    pub fn connected(&self) -> bool {
        self.on && bluetooth().hosts.get(&self.id).is_some_and(|h| h.stage == Stage::Ready)
    }

    /// What its light shows: 0 off, 1 waiting for a connection, 2 connected, 3 taking commands.
    pub fn light(&self) -> u8 {
        if !self.on { 0 } else if self.fixed { 3 } else { 1 + self.connected() as u8 }
    }

    /// `key`: its EN pin is high.
    pub fn power(&mut self, on: bool, key: bool) {
        if on == self.on {
            return;
        }
        self.on = on;
        (self.commands, self.fixed) = (on && key, on && key);
        self.baud = if self.fixed { 38400 } else { self.set.baud };
        self.line.clear();
        self.out.clear();
        self.wait = 0.5;
        let mut b = bluetooth();
        b.silence(self.id);
        b.hosts.remove(&self.id);
        if on && !self.fixed {
            let mut host = Host::new(self.addr(), &self.set.name, [0, 0x1F, 0]).listening(&self.set.pin);
            host.open = !self.set.master;
            b.hosts.insert(self.id, host);
        }
    }

    /// Bytes from the chip.
    pub fn hear(&mut self, data: &[u8]) {
        if !self.on {
            return;
        }
        if !self.commands {
            bluetooth().with(self.id, |h| h.send(data));
            return;
        }
        for &b in data {
            if b == b'\n' {
                let line = std::mem::take(&mut self.line);
                self.command(String::from_utf8_lossy(&line).trim());
            } else if self.line.len() < 80 {
                self.line.push(b);
            }
        }
    }

    /// Time passes. Gives the bytes that get to the chip.
    pub fn step(&mut self, key: bool, dt: f64) -> Vec<u8> {
        if !self.on {
            return Vec::new();
        }
        self.commands = self.fixed || key;
        self.out.extend(bluetooth().hosts.get_mut(&self.id).map(|h| h.take()).unwrap_or_default());
        self.wait -= dt;
        if self.set.master && !self.commands && self.wait <= 0.0 {
            self.wait = 1.5;
            self.call();
        }
        self.room = (self.room + self.baud as f64 / 10.0 * dt).min(16.0);
        let n = (self.room as usize).min(self.out.len());
        self.room -= n as f64;
        self.out.drain(..n).collect()
    }

    /// Connects to the module it is bound to, or to the nearest one.
    fn call(&mut self) {
        let mut b = bluetooth();
        if b.hosts.get(&self.id).is_none_or(|h| h.stage != Stage::Idle) {
            return;
        }
        let found = b.seen(self.id).into_iter().find(|s| {
            !s.le && s.open && s.rssi as f64 > LOST && self.set.bind.map_or(s.class == [0, 0x1F, 0], |a| a == s.addr)
        });
        if let Some(to) = found {
            b.connect(self.id, to.addr, false);
        }
    }

    fn say(&mut self, text: &str) {
        self.out.extend(text.bytes());
        self.out.extend(b"\r\n");
    }

    fn command(&mut self, line: &str) {
        let Some(line) = line.get(..2).filter(|s| s.eq_ignore_ascii_case("AT")).map(|_| &line[2..]) else {
            return self.say("ERROR:(0)");
        };
        let line = line.strip_prefix('+').unwrap_or(line);
        let (name, value) = match line.split_once('=') {
            Some((n, v)) => (n.to_ascii_uppercase(), Some(v.trim())),
            None => (line.to_ascii_uppercase(), None),
        };
        let old = self.set.clone();
        let s = &mut self.set;
        let answer = match (name.as_str(), value) {
            ("" | "RESET", None) => String::new(),
            ("ORGL", None) => {
                *s = Settings::default();
                String::new()
            }
            ("VERSION?" | "VERSION", None) => "+VERSION:2.0-20100601".into(),
            ("ADDR?", None) => format!("+ADDR:{}", short(self.addr())),
            ("NAME?" | "NAME", None) => format!("+NAME:{}", s.name),
            ("PSWD?", None) => format!("+PSWD:{}", s.pin),
            ("UART?", None) => format!("+UART:{},0,0", s.baud),
            ("ROLE?", None) => format!("+ROLE:{}", s.master as u8),
            ("CMODE?", None) => format!("+CMODE:{}", s.bind.is_none() as u8),
            ("BIND?", None) => format!("+BIND:{}", short(s.bind.unwrap_or_default())),
            ("STATE?", None) => format!("+STATE:{}", if self.connected() { "CONNECTED" } else { "INITIALIZED" }),
            ("INQ", None) => {
                let seen = bluetooth().seen(self.id);
                let each = seen.iter().filter(|s| !s.le).map(|s| format!("+INQ:{},1F00,{:04X}", short(s.addr), s.rssi as i16));
                each.collect::<Vec<_>>().join("\r\n")
            }
            ("NAME", Some(v)) if (1..=20).contains(&v.len()) => {
                s.name = v.into();
                String::new()
            }
            ("PSWD", Some(v)) if (1..=16).contains(&v.trim_matches('"').len()) => {
                s.pin = v.trim_matches('"').into();
                String::new()
            }
            ("UART", Some(v)) => {
                const SPEEDS: [u32; 9] = [4800, 9600, 19200, 38400, 57600, 115200, 230400, 460800, 921600];
                match v.split(',').next().and_then(|v| v.trim().parse().ok()).filter(|v| SPEEDS.contains(v)) {
                    Some(baud) => s.baud = baud,
                    None => return self.say("ERROR:(1C)"),
                }
                String::new()
            }
            ("ROLE", Some("0" | "1")) => {
                s.master = value == Some("1");
                String::new()
            }
            ("CMODE", Some("1")) => {
                s.bind = None;
                String::new()
            }
            ("CMODE", Some("0")) => {
                s.bind = s.bind.or(Some([0; 6]));
                String::new()
            }
            ("BIND", Some(v)) => {
                let Some(a) = parse(v) else { return self.say("ERROR:(1C)") };
                s.bind = Some(a);
                String::new()
            }
            _ => return self.say("ERROR:(0)"),
        };
        if self.set != old
            && let Some(dir) = self.file.parent()
        {
            let _ = std::fs::create_dir_all(dir);
            let _ = std::fs::write(&self.file, serde_json::to_vec(&self.set).unwrap_or_default());
        }
        if !answer.is_empty() {
            self.say(&answer);
        }
        self.say("OK");
        if name == "RESET" {
            let rest = std::mem::take(&mut self.out);
            self.power(false, false);
            self.power(true, false);
            self.out = rest;
        }
    }
}

impl Drop for Hc05 {
    fn drop(&mut self) {
        self.power(false, false);
    }
}
