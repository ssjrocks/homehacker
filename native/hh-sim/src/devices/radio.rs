//! Radio modules on an SPI bus: an nRF24L01+ and an SX1276 (LoRa), at their registers.
//!
//! Boards run on threads of their own, so what a module sends has to get from one thread to
//! another: the state of all modules is in one place, the ether, and a part on a board only knows
//! its number in there.

use super::SpiDevice;
use std::collections::{BTreeMap, VecDeque};
use std::sync::{Mutex, MutexGuard, OnceLock};

/// What gets lost in a module's housing, wires and matching, in dB.
const WASTE: f64 = 5.0;

/// The nRF24 has an amplifier behind it, and another one for what it receives, in dB.
const LOUDER: f64 = 20.0;
const KEENER: f64 = 10.0;

/// Losses between modules, in dB, by the numbers of both.
pub type Paths = BTreeMap<(u32, u32), f64>;

#[derive(Default)]
pub struct Ether {
    nrf: BTreeMap<u32, Nrf>,
    lora: BTreeMap<u32, Lora>,
    flights: Vec<Flight>,
    /// Losses at 2.4 GHz and at 868 MHz. None until the game has said: then everything is near.
    paths: Option<[Paths; 2]>,
    seed: u32,
}

pub fn ether() -> MutexGuard<'static, Ether> {
    static ETHER: OnceLock<Mutex<Ether>> = OnceLock::new();
    ETHER.get_or_init(Default::default).lock().unwrap_or_else(|e| e.into_inner())
}

fn between(paths: &Option<[Paths; 2]>, band: usize, a: u32, b: u32) -> f64 {
    match paths {
        None => 45.0,
        Some(p) => p[band].get(&(a, b)).or(p[band].get(&(b, a))).copied().unwrap_or(300.0),
    }
}

impl Ether {
    /// Takes over the losses between modules, at 2.4 GHz and at 868 MHz.
    pub fn tell(&mut self, near: Paths, far: Paths) {
        self.paths = Some([near, far]);
    }

    /// What gets lost between two of them: at 2.4 GHz (0) or 868 MHz (1), in dB.
    pub fn loss(&self, band: usize, a: u32, b: u32) -> f64 {
        between(&self.paths, band, a, b)
    }

    fn random(&mut self) -> f64 {
        self.seed = self.seed.max(1);
        self.seed ^= self.seed << 13;
        self.seed ^= self.seed >> 17;
        self.seed ^= self.seed << 5;
        self.seed as f64 / u32::MAX as f64
    }

    /// A module's output pin that tells the chip about news: whether it is high.
    pub fn output(&self, id: u32) -> bool {
        if let Some(r) = self.nrf.get(&id) {
            return r.flags & 0x70 & !(r.reg[0] & 0x70) == 0;
        }
        self.lora.get(&id).is_some_and(|l| {
            let of = [0x40, 0x08, 0x04, 0][l.reg[0x40] as usize >> 6];
            l.reg[0x12] & of != 0
        })
    }

    /// How strong the last message a module received was, in dBm; 0 when there was none.
    pub fn last_signal(&self, id: u32) -> f64 {
        self.nrf.get(&id).map(|r| r.heard).or(self.lora.get(&id).map(|l| l.heard)).unwrap_or(0.0)
    }
}

impl Ether {
    /// What an nRF24 receiver without a board has heard since the last call, and how strong the last
    /// of it was, in dBm. It listens the way `MakerNrf.h` sets a module up, on channel 76, and is
    /// there from the first call on. It never answers, so to the boards it is as if nobody were there.
    pub fn listen(&mut self, id: u32) -> (Vec<Vec<u8>>, f64) {
        let r = self.nrf.entry(id).or_insert_with(|| {
            let mut r = Nrf { on: true, selected: false, ce: true, silent: true, ..Nrf::new() };
            for (at, v) in [(0x00, 0x0F), (0x02, 0x01), (0x05, 76), (0x06, 0x26), (0x1C, 0x3F), (0x1D, 0x04)] {
                r.reg[at] = v;
            }
            r
        });
        (r.inbox.drain(..).map(|m| m.1).collect(), r.heard)
    }
}

/// A module's place on its board.
pub struct RadioPort(u32);

impl RadioPort {
    pub fn new(kind: &str, id: u32) -> Self {
        let mut e = ether();
        if kind == "lora" {
            e.lora.insert(id, Lora::new());
        } else {
            e.nrf.insert(id, Nrf::new());
        }
        Self(id)
    }
}

