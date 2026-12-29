//! Godot's view of the simulation: `BoardSim` runs one protoboard on its own thread, `RocketSim`
//! flies one bottle rocket, `Copper` checks and routes circuit boards.

mod craft;
mod marbles;
mod shapes;
mod printed;
mod slicer;

use godot::prelude::*;
use hh_sim::air::{LAPTOPS, air, forward};
use hh_sim::bt::{self, Host, bluetooth};
use hh_sim::camera::{Form, Wish};
use hh_sim::board::{BOARDS, Board, BoardDef, COPPER, Config, HOLES, Look, Luggage};
use hh_sim::copper;
use hh_sim::devices::rtk::{Base, bases};
use hh_sim::devices::{Env, radio};
use hh_sim::mqtt::{self, brokers};
use hh_sim::ota::{Sending, Trouble};
use hh_sim::rocket::{Design, Liquid, Load, Motor, Phase, Quat, Rocket, Stage};
use hh_sim::scope::{Picture, Settings};
use hh_sim::worn::Worn;
use std::collections::HashMap;
use std::path::PathBuf;
use std::sync::atomic::{AtomicI64, Ordering};
use std::sync::mpsc::{Receiver, Sender, channel};
use std::sync::{Arc, Mutex};
use std::thread::JoinHandle;

mod trial;

struct Extension;

#[gdextension]
unsafe impl ExtensionLibrary for Extension {}

/// Numbers per millisecond of surroundings, in the order `env_from` reads them.
const ENV: usize = 23;

/// Microtesla in the game's axes: x east, y up, z south.
const EARTH_FIELD: [f64; 3] = [0.0, -43.0, -20.0];
/// Lux outside.
const DAYLIGHT: f64 = 30_000.0;

fn env_from(v: &[f64]) -> Env {
    Env {
        altitude: v[0],
        temperature: v[1],
        accel: [v[2], v[3], v[4]],
        gyro: [v[5], v[6], v[7]],
        east: v[8],
        north: v[9],
        speed: v[10],
        heading: v[11],
        clock: v[12],
        sky: v[13] > 0.5,
        light: v[14],
        humidity: v[15],
        motion: v[16] > 0.5,
        smoke: v[17],
        distance: v[18],
        target: v[19],
        mag: [v[20], v[21], v[22]],
        flow: [0.0; 3], // only what moves by itself has one, see craft.rs
    }
}

enum Cmd {
    Rewire(Box<BoardDef>, HashMap<u32, Worn>),
    /// Steps with the same surroundings, one set for each joined board.
    Advance(usize, Vec<f64>),
    /// Steps of a single board with a new set of surroundings each.
    Follow(Vec<f64>),
    HandOut(Vec<u32>, Sender<Luggage>),
    TakeIn(Luggage),
    Usb(u32, bool),
    Input(u32, usize, f64),
    Charge(u32, f64),
    Break(u32),
    Reset(u32),
    Send(u32, Vec<u8>),
    /// What a board's camera sees.
    Show(u32, Wish, Vec<u8>),
    Flash { id: u32, dir: PathBuf, sketch: String, boot_app0: PathBuf },
    Update { id: u32, dir: PathBuf, sketch: String, boot_app0: PathBuf, from: u32, password: String },
    Probe(Option<(u16, u16)>),
    Scope(Option<Settings>),
    Save(Sender<()>),
    Close,
    /// Puts the board on something that moves, or takes it off.
    Carry(Option<craft::Shared>),
}

