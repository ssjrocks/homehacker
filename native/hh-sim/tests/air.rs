//! The game's radio, with a real sketch on real firmware: networks by name, signal strength, going
//! out of range, and chips that talk to each other. Needs `tools/build_test_sketches.sh`.

use hh_sim::air::{Heard, OWN, Station, air, forward};
use hh_sim::esp::{EspChip, EspConfig, Model, upload_parts};
use hh_sim::mcu::Mcu;
use std::io::{Read, Write};
use std::path::PathBuf;

struct Chip {
    id: u32,
    mcu: EspChip,
    log: String,
}

fn network(ssid: &str, password: &str, rssi: i32, lan: u32) -> Heard {
    let n = ssid.len() as u8;
    Heard { ssid: ssid.into(), password: password.into(), bssid: [2, n, 1, 1, 1, n], channel: 6, rssi, lan }
}

impl Chip {
    fn new(id: u32, model: Model, dir: &str) -> Self {
        let root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../..").canonicalize().unwrap();
        let flash = root.join(format!("build/board-test/air-{id}.bin"));
        for e in ["bin", "sym", "fuses"] {
            let _ = std::fs::remove_file(flash.with_extension(e));
        }
        let cfg = EspConfig {
            id,
            emulator: root.join("vendor/esp-emu/esp-emu"),
            flash,
            ssid: "garage".into(),
            password: "solderfumes".into(),
            own_usb: matches!(model, Model::Esp32C3 | Model::Esp32C6),
            flash_mb: 4,
            camera: false,
        };
        let boot = std::env::home_dir().unwrap().join(".arduino15/packages/esp32/hardware/esp32/3.3.12/tools/partitions/boot_app0.bin");
        let parts = upload_parts(model, &root.join("build/proof").join(dir), "wifi_proof", &boot).unwrap();
        let mut mcu = EspChip::new(model, cfg).unwrap();
        mcu.set_power(true);
        mcu.flash(&parts).unwrap();
        Self { id, mcu, log: String::new() }
    }

    fn hears(&self, all: &[Heard]) {
        air().stations.get_mut(&self.id).unwrap().heard = Some(all.to_vec());
    }

    fn say(&mut self, line: &str) {
        self.log.clear();
        self.mcu.serial_send(format!("{line}\n").as_bytes());
    }

    fn ip(&self) -> [u8; 4] {
        [10, 77, air().stations[&self.id].net, 2]
    }
}

/// Runs all of them side by side until the first one's output has a text. Gives what it took in
/// seconds of the chips' time.
fn until(chips: &mut [&mut Chip], text: &str, seconds: f64) -> f64 {
    for ms in 0..(seconds * 1000.0) as usize {
        for c in chips.iter_mut() {
            c.mcu.run(1_000_000);
            c.log.push_str(&String::from_utf8_lossy(&c.mcu.serial_take()));
        }
        // What comes over the computer's own network takes real time.
        std::thread::sleep(std::time::Duration::from_micros(300));
        if chips[0].log.contains(text) {
            return ms as f64 / 1000.0;
        }
    }
    panic!("no {text:?} in {seconds} s, only:\n{}", chips[0].log);
}

fn one_chip(id: u32, model: Model, dir: &str) {
    let mut c = Chip::new(id, model, dir);
    let shed = |rssi| network("shed", "sawdust99", rssi, 1);
    c.hears(&[shed(-61), network("next door", "", -84, 9)]);
    until(&mut [&mut c], "ready 24:0A:C4:", 8.0);
    c.say("scan");
    until(&mut [&mut c], "scan 2: shed -61 next door -84 open end", 8.0);
    c.say("join shed wrongwrong");
    until(&mut [&mut c], "lost ", 12.0);
    assert!(!c.log.contains("lost 201"), "it is there, but the password is wrong: {}", c.log);
    c.say("join shed sawdust99");
    until(&mut [&mut c], "st 3 -61 'shed' 10.77.", 12.0);
    assert_eq!(air().stations[&c.id].joined.as_ref().unwrap().ssid, "shed");
    c.hears(&[shed(-75)]);
    until(&mut [&mut c], "st 3 -75 'shed'", 2.0);
    // Out of range: the connection breaks, and the chip looks for the network by itself.
    c.hears(&[]);
    let t = until(&mut [&mut c], "lost 200", 8.0);
    assert!(t > 2.0, "not at once: {t}");
    until(&mut [&mut c], "lost 201", 8.0);
    assert!(air().stations[&c.id].joined.is_none());
    // Again and again: the sketch's loops all have to survive that.
    for rssi in [-70, -71, -72] {
        c.log.clear();
        c.hears(&[shed(rssi)]);
        until(&mut [&mut c], &format!("st 3 {rssi} 'shed' 10.77."), 15.0);
        c.hears(&[]);
        until(&mut [&mut c], "lost 200", 8.0);
        c.log.clear();
        until(&mut [&mut c], "st ", 3.0);
    }
    c.hears(&[shed(-70)]);
    until(&mut [&mut c], "st 3 -70 'shed' 10.77.", 15.0);
    c.say("join nowhere password");
    until(&mut [&mut c], "lost 201", 10.0);
}

