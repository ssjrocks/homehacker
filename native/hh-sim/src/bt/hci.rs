//! The Bluetooth controller of an emulated ESP32. The emulator connects here and passes on the
//! commands of the chip's own Bluetooth host, as they would go to a controller on a serial port.

use super::{Addr, Bluetooth, NO_ANSWER, Seen, bluetooth, name_in, signal};
use std::collections::BTreeMap;
use std::io::{Read, Write};
use std::net::{TcpListener, TcpStream};
use std::sync::mpsc::{Sender, channel};

/// What a chip's host may send at once, and what it gets at once, in bytes.
const ROOM: u16 = 1021;
const LE_ROOM: u16 = 251;
/// What these controllers can do. The bit for the newer way to pair is off, for all of them: so
/// they ask for a PIN when they want to know who it is, and not otherwise.
const ABILITIES: [u8; 8] = [0xFF, 0xFF, 0x8F, 0xFE, 0xDB, 0xFF, 0x53, 0x87];
/// The second page of that: Low Energy, also next to classic Bluetooth.
const HOST_ABILITIES: [u8; 8] = [6, 0, 0, 0, 0, 0, 0, 0];
const FAILED_TO_FIND: u8 = 0x02;
const NOT_KNOWN: u8 = 0x01;
const REFUSED: u8 = 0x0D;

#[derive(Default)]
struct Advert {
    on: bool,
    kind: u8,
    data: Vec<u8>,
    more: Vec<u8>,
}

/// A search for Low Energy devices.
struct Look {
    active: bool,
    once: bool,
    told: Vec<Addr>,
}

pub(crate) struct Controller {
    port: u16,
    addr: Addr,
    random: Addr,
    /// It goes by its random address.
    masked: bool,
    out: Option<Sender<Vec<u8>>>,
    name: String,
    class: [u8; 3],
    /// It can be found (1), it takes connections (2).
    scan: u8,
    more: Vec<u8>,
    advert: Advert,
    look: Option<Look>,
    /// Its next search asks devices for more.
    asks: bool,
    /// The Low Energy device it wants to connect to: an address, or any on its list.
    calls: Option<Option<Addr>>,
    list: Vec<Addr>,
    /// Seconds that its search for classic devices still takes.
    inquiry: Option<f64>,
    callers: Vec<(u32, Addr)>,
    partial: BTreeMap<u16, Vec<u8>>,
    /// The key it asked the other side of a link to have.
    secret: Option<(u16, [u8; 16])>,
}

fn turned(a: Addr) -> Addr {
    let mut a = a;
    a.reverse();
    a
}

fn addr_at(p: &[u8], at: usize) -> Addr {
    let mut a: Addr = p.get(at..at + 6).and_then(|b| b.try_into().ok()).unwrap_or_default();
    a.reverse();
    a
}

fn two(p: &[u8], at: usize) -> u16 {
    p.get(at..at + 2).map_or(0, |b| u16::from_le_bytes([b[0], b[1]]))
}

/// Whether a sketch uses Bluetooth, by the functions in its ELF file.
pub fn is_bluetooth(elf: &[u8]) -> bool {
    !crate::gdb::symbols(elf, &["esp_bt_controller_init"]).is_empty()
}