#[derive(Default)]
struct Shared {
    looks: Vec<(u32, Look)>,
    serial: Vec<(u32, Vec<u8>)>,
    events: Vec<(u32, &'static str)>,
    /// Finished uploads: chip, and what went wrong (empty when it worked).
    flashed: Vec<(u32, String)>,
    /// Sketches on their way over the air: chip, and how much of it is there, from 0 to 1.
    sending: Vec<(u32, f64)>,
    volts: Option<f64>,
    picture: Option<Picture>,
}

fn work(cfg: Config, rx: Receiver<Cmd>, shared: Arc<Mutex<Shared>>, backlog: Arc<AtomicI64>) {
    let mut board = Board::new(cfg);
    let mut probe = None;
    let mut sending: Vec<(u32, Arc<Mutex<Sending>>)> = Vec::new();
    let mut carrier: Option<craft::Shared> = None;
    while let Ok(cmd) = rx.recv() {
        match cmd {
            Cmd::Rewire(def, worn) => {
                board.set_worn(worn);
                board.rewire(*def);
            }
            Cmd::Advance(n, env) => {
                let envs: Vec<Env> = env.chunks_exact(ENV).map(env_from).collect();
                for _ in 0..n {
                    match &carrier {
                        Some(c) => craft::step(c, &mut board, &envs),
                        None => board.step_all(&envs),
                    }
                }
                backlog.fetch_sub(n as i64, Ordering::Relaxed);
            }
            Cmd::Follow(env) => {
                for e in env.chunks_exact(ENV) {
                    board.step(&env_from(e));
                }
                backlog.fetch_sub((env.len() / ENV) as i64, Ordering::Relaxed);
            }
            Cmd::HandOut(ids, to) => {
                let _ = to.send(board.hand_out(&ids));
            }
            Cmd::TakeIn(l) => board.take_in(l),
            Cmd::Usb(id, on) => board.set_usb(id, on),
            Cmd::Input(id, axis, v) => board.set_axis(id, axis, v),
            Cmd::Charge(id, v) => board.set_charge(id, v),
            Cmd::Break(id) => board.break_part(id),
            Cmd::Reset(id) => board.reset_chip(id),
            Cmd::Send(id, data) => board.serial_send(id, &data),
            Cmd::Show(id, wish, data) => board.show_camera(id, wish, data),
            Cmd::Flash { id, dir, sketch, boot_app0 } => {
                if let Some(r) = board.upload(id, &dir, &sketch, &boot_app0) {
                    shared.lock().unwrap().flashed.push((id, r.err().unwrap_or_default()));
                }
            }
            Cmd::Update { id, dir, sketch, boot_app0, from, password } => {
                match board.update(id, &dir, &sketch, &boot_app0, from, &password) {
                    Ok(s) => sending.push((id, s)),
                    Err(e) => shared.lock().unwrap().flashed.push((id, e)),
                }
            }
            Cmd::Probe(p) => probe = p,
            Cmd::Scope(s) => board.set_scope(s),
            Cmd::Save(done) => {
                board.save();
                let _ = done.send(());
            }
            Cmd::Close => break,
            Cmd::Carry(c) => carrier = c,
        }
        let looks = board.looks();
        let volts = probe.and_then(|(r, b)| board.volts(r, b));
        let serial: Vec<_> = board
            .ports()
            .into_iter()
            .map(|id| (id, board.serial_take(id)))
            .filter(|(_, s)| !s.is_empty())
            .collect();
        let events = board.take_events();
        let flashed = board.take_flashed();
        let picture = board.picture().cloned();
        let mut s = shared.lock().unwrap();
        s.sending.clear();
        s.flashed.extend(flashed.into_iter().map(|(id, r)| (id, r.err().unwrap_or_default())));
        sending.retain(|(id, state)| {
            let state = state.lock().unwrap();
            s.sending.push((*id, state.done));
            let Some(end) = &state.end else { return true };
            s.sending.pop();
            s.flashed.push((*id, match end {
                Ok(()) => String::new(),
                Err(Trouble::Silent) => "silent".into(),
                Err(Trouble::Password) => "password".into(),
                Err(Trouble::Broken(why)) => why.clone(),
            }));
            false
        });
        s.picture = picture;
        s.looks = looks;
        s.volts = volts;
        s.serial.extend(serial);
        s.events.extend(events.into_iter().map(|e| (e.part, e.what)));
    }
}

/// One circuit, on a protoboard or on several joined ones. All calls return at once; the work
/// happens on the circuit's own thread.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct BoardSim {
    tx: Option<Sender<Cmd>>,
    shared: Arc<Mutex<Shared>>,
    backlog: Arc<AtomicI64>,
    thread: Option<JoinHandle<()>>,
}

impl BoardSim {
    fn cmd(&self, c: Cmd) {
        if let Some(tx) = &self.tx {
            let _ = tx.send(c);
        }
    }
}

#[godot_api]
impl BoardSim {
    /// The files on an SD card, as one dictionary with path and size for each.
    #[func]
    fn card_files(card: GString) -> Array<VarDictionary> {
        let files = hh_sim::fat::list(&PathBuf::from(card.to_string())).unwrap_or_default();
        files.iter().map(|f| vdict! { "path" => f.path.as_str(), "size" => f.size as i64 }).collect()
    }

    /// What is in one of them. Empty when it can't be read.
    #[func]
    fn card_read(card: GString, path: GString) -> PackedByteArray {
        hh_sim::fat::read(&PathBuf::from(card.to_string()), &path.to_string()).unwrap_or_default().into()
    }

    /// Tells everything with a radio what it hears now, see `Air::tell`. Gives what is wrong with
    /// the JSON, if anything.
    #[func]
    fn radio_tell(json: GString) -> GString {
        GString::from(&air().tell(&json.to_string()).err().unwrap_or_default())
    }

    /// Which base stations for RTK receivers are ready: five numbers each, all in metres. Where it stands
    /// (east, north), and how wrong the place is that it found for itself (east, north, up).
    #[func]
    fn rtk_tell(stations: PackedFloat64Array) {
        *bases() = stations.as_slice().chunks_exact(5).map(|b| Base { east: b[0], north: b[1], off: [b[2], b[3], b[4]] }).collect();
    }

    /// The chips that are running and can use Wi-Fi: number to their address (mac), the access point
    /// they are on (lan, bssid, ssid, ip) and the one they make themselves (own).
    #[func]
    fn radio_state() -> VarDictionary {
        let mut out = VarDictionary::new();
        for (id, s) in air().stations.iter().filter(|(id, _)| **id < LAPTOPS) {
            let mut d = vdict! { "mac" => &PackedByteArray::from(s.mac.to_vec()), "listens" => s.listens };
            if let Some(h) = &s.joined {
                d.set("lan", h.lan as i64);
                d.set("ssid", h.ssid.as_str());
                d.set("bssid", &PackedByteArray::from(h.bssid.to_vec()));
                d.set("ip", format!("10.77.{}.2", s.net).as_str());
            }
            if let Some(h) = &s.own {
                let own = vdict! {
                    "ssid" => h.ssid.as_str(), "password" => h.password.as_str(), "channel" => h.channel as i64,
                    "lan" => h.lan as i64, "bssid" => &PackedByteArray::from(h.bssid.to_vec()),
                };
                d.set("own", &own);
            }
            out.set(*id as i64, &d);
        }
        out
    }

