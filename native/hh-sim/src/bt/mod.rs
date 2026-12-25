//! Bluetooth: who is in reach of whom, and what goes from one to the other.
//!
//! An ESP32's firmware brings its own Bluetooth host; the emulator passes on what that says to its
//! controller, and `hci` plays the controller. What has no such firmware (a laptop, an HC-05
//! module) has a small host of the game's own, in `host`. Links between any of them carry packets
//! of the same kind.

mod hci;
mod host;
mod image;

use crate::devices::radio;
pub use hci::{close, is_bluetooth, open, port, stripped};
use hci::Controller;
pub use host::{Entry, Host, Stage};
pub use image::roomier;
use std::collections::{BTreeMap, VecDeque};
use std::sync::{Mutex, MutexGuard, OnceLock};

/// An address, the way it is written: the first byte first.
pub type Addr = [u8; 6];

/// What is left of 2 mW after a printed antenna, a hand and a case, in dBm.
const POWER: f64 = -7.0;
/// Weaker than this nothing gets through (dBm).
pub const LOST: f64 = -90.0;
/// How long a link lasts without a signal, in seconds.
const PATIENCE: f64 = 2.0;

/// Reasons, as Bluetooth numbers them.
pub(crate) const NO_ANSWER: u8 = 0x04;
const BAD_PIN: u8 = 0x05;
const NO_KEY: u8 = 0x06;
const TIMED_OUT: u8 = 0x08;
const USER_ENDED: u8 = 0x13;
const POWERED_OFF: u8 = 0x15;

pub fn written(a: Addr) -> String {
    a.map(|b| format!("{b:02X}")).join(":")
}

pub(crate) struct Link {
    pub handle: u16,
    /// Who made it, and the other one.
    pub ends: [u32; 2],
    /// Low Energy, not classic.
    pub le: bool,
    weak: f64,
}

impl Link {
    pub fn other(&self, id: u32) -> u32 {
        if self.ends[0] == id { self.ends[1] } else { self.ends[0] }
    }
}

/// Two sides that are to agree on a PIN.
struct Pairing {
    handle: u16,
    /// Who asked for it, and the other one.
    ends: [u32; 2],
    pins: [Option<Vec<u8>>; 2],
}

/// Something that shows itself to others.
#[derive(Clone, Debug, PartialEq)]
pub struct Seen {
    pub id: u32,
    pub addr: Addr,
    pub random: bool,
    pub le: bool,
    pub name: String,
    pub rssi: i32,
    pub class: [u8; 3],
    /// It takes connections.
    pub open: bool,
    /// What it says about itself, and what it adds when it is asked.
    pub data: Vec<u8>,
    pub more: Vec<u8>,
    pub kind: u8,
}

/// Something that still has to be told to somebody.
enum News {
    /// Bytes of a channel, for a host of the game's own.
    Frame { to: u32, handle: u16, channel: u16, data: Vec<u8> },
    Up { to: u32, handle: u16 },
    Down { to: u32, handle: u16, reason: u8 },
    /// The other side knows the PIN, or doesn't.
    Paired { to: u32, handle: u16, fine: bool },
}

#[derive(Default)]
pub struct Bluetooth {
    chips: BTreeMap<u32, Controller>,
    pub hosts: BTreeMap<u32, Host>,
    links: Vec<Link>,
    last: u16,
    pairing: Vec<Pairing>,
    keys: BTreeMap<(u32, u32), [u8; 16]>,
    news: VecDeque<News>,
    seed: u32,
}

pub fn bluetooth() -> MutexGuard<'static, Bluetooth> {
    static ALL: OnceLock<Mutex<Bluetooth>> = OnceLock::new();
    ALL.get_or_init(Default::default).lock().unwrap_or_else(|e| e.into_inner())
}

/// How strong one's signal is at the other, in dBm.
pub fn signal(a: u32, b: u32) -> f64 {
    POWER - radio::ether().loss(0, a, b)
}

/// The full name in what something says about itself.
fn name_in(data: &[u8]) -> Option<String> {
    let mut at = 0;
    while let Some(&n) = data.get(at)
        && n > 0
    {
        let field = data.get(at + 1..at + 1 + n as usize)?;
        if matches!(field.first(), Some(8 | 9)) {
            return Some(String::from_utf8_lossy(&field[1..]).trim_end_matches('\0').into());
        }
        at += 1 + n as usize;
    }
    None
}

