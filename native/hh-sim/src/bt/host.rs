//! The Bluetooth host of a laptop or an HC-05: a serial port over classic Bluetooth, from either
//! side, and for a laptop the client side of Low Energy.

use super::{Addr, Seen};
use std::collections::VecDeque;

/// Channels with a fixed number.
const SIGNALS: u16 = 1;
const ATTRIBUTES: u16 = 4;
const LE_SIGNALS: u16 = 5;
const SECURITY: u16 = 6;
/// What the other channels are for.
const DISCOVERY: u16 = 1;
const SERIAL: u16 = 3;
/// The serial port's number on the game's own devices.
const PORT: u8 = 1;
/// Bytes in one packet of the serial port, and how many of those the other side may send at once.
const FRAME: usize = 660;
const CREDITS: u8 = 7;
const MTU: u16 = 247;
/// Kinds of packets on a serial connection.
const OPEN: u8 = 0x2F;
const AGREED: u8 = 0x63;
const NOT_THERE: u8 = 0x0F;
const CLOSE: u8 = 0x43;
const DATA: u8 = 0xEF;
/// Seconds to connect in.
const TOO_LONG: f64 = 12.0;

/// The serial service of most Bluetooth LE sketches (from Nordic): what to write to, and what to
/// listen to, lowest byte first as on the air.
fn uart_service(n: u8) -> [u8; 16] {
    [0x9E, 0xCA, 0xDC, 0x24, 0x0E, 0xE5, 0xA9, 0xE0, 0x93, 0xF3, 0xA3, 0xB5, n, 0, 0x40, 0x6E]
}

#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub enum Stage {
    #[default]
    Idle,
    Calling,
    /// Finding out what there is.
    Asking,
    Ready,
}

/// A value that a Low Energy device offers.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Entry {
    pub service: String,
    pub id: String,
    pub handle: u16,
    /// Bits: 2 read, 4 write without an answer, 8 write, 16 notify, 32 indicate.
    pub can: u8,
    pub value: Vec<u8>,
    /// It tells of changes, and the handle of the switch for that.
    pub told: bool,
    switch: u16,
    end: u16,
}

struct Channel {
    mine: u16,
    theirs: u16,
    kind: u16,
    /// Each side has to agree to the other's settings.
    set: [bool; 2],
}

/// The serial connection inside a channel.
struct Serial {
    channel: u16,
    /// This side made it.
    first: bool,
    port: u8,
    open: bool,
    /// Packets this side may still send, and those the other one may.
    may: u32,
    they: u8,
    counts: bool,
    frame: usize,
}

struct Session {
    handle: u16,
    le: bool,
    first: bool,
    channels: Vec<Channel>,
    number: u8,
    serial: Option<Serial>,
    /// Known by its PIN, where that matters. Until then a request for the serial port waits.
    trusted: bool,
    held: Option<(u8, u16)>,
    /// Requests to a Low Energy device, one at a time.
    asked: Option<Vec<u8>>,
    asks: VecDeque<Vec<u8>>,
    mtu: usize,
    services: Vec<(u16, u16, String)>,
}

#[derive(Default)]
pub struct Host {
    pub addr: Addr,
    pub name: String,
    pub class: [u8; 3],
    /// Others can connect to its serial port, once they know its PIN.
    pub open: bool,
    pub pin: String,
    pub peer: Addr,
    pub peer_name: String,
    pub stage: Stage,
    /// Why the last connection failed or ended.
    pub failed: String,
    pub entries: Vec<Entry>,
    session: Option<Session>,
    inbox: Vec<u8>,
    waiting: VecDeque<u8>,
    out: Vec<(u16, u16, Vec<u8>)>,
    ends: Option<u16>,
    time: f64,
}

fn check(of: &[u8]) -> u8 {
    let crc = of.iter().fold(0xFFu8, |c, b| (0..8).fold(c ^ b, |c, _| if c & 1 == 1 { c >> 1 ^ 0xE0 } else { c >> 1 }));
    0xFF - crc
}

fn two(p: &[u8], at: usize) -> u16 {
    p.get(at..at + 2).map_or(0, |b| u16::from_le_bytes([b[0], b[1]]))
}

fn uuid(b: &[u8]) -> String {
    let hex = |b: &[u8]| b.iter().rev().map(|b| format!("{b:02X}")).collect::<String>();
    match b.len() {
        16 => [&b[12..], &b[10..12], &b[8..10], &b[6..8], &b[..6]].map(hex).join("-"),
        _ => hex(b),
    }
}

