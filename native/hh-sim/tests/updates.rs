//! New programs over the air: a real sketch with the ArduinoOTA library gets another one through the
//! game's network, starts it, and has its radio again. Needs `tools/build_test_sketches.sh`.

use hh_sim::air::{Heard, Station, air};
use hh_sim::esp::{APP, EspChip, EspConfig, Model, upload_parts};
use hh_sim::mcu::{FlashPart, Mcu};
use hh_sim::ota::{self, Sending, Trouble};
use std::path::PathBuf;
use std::sync::{Arc, Mutex};
use std::time::Instant;

struct Chip {
    id: u32,
    model: Model,
    cfg: EspConfig,
    mcu: EspChip,
    log: String,
}

fn shed(rssi: i32) -> Heard {
    Heard { ssid: "shed".into(), password: "sawdust99".into(), bssid: [2, 4, 1, 1, 1, 4], channel: 6, rssi, lan: 1 }
}

fn root() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../..").canonicalize().unwrap()
}

impl Chip {
    fn new(id: u32, model: Model) -> Self {
        let dir = root().join(format!("build/board-test/updates-{id}"));
        let _ = std::fs::remove_dir_all(&dir);
        let cfg = EspConfig {
            id,
            emulator: root().join("vendor/esp-emu/esp-emu"),
            flash: dir.join("chip-1.bin"),
            ssid: "garage".into(),
            password: "solderfumes".into(),
            own_usb: matches!(model, Model::Esp32C3 | Model::Esp32C6),
            flash_mb: 4,
            camera: false,
        };
        let mut mcu = EspChip::new(model, cfg.clone()).unwrap();
        mcu.set_power(true);
        air().stations.get_mut(&id).unwrap().heard = Some(vec![shed(-60)]);
        Self { id, model, cfg, mcu, log: String::new() }
    }

    fn parts(&self, version: u32) -> Vec<FlashPart> {
        let kind = match self.model {
            Model::Esp32 => "esp32",
            Model::Esp32C3 => "c3",
            Model::Esp32C6 => "c6",
            Model::Esp32S3 => "s3",
        };
        let dir = root().join(format!("build/proof/ota_{kind}_{version}"));
        let boot = std::env::home_dir().unwrap().join(".arduino15/packages/esp32/hardware/esp32/3.3.12/tools/partitions/boot_app0.bin");
        upload_parts(self.model, &dir, "ota_proof", &boot).unwrap()
    }

    /// Sends it a version from a laptop that is on the same network.
    fn send(&mut self, version: u32, password: &str) -> Arc<Mutex<Sending>> {
        let parts = self.parts(version);
        self.mcu.remember(&parts);
        let laptop = 1_000_000 + self.id;
        let mut air = air();
        air.stations.insert(laptop, Station { joined: Some(shed(-50)), heard: Some(vec![shed(-50)]), ..Default::default() });
        let ip = [10, 77, air.stations[&self.id].net, 2];
        drop(air);
        let image = parts.into_iter().find(|p| p.0 == APP).unwrap().1;
        ota::send(laptop, self.id, ip, image, password.into())
    }

    fn until(&mut self, what: &str, seconds: f64, mut test: impl FnMut(&str) -> bool) {
        for _ in 0..(seconds * 1000.0) as usize {
            self.mcu.run(1_000_000);
            self.log.push_str(&String::from_utf8_lossy(&self.mcu.serial_take()));
            std::thread::sleep(std::time::Duration::from_micros(200));
            if test(&self.log) {
                print!("{}", self.log);
                self.log.clear();
                return;
            }
        }
        panic!("{what} not in {seconds} s, only:\n{}", self.log);
    }

    fn says(&mut self, text: &str, seconds: f64) {
        self.until(text, seconds, |log| log.contains(text));
    }

    fn ends(&mut self, s: &Mutex<Sending>) -> Result<(), Trouble> {
        let start = Instant::now();
        self.until("the end of the update", 60.0, |_| s.lock().unwrap().end.is_some());
        let end = s.lock().unwrap().end.clone().unwrap();
        if matches!(end, Err(Trouble::Broken(_))) {
            for _ in 0..3000 {
                self.mcu.run(1_000_000);
            }
            println!("{}", String::from_utf8_lossy(&self.mcu.serial_take()));
        }
        println!("chip {}: {end:?} after {:.1} s", self.id, start.elapsed().as_secs_f64());
        end
    }
}

fn updates(id: u32, model: Model) {
    let mut c = Chip::new(id, model);
    let first = c.parts(1);
    c.mcu.flash(&first).unwrap();
    c.says("version 1", 5.0);
    c.says("on the net -60 dBm", 15.0);
    let s = c.send(2, "");
    c.ends(&s).unwrap();
    c.says("version 2", 8.0);
    c.says("on the net -60 dBm", 15.0); // the radio is found in the new program too
    // The new one wants a password.
    let s = c.send(1, "guess");
    assert_eq!(c.ends(&s), Err(Trouble::Password));
    let s = c.send(1, "sesame");
    c.ends(&s).unwrap();
    c.says("version 1", 8.0);
    c.says("on the net -60 dBm", 15.0);
    let s = c.send(2, "");
    c.ends(&s).unwrap();
    c.says("version 2", 8.0);
    // It stays after the power was off, and when the game is started again.
    let Chip { mcu, cfg, .. } = c;
    drop(mcu);
    let mut mcu = EspChip::new(model, cfg.clone()).unwrap();
    mcu.set_power(true);
    air().stations.get_mut(&id).unwrap().heard = Some(vec![shed(-71)]);
    let mut c = Chip { id, model, cfg, mcu, log: String::new() };
    c.says("version 2", 5.0);
    c.says("on the net -71 dBm", 15.0);
    // Out of reach nobody answers.
    air().stations.get_mut(&id).unwrap().heard = Some(vec![]);
    let s = c.send(1, "sesame");
    assert_eq!(c.ends(&s), Err(Trouble::Silent));
}

#[test]
fn an_esp32_c3() {
    updates(1, Model::Esp32C3);
}

#[test]
fn an_esp32() {
    updates(2, Model::Esp32);
}

#[test]
fn an_esp32_s3() {
    updates(3, Model::Esp32S3);
}

#[test]
fn an_esp32_c6() {
    updates(4, Model::Esp32C6);
}