impl Bluetooth {
    fn random(&mut self) -> u32 {
        self.seed = self.seed.max(0x1234_5678);
        self.seed ^= self.seed << 13;
        self.seed ^= self.seed >> 17;
        self.seed ^= self.seed << 5;
        self.seed
    }

    /// Everything that shows itself to something, the strongest first.
    pub fn seen(&self, by: u32) -> Vec<Seen> {
        let mut out: Vec<Seen> = Vec::new();
        for (&id, c) in self.chips.iter().filter(|c| *c.0 != by) {
            out.extend(c.shows(id));
        }
        for (&id, h) in self.hosts.iter().filter(|h| *h.0 != by) {
            out.extend(h.shows(id));
        }
        out.iter_mut().for_each(|s| s.rssi = signal(by, s.id).round() as i32);
        out.retain(|s| s.rssi as f64 > LOST);
        out.sort_by_key(|s| -s.rssi);
        out
    }

    /// The one that answers at an address, if it is in reach of another one.
    fn find(&self, by: u32, addr: Addr, le: bool) -> Option<u32> {
        let chip = |c: &(&u32, &Controller)| c.1.answers(addr, le);
        let host = |h: &(&u32, &Host)| !le && h.1.addr == addr && h.1.open;
        let id = self.chips.iter().find(chip).map(|c| *c.0).or_else(|| self.hosts.iter().find(host).map(|h| *h.0))?;
        (id != by && signal(by, id) > LOST).then_some(id)
    }

    fn address(&self, id: u32, le: bool) -> (Addr, bool) {
        match (self.chips.get(&id), self.hosts.get(&id)) {
            (Some(c), _) => c.address(le),
            (_, Some(h)) => (h.addr, false),
            _ => ([0; 6], false),
        }
    }

    fn link(&self, handle: u16) -> Option<&Link> {
        self.links.iter().find(|l| l.handle == handle)
    }

    fn join(&mut self, from: u32, to: u32, le: bool) -> u16 {
        loop {
            self.last = self.last % 0xE00 + 1;
            if self.link(self.last).is_none() {
                break;
            }
        }
        let handle = self.last;
        self.links.push(Link { handle, ends: [from, to], le, weak: 0.0 });
        for (id, other) in [(from, to), (to, from)] {
            let addr = self.address(other, le);
            if let Some(c) = self.chips.get_mut(&id) {
                c.joined(handle, le, id == from, addr);
            } else {
                self.news.push_back(News::Up { to: id, handle });
            }
        }
        handle
    }

    /// Ends a link. Both sides hear why; the one that ended it hears that it did.
    fn part(&mut self, handle: u16, by: Option<u32>, reason: u8) {
        let Some(i) = self.links.iter().position(|l| l.handle == handle) else { return };
        let l = self.links.swap_remove(i);
        self.pairing.retain(|p| p.handle != handle);
        for id in l.ends {
            if let Some(c) = self.chips.get_mut(&id) {
                c.parted(handle, if by == Some(id) { 0x16 } else { reason });
            } else {
                self.news.push_back(News::Down { to: id, handle, reason });
            }
        }
    }

    /// Something is switched off, or begins anew.
    pub fn silence(&mut self, id: u32) {
        let mine: Vec<u16> = self.links.iter().filter(|l| l.ends.contains(&id)).map(|l| l.handle).collect();
        for h in mine {
            self.part(h, Some(id), POWERED_OFF);
        }
        if let Some(c) = self.chips.get_mut(&id) {
            c.clear();
        }
        self.pump();
    }

    /// Time passes: links out of reach break, and those who search find.
    pub fn tick(&mut self, dt: f64) {
        let mut lost = Vec::new();
        for l in &mut self.links {
            l.weak = if signal(l.ends[0], l.ends[1]) > LOST { 0.0 } else { l.weak + dt };
            if l.weak > PATIENCE {
                lost.push(l.handle);
            }
        }
        for h in lost {
            self.part(h, None, TIMED_OUT);
        }
        for id in self.chips.keys().copied().collect::<Vec<_>>() {
            self.search(id, dt);
        }
        for id in self.hosts.keys().copied().collect::<Vec<_>>() {
            self.hosts.get_mut(&id).unwrap().tick(dt);
        }
        self.pump();
    }

