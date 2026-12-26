//! ESP32 family chips on Espressif's esp-emu, one process per chip. The game holds the chip's
//! clock over the co-simulation socket, so it only runs as far as the game lets it.

use crate::air::{self, Station};
use crate::bt;
use crate::camera::{Camera, Wish};
use crate::gdb::{Gdb, symbols};
use crate::mcu::*;
use crate::ota;
use crate::pb::{self, Fields, Out};
use crate::sandbox;
use crate::wifi::{NEEDED, UPDATES, Wifi, assume_home};
use std::collections::BTreeMap;
use std::io::{BufRead, BufReader, Read, Write};
use std::net::{TcpListener, TcpStream};
use std::path::PathBuf;
use std::process::{Child, ChildStdin, Command, Stdio};
use std::sync::mpsc::{Sender, channel};
use std::os::fd::AsRawFd;
use std::sync::{Arc, Mutex, OnceLock, atomic::AtomicBool, atomic::AtomicU32, atomic::Ordering};
use std::time::{Duration, Instant};

#[derive(Clone, Copy, PartialEq, Eq, Debug)]
pub enum Model {
    Esp32,
    Esp32C3,
    Esp32C6,
    Esp32S3,
}

/// The game's Wi-Fi network and where the emulator and its files live.
#[derive(Clone, Debug)]
pub struct EspConfig {
    /// Its number among everything in the game that has a radio. Its addresses come from it.
    pub id: u32,
    pub emulator: PathBuf,
    /// This chip's flash contents, kept between runs.
    pub flash: PathBuf,
    pub ssid: String,
    pub password: String,
    /// The board's USB socket is the chip's own USB port, not a converter on serial port 0.
    pub own_usb: bool,
    /// Megabytes of flash on the board.
    pub flash_mb: usize,
    /// A XIAO Sense: it has a camera, and 8 MB of extra memory for its pictures.
    pub camera: bool,
}

/// How often to look at the pin setup registers, in emulated time.
const REG_PERIOD_NS: u64 = 400_000_000;
/// Most pins any of these chips has.
const PINS: usize = 49;
/// How often to look at the radio waves.
const AIR_PERIOD_NS: u64 = 20_000_000;
static NEXT_NET: AtomicU32 = AtomicU32::new(10);
/// The ports a sketch's servers can be reached at: UDP or not, and the number. The emulator asks
/// after each of them all the time, which takes a fifth of its speed. So there are few, and none
/// for a program without Wi-Fi.
const PORTS: [(bool, u16); 9] = [
    (false, 80), (false, 81), (false, 8080), (false, 23), (false, 5000), (true, 4210), (true, 8888), (true, 5005),
    (true, ota::PORT),
];
/// The kernel doesn't let the game catch connections, so chips can't open any.
static NO_SANDBOX: AtomicBool = AtomicBool::new(false);
/// Where a program goes when it comes through the USB cable.
pub const APP: u32 = 0x10000;
/// In place of an address in `FlashPart`: where functions are, for the simulator, as lines of text.
pub const SYMBOLS: u32 = u32::MAX;
/// And the program as the compiler made it, when it uses Bluetooth: the emulator has to know where
/// its functions are. Empty for other programs.
pub const PROGRAM: u32 = u32::MAX - 1;

#[derive(Clone, Copy, Default)]
struct PinState {
    level: bool,
    /// Time of the last level change, and time spent high since the step began.
    since: u64,
    high: u64,
    rise: u64,
    pulse: u64,
    period: u64,
    /// From the chip's PWM block, in nanoseconds; period 0 when it isn't on this pin.
    pwm: (u64, u64),
    /// What the game last put on the pad.
    driven: Option<bool>,
    millivolts: Option<u32>,
    mode: PinMode,
}

pub struct EspChip {
    model: Model,
    cfg: EspConfig,
    child: Child,
    stdin: Option<ChildStdin>,
    serial: Arc<Mutex<Vec<u8>>>,
    bus: TcpStream,
    buf: Vec<u8>,
    control: BufReader<TcpStream>,
    gdb: Option<Gdb>,
    wifi: Option<Wifi>,
    next_air: u64,
    web_port: u16,
    /// Whether this emulator listens at `PORTS`.
    open: bool,
    ip: String,
    now: u64,
    step_start: u64,
    next_regs: u64,
    regs_at: u64,
    told_port_2: bool,
    powered: bool,
    dead: bool,
    pins: [PinState; PINS],
    wired: Vec<u8>,
    i2c: Vec<I2cLink>,
    camera: Option<Camera>,
    pulses: Vec<PulseLink>,
    pulses_new: bool,
    spi: Vec<SpiLink>,
    logic: Vec<LogicLink>,
    /// Pads with nothing on them, each held low as the select line of one SPI bus: the emulator
    /// hands a transfer only to the one device that is selected, but on a real bus more can listen.
    spares: Vec<u8>,
    /// Pads that the chip's SPI block itself drives as select lines, bit N = GPIO N.
    hard: u64,
    lines: Vec<Line>,
    bus_port: u16,
    /// Unattached pads the sketch uses for something of its own, bit N = GPIO N.
    uart_busy: u64,
    trace: Trace,
    /// Another emulator took over from this one.
    replaced: bool,
    /// The sketch restarted its chip just now.
    restarted: bool,
    /// When a sketch came through the cable. The restart right after it needs no look at the flash,
    /// which would hold up its start.
    uploaded: Option<Instant>,
}

/// A serial device on the chip. The emulator takes one on each connection: the first is on the
/// game's own, every other one has a connection for itself.
struct Line {
    link: UartLink,
    /// The pad the device talks on, and the one it listens on.
    pads: Option<(u8, u8)>,
    own: Option<TcpStream>,
    /// What came on its own connection and isn't a whole message yet.
    buf: Vec<u8>,
    /// What the chip sent to the device.
    out: Vec<u8>,
}

impl Line {
    /// Announces the device to the emulator on a connection of its own.
    fn claim(&mut self, port: u16) -> std::io::Result<()> {
        self.own = None;
        self.buf.clear();
        let Some((to_chip, tx)) = self.pads else { return Ok(()) };
        let mut bus = connect(port)?;
        let claim = Out::new().int(1, tx as u64).int(2, to_chip as u64);
        let reg = Out::new().int(1, 1).bytes(2, b"homehacker serial").msg(3, Out::new().msg(4, claim));
        bus.write_all(&framed(Out::new().msg(4, reg)))?;
        bus.set_nonblocking(true)?;
        self.own = Some(bus);
        Ok(())
    }

    /// Takes in what the emulator sent on the device's own connection.
    fn listen(&mut self) {
        let Some(bus) = &mut self.own else { return };
        let mut b = [0; 4096];
        while let Ok(n @ 1..) = bus.read(&mut b) {
            self.buf.extend_from_slice(&b[..n]);
        }
        while let Some(m) = next_message(&mut self.buf) {
            for (_, v) in Fields(&m).filter(|(f, _)| *f == 10) {
                self.out.extend(pb::bytes(v.bytes(), 2));
            }
        }
    }
}

fn framed(m: Out) -> Vec<u8> {
    let mut frame = (m.0.len() as u32).to_le_bytes().to_vec();
    frame.extend(m.0);
    frame
}

/// The first whole message in what came from the emulator, without its topic.
fn next_message(buf: &mut Vec<u8>) -> Option<Vec<u8>> {
    let n = u32::from_le_bytes(buf.get(..4)?.try_into().unwrap()) as usize;
    if buf.len() < 4 + n {
        return None;
    }
    let topic = u16::from_le_bytes([buf[4], buf[5]]) as usize;
    let msg = buf[6 + topic..4 + n].to_vec();
    buf.drain(..4 + n);
    Some(msg)
}

unsafe extern "C" {
    fn prctl(option: i32, ...) -> i32;
    fn poll(fds: *mut PollFd, n: u64, timeout: i32) -> i32;
}

/// An emulator to start, and where to send it.
type Birth = (Command, Sender<std::io::Result<Child>>);

fn spawn_from_lasting_thread(cmd: Command) -> std::io::Result<Child> {
    static NURSERY: OnceLock<Mutex<Sender<Birth>>> = OnceLock::new();
    let nursery = NURSERY.get_or_init(|| {
        let (tx, rx) = channel::<Birth>();
        std::thread::spawn(move || {
            for (mut cmd, answer) in rx {
                let _ = answer.send(cmd.spawn());
            }
        });
        Mutex::new(tx)
    });
    let (tx, rx) = channel();
    let gone = || std::io::Error::other("the thread that starts emulators is gone");
    nursery.lock().unwrap().send((cmd, tx)).map_err(|_| gone())?;
    rx.recv().map_err(|_| gone())?
}

#[repr(C)]
struct PollFd {
    fd: i32,
    events: i16,
    got: i16,
}

/// Different ports that nothing listens on. Another program can still be quicker to take one.
fn free_ports<const N: usize>() -> std::io::Result<[u16; N]> {
    let held = [(); N].map(|_| TcpListener::bind("127.0.0.1:0"));
    let mut out = [0; N];
    for (port, l) in out.iter_mut().zip(held) {
        *port = l?.local_addr()?.port();
    }
    Ok(out)
}