/// An ELF file without what only a debugger needs, which is nearly all of it.
pub fn stripped(elf: &[u8]) -> Option<Vec<u8>> {
    let u32_at = |i: usize| Some(u32::from_le_bytes(elf.get(i..i + 4)?.try_into().ok()?) as usize);
    let u16_at = |i: usize| Some(u16::from_le_bytes(elf.get(i..i + 2)?.try_into().ok()?) as usize);
    if !elf.starts_with(b"\x7fELF\x01\x01") {
        return None;
    }
    let (table, count, names) = (u32_at(32)?, u16_at(48)?, u16_at(50)?);
    let names_at = u32_at(table + names * 40 + 16)?;
    let is_debug = |s: usize| {
        let name = elf.get(names_at + u32_at(s)?..)?;
        Some(name.starts_with(b".debug") || name.starts_with(b".xt."))
    };
    // The sections keep their numbers, so nothing that refers to them has to change.
    let mut out = elf[..52].to_vec();
    let phdrs = (u32_at(28)?, u16_at(42)? * u16_at(44)?);
    let mut sections = elf.get(table..table + count * 40)?.to_vec();
    // The parts that get loaded stay where they are, as the program headers say.
    let loaded = (0..count).filter_map(|n| {
        let s = table + n * 40;
        (u32_at(s + 8)? & 2 != 0 && u32_at(s + 4)? != 8).then_some(u32_at(s + 16)? + u32_at(s + 20)?)
    });
    let end = loaded.max()?.max(phdrs.0 + phdrs.1);
    out.extend(elf.get(52..end)?);
    for n in 0..count {
        let s = table + n * 40;
        let (kind, flags, from, len) = (u32_at(s + 4)?, u32_at(s + 8)?, u32_at(s + 16)?, u32_at(s + 20)?);
        if flags & 2 != 0 || kind == 0 || kind == 8 {
            continue;
        }
        out.resize(out.len().next_multiple_of(4), 0);
        let at = out.len() as u32;
        let len = if is_debug(s)? { 0 } else { len };
        out.extend(elf.get(from..from + len)?);
        sections[n * 40 + 16..n * 40 + 20].copy_from_slice(&at.to_le_bytes());
        sections[n * 40 + 20..n * 40 + 24].copy_from_slice(&(len as u32).to_le_bytes());
    }
    out.resize(out.len().next_multiple_of(4), 0);
    let at = out.len() as u32;
    out[32..36].copy_from_slice(&at.to_le_bytes());
    out.extend(sections);
    Some(out)
}

/// Gives a chip a controller. The emulator is to connect to the port this gives.
pub fn open(id: u32, addr: Addr) -> std::io::Result<u16> {
    let gate = TcpListener::bind("127.0.0.1:0")?;
    let port = gate.local_addr()?.port();
    close(id);
    let c = Controller {
        port,
        addr,
        random: [0; 6],
        masked: false,
        out: None,
        name: String::new(),
        class: [0; 3],
        scan: 0,
        more: Vec::new(),
        advert: Advert::default(),
        look: None,
        asks: false,
        calls: None,
        list: Vec::new(),
        inquiry: None,
        callers: Vec::new(),
        partial: BTreeMap::new(),
        secret: None,
    };
    bluetooth().chips.insert(id, c);
    std::thread::spawn(move || {
        for s in gate.incoming() {
            let mine = |b: &mut Bluetooth| b.chips.get(&id).is_some_and(|c| c.port == port);
            let Ok(s) = s else { break };
            if !mine(&mut bluetooth()) {
                break;
            }
            let _ = serve(id, port, s);
            if !mine(&mut bluetooth()) {
                break;
            }
        }
    });
    Ok(port)
}

/// The port on this computer that a chip's emulator is to connect to.
pub fn port(id: u32) -> Option<u16> {
    bluetooth().chips.get(&id).map(|c| c.port)
}

/// Takes a chip's controller away.
pub fn close(id: u32) {
    let mut b = bluetooth();
    b.silence(id);
    let old = b.chips.remove(&id);
    drop(b);
    if let Some(old) = old {
        // Wakes the thread that waits for the emulator.
        let _ = TcpStream::connect(("127.0.0.1", old.port));
    }
}

