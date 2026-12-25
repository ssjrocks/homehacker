//! The radio of an emulated ESP32. The emulator has one access point that is always near. This
//! turns it into the networks of the game: where the firmware enters one of the Wi-Fi driver's
//! public functions, the chip is stopped, and what goes in or comes out is changed.
//!
//! - A sketch asks for a network by name. If the game has one of that name in reach, the driver is
//!   told the emulator's name instead, else a name that doesn't exist. It then really connects, is
//!   really refused for a wrong password, or really finds nothing.
//! - Signal strength, names and scan results are filled in when the driver has answered.
//! - When the signal is gone, the driver is made to leave the network, and the sketch is told that
//!   the access point went silent.
//! - ESP-NOW messages are read where they are sent, and given to the receiving chip's own function.

use crate::air::{Heard, LOST, OWN, Packet, air};
use crate::gdb::{Cpu, Gdb, Kept};
use std::collections::BTreeMap;

/// The functions this needs the addresses of.
pub const NEEDED: [&str; 17] = [
    "esp_wifi_set_config", "esp_wifi_get_config", "esp_wifi_connect", "esp_wifi_disconnect", "esp_wifi_sta_get_ap_info",
    "esp_wifi_scan_get_ap_num", "esp_wifi_scan_get_ap_records", "esp_event_post", "esp_now_send", "esp_now_register_recv_cb",
    "esp_now_register_send_cb", "malloc", "delay", "_Z4loopv", "WIFI_EVENT", "esp_wifi_stop",
    UPDATES,
];

/// A sketch that has this can be replaced over the air.
pub const UPDATES: &str = "_ZN15ArduinoOTAClass6handleEv";

/// How long an access point has to be silent before the chip gives up on it.
const SILENCE_NS: u64 = 3_000_000_000;
const NOBODY: &str = "(nothing of that name here)";

#[derive(Clone, Copy, Debug, PartialEq)]
enum Fun {
    SetConfig,
    GetConfig,
    Connect,
    ApInfo,
    ScanNum,
    ScanRecords,
    Event,
    Stop,
    NowSend,
    NowReceiver,
    NowSender,
    /// The sketch's own function that hears how a message went.
    NowSent,
    /// A place where the sketch itself can be made to call something.
    Idle,
}

/// What to do when a called function is done.
#[derive(Debug)]
enum Then {
    /// It gave us memory to work in; go on with this one.
    Memory(Fun),
    /// It wrote the station's settings to our memory; change them.
    Settings,
    Nothing,
}

struct Call {
    function: u32,
    at: u32,
    sp: u32,
    turn: u32,
    kept: Kept,
    then: Then,
}

/// Something to change behind a function: which one, and the pointers it was given.
struct After {
    at: u32,
    sp: u32,
    turn: u32,
    fun: Fun,
    to: [u32; 2],
}

pub struct Wifi {
    id: u32,
    xtensa: bool,
    /// The emulator's own network.
    name: String,
    password: String,
    known: BTreeMap<String, u32>,
    entries: BTreeMap<u32, Fun>,
    calls: Vec<Call>,
    after: Vec<After>,
    memory: u32,
    /// What the sketch asked for: name and password.
    want: Option<(String, String)>,
    /// The access point the driver is on its way to.
    towards: Option<Heard>,
    /// A record of an access point as this driver writes them.
    record: Vec<u8>,
    own: Option<Heard>,
    silent_since: Option<u64>,
    /// It has to be made to leave, and then: it was.
    cut: bool,
    cutting: bool,
    idling: bool,
    receiver: u32,
    failed: bool,
}

fn text(b: &[u8]) -> String {
    String::from_utf8_lossy(&b[..b.iter().position(|&c| c == 0).unwrap_or(b.len())]).into_owned()
}

fn padded(s: &str, len: usize) -> Vec<u8> {
    let mut b = s.as_bytes()[..s.len().min(len)].to_vec();
    b.resize(len, 0);
    b
}