fn connect(port: u16) -> std::io::Result<TcpStream> {
    let end = Instant::now() + Duration::from_secs(5);
    loop {
        match TcpStream::connect(("127.0.0.1", port)) {
            Ok(s) => {
                s.set_nodelay(true)?;
                s.set_read_timeout(Some(Duration::from_secs(5)))?;
                return Ok(s);
            }
            Err(e) if Instant::now() > end => return Err(e),
            Err(_) => std::thread::sleep(Duration::from_millis(5)),
        }
    }
}

impl Model {
    pub fn name(self) -> &'static str {
        match self {
            Model::Esp32 => "esp32",
            Model::Esp32C3 => "esp32c3",
            Model::Esp32C6 => "esp32c6",
            Model::Esp32S3 => "esp32s3",
        }
    }

    fn xtensa(self) -> bool {
        matches!(self, Model::Esp32 | Model::Esp32S3)
    }

    /// The fuses of a new chip with an address of its own. They are the emulator's, which gives
    /// every chip the same address.
    fn fuses(self, mac: [u8; 6]) -> Vec<u8> {
        let (at, size, set): (usize, usize, &[(usize, u8)]) = match self {
            Model::Esp32 => (4, 124, &[(13, 0x80), (16, 0x35), (17, 0x10), (22, 0x10)]),
            Model::Esp32C3 => (24, 336, &[(38, 0x0C), (64, 1)]),
            Model::Esp32S3 => (24, 336, &[(64, 1), (76, 0xC8)]),
            Model::Esp32C6 => (24, 336, &[(38, 0x0C), (39, 0x08)]),
        };
        let mut f = vec![0; size];
        set.iter().for_each(|&(i, b)| f[i] = b);
        mac.iter().rev().enumerate().for_each(|(i, &b)| f[at + i] = b);
        if self == Model::Esp32 {
            // A check byte, as on a one-wire bus.
            f[at + 6] = mac.iter().fold(0, |c, &b| (0..8).fold(c ^ b, |c, _| if c & 1 == 1 { c >> 1 ^ 0x8C } else { c >> 1 }));
        }
        f
    }

    fn has_adc(self, gpio: u8) -> bool {
        match self {
            Model::Esp32 => matches!(gpio, 0 | 2 | 4 | 12..=15 | 25..=27 | 32..=39),
            Model::Esp32C3 => gpio <= 5,
            Model::Esp32C6 => gpio <= 6,
            Model::Esp32S3 => (1..=20).contains(&gpio),
        }
    }

    /// Pads that belong to the flash chip, or don't exist.
    fn reserved(self, gpio: u8) -> bool {
        match self {
            Model::Esp32 => matches!(gpio, 6..=11 | 20 | 24 | 28..=31 | 37 | 38),
            Model::Esp32C3 => matches!(gpio, 11..=17),
            Model::Esp32C6 => matches!(gpio, 24..=30),
            Model::Esp32S3 => matches!(gpio, 22..=32),
        }
    }

    /// Pads that no board brings out, so that a sketch never uses them.
    fn hidden(self) -> &'static [u8] {
        match self {
            Model::Esp32 => &[20, 0],
            Model::Esp32C3 => &[17, 16, 15],
            Model::Esp32C6 => &[30, 29, 28],
            Model::Esp32S3 => &[32, 31, 30],
        }
    }

    /// Pads of the serial port that carries the console, when the USB socket leads there.
    fn console_pads(self) -> (u8, u8) {
        match self {
            Model::Esp32 => (1, 3),
            Model::Esp32C3 => (21, 20),
            Model::Esp32C6 => (16, 17),
            Model::Esp32S3 => (43, 44),
        }
    }

    fn pads(self) -> usize {
        match self {
            Model::Esp32 => 40,
            Model::Esp32C3 => 22,
            Model::Esp32C6 => 31,
            Model::Esp32S3 => 49,
        }
    }

    /// Base addresses of the GPIO block and the IO_MUX of the chips newer than the ESP32.
    fn blocks(self) -> (u32, u32) {
        match self {
            Model::Esp32C6 => (0x6009_1000, 0x6009_0004),
            _ => (0x6000_4000, 0x6000_9004),
        }
    }
}

/// IO_MUX register offsets of the ESP32's GPIO 0 to 39 (0 where there is no pad).
const ESP32_MUX: [u8; 40] = [
    0x44, 0x88, 0x40, 0x84, 0x48, 0x6C, 0x60, 0x64, 0x68, 0x54, 0x58, 0x5C, 0x34, 0x38, 0x30, 0x3C,
    0x4C, 0x50, 0x70, 0x74, 0x78, 0x7C, 0x80, 0x8C, 0x90, 0x24, 0x28, 0x2C, 0, 0, 0, 0, 0x1C, 0x20,
    0x14, 0x18, 0x04, 0x08, 0x0C, 0x10,
];

/// The ESP32's receive signal of serial port 2. The emulator (1.6.0) never hands that port bytes
/// from a part, whichever pads it is on.
const ESP32_PORT_2: u32 = 198;
const PORT_2_NOTE: &[u8] =
    b"\r\n[simulator] Serial2 can't hear parts on this board yet. Use Serial1 with the same pins.\r\n";

/// Where the ESP32 keeps the pulls of its RTC pads: GPIO, offset from 0x3FF48484, pull-up bit
/// (pull-down is the next one).
const ESP32_RTC: [(u8, usize, u32); 14] = [
    (25, 0x00, 27), (26, 0x04, 27), (33, 0x08, 27), (32, 0x08, 22), (4, 0x10, 27), (0, 0x14, 27),
    (2, 0x18, 27), (15, 0x1C, 27), (13, 0x20, 27), (12, 0x24, 27), (14, 0x28, 27), (27, 0x2C, 27),
    (36, 0x38, 31), (39, 0x38, 31),
];

impl EspChip {
    pub fn new(model: Model, cfg: EspConfig) -> std::io::Result<Self> {
        // When several chips start at once, one can lose a port it was promised.
        Self::start(model, cfg.clone()).or_else(|_| Self::start(model, cfg.clone())).or_else(|_| Self::start(model, cfg))
    }