impl Drop for RadioPort {
    fn drop(&mut self) {
        let mut e = ether();
        e.nrf.remove(&self.0);
        e.lora.remove(&self.0);
    }
}

impl SpiDevice for RadioPort {
    fn byte(&mut self, out: u8, _data: bool) -> u8 {
        let mut e = ether();
        if let Some(r) = e.nrf.get_mut(&self.0) {
            return r.byte(out);
        }
        e.lora_byte(self.0, out)
    }

    fn select(&mut self, on: bool) {
        select(self.0, on);
    }

    fn power_on(&mut self) {
        let mut e = ether();
        if let Some(r) = e.nrf.get_mut(&self.0) {
            *r = Nrf { on: true, selected: r.selected, ce: r.ce, ..Nrf::new() };
        }
        if let Some(l) = e.lora.get_mut(&self.0) {
            *l = Lora { on: true, selected: l.selected, held: l.held, ..Lora::new() };
        }
    }

    fn step(&mut self, on: bool, dt: f64) {
        let mut e = ether();
        if let Some(r) = e.nrf.get_mut(&self.0) {
            r.on = on;
            r.wait -= dt;
        }
        if let Some(l) = e.lora.get_mut(&self.0) {
            l.on = on;
        }
        e.nrf_send(self.0);
        e.lora_step(self.0, dt);
    }
}

/// A module's select line went low (on) or high.
fn select(id: u32, on: bool) {
    let mut e = ether();
    if let Some(l) = e.lora.get_mut(&id) {
        (l.selected, l.at) = (on, None);
    }
    if let Some(r) = e.nrf.get_mut(&id) {
        r.select(on);
        e.nrf_send(id);
    }
}

/// One of a module's lines changed: its select line (0), or the CE pin of an nRF24 and the reset
/// pin of a LoRa module (1).
pub fn edge(id: u32, line: usize, level: bool) {
    if line == 0 {
        return select(id, !level);
    }
    let mut e = ether();
    if let Some(l) = e.lora.get_mut(&id) {
        *l = Lora { on: l.on, selected: l.selected, held: !level, ..Lora::new() };
        e.flights.retain(|f| f.from != id);
    }
    if let Some(r) = e.nrf.get_mut(&id) {
        r.ce = level;
        e.nrf_send(id);
    }
}

// ---- nRF24L01+

/// A payload on its way out, and whether nobody is to answer.
struct Payload {
    data: Vec<u8>,
    quiet: bool,
}

struct Nrf {
    on: bool,
    selected: bool,
    ce: bool,
    reg: [u8; 0x1E],
    /// Addresses of the first two pipes and the one it sends to, lowest byte first.
    addr: [[u8; 5]; 3],
    /// Its three interrupt flags, where STATUS has them.
    flags: u8,
    outbox: VecDeque<Payload>,
    /// Answers that go back with an acknowledgement, by pipe.
    answers: VecDeque<(u8, Vec<u8>)>,
    silent: bool, // hears everything and never answers
    inbox: VecDeque<(u8, Vec<u8>)>,
    command: Option<u8>,
    given: Vec<u8>,
    reply: VecDeque<u8>,
    /// Seconds until the next attempt, and how many there were.
    wait: f64,
    tries: u8,
    /// Counts payloads, so that a receiver can tell a repeated one.
    count: u8,
    seen: Option<(u32, u8)>,
    heard: f64,
}

const RX_DR: u8 = 0x40;
const TX_DS: u8 = 0x20;
const MAX_RT: u8 = 0x10;

impl Nrf {
    fn new() -> Self {
        let mut reg = [0; 0x1E];
        reg[..7].copy_from_slice(&[0x08, 0x3F, 0x03, 0x03, 0x03, 0x02, 0x0E]);
        reg[0x0C..0x10].copy_from_slice(&[0xC3, 0xC4, 0xC5, 0xC6]);
        Self {
            on: false,
            selected: true,
            ce: false,
            reg,
            addr: [[0xE7; 5], [0xC2; 5], [0xE7; 5]],
            flags: 0,
            outbox: VecDeque::new(),
            answers: VecDeque::new(),
            silent: false,
            inbox: VecDeque::new(),
            command: None,
            given: Vec::new(),
            reply: VecDeque::new(),
            wait: 0.0,
            tries: 0,
            count: 0,
            seen: None,
            heard: 0.0,
        }
    }

    fn status(&self) -> u8 {
        self.flags | self.inbox.front().map_or(7, |p| p.0) << 1 | (self.outbox.len() + self.answers.len() >= 3) as u8
    }

