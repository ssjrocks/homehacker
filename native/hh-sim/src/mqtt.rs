//! The small server for the garage: takes messages from boards and hands them on to whoever asked
//! for them, as MQTT 3.1.1 says. It is a real one, so real libraries can talk to it.

use crate::air::air;
use serde::Deserialize;
use std::collections::{BTreeMap, HashSet, VecDeque};
use std::io::{Error, ErrorKind, Read, Result, Write};
use std::net::{Shutdown, TcpListener, TcpStream};
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::mpsc::{SyncSender, sync_channel};
use std::sync::{Arc, Mutex, MutexGuard, OnceLock};
use std::time::{Duration, Instant};

pub const PORT: u16 = 1883;
/// The longest message it takes, in bytes.
const MOST: usize = 256 * 1024;
/// How many numbers of a topic it remembers, for the curve on its page.
const CURVE: usize = 600;
/// And how many topics.
const TOPICS: usize = 500;

/// What was last said about something.
#[derive(Clone, Debug)]
pub struct Topic {
    pub payload: Vec<u8>,
    /// What those get who ask for it later. Not always the newest: some are only for whoever is there.
    pub kept: Option<Vec<u8>>,
    pub count: u64,
    pub at: Instant,
    /// Its numbers so far: when, in seconds since the server started, and how much.
    pub curve: VecDeque<(f64, f64)>,
}

struct Client {
    name: String,
    out: SyncSender<Vec<u8>>,
    line: TcpStream,
    /// What it asked for, and whether it wants to confirm what it gets.
    wants: Vec<(String, u8)>,
    will: Option<Message>,
    next: u16,
}

#[derive(Clone)]
struct Message {
    topic: String,
    payload: Vec<u8>,
    keep: bool,
    qos: u8,
}

struct State {
    clients: BTreeMap<u64, Client>,
    topics: BTreeMap<String, Topic>,
    born: Instant,
    next: u64,
}

pub struct Broker {
    state: Arc<Mutex<State>>,
    /// Where it listens on this computer.
    pub port: u16,
    over: Arc<AtomicBool>,
}

/// Whether a topic is one of those that a filter asks for. + stands for one part, # for all the rest.
pub fn fits(filter: &str, topic: &str) -> bool {
    if topic.starts_with('$') && filter.starts_with(['+', '#']) {
        return false;
    }
    let mut parts = topic.split('/');
    for f in filter.split('/') {
        match (f, parts.next()) {
            ("#", _) => return true,
            ("+", Some(_)) => {}
            (f, Some(p)) if f == p => {}
            _ => return false,
        }
    }
    parts.next().is_none()
}

/// A filter has its + and # alone between slashes, and # only at the end.
fn good_filter(f: &str) -> bool {
    let n = f.split('/').count();
    !f.is_empty() && f.split('/').enumerate().all(|(i, p)| match p {
        "+" => true,
        "#" => i + 1 == n,
        _ => !p.contains(['+', '#']),
    })
}

fn good_topic(t: &str) -> bool {
    !t.is_empty() && !t.contains(['+', '#', '\0'])
}

fn packet(kind: u8, body: &[u8]) -> Vec<u8> {
    let mut out = vec![kind];
    let mut n = body.len();
    loop {
        out.push((n % 128) as u8 | if n > 127 { 0x80 } else { 0 });
        n /= 128;
        if n == 0 {
            break;
        }
    }
    out.extend(body);
    out
}

fn publish(m: &Message, id: u16, qos: u8, old: bool) -> Vec<u8> {
    let mut b = (m.topic.len() as u16).to_be_bytes().to_vec();
    b.extend(m.topic.as_bytes());
    if qos > 0 {
        b.extend(id.to_be_bytes());
    }
    b.extend(&m.payload);
    packet(0x30 | qos << 1 | old as u8, &b)
}

impl Client {
    /// Hands something over. One that takes nothing any more is cut off, so that nobody waits for it.
    fn give(&mut self, m: &Message, qos: u8, old: bool) {
        self.next = self.next.checked_add(1).unwrap_or(1);
        self.send(publish(m, self.next, qos, old));
    }