    fn start(model: Model, cfg: EspConfig) -> std::io::Result<Self> {
        if !cfg.flash.exists() {
            // A new chip: erased flash.
            if let Some(dir) = cfg.flash.parent() {
                std::fs::create_dir_all(dir)?;
            }
            std::fs::write(&cfg.flash, vec![0xffu8; cfg.flash_mb << 20])?;
            std::fs::write(cfg.flash.with_extension("sym"), "")?;
        }
        let [bus_port, ctl_port, gdb_port, ports @ ..] = free_ports::<{ 3 + PORTS.len() }>()?;
        let web_port = ports[0];
        // 1 is the network of the laptops and the game's own servers.
        let net = 2 + NEXT_NET.fetch_add(1, Ordering::Relaxed) % 250;
        let [.., high, mid, low] = (cfg.id * 4).to_be_bytes();
        let mac = [0x24, 0x0A, 0xC4, high, mid, low];
        let fuses = cfg.flash.with_extension("fuses");
        std::fs::write(&fuses, model.fuses(mac))?;
        let caught = cfg!(target_arch = "x86_64") && !NO_SANDBOX.load(Ordering::Relaxed);
        let open = uses_wifi(std::fs::read(cfg.flash.with_extension("sym")).ok().as_deref());
        let forwards: String = PORTS.iter().zip(ports).filter(|_| open).map(|(&(udp, port), own)| {
            format!(",hostfwd={}:127.0.0.1:{own}-:{port}", if udp { "udp" } else { "tcp" })
        }).collect();
        let mut cmd = Command::new(&cfg.emulator);
        cmd.args(["--chip", model.name(), "--firmware"])
            .arg(&cfg.flash)
            .args(["--wifi-ssid", &cfg.ssid, "--wifi-password", &cfg.password])
            .args(["--console", if cfg.own_usb { "usb-jtag" } else { "uart0" }])
            .arg("--efuse")
            .arg(&fuses)
            // `restrict` keeps sketches off the player's real network and the internet, where the
            // sandbox can't.
            .arg("--net")
            .arg(format!("user,net=10.77.{net}.0/24,restrict={}{forwards}", if caught { "no" } else { "yes" }))
            .args(["--cosim-tcp", &format!("127.0.0.1:{bus_port}")])
            .args(["--control-tcp", &format!("127.0.0.1:{ctl_port}")])
            .args(["--gdb", &gdb_port.to_string()])
            .args(if cfg.camera { &["--psram-size", "8M"][..] } else { &[] })
            .stdin(Stdio::piped())
            .stdout(Stdio::piped())
            .stderr(match std::env::var_os("HH_EMU_LOG") {
                Some(p) => std::fs::OpenOptions::new().create(true).append(true).open(p)?.into(),
                None => Stdio::null(),
            });
        let program = cfg.flash.with_extension("elf");
        if program.exists() {
            // The address for Bluetooth is the chip's second one after that for Wi-Fi.
            let port = bt::open(cfg.id, [mac[0], mac[1], mac[2], mac[3], mac[4], mac[5] + 2])?;
            cmd.arg("--elf").arg(&program).arg("--ble-hci").arg(format!("tcp:127.0.0.1:{port}"));
        }
        // SAFETY: prctl is async-signal-safe. PR_SET_PDEATHSIG (1) with SIGKILL (9): the emulator
        // must not outlive a crashed game. It dies with the thread that started it, so that has to
        // be one that stays: a chip may outlive the thread of the board it was first on.
        unsafe {
            use std::os::unix::process::CommandExt;
            cmd.pre_exec(|| {
                prctl(1, 9u64);
                Ok(())
            });
        }
        if caught {
            sandbox::arm(&mut cmd);
        }
        let started = spawn_from_lasting_thread(cmd);
        let watched = started.and_then(|mut child| match if caught { sandbox::watch(&child, cfg.id) } else { Ok(()) } {
            Ok(()) => Ok(child),
            Err(e) => {
                let _ = child.kill();
                let _ = child.wait();
                Err(e)
            }
        });
        let mut child = match watched {
            Err(_) if caught => {
                // An old kernel, or one with stricter settings.
                NO_SANDBOX.store(true, Ordering::Relaxed);
                return Self::start(model, cfg);
            }
            other => other?,
        };
        {
            let mut air = air::air();
            if air.home.ssid.is_empty() {
                (air.home.ssid, air.home.password, air.home.channel) = (cfg.ssid.clone(), cfg.password.clone(), 6);
            }
            let s: &mut Station = air.stations.entry(cfg.id).or_default();
            (s.net, s.mac, s.joined, s.own) = (net as u8, mac, None, None);
            s.ports = PORTS.iter().zip(ports).filter(|_| open).map(|(&(udp, port), own)| (udp, port, own)).collect();
        }
        let serial = Arc::new(Mutex::new(Vec::new()));
        let mut out = child.stdout.take().unwrap();
        let sink = serial.clone();
        std::thread::spawn(move || {
            let mut b = [0; 4096];
            while let Ok(n @ 1..) = out.read(&mut b) {
                let mut s = sink.lock().unwrap();
                s.extend_from_slice(&b[..n]);
                let extra = s.len().saturating_sub(1 << 20);
                s.drain(..extra);
            }
        });
        let (bus, control) = match connect(bus_port).and_then(|b| Ok((b, connect(ctl_port)?))) {
            Ok(both) => both,
            Err(e) => {
                let _ = child.kill();
                let _ = child.wait();
                return Err(e);
            }
        };
        let camera = cfg.camera.then(Camera::new);
        let mut chip = Self {
            stdin: child.stdin.take(),
            child,
            serial,
            bus,
            buf: Vec::new(),
            control: BufReader::new(control),
            gdb: None,
            wifi: None,
            next_air: 0,
            web_port,
            open,
            ip: format!("10.77.{net}.2"),
            now: 0,
            step_start: 0,
            next_regs: 0,
            regs_at: 0,
            told_port_2: false,
            powered: false,
            dead: false,
            pins: [PinState::default(); PINS],
            wired: Vec::new(),
            i2c: camera.iter().map(Camera::link).collect(),
            camera,
            pulses: Vec::new(),
            pulses_new: false,
            spi: Vec::new(),
            logic: Vec::new(),
            spares: Vec::new(),
            hard: 0,
            lines: Vec::new(),
            bus_port,
            uart_busy: 0,
            trace: Trace::default(),
            replaced: false,
            restarted: false,
            uploaded: None,
            model,
            cfg,
        };
        chip.register()?;
        chip.command("en low")?;
        // The debug port halts the chip when it connects; let it go again.
        let mut gdb = Gdb::new(connect(gdb_port)?)?;
        gdb.ask(&["?".into()]);
        chip.gdb = Some(gdb);
        chip.find_radio();
        if let Some(g) = &mut chip.gdb {
            g.go_on(Vec::new());
        }
        Ok(chip)
    }

    /// Takes over the radio of the firmware in flash, if it is known where its functions are. The
    /// chip has to be halted.
    fn find_radio(&mut self) {
        let Some(g) = &mut self.gdb else { return };
        if let Some(mut old) = self.wifi.take() {
            old.forget(g);
        }
        let list = std::fs::read_to_string(self.cfg.flash.with_extension("sym")).unwrap_or_default();
        let known = list.lines().filter_map(|l| {
            let (name, at) = l.split_once(' ')?;
            Some((name.to_string(), at.parse().ok()?))
        });
        self.wifi = Wifi::new(self.cfg.id, self.model.xtensa(), &self.cfg.ssid, &self.cfg.password, known.collect());
        if let Some(w) = &mut self.wifi {
            w.begin(g);
        }
    }

    /// Takes note of the program that the chip has from now on. True when that took a new emulator.
    fn begin_with(&mut self, names: &[u8], program: &[u8]) -> std::io::Result<bool> {
        std::fs::write(self.cfg.flash.with_extension("sym"), names)?;
        let file = self.cfg.flash.with_extension("elf");
        let ports = uses_wifi(Some(names)) != self.open;
        if !program.is_empty() || file.exists() || ports {
            // The emulator only looks for Bluetooth when it starts.
            if !program.is_empty() { std::fs::write(&file, program)? } else if file.exists() { std::fs::remove_file(&file)? };
            return self.restart().map(|_| true);
        }
        if self.halt() {
            self.find_radio();
            if let Some(g) = &mut self.gdb {
                g.go_on(Vec::new());
            }
        }
        Ok(false)
    }

    /// After a sketch restarted its chip: there may be another program in it than before.
    fn find_program(&mut self) {
        let Some(name) = self.program_in_flash() else { return };
        let note = self.cfg.flash.with_extension("runs");
        let before = std::fs::read_to_string(&note).unwrap_or_default();
        if before == name {
            return;
        }
        let read = |what: &str| std::fs::read(self.cfg.flash.with_extension(format!("{name}.{what}"))).ok();
        let (names, program) = (read("sym"), read("elf").unwrap_or_default());
        if names.is_none() && before.is_empty() {
            let _ = std::fs::write(&note, &name); // written by an older version of the game
            return;
        }
        let _ = std::fs::write(&note, &name);
        let names = names.unwrap_or_default();
        if !program.is_empty() || self.cfg.flash.with_extension("elf").exists() || uses_wifi(Some(&names)) != self.open {
            self.save(); // for the new emulator
        }
        let _ = self.begin_with(&names, &program);
    }

    /// The name of the program that the bootloader starts: the one of the two whose turn it is.
    fn program_in_flash(&mut self) -> Option<String> {
        let table = self.read_flash(0x8000, 0xC00)?;
        let mut turns = None;
        let mut apps = [None; 16];
        for e in table.chunks(32).take_while(|e| e[..2] == [0xAA, 0x50]) {
            let at = u32::from_le_bytes(e[4..8].try_into().unwrap());
            match (e[2], e[3]) {
                (0, n @ 0x10..=0x1F) => apps[n as usize - 0x10] = Some(at),
                (1, 0) => turns = Some(at),
                _ => {}
            }
        }
        let many = apps.iter().flatten().count() as u32;
        let data = self.read_flash(turns?, 0x2000)?;
        let turn = |at: usize| {
            let word = |i: usize| u32::from_le_bytes(data[at + i..at + i + 4].try_into().unwrap());
            // Its number, and what became of it: 3 and 4 are failures.
            (word(0) != u32::MAX && word(0) > 0 && !matches!(word(24), 3 | 4)).then(|| word(0))
        };
        let now = turn(0).max(turn(0x1000)).unwrap_or(1);
        let at = apps[((now - 1) % many.max(1)) as usize]?;
        let head = self.read_flash(at, 0xD0)?;
        name_of(&head)
    }

    fn read_flash(&mut self, at: u32, len: usize) -> Option<Vec<u8>> {
        let tmp = self.cfg.flash.with_extension("look");
        self.command(&format!("read-region {at:#x} {len:#x} {}", tmp.display())).ok()?;
        let data = std::fs::read(&tmp).ok().filter(|d| d.len() == len);
        let _ = std::fs::remove_file(&tmp);
        data
    }

    /// Only the names of the last few programs are kept: a chip has room for two.
    fn forget_old(&self, new: &str) {
        let (Some(dir), Some(stem)) = (self.cfg.flash.parent(), self.cfg.flash.file_stem()) else { return };
        let runs = std::fs::read_to_string(self.cfg.flash.with_extension("runs")).unwrap_or_default();
        let start = format!("{}.", stem.to_string_lossy());
        let mut old: Vec<_> = std::fs::read_dir(dir).into_iter().flatten().flatten().filter_map(|e| {
            let name = e.file_name().into_string().ok()?;
            let program = name.strip_prefix(&start)?.strip_suffix(".sym")?.to_string();
            (program != new && program != runs).then(|| (e.metadata().and_then(|m| m.modified()).ok(), program))
        }).collect();
        old.sort();
        for (_, program) in old.iter().rev().skip(2) {
            for what in ["sym", "elf"] {
                let _ = std::fs::remove_file(self.cfg.flash.with_extension(format!("{program}.{what}")));
            }
        }
    }