fn serve(id: u32, port: u16, mut s: TcpStream) -> std::io::Result<()> {
    s.set_nodelay(true)?;
    let mut to = s.try_clone()?;
    let (tx, rx) = channel::<Vec<u8>>();
    match bluetooth().chips.get_mut(&id).filter(|c| c.port == port) {
        Some(c) => c.out = Some(tx),
        None => return Ok(()),
    }
    // On a thread of its own, so that a slow emulator holds nobody up.
    std::thread::spawn(move || rx.iter().try_for_each(|p| to.write_all(&p)));
    let log = std::env::var_os("HH_BT_LOG").is_some();
    loop {
        let mut kind = [0; 1];
        s.read_exact(&mut kind)?;
        let mut head = [0; 4];
        let n = if kind[0] == 2 { 4 } else { 3 };
        s.read_exact(&mut head[..n])?;
        let len = if kind[0] == 2 { two(&head, 2) as usize } else { head[2] as usize };
        let mut p = vec![0; len];
        s.read_exact(&mut p)?;
        if log {
            eprintln!("bt {id} > {} {:02x?} {:02x?}", kind[0], &head[..n], &p[..len.min(48)]);
        }
        let mut b = bluetooth();
        if b.chips.get(&id).is_none_or(|c| c.port != port) {
            return Ok(());
        }
        match kind[0] {
            1 => b.command(id, two(&head, 0), &p),
            2 => b.data(id, two(&head, 0), &p),
            _ => {}
        }
        b.pump();
    }
}

impl Controller {
    fn send(&mut self, p: Vec<u8>) {
        if std::env::var_os("HH_BT_LOG").is_some() {
            eprintln!("bt   < {:02x?}", &p[..p.len().min(64)]);
        }
        if let Some(o) = &self.out {
            let _ = o.send(p);
        }
    }

    fn event(&mut self, code: u8, params: &[&[u8]]) {
        let body = params.concat();
        let mut p = vec![4, code, body.len() as u8];
        p.extend(body);
        self.send(p);
    }

    /// The end of a command, with what it gives.
    fn done(&mut self, op: u16, status: u8, more: &[u8]) {
        self.event(0x0E, &[&[1], &op.to_le_bytes(), &[status], more]);
    }

    /// A command was taken on. What comes of it follows.
    fn taken(&mut self, op: u16, status: u8) {
        self.event(0x0F, &[&[status, 1], &op.to_le_bytes()]);
    }

    pub fn clear(&mut self) {
        self.masked = false;
        self.scan = 0;
        self.advert = Advert::default();
        (self.look, self.calls, self.inquiry, self.secret) = (None, None, None, None);
        self.list.clear();
        self.callers.clear();
        self.partial.clear();
        self.more.clear();
        self.name.clear();
    }

    pub fn address(&self, le: bool) -> (Addr, bool) {
        if le && self.masked { (self.random, true) } else { (self.addr, false) }
    }

    pub fn name(&self) -> String {
        if !self.name.is_empty() {
            return self.name.clone();
        }
        name_in(&self.advert.data).or(name_in(&self.advert.more)).unwrap_or_default()
    }

    pub fn answers(&self, addr: Addr, le: bool) -> bool {
        if le { self.advert.on && matches!(self.advert.kind, 0 | 1 | 4) && self.address(true).0 == addr } else { self.scan & 2 != 0 && self.addr == addr }
    }

    pub fn shows(&self, id: u32) -> Vec<Seen> {
        let mut out = Vec::new();
        let blank = Seen {
            id, addr: self.addr, random: false, le: false, name: self.name.clone(), rssi: 0, class: self.class,
            open: self.scan & 2 != 0, data: self.more.clone(), more: Vec::new(), kind: 0,
        };
        let a = &self.advert;
        if a.on {
            let (addr, random) = self.address(true);
            let name = name_in(&a.data).or(name_in(&a.more)).unwrap_or_default();
            let open = matches!(a.kind, 0 | 1 | 4);
            out.push(Seen { addr, random, le: true, name, open, data: a.data.clone(), more: a.more.clone(), kind: a.kind, ..blank.clone() });
        }
        if self.scan & 1 != 0 {
            out.push(blank);
        }
        out
    }

