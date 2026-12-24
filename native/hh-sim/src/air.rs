//! The radio waves between everything in the game: which networks a chip hears and how well, which
//! one it is on, and what gets through. The game says how strong signals are, from distances and
//! walls; the emulators' connections are carried here, and stall and break as signals get weak.

use std::collections::{BTreeMap, VecDeque};
use std::io::{Error, Read, Result, Write};
use std::net::{Shutdown, TcpListener, TcpStream, UdpSocket};
use std::sync::{Mutex, MutexGuard, OnceLock};
use std::time::{Duration, Instant};

/// Weaker than this nobody can join, and what is weaker still is lost altogether (dBm).
pub const JOIN: i32 = -88;
pub const LOST: i32 = -93;
/// The network behind a chip's own access point has the chip's number and this.
pub const OWN: u32 = 1 << 24;

/// An access point as something hears it.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Heard {
    pub ssid: String,
    /// Empty when the network is open.
    pub password: String,
    pub bssid: [u8; 6],
    pub channel: u8,
    /// Signal strength in dBm.
    pub rssi: i32,
    /// Which local network it leads to. Those on the same one reach each other.
    pub lan: u32,
}

/// A message sent straight from chip to chip.
#[derive(Clone, Debug)]
pub struct Packet {
    pub from: [u8; 6],
    pub to: [u8; 6],
    pub rssi: i32,
    pub data: Vec<u8>,
}

/// Something with a radio: a chip or a laptop.
#[derive(Default, Debug)]
pub struct Station {
    /// Its address is 10.77.NET.2.
    pub net: u8,
    pub mac: [u8; 6],
    /// Networks in reach. None until the game has said: then the home network is near.
    pub heard: Option<Vec<Heard>>,
    /// Other stations in reach, and how strong they are.
    pub peers: Option<BTreeMap<u32, i32>>,
    /// The access point it is on.
    pub joined: Option<Heard>,
    /// The network a chip makes itself.
    pub own: Option<Heard>,
    /// Ports its servers can be reached at on this computer: UDP or not, its own number, ours.
    pub ports: Vec<(bool, u16, u16)>,
    pub inbox: VecDeque<Packet>,
    /// It listens for messages from chips.
    pub listens: bool,
}

#[derive(Default)]
pub struct Air {
    pub stations: BTreeMap<u32, Station>,
    /// The network that is there when the game hasn't said anything.
    pub home: Heard,
    /// Servers of the game's own: network, address, port, and where it is on this computer.
    pub servers: Vec<(u32, [u8; 4], u16, u16)>,
    /// Names that the router knows.
    pub names: BTreeMap<String, [u8; 4]>,
    expected: BTreeMap<u16, (u32, u32, u16)>,
    flows: BTreeMap<(u32, [u8; 4], u16, u16), Flow>,
}

/// Datagrams that a chip sends to one address: the port it sends them to on this computer, and the
/// one they come from at the other end.
struct Flow {
    near: u16,
    far: u16,
    used: Instant,
}

/// Where a connection leads.
#[derive(Debug, PartialEq)]
pub enum Way {
    /// To a station (0 for a server of the game), at this port on this computer.
    To(u32, u16),
    /// It is there, but nothing listens.
    Refused,
    /// Nobody has that address, or it is out of reach.
    Silent,
}

pub fn air() -> MutexGuard<'static, Air> {
    static AIR: OnceLock<Mutex<Air>> = OnceLock::new();
    AIR.get_or_init(Default::default).lock().unwrap_or_else(|e| e.into_inner())
}

impl Air {
    pub fn heard(&self, id: u32) -> Vec<Heard> {
        let home = || vec![Heard { rssi: -50, lan: 1, ..self.home.clone() }];
        self.stations.get(&id).and_then(|s| s.heard.clone()).unwrap_or_else(home)
    }

    /// The access point a station gets when it asks for a network by name: the strongest.
    pub fn pick(&self, id: u32, ssid: &str) -> Option<Heard> {
        self.heard(id).into_iter().filter(|h| h.ssid == ssid && h.rssi >= JOIN).max_by_key(|h| h.rssi)
    }

    /// How strong the access point a station is on is right now.
    pub fn signal(&self, id: u32) -> Option<i32> {
        let on = self.stations.get(&id)?.joined.as_ref()?;
        self.heard(id).iter().find(|h| h.bssid == on.bssid && h.lan == on.lan).map(|h| h.rssi)
    }