impl Host {
    pub fn new(addr: Addr, name: &str, class: [u8; 3]) -> Self {
        Self { addr, name: name.into(), class, ..Default::default() }
    }

    /// Lets others connect to its serial port, once they know a PIN.
    pub fn listening(self, pin: &str) -> Self {
        Self { open: true, pin: pin.into(), ..self }
    }

    pub(super) fn shows(&self, id: u32) -> Option<Seen> {
        self.open.then(|| Seen {
            id, addr: self.addr, random: false, le: false, name: self.name.clone(), rssi: 0, class: self.class,
            open: true, data: Vec::new(), more: Vec::new(), kind: 0,
        })
    }

    pub fn busy(&self) -> bool {
        self.session.is_some()
    }

    /// Whether the connection is a Low Energy one.
    pub fn is_le(&self) -> bool {
        self.session.as_ref().is_some_and(|s| s.le)
    }

    pub fn fail(&mut self, why: &str) {
        (self.stage, self.failed) = (Stage::Idle, why.into());
    }

    pub fn close(&mut self) {
        self.ends = self.session.take().map(|s| s.handle);
        self.out.clear();
        self.waiting.clear();
        self.entries.clear();
        self.stage = Stage::Idle;
        self.failed.clear();
    }

    /// Bytes for the serial port of the other side.
    pub fn send(&mut self, data: &[u8]) {
        if self.stage == Stage::Ready {
            self.waiting.extend(data);
            self.push();
        }
    }

    pub fn take(&mut self) -> Vec<u8> {
        std::mem::take(&mut self.inbox)
    }

    /// Whether bytes go over a serial port, in both directions.
    pub fn has_serial(&self) -> bool {
        self.stage == Stage::Ready && (!self.is_le() || self.uart(2).is_some())
    }

    fn uart(&self, n: u8) -> Option<usize> {
        let id = uuid(&uart_service(n));
        self.entries.iter().position(|e| e.id == id)
    }

    pub(super) fn take_out(&mut self) -> (Vec<(u16, u16, Vec<u8>)>, Option<u16>) {
        (std::mem::take(&mut self.out), self.ends.take())
    }

    pub(super) fn tick(&mut self, dt: f64) {
        self.time = if matches!(self.stage, Stage::Calling | Stage::Asking) { self.time + dt } else { 0.0 };
        if self.time > TOO_LONG {
            self.close();
            self.fail("It took too long to answer.");
        }
    }

    /// A link is there. Says whether the other side has to give its PIN.
    pub(super) fn joined(&mut self, handle: u16, le: bool, first: bool) -> bool {
        self.inbox.clear();
        self.waiting.clear();
        self.entries.clear();
        self.failed.clear();
        self.stage = Stage::Asking;
        let trusted = first || self.pin.is_empty();
        self.session = Some(Session {
            handle, le, first, channels: Vec::new(), number: 0, serial: None, trusted, held: None, asked: None,
            asks: VecDeque::new(), mtu: 23, services: Vec::new(),
        });
        if le {
            self.ask([&[2], &MTU.to_le_bytes()[..]].concat());
            self.ask_services(1);
        } else if first {
            self.dial(DISCOVERY);
        }
        !trusted
    }

    pub(super) fn parted(&mut self, handle: u16, reason: u8) {
        if self.session.as_ref().is_none_or(|s| s.handle != handle) {
            return;
        }
        self.session = None;
        self.waiting.clear();
        self.stage = Stage::Idle;
        if self.failed.is_empty() {
            self.failed = match reason {
                super::BAD_PIN | super::NO_KEY => "Wrong PIN.",
                super::TIMED_OUT => "Out of range.",
                super::POWERED_OFF => "It was switched off.",
                _ => "The other side ended the connection.",
            }
            .into();
        }
    }

    pub(super) fn paired(&mut self, handle: u16, fine: bool) {
        let Some(s) = self.session.as_mut().filter(|s| s.handle == handle && fine) else { return };
        s.trusted = true;
        if let Some((number, theirs)) = s.held.take() {
            self.accept(number, theirs, SERIAL);
        }
    }