    pub fn joined(&mut self, handle: u16, le: bool, first: bool, (addr, random): (Addr, bool)) {
        let h = handle.to_le_bytes();
        self.partial.remove(&handle);
        if le {
            if first {
                self.calls = None;
            } else {
                self.advert.on = false;
            }
            // Every 30 ms, and lost after 5 s of silence.
            let timing = [24, 0, 0, 0, 0xF4, 1, 0];
            self.event(0x3E, &[&[1, 0], &h, &[!first as u8, random as u8], &turned(addr), &timing]);
        } else {
            self.callers.retain(|c| c.1 != addr);
            self.event(0x03, &[&[0], &h, &turned(addr), &[1, 0]]);
        }
    }

    pub fn parted(&mut self, handle: u16, reason: u8) {
        self.partial.remove(&handle);
        self.event(0x05, &[&[0], &handle.to_le_bytes(), &[reason]]);
    }

    /// Somebody wants to connect. The chip's host decides.
    pub fn called(&mut self, by: u32, addr: Addr, class: [u8; 3]) {
        self.callers.push((by, addr));
        self.event(0x04, &[&turned(addr), &class, &[1]]);
    }

    pub fn ask_key(&mut self, addr: Addr) {
        self.event(0x17, &[&turned(addr)]);
    }

    pub fn paired(&mut self, handle: u16, addr: Addr, why: u8, key: Option<[u8; 16]>, asked: bool) {
        if let Some(k) = key {
            self.event(0x18, &[&turned(addr), &k, &[0]]);
        }
        if asked {
            self.event(0x06, &[&[why], &handle.to_le_bytes()]);
        }
    }

    /// Bytes of a channel for the chip's host, in as many packets as it takes.
    pub fn frame(&mut self, handle: u16, le: bool, channel: u16, data: &[u8]) {
        let whole = [&(data.len() as u16).to_le_bytes(), &channel.to_le_bytes(), data].concat();
        for (i, c) in whole.chunks(if le { LE_ROOM } else { ROOM } as usize).enumerate() {
            let head = handle | if i == 0 { 0x2000 } else { 0x1000 };
            self.send([&[2], &head.to_le_bytes()[..], &(c.len() as u16).to_le_bytes(), c].concat());
        }
    }
}

impl Bluetooth {
    /// A packet of the chip's host for the other side of a link.
    fn data(&mut self, id: u32, head: u16, p: &[u8]) {
        let handle = head & 0xFFF;
        let c = self.chips.get_mut(&id).unwrap();
        let whole = c.partial.entry(handle).or_default();
        if head >> 12 & 3 != 1 {
            whole.clear();
        }
        whole.extend(p);
        let need = two(whole, 0) as usize + 4;
        let ready = (whole.len() >= need && whole.len() >= 4).then(|| std::mem::take(whole));
        c.event(0x13, &[&[1], &handle.to_le_bytes(), &[1, 0]]);
        if let Some(w) = ready {
            self.frame(id, handle, two(&w, 2), w[4..need].to_vec());
        }
    }

    /// Those who look for others see who is there, and those who want to connect do.
    pub(super) fn search(&mut self, id: u32, dt: f64) {
        let c = &self.chips[&id];
        if c.look.is_none() && c.calls.is_none() && c.inquiry.is_none() {
            return;
        }
        let seen = self.seen(id);
        let c = self.chips.get_mut(&id).unwrap();
        if let Some(mut l) = c.look.take() {
            for s in seen.iter().filter(|s| s.le) {
                if l.once && l.told.contains(&s.addr) {
                    continue;
                }
                l.told.push(s.addr);
                let head = |kind: u8, n: usize| [&[2, 1, kind, s.random as u8][..], &turned(s.addr), &[n as u8]].concat();
                let kind = match s.kind {
                    4 => 1,
                    k => k,
                };
                c.event(0x3E, &[&head(kind, s.data.len()), &s.data, &[s.rssi as i8 as u8]]);
                if l.active && kind != 3 {
                    c.event(0x3E, &[&head(4, s.more.len()), &s.more, &[s.rssi as i8 as u8]]);
                }
            }
            c.look = Some(l);
        }
        if let Some(left) = c.inquiry {
            c.inquiry = (left > dt).then_some(left - dt);
            if left <= dt {
                c.event(0x01, &[&[0]]);
            }
        }
        if let Some(who) = &c.calls {
            let wanted = |s: &&Seen| s.le && s.open && who.map_or(c.list.contains(&s.addr), |a| a == s.addr);
            if let Some(to) = seen.iter().find(wanted).map(|s| s.id) {
                self.join(id, to, true);
            }
        }
    }