    /// The weakest signal on the way between two stations, if there is a way.
    pub fn link(&self, a: u32, b: u32) -> Option<i32> {
        let lan = |id| self.stations.get(&id).and_then(|s| s.joined.as_ref()).map(|j| j.lan);
        // One can be the other's access point.
        if lan(a) == Some(OWN + b) {
            return self.signal(a);
        }
        if lan(b) == Some(OWN + a) {
            return self.signal(b);
        }
        if b == 0 {
            return self.signal(a);
        }
        if lan(a).is_none() || lan(a) != lan(b) {
            return None;
        }
        Some(self.signal(a)?.min(self.signal(b)?))
    }

    fn route(&self, from: u32, ip: [u8; 4], port: u16, udp: bool) -> Way {
        let on = self.stations.get(&from).and_then(|s| s.joined.as_ref()).map(|j| j.lan);
        let Some(on) = on else { return Way::Silent };
        if let Some(s) = self.servers.iter().find(|s| s.0 == on && s.1 == ip) {
            let port = self.servers.iter().find(|s| s.0 == on && s.1 == ip && s.2 == port).map(|s| s.3);
            let _ = s;
            return port.map_or(Way::Refused, |p| Way::To(0, p));
        }
        let to = if on > OWN {
            // On a chip's own network there is only the chip.
            (ip == [192, 168, 4, 1]).then_some(on - OWN)
        } else {
            self.stations.iter().find(|(_, s)| ip == [10, 77, s.net, 2]).map(|(&id, _)| id)
        };
        let Some(to) = to.filter(|&to| self.link(from, to).is_some_and(|l| l >= LOST)) else { return Way::Silent };
        let port = self.stations[&to].ports.iter().find(|p| p.0 == udp && p.1 == port);
        port.map_or(Way::Refused, |p| Way::To(to, p.2))
    }

    /// Hands a message to every chip in reach that listens. Says whether the one it was for got it.
    pub fn send(&mut self, from: u32, to: [u8; 6], data: &[u8]) -> bool {
        let Some(me) = self.stations.get(&from) else { return false };
        let (mac, peers) = (me.mac, me.peers.clone());
        let all = to == [0xFF; 6];
        let mut got = all;
        for (id, s) in self.stations.iter_mut().filter(|(id, _)| **id != from) {
            let rssi = peers.as_ref().map_or(-50, |p| p.get(id).copied().unwrap_or(-127));
            if s.listens && rssi >= LOST && (all || s.mac == to) && s.inbox.len() < 32 {
                s.inbox.push_back(Packet { from: mac, to, rssi, data: data.to_vec() });
                got = true;
            }
        }
        got
    }
}

pub fn route(from: u32, ip: [u8; 4], port: u16, udp: bool) -> Way {
    air().route(from, ip, port, udp)
}

/// Whether a piece of a transfer gets through in a moment, by the signal. A strong one always does.
fn through(signal: Option<i32>) -> bool {
    static SEED: Mutex<u32> = Mutex::new(0x2F6E_2B1);
    let Some(s) = signal else { return false };
    let mut seed = SEED.lock().unwrap();
    *seed ^= *seed << 13;
    *seed ^= *seed >> 17;
    *seed ^= *seed << 5;
    ((s - LOST) as f64 / 8.0) > *seed as f64 / u32::MAX as f64
}

/// Notes that the next connection from `own_port` is one chip's to another. Gives the port to use.
pub fn expect(own_port: u16, from: u32, to: u32, host: u16) -> Result<u16> {
    static HUB: OnceLock<Option<u16>> = OnceLock::new();
    let hub = HUB.get_or_init(|| {
        let hub = TcpListener::bind("127.0.0.1:0").ok()?;
        let port = hub.local_addr().ok()?.port();
        std::thread::spawn(move || {
            for c in hub.incoming().flatten() {
                let whose = c.peer_addr().ok().and_then(|p| air().expected.remove(&p.port()));
                if let Some((from, to, host)) = whose {
                    std::thread::spawn(move || relay(from, to, c, host));
                }
            }
        });
        Some(port)
    });
    air().expected.insert(own_port, (from, to, host));
    hub.ok_or_else(|| Error::other("no port for the game's network"))
}