    /// Opens a way from a laptop to an address on its network. Gives the port on this computer to
    /// connect to within ten seconds, 0 when nobody answers there, -1 when nothing listens.
    #[func]
    fn radio_open(from: i64, ip: GString, port: i64) -> i64 {
        let Ok(ip) = ip.to_string().parse::<std::net::Ipv4Addr>() else { return 0 };
        match forward(from as u32, ip.octets(), port as u16) {
            Ok(port) => port.unwrap_or(0) as i64,
            Err(_) => -1,
        }
    }

    /// What gets lost between radio modules, in dB: lists of one, the other, loss, at 2.4 GHz and at
    /// 868 MHz. Those that aren't in it are out of reach. `dt` is how long ago the last call was.
    #[func]
    fn radio_paths(near: PackedFloat64Array, far: PackedFloat64Array, dt: f64) {
        let read = |l: PackedFloat64Array| l.as_slice().chunks_exact(3).map(|p| ((p[0] as u32, p[1] as u32), p[2])).collect();
        radio::ether().tell(read(near), read(far));
        bluetooth().tick(dt);
    }

    /// What a receiver that belongs to no board has heard since the last call, see `Ether::listen`:
    /// {said: the messages as text, signal: of the last one, in dBm}.
    #[func]
    fn radio_listen(id: i64) -> VarDictionary {
        let (said, signal) = radio::ether().listen(id as u32);
        let said: PackedStringArray = said.iter().map(|m| GString::from(&*String::from_utf8_lossy(m))).collect();
        vdict! { "said" => &said, "signal" => signal }
    }

    /// What a computer sees over Bluetooth, the strongest first: {addr, name, rssi, le, open}. Its
    /// Bluetooth is switched on by this.
    #[func]
    fn bt_seen(id: i64) -> VarArray {
        let id = id as u32;
        let mut b = bluetooth();
        let [_, x, y, z] = id.to_be_bytes();
        b.hosts.entry(id).or_insert_with(|| Host::new([0x5C, 0x48, 0x48, x, y, z], "laptop", [0x0C, 1, 2]));
        let mut out = VarArray::new();
        for s in b.seen(id) {
            out.push(&vdict! {
                "addr" => bt::written(s.addr).as_str(), "name" => s.name.as_str(), "rssi" => s.rssi as i64,
                "le" => s.le, "open" => s.open,
            }.to_variant());
        }
        out
    }

    /// How a computer's connection is: {stage: 0 none, 1 calling, 2 asking what there is, 3 ready;
    /// addr, name, le, serial, failed, entries: [{service, id, handle, can, value, told}]}.
    #[func]
    fn bt_state(id: i64) -> VarDictionary {
        let b = bluetooth();
        let Some(h) = b.hosts.get(&(id as u32)) else { return vdict! { "stage" => 0, "failed" => "" } };
        let mut entries = VarArray::new();
        for e in &h.entries {
            entries.push(&vdict! {
                "service" => e.service.as_str(), "id" => e.id.as_str(), "handle" => e.handle as i64, "can" => e.can as i64,
                "value" => &PackedByteArray::from(e.value.clone()), "told" => e.told,
            }.to_variant());
        }
        vdict! {
            "stage" => h.stage as i64, "addr" => bt::written(h.peer).as_str(), "name" => h.peer_name.as_str(),
            "le" => h.is_le(), "serial" => h.has_serial(), "failed" => h.failed.as_str(), "entries" => &entries,
        }
    }

    #[func]
    fn bt_connect(id: i64, addr: GString, pin: GString, le: bool) {
        let bytes: Vec<u8> = addr.to_string().split(':').filter_map(|p| u8::from_str_radix(p, 16).ok()).collect();
        let Ok(addr) = bytes.try_into() else { return };
        let mut b = bluetooth();
        if let Some(h) = b.hosts.get_mut(&(id as u32)) {
            h.pin = pin.to_string();
        }
        b.connect(id as u32, addr, le);
    }

    #[func]
    fn bt_close(id: i64) {
        bluetooth().with(id as u32, |h| h.close());
    }

    #[func]
    fn bt_send(id: i64, data: PackedByteArray) {
        bluetooth().with(id as u32, |h| h.send(data.as_slice()));
    }

    /// What came over the serial connection since the last call.
    #[func]
    fn bt_take(id: i64) -> PackedByteArray {
        PackedByteArray::from(bluetooth().with(id as u32, |h| h.take()).unwrap_or_default())
    }

    #[func]
    fn bt_read(id: i64, handle: i64) {
        bluetooth().with(id as u32, |h| h.read(handle as u16));
    }