    /// Keeps the chip's radio up with what the game says about the air.
    fn tune(&mut self) {
        let Some(w) = &mut self.wifi else {
            // Uploaded by a version that didn't note where the functions are?
            if !self.cfg.flash.with_extension("sym").exists() {
                assume_home(self.cfg.id);
            }
            return;
        };
        if w.look(self.now)
            && self.halt()
            && let (Some(g), Some(w)) = (&mut self.gdb, &mut self.wifi)
        {
            w.prepare(g);
            g.go_on(Vec::new());
        }
    }

    /// Stops the chip, and says whether it stands now. If it had just come to one of the functions by
    /// itself, that is seen to first.
    fn halt(&mut self) -> bool {
        while let Some(g) = &mut self.gdb {
            let fine = match (g.halt(), &mut self.wifi) {
                (Some(Some(why)), Some(w)) => w.stopped(g, &why).is_some(),
                (Some(_), _) => return true,
                (None, _) => false,
            };
            if !fine {
                self.lose("it doesn't stop");
            }
        }
        false
    }

    /// Gives up the debug port: no more pin directions and no radio of the game's, but the chip still runs.
    fn lose(&mut self, why: &str) {
        eprintln!("chip {}: lost the emulator's debug port after {} ms, {why}", self.cfg.id, self.now / 1_000_000);
        (self.gdb, self.wifi) = (None, None);
    }

    /// Waits until there is something on the bus. Meanwhile the chip can stop at a function.
    fn wait(&mut self) {
        while let (Some(g), Some(w)) = (&mut self.gdb, &mut self.wifi) {
            let mut fds = [self.bus.as_raw_fd(), g.stream.as_raw_fd()].map(|fd| PollFd { fd, events: 1, got: 0 });
            // SAFETY: two descriptors that are open, for the time of the call.
            let n = unsafe { poll(fds.as_mut_ptr(), 2, 5000) };
            if n <= 0 || fds[0].got != 0 && fds[1].got == 0 {
                return;
            }
            let fine = match g.stopped() {
                Ok(None) => true,
                Ok(Some(why)) => w.stopped(g, &why).is_some(),
                Err(_) => false,
            };
            if !fine {
                self.lose("it makes no sense of a stop");
            }
        }
    }

    /// Goes on with a new emulator, that begins with what is in flash.
    fn restart(&mut self) -> std::io::Result<()> {
        let _ = self.child.kill();
        let _ = self.child.wait();
        bt::close(self.cfg.id);
        let mut new = Self::new(self.model, self.cfg.clone())?;
        std::mem::swap(self, &mut new);
        let mut old = new;
        old.replaced = true;
        let said = old.serial_take();
        self.serial.lock().unwrap().splice(0..0, said);
        self.trace.set(old.trace.on);
        for (p, o) in self.pins.iter_mut().zip(&old.pins) {
            (p.driven, p.millivolts) = (o.driven, o.millivolts);
        }
        self.wire_spi(std::mem::take(&mut old.spi), std::mem::take(&mut old.logic));
        self.wire_pulses(std::mem::take(&mut old.pulses));
        let lines = old.lines.iter().map(|l| l.link).collect();
        self.wire(&old.wired, std::mem::take(&mut old.i2c), lines);
        self.set_power(old.powered);
        Ok(())
    }

    fn command(&mut self, line: &str) -> std::io::Result<String> {
        writeln!(self.control.get_mut(), "{line}")?;
        let mut r = String::new();
        self.control.read_line(&mut r)?;
        let r = r.trim().to_string();
        if r.starts_with("err") { Err(std::io::Error::other(format!("{line}: {r}"))) } else { Ok(r) }
    }

    fn send(&mut self, m: Out) {
        self.dead |= self.bus.write_all(&framed(m)).is_err();
    }

    /// The next message from the emulator, without its topic.
    fn recv(&mut self) -> Option<Vec<u8>> {
        loop {
            if let Some(m) = next_message(&mut self.buf) {
                return Some(m);
            }
            self.wait();
            let mut b = [0; 65536];
            match self.bus.read(&mut b) {
                Ok(n @ 1..) => self.buf.extend_from_slice(&b[..n]),
                _ => {
                    self.dead = true;
                    return None;
                }
            }
        }
    }

    /// Announces the game as the holder of the clock and as every device wired to the chip.
    fn register(&mut self) -> std::io::Result<()> {
        let mask = self.wired.iter().fold(0u64, |m, &p| m | 1 << p);
        let (mut watch, mut edges) = (0u64, 0u64);
        for l in &self.logic {
            l.pins.iter().for_each(|p| watch |= 1 << p.0);
        }
        for l in &self.pulses {
            *if l.answer.is_some() { &mut watch } else { &mut edges } |= 1 << l.listen;
        }
        let mut reg = Out::new()
            .int(1, 1)
            .bytes(2, b"homehacker")
            .msg(3, Out::new().msg(23, Out::new()))
            .msg(3, Out::new().msg(1, Out::new().int(2, watch).int(3, mask).int(4, edges)));
        if let Some(c) = &self.camera {
            reg = reg.msg(3, Out::new().msg(18, c.claim()));
        }
        for l in &self.i2c {
            let c = Out::new().int(1, l.addr as u64).int(2, l.scl as u64).int(3, l.sda as u64);
            reg = reg.msg(3, Out::new().msg(2, c));
        }
        let lines = self.lines.iter().filter_map(|l| l.pads).fold(0u64, |m, (_, tx)| m | 1 << tx);
        let mut free = self.model.hidden().iter().copied().filter(|p| (mask | lines) >> p & 1 == 0);
        self.spares.clear();
        let mut buses: Vec<u8> = Vec::new();
        for l in &self.spi {
            let hard = l.select.filter(|p| self.hard >> p & 1 == 1);
            let select = if buses.contains(&l.clock) && hard.is_none() { None } else { hard.or_else(|| free.next()) };
            let Some(select) = select else { continue };
            if hard.is_none() {
                buses.push(l.clock);
                self.spares.push(select);
            }
            let mut c = Out::new().int(1, select as u64).int(2, l.clock as u64);
            if let Some(p) = l.to_device {
                c = c.int(3, p as u64);
            }
            reg = reg.msg(3, Out::new().msg(3, c));
        }
        for &p in &self.wired {
            if self.model.has_adc(p) {
                reg = reg.msg(3, Out::new().msg(5, Out::new().int(1, p as u64)));
            }
        }
        if let Some((to_chip, tx)) = self.first_pads() {
            let c = Out::new().int(1, tx as u64).int(2, to_chip as u64);
            reg = reg.msg(3, Out::new().msg(4, c));
        }
        self.send(Out::new().msg(4, reg));
        while let Some(m) = self.recv() {
            if let Some((_, v)) = Fields(&m).find(|(f, _)| *f == 5) {
                let ack = v.bytes();
                if pb::int(ack, 5) == 0 {
                    let why = String::from_utf8_lossy(pb::bytes(ack, 6)).into_owned();
                    return Err(std::io::Error::other(why));
                }
                let levels = pb::int(ack, 7);
                for (i, p) in self.pins.iter_mut().enumerate() {
                    p.level = levels >> i & 1 == 1;
                }
                // The chip now stands still until it is given time, and says so once unasked.
                while let Some(m) = self.recv() {
                    if self.on_message(&m) {
                        return Ok(());
                    }
                }
                break;
            }
        }
        Err(std::io::Error::other("the emulator closed the connection"))
    }

    fn on_message(&mut self, m: &[u8]) -> bool {
        let t = pb::int(m, 1);
        for (field, v) in Fields(m) {
            match field {
                3 => {
                    let (pin, level) = (pb::int(v.bytes(), 1) as usize, pb::int(v.bytes(), 2) != 0);
                    self.on_level(pin, level, t);
                }
                15 => self.on_edges(v.bytes(), t),
                7 => self.on_bus(v.bytes(), t),
                9 => {
                    self.on_reset();
                    self.restarted = !self.uploaded.take().is_some_and(|t| t.elapsed() < Duration::from_millis(500));
                }
                10 => {
                    let data = pb::bytes(v.bytes(), 2);
                    if let Some(l) = self.lines.first_mut() {
                        if let Some((_, pin)) = l.pads {
                            self.trace.serial(t, pin, data);
                        }
                        l.out.extend(data);
                    }
                }
                12 => {
                    let b = v.bytes();
                    if let Some(p) = self.pins.get_mut(pb::int(b, 1) as usize) {
                        p.pwm = (pb::int(b, 2), pb::int(b, 3));
                    }
                }
                32 => {
                    if let Some(c) = &mut self.camera {
                        c.on_format(v.bytes());
                    }
                }
                41 => {
                    self.now = t;
                    return true;
                }
                _ => {}
            }
        }
        false
    }