    /// A chip looks for classic devices.
    fn inquire(&mut self, id: u32) {
        for s in self.seen(id).iter().filter(|s| !s.le) {
            let mut more = s.data.clone();
            if name_in(&more).is_none() && !s.name.is_empty() {
                more = [&[s.name.len() as u8 + 1, 9], s.name.as_bytes()].concat();
            }
            more.resize(240, 0);
            let c = self.chips.get_mut(&id).unwrap();
            c.event(0x2F, &[&[1], &turned(s.addr), &[1, 0], &s.class, &[0, 0, s.rssi as i8 as u8], &more]);
        }
    }

    fn command(&mut self, id: u32, op: u16, p: &[u8]) {
        let at = |i: usize| p.get(i).copied().unwrap_or(0);
        let handle = two(p, 0) & 0xFFF;
        let h = handle.to_le_bytes();
        let other = self.link(handle).filter(|l| l.ends.contains(&id)).map(|l| l.other(id));
        macro_rules! me {
            () => {
                self.chips.get_mut(&id).unwrap()
            };
        }
        // Commands about a link that is gone fail.
        let about_link = matches!(op, 0x0406 | 0x040F | 0x0411 | 0x0413 | 0x041B..=0x041D | 0x0803 | 0x0804 | 0x2013 | 0x2016 | 0x2019 | 0x2032);
        if about_link && other.is_none() {
            return me!().taken(op, FAILED_TO_FIND);
        }
        match op {
            // ---- the controller itself
            0x0C03 => {
                self.silence(id);
                me!().done(op, 0, &[]);
            }
            0x0C0D => me!().done(op, 0, &[0, 0, 0, 0]),
            0x0C12 => me!().done(op, 0, &[0, 0]),
            0x0C13 => {
                let end = p.iter().position(|b| *b == 0).unwrap_or(p.len());
                let c = me!();
                c.name = String::from_utf8_lossy(&p[..end]).into();
                c.done(op, 0, &[]);
            }
            0x0C14 => {
                let mut name = me!().name.clone().into_bytes();
                name.resize(248, 0);
                me!().done(op, 0, &name);
            }
            0x0C19 => {
                let v = me!().scan;
                me!().done(op, 0, &[v]);
            }
            0x0C1A => {
                let c = me!();
                c.scan = at(0);
                c.done(op, 0, &[]);
            }
            0x0C23 => {
                let v = me!().class;
                me!().done(op, 0, &v);
            }
            0x0C24 => {
                let c = me!();
                c.class = [at(0), at(1), at(2)];
                c.done(op, 0, &[]);
            }
            0x0C35 => {} // the host tells that it has room again, and expects no answer
            0x0C28 | 0x0C37 | 0x080D => me!().done(op, 0, &h),
            0x0C2D => me!().done(op, 0, &[h[0], h[1], 3]),
            0x0C52 => {
                let c = me!();
                c.more = p.get(1..).unwrap_or_default().to_vec();
                c.done(op, 0, &[]);
            }
            0x1001 => me!().done(op, 0, &[0x0A, 0, 0, 0x0A, 0x60, 0, 0, 0]),
            0x1002 => me!().done(op, 0, &[0xFF; 64]),
            0x1003 => me!().done(op, 0, &ABILITIES),
            0x1004 => {
                let page = if at(0) == 0 { ABILITIES } else { HOST_ABILITIES };
                me!().done(op, 0, &[&[at(0), 1], &page[..]].concat());
            }
            0x1005 => me!().done(op, 0, &[ROOM as u8, (ROOM >> 8) as u8, 64, 9, 0, 1, 0]),
            0x1009 => {
                let a = turned(me!().addr);
                me!().done(op, 0, &a);
            }
            0x1403 => me!().done(op, 0, &[h[0], h[1], 0xFF]),
            0x1405 => {
                let rssi = other.map_or(0.0, |o| signal(id, o)) as i8 as u8;
                me!().done(op, if other.is_some() { 0 } else { FAILED_TO_FIND }, &[h[0], h[1], rssi]);
            }
            0x1408 => me!().done(op, 0, &[h[0], h[1], 16]),
            // ---- classic: finding and connecting
            0x0401 => {
                let c = me!();
                c.taken(op, 0);
                c.inquiry = Some(at(3) as f64 * 1.28);
                self.inquire(id);
            }
            0x0402 => {
                let c = me!();
                c.inquiry = None;
                c.done(op, 0, &[]);
            }
            0x0405 => {
                let addr = addr_at(p, 0);
                me!().taken(op, 0);
                let me = (me!().addr, me!().class);
                match self.find(id, addr, false) {
                    Some(to) if self.hosts.get(&to).is_some_and(|h| h.busy()) => {
                        me!().event(0x03, &[&[REFUSED, 0, 0], &turned(addr), &[1, 0]]);
                    }
                    Some(to) if self.hosts.contains_key(&to) => drop(self.join(id, to, false)),
                    Some(to) => self.chips.get_mut(&to).unwrap().called(id, me.0, me.1),
                    None => me!().event(0x03, &[&[NO_ANSWER, 0, 0], &turned(addr), &[1, 0]]),
                }
            }
            0x0406 => {
                me!().taken(op, 0);
                self.part(handle, Some(id), at(2));
            }
            0x0408 => me!().done(op, FAILED_TO_FIND, &p[..p.len().min(6)]),
            0x0409 | 0x040A => {
                let addr = addr_at(p, 0);
                let c = me!();
                let caller = c.callers.iter().position(|x| x.1 == addr).map(|i| c.callers.remove(i).0);
                c.taken(op, if caller.is_some() { 0 } else { FAILED_TO_FIND });
                let mine = turned(c.addr);
                let Some(from) = caller else { return };
                if op == 0x0409 {
                    self.join(from, id, false);
                } else if let Some(o) = self.chips.get_mut(&from) {
                    o.event(0x03, &[&[at(6), 0, 0], &mine, &[1, 0]]);
                } else if let Some(o) = self.hosts.get_mut(&from) {
                    o.fail("It doesn't want to connect.");
                }
            }
            0x040B => {
                me!().done(op, 0, &p[..p.len().min(6)]);
                let key = p.get(6..22).and_then(|k| k.try_into().ok());
                self.answer(id, addr_at(p, 0), key, None, false);
            }
            0x040C => {
                let c = me!();
                c.done(op, 0, &p[..p.len().min(6)]);
                c.event(0x16, &[&p[..p.len().min(6)]]); // no key: then it needs a PIN
            }
            0x040D => {
                me!().done(op, 0, &p[..p.len().min(6)]);
                let pin = p.get(7..7 + (at(6) as usize).min(16)).map(|b| b.to_vec());
                self.answer(id, addr_at(p, 0), None, pin, false);
            }
            0x040E => {
                me!().done(op, 0, &p[..p.len().min(6)]);
                self.answer(id, addr_at(p, 0), None, None, true);
            }
            0x040F => {
                let c = me!();
                c.taken(op, 0);
                c.event(0x1D, &[&[0], &h, &[at(2), at(3)]]);
            }
            0x0411 => {
                me!().taken(op, 0);
                self.pair(handle, id);
            }
            0x0413 => {
                me!().taken(op, 0);
                for e in [Some(id), other].into_iter().flatten() {
                    if let Some(c) = self.chips.get_mut(&e) {
                        c.event(0x08, &[&[0], &h, &[at(2)]]);
                    }
                }
            }
            0x0419 => {
                let addr = addr_at(p, 0);
                me!().taken(op, 0);
                let mut near = self.links.iter().filter(|l| l.ends.contains(&id)).map(|l| l.other(id));
                let found = near.find(|o| self.address(*o, false).0 == addr).or(self.find(id, addr, false));
                let mut name = found.map(|o| self.name(o)).unwrap_or_default().into_bytes();
                name.resize(248, 0);
                me!().event(0x07, &[&[if found.is_some() { 0 } else { NO_ANSWER }], &turned(addr), &name]);
            }
            0x041A => me!().done(op, 0, &p[..p.len().min(6)]),
            0x041B => {
                let c = me!();
                c.taken(op, 0);
                c.event(0x0B, &[&[0], &h, &ABILITIES]);
            }
            0x041C => {
                let c = me!();
                c.taken(op, 0);
                let page = if at(2) == 0 { ABILITIES } else { HOST_ABILITIES };
                c.event(0x23, &[&[0], &h, &[at(2), 1], &page]);
            }
            0x041D => {
                let c = me!();
                c.taken(op, 0);
                c.event(0x0C, &[&[0], &h, &[0x0A, 0x60, 0, 0, 0]]);
            }
            0x0803 | 0x0804 => {
                // Asked to rest between packets, or not to.
                let c = me!();
                c.taken(op, 0);
                let every = if op == 0x0803 { [at(2), at(3)] } else { [0, 0] };
                c.event(0x14, &[&[0], &h, &[if op == 0x0803 { 2 } else { 0 }], &every]);
            }
            0x0807 => {
                let c = me!();
                c.taken(op, 0);
                c.event(0x0D, &[&[0], p]);
            }
            0x0809 => {
                let second = self.link(handle).is_some_and(|l| l.ends[1] == id);
                me!().done(op, 0, &[h[0], h[1], second as u8]);
            }
            0x080B => {
                let c = me!();
                c.taken(op, 0);
                c.event(0x12, &[&[0], &p[..p.len().min(7)]]);
            }
            0x080C => me!().done(op, 0, &[h[0], h[1], 0, 0]),
            // ---- Low Energy
            0x2002 => me!().done(op, 0, &[LE_ROOM as u8, 0, 12]),
            0x2060 => me!().done(op, 0, &[LE_ROOM as u8, 0, 12, 0, 0, 0]),
            // Encryption, and packets of up to 251 bytes.
            0x2003 => me!().done(op, 0, &[0x21, 0, 0, 0, 0, 0, 0, 0]),
            0x2005 => {
                let c = me!();
                c.random = addr_at(p, 0);
                c.done(op, 0, &[]);
            }
            0x2006 => {
                let c = me!();
                (c.advert.kind, c.masked) = (at(4), at(5) & 1 == 1);
                c.done(op, 0, &[]);
            }
            0x2007 => me!().done(op, 0, &[3]),
            0x2008 | 0x2009 => {
                let c = me!();
                let data = p.get(1..1 + (at(0) as usize).min(31)).unwrap_or_default().to_vec();
                *if op == 0x2008 { &mut c.advert.data } else { &mut c.advert.more } = data;
                c.done(op, 0, &[]);
            }
            0x200A => {
                let c = me!();
                c.advert.on = at(0) == 1;
                c.done(op, 0, &[]);
            }
            0x200B => {
                let c = me!();
                c.asks = at(0) == 1;
                c.done(op, 0, &[]);
            }
            0x200C => {
                let c = me!();
                c.look = (at(0) == 1).then(|| Look { active: c.asks, once: at(1) == 1, told: Vec::new() });
                c.done(op, 0, &[]);
                self.search(id, 0.0);
            }
            0x200D => {
                let c = me!();
                c.taken(op, 0);
                c.calls = Some((at(4) == 0).then(|| addr_at(p, 6)));
                self.search(id, 0.0);
            }
            0x200E => {
                let c = me!();
                let was = c.calls.take().is_some();
                c.done(op, if was { 0 } else { 0x0C }, &[]);
                if was {
                    c.event(0x3E, &[&[1, FAILED_TO_FIND], &[0; 17]]);
                }
            }
            0x200F | 0x202A => me!().done(op, 0, &[12]),
            0x2010 => {
                let c = me!();
                c.list.clear();
                c.done(op, 0, &[]);
            }
            0x2011 | 0x2012 => {
                let (a, c) = (addr_at(p, 1), me!());
                c.list.retain(|x| *x != a);
                if op == 0x2011 {
                    c.list.push(a);
                }
                c.done(op, 0, &[]);
            }
            0x2013 => {
                me!().taken(op, 0);
                let timing = [at(4), at(5), at(6), at(7), at(8), at(9)];
                for e in [Some(id), other].into_iter().flatten() {
                    if let Some(c) = self.chips.get_mut(&e) {
                        c.event(0x3E, &[&[3, 0], &h, &timing]);
                    }
                }
            }
            0x2015 => me!().done(op, 0, &[h[0], h[1], 0xFF, 0xFF, 0xFF, 0xFF, 0x1F]),
            0x2016 => {
                let c = me!();
                c.taken(op, 0);
                c.event(0x3E, &[&[4, 0], &h, &[0x21, 0, 0, 0, 0, 0, 0, 0]]);
            }
            0x2018 => {
                let r = [self.random().to_le_bytes(), self.random().to_le_bytes()].concat();
                me!().done(op, 0, &r);
            }
            0x2019 => {
                let Some(o) = other else { return };
                if !self.chips.contains_key(&o) {
                    return me!().taken(op, 0x1A);
                }
                let c = me!();
                c.taken(op, 0);
                c.secret = p.get(12..28).and_then(|k| Some((handle, k.try_into().ok()?)));
                self.chips.get_mut(&o).unwrap().event(0x3E, &[&[5], &h, &p[2..12]]);
            }
            0x201A | 0x201B => {
                me!().done(op, 0, &h);
                let key: Option<[u8; 16]> = p.get(2..18).and_then(|k| k.try_into().ok());
                let Some(o) = other.and_then(|o| self.chips.get_mut(&o)) else { return };
                let wanted = o.secret.take();
                let fine = op == 0x201A && wanted.is_some_and(|w| w.0 == handle && Some(w.1) == key);
                o.event(0x08, &[&[if fine { 0 } else { super::NO_KEY }], &h, &[fine as u8]]);
                if fine {
                    me!().event(0x08, &[&[0], &h, &[1]]);
                }
            }
            0x201C => me!().done(op, 0, &[0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 3, 0, 0]),
            0x2020 | 0x2021 | 0x2022 => me!().done(op, 0, &h),
            0x2023 => me!().done(op, 0, &[27, 0, 0x48, 1]),
            0x202F => me!().done(op, 0, &[251, 0, 0x48, 8, 251, 0, 0x48, 8]),
            0x2030 => me!().done(op, 0, &[h[0], h[1], 1, 1]),
            0x2032 => {
                let c = me!();
                c.taken(op, 0);
                c.event(0x3E, &[&[0x0C, 0], &h, &[1, 1]]);
            }
            0x2017 | 0x2025 | 0x2026 | 0xFC00.. => me!().done(op, NOT_KNOWN, &[]),
            _ => me!().done(op, 0, &[]),
        }
    }
}