    #[func]
    fn bt_write(id: i64, handle: i64, data: PackedByteArray) {
        bluetooth().with(id as u32, |h| h.write(handle as u16, data.as_slice()));
    }

    #[func]
    fn bt_follow(id: i64, handle: i64, on: bool) {
        bluetooth().with(id as u32, |h| h.follow(handle as u16, on));
    }

    /// Which servers there are, as a JSON list of {id, lan, ip, name, kept}. Those that are no longer
    /// in it stop. Gives what is wrong with the list, or nothing.
    #[func]
    fn server_tell(json: GString) -> GString {
        GString::from(&mqtt::tell(&json.to_string()).err().unwrap_or_default())
    }

    /// Who is connected to a server and what was said last: {clients, topics: [{topic, text, count,
    /// age, kept, curve}]}. Empty when it isn't running.
    #[func]
    fn server_state(id: i64) -> VarDictionary {
        let mut out = VarDictionary::new();
        let all = brokers();
        let Some(b) = all.get(&(id as u32)) else { return out };
        out.set("clients", &b.clients().iter().map(GString::from).collect::<PackedStringArray>());
        let mut topics = VarArray::new();
        for (name, t) in b.topics() {
            let text: String = String::from_utf8_lossy(&t.payload).chars().take(400).collect();
            let curve: PackedVector2Array = t.curve.iter().map(|p| Vector2::new(p.0 as f32, p.1 as f32)).collect();
            topics.push(&vdict! {
                "topic" => name.as_str(), "text" => text.as_str(), "count" => t.count as i64,
                "age" => t.at.elapsed().as_secs_f64(), "kept" => t.kept.is_some(), "curve" => &curve,
            }.to_variant());
        }
        out.set("topics", &topics);
        out
    }

    /// What a server keeps for those who come later: topic to text.
    #[func]
    fn server_kept(id: i64) -> VarDictionary {
        let mut out = VarDictionary::new();
        for (name, t) in brokers().get(&(id as u32)).map(|b| b.topics()).unwrap_or_default() {
            if let Some(k) = t.kept {
                out.set(name.as_str(), String::from_utf8_lossy(&k).as_ref());
            }
        }
        out
    }

    /// Sends something as if a board had. False when a topic can't be called that.
    #[func]
    fn server_send(id: i64, topic: GString, text: GString, keep: bool) -> bool {
        brokers().get(&(id as u32)).is_some_and(|b| b.publish(&topic.to_string(), text.to_string().as_bytes(), keep))
    }

    #[func]
    fn server_forget(id: i64, topic: GString) {
        if let Some(b) = brokers().get(&(id as u32)) {
            b.forget(&topic.to_string());
        }
    }

    #[func]
    fn open(&mut self, emulator: GString, save_dir: GString, ssid: GString, password: GString) {
        self.close();
        let cfg = Config {
            emulator: emulator.to_string().into(),
            save_dir: save_dir.to_string().into(),
            ssid: ssid.to_string(),
            password: password.to_string(),
        };
        let (tx, rx) = channel();
        let (shared, backlog) = (self.shared.clone(), self.backlog.clone());
        backlog.store(0, Ordering::Relaxed);
        self.thread = Some(std::thread::spawn(move || work(cfg, rx, shared, backlog)));
        self.tx = Some(tx);
    }

    /// Stops the chips, saving their flash.
    #[func]
    fn close(&mut self) {
        self.cmd(Cmd::Close);
        self.tx = None;
        if let Some(t) = self.thread.take() {
            let _ = t.join();
        }
    }

    /// Sets the layout from JSON; returns what is wrong with it, if anything.
    #[func]
    fn rewire(&mut self, json: GString) -> GString {
        let json = json.to_string();
        match serde_json::from_str(&json) {
            Ok(def) => {
                self.cmd(Cmd::Rewire(Box::new(def), hh_sim::worn::of(&json)));
                GString::new()
            }
            Err(e) => (&e.to_string()).into(),
        }
    }

    /// Runs `ms` milliseconds. `env` holds `ENV` numbers for each joined board. When the computer
    /// can't keep up, time is skipped rather than queued.
    #[func]
    fn advance(&mut self, ms: i64, env: PackedFloat64Array) -> bool {
        if ms <= 0 || env.is_empty() || env.len() % ENV != 0 || self.backlog.load(Ordering::Relaxed) > 150 {
            return false;
        }
        self.backlog.fetch_add(ms, Ordering::Relaxed);
        self.cmd(Cmd::Advance(ms as usize, env.to_vec()));
        true
    }

    /// Runs a single board for as many milliseconds as `env` has sets of `ENV` numbers. None is
    /// skipped: this is for a flight.
    #[func]
    fn follow(&mut self, env: PackedFloat64Array) -> bool {
        if env.is_empty() || env.len() % ENV != 0 {
            return false;
        }
        self.backlog.fetch_add((env.len() / ENV) as i64, Ordering::Relaxed);
        self.cmd(Cmd::Follow(env.to_vec()));
        true
    }

    /// Puts the board on a craft: from then on `advance` moves both, and its sensors feel what the
    /// craft does. Null takes it off again.
    #[func]
    fn carry(&self, by: Option<Gd<craft::CraftSim>>) {
        self.cmd(Cmd::Carry(by.map(|c| c.bind().shared())));
    }