    fn on_level(&mut self, pin: usize, level: bool, t: u64) {
        let step_start = self.step_start;
        let Some(p) = self.pins.get_mut(pin) else { return };
        if p.level == level {
            return;
        }
        if p.level {
            p.high += t.saturating_sub(p.since.max(step_start));
            p.pulse = t.saturating_sub(p.rise);
        } else {
            p.period = t.saturating_sub(p.rise);
            p.rise = t;
        }
        p.level = level;
        p.since = t;
        if p.pwm.0 == 0 {
            self.trace.own(t, pin as u8, Some(level));
        }
        self.show_edge(pin as u8, level, t);
        LogicLink::show(&self.logic, pin as u8, level);
        let p = &mut self.pins[pin];
        let known = p.mode == PinMode::Output;
        // A chip reading back its own output sees the pad, so the game's drive has to follow it. But a
        // wire that a device talks back on goes up by itself when the chip lets go of it.
        let shared = self.pulses.iter().any(|l| l.listen == pin as u8 && l.answer == Some(pin as u8));
        if known && !shared && p.driven.is_some_and(|d| d != level) {
            p.driven = Some(level);
            self.drive(pin as u8, level);
        }
        if !known && self.wired.contains(&(pin as u8)) {
            self.next_regs = self.next_regs.min(self.now + 2_000_000);
        }
    }

    /// Lets the devices on a pin know that it changed, and plays what they answer.
    fn show_edge(&mut self, pin: u8, level: bool, t: u64) {
        for i in 0..self.pulses.len() {
            let l = &self.pulses[i];
            let (true, Some(answer)) = (l.listen == pin, l.answer) else { continue };
            let reply = l.slot.lock().unwrap().edge(t, level);
            if let Some(r) = reply {
                let widths = r.widths.iter().fold(Out::new(), |o, &w| o.raw(w as u64));
                let end = r.first ^ (r.widths.len() % 2 == 1);
                let m = Out::new().int(1, answer as u64).int(2, r.first as u64).bytes(3, &widths.0);
                self.send(Out::new().int(1, t + r.after as u64).msg(14, m));
                self.pins[answer as usize].driven = Some(end);
                let (mut at, mut level) = (t + r.after as u64, r.first);
                for w in r.widths.iter().chain(&[0]) {
                    self.trace.device(at, answer, Some(level));
                    at += *w as u64;
                    level = !level;
                }
                self.trace.device(at, answer, None);
            }
        }
    }

    /// A run of edges of a pin with an LED strip on it.
    fn on_edges(&mut self, m: &[u8], mut t: u64) {
        let pin = pb::int(m, 1) as u8;
        let mut level = pb::int(m, 2) != 0;
        let Some(l) = self.pulses.iter().find(|l| l.listen == pin && l.answer.is_none()) else { return };
        let mut s = l.slot.lock().unwrap();
        s.edge(t, level);
        self.trace.own(t, pin, Some(level));
        for w in pb::packed(pb::bytes(m, 3)) {
            t += w;
            level = !level;
            s.edge(t, level);
            self.trace.own(t, pin, Some(level));
        }
        drop(s);
        if let Some(p) = self.pins.get_mut(pin as usize) {
            p.level = level;
            p.since = t;
        }
    }

    fn drive(&mut self, pin: u8, level: bool) {
        let d = Out::new().int(1, pin as u64).int(2, level as u64);
        self.send(Out::new().int(1, self.now).msg(6, d));
    }

    fn on_reset(&mut self) {
        self.now = 0;
        self.step_start = 0;
        self.next_regs = 30_000_000;
        self.regs_at = 0;
        self.told_port_2 = false;
        self.uart_busy = 0;
        self.next_air = 0;
        self.trace.clear();
        self.lines.iter_mut().for_each(|l| l.out.clear());
        bt::bluetooth().silence(self.cfg.id);
        if let Some(w) = &mut self.wifi {
            w.restart();
        } else if let Some(s) = air::air().stations.get_mut(&self.cfg.id) {
            s.joined = None;
        }
        for p in &mut self.pins {
            let kept = (p.driven, p.millivolts);
            *p = PinState { level: true, driven: kept.0, millivolts: kept.1, ..Default::default() };
        }
    }

    fn on_bus(&mut self, req: &[u8], t: u64) {
        let id = pb::int(req, 1);
        for (op, v) in Fields(req) {
            let body = v.bytes();
            let mut reply = Out::new().int(1, id);
            match op {
                2 => {
                    let addr = pb::int(body, 2) as u8;
                    let link = self.i2c.iter().find(|l| l.addr == addr).cloned();
                    let on = link.as_ref().or(self.i2c.first()).map(|l| (l.scl, l.sda));
                    let answer = link.and_then(|l| {
                        let mut s = l.slot.lock().unwrap();
                        s.alive.then(|| i2c_transaction(&mut *s.dev, body))
                    });
                    if self.trace.on
                        && let Some((scl, sda)) = on
                    {
                        self.draw_i2c(t, scl, sda, body, answer.as_deref());
                    }
                    if let Some(data) = answer {
                        reply = reply.int(2, 1).bytes(3, &data);
                    }
                    reply = reply.int(4, 1);
                }
                3 => {
                    let back = self.on_spi(body, t);
                    if pb::int(body, 4) == 0 {
                        continue;
                    }
                    reply = reply.int(2, 1).bytes(3, &back).int(4, 2);
                }
                4 => reply = reply.int(4, 3),
                _ => continue,
            }
            self.send(Out::new().int(1, t).msg(8, reply));
        }
    }

    /// A transfer on the SPI bus. Gives what came back, if the chip listens.
    fn on_spi(&mut self, m: &[u8], t: u64) -> Vec<u8> {
        let (levels, want) = (pb::int(m, 5), pb::int(m, 4) as usize);
        let line = pb::packed(pb::bytes(m, 13)).first().copied().filter(|&p| p < PINS as u64).map(|p| p as u8);
        let on = |l: &SpiLink| line.is_none() || l.to_device == line;
        let of_bus = self.spi.iter().find(|l| on(l)).map(|l| (l.clock, l.to_device));
        let back = self.spi.iter().filter(|l| on(l)).find_map(|l| l.to_chip);
        // Of a select line that the SPI block drives itself, nobody sees the edges.
        let hard = |on: bool| {
            let of = |l: &&SpiLink| l.select.is_some_and(|p| (self.hard & !levels) >> p & 1 == 1);
            self.spi.iter().filter(of).for_each(|l| l.slot.lock().unwrap().dev.select(on));
        };
        hard(true);
        // The game's devices take the first bit on the wire as the highest one.
        let turn = |b: u8| if pb::int(m, 11) != 0 { b.reverse_bits() } else { b };
        let mut put = |b: u8| {
            let got = SpiLink::pass(&self.spi, b, |p| levels >> p & 1 == 1, on);
            if let Some((clock, out)) = of_bus {
                self.trace.spi(t, clock, out.map(|p| (p, b)), back.map(|p| (p, got)));
            }
            got
        };
        for phase in [6, 7] {
            pb::bytes(pb::bytes(m, phase), 3).iter().for_each(|&b| { put(turn(b)); });
        }
        // Both ways at once, unless the chip first sends and then listens.
        let mut back: Vec<u8> = pb::bytes(m, 3).iter().map(|&b| turn(put(turn(b)))).collect();
        if back.len() < want {
            back = (0..want).map(|_| put(0xFF)).collect();
        }
        hard(false);
        back.truncate(want);
        back
    }

    /// Draws the bits of an I2C transaction. All devices are taken to be on the same two pins.
    fn draw_i2c(&mut self, t: u64, scl: u8, sda: u8, body: &[u8], read: Option<&[u8]>) {
        let (addr, write, len) = (pb::int(body, 2) as u8, pb::bytes(body, 3), pb::int(body, 4));
        let first = pb::int(body, 5) == 0;
        let (w, ok) = (&mut self.trace, read.is_some());
        if first && (!write.is_empty() || len == 0) {
            w.i2c_start(t, scl, sda);
            w.i2c_byte(t, scl, sda, addr << 1, ok);
            for &b in if ok { write } else { &[] } {
                w.i2c_byte(t, scl, sda, b, true);
            }
        }
        if first && len > 0 && (ok || write.is_empty()) {
            w.i2c_start(t, scl, sda);
            w.i2c_byte(t, scl, sda, addr << 1 | 1, ok);
        }
        let data = read.unwrap_or_default();
        for (i, &b) in data.iter().enumerate() {
            w.i2c_byte(t, scl, sda, b, i + 1 < data.len());
        }
        w.i2c_stop(t, scl, sda);
    }

    fn read_words(&mut self, addr: u32, words: usize) -> Option<Vec<u32>> {
        let bytes = self.gdb.as_mut()?.read(addr, words * 4)?;
        Some(bytes.chunks_exact(4).map(|c| u32::from_le_bytes(c.try_into().unwrap())).collect())
    }