    /// Bytes of a channel from one side of a link to the other.
    fn frame(&mut self, from: u32, handle: u16, channel: u16, data: Vec<u8>) {
        let Some(l) = self.link(handle).filter(|l| l.ends.contains(&from)) else { return };
        let (to, le) = (l.other(from), l.le);
        match self.chips.get_mut(&to) {
            Some(c) => c.frame(handle, le, channel, &data),
            None => self.news.push_back(News::Frame { to, handle, channel, data }),
        }
    }

    /// Asks both sides for their PIN.
    fn pair(&mut self, handle: u16, asker: u32) {
        let Some(l) = self.link(handle) else { return };
        let ends = [asker, l.other(asker)];
        let addr = self.address(ends[1], false).0;
        let pins = ends.map(|id| self.hosts.get(&id).map(|h| h.pin.clone().into_bytes()));
        self.pairing.push(Pairing { handle, ends, pins });
        // The one that asks may still have a key. Its own host comes first, as it is at hand.
        for (i, id) in ends.into_iter().enumerate() {
            let addr = if i == 0 { addr } else { self.address(ends[0], false).0 };
            if let Some(c) = self.chips.get_mut(&id) {
                c.ask_key(addr);
            }
        }
        self.settle(handle);
    }

    /// A chip gave its key for a link, or a PIN, or has neither.
    fn answer(&mut self, id: u32, addr: Addr, key: Option<[u8; 16]>, pin: Option<Vec<u8>>, no: bool) {
        let to = |b: &Self, p: &Pairing| {
            let i = p.ends.iter().position(|e| *e == id)?;
            (b.address(p.ends[1 - i], false).0 == addr).then_some(i)
        };
        let Some((p, i)) = (0..self.pairing.len()).find_map(|p| Some((p, to(self, &self.pairing[p])?))) else { return };
        let (handle, ends) = (self.pairing[p].handle, self.pairing[p].ends);
        if let Some(key) = key {
            let known = self.keys.get(&(ends[0].min(ends[1]), ends[0].max(ends[1]))) == Some(&key);
            return self.paired(handle, if known { 0 } else { NO_KEY }, false);
        }
        if no {
            return self.paired(handle, BAD_PIN, false);
        }
        self.pairing[p].pins[i] = pin;
        self.settle(handle);
    }

    fn settle(&mut self, handle: u16) {
        let Some(p) = self.pairing.iter().find(|p| p.handle == handle) else { return };
        if let [Some(a), Some(b)] = &p.pins {
            let why = if a == b { 0 } else { BAD_PIN };
            self.paired(handle, why, true);
        }
    }

    fn paired(&mut self, handle: u16, why: u8, new: bool) {
        let Some(i) = self.pairing.iter().position(|p| p.handle == handle) else { return };
        let p = self.pairing.swap_remove(i);
        let mut key = [0; 16];
        if new && why == 0 {
            key.iter_mut().for_each(|b| *b = self.random() as u8);
            self.keys.insert((p.ends[0].min(p.ends[1]), p.ends[0].max(p.ends[1])), key);
        }
        for (id, other) in [(p.ends[0], p.ends[1]), (p.ends[1], p.ends[0])] {
            let addr = self.address(other, false).0;
            if let Some(c) = self.chips.get_mut(&id) {
                c.paired(handle, addr, why, (new && why == 0).then_some(key), id == p.ends[0]);
            } else {
                self.news.push_back(News::Paired { to: id, handle, fine: why == 0 });
            }
        }
        if why != 0 {
            self.part(handle, None, BAD_PIN);
        }
    }

    /// Hands out all news, and what comes of it.
    fn pump(&mut self) {
        while let Some(n) = self.news.pop_front() {
            let (News::Frame { to, .. } | News::Up { to, .. } | News::Down { to, .. } | News::Paired { to, .. }) = n;
            let Some(h) = self.hosts.get_mut(&to) else { continue };
            match n {
                News::Frame { handle, channel, data, .. } => h.frame(handle, channel, &data),
                News::Down { handle, reason, .. } => h.parted(handle, reason),
                News::Paired { handle, fine, .. } => h.paired(handle, fine),
                News::Up { handle, .. } => {
                    let Some(l) = self.links.iter().find(|l| l.handle == handle) else { continue };
                    let other = l.other(to);
                    let asks = h.joined(handle, l.le, l.ends[0] == to);
                    let (addr, name) = (self.address(other, false).0, self.name(other));
                    let h = self.hosts.get_mut(&to).unwrap();
                    (h.peer, h.peer_name) = (addr, name);
                    if asks {
                        self.pair(handle, to);
                    }
                }
            }
            self.collect(to);
        }
    }