    pub(super) fn frame(&mut self, handle: u16, channel: u16, p: &[u8]) {
        let Some(s) = self.session.as_ref().filter(|s| s.handle == handle) else { return };
        match channel {
            SIGNALS | LE_SIGNALS => self.signals(channel, p),
            ATTRIBUTES => self.attributes(p),
            // Pairing isn't something a laptop can do here.
            SECURITY => {
                if !matches!(p.first(), Some(5)) {
                    self.say(SECURITY, vec![5, 5]);
                }
            }
            _ => {
                let Some(c) = s.channels.iter().find(|c| c.mine == channel) else { return };
                match c.kind {
                    DISCOVERY => self.discovery(channel, p),
                    SERIAL => self.serial(p),
                    _ => {}
                }
            }
        }
    }

    // ---- channels

    fn say(&mut self, channel: u16, data: Vec<u8>) {
        if let Some(s) = &self.session {
            self.out.push((s.handle, channel, data));
        }
    }

    /// Something for the other end of a channel of this side.
    fn tell(&mut self, mine: u16, data: Vec<u8>) {
        let to = self.session.as_ref().and_then(|s| s.channels.iter().find(|c| c.mine == mine)).map(|c| c.theirs);
        if let Some(to) = to {
            self.say(to, data);
        }
    }

    fn signal(&mut self, code: u8, number: Option<u8>, data: &[&[u8]]) {
        let Some(s) = &mut self.session else { return };
        let on = if s.le { LE_SIGNALS } else { SIGNALS };
        let number = number.unwrap_or_else(|| {
            s.number = s.number % 255 + 1;
            s.number
        });
        let data = data.concat();
        self.say(on, [&[code, number], &(data.len() as u16).to_le_bytes()[..], &data].concat());
    }

    /// Adds a channel, and gives its number on this side.
    fn channel(&mut self, theirs: u16, kind: u16) -> u16 {
        let s = self.session.as_mut().unwrap();
        let mine = (0x40..).find(|n| s.channels.iter().all(|c| c.mine != *n)).unwrap();
        s.channels.push(Channel { mine, theirs, kind, set: [false; 2] });
        mine
    }

    fn dial(&mut self, kind: u16) {
        let mine = self.channel(0, kind);
        self.signal(2, None, &[&kind.to_le_bytes(), &mine.to_le_bytes()]);
    }

    fn accept(&mut self, number: u8, theirs: u16, kind: u16) {
        let mine = self.channel(theirs, kind);
        self.signal(3, Some(number), &[&mine.to_le_bytes(), &theirs.to_le_bytes(), &[0; 4]]);
        self.configure(theirs);
    }

    fn configure(&mut self, theirs: u16) {
        self.signal(4, None, &[&theirs.to_le_bytes(), &[0, 0, 1, 2], &(FRAME as u16 + 12).to_le_bytes()]);
    }

    fn signals(&mut self, on: u16, p: &[u8]) {
        let mut rest = p;
        while rest.len() >= 4 {
            let (code, number, len) = (rest[0], rest[1], two(rest, 2) as usize);
            let Some(d) = rest.get(4..4 + len) else { return };
            rest = &rest[4 + len..];
            if on == LE_SIGNALS {
                if code == 0x12 {
                    self.signal(0x13, Some(number), &[&[0, 0]]); // other timing is fine
                }
                continue;
            }
            self.one_signal(code, number, d);
        }
    }

    fn one_signal(&mut self, code: u8, number: u8, d: &[u8]) {
        let (a, b) = (two(d, 0), two(d, 2));
        let s = self.session.as_mut().unwrap();
        match code {
            2 => match a {
                SERIAL if !s.trusted => {
                    s.held = Some((number, b));
                    self.signal(3, Some(number), &[&[0, 0], &b.to_le_bytes(), &[1, 0, 1, 0]]);
                }
                DISCOVERY | SERIAL => self.accept(number, b, a),
                _ => self.signal(3, Some(number), &[&[0, 0], &b.to_le_bytes(), &[2, 0, 0, 0]]),
            },
            3 => {
                let Some(i) = s.channels.iter().position(|c| c.mine == b) else { return };
                match two(d, 4) {
                    0 => {
                        s.channels[i].theirs = a;
                        self.configure(a);
                    }
                    1 => {}
                    _ => {
                        s.channels.remove(i);
                        self.close();
                        self.fail("It has no serial port.");
                    }
                }
            }
            4 => {
                let Some(c) = s.channels.iter_mut().find(|c| c.mine == a) else { return };
                c.set[1] = true;
                let theirs = c.theirs;
                self.signal(5, Some(number), &[&theirs.to_le_bytes(), &[0; 4]]);
                self.opened(a);
            }
            5 => {
                let Some(c) = s.channels.iter_mut().find(|c| c.mine == a) else { return };
                c.set[0] = true;
                self.opened(a);
            }
            6 => {
                self.signal(7, Some(number), &[&d[..d.len().min(4)]]);
                let s = self.session.as_mut().unwrap();
                s.channels.retain(|c| c.mine != a);
                if s.serial.as_ref().is_some_and(|x| x.channel == a) {
                    self.hang_up("The other side ended the connection.");
                }
            }
            8 => self.signal(9, Some(number), &[d]),
            10 => match a {
                2 => self.signal(11, Some(number), &[&[2, 0, 0, 0], &[0x80, 0, 0, 0]]),
                3 => self.signal(11, Some(number), &[&[3, 0, 0, 0], &[2, 0, 0, 0, 0, 0, 0, 0]]),
                _ => self.signal(11, Some(number), &[&a.to_le_bytes(), &[1, 0]]),
            },
            _ => {}
        }
    }