    /// Reads which pins the firmware drives and which pulls it has on. The bus protocol doesn't
    /// say: an input looks like an output that is high.
    fn read_registers(&mut self) {
        if !self.halt() {
            return;
        }
        let modes = match self.model {
            Model::Esp32 => self.esp32_modes(),
            _ => self.newer_modes(),
        };
        (0..self.lines.len()).for_each(|i| self.route_uart(i));
        let hard = self.hard_selects();
        self.hold_spares();
        if let Some(g) = &mut self.gdb {
            g.go_on(Vec::new());
        }
        if let Some(modes) = modes {
            for (p, m) in self.pins.iter_mut().zip(modes) {
                p.mode = m;
            }
            self.regs_at = self.now;
        }
        let hard = hard.unwrap_or(self.hard);
        if hard != self.hard {
            self.hard = hard;
            self.reconnect();
        }
    }

    /// Makes the chip hold its spare select lines low.
    fn hold_spares(&mut self) {
        let (base, io_mux) = self.model.blocks();
        for p in self.spares.clone() {
            let esp32 = self.model == Model::Esp32;
            let base = if esp32 { 0x3FF4_4000 } else { base };
            let enable = if p < 32 { base + 0x20 } else { base + 0x2C };
            let Some(on) = self.read_words(enable, 1) else { return };
            let bit = 1 << (p % 32);
            if on[0] & bit == 0 {
                let (mux, gpio) = if esp32 { (0x3FF4_9000 + ESP32_MUX[p as usize] as u32, 2) } else { (io_mux + 4 * p as u32, 1) };
                if let Some(m) = self.read_words(mux, 1) {
                    self.write_word(mux, m[0] & !(7 << 12) | gpio << 12);
                }
                self.write_word(enable, on[0] | bit);
            }
        }
    }

    /// Which select lines of the SPI devices the chip's SPI block drives, not the sketch.
    fn hard_selects(&mut self) -> Option<u64> {
        let (base, io_mux) = self.model.blocks();
        let mut hard = 0;
        for p in self.spi.iter().filter_map(|l| l.select).collect::<Vec<_>>() {
            // Through the matrix, or by the pad's own function.
            let (sel, mux, spi, signals): (u32, u32, u32, &[u32]) = match self.model {
                Model::Esp32 => (0x3FF4_4530, 0x3FF4_9000 + ESP32_MUX[p as usize] as u32, 1, &[11, 61, 62, 68, 69, 70]),
                Model::Esp32S3 => (base + 0x554, io_mux + 4 * p as u32, 4, &[110, 111, 112, 113, 114, 115, 71, 72, 73]),
                _ => (base + 0x554, io_mux + 4 * p as u32, 2, &[68, 69, 70, 71, 72, 73]),
            };
            let own_pad = match self.model {
                Model::Esp32 => matches!(p, 5 | 15),
                Model::Esp32C6 => p == 16,
                _ => p == 10,
            };
            let signal = self.read_words(sel + 4 * p as u32, 1)?[0] & 0x1FF;
            if signals.contains(&signal) || own_pad && self.read_words(mux, 1)?[0] >> 12 & 7 == spi {
                hard |= 1 << p;
            }
        }
        Some(hard)
    }

    fn write_word(&mut self, addr: u32, v: u32) {
        if let Some(g) = &mut self.gdb {
            g.write(addr, &v.to_le_bytes());
        }
    }

    /// Claims are fixed at registration, so new wiring needs another one. On the same connection:
    /// without one, the chip's clock would run on by itself.
    fn reconnect(&mut self) {
        for p in &mut self.pins {
            p.driven = None;
            p.millivolts = None;
            p.pwm = (0, 0);
        }
        self.dead |= self.register().is_err();
        self.next_regs = self.now;
    }

    /// The pads of a serial device. The emulator wants one for each direction, so a device that
    /// only talks is given a pad nothing is attached to.
    fn uart_pads(&self, i: usize) -> Option<(u8, u8)> {
        let u = self.lines[i].link;
        let taken = self.lines.iter().enumerate().filter(|(j, _)| *j != i).filter_map(|(_, l)| Some(l.pads?.1)).fold(0, |m, p| m | 1u64 << p);
        let ok = |p: u8| {
            let (tx, rx) = self.model.console_pads();
            let console = !self.cfg.own_usb && (p == tx || p == rx);
            p != u.to_chip && (u.free & !self.uart_busy & !taken) >> p & 1 == 1 && !console && !self.model.reserved(p)
        };
        let kept = self.lines[i].pads.map(|(_, tx)| tx).filter(|&p| ok(p)); // no new connection without need
        let top = match self.model {
            Model::Esp32 | Model::Esp32C6 => 24,
            Model::Esp32C3 => 11,
            Model::Esp32S3 => 22,
        };
        // With every pin in use it is one that no board brings out.
        let secret = || {
            let used = taken | self.uart_busy | self.spares.iter().fold(0, |m, p| m | 1 << p);
            self.model.hidden().iter().rev().copied().find(|p| used >> p & 1 == 0)
        };
        let kept = kept.or_else(|| self.lines[i].pads.map(|(_, tx)| tx).filter(|&p| self.model.reserved(p)));
        let tx = u.from_chip.or(kept).or_else(|| (0..top).rev().find(|&p| ok(p))).or_else(secret)?;
        Some((u.to_chip, tx))
    }

    /// The emulator connects a serial device only to a port that has both of its pads routed, but
    /// a sketch that just listens routes one. A wire wouldn't care, so when the firmware listens
    /// on the device's pad, send that port's output to the other pad named in the claim.
    fn route_uart(&mut self, i: usize) {
        let Some((to_chip, spare)) = self.lines[i].pads else { return };
        // Input selectors, the bit that says "through the matrix", output selectors, IO_MUX, and
        // for each port its signal number and the pad it has without the matrix.
        let (base, io_mux) = self.model.blocks();
        let own_mux = io_mux + 4 * spare as u32;
        let (ins, outs) = (base + 0x154, base + 0x554);
        let (ins, via, outs, mux, gpio, ports): (u32, u32, u32, u32, u32, &[(u32, u8)]) = match self.model {
            Model::Esp32C3 => (ins, 6, outs, own_mux, 1, &[(6, 20), (9, 255)]),
            Model::Esp32C6 => (ins, 7, outs, own_mux, 1, &[(6, 17), (9, 255)]),
            Model::Esp32S3 => (ins, 7, outs, own_mux, 1, &[(12, 44), (15, 18), (18, 255)]),
            Model::Esp32 => {
                let mux = 0x3FF4_9000 + ESP32_MUX[spare as usize] as u32;
                (0x3FF4_4130, 7, 0x3FF4_4530, mux, 2, &[(17, 255), (ESP32_PORT_2, 16)])
            }
        };
        for &(signal, own) in ports {
            let Some(sel) = self.read_words(ins + 4 * signal, 1) else { return };
            let pad = if sel[0] >> via & 1 == 1 { (sel[0] & 0x3F) as u8 } else { own };
            if pad != to_chip {
                continue;
            }
            if self.model == Model::Esp32 && signal == ESP32_PORT_2 {
                // Pin 16 is the port's own pad only while its IO_MUX function says U2RXD (4).
                let own_mux = 0x3FF4_9000 + ESP32_MUX[own as usize] as u32;
                let on = sel[0] >> via & 1 == 1
                    || self.read_words(own_mux, 1).is_some_and(|m| m[0] >> 12 & 7 == 4);
                if on && !self.told_port_2 {
                    self.told_port_2 = true;
                    self.serial.lock().unwrap().extend_from_slice(PORT_2_NOTE);
                }
                continue;
            }
            let at = outs + 4 * spare as u32;
            let Some(now) = self.read_words(at, 1).map(|v| v[0] & 0x1FF) else { return };
            let plain = if matches!(self.model, Model::Esp32 | Model::Esp32S3) { 0x100 } else { 0x80 };
            if now == signal {
                return;
            }
            if now != plain || self.pins[spare as usize].mode == PinMode::Output {
                self.uart_busy |= 1 << spare; // the sketch uses it; run() moves to another
                return;
            }
            self.write_word(at, signal);
            if let Some(m) = self.read_words(mux, 1) {
                self.write_word(mux, m[0] & !(7 << 12) | gpio << 12);
            }
            return;
        }
    }

    /// Gives every serial device its pads, and announces the new ones that have a connection of
    /// their own. When there are none to give, `must` takes the old ones away.
    fn place_lines(&mut self, must: bool) {
        for i in 0..self.lines.len() {
            let pads = self.uart_pads(i);
            if pads == self.lines[i].pads || pads.is_none() && !must {
                continue;
            }
            self.lines[i].pads = pads;
            if i > 0 {
                self.dead |= self.lines[i].claim(self.bus_port).is_err();
            }
        }
    }

    fn first_pads(&self) -> Option<(u8, u8)> {
        self.lines.first().and_then(|l| l.pads)
    }