/// Opens a way for a laptop to a station's port. The next connection to the port it gives goes there.
pub fn forward(from: u32, ip: [u8; 4], port: u16) -> Result<Option<u16>> {
    let Way::To(to, host) = route(from, ip, port, false) else { return Ok(None) };
    let l = TcpListener::bind("127.0.0.1:0")?;
    let own = l.local_addr()?.port();
    l.set_nonblocking(true)?;
    std::thread::spawn(move || {
        let end = Instant::now() + Duration::from_secs(10);
        while Instant::now() < end {
            if let Ok((c, _)) = l.accept() {
                return relay(from, to, c, host);
            }
            std::thread::sleep(Duration::from_millis(2));
        }
    });
    Ok(Some(own))
}

/// Carries a connection for as long as the signal lasts. Without one it waits, and after a while
/// both ends are cut off.
fn relay(from: u32, to: u32, a: TcpStream, host: u16) {
    const PATIENCE: Duration = Duration::from_secs(12);
    let Ok(b) = TcpStream::connect(("127.0.0.1", host)) else { return };
    let ends = [(&a, &b), (&b, &a)];
    for s in [&a, &b] {
        let _ = (s.set_nodelay(true), s.set_nonblocking(true));
    }
    let mut open = [true; 2];
    let mut waiting: [Vec<u8>; 2] = Default::default();
    let mut good = Instant::now();
    let mut buf = [0; 16384];
    while open[0] || open[1] || waiting.iter().any(|w| !w.is_empty()) {
        if !through(air().link(from, to)) {
            if good.elapsed() > PATIENCE {
                return;
            }
            std::thread::sleep(Duration::from_millis(30));
            continue;
        }
        good = Instant::now();
        let mut moved = false;
        for (i, (mut src, mut dst)) in ends.into_iter().enumerate() {
            if waiting[i].is_empty() && open[i] {
                match src.read(&mut buf) {
                    Ok(0) => open[i] = false,
                    Ok(n) => waiting[i].extend_from_slice(&buf[..n]),
                    Err(e) if e.kind() == std::io::ErrorKind::WouldBlock => {}
                    Err(_) => return,
                }
                if !open[i] {
                    let _ = dst.shutdown(Shutdown::Write);
                }
            }
            if !waiting[i].is_empty() {
                match dst.write(&waiting[i]) {
                    Ok(n) => {
                        waiting[i].drain(..n);
                        moved = true;
                    }
                    Err(e) if e.kind() == std::io::ErrorKind::WouldBlock => {}
                    Err(_) => return,
                }
            }
        }
        if !moved {
            std::thread::sleep(Duration::from_millis(2));
        }
    }
}

/// Gives the port on this computer that takes a chip's datagrams for an address. What nobody
/// receives is lost, as on a real network, so there always is one.
pub fn datagrams(from: u32, ip: [u8; 4], port: u16, own_port: u16) -> Result<u16> {
    let key = (from, ip, port, own_port);
    let mut air = air();
    air.flows.retain(|_, f| f.used.elapsed() < Duration::from_secs(60));
    if ip == [127, 0, 0, 1] && air.flows.values().any(|f| f.far == port) {
        return Ok(port); // an answer
    }
    if let Some(f) = air.flows.get_mut(&key) {
        f.used = Instant::now();
        return Ok(f.near);
    }
    let (near, far) = (UdpSocket::bind("127.0.0.1:0")?, UdpSocket::bind("127.0.0.1:0")?);
    let at = near.local_addr()?.port();
    air.flows.insert(key, Flow { near: at, far: far.local_addr()?.port(), used: Instant::now() });
    drop(air);
    std::thread::spawn(move || {
        let _ = near.set_read_timeout(Some(Duration::from_millis(20)));
        let _ = far.set_read_timeout(Some(Duration::from_millis(1)));
        let mut last = Instant::now();
        let mut whom = None;
        let mut b = [0; 2048];
        // Longer than the entry above stays, so that no port is given out that nobody serves.
        while last.elapsed() < Duration::from_secs(70) {
            if let Ok((n, who)) = near.recv_from(&mut b) {
                last = Instant::now();
                whom = Some(who);
                if port == 53 {
                    if let Some(reply) = answer_name(&b[..n]) {
                        let _ = near.send_to(&reply, who);
                    }
                } else if let Way::To(to, host) = route(from, ip, port, true)
                    && through(self::air().link(from, to))
                {
                    let _ = far.send_to(&b[..n], ("127.0.0.1", host));
                }
            }
            while let (Ok((n, _)), Some(who)) = (far.recv_from(&mut b), whom) {
                let _ = near.send_to(&b[..n], who);
            }
        }
    });
    Ok(at)
}