#[test]
fn an_esp32_c3() {
    one_chip(1, Model::Esp32C3, "wifi_c3");
}

#[test]
fn an_esp32() {
    one_chip(2, Model::Esp32, "wifi_esp32");
}

#[test]
fn an_esp32_s3() {
    one_chip(3, Model::Esp32S3, "wifi_s3");
}

#[test]
fn an_esp32_c6() {
    one_chip(4, Model::Esp32C6, "wifi_c6");
}

#[test]
fn chip_to_chip() {
    let (mut a, mut b) = (Chip::new(10, Model::Esp32C3, "wifi_c3"), Chip::new(11, Model::Esp32, "wifi_esp32"));
    let home = |rssi| network("home", "", rssi, 5);
    a.hears(&[home(-50)]);
    b.hears(&[home(-60)]);
    until(&mut [&mut a, &mut b], "ready", 8.0);
    until(&mut [&mut b, &mut a], "ready", 8.0);
    a.say("join home");
    b.say("join home");
    until(&mut [&mut a, &mut b], "st 3 ", 12.0);
    until(&mut [&mut b, &mut a], "st 3 ", 12.0);
    let [.., net, two] = b.ip();
    let mac_b = "24:0A:C4:00:00:2C";
    a.say(&format!("get 10.77.{net}.{two}"));
    until(&mut [&mut a, &mut b], &format!("got hello from {mac_b}"), 8.0);
    a.say(&format!("get 10.77.{net}.{two} 5001"));
    until(&mut [&mut a, &mut b], "got nothing", 8.0);
    a.say("get 93.184.216.34");
    until(&mut [&mut a, &mut b], "got nothing", 8.0);
    let ip = b.ip();
    air().names.insert("workshop".into(), ip);
    a.say("name workshop");
    until(&mut [&mut a, &mut b], &format!("name 1 10.77.{net}.{two}"), 8.0);
    a.say(&format!("udp 10.77.{net}.{two} psst"));
    b.log.clear();
    until(&mut [&mut b, &mut a], "udp 'psst'", 8.0);
    until(&mut [&mut a, &mut b], "udp 'back'", 8.0);

    // Messages without a network.
    a.say("say hi");
    b.log.clear();
    until(&mut [&mut b, &mut a], "heard 'hi' from 28 at -50", 5.0);
    a.say("tell 00002C you");
    b.log.clear();
    until(&mut [&mut b, &mut a], "heard 'you' from 28", 5.0);
    until(&mut [&mut a, &mut b], "sent ok", 5.0);
    air().stations.get_mut(&a.id).unwrap().peers = Some([(b.id, -99)].into());
    a.say("tell 00002C far");
    until(&mut [&mut a, &mut b], "sent failed", 5.0);

    // A laptop on the same network, and then too far away.
    let laptop = 1000;
    let on = |rssi| Station { net: 1, joined: Some(home(rssi)), heard: Some(vec![home(rssi)]), ..Default::default() };
    air().stations.insert(laptop, on(-40));
    let page = |a: &mut Chip, b: &mut Chip| {
        let port = forward(laptop, b.ip(), 80).unwrap()?;
        let t = std::thread::spawn(move || {
            let mut s = std::net::TcpStream::connect(("127.0.0.1", port)).unwrap();
            s.write_all(b"GET / HTTP/1.0\r\n\r\n").unwrap();
            let mut r = String::new();
            let _ = s.read_to_string(&mut r);
            r
        });
        while !t.is_finished() {
            a.mcu.run(1_000_000);
            b.mcu.run(1_000_000);
        }
        Some(t.join().unwrap())
    };
    assert!(page(&mut a, &mut b).unwrap().ends_with(mac_b));
    air().stations.insert(laptop, on(-96));
    assert_eq!(page(&mut a, &mut b), None);

    // A chip with a network of its own.
    b.say("make rocket launchpad");
    until(&mut [&mut b, &mut a], "made 1 192.168.4.1", 8.0);
    until(&mut [&mut b, &mut a], "st ", 2.0);
    let own = air().stations[&b.id].own.clone().expect("the game knows of it");
    assert_eq!((own.ssid.as_str(), own.password.as_str(), own.lan), ("rocket", "launchpad", OWN + b.id));
    a.hears(&[Heard { rssi: -66, ..own }]);
    a.say("join rocket launchpad");
    until(&mut [&mut a, &mut b], "st 3 -66 'rocket'", 15.0);
    a.say("get 192.168.4.1");
    until(&mut [&mut a, &mut b], &format!("got hello from {mac_b}"), 10.0);
}