    fn send(&self, data: Vec<u8>) {
        if self.out.try_send(data).is_err() {
            let _ = self.line.shutdown(Shutdown::Both);
        }
    }
}

impl State {
    fn hand_on(&mut self, m: Message) {
        if m.keep && m.payload.is_empty() {
            self.topics.remove(&m.topic); // that is how one is taken away
        } else if self.topics.contains_key(&m.topic) || self.topics.len() < TOPICS {
            let t = self.topics.entry(m.topic.clone()).or_insert_with(|| Topic {
                payload: Vec::new(),
                kept: None,
                count: 0,
                at: Instant::now(),
                curve: VecDeque::new(),
            });
            t.payload.clone_from(&m.payload);
            if m.keep {
                t.kept = Some(m.payload.clone());
            }
            t.count += 1;
            t.at = Instant::now();
            let number = std::str::from_utf8(&m.payload).ok().and_then(|s| s.trim().parse::<f64>().ok());
            if let Some(v) = number.filter(|v| v.is_finite()) {
                if t.curve.len() >= CURVE {
                    t.curve.pop_front();
                }
                t.curve.push_back((self.born.elapsed().as_secs_f64(), v));
            }
        }
        for c in self.clients.values_mut() {
            // Once, however many of its filters fit.
            if let Some(q) = c.wants.iter().filter(|w| fits(&w.0, &m.topic)).map(|w| w.1).max() {
                c.give(&m, q.min(m.qos), false);
            }
        }
    }
}

/// The parts of a packet, one after another.
struct Parts<'a>(&'a [u8]);

impl<'a> Parts<'a> {
    fn take(&mut self, n: usize) -> Result<&'a [u8]> {
        let (a, b) = self.0.split_at_checked(n).ok_or(ErrorKind::InvalidData)?;
        self.0 = b;
        Ok(a)
    }

    fn number(&mut self) -> Result<u16> {
        Ok(u16::from_be_bytes(self.take(2)?.try_into().unwrap()))
    }

    fn bytes(&mut self) -> Result<&'a [u8]> {
        let n = self.number()?;
        self.take(n as usize)
    }

    fn text(&mut self) -> Result<String> {
        String::from_utf8(self.bytes()?.to_vec()).map_err(|_| ErrorKind::InvalidData.into())
    }
}

fn read_packet(s: &mut TcpStream) -> Result<(u8, Vec<u8>)> {
    let mut b = [0];
    s.read_exact(&mut b)?;
    let kind = b[0];
    let mut n = 0;
    for i in 0.. {
        s.read_exact(&mut b)?;
        n |= (b[0] as usize & 0x7F) << (7 * i);
        if b[0] < 0x80 {
            break;
        }
        if i == 3 {
            return Err(ErrorKind::InvalidData.into());
        }
    }
    if n > MOST {
        return Err(Error::new(ErrorKind::InvalidData, "too long"));
    }
    let mut body = vec![0; n];
    s.read_exact(&mut body)?;
    Ok((kind, body))
}

impl Broker {
    pub fn new(kept: BTreeMap<String, String>) -> Result<Self> {
        let l = TcpListener::bind("127.0.0.1:0")?;
        let port = l.local_addr()?.port();
        let mut state = State { clients: BTreeMap::new(), topics: BTreeMap::new(), born: Instant::now(), next: 0 };
        for (topic, text) in kept {
            state.hand_on(Message { topic, payload: text.into_bytes(), keep: true, qos: 0 });
        }
        let state = Arc::new(Mutex::new(state));
        let over = Arc::new(AtomicBool::new(false));
        let (st, ov) = (state.clone(), over.clone());
        std::thread::spawn(move || {
            for c in l.incoming().flatten() {
                if ov.load(Ordering::Relaxed) {
                    return;
                }
                let st = st.clone();
                std::thread::spawn(move || serve(c, &st));
            }
        });
        Ok(Self { state, port, over })
    }