impl Wifi {
    pub fn new(id: u32, xtensa: bool, name: &str, password: &str, known: Vec<(String, u32)>) -> Option<Self> {
        let known: BTreeMap<_, _> = known.into_iter().collect();
        // A sketch without Wi-Fi has none of this.
        known.contains_key("esp_wifi_connect").then(|| Self {
            id,
            xtensa,
            name: name.into(),
            password: password.into(),
            known,
            entries: BTreeMap::new(),
            calls: Vec::new(),
            after: Vec::new(),
            memory: 0,
            want: None,
            towards: None,
            record: Vec::new(),
            own: None,
            silent_since: None,
            cut: false,
            cutting: false,
            idling: false,
            receiver: 0,
            failed: false,
        })
    }

    /// Stops to set when the chip starts. The chip has to be halted.
    pub fn begin(&mut self, g: &mut Gdb) {
        use Fun::*;
        for (name, fun) in [
            ("esp_wifi_set_config", SetConfig),
            ("esp_wifi_get_config", GetConfig),
            ("esp_wifi_connect", Connect),
            ("esp_wifi_sta_get_ap_info", ApInfo),
            ("esp_wifi_scan_get_ap_num", ScanNum),
            ("esp_wifi_scan_get_ap_records", ScanRecords),
            ("esp_event_post", Event),
            ("esp_wifi_stop", Stop),
            ("esp_now_send", NowSend),
            ("esp_now_register_recv_cb", NowReceiver),
            ("esp_now_register_send_cb", NowSender),
        ] {
            if let Some(&at) = self.known.get(name) {
                self.entries.insert(at, fun);
            }
        }
        let set: Vec<String> = self.entries.keys().map(|a| format!("Z0,{a:x},2")).collect();
        g.ask(&set);
    }

    /// Takes all stops away again. The chip has to be halted.
    pub fn forget(&mut self, g: &mut Gdb) {
        self.restart();
        let off: Vec<String> = self.entries.keys().map(|a| format!("z0,{a:x},2")).collect();
        g.ask(&off);
        self.entries.clear();
        self.idling = false;
    }

    pub fn knows(&self, function: &str) -> bool {
        self.known.contains_key(function)
    }

    /// The chip starts anew. The stops stay, and so do the network it was told last and the one it
    /// made: a real one has them in its flash, and isn't told again when nothing about them changes.
    pub fn restart(&mut self) {
        self.calls.clear();
        self.after.clear();
        (self.memory, self.receiver, self.failed) = (0, 0, false);
        self.towards = None;
        self.leave();
        let mut air = air();
        if let Some(s) = air.stations.get_mut(&self.id) {
            (s.own, s.listens) = (None, false);
            s.inbox.clear();
        }
    }

    fn leave(&mut self) {
        (self.silent_since, self.cut, self.cutting) = (None, false, false);
        self.record.clear();
        if let Some(s) = air().stations.get_mut(&self.id) {
            s.joined = None;
        }
    }

    /// Looks at what changed in the air. True when the chip has to be halted for `prepare`.
    pub fn look(&mut self, now: u64) -> bool {
        let air = air();
        let Some(s) = air.stations.get(&self.id) else { return false };
        if s.joined.is_some() && air.signal(self.id).is_none_or(|r| r < LOST) {
            let since = *self.silent_since.get_or_insert(now);
            self.cut |= now.saturating_sub(since) > SILENCE_NS;
        } else {
            self.silent_since = None;
        }
        !self.idling && (self.cut || self.receiver != 0 && !s.inbox.is_empty())
    }

    /// Has the sketch stop the next time it does nothing in particular. The chip has to be halted.
    pub fn prepare(&mut self, g: &mut Gdb) {
        let idle: Vec<u32> = ["delay", "_Z4loopv"].iter().filter_map(|n| self.known.get(*n).copied()).collect();
        g.ask(&idle.iter().map(|a| format!("Z0,{a:x},2")).collect::<Vec<_>>());
        self.entries.extend(idle.into_iter().map(|a| (a, Fun::Idle)));
        self.idling = true;
    }