/// Messages right behind each other, at odd moments. The game stops a chip to hand one over, and when it did so just
/// as the chip was let go, the chip stood still for three seconds and then lost its radio for good.
#[test]
fn many_messages() {
    let mut c = [Chip::new(12, Model::Esp32C3, "wifi_c3"), Chip::new(13, Model::Esp32, "wifi_esp32")];
    for (c, other) in c.iter().zip([13, 12]) {
        c.hears(&[network("home", "", -60, 6)]);
        // Only for each other: the chips of the other tests are on the same air.
        air().stations.get_mut(&c.id).unwrap().peers = Some([(other, -50)].into());
    }
    let (mut sent, mut heard, mut seed) = (0, 0, 7919u32);
    for ms in 0..14_000 {
        if ms == 3000 {
            c.iter_mut().for_each(|c| c.say("join home"));
        }
        seed ^= seed << 13;
        seed ^= seed >> 17;
        seed ^= seed << 5;
        if (6000..13_500).contains(&ms) && seed % 6 == 0 {
            c[(seed >> 8) as usize % 2].mcu.serial_send(b"say hi\n");
            sent += 1;
        }
        for c in &mut c {
            c.mcu.run(1_000_000);
            let news = String::from_utf8_lossy(&c.mcu.serial_take()).into_owned();
            heard += news.matches("heard 'hi'").count();
            assert!(!news.contains("'garage'"), "chip {} is on the emulator's own network after {ms} ms, {sent} messages", c.id);
        }
    }
    assert!(sent > 1000 && heard * 100 > sent * 97, "{heard} of {sent} messages arrived");
}

/// How much slower a chip runs whose sketch asks for the signal strength all the time.
#[test]
#[ignore]
fn cost_of_asking() {
    let mut c = Chip::new(20, Model::Esp32, "wifi_esp32");
    until(&mut [&mut c], "ready", 8.0);
    c.say("join garage solderfumes");
    until(&mut [&mut c], "st 3 -50 'garage'", 12.0);
    let time = |c: &mut Chip| {
        let t = std::time::Instant::now();
        (0..1500).for_each(|_| c.mcu.run(1_000_000));
        t.elapsed().as_secs_f64() / 1.5
    };
    let idle = time(&mut c);
    c.say("ask");
    until(&mut [&mut c], "asked", 5.0);
    let start = std::time::Instant::now();
    c.say("ask");
    let took = until(&mut [&mut c], "asked", 5.0);
    println!("idle: {idle:.2} s a second; 500 questions: {took} s of the chip's, {:.2} s of ours", start.elapsed().as_secs_f64());
}

/// How long pages take over a strong and over a weak signal.
#[test]
#[ignore]
fn weak_pages() {
    let mut c = Chip::new(30, Model::Esp32C3, "wifi_c3");
    let home = |rssi| network("garage", "solderfumes", rssi, 1);
    c.hears(&[home(-50)]);
    until(&mut [&mut c], "ready", 8.0);
    c.say("join garage solderfumes");
    until(&mut [&mut c], "st 3", 12.0);
    for rssi in [-50, -86, -88, -90] {
        air().stations.insert(1000, Station { net: 1, joined: Some(home(-40)), heard: Some(vec![home(-40)]), ..Default::default() });
        c.hears(&[home(rssi)]);
        let mut took: Vec<u128> = (0..40)
            .map(|_| {
                let start = std::time::Instant::now();
                let port = forward(1000, c.ip(), 80).unwrap().unwrap();
                let t = std::thread::spawn(move || {
                    let mut s = std::net::TcpStream::connect(("127.0.0.1", port)).unwrap();
                    s.write_all(b"GET / HTTP/1.1\r\nHost: x\r\nAccept-Encoding: gzip\r\n\r\n").unwrap();
                    let mut r = [0; 4096];
                    while s.read(&mut r).unwrap() > 0 {}
                });
                while !t.is_finished() {
                    let t = std::time::Instant::now();
                    c.mcu.run(4_000_000);
                    std::thread::sleep(std::time::Duration::from_millis(4).saturating_sub(t.elapsed()));
                }
                t.join().unwrap();
                start.elapsed().as_millis()
            })
            .collect();
        took.sort();
        println!("{rssi} dBm: half within {} ms, all but four {} ms, slowest {:?}", took[20], took[35], &took[36..]);
    }
}