    fn state(&self) -> MutexGuard<'_, State> {
        self.state.lock().unwrap_or_else(|e| e.into_inner())
    }

    /// Sends something as if a client had.
    pub fn publish(&self, topic: &str, payload: &[u8], keep: bool) -> bool {
        let good = good_topic(topic);
        if good {
            self.state().hand_on(Message { topic: topic.into(), payload: payload.into(), keep, qos: 1 });
        }
        good
    }

    pub fn topics(&self) -> BTreeMap<String, Topic> {
        self.state().topics.clone()
    }

    /// The names of those who are connected.
    pub fn clients(&self) -> Vec<String> {
        self.state().clients.values().map(|c| c.name.clone()).collect()
    }

    /// Takes a topic off the page, and out of what is kept.
    pub fn forget(&self, topic: &str) {
        self.state().topics.remove(topic);
    }
}

impl Drop for Broker {
    fn drop(&mut self) {
        self.over.store(true, Ordering::Relaxed);
        let _ = TcpStream::connect(("127.0.0.1", self.port)); // wakes the one that waits for clients
        for c in std::mem::take(&mut self.state().clients).into_values() {
            let _ = c.line.shutdown(Shutdown::Both);
        }
    }
}

/// Talks to one client until it goes.
fn serve(line: TcpStream, state: &Mutex<State>) {
    let lock = || state.lock().unwrap_or_else(|e| e.into_inner());
    let Ok(id) = greet(&line, state) else { return };
    let polite = listen(&line, id, state).is_ok();
    let _ = line.shutdown(Shutdown::Both);
    let mut s = lock();
    if let Some(will) = s.clients.remove(&id).and_then(|c| c.will).filter(|_| !polite) {
        s.hand_on(will);
    }
}

/// The first packet says who it is, and what to tell the others should it be lost.
fn greet(line: &TcpStream, state: &Mutex<State>) -> Result<u64> {
    let bad = || Error::from(ErrorKind::InvalidData);
    let mut s = line.try_clone()?;
    s.set_nodelay(true)?;
    s.set_read_timeout(Some(Duration::from_secs(10)))?;
    let (kind, body) = read_packet(&mut s)?;
    if kind != 0x10 {
        return Err(bad());
    }
    let mut p = Parts(&body);
    let (protocol, level) = (p.text()?, p.take(1)?[0]);
    if !matches!((protocol.as_str(), level), ("MQTT", 4) | ("MQIsdp", 3)) {
        s.write_all(&packet(0x20, &[0, 1]))?; // it doesn't know that version
        return Err(bad());
    }
    let flags = p.take(1)?[0];
    let alive = p.number()?;
    let mut name = p.text()?;
    let will = if flags & 4 > 0 {
        let topic = p.text()?;
        let payload = p.bytes()?.to_vec();
        Some(Message { topic, payload, keep: flags & 0x20 > 0, qos: (flags >> 3 & 3).min(1) })
    } else {
        None
    };
    if will.as_ref().is_some_and(|w| !good_topic(&w.topic)) {
        return Err(bad());
    }
    // Whoever says nothing for one and a half times as long as agreed is gone.
    s.set_read_timeout((alive > 0).then(|| Duration::from_millis(alive as u64 * 1500)))?;
    let (out, todo) = sync_channel::<Vec<u8>>(2 * TOPICS);
    let mut writer = line.try_clone()?;
    std::thread::spawn(move || {
        for data in todo {
            if writer.write_all(&data).is_err() {
                let _ = writer.shutdown(Shutdown::Both);
                return;
            }
        }
    });
    let _ = out.try_send(packet(0x20, &[0, 0]));
    let mut st = state.lock().unwrap_or_else(|e| e.into_inner());
    st.next += 1;
    let id = st.next;
    if name.is_empty() {
        name = format!("client {id}");
    }
    // Two of the same name can't be: the newer one is the same board after a restart.
    let old: Vec<_> = st.clients.iter().filter(|c| c.1.name == name).map(|c| *c.0).collect();
    for o in old {
        let c = st.clients.remove(&o).unwrap();
        let _ = c.line.shutdown(Shutdown::Both);
        if let Some(w) = c.will {
            st.hand_on(w);
        }
    }
    st.clients.insert(id, Client { name, out, line: line.try_clone()?, wants: Vec::new(), will, next: 0 });
    Ok(id)
}

