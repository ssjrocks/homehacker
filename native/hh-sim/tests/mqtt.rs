//! Boards that talk to the garage's server, with the library that beginners' sketches use, on real
//! firmware. Needs `tools/build_test_sketches.sh`.

use hh_sim::air::{Heard, air};
use hh_sim::esp::{EspChip, EspConfig, Model, upload_parts};
use hh_sim::mcu::Mcu;
use hh_sim::mqtt::{brokers, tell};
use std::collections::BTreeSet;
use std::path::PathBuf;
use std::sync::Mutex;
use std::time::Duration;

/// Switches the server of one network on or off. Each test has a network of its own.
fn server(lan: u32, on: bool) {
    static ON: Mutex<BTreeSet<u32>> = Mutex::new(BTreeSet::new());
    let mut all = ON.lock().unwrap_or_else(|e| e.into_inner());
    if on { all.insert(lan) } else { all.remove(&lan) };
    let list: Vec<_> = all.iter().map(|l| format!(r#"{{"id":{l},"lan":{l},"ip":[10,77,1,9],"name":"server"}}"#)).collect();
    tell(&format!("[{}]", list.join(","))).unwrap();
}

struct Chip {
    id: u32,
    mcu: EspChip,
    log: String,
}

impl Chip {
    fn new(id: u32, model: Model, dir: &str) -> Self {
        let root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../..").canonicalize().unwrap();
        let flash = root.join(format!("build/board-test/mqtt-{id}.bin"));
        for e in ["bin", "sym", "fuses", "runs"] {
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
        let parts = upload_parts(model, &root.join("build/proof").join(dir), "mqtt_proof", &boot).unwrap();
        let mut mcu = EspChip::new(model, cfg).unwrap();
        mcu.set_power(true);
        mcu.flash(&parts).unwrap();
        let c = Self { id, mcu, log: String::new() };
        c.near(true);
        c
    }

    fn near(&self, yes: bool) {
        let home = Heard { ssid: "garage".into(), password: "solderfumes".into(), bssid: [2, 0, 0, 0, 0, self.id as u8], channel: 6, rssi: -60, lan: self.id };
        air().stations.get_mut(&self.id).unwrap().heard = Some(if yes { vec![home] } else { vec![] });
    }

    /// Runs it until something is true. Gives the seconds of the chip's time that took.
    fn until(&mut self, what: &str, seconds: f64, mut done: impl FnMut(&str) -> bool) -> f64 {
        for ms in 0..(seconds * 1000.0) as usize {
            self.mcu.run(1_000_000);
            self.log.push_str(&String::from_utf8_lossy(&self.mcu.serial_take()));
            std::thread::sleep(Duration::from_micros(300));
            if done(&self.log) {
                return ms as f64 / 1000.0;
            }
        }
        panic!("no {what:?} in {seconds} s, only:\n{}", self.log);
    }
}

fn count(lan: u32) -> u64 {
    brokers()[&lan].topics().get("board/count").map_or(0, |t| t.count)
}

fn one_chip(id: u32, model: Model, dir: &str) {
    server(id, true);
    let mut c = Chip::new(id, model, dir);
    let t = c.until("in touch", 20.0, |l| l.contains("in touch"));
    println!("{dir}: in touch after {t:.1} s");
    c.until("numbers", 6.0, |_| count(id) >= 3);
    {
        let b = brokers();
        let topics = b[&id].topics();
        let t = &topics["board/warmth"];
        assert!(t.kept.is_some() && t.curve.len() >= 2 && t.curve[0].1 >= 20.0, "{t:?}");
        assert!(b[&id].clients()[0].starts_with("board-"), "{:?}", b[&id].clients());
        assert!(b[&id].publish("garage/lamp", b"on", true));
    }
    c.until("the lamp", 5.0, |l| l.contains("lamp on, on"));
    c.until("its answer", 5.0, |_| brokers()[&id].topics().get("board/lamp").is_some_and(|t| t.payload == b"on"));
    // The server goes off and comes back, and knows nothing. The board finds it again by itself.
    server(id, false);
    c.until("lost it", 30.0, |l| l.contains("lost it"));
    server(id, true);
    brokers()[&id].publish("garage/lamp", b"off", true);
    c.log.clear();
    c.until("in touch again", 30.0, |l| l.contains("in touch"));
    c.until("what was said meanwhile", 5.0, |l| l.contains("lamp off, off"));
    // Out of reach for a while.
    c.near(false);
    c.log.clear();
    c.until("out of reach", 60.0, |l| l.contains("lost it"));
    c.near(true);
    c.log.clear();
    let before = count(id);
    c.until("back in reach", 60.0, |l| l.contains("in touch"));
    c.until("numbers again", 6.0, |_| count(id) > before + 1);
    server(id, false);
}

#[test]
fn an_esp32_c3() {
    one_chip(1, Model::Esp32C3, "mqtt_c3");
}

#[test]
fn an_esp32() {
    one_chip(2, Model::Esp32, "mqtt_esp32");
}

#[test]
fn an_esp32_s3() {
    one_chip(3, Model::Esp32S3, "mqtt_s3");
}

#[test]
fn an_esp32_c6() {
    one_chip(4, Model::Esp32C6, "mqtt_c6");
}