    fn read(&self, reg: u8) -> Vec<u8> {
        match reg {
            0x07 => vec![self.status()],
            0x0A | 0x0B => self.addr[reg as usize - 0x0A].to_vec(),
            0x10 => self.addr[2].to_vec(),
            0x17 => {
                let (tx, rx) = (self.outbox.len() + self.answers.len(), self.inbox.len());
                vec![((tx >= 3) as u8) << 5 | ((tx == 0) as u8) << 4 | ((rx >= 3) as u8) << 1 | (rx == 0) as u8]
            }
            r => vec![self.reg.get(r as usize).copied().unwrap_or(0)],
        }
    }

    fn byte(&mut self, b: u8) -> u8 {
        if self.command.is_some() {
            self.given.push(b);
            return self.reply.pop_front().unwrap_or(0);
        }
        let status = self.status();
        self.command = Some(b);
        self.reply = match b {
            0x00..=0x1F => self.read(b).into(),
            0x60 => [self.inbox.front().map_or(0, |p| p.1.len() as u8)].into(),
            0x61 => self.inbox.front().map(|p| p.1.clone()).unwrap_or_default().into(),
            _ => VecDeque::new(),
        };
        status
    }

    /// Commands take effect when the select line goes up again.
    fn select(&mut self, on: bool) {
        self.selected = on;
        let given = std::mem::take(&mut self.given);
        let Some(command) = self.command.take().filter(|_| !on) else { return };
        let room = self.outbox.len() + self.answers.len() < 3;
        match command {
            0x20..=0x3F if !given.is_empty() => {
                let n = given.len().min(5);
                match command & 0x1F {
                    0x07 => self.flags &= !given[0],
                    r @ (0x0A | 0x0B) => self.addr[r as usize - 0x0A][..n].copy_from_slice(&given[..n]),
                    0x10 => self.addr[2][..n].copy_from_slice(&given[..n]),
                    0x08 | 0x09 | 0x17 => {}
                    r => {
                        if let Some(v) = self.reg.get_mut(r as usize) {
                            *v = given[0];
                        }
                        if r == 5 {
                            self.reg[8] = 0; // a new channel clears the count of lost payloads
                        }
                    }
                }
            }
            0x61 if !given.is_empty() => drop(self.inbox.pop_front()),
            0xA0 | 0xB0 if room && !given.is_empty() => {
                let quiet = command == 0xB0 && self.reg[0x1D] & 1 != 0;
                self.outbox.push_back(Payload { data: given[..given.len().min(32)].to_vec(), quiet });
            }
            0xA8..=0xAD if room => self.answers.push_back((command & 7, given[..given.len().min(32)].to_vec())),
            0xE1 => {
                self.outbox.clear();
                self.answers.clear();
                self.tries = 0;
            }
            0xE2 => self.inbox.clear(),
            _ => {}
        }
    }

    fn up(&self) -> bool {
        self.on && self.reg[0] & 2 != 0
    }

    fn width(&self) -> usize {
        (self.reg[3] & 3) as usize + 2
    }

    fn rate(&self) -> u8 {
        self.reg[6] & 0x28
    }

    /// Bytes of checksum. Acknowledgements need one.
    fn check(&self) -> u8 {
        if self.reg[0] & 8 != 0 || self.reg[1] != 0 { 1 + (self.reg[0] >> 2 & 1) } else { 0 }
    }

    fn dynamic(&self, pipe: u8) -> bool {
        self.reg[0x1D] & 4 != 0 && self.reg[0x1C] >> pipe & 1 == 1
    }

    /// The pipe that listens for an address.
    fn pipe(&self, to: &[u8]) -> Option<u8> {
        (0..6u8).filter(|p| self.reg[2] >> p & 1 == 1).find(|&p| match p {
            0 | 1 => self.addr[p as usize][..to.len()] == *to,
            _ => self.reg[0x0A + p as usize] == to[0] && self.addr[1][1..to.len()] == to[1..],
        })
    }
}

/// How likely something gets through: always well above the weakest signal, never well below it.
fn odds(dbm: f64, weakest: f64) -> f64 {
    ((dbm - weakest) / 6.0 + 0.5).clamp(0.0, 1.0)
}