    /// Moves parts to another circuit without switching them off. Both need a new layout after it.
    #[func]
    fn hand_over(&self, mut to: Gd<BoardSim>, ids: PackedInt64Array) {
        let (tx, rx) = channel();
        self.cmd(Cmd::HandOut(ids.as_slice().iter().map(|&i| i as u32).collect(), tx));
        if let Ok(l) = rx.recv_timeout(std::time::Duration::from_secs(5)) {
            to.bind_mut().cmd(Cmd::TakeIn(l));
        }
    }

    #[func]
    fn backlog_ms(&self) -> i64 {
        self.backlog.load(Ordering::Relaxed)
    }

    #[func]
    fn set_usb(&self, id: i64, on: bool) {
        self.cmd(Cmd::Usb(id as u32, on));
    }

    #[func]
    fn set_input(&self, id: i64, value: f64) {
        self.cmd(Cmd::Input(id as u32, 0, value));
    }

    /// One input of a part that has several, such as a joystick's x, y and press.
    #[func]
    fn set_axis(&self, id: i64, axis: i64, value: f64) {
        self.cmd(Cmd::Input(id as u32, axis as usize, value));
    }

    /// How many numbers `advance` wants for each set of surroundings.
    #[constant]
    const ENV: i32 = ENV as i32;
    /// The holes of the Nth joined board start at N times this.
    #[constant]
    const HOLES: i32 = HOLES as i32;
    /// From this hole on, every number is a piece of copper of its own.
    #[constant]
    const COPPER: i32 = COPPER as i32;
    /// How many boards can be joined.
    #[constant]
    const BOARDS: i32 = BOARDS as i32;

    #[func]
    fn set_charge(&self, id: i64, value: f64) {
        self.cmd(Cmd::Charge(id as u32, value));
    }

    /// Breaks a part, for what the simulation doesn't see, like too much hot air. It shows from the
    /// next `rewire` on.
    #[func]
    fn break_part(&self, id: i64) {
        self.cmd(Cmd::Break(id as u32));
    }

    #[func]
    fn reset_chip(&self, id: i64) {
        self.cmd(Cmd::Reset(id as u32));
    }

    #[func]
    fn serial_send(&self, id: i64, data: PackedByteArray) {
        self.cmd(Cmd::Send(id as u32, data.to_vec()));
    }

    /// A new picture in front of a board's camera, as `poll` asks for it under "camera": width, height,
    /// 1 when it has to be a JPEG file (else three bytes for every point), 1 for mirrored, 1 for upside down.
    #[func]
    fn show_camera(&self, id: i64, wish: PackedInt32Array, data: PackedByteArray) {
        if let [w, h, form, x, y] = *wish.as_slice() {
            let form = [Form::Yuv, Form::Jpeg, Form::Rgb565][form.clamp(0, 2) as usize];
            let wish = Wish { width: w as u32, height: h as u32, form, flip: (x != 0, y != 0) };
            self.cmd(Cmd::Show(id as u32, wish, data.to_vec()));
        }
    }

    /// Uploads arduino-cli's output. The result arrives in `poll` under "flashed".
    #[func]
    fn flash(&self, id: i64, dir: GString, sketch: GString, boot_app0: GString) {
        self.cmd(Cmd::Flash {
            id: id as u32,
            dir: dir.to_string().into(),
            sketch: sketch.to_string(),
            boot_app0: boot_app0.to_string().into(),
        });
    }

    /// The same over the network, from the laptop with this number. While it is on its way `poll` has
    /// it under "sending". "silent" and "password" say that nobody answered, or that the sketch
    /// there asks for another password.
    #[func]
    fn update(&self, id: i64, dir: GString, sketch: GString, boot_app0: GString, from: i64, password: GString) {
        self.cmd(Cmd::Update {
            id: id as u32,
            dir: dir.to_string().into(),
            sketch: sketch.to_string(),
            boot_app0: boot_app0.to_string().into(),
            from: from as u32,
            password: password.to_string(),
        });
    }

    /// Puts the multimeter's probes in two holes; -1 takes them away.
    #[func]
    fn probe(&self, red: i64, black: i64) {
        self.cmd(Cmd::Probe((red >= 0 && black >= 0).then_some((red as u16, black as u16))));
    }

    /// Puts the oscilloscope's probes in two holes, -1 for none; its ground clip too, where -1 is
    /// the ground of the first chip or battery. `span` is in seconds, `source` the probe that the
    /// picture is lined up on. `wait` shows only pictures with an edge in them.
    #[func]
    #[allow(clippy::too_many_arguments)]
    fn scope(&self, a: i64, b: i64, ground: i64, span: f64, source: i64, rising: bool, wait: bool, hold: bool) {
        let hole = |h: i64| (h >= 0).then_some(h as u16);
        let set = Settings {
            probes: [hole(a), hole(b)],
            ground: hole(ground),
            span,
            source: source as usize,
            rising,
            wait,
            hold,
        };
        self.cmd(Cmd::Scope((a >= 0 || b >= 0).then_some(set)));
    }