/// The router's name server: knows the game's own names and nothing else.
fn answer_name(q: &[u8]) -> Option<Vec<u8>> {
    let (mut name, mut i) = (Vec::new(), 12);
    while let Some(&n @ 1..=63) = q.get(i) {
        name.push(String::from_utf8_lossy(q.get(i + 1..i + 1 + n as usize)?).to_lowercase());
        i += 1 + n as usize;
    }
    let end = i + 5;
    let kind = q.get(i + 1..end)?;
    let found = air().names.get(&name.join(".")).copied().filter(|_| kind[1] == 1);
    let mut r = q[..2].to_vec();
    r.extend([0x81, if found.is_some() { 0x80 } else { 0x83 }, 0, 1, 0, found.is_some() as u8, 0, 0, 0, 0]);
    r.extend(&q[12..end]);
    if let Some(ip) = found {
        r.extend([0xC0, 12, 0, 1, 0, 1, 0, 0, 0, 60, 0, 4]);
        r.extend(ip);
    }
    Some(r)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn on(net: u8, lan: u32, rssi: i32) -> Station {
        let h = Heard { ssid: "x".into(), bssid: [lan as u8; 6], rssi, lan, ..Default::default() };
        Station { net, joined: Some(h.clone()), heard: Some(vec![h]), ports: vec![(false, 80, 5000)], ..Default::default() }
    }

    #[test]
    fn ways_through_the_network() {
        let mut a = Air::default();
        a.stations.insert(1, on(10, 1, -60));
        a.stations.insert(2, on(11, 1, -80));
        a.stations.insert(3, on(12, 7, -40));
        assert_eq!(a.link(1, 2), Some(-80), "the weaker of the two counts");
        assert_eq!(a.route(1, [10, 77, 11, 2], 80, false), Way::To(2, 5000));
        assert_eq!(a.route(1, [10, 77, 11, 2], 81, false), Way::Refused);
        assert_eq!(a.route(1, [10, 77, 12, 2], 80, false), Way::Silent, "on another network");
        assert_eq!(a.route(1, [8, 8, 8, 8], 80, false), Way::Silent, "there is no internet");
        a.stations.get_mut(&2).unwrap().heard = Some(vec![]);
        assert_eq!(a.route(1, [10, 77, 11, 2], 80, false), Way::Silent, "out of reach");
        // Chip 3 has a network of its own, and 1 joins it.
        let own = Heard { ssid: "rocket".into(), lan: OWN + 3, rssi: -70, ..Default::default() };
        let one = a.stations.get_mut(&1).unwrap();
        (one.joined, one.heard) = (Some(own.clone()), Some(vec![own]));
        assert_eq!(a.route(1, [192, 168, 4, 1], 80, false), Way::To(3, 5000));
        assert_eq!(a.route(1, [10, 77, 12, 2], 80, false), Way::Silent);
    }

    #[test]
    fn messages_from_chip_to_chip() {
        let mut a = Air::default();
        for id in 1..=3 {
            a.stations.insert(id, Station { mac: [id as u8; 6], listens: id != 1, ..Default::default() });
        }
        a.stations.get_mut(&1).unwrap().peers = Some([(2, -70), (3, -100)].into());
        assert!(a.send(1, [0xFF; 6], b"all"));
        assert_eq!((a.stations[&2].inbox.len(), a.stations[&3].inbox.len()), (1, 0), "3 is too far");
        assert!(a.send(1, [2; 6], b"you"));
        assert!(!a.send(1, [3; 6], b"you"));
    }

    #[test]
    fn names() {
        air().names.insert("server".into(), [10, 77, 1, 9]);
        let q = b"\x12\x34\x01\x00\x00\x01\x00\x00\x00\x00\x00\x00\x06server\x00\x00\x01\x00\x01";
        assert!(answer_name(q).unwrap().ends_with(&[10, 77, 1, 9]));
        let q = b"\x12\x34\x01\x00\x00\x01\x00\x00\x00\x00\x00\x00\x06nobody\x00\x00\x01\x00\x01";
        assert_eq!(answer_name(q).unwrap()[3] & 0xF, 3);
        assert_eq!(answer_name(b"short"), None);
    }
}