impl Ether {
    /// Sends what a module has to send, if it is time.
    fn nrf_send(&mut self, id: u32) {
        while let Some(me) = self.nrf.get(&id) {
            let ready = me.up() && me.ce && me.reg[0] & 1 == 0 && me.flags & MAX_RT == 0 && me.wait <= 0.0;
            let Some(p) = me.outbox.front().filter(|_| ready) else { return };
            let to = me.addr[2][..me.width()].to_vec();
            let (data, checked) = (p.data.clone(), me.reg[1] & 1 != 0);
            let wants = checked && !p.quiet;
            let answered = !wants || me.reg[2] & 1 != 0 && me.addr[0][..to.len()] == to;
            let key = (me.reg[5], me.rate(), me.width(), me.check());
            let dynamic = me.dynamic(0);
            let dbm = [-18.0, -12.0, -6.0, 0.0][(me.reg[6] >> 1 & 3) as usize] + LOUDER - WASTE;
            let weakest = match me.rate() {
                0x20 => -94.0,
                0 => -85.0,
                _ => -82.0,
            } - KEENER;
            let count = me.count;
            let mut back = None;
            for other in self.nrf.keys().copied().filter(|o| *o != id).collect::<Vec<_>>() {
                let signal = dbm - between(&self.paths, 0, id, other);
                let through = self.random() < odds(signal, weakest);
                let r = self.nrf.get_mut(&other).unwrap();
                let listens = r.up() && r.ce && r.reg[0] & 1 == 1;
                if !listens || !through || key != (r.reg[5], r.rate(), r.width(), r.check()) {
                    continue;
                }
                r.reg[9] = (signal > -64.0) as u8;
                let Some(pipe) = r.pipe(&to) else { continue };
                let fits = if dynamic { r.dynamic(pipe) } else { !r.dynamic(pipe) && r.reg[0x11 + pipe as usize] as usize == data.len() };
                if !fits || (r.reg[1] >> pipe & 1 == 1) != checked {
                    continue;
                }
                let again = wants && r.seen == Some((id, count));
                if !again {
                    if r.inbox.len() >= 3 {
                        continue; // no room, so no answer
                    }
                    r.inbox.push_back((pipe, data.clone()));
                    r.flags |= RX_DR;
                    (r.seen, r.heard) = (Some((id, count)), signal);
                }
                if wants && back.is_none() && !r.silent {
                    let answer = r.answers.iter().position(|a| a.0 == pipe).filter(|_| r.reg[0x1D] & 2 != 0);
                    let answer = answer.and_then(|i| r.answers.remove(i));
                    r.flags |= if answer.is_some() { TX_DS } else { 0 };
                    back = Some(answer.map(|a| a.1));
                }
            }
            let me = self.nrf.get_mut(&id).unwrap();
            if !wants || back.is_some() && answered {
                me.outbox.pop_front();
                me.flags |= TX_DS;
                me.reg[8] = me.reg[8] & 0xF0 | me.tries;
                (me.tries, me.count) = (0, me.count.wrapping_add(1));
                if let Some(answer) = back.flatten().filter(|_| me.inbox.len() < 3) {
                    me.inbox.push_back((0, answer));
                    me.flags |= RX_DR;
                }
            } else if me.tries >= me.reg[4] & 0xF {
                // It gives up. The payload stays until it is flushed.
                me.flags |= MAX_RT;
                me.reg[8] = (me.reg[8] >> 4).saturating_add(1).min(15) << 4 | me.tries;
                (me.tries, me.count) = (0, me.count.wrapping_add(1));
            } else {
                me.tries += 1;
                me.wait = ((me.reg[4] >> 4) as f64 + 1.0) * 250e-6;
            }
        }
    }
}

// ---- SX1276 (LoRa)

/// A message in the air.
struct Flight {
    from: u32,
    tune: Tune,
    data: Vec<u8>,
    /// Seconds until it is over.
    left: f64,
    dbm: f64,
    /// Others that sent at the same time.
    clash: Vec<u32>,
}

/// What sender and receiver have to agree on: frequency, bandwidth, spreading factor, sync word and
/// which way round the chirps go.
#[derive(Clone, PartialEq, Debug)]
struct Tune {
    hertz: u32,
    width: u8,
    spread: u8,
    sync: u8,
    turned: bool,
}

struct Lora {
    on: bool,
    selected: bool,
    /// The reset pin is low.
    held: bool,
    reg: [u8; 128],
    fifo: [u8; 256],
    /// The register the next byte is for, and whether it is written.
    at: Option<(u8, bool)>,
    /// Seconds until a single look for a message, or for a signal, is over.
    timer: f64,
    heard: f64,
}