    /// Writes the chips' flash to disk and waits for it.
    #[func]
    fn save(&self) {
        let (tx, rx) = channel();
        self.cmd(Cmd::Save(tx));
        let _ = rx.recv_timeout(std::time::Duration::from_secs(5));
    }

    /// Everything that changed: parts by id, serial output, events, finished uploads, volts. The
    /// oscilloscope's picture is under "scope": "caught" when there was an edge to line it up on,
    /// "lanes" with the lowest and highest volts of each column by probe, and "stats" with the
    /// minimum, maximum, average, frequency and duty.
    #[func]
    fn poll(&self) -> VarDictionary {
        let (looks, serial, events, flashed, sending, volts, picture) = {
            let mut s = self.shared.lock().unwrap();
            (
                s.looks.clone(),
                std::mem::take(&mut s.serial),
                std::mem::take(&mut s.events),
                std::mem::take(&mut s.flashed),
                s.sending.clone(),
                s.volts,
                s.picture.clone(),
            )
        };
        let mut parts = VarDictionary::new();
        for (id, l) in looks {
            let mut d = VarDictionary::new();
            d.set("powered", l.powered);
            d.set("broken", l.broken);
            d.set("level", l.level);
            d.set("volts", l.volts);
            d.set("trouble", l.trouble);
            d.set("link", l.link.map_or(-1, |id| id as i64));
            d.set("amps", l.amps);
            if let Some(f) = l.frame {
                d.set("frame", &PackedByteArray::from(f));
            }
            if let Some(w) = l.camera {
                let wish = [w.width as i32, w.height as i32, w.form as i32, w.flip.0 as i32, w.flip.1 as i32];
                d.set("camera", &PackedInt32Array::from(wish));
            }
            if let Some((port, ip)) = l.web {
                d.set("port", port as i64);
                d.set("ip", &GString::from(&ip));
                d.set("updates", l.updates);
            }
            parts.set(id as i64, &d);
        }
        let mut ser = VarArray::new();
        for (id, bytes) in serial {
            ser.push(&varray![id as i64, &PackedByteArray::from(bytes)].to_variant());
        }
        let mut ev = VarArray::new();
        for (id, what) in events {
            ev.push(&varray![id as i64, what].to_variant());
        }
        let mut fl = VarArray::new();
        for (id, err) in flashed {
            fl.push(&varray![id as i64, &GString::from(&err)].to_variant());
        }
        let mut on_way = VarDictionary::new();
        for (id, done) in sending {
            on_way.set(id as i64, done);
        }
        let mut out = VarDictionary::new();
        out.set("sending", &on_way);
        out.set("parts", &parts);
        out.set("serial", &ser);
        out.set("events", &ev);
        out.set("flashed", &fl);
        if let Some(v) = volts {
            out.set("meter", v);
        }
        if let Some(p) = picture {
            let (mut lanes, mut stats) = (VarArray::new(), VarArray::new());
            for i in 0..2 {
                let flat: Vec<f32> = p.lanes[i].iter().flat_map(|c| [c.0, c.1]).collect();
                lanes.push(&PackedFloat32Array::from(flat).to_variant());
                let s = p.stats[i].map_or(vec![], |s| vec![s.min, s.max, s.mean, s.hz, s.duty]);
                stats.push(&PackedFloat64Array::from(s).to_variant());
            }
            let mut d = VarDictionary::new();
            d.set("caught", p.triggered);
            d.set("lanes", &lanes);
            d.set("stats", &stats);
            out.set("scope", &d);
        }
        out
    }
}

impl Drop for BoardSim {
    fn drop(&mut self) {
        self.close();
    }
}

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct RocketSim {
    r: Option<Rocket>,
}

fn v3(v: Vector3) -> [f64; 3] {
    [v.x as f64, v.y as f64, v.z as f64]
}

fn vec(v: [f64; 3]) -> Vector3 {
    Vector3::new(v[0] as f32, v[1] as f32, v[2] as f32)
}

/// `stages` from the ground up, each with length, diameter, shell, volume, density, flow, foam, fill,
/// pressure, nozzle (in mm), fins, fin_scale, wait, and for a motor `curve` (seconds and newtons), propellant, case,
/// motor_length and delay; `loads` strapped to the outside, each with mass, x, y, z and area; `nose` in metres,
/// `payload` in kg, `chute` in metres.
/// A number out of a dictionary.
fn num(d: &VarDictionary, k: &str, or: f64) -> f64 {
    d.get(k).and_then(|v| v.try_to_relaxed().ok()).unwrap_or(or)
}