    /// The chip has stopped. Does what there is to do and lets it run on.
    pub fn stopped(&mut self, g: &mut Gdb, reply: &[u8]) -> Option<()> {
        let mut cpu = Cpu::new(g, reply, self.xtensa)?;
        let mut more = Vec::new();
        let (pc, sp) = (cpu.pc(), cpu.sp());
        if let Some(i) = self.calls.iter().position(|c| c.at == pc && c.sp == sp) {
            let c = self.calls.remove(i);
            cpu.set_turn(c.turn);
            let result = cpu.arg(0);
            cpu.restore(c.kept);
            match c.then {
                Then::Memory(fun) => {
                    self.memory = result;
                    if result != 0 {
                        self.enter(g, &mut cpu, fun, &mut more)?;
                    }
                }
                Then::Settings => self.settings(g, &mut cpu, &mut more)?,
                Then::Nothing => {
                    if self.entries.get(&pc) == Some(&Fun::Idle) {
                        self.enter(g, &mut cpu, Fun::Idle, &mut more)?;
                    }
                }
            }
        } else if let Some(i) = self.after.iter().position(|a| a.at == pc && a.sp == sp) {
            let a = self.after.remove(i);
            if !self.after.iter().any(|o| o.at == pc) && !self.entries.contains_key(&pc) {
                more.push(format!("z0,{pc:x},2"));
            }
            cpu.set_turn(a.turn);
            self.behind(g, a.fun, a.to, cpu.arg(0), &mut more)?;
        } else if let Some(&fun) = self.entries.get(&pc) {
            // Not where we called it ourselves.
            if !self.calls.iter().any(|c| c.function == pc && c.sp == sp) {
                self.enter(g, &mut cpu, fun, &mut more)?;
            }
        }
        more.extend(cpu.changes());
        g.go_on(more)
    }

    fn call(&mut self, cpu: &mut Cpu, function: u32, args: &[u32], then: Then) {
        let (at, sp, turn) = (cpu.pc(), cpu.sp(), cpu.turn());
        let kept = cpu.call(function, args);
        self.calls.push(Call { function, at, sp, turn, kept, then });
    }

    fn later(&mut self, cpu: &Cpu, fun: Fun, to: [u32; 2], more: &mut Vec<String>) {
        let at = cpu.back();
        self.after.push(After { at, sp: cpu.sp(), turn: cpu.turn(), fun, to });
        more.push(format!("Z0,{at:x},2"));
    }

    /// The firmware is about to run one of the functions.
    fn enter(&mut self, g: &mut Gdb, cpu: &mut Cpu, fun: Fun, more: &mut Vec<String>) -> Option<()> {
        let (a, b, c) = (cpu.arg(0), cpu.arg(1), cpu.arg(2));
        // One of the sketch's loops is away on our behalf, and comes back to a stop like this one.
        // Until then the others just pass: they must not take the stops away.
        if fun == Fun::Idle && self.calls.iter().any(|c| self.entries.get(&c.at) == Some(&Fun::Idle)) {
            return Some(());
        }
        if self.memory == 0 && matches!(fun, Fun::Connect | Fun::Idle) {
            let malloc = *self.known.get("malloc")?;
            self.call(cpu, malloc, &[2048], Then::Memory(fun));
            return Some(());
        }
        match fun {
            Fun::SetConfig if a == 0 => {
                let s = g.read(b, 96)?;
                let (name, password) = (text(&s[..32]), text(&s[32..]));
                if name != NOBODY {
                    self.want = Some((name, password));
                }
            }
            Fun::SetConfig if a == 1 => {
                let s = g.read(b, 104)?;
                let open = u32::from_le_bytes(s[100..104].try_into().unwrap()) == 0;
                let n = if s[96] > 0 && s[96] <= 32 { s[96] as usize } else { 32 };
                let password = if open { String::new() } else { text(&s[32..96]) };
                let fits = password.len() >= 8; // or the driver refuses it, as it should
                let mut own = Heard { ssid: text(&s[..n]), password, channel: s[97].max(1), lan: OWN + self.id, ..Default::default() };
                let mut air = air();
                if let Some(st) = air.stations.get_mut(&self.id) {
                    own.bssid = st.mac;
                    own.bssid[5] |= 1;
                    if st.own.is_some() {
                        st.own = Some(own.clone());
                    }
                }
                self.own = Some(own);
                // The emulator goes on this network itself, with the only password it has.
                if fits {
                    more.push(Gdb::poke(b + 32, &padded(&self.password, 64)));
                    self.later(cpu, Fun::SetConfig, [b + 32, 0], more);
                }
            }
            Fun::GetConfig if a == 0 => {
                self.later(cpu, fun, [b, 0], more);
            }
            Fun::Connect => {
                let get = *self.known.get("esp_wifi_get_config")?;
                self.call(cpu, get, &[0, self.memory], Then::Settings);
            }
            Fun::ApInfo if !self.record.is_empty() => {
                // Sketches ask for the signal a lot, so this takes the short way.
                more.push(self.info(a));
                cpu.leave(0);
            }
            Fun::ApInfo | Fun::ScanNum => self.later(cpu, fun, [a, 0], more),
            Fun::ScanRecords => {
                more.push(Gdb::poke(a, &[1, 0]));
                self.later(cpu, fun, [a, b], more);
            }
            Fun::Event => self.event(g, a, b, c, more)?,
            Fun::Stop => {
                self.leave();
                if let Some(s) = air().stations.get_mut(&self.id) {
                    s.own = None;
                }
            }
            Fun::NowReceiver => {
                self.receiver = a;
                if let Some(s) = air().stations.get_mut(&self.id) {
                    s.listens = true;
                }
            }
            Fun::NowSender => {
                self.entries.insert(a, Fun::NowSent);
                more.push(format!("Z0,{a:x},2"));
            }
            Fun::NowSend if c <= 1490 => {
                let to = if a == 0 { vec![0xFF; 6] } else { g.read(a, 6)? };
                let data = g.read(b, c as usize)?;
                self.failed = !air().send(self.id, to.try_into().ok()?, &data);
            }
            Fun::NowSent if self.failed => cpu.set_arg(1, 1),
            Fun::Idle => self.idle(cpu, more)?,
            _ => {}
        }
        Some(())
    }