    fn hang_up(&mut self, why: &str) {
        let handle = self.session.take().map(|s| s.handle);
        self.waiting.clear();
        self.fail(why);
        self.ends = handle;
    }

    /// Both sides agreed on a channel's settings?
    fn opened(&mut self, mine: u16) {
        let s = self.session.as_mut().unwrap();
        let Some(c) = s.channels.iter().find(|c| c.mine == mine && c.set == [true; 2]) else { return };
        let (kind, first) = (c.kind, s.first);
        match kind {
            // Which port is the serial one?
            DISCOVERY if first => {
                self.tell(mine, vec![6, 0, 1, 0, 13, 0x35, 3, 0x19, 0x11, 0x01, 2, 0, 0x35, 3, 0x09, 0, 4, 0]);
            }
            SERIAL if s.serial.as_ref().is_none_or(|x| x.channel != mine) => {
                let port = s.serial.as_ref().map_or(PORT, |x| x.port);
                s.serial = Some(Serial { channel: mine, first, port, open: false, may: 0, they: 0, counts: false, frame: 127 });
                if first {
                    self.packet(0, OPEN | 0x10, true, &[]);
                }
            }
            _ => {}
        }
    }

    // ---- service discovery

    fn discovery(&mut self, mine: u16, p: &[u8]) {
        let (Some(&kind), id) = (p.first(), p.get(1..3).unwrap_or(&[0, 0]).to_vec()) else { return };
        let answer = |kind: u8, body: &[u8]| [&[kind], &id[..], &(body.len() as u16).to_be_bytes(), body].concat();
        // Is it about the serial port? Its number comes in a short form, or in the long one.
        let ours = |p: &[u8]| {
            let about = |u: &[u8]| [0x1101u16, 0x0100, 0x0003, 0x1002].iter().any(|n| u == n.to_be_bytes());
            self.open && (p.windows(3).any(|w| w[0] == 0x19 && about(&w[1..])) || p.windows(9).any(|w| w[0] == 0x1C && about(&w[3..5]) && w[5..] == [0, 0, 0x10, 0]))
        };
        match kind {
            // The answer to this side's question.
            7 => {
                let port = p.windows(5).find(|w| w[..4] == [0x19, 0, 3, 8]).map(|w| w[4]);
                let Some(port) = port else {
                    return self.hang_up("It has no serial port.");
                };
                let s = self.session.as_mut().unwrap();
                s.serial = Some(Serial { channel: 0, first: true, port, open: false, may: 0, they: 0, counts: false, frame: 127 });
                let theirs = s.channels.iter().find(|c| c.mine == mine).map_or(0, |c| c.theirs);
                s.channels.retain(|c| c.mine != mine);
                self.signal(6, None, &[&theirs.to_le_bytes(), &mine.to_le_bytes()]);
                self.dial(SERIAL);
            }
            2 => {
                let found = ours(&p[5..]);
                let body: &[u8] = if found { &[0, 1, 0, 1, 0, 1, 0, 1, 0] } else { &[0, 0, 0, 0, 0] };
                self.tell(mine, answer(3, body));
            }
            4 | 6 => {
                let name = self.name.as_bytes();
                let record = [
                    &[0x09, 0, 0, 0x0A, 0, 1, 0, 1][..],
                    &[0x09, 0, 1, 0x35, 3, 0x19, 0x11, 0x01],
                    &[0x09, 0, 4, 0x35, 12, 0x35, 3, 0x19, 0x01, 0, 0x35, 5, 0x19, 0, 3, 8, PORT],
                    &[0x09, 0, 5, 0x35, 3, 0x19, 0x10, 0x02],
                    &[0x09, 1, 0, 0x25, name.len() as u8],
                    name,
                ]
                .concat();
                let record = [&[0x35, record.len() as u8][..], &record].concat();
                let list = match (kind, ours(&p[5..])) {
                    (4, _) => record,
                    (_, true) => [&[0x35, record.len() as u8][..], &record].concat(),
                    _ => vec![0x35, 0],
                };
                self.tell(mine, answer(kind + 1, &[&(list.len() as u16).to_be_bytes()[..], &list, &[0]].concat()));
            }
            _ => {}
        }
    }