fn design_of(design: &VarDictionary) -> Design {
    let stages = design.get("stages").and_then(|v| v.try_to::<VarArray>().ok()).unwrap_or_default();
    let stage = |v: Variant| {
        let d = v.try_to::<VarDictionary>().ok()?;
        let n = |k: &str, or: f64| num(&d, k, or);
        let curve = d.get("curve").and_then(|v| v.try_to::<PackedVector2Array>().ok()).unwrap_or_default();
        let motor = (curve.len() > 1).then(|| Motor {
            curve: curve.as_slice().iter().map(|p| (p.x as f64, p.y as f64)).collect(),
            propellant: n("propellant", 0.0),
            case: n("case", 0.0),
            length: n("motor_length", 0.07),
            delay: n("delay", 0.0),
        });
        Some(Stage {
            length: n("length", 0.34),
            diameter: n("diameter", 0.11),
            shell: n("shell", 0.048),
            volume: n("volume", 0.0),
            liquid: Liquid { density: n("density", 997.0), flow: n("flow", 0.97), foam: n("foam", 0.0) },
            fill: n("fill", 0.0),
            pressure: n("pressure", 0.0),
            nozzle_mm: n("nozzle", 21.5),
            fins: n("fins", 3.0) as u32,
            fin_scale: n("fin_scale", 1.0),
            fin: printed::fin_of(&d),
            motor,
            wait: n("wait", 0.0),
        })
    };
    let loads = design.get("loads").and_then(|v| v.try_to::<VarArray>().ok()).unwrap_or_default();
    let load = |v: Variant| {
        let d = v.try_to::<VarDictionary>().ok()?;
        let n = |k: &str| num(&d, k, 0.0);
        Some(Load { mass: n("mass"), at: [n("x"), n("y"), n("z")], area: n("area") })
    };
    Design {
        stages: stages.iter_shared().filter_map(stage).collect(),
        loads: loads.iter_shared().filter_map(load).collect(),
        nose: num(design, "nose", 0.0),
        front: printed::front_of(design),
        payload: num(design, "payload", 0.0),
        chute: num(design, "chute", 0.0),
    }
}

impl RocketSim {
    fn get<T: Default>(&self, f: impl Fn(&Rocket) -> T) -> T {
        self.r.as_ref().map(f).unwrap_or_default()
    }
}

#[godot_api]
impl RocketSim {
    /// See `design_of` for what a design holds. `pos` is where its lowest nozzle stands.
    #[func]
    fn setup(&mut self, design: VarDictionary, pos: Vector3, rot: Quaternion, wind: Vector3, seed: i64) {
        let q = Quat([rot.x as f64, rot.y as f64, rot.z as f64, rot.w as f64]);
        self.r = Some(Rocket::new(design_of(&design), v3(pos), q, v3(wind), seed as u64));
    }

    /// What it would do in still air: height, speed, time, peak_g, landing, exit, coast, eject; the
    /// seconds each stage `pushes`; and stability as a list, for all of it and then for what is left after each stage.
    #[func]
    fn forecast(design: VarDictionary) -> VarDictionary {
        let d = design_of(&design);
        let f = Rocket::forecast(&d);
        let mut out = VarDictionary::new();
        for (k, v) in [("height", f.height), ("speed", f.speed), ("time", f.time), ("peak_g", f.peak_g), ("landing", f.landing), ("exit", f.exit), ("coast", f.coast), ("eject", f.eject)] {
            out.set(k, v);
        }
        out.set("pushes", &PackedFloat64Array::from(f.pushes));
        out.set("stability", &PackedFloat64Array::from(Rocket::stabilities(&d)));
        out
    }

    /// The stages that have dropped off since this was last asked, each flying on its own.
    #[func]
    fn dropped(&mut self) -> Array<Gd<RocketSim>> {
        let all = self.r.as_mut().map(|r| std::mem::take(&mut r.dropped)).unwrap_or_default();
        all.into_iter().map(|r| Gd::from_object(RocketSim { r: Some(r) })).collect()
    }

    /// The printed fins that have broken off since this was last asked: (stage from below, which of its fins).
    #[func]
    fn lost(&mut self) -> PackedVector2Array {
        self.r.as_mut().map(|r| std::mem::take(&mut r.lost)).unwrap_or_default().iter().map(|l| Vector2::new(l.0 as f32, l.1 as f32)).collect()
    }

    #[func]
    fn stage_count(&self) -> i64 {
        self.get(|r| r.d.stages.len() as i64)
    }

    #[func]
    fn chute_torn(&self) -> bool {
        self.get(|r| r.chute_torn)
    }

    /// Where its lowest nozzle is.
    #[func]
    fn nozzle(&self) -> Vector3 {
        self.get(|r| vec(r.nozzle()))
    }

    #[func]
    fn launch(&mut self) {
        if let Some(r) = &mut self.r {
            r.launch();
        }
    }

    #[func]
    fn deploy(&mut self) {
        if let Some(r) = &mut self.r {
            r.deploy();
        }
    }

    /// Flies `ms` milliseconds and returns what a board in the nose feels in each of them, ready
    /// for `BoardSim.advance`. The board's columns run along the rocket, pin row a to the left.
    #[func]
    fn advance(&mut self, ms: i64, ground: f64, temperature: f64, clock: f64) -> PackedFloat64Array {
        let Some(r) = &mut self.r else { return PackedFloat64Array::new() };
        let mut out = Vec::with_capacity(ms.max(0) as usize * ENV);
        for i in 0..ms {
            r.step();
            let (f, w, v) = (r.felt, r.spin, r.vel);
            let deg = w.map(f64::to_degrees);
            let g = 9.81;
            let mag = r.rot.unrotate(EARTH_FIELD);
            out.extend([
                r.pos[1] - ground,
                temperature,
                f[1] / g,
                -f[0] / g,
                f[2] / g,
                deg[1],
                -deg[0],
                deg[2],
                r.pos[0],
                -r.pos[2],
                (v[0] * v[0] + v[2] * v[2]).sqrt(),
                v[0].atan2(-v[2]).to_degrees().rem_euclid(360.0),
                clock + i as f64 * 1e-3,
                1.0,
                DAYLIGHT,
                50.0,
                0.0,
                0.0,
                10.0,
                temperature,
                mag[1],
                -mag[0],
                mag[2],
            ]);
        }
        PackedFloat64Array::from(out)
    }