/// Bandwidths in hertz.
const WIDTHS: [f64; 10] = [7.8e3, 10.4e3, 15.6e3, 20.8e3, 31.25e3, 41.7e3, 62.5e3, 125e3, 250e3, 500e3];
const SLEEP: u8 = 0;
const STANDBY: u8 = 1;
const SEND: u8 = 3;
const LISTEN: u8 = 5;
const LISTEN_ONCE: u8 = 6;
const LOOK: u8 = 7;

impl Lora {
    fn new() -> Self {
        let mut reg = [0; 128];
        for (at, v) in [
            (0x01, 0x09), (0x06, 0x6C), (0x07, 0x80), (0x09, 0x4F), (0x0A, 0x09), (0x0B, 0x2B), (0x0C, 0x20), (0x0E, 0x80),
            (0x1D, 0x72), (0x1E, 0x70), (0x1F, 0x64), (0x21, 0x08), (0x22, 0x01), (0x23, 0xFF), (0x31, 0xC3), (0x33, 0x27),
            (0x37, 0x0A), (0x39, 0x12), (0x3B, 0x1D), (0x42, 0x12), (0x4D, 0x84),
        ] {
            reg[at] = v;
        }
        Self { on: false, selected: true, held: true, reg, fifo: [0; 256], at: None, timer: 0.0, heard: 0.0 }
    }

    fn tune(&self) -> Tune {
        let r = &self.reg;
        Tune {
            hertz: (u32::from_be_bytes([0, r[6], r[7], r[8]]) as f64 * 61.035_156_25) as u32,
            width: r[0x1D] >> 4,
            spread: r[0x1E] >> 4,
            sync: r[0x39],
            turned: r[0x33] & 0x40 != 0,
        }
    }

    /// Seconds a symbol takes.
    fn symbol(&self) -> f64 {
        2f64.powi((self.reg[0x1E] >> 4) as i32) / WIDTHS[(self.reg[0x1D] >> 4).min(9) as usize]
    }

    /// Seconds a message takes, by the formula in the datasheet.
    fn airtime(&self, bytes: usize) -> f64 {
        let r = &self.reg;
        let spread = (r[0x1E] >> 4) as f64;
        let slow = if r[0x26] & 8 != 0 { 2.0 } else { 0.0 };
        let bits = 8.0 * bytes as f64 - 4.0 * spread + 28.0 + if r[0x1E] & 4 != 0 { 16.0 } else { 0.0 } - if r[0x1D] & 1 != 0 { 20.0 } else { 0.0 };
        let coded = (bits / (4.0 * (spread - slow))).ceil().max(0.0) * ((r[0x1D] >> 1 & 7) as f64 + 4.0);
        let before = u16::from_be_bytes([r[0x20], r[0x21]]) as f64 + 4.25;
        (before + 8.0 + coded) * self.symbol()
    }

    fn mode(&self) -> u8 {
        if self.on && !self.held && self.reg[1] & 0x80 != 0 { self.reg[1] & 7 } else { SLEEP }
    }

    fn set_mode(&mut self, mode: u8) {
        self.reg[1] = self.reg[1] & !7 | mode;
    }

    fn flag(&mut self, flags: u8) {
        self.reg[0x12] |= flags & !self.reg[0x11];
    }

    fn dbm(&self) -> f64 {
        let n = (self.reg[9] & 0xF) as f64;
        // The other output isn't connected on such modules.
        let out = if self.reg[9] & 0x80 != 0 { n + if self.reg[0x4D] == 0x87 { 5.0 } else { 2.0 } } else { n - 30.0 };
        out - WASTE
    }
}

/// What the signal strength in the chip's registers is counted from.
fn zero(hertz: u32) -> f64 {
    if hertz < 525_000_000 { -164.0 } else { -157.0 }
}