    fn newer_modes(&mut self) -> Option<Vec<PinMode>> {
        // GPIO_ENABLE (0x20), GPIO_ENABLE1 (0x2C) and GPIO_PINn (0x74 + 4n), then IO_MUX.
        let (base, io_mux) = self.model.blocks();
        let n = self.model.pads();
        let gpio = self.read_words(base + 0x20, 21 + n)?;
        let mux = self.read_words(io_mux, n)?;
        let enable = gpio[0] as u64 | if n > 32 { (gpio[3] as u64) << 32 } else { 0 };
        Some(
            (0..n)
                .map(|n| {
                    let out = enable >> n & 1 == 1;
                    mode(out, gpio[21 + n] >> 2 & 1 == 1, mux[n] >> 8 & 1 == 1, mux[n] >> 7 & 1 == 1)
                })
                .collect(),
        )
    }

    fn esp32_modes(&mut self) -> Option<Vec<PinMode>> {
        // GPIO_ENABLE (0x20), GPIO_ENABLE1 (0x2C), GPIO_PINn (0x88 + 4n), IO_MUX, RTC pads.
        let gpio = self.read_words(0x3FF4_4020, 26 + 40)?;
        let mux = self.read_words(0x3FF4_9000, 0x94 / 4)?;
        let rtc = self.read_words(0x3FF4_8484, 15)?;
        let enable = gpio[0] as u64 | (gpio[3] as u64) << 32;
        Some(
            (0..40usize)
                .map(|n| {
                    let m = if ESP32_MUX[n] == 0 { 0 } else { mux[ESP32_MUX[n] as usize / 4] };
                    let (mut up, mut down) = (m >> 8 & 1 == 1, m >> 7 & 1 == 1);
                    if n >= 34 {
                        (up, down) = (false, false); // input-only pads have no pulls
                    } else if let Some(&(_, at, bit)) = ESP32_RTC.iter().find(|r| r.0 as usize == n) {
                        up = rtc[at / 4] >> bit & 1 == 1;
                        down = rtc[at / 4] >> (bit + 1) & 1 == 1;
                    }
                    mode(enable >> n & 1 == 1, gpio[26 + n] >> 2 & 1 == 1, up, down)
                })
                .collect(),
        )
    }
}

fn mode(out: bool, open_drain: bool, up: bool, down: bool) -> PinMode {
    match (out, open_drain, up, down) {
        (true, true, ..) => PinMode::OpenDrain,
        (true, ..) => PinMode::Output,
        (_, _, true, _) => PinMode::PullUp,
        (_, _, _, true) => PinMode::PullDown,
        _ => PinMode::Input,
    }
}

fn i2c_transaction(dev: &mut dyn crate::devices::I2cDevice, body: &[u8]) -> Vec<u8> {
    let (write, len) = (pb::bytes(body, 3), pb::int(body, 4));
    if pb::int(body, 5) == 0 {
        if !write.is_empty() || len == 0 {
            dev.start(false);
            for &b in write {
                dev.write(b);
            }
        }
        if len > 0 {
            dev.start(true);
        }
    }
    let data = (0..len).map(|_| dev.read()).collect();
    if len == 0 {
        dev.stop();
    }
    data
}

impl Drop for EspChip {
    fn drop(&mut self) {
        if self.replaced {
            return;
        }
        self.save();
        let _ = self.child.kill();
        let _ = self.child.wait();
        bt::close(self.cfg.id);
        air::air().stations.remove(&self.cfg.id);
    }
}

impl Mcu for EspChip {
    fn run(&mut self, ns: u64) {
        if !self.powered || self.dead {
            return;
        }
        if std::mem::take(&mut self.restarted) {
            self.find_program();
        }
        if self.now >= self.next_regs {
            self.read_registers();
            let first = self.first_pads();
            self.place_lines(false);
            if self.first_pads() != first {
                self.reconnect();
            }
            self.next_regs = self.now + REG_PERIOD_NS;
        }
        if self.now >= self.next_air {
            self.next_air = self.now + AIR_PERIOD_NS;
            self.tune();
        }
        self.step_start = self.now;
        for p in &mut self.pins {
            p.high = 0;
        }
        let mut left = ns;
        while left > 0 && !self.dead {
            let part = self.pulses.iter().map(|l| l.slot.lock().unwrap().dev.hurry(self.now)).fold(left, u64::min);
            left -= part;
            if let Some(f) = self.camera.as_mut().and_then(|c| c.frame(self.now)) {
                self.send(Out::new().msg(33, f));
            }
            self.send(Out::new().msg(40, Out::new().int(1, part)));
            while let Some(m) = self.recv() {
                if self.on_message(&m) {
                    break;
                }
            }
        }
        let (now, start) = (self.now, self.step_start);
        for p in &mut self.pins {
            if p.level {
                p.high += now.saturating_sub(p.since.max(start));
            }
        }
    }

    fn pin(&self, gpio: u8) -> Pin {
        let Some(p) = self.pins.get(gpio as usize) else { return Pin::default() };
        let span = (self.now - self.step_start).max(1) as f64;
        let mut pin = Pin { mode: p.mode, level: p.level, ..Default::default() };
        if p.pwm.0 > 0 {
            pin.duty = p.pwm.1 as f64 / p.pwm.0 as f64;
            pin.pulse_us = p.pwm.1 as f64 / 1000.0;
            pin.period_us = p.pwm.0 as f64 / 1000.0;
        } else {
            pin.duty = (p.high as f64 / span).min(1.0);
            if p.period > 0 && self.now - p.since < p.period * 2 {
                pin.pulse_us = p.pulse as f64 / 1000.0;
                pin.period_us = p.period as f64 / 1000.0;
            }
        }
        pin
    }

    fn pad(&self, gpio: u8) -> Option<bool> {
        let p = self.pins.get(gpio as usize)?;
        if p.pwm.0 > 0 {
            return Some(self.now % p.pwm.0 < p.pwm.1);
        }
        // An input shows as an output that is high. A pin that moved since the registers were read
        // is taken for an output.
        (p.mode == PinMode::Output || !p.level || p.since > self.regs_at).then_some(p.level)
    }

    fn trace(&mut self, on: bool) {
        self.trace.set(on);
    }

    fn edges(&mut self) -> Vec<Edge> {
        let start = self.step_start;
        for gpio in 0..PINS as u8 {
            let (period, high) = self.pins[gpio as usize].pwm;
            // Over a megahertz it would be a blur on any picture.
            if period < 1000 || high == 0 || high >= period || !self.trace.on {
                continue;
            }
            let mut t = start / period * period;
            while t < self.now {
                for (at, level) in [(t, true), (t + high, false)] {
                    if at >= start && at < self.now {
                        self.trace.own(at, gpio, Some(level));
                    }
                }
                t += period;
            }
        }
        let mut out = self.trace.take(self.now);
        out.iter_mut().for_each(|e| e.at = e.at.saturating_sub(start));
        out
    }

    fn pulse_in(&mut self, gpio: u8, ns: u32) {
        if self.powered && !self.dead {
            let widths = Out::new().raw(ns as u64);
            let m = Out::new().int(1, gpio as u64).int(2, 1).bytes(3, &widths.0);
            self.send(Out::new().int(1, self.now).msg(14, m));
            self.pins[gpio as usize].driven = Some(false);
        }
    }

    fn set_volts(&mut self, gpio: u8, volts: f64) {
        let Some(&p) = self.pins.get(gpio as usize) else { return };
        if !self.powered || p.mode == PinMode::Output {
            return;
        }
        // Input thresholds from the datasheets: 0.25 and 0.75 of the 3.3 V supply.
        let level = if volts > 2.0 {
            true
        } else if volts < 1.2 {
            false
        } else {
            p.driven.unwrap_or(false)
        };
        // What the game drives hides what the chip does on the same pad, and a transfer on the SPI
        // bus comes with the levels of the pads. So lines that only the chip drives are left alone.
        let told = self.spi.iter().any(|l| [l.select, l.data].contains(&Some(gpio)));
        // Nor does the voltage say anything while the chip itself pulls at a device's line.
        let pulls = !p.level || p.since + 2_000_000 > self.now;
        let told = told || pulls && self.pulses.iter().any(|l| l.listen == gpio && l.answer == Some(gpio));
        if p.driven != Some(level) && !told {
            self.pins[gpio as usize].driven = Some(level);
            self.drive(gpio, level);
        }
        let mv = (volts.clamp(0.0, 3.3) * 1000.0).round() as u32;
        if self.model.has_adc(gpio) && p.millivolts.is_none_or(|old| old.abs_diff(mv) > 1) {
            self.pins[gpio as usize].millivolts = Some(mv);
            let d = Out::new().int(1, gpio as u64).int(2, mv as u64);
            self.send(Out::new().int(1, self.now).msg(13, d));
        }
    }

    fn set_power(&mut self, on: bool) {
        if on == self.powered {
            return;
        }
        self.powered = on;
        if let Some(c) = &mut self.camera {
            c.power_on();
        }
        // It takes longer than this to start, so there is nothing new to keep. A board that starves
        // can go on and off many times a second.
        let ran = self.now > 100_000_000;
        self.dead |= self.command(if on { "en high" } else { "en low" }).is_err();
        self.on_reset();
        if !on {
            self.pins = [PinState::default(); PINS];
            if ran {
                self.save();
            }
        }
    }

    fn set_supply(&mut self, _volts: f64) {}

    fn reset(&mut self) {
        if self.powered {
            self.dead |= self.command("reset").is_err();
            self.on_reset();
        }
    }