/// Ends well when the client says goodbye, and with an error when it is lost.
fn listen(line: &TcpStream, id: u64, state: &Mutex<State>) -> Result<()> {
    let bad = || Error::from(ErrorKind::InvalidData);
    let mut s = line.try_clone()?;
    let mut twice = HashSet::new(); // numbers of messages that come in two steps
    loop {
        let (kind, body) = read_packet(&mut s)?;
        let mut p = Parts(&body);
        let mut st = state.lock().unwrap_or_else(|e| e.into_inner());
        let reply = |st: &State, data| {
            if let Some(c) = st.clients.get(&id) {
                c.send(data);
            }
        };
        match kind >> 4 {
            3 => {
                let qos = kind >> 1 & 3;
                let topic = p.text()?;
                let number = if qos > 0 { p.take(2)?.to_vec() } else { Vec::new() };
                if qos == 3 || !good_topic(&topic) {
                    return Err(bad());
                }
                if qos < 2 || twice.insert(number.clone()) {
                    st.hand_on(Message { topic, payload: p.0.to_vec(), keep: kind & 1 > 0, qos: qos.min(1) });
                }
                match qos {
                    1 => reply(&st, packet(0x40, &number)),
                    2 => reply(&st, packet(0x50, &number)),
                    _ => {}
                }
            }
            6 => {
                let number = p.take(2)?.to_vec();
                twice.remove(&number);
                reply(&st, packet(0x70, &number));
            }
            8 => {
                let mut answer = p.take(2)?.to_vec();
                let mut asked = Vec::new();
                while !p.0.is_empty() {
                    let (filter, qos) = (p.text()?, p.take(1)?[0].min(1));
                    answer.push(if good_filter(&filter) { qos } else { 0x80 });
                    if good_filter(&filter) {
                        asked.push((filter, qos));
                    }
                }
                reply(&st, packet(0x90, &answer));
                let st = &mut *st;
                let Some(c) = st.clients.get_mut(&id) else { return Err(bad()) };
                for (filter, qos) in asked {
                    c.wants.retain(|w| w.0 != filter);
                    for (topic, t) in st.topics.iter().filter(|(n, _)| fits(&filter, n)) {
                        if let Some(payload) = t.kept.clone() {
                            c.give(&Message { topic: topic.clone(), payload, keep: true, qos }, qos, true);
                        }
                    }
                    c.wants.push((filter, qos));
                }
            }
            10 => {
                let number = p.take(2)?.to_vec();
                let Some(c) = st.clients.get_mut(&id) else { return Err(bad()) };
                while !p.0.is_empty() {
                    let filter = p.text()?;
                    c.wants.retain(|w| w.0 != filter);
                }
                reply(&st, packet(0xB0, &number));
            }
            12 => reply(&st, packet(0xD0, &[])),
            14 => return Ok(()),
            4 | 5 | 7 => {} // it got something. The connection itself sees to that already
            _ => return Err(bad()),
        }
    }
}

// ---- the servers that stand in the game

/// What the game says about one of them.
#[derive(Deserialize)]
struct Told {
    id: u32,
    /// The network it is on, 0 for none.
    lan: u32,
    ip: [u8; 4],
    name: String,
    /// What it still knew when the game was saved.
    #[serde(default)]
    kept: BTreeMap<String, String>,
}

/// All of them that are switched on, by their number.
pub fn brokers() -> MutexGuard<'static, BTreeMap<u32, Broker>> {
    static ALL: OnceLock<Mutex<BTreeMap<u32, Broker>>> = OnceLock::new();
    ALL.get_or_init(Default::default).lock().unwrap_or_else(|e| e.into_inner())
}