    // ---- the serial port

    /// A packet of the serial protocol. `asks`: it is a question or data, not an answer.
    fn packet(&mut self, line: u8, control: u8, asks: bool, data: &[u8]) {
        let Some(x) = self.session.as_ref().and_then(|s| s.serial.as_ref()) else { return };
        let mine = x.channel;
        let head = [line << 2 | ((asks == x.first) as u8) << 1 | 1, control];
        let credit = control == DATA | 0x10;
        let n = data.len() - credit as usize;
        let len = if n < 128 { vec![(n as u8) << 1 | 1] } else { vec![(n as u8) << 1, (n >> 7) as u8] };
        let sum = if control & 0xEF == DATA { check(&head) } else { check(&[&head[..], &len].concat()) };
        self.tell(mine, [&head[..], &len, data, &[sum]].concat());
    }

    fn line(&self) -> u8 {
        self.session.as_ref().and_then(|s| s.serial.as_ref()).map_or(0, |x| x.port << 1)
    }

    /// Something for the other side's housekeeping.
    fn manage(&mut self, kind: u8, data: &[u8]) {
        self.packet(0, DATA, true, &[&[kind, (data.len() as u8) << 1 | 1][..], data].concat());
    }

    fn serial(&mut self, p: &[u8]) {
        let (Some(&[head, control, len]), Some(x)) = (p.first_chunk::<3>(), self.session.as_mut().and_then(|s| s.serial.as_mut())) else { return };
        let line = head >> 2;
        let mut at = 3;
        let mut n = (len >> 1) as usize;
        if len & 1 == 0 {
            n |= (p.get(3).copied().unwrap_or(0) as usize) << 7;
            at += 1;
        }
        if control == DATA | 0x10 && line != 0 {
            x.may += p.get(at).copied().unwrap_or(0) as u32;
            at += 1;
        }
        let data = p.get(at..at + n).unwrap_or_default().to_vec();
        match control & 0xEF {
            OPEN => {
                if line != 0 {
                    (x.port, x.open) = (line >> 1, true);
                }
                self.packet(line, AGREED | 0x10, false, &[]);
                if line != 0 {
                    self.manage(0xE3, &[line << 2 | 3, 0x8D]);
                    self.running();
                }
            }
            AGREED if line == 0 && !x.open => {
                let to = x.port << 1;
                self.manage(0x83, &[to, 0xF0, 7, 0, FRAME as u8, (FRAME >> 8) as u8, 0, CREDITS]);
            }
            AGREED if line != 0 => {
                x.open = true;
                self.manage(0xE3, &[line << 2 | 3, 0x8D]);
                self.running();
            }
            NOT_THERE => self.hang_up("Its serial port is taken."),
            CLOSE => {
                self.packet(line, AGREED | 0x10, false, &[]);
                self.hang_up("The other side ended the connection.");
            }
            DATA if line == 0 => self.housekeeping(&data),
            DATA => {
                self.inbox.extend(&data);
                if self.inbox.len() > 1 << 16 {
                    self.inbox.drain(..1 << 15);
                }
                if !data.is_empty() {
                    x.they = x.they.saturating_sub(1);
                }
                self.push();
            }
            _ => {}
        }
    }