    /// Takes what a host of the game's own wants to send.
    fn collect(&mut self, id: u32) {
        let Some(h) = self.hosts.get_mut(&id) else { return };
        let (out, ends) = h.take_out();
        for (handle, channel, data) in out {
            self.frame(id, handle, channel, data);
        }
        if let Some(handle) = ends {
            self.part(handle, Some(id), USER_ENDED);
        }
    }

    fn name(&self, id: u32) -> String {
        let chip = self.chips.get(&id).map(|c| c.name());
        chip.or(self.hosts.get(&id).map(|h| h.name.clone())).unwrap_or_default()
    }

    /// Lets a host of the game's own do something, and sends what comes of it.
    pub fn with<T>(&mut self, id: u32, does: impl FnOnce(&mut Host) -> T) -> Option<T> {
        let out = does(self.hosts.get_mut(&id)?);
        self.collect(id);
        self.pump();
        Some(out)
    }

    /// Connects a host of the game's own to an address, for its serial port, or for what a Low
    /// Energy device has to offer. How that goes shows in the host's stage.
    pub fn connect(&mut self, id: u32, addr: Addr, le: bool) {
        if !self.hosts.contains_key(&id) {
            return;
        }
        self.with(id, |h| h.close());
        let to = self.find(id, addr, le);
        let h = self.hosts.get_mut(&id).unwrap();
        (h.stage, h.peer, h.failed) = (Stage::Calling, addr, String::new());
        h.peer_name.clear();
        match to {
            None => h.fail("It doesn't answer. Is it switched on and near enough?"),
            Some(to) if self.hosts.get(&to).is_some_and(|o| o.busy()) => {
                self.hosts.get_mut(&id).unwrap().fail("It is connected to something else.")
            }
            Some(to) if le || self.hosts.contains_key(&to) => {
                self.join(id, to, le);
            }
            Some(to) => {
                let me = &self.hosts[&id];
                let (addr, class) = (me.addr, me.class);
                self.chips.get_mut(&to).unwrap().called(id, addr, class);
            }
        }
        self.pump();
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn a_laptop_and_a_module() {
        let mut b = Bluetooth::default();
        let (pc, module) = ([0x5C, 0xF3, 0x70, 0, 0, 1], [0x98, 0xD3, 0x31, 0, 0, 2]);
        b.hosts.insert(1, Host::new(pc, "laptop", [0x0C, 1, 2]));
        b.hosts.insert(2, Host::new(module, "HC-05", [0, 0x1F, 0]).listening("1234"));
        assert_eq!(b.seen(1).iter().map(|s| (s.name.as_str(), s.addr, s.open)).collect::<Vec<_>>(), [("HC-05", module, true)]);
        assert!(b.seen(2).is_empty(), "a laptop doesn't show itself");
        b.hosts.get_mut(&1).unwrap().pin = "0000".into();
        b.connect(1, module, false);
        assert_eq!((b.hosts[&1].stage, b.hosts[&1].failed.as_str()), (Stage::Idle, "Wrong PIN."));
        b.hosts.get_mut(&1).unwrap().pin = "1234".into();
        b.connect(1, module, false);
        assert_eq!([b.hosts[&1].stage, b.hosts[&2].stage], [Stage::Ready; 2], "{}", b.hosts[&1].failed);
        assert_eq!((b.hosts[&2].peer, b.hosts[&1].peer_name.as_str()), (pc, "HC-05"));
        let long: Vec<u8> = (0..20_000).map(|i| (i % 251) as u8).collect();
        b.with(1, |h| h.send(&long));
        b.with(2, |h| h.send(b"hello"));
        assert!(b.hosts.get_mut(&2).unwrap().take() == long, "all of it, in order");
        assert_eq!(b.hosts.get_mut(&1).unwrap().take(), b"hello");
        // A second one finds it busy.
        b.hosts.insert(3, Host::new([1; 6], "other", [0; 3]));
        b.connect(3, module, false);
        assert_eq!(b.hosts[&3].failed, "It is connected to something else.");
        b.with(1, |h| h.close());
        assert_eq!(b.hosts[&2].stage, Stage::Idle);
        b.connect(3, [9; 6], false);
        assert!(b.hosts[&3].failed.starts_with("It doesn't answer"));
    }
}