    /// The driver tells the firmware that something happened.
    fn event(&mut self, g: &mut Gdb, base: u32, event: u32, data: u32, more: &mut Vec<String>) -> Option<()> {
        const JOINED: u32 = 4;
        const LEFT: u32 = 5;
        const AP_ON: u32 = 12;
        const AP_OFF: u32 = 13;
        if ![JOINED, LEFT, AP_ON, AP_OFF].contains(&event) || text(&g.read(base, 16)?) != "WIFI_EVENT" {
            return Some(());
        }
        match event {
            JOINED => {
                let Some(h) = self.towards.clone() else { return Some(()) };
                let mut d = padded(&h.ssid, 32);
                d.push(h.ssid.len() as u8);
                d.extend(h.bssid);
                d.push(h.channel);
                more.push(Gdb::poke(data, &d));
                if let Some(s) = air().stations.get_mut(&self.id) {
                    s.joined = Some(h);
                }
            }
            LEFT => {
                // It was made to leave, but as the sketch sees it the access point fell silent.
                const SILENT: u8 = 200;
                if self.cutting {
                    more.push(Gdb::poke(data + 39, &[SILENT]));
                }
                let name = self.want.clone().unwrap_or_default().0;
                let mut d = padded(&name, 32);
                d.push(name.len() as u8);
                more.push(Gdb::poke(data, &d));
                self.leave();
            }
            _ => {
                let own = self.own.clone().filter(|_| event == AP_ON);
                if let Some(s) = air().stations.get_mut(&self.id) {
                    s.own = own;
                }
            }
        }
        Some(())
    }

    /// The driver's settings are in our memory, and it is about to connect.
    fn settings(&mut self, g: &mut Gdb, cpu: &mut Cpu, more: &mut Vec<String>) -> Option<()> {
        let s = g.read(self.memory, 112)?;
        let (name, password) = self.want.get_or_insert_with(|| (text(&s[..32]), text(&s[32..96]))).clone();
        let h = air().pick(self.id, &name);
        let right = h.as_ref().is_some_and(|h| h.password.is_empty() || h.password == password);
        let mut new = padded(if h.is_some() { &self.name } else { NOBODY }, 32);
        new.extend(padded(if right { &self.password } else { "not the password" }, 64));
        more.push(Gdb::poke(self.memory, &new));
        // No certain access point, no certain channel.
        more.extend([Gdb::poke(self.memory + 100, &[0]), Gdb::poke(self.memory + 107, &[0])]);
        self.towards = h;
        let set = *self.known.get("esp_wifi_set_config")?;
        self.call(cpu, set, &[0, self.memory], Then::Nothing);
        Some(())
    }

    /// An access point's entry in a list, made from one the driver wrote.
    fn entry(&self, h: &Heard, like: &[u8]) -> Vec<u8> {
        let mut r = like.to_vec();
        r[..6].copy_from_slice(&h.bssid);
        r[6..39].copy_from_slice(&padded(&h.ssid, 33));
        r[39] = h.channel;
        r[44] = h.rssi.clamp(-127, 0) as i8 as u8;
        if h.password.is_empty() {
            r[48] = 0;
        }
        r
    }