/// Starts and stops servers, so that those run that the game speaks of, and tells the network
/// where they are.
pub fn tell(json: &str) -> std::result::Result<(), String> {
    let told: Vec<Told> = serde_json::from_str(json).map_err(|e| e.to_string())?;
    let mut all = brokers();
    let (gone, stay): (BTreeMap<_, _>, _) = std::mem::take(&mut *all).into_iter().partition(|(id, _)| !told.iter().any(|t| t.id == *id));
    *all = stay;
    let mut ways = Vec::new();
    let mut names = BTreeMap::new();
    for t in told {
        if !all.contains_key(&t.id) {
            all.insert(t.id, Broker::new(t.kept).map_err(|e| e.to_string())?);
        }
        if t.lan > 0 {
            ways.push((t.lan, t.ip, PORT, all[&t.id].port));
        }
        if t.lan > 0 {
            names.insert(t.name, t.ip);
        }
    }
    drop(all);
    drop(gone);
    let mut a = air();
    (a.servers, a.names) = (ways, names);
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    /// A client that says exactly what the standard says it should.
    struct Raw(TcpStream);

    impl Raw {
        fn new(b: &Broker, name: &str, will: Option<(&str, &str)>, alive: u16) -> Self {
            let mut s = Self(TcpStream::connect(("127.0.0.1", b.port)).unwrap());
            s.0.set_read_timeout(Some(Duration::from_millis(400))).unwrap();
            let mut body = b"\x00\x04MQTT\x04".to_vec();
            body.push(2 | if will.is_some() { 4 | 0x20 } else { 0 });
            body.extend(alive.to_be_bytes());
            for t in [name].into_iter().chain(will.into_iter().flat_map(|w| [w.0, w.1])) {
                body.extend((t.len() as u16).to_be_bytes());
                body.extend(t.as_bytes());
            }
            s.say(0x10, &body);
            assert_eq!(s.hear(), Some((0x20, vec![0, 0])));
            s
        }

        fn say(&mut self, kind: u8, body: &[u8]) {
            self.0.write_all(&packet(kind, body)).unwrap();
        }

        fn hear(&mut self) -> Option<(u8, Vec<u8>)> {
            read_packet(&mut self.0).ok()
        }

        fn ask(&mut self, filter: &str, qos: u8) {
            let mut b = vec![0, 9, 0, filter.len() as u8];
            b.extend(filter.as_bytes());
            b.push(qos);
            self.say(0x82, &b);
            assert_eq!(self.hear(), Some((0x90, vec![0, 9, qos.min(1)])));
        }

        fn tell(&mut self, topic: &str, text: &str, keep: bool) {
            let m = Message { topic: topic.into(), payload: text.into(), keep, qos: 0 };
            self.0.write_all(&publish(&m, 0, 0, keep)).unwrap();
        }

        /// The next message as "topic=text", with a ! when it is an old one.
        fn news(&mut self) -> String {
            let Some((kind, b)) = self.hear() else { return String::new() };
            assert_eq!(kind >> 4, 3);
            let n = u16::from_be_bytes([b[0], b[1]]) as usize;
            let rest = &b[2 + n + if kind & 6 > 0 { 2 } else { 0 }..];
            let old = if kind & 1 > 0 { "!" } else { "" };
            format!("{}={}{old}", String::from_utf8_lossy(&b[2..2 + n]), String::from_utf8_lossy(rest))
        }
    }

    fn new() -> Broker {
        Broker::new(BTreeMap::new()).unwrap()
    }

    #[test]
    fn filters() {
        for (f, t, yes) in [
            ("a/b", "a/b", true), ("a/b", "a/b/c", false), ("a/b/c", "a/b", false), ("a/+/c", "a/b/c", true),
            ("a/+", "a", false), ("+/+", "/a", true), ("#", "a/b", true), ("a/#", "a", true), ("a/#", "a/b/c", true),
            ("a/#", "ab", false), ("+", "a/b", false), ("#", "$SYS/x", false), ("$SYS/#", "$SYS/x", true),
        ] {
            assert_eq!(fits(f, t), yes, "{f} for {t}");
        }
        assert!(good_filter("a/+/#") && !good_filter("a/#/b") && !good_filter("a+/b") && !good_filter(""));
    }

    #[test]
    fn hands_on_and_keeps() {
        let b = new();
        let mut post = Raw::new(&b, "post", None, 60);
        let mut desk = Raw::new(&b, "desk", None, 60);
        desk.ask("garage/+", 1);
        post.tell("garage/warmth", "21.5", true);
        post.tell("yard/warmth", "3", true);
        post.tell("garage/door", "open", false);
        assert_eq!((desk.news(), desk.news(), desk.news()), ("garage/warmth=21.5".into(), "garage/door=open".into(), String::new()));
        // One that comes later gets what was kept, marked as old.
        let mut late = Raw::new(&b, "late", None, 60);
        late.ask("#", 0);
        assert_eq!((late.news(), late.news(), late.news()), ("garage/warmth=21.5!".into(), "yard/warmth=3!".into(), String::new()));
        // Nothing, to be kept, takes it away.
        post.tell("yard/warmth", "", true);
        assert_eq!(late.news(), "yard/warmth=");
        assert!(!b.topics().contains_key("yard/warmth"));
        assert_eq!(b.topics()["garage/warmth"].curve.len(), 1);
        assert_eq!(b.clients().len(), 3);
        assert!(b.publish("garage/lamp", b"on", true) && !b.publish("garage/#", b"", false));
        assert_eq!(desk.news(), "garage/lamp=on");
        // No more of it after it is called off.
        desk.say(0xA2, b"\x00\x05\x00\x08garage/+");
        assert_eq!(desk.hear(), Some((0xB0, vec![0, 5])));
        post.tell("garage/warmth", "22", true);
        assert_eq!(desk.news(), "");
        // One that isn't to be kept doesn't replace the one that is.
        post.tell("garage/lamp", "blinks", false);
        assert_eq!(late.news(), "garage/lamp=on");
        assert_eq!((late.news(), late.news()), ("garage/warmth=22".into(), "garage/lamp=blinks".into()));
        desk.ask("garage/lamp", 0);
        assert_eq!(desk.news(), "garage/lamp=on!");
        assert_eq!(b.topics()["garage/lamp"].payload, b"blinks");
    }

    #[test]
    fn confirms() {
        let b = new();
        let mut c = Raw::new(&b, "c", None, 60);
        c.say(0x32, b"\x00\x01a\x00\x07one");
        assert_eq!(c.hear(), Some((0x40, vec![0, 7])));
        for _ in 0..2 {
            c.say(0x34, b"\x00\x01a\x00\x08two"); // sent again, because the answer got lost
            assert_eq!(c.hear(), Some((0x50, vec![0, 8])));
        }
        c.say(0x62, &[0, 8]);
        assert_eq!(c.hear(), Some((0x70, vec![0, 8])));
        assert_eq!(b.topics()["a"].count, 2, "the second one counts once");
        c.say(0xC0, &[]);
        assert_eq!(c.hear(), Some((0xD0, vec![])));
    }

    #[test]
    fn last_will() {
        let b = new();
        let mut desk = Raw::new(&b, "desk", None, 60);
        desk.ask("#", 0);
        let mut polite = Raw::new(&b, "one", Some(("one/there", "no")), 60);
        polite.say(0xE0, &[]);
        assert_eq!(desk.news(), "", "it said goodbye");
        drop(Raw::new(&b, "two", Some(("two/there", "no")), 60));
        assert_eq!(desk.news(), "two/there=no");
        // One that falls silent, and one that comes back after a restart.
        let silent = Raw::new(&b, "three", Some(("three/there", "no")), 1);
        std::thread::sleep(Duration::from_millis(1400));
        assert_eq!(desk.news(), "three/there=no");
        drop(silent);
        let _before = Raw::new(&b, "four", Some(("four/there", "no")), 60);
        let _after = Raw::new(&b, "four", None, 60);
        assert_eq!(desk.news(), "four/there=no");
        assert_eq!(b.clients(), ["desk", "four"]);
    }

    #[test]
    fn nonsense_and_other_versions() {
        let b = new();
        let mut c = TcpStream::connect(("127.0.0.1", b.port)).unwrap();
        c.set_read_timeout(Some(Duration::from_secs(2))).unwrap();
        c.write_all(b"GET / HTTP/1.1\r\n\r\n").unwrap();
        assert!(read_packet(&mut c).is_err(), "it hangs up");
        let mut c = TcpStream::connect(("127.0.0.1", b.port)).unwrap();
        c.write_all(&packet(0x10, b"\x00\x04MQTT\x05\x02\x00\x3C\x00\x00\x01x")).unwrap();
        assert_eq!(read_packet(&mut c).unwrap(), (0x20, vec![0, 1]));
        assert!(Raw::new(&b, "still there", None, 60).hear().is_none());
    }
}