    #[func]
    fn position(&self) -> Vector3 {
        self.get(|r| vec(r.pos))
    }

    #[func]
    fn velocity(&self) -> Vector3 {
        self.get(|r| vec(r.vel))
    }

    #[func]
    fn rotation(&self) -> Quaternion {
        self.r.as_ref().map_or(Quaternion::new(0.0, 0.0, 0.0, 1.0), |r| {
            let q = r.rot.0;
            Quaternion::new(q[0] as f32, q[1] as f32, q[2] as f32, q[3] as f32)
        })
    }

    /// Turn rate in the world's axes, radians a second.
    #[func]
    fn spin(&self) -> Vector3 {
        self.get(|r| vec(r.rot.rotate(r.spin)))
    }

    /// "pad", "water", "air", "motor", "coast" or "down".
    #[func]
    fn phase(&self) -> GString {
        self.r.as_ref().map_or("pad", |r| match r.phase {
            Phase::Pad => "pad",
            Phase::Water => "water",
            Phase::Air => "air",
            Phase::Burn => "motor",
            Phase::Coast => "coast",
            Phase::Down => "down",
        })
        .into()
    }

    #[func]
    fn chute_open(&self) -> bool {
        self.get(|r| r.chute_open)
    }

    #[func]
    fn pressure(&self) -> f64 {
        self.get(|r| r.pressure_bar())
    }

    #[func]
    fn max_height(&self) -> f64 {
        self.get(|r| r.max_height)
    }

    #[func]
    fn flight_time(&self) -> f64 {
        self.get(|r| r.time)
    }

    #[func]
    fn mass(&self) -> f64 {
        self.get(|r| r.balance().0)
    }

    /// Diameters of margin between centre of mass and centre of pressure; under 1 it wobbles or
    /// tumbles.
    #[func]
    fn stability(&self) -> f64 {
        self.get(|r| r.stability())
    }
}

/// The copper of printed circuit boards. All of it works on a layout as JSON, see
/// `hh_sim::copper::Layout`.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct Copper {}

impl Copper {
    fn layout(json: &GString) -> copper::Layout {
        serde_json::from_str(&json.to_string()).unwrap_or_else(|e| {
            godot_error!("layout: {e}");
            copper::Layout::default()
        })
    }
}

#[godot_api]
impl Copper {
    /// How wide a via is, in thousandths of a mm.
    #[constant]
    const VIA_UM: i32 = (copper::VIA * 1000.0) as i32;
    /// The gap that the ground fill leaves around other copper, in thousandths of a mm.
    #[constant]
    const FILL_GAP_UM: i32 = (copper::FILL_GAP * 1000.0) as i32;

    /// What is still to do and what breaks the rules: "open" has pairs of pads, one after the other,
    /// and "faults" has what, at and the two nets of each.
    #[func]
    fn check(layout: GString) -> VarDictionary {
        let r = copper::check(&Self::layout(&layout));
        let open: PackedInt32Array = r.open.iter().flatten().map(|&i| i as i32).collect();
        let faults: Array<VarDictionary> = r
            .faults
            .iter()
            .map(|f| {
                let at = Vector2::new(f.at.0 as f32, f.at.1 as f32);
                vdict! { "what" => f.what, "at" => at, "a" => f.nets[0], "b" => f.nets[1] }
            })
            .collect();
        vdict! { "open" => &open, "faults" => &faults }
    }

    /// Which copper of the finished board belongs together: a number for each pad, then for each
    /// track and each via. -1 is not on the board.
    #[func]
    fn made(layout: GString) -> PackedInt32Array {
        copper::made(&Self::layout(&layout)).into_iter().collect()
    }

    /// Finds a way for every connection that is still open. `wide` is JSON as well: net to the width
    /// of its tracks. Gives the new "tracks" (net, layer, x1, y1, x2, y2, w) and "vias" (net, x, y) as
    /// plain numbers, and how many connections are "left".
    #[func]
    fn route(layout: GString, wide: GString) -> VarDictionary {
        let wide = serde_json::from_str(&wide.to_string()).unwrap_or_default();
        let r = copper::route(&Self::layout(&layout), &wide);
        let tracks: PackedFloat64Array = r
            .tracks
            .iter()
            .flat_map(|t| [t.net as f64, t.layer as f64, t.x1, t.y1, t.x2, t.y2, t.w])
            .collect();
        let vias: PackedFloat64Array = r.vias.iter().flat_map(|v| [v.net as f64, v.x, v.y]).collect();
        vdict! { "tracks" => &tracks, "vias" => &vias, "left" => r.left as i64 }
    }
}