    fn housekeeping(&mut self, d: &[u8]) {
        let (Some(&kind), Some(v)) = (d.first(), d.get(2..)) else { return };
        let x = self.session.as_mut().unwrap().serial.as_mut().unwrap();
        let asks = kind & 2 != 0;
        match (kind & !2, asks) {
            (0x81, _) if v.len() >= 8 => {
                // Packet size, and packets in advance.
                (x.counts, x.may) = (matches!(v[1] >> 4, 0xF | 0xE), v[7] as u32 & 7);
                x.frame = (two(v, 4) as usize).min(FRAME);
                x.they = CREDITS;
                if asks {
                    let size = (x.frame as u16).to_le_bytes();
                    let how = if x.counts { 0xE0 } else { 0 };
                    let back = [v[0], how, v[2], 0, size[0], size[1], 0, if x.counts { CREDITS } else { 0 }];
                    self.manage(0x81, &back);
                } else {
                    let line = self.line();
                    self.packet(line, OPEN | 0x10, true, &[]);
                }
            }
            (0xE1, true) => self.manage(0xE1, v),
            (0x91, true) if v.len() == 1 => self.manage(0x91, &[v[0], 7, 3, 0, 0x11, 0x13, 0, 0]),
            (0x91 | 0x51 | 0x21 | 0xA1 | 0x61, true) => self.manage(kind & !2, v),
            _ => {}
        }
    }

    fn running(&mut self) {
        self.stage = Stage::Ready;
        self.push();
    }

    /// Sends what is waiting, as far as the other side has room.
    fn push(&mut self) {
        if self.is_le() {
            return self.push_le();
        }
        let line = self.line();
        while let Some(x) = self.session.as_mut().and_then(|s| s.serial.as_mut()).filter(|x| x.open) {
            let more = if x.counts && x.they < 3 { CREDITS - x.they } else { 0 };
            let ready = !self.waiting.is_empty() && (x.may > 0 || !x.counts);
            if more == 0 && !ready {
                break;
            }
            x.they += more;
            let n = if ready { self.waiting.len().min(x.frame - 1) } else { 0 };
            if ready {
                x.may = x.may.saturating_sub(1);
            }
            let mut data: Vec<u8> = if more > 0 { vec![more] } else { Vec::new() };
            data.extend(self.waiting.drain(..n));
            self.packet(line, if more > 0 { DATA | 0x10 } else { DATA }, true, &data);
        }
    }

    // ---- Low Energy

    /// Asks the device for something, after what was asked before.
    fn ask(&mut self, p: Vec<u8>) {
        let Some(s) = &mut self.session else { return };
        s.asks.push_back(p);
        self.ask_next();
    }

    fn ask_next(&mut self) {
        let Some(s) = self.session.as_mut().filter(|s| s.asked.is_none()) else { return };
        match s.asks.pop_front() {
            Some(p) if p.is_empty() => {
                self.known();
                self.ask_next();
            }
            Some(p) => {
                s.asked = Some(p.clone());
                self.say(ATTRIBUTES, p);
            }
            None => {}
        }
    }

    fn ask_services(&mut self, from: u16) {
        self.ask([&[0x10], &from.to_le_bytes()[..], &[0xFF, 0xFF, 0x00, 0x28]].concat());
    }

    fn ask_values(&mut self, from: u16) {
        self.ask([&[0x08], &from.to_le_bytes()[..], &[0xFF, 0xFF, 0x03, 0x28]].concat());
    }

    pub fn read(&mut self, handle: u16) {
        self.ask([&[0x0A], &handle.to_le_bytes()[..]].concat());
    }

    pub fn write(&mut self, handle: u16, data: &[u8]) {
        let Some(e) = self.entries.iter().find(|e| e.handle == handle) else { return };
        let most = self.session.as_ref().map_or(20, |s| s.mtu - 3);
        let p = [&handle.to_le_bytes()[..], &data[..data.len().min(most)]].concat();
        if e.can & 8 != 0 {
            self.ask([&[0x12], &p[..]].concat());
        } else {
            self.say(ATTRIBUTES, [&[0x52], &p[..]].concat());
        }
    }

    /// Has the device tell of changes of a value, or no longer.
    pub fn follow(&mut self, handle: u16, on: bool) {
        let Some(e) = self.entries.iter_mut().find(|e| e.handle == handle && e.switch != 0) else { return };
        e.told = on;
        let v = if !on { 0 } else if e.can & 16 != 0 { 1 } else { 2 };
        let p = [&[0x12], &e.switch.to_le_bytes()[..], &[v, 0]].concat();
        self.ask(p);
    }