impl Ether {
    fn lora_byte(&mut self, id: u32, b: u8) -> u8 {
        let Some(l) = self.lora.get_mut(&id).filter(|l| !l.held) else { return 0xFF };
        let Some((at, write)) = l.at else {
            l.at = Some((b & 0x7F, b & 0x80 != 0));
            return 0;
        };
        if at != 0 {
            l.at = Some(((at + 1) & 0x7F, write));
        }
        if !write {
            if at == 0 {
                let p = l.reg[0x0D];
                l.reg[0x0D] = p.wrapping_add(1);
                return l.fifo[p as usize];
            }
            if at == 0x1B {
                let floor = -174.0 + 10.0 * WIDTHS[(l.reg[0x1D] >> 4).min(9) as usize].log10() + 6.0;
                return (floor - zero(l.tune().hertz)).max(0.0) as u8;
            }
            return l.reg[at as usize];
        }
        match at {
            0 => {
                let p = l.reg[0x0D];
                l.fifo[p as usize] = b;
                l.reg[0x0D] = p.wrapping_add(1);
            }
            1 => {
                // LoRa can only be switched on and off while it sleeps.
                let kept = if l.reg[1] & 7 == SLEEP { b & 0x80 } else { l.reg[1] & 0x80 };
                let before = l.mode();
                l.reg[1] = b & 0x7F | kept;
                self.lora_mode(id, before);
            }
            0x12 => l.reg[0x12] &= !b,
            0x10 | 0x13..=0x1C | 0x25 | 0x42 => {}
            _ => l.reg[at as usize] = b,
        }
        0
    }

    fn lora_mode(&mut self, id: u32, before: u8) {
        let l = self.lora.get_mut(&id).unwrap();
        let now = l.mode();
        if now != SEND {
            self.flights.retain(|f| f.from != id);
        }
        match now {
            SEND if before != SEND => {
                let (n, from) = (l.reg[0x22] as usize, l.reg[0x0E]);
                let data: Vec<u8> = (0..n).map(|i| l.fifo[from.wrapping_add(i as u8) as usize]).collect();
                let mut f = Flight { from: id, tune: l.tune(), left: l.airtime(n), dbm: l.dbm(), data, clash: Vec::new() };
                for o in self.flights.iter_mut().filter(|o| o.tune.hertz.abs_diff(f.tune.hertz) < 50_000 && o.tune.spread == f.tune.spread) {
                    o.clash.push(id);
                    f.clash.push(o.from);
                }
                self.flights.push(f);
            }
            LISTEN_ONCE => l.timer = ((l.reg[0x1E] as u32 & 3) << 8 | l.reg[0x1F] as u32) as f64 * l.symbol(),
            LISTEN if before != LISTEN => l.reg[0x25] = l.reg[0x0F],
            LOOK => l.timer = 2.0 * l.symbol(),
            _ => {}
        }
    }

    /// The signal of one module at another, in dBm, and how far it is above the noise, in dB.
    fn lora_signal(&self, f: &Flight, dbm: f64, from: u32, to: u32) -> (f64, f64) {
        let signal = dbm - between(&self.paths, 1, from, to);
        let noise = -174.0 + 10.0 * WIDTHS[f.tune.width.min(9) as usize].log10() + 6.0;
        (signal, signal - noise)
    }