    fn wire(&mut self, pins: &[u8], i2c: Vec<I2cLink>, uarts: Vec<UartLink>) {
        let pins: Vec<u8> = pins.iter().copied().filter(|&p| !self.model.reserved(p)).collect();
        let i2c: Vec<I2cLink> = self.camera.iter().map(Camera::link).chain(i2c).collect();
        let key = |v: &[I2cLink]| -> Vec<(u8, u8, u8)> {
            let mut k: Vec<_> = v.iter().map(|l| (l.addr, l.scl, l.sda)).collect();
            k.sort();
            k
        };
        // Each serial device keeps the pads it had, as far as they are still free.
        let first = self.first_pads();
        let on = |l: &UartLink| (l.to_chip, l.from_chip);
        let mut old = std::mem::take(&mut self.lines);
        for (i, link) in uarts.into_iter().enumerate() {
            let known = old.iter().position(|l| on(&l.link) == on(&link) && l.own.is_some() == (i > 0));
            let new = Line { link, pads: None, own: None, buf: Vec::new(), out: Vec::new() };
            self.lines.push(known.map_or(new, |k| Line { link, ..old.swap_remove(k) }));
        }
        self.place_lines(true);
        let same = !std::mem::take(&mut self.pulses_new) && pins == self.wired && key(&i2c) == key(&self.i2c) && self.first_pads() == first;
        // Two devices at one address can't both be claimed; the first one answers.
        let mut seen = BTreeMap::new();
        for l in i2c {
            seen.entry(l.addr).or_insert(l);
        }
        self.i2c = seen.into_values().collect();
        if same || self.dead {
            return;
        }
        self.wired = pins;
        self.reconnect();
    }

    fn wire_spi(&mut self, links: Vec<SpiLink>, logic: Vec<LogicLink>) {
        let ok = |p: u8| p < self.model.pads() as u8 && !self.model.reserved(p);
        let links: Vec<SpiLink> = links.into_iter().filter(|l| ok(l.clock) && l.select.is_none_or(ok)).collect();
        let old: Vec<_> = self.spi.iter().map(|l| l.key()).collect();
        let pins = |v: &[LogicLink]| -> Vec<Vec<(u8, usize)>> { v.iter().map(|l| l.pins.clone()).collect() };
        self.pulses_new |= !links.iter().map(|l| l.key()).eq(old) || pins(&logic) != pins(&self.logic);
        (self.spi, self.logic) = (links, logic);
    }

    fn wire_pulses(&mut self, links: Vec<PulseLink>) {
        let max = self.model.pads() as u8;
        let ok = |p: u8| p < max && !self.model.reserved(p);
        let links: Vec<PulseLink> =
            links.into_iter().filter(|l| ok(l.listen) && l.answer.is_none_or(ok)).collect();
        let key = |v: &[PulseLink]| -> Vec<(u8, Option<u8>)> { v.iter().map(|l| (l.listen, l.answer)).collect() };
        self.pulses_new |= key(&links) != key(&self.pulses);
        self.pulses = links;
    }

    fn flash(&mut self, parts: &[FlashPart]) -> Result<(), String> {
        let tmp = self.cfg.flash.with_extension("part");
        let extra = |what: u32| parts.iter().find(|p| p.0 == what).map(|p| p.1.clone()).unwrap_or_default();
        let (names, program) = (extra(SYMBOLS), extra(PROGRAM));
        for (at, data) in parts.iter().filter(|p| p.0 < PROGRAM) {
            if *at as usize + data.len() > self.cfg.flash_mb << 20 {
                return Err("the image does not fit in the flash".into());
            }
            std::fs::write(&tmp, data).map_err(|e| e.to_string())?;
            self.command(&format!("write-region {at:#x} {}", tmp.display()))
                .map_err(|e| e.to_string())?;
        }
        let _ = std::fs::remove_file(&tmp);
        self.save();
        self.remember(parts);
        if let Some(name) = named(parts) {
            let _ = std::fs::write(self.cfg.flash.with_extension("runs"), name);
        }
        if !self.begin_with(&names, &program).map_err(|e| e.to_string())? {
            self.uploaded = Some(Instant::now());
            self.reset();
        }
        Ok(())
    }

    fn remember(&mut self, parts: &[FlashPart]) {
        let Some(name) = named(parts) else { return };
        let extra = |what: u32| parts.iter().find(|p| p.0 == what).map(|p| &p.1[..]).unwrap_or_default();
        let file = |what: &str| self.cfg.flash.with_extension(format!("{name}.{what}"));
        let _ = std::fs::write(file("sym"), extra(SYMBOLS));
        if !extra(PROGRAM).is_empty() {
            let _ = std::fs::write(file("elf"), extra(PROGRAM));
        }
        self.forget_old(&name);
    }

    fn serial_take(&mut self) -> Vec<u8> {
        std::mem::take(&mut self.serial.lock().unwrap())
    }

    fn serial_send(&mut self, data: &[u8]) {
        if let Some(s) = &mut self.stdin {
            let _ = s.write_all(data).and_then(|_| s.flush());
        }
    }

    fn uart_feed(&mut self, line: usize, data: &[u8]) {
        let (Some(l), true) = (self.lines.get_mut(line), self.powered) else { return };
        let Some((pin, _)) = l.pads else { return };
        self.trace.serial(self.now, pin, data);
        let m = Out::new().int(1, self.now).msg(11, Out::new().bytes(1, data));
        match &mut l.own {
            Some(bus) => self.dead |= bus.write_all(&framed(m)).is_err(),
            None => self.send(m),
        }
    }

    fn uart_take(&mut self, line: usize) -> Vec<u8> {
        let Some(l) = self.lines.get_mut(line) else { return Vec::new() };
        l.listen();
        if let (Some((_, pin)), true) = (l.pads, l.own.is_some()) {
            self.trace.serial(self.step_start, pin, &l.out);
        }
        std::mem::take(&mut l.out)
    }

    fn web(&self) -> Option<(u16, String)> {
        let air = air::air();
        let me = air.stations.get(&self.cfg.id).filter(|_| !self.dead)?;
        let ip = if me.joined.is_some() { self.ip.clone() } else { me.own.as_ref().map(|_| "192.168.4.1".into())? };
        Some((self.web_port, ip))
    }

    fn updatable(&self) -> bool {
        self.wifi.as_ref().is_some_and(|w| w.knows(UPDATES))
    }

    fn camera(&mut self) -> Option<&mut Camera> {
        self.camera.as_mut()
    }

    fn wish(&self) -> Option<Wish> {
        self.camera.as_ref().filter(|_| self.powered)?.wish(self.now)
    }

    fn save(&mut self) {
        if self.dead {
            return;
        }
        let tmp = self.cfg.flash.with_extension("new");
        if self.command(&format!("read-region 0 {:#x} {}", self.cfg.flash_mb << 20, tmp.display())).is_ok() {
            let _ = std::fs::rename(&tmp, &self.cfg.flash);
        }
    }
}

/// Whether a program has a radio in it, by the names of its functions that were noted. If they weren't,
/// it could.
fn uses_wifi(names: Option<&[u8]>) -> bool {
    names.is_none_or(|n| n.windows(9).any(|w| w == b"esp_wifi_"))
}

/// What a program is known by: the hash of what the compiler made, which its image carries.
fn name_of(image: &[u8]) -> Option<String> {
    let known = image.first() == Some(&0xE9) && image.get(0x20..0x24) == Some(&0xABCD_5432u32.to_le_bytes());
    known.then(|| crate::hash::hex(&image[0xB0..0xB8]))
}

fn named(parts: &[FlashPart]) -> Option<String> {
    parts.iter().find(|p| p.0 == APP).and_then(|p| name_of(&p.1))
}

/// Splits what arduino-cli built into the pieces a real upload writes, so that files the sketch
/// stored in flash survive.
pub fn upload_parts(model: Model, dir: &std::path::Path, sketch: &str, boot_app0: &std::path::Path)
-> Result<Vec<FlashPart>, String> {
    let read = |p: PathBuf| std::fs::read(&p).map_err(|e| format!("{}: {e}", p.display()));
    let part = |kind: &str| read(dir.join(format!("{sketch}.ino{kind}.bin")));
    let elf = read(dir.join(format!("{sketch}.ino.elf"))).unwrap_or_default();
    let known: String = symbols(&elf, &NEEDED).iter().map(|(name, at)| format!("{name} {at}\n")).collect();
    let boot_at = if model == Model::Esp32 { 0x1000 } else { 0 };
    let bluetooth = bt::is_bluetooth(&elf);
    let image = part("")?;
    Ok(vec![
        (boot_at, part(".bootloader")?),
        (0x8000, part(".partitions")?),
        (0xE000, read(boot_app0.to_path_buf())?),
        (APP, if bluetooth { bt::roomier(image, &elf) } else { image }),
        (SYMBOLS, known.into_bytes()),
        (PROGRAM, if bluetooth { bt::stripped(&elf).unwrap_or(elf) } else { Vec::new() }),
    ])
}