    fn push_le(&mut self) {
        let Some(to) = self.uart(2).map(|i| self.entries[i].handle) else { return self.waiting.clear() };
        let most = self.session.as_ref().map_or(20, |s| s.mtu - 3);
        while !self.waiting.is_empty() {
            let n = self.waiting.len().min(most);
            let data: Vec<u8> = self.waiting.drain(..n).collect();
            self.write(to, &data);
        }
    }

    fn attributes(&mut self, p: &[u8]) {
        let Some(&code) = p.first() else { return };
        // What the device asks: it finds nothing here.
        match code {
            2 => return self.say(ATTRIBUTES, [&[3], &MTU.to_le_bytes()[..]].concat()),
            0x04 | 0x06 | 0x08 | 0x0A | 0x0C | 0x0E | 0x10 | 0x12 | 0x16 | 0x18 => {
                let at = if code == 0x18 { 0 } else { two(p, 1) };
                return self.say(ATTRIBUTES, [&[1, code], &at.to_le_bytes()[..], &[0x0A]].concat());
            }
            0x1B | 0x1D => {
                if code == 0x1D {
                    self.say(ATTRIBUTES, vec![0x1E]);
                }
                let at = two(p, 1);
                let uart = self.uart(3).map(|i| self.entries[i].handle) == Some(at);
                if let Some(e) = self.entries.iter_mut().find(|e| e.handle == at) {
                    e.value = p[3..].to_vec();
                }
                if uart {
                    self.inbox.extend(&p[3..]);
                }
                return;
            }
            _ => {}
        }
        let Some(asked) = self.session.as_mut().and_then(|s| s.asked.take()) else { return };
        self.answered(&asked, p);
        self.ask_next();
    }

    fn answered(&mut self, asked: &[u8], p: &[u8]) {
        let s = self.session.as_mut().unwrap();
        let ended = p[0] == 1;
        let each = p.get(1).copied().unwrap_or(1).max(1) as usize;
        match asked[0] {
            0x02 if !ended => s.mtu = two(p, 1).clamp(23, MTU) as usize,
            0x10 => {
                let mut last = 0xFFFF;
                for g in if ended { &[] } else { &p[2..] }.chunks_exact(each) {
                    last = two(g, 2);
                    s.services.push((two(g, 0), last, uuid(&g[4..])));
                }
                if last == 0xFFFF { self.ask_values(1) } else { self.ask_services(last + 1) }
            }
            0x08 => {
                let mut last = 0xFFFF;
                for g in if ended { &[] } else { &p[2..] }.chunks_exact(each) {
                    last = two(g, 0);
                    let of = s.services.iter().find(|s| (s.0..=s.1).contains(&last));
                    let (service, end) = of.map(|s| (s.2.clone(), s.1)).unwrap_or_default();
                    if let Some(e) = self.entries.last_mut() {
                        e.end = e.end.min(last - 1);
                    }
                    self.entries.push(Entry { service, id: uuid(&g[5..]), handle: two(g, 3), can: g[2], end, ..Default::default() });
                }
                if last != 0xFFFF {
                    return self.ask_values(last + 1);
                }
                // Then the switches of those that tell of changes.
                for (from, to) in self.entries.iter().filter(|e| e.can & 48 != 0 && e.end > e.handle).map(|e| (e.handle + 1, e.end)).collect::<Vec<_>>() {
                    self.ask([&[0x04], &from.to_le_bytes()[..], &to.to_le_bytes()].concat());
                }
                self.ask(Vec::new()); // that was all, see `ask_next`
            }
            0x04 if !ended && p.get(1) == Some(&1) => {
                for g in p[2..].chunks_exact(4).filter(|g| two(g, 2) == 0x2902) {
                    let at = two(g, 0);
                    if let Some(e) = self.entries.iter_mut().find(|e| (e.handle..=e.end).contains(&at)) {
                        e.switch = at;
                    }
                }
            }
            0x0A if !ended => {
                let at = two(asked, 1);
                if let Some(e) = self.entries.iter_mut().find(|e| e.handle == at) {
                    e.value = p[1..].to_vec();
                }
            }
            _ => {}
        }
        if ended && matches!(p.get(4), Some(5 | 0x0F | 0x0C)) {
            self.failed = "It wants to pair first, which this laptop can't.".into();
        }
    }

    /// Everything is known about the device.
    fn known(&mut self) {
        self.stage = Stage::Ready;
        if let Some(i) = self.uart(3) {
            let at = self.entries[i].handle;
            self.follow(at, true);
        }
    }
}