    fn lora_step(&mut self, id: u32, dt: f64) {
        let Some(l) = self.lora.get_mut(&id) else { return };
        let (mode, tune) = (l.mode(), l.tune());
        l.timer -= dt;
        let done = l.timer <= 0.0;
        match mode {
            LISTEN_ONCE | LOOK if done => {
                let heard = self.flights.iter().any(|f| f.from != id && f.tune == tune && {
                    let needs = -7.5 - 2.5 * (tune.spread as f64 - 7.0);
                    self.lora_signal(f, f.dbm, f.from, id).1 > needs
                });
                let l = self.lora.get_mut(&id).unwrap();
                if mode == LOOK {
                    l.flag(if heard { 0x05 } else { 0x04 });
                    l.set_mode(STANDBY);
                } else if !heard {
                    l.flag(0x80);
                    l.set_mode(STANDBY);
                }
            }
            _ if mode != SEND => self.flights.retain(|f| f.from != id),
            _ => {}
        }
        let Some(i) = self.flights.iter().position(|f| f.from == id) else { return };
        self.flights[i].left -= dt;
        if self.flights[i].left > 0.0 {
            return;
        }
        let f = self.flights.swap_remove(i);
        if let Some(l) = self.lora.get_mut(&id) {
            l.flag(0x08);
            l.set_mode(STANDBY);
        }
        for to in self.lora.keys().copied().filter(|o| *o != id).collect::<Vec<_>>() {
            let luck = self.random() * 2.0 - 1.0;
            let (signal, above) = self.lora_signal(&f, f.dbm, id, to);
            let louder = |c: &u32| self.lora.get(c).is_some_and(|o| self.lora_signal(&f, o.dbm(), *c, to).0 > signal - 6.0);
            let drowned = f.clash.iter().filter(|c| **c != to).any(louder);
            let l = self.lora.get_mut(&to).unwrap();
            let listens = matches!(l.mode(), LISTEN | LISTEN_ONCE) && l.tune() == f.tune;
            if !listens || above + luck < -7.5 - 2.5 * (f.tune.spread as f64 - 7.0) {
                continue;
            }
            let start = if l.mode() == LISTEN { l.reg[0x25] } else { l.reg[0x0F] };
            for (i, &b) in f.data.iter().enumerate() {
                l.fifo[start.wrapping_add(i as u8) as usize] = b;
            }
            l.reg[0x10] = start;
            l.reg[0x25] = start.wrapping_add(f.data.len() as u8);
            l.reg[0x13] = f.data.len() as u8;
            l.reg[0x19] = (above.clamp(-30.0, 10.0) * 4.0) as i8 as u8;
            l.reg[0x1A] = (signal - zero(f.tune.hertz)).clamp(0.0, 255.0) as u8;
            l.heard = signal;
            l.flag(if drowned { 0x70 } else { 0x50 });
            if l.mode() == LISTEN_ONCE {
                l.set_mode(STANDBY);
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn talk(p: &mut RadioPort, bytes: &[u8]) -> Vec<u8> {
        p.select(true);
        let back = bytes.iter().map(|&b| p.byte(b, false)).collect();
        p.select(false);
        back
    }

    fn nrf(id: u32, listens: bool) -> RadioPort {
        let mut p = RadioPort::new("nrf24", id);
        p.power_on();
        talk(&mut p, &[0x20, 0x0E | listens as u8]); // on, two bytes of checksum
        talk(&mut p, &[0x25, (id / 10) as u8]); // a channel for each test
        talk(&mut p, &[0x31, 4]);
        edge(id, 1, listens);
        p
    }

    #[test]
    fn a_payload_arrives_and_is_answered() {
        let (mut a, mut b) = (nrf(9010, false), nrf(9011, true));
        assert_eq!(talk(&mut a, &[0x00, 0]), [0x0E, 0x0E], "status, then the setup just written");
        assert_eq!(talk(&mut a, &[0x10, 0, 0, 0, 0, 0])[1..], [0xE7; 5]);
        talk(&mut a, &[0xA0, 1, 2, 3, 4]);
        edge(9010, 1, true);
        assert_eq!(talk(&mut a, &[0xFF])[0] & 0x70, TX_DS);
        assert_eq!(talk(&mut b, &[0xFF])[0], RX_DR);
        assert!(!ether().output(9011), "its interrupt pin is low");
        assert_eq!(talk(&mut b, &[0x61, 0, 0, 0, 0])[1..], [1, 2, 3, 4]);
        talk(&mut b, &[0x27, 0x70]);
        assert_eq!((talk(&mut b, &[0xFF])[0], talk(&mut b, &[0x17, 0])[1]), (0x0E, 0x11), "all read");
        assert!(ether().output(9011));
        // Nobody listens any more: it tries sixteen times, and then says so.
        edge(9011, 1, false);
        talk(&mut a, &[0x24, 0x0F]);
        talk(&mut a, &[0x27, 0x70]);
        talk(&mut a, &[0xA0, 5, 6, 7, 8]);
        let mut steps = 0;
        while talk(&mut a, &[0xFF])[0] & MAX_RT == 0 {
            a.step(true, 1e-3);
            steps += 1;
            assert!(steps < 100);
        }
        assert_eq!((steps, talk(&mut a, &[0x08, 0])[1]), (15, 0x1F));
        talk(&mut a, &[0xE1]);
        assert_eq!(talk(&mut a, &[0x17, 0])[1] & 0x10, 0x10, "nothing left to send");
    }

    #[test]
    fn a_full_receiver_does_not_answer() {
        let (mut a, mut b) = (nrf(9020, false), nrf(9021, true));
        edge(9020, 1, true);
        for i in 0..4 {
            talk(&mut a, &[0x27, 0x70]);
            talk(&mut a, &[0xA0, i, 0, 0, 0]);
            assert_eq!(talk(&mut a, &[0xFF])[0] & TX_DS != 0, i < 3, "{i}");
        }
        // Room again: the next attempt gets through.
        talk(&mut b, &[0x61, 0, 0, 0, 0]);
        a.step(true, 1e-3);
        assert!(talk(&mut a, &[0xFF])[0] & TX_DS != 0);
        let got: Vec<u8> = (0..3).map(|_| talk(&mut b, &[0x61, 0, 0, 0, 0])[1]).collect();
        assert_eq!(got, [1, 2, 3]);
    }

    #[test]
    fn a_silent_receiver_hears_but_does_not_answer() {
        let mut a = nrf(9050, false);
        for (at, v) in [(0x02, 0x01), (0x04, 0x5F), (0x05, 76), (0x06, 0x26), (0x1D, 0x04), (0x1C, 0x3F)] {
            talk(&mut a, &[0x20 | at, v]); // as MakerNrf.h does it
        }
        assert!(ether().listen(9051).0.is_empty());
        edge(9050, 1, true);
        for text in ["landed 0.2 123.9 210 -35", "landed 0.1 123.9 210 -35"] {
            talk(&mut a, &[&[0xA0], text.as_bytes()].concat());
            (0..60).for_each(|_| a.step(true, 1e-3));
            assert_eq!(talk(&mut a, &[0xFF])[0] & (TX_DS | MAX_RT), MAX_RT, "nobody answers");
            let (said, dbm) = ether().listen(9051);
            assert_eq!(said, [text.as_bytes()], "and it is heard once, not once for every try");
            assert!((-60.0..0.0).contains(&dbm), "{dbm}");
            talk(&mut a, &[0xE1]);
            talk(&mut a, &[0x27, 0x70]);
        }
        ether().nrf.remove(&9051);
    }

    fn lora(id: u32, hertz: f64) -> RadioPort {
        let mut p = RadioPort::new("lora", id);
        p.power_on();
        edge(id, 1, true);
        assert_eq!(talk(&mut p, &[0x42, 0])[1], 0x12, "its version");
        talk(&mut p, &[0x81, 0x80]); // asleep, LoRa
        let f = ((hertz / 61.035_156_25) as u32).to_be_bytes();
        talk(&mut p, &[0x86, f[1], f[2], f[3]]);
        talk(&mut p, &[0x89, 0x8F]); // 17 dBm
        talk(&mut p, &[0x8E, 0, 0]);
        talk(&mut p, &[0x81, 0x81]);
        p
    }

    fn send(p: &mut RadioPort, text: &[u8]) {
        talk(p, &[0x8D, 0]);
        talk(p, &[&[0x80], text].concat());
        talk(p, &[0xA2, text.len() as u8]);
        talk(p, &[0x81, 0x83]);
    }

    #[test]
    fn long_messages_take_their_time() {
        let (mut a, mut b) = (lora(9030, 868.1e6), lora(9031, 868.1e6));
        talk(&mut b, &[0x81, 0x85]);
        send(&mut a, b"hello from far away!");
        let mut ms = 0;
        while talk(&mut a, &[0x12, 0])[1] & 8 == 0 {
            a.step(true, 1e-3);
            ms += 1;
            assert!(ms < 1000);
        }
        assert_eq!(ms, 52, "20 bytes at SF7 take 51.5 ms");
        assert_eq!(talk(&mut b, &[0x12, 0])[1], 0x50);
        assert!(ether().output(9031));
        let n = talk(&mut b, &[0x13, 0])[1] as usize;
        let at = talk(&mut b, &[0x10, 0])[1];
        talk(&mut b, &[0x8D, at]);
        assert_eq!(talk(&mut b, &vec![0; n + 1])[1..], *b"hello from far away!");
        let rssi = talk(&mut b, &[0x1A, 0])[1] as i32 - 157;
        assert!((-34..=-32).contains(&rssi), "{rssi}");
        // One look that finds nothing ends by itself.
        talk(&mut b, &[0x92, 0xFF]);
        talk(&mut b, &[0x81, 0x86]);
        (0..150).for_each(|_| b.step(true, 1e-3));
        assert_eq!((talk(&mut b, &[0x12, 0])[1], talk(&mut b, &[0x01, 0])[1] & 7), (0x80, STANDBY));
        // Held at its reset pin it forgets everything.
        edge(9031, 1, false);
        edge(9031, 1, true);
        assert_eq!(talk(&mut b, &[0x01, 0])[1], 0x09);
    }

    #[test]
    fn two_at_once_drown_each_other() {
        let mut all = [lora(9040, 869.5e6), lora(9041, 869.5e6), lora(9042, 869.5e6)];
        talk(&mut all[2], &[0x81, 0x85]);
        send(&mut all[0], b"one");
        send(&mut all[1], b"two");
        (0..80).for_each(|_| all.iter_mut().for_each(|p| p.step(true, 1e-3)));
        assert_eq!(talk(&mut all[2], &[0x12, 0])[1], 0x70, "a broken message");
    }
}