    /// Writes down the access point the chip is on.
    fn info(&self, at: u32) -> String {
        let on = air().stations.get(&self.id).and_then(|s| s.joined.clone()).or_else(|| self.towards.clone());
        let mut h = on.unwrap_or_default();
        h.rssi = air().signal(self.id).unwrap_or(LOST - 2);
        Gdb::poke(at, &self.entry(&h, &self.record))
    }

    /// A function has returned.
    fn behind(&mut self, g: &mut Gdb, fun: Fun, to: [u32; 2], result: u32, more: &mut Vec<String>) -> Option<()> {
        /// Size of the driver's record of an access point.
        const RECORD: usize = 92;
        let near = || -> Vec<Heard> {
            let mut l: Vec<_> = air().heard(self.id).into_iter().filter(|h| h.rssi >= LOST).collect();
            l.sort_by_key(|h| -h.rssi);
            l.truncate(20);
            l
        };
        match fun {
            Fun::SetConfig => {
                let own = self.own.as_ref().map_or(String::new(), |o| o.password.clone());
                more.push(Gdb::poke(to[0], &padded(&own, 64)));
            }
            Fun::GetConfig => {
                if let Some((name, password)) = &self.want {
                    let mut b = padded(name, 32);
                    b.extend(padded(password, 64));
                    more.push(Gdb::poke(to[0], &b));
                }
            }
            Fun::ApInfo if result == 0 => {
                self.record = g.read(to[0], RECORD)?;
                more.push(self.info(to[0]));
            }
            Fun::ScanNum => more.push(Gdb::poke(to[0], &(near().len() as u16).to_le_bytes())),
            Fun::ScanRecords => {
                let (like, near) = (g.read(to[1], RECORD)?, near());
                let all: Vec<u8> = near.iter().flat_map(|h| self.entry(h, &like)).collect();
                more.push(Gdb::poke(to[1], &all));
                more.push(Gdb::poke(to[0], &(near.len() as u16).to_le_bytes()));
            }
            _ => {}
        }
        Some(())
    }

    /// The sketch does nothing in particular: time to break off or to hand over a message.
    fn idle(&mut self, cpu: &mut Cpu, more: &mut Vec<String>) -> Option<()> {
        if self.cut {
            let leave = *self.known.get("esp_wifi_disconnect")?;
            (self.cut, self.cutting, self.silent_since) = (false, true, None);
            self.call(cpu, leave, &[], Then::Nothing);
            return Some(());
        }
        let next = air().stations.get_mut(&self.id).and_then(|s| s.inbox.pop_front());
        if let (Some(Packet { from, to, rssi, data }), true) = (next, self.receiver != 0) {
            // Three pointers, two addresses, how it was received, and the message.
            let m = self.memory;
            let mut b: Vec<u8> = [m + 16, m + 24, m + 32].iter().flat_map(|p| p.to_le_bytes()).collect();
            b.resize(16, 0);
            b.extend(from.iter().chain(&[0, 0]).chain(&to).chain(&[0, 0]));
            b.push(rssi as i8 as u8);
            b.resize(128, 0);
            let n = data.len().min(1500);
            b.extend(&data[..n]);
            more.push(Gdb::poke(m, &b));
            self.call(cpu, self.receiver, &[m, m + 128, n as u32], Then::Nothing);
            return Some(());
        }
        // Nothing left: these places are passed too often to stop at them all the time.
        let at: Vec<u32> = self.entries.iter().filter(|(_, f)| **f == Fun::Idle).map(|(a, _)| *a).collect();
        more.extend(at.iter().map(|a| format!("z0,{a:x},2")));
        self.entries.retain(|_, f| *f != Fun::Idle);
        self.idling = false;
        Some(())
    }
}

/// The network a chip without known functions is on: it can only be the home network.
pub fn assume_home(id: u32) {
    let mut a = air();
    let home = a.home.ssid.clone();
    let on = a.heard(id).into_iter().filter(|h| h.ssid == home).max_by_key(|h| h.rssi);
    if let Some(s) = a.stations.get_mut(&id) {
        s.joined = on;
    }
}
