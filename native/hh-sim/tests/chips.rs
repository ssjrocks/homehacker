//! Runs real compiled sketches on the emulated chips. Build them first: tools/build_test_sketches.sh
use hh_sim::avr::{AvrChip, parse_hex};
use hh_sim::devices::{Bmp280, slot};
use hh_sim::esp::{EspChip, EspConfig, Model};
use hh_sim::mcu::*;
use std::path::PathBuf;

fn root() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../..")
}

fn text(m: &mut dyn Mcu) -> String {
    String::from_utf8_lossy(&m.serial_take()).into_owned()
}

#[test]
fn nano_runs_a_sketch() {
    let hex = std::fs::read_to_string(root().join("build/proof/avr/avr_proof.ino.hex")).unwrap();
    let mut c = AvrChip::new(None);
    c.flash(&parse_hex(&hex).unwrap()).unwrap();
    let baro = slot(Bmp280::new(1));
    baro.lock().unwrap().alive = true;
    c.wire(&[], vec![I2cLink { addr: 0x76, scl: 19, sda: 18, slot: baro }], vec![]);
    c.set_power(true);
    c.set_volts(14, 2.5);
    c.set_volts(2, 5.0);
    let t = std::time::Instant::now();
    let mut led = Vec::new();
    for ms in 0..2200 {
        c.run(1_000_000);
        if ms == 1200 {
            c.set_volts(2, 0.0);
        }
        led.push(c.pin(13).level);
    }
    println!("2.2 s of Nano took {:?}", t.elapsed());
    let out = text(&mut c);
    println!("{out}");
    assert!(out.contains("i2c err=0 id=0x58"));
    assert!(out.contains("adc=512") || out.contains("adc=511"), "2.5 V of 5 V is half scale");
    assert!(out.contains("btn=1") && out.contains("btn=0"));
    assert!(led.contains(&true) && led.contains(&false));
    assert_eq!(c.pin(13).mode, PinMode::Output);
    assert_eq!(c.pin(2).mode, PinMode::PullUp);
    assert_eq!(c.pin(3).mode, PinMode::Input);
    let servo = c.pin(9);
    assert!((servo.pulse_us - 1500.0).abs() < 2.0, "{servo:?}");
    assert!((servo.period_us - 20000.0).abs() < 5.0, "{servo:?}");
    let pwm = c.pin(5);
    assert!((pwm.duty - 0.25).abs() < 0.03, "{pwm:?}");
}

#[allow(clippy::too_many_arguments)]
fn esp(model: Model, dir: &str, adc: u8, btn: u8, pwm: u8, sda: u8, scl: u8, gps: u8) {
    let r = root();
    let flash = r.join(format!("build/test-flash-{dir}.bin"));
    let _ = std::fs::remove_file(&flash);
    let cfg = EspConfig {
        id: 100 + model as u32,
        emulator: r.join("vendor/esp-emu/esp-emu"),
        flash: flash.clone(),
        ssid: "garage".into(),
        password: "solderfumes".into(),
        own_usb: matches!(model, Model::Esp32C3 | Model::Esp32C6),
        flash_mb: 4,
        camera: false,
    };
    let boot_app0 = std::env::home_dir()
        .unwrap()
        .join(".arduino15/packages/esp32/hardware/esp32/3.3.12/tools/partitions/boot_app0.bin");
    let parts =
        hh_sim::esp::upload_parts(model, &r.join("build/proof").join(dir), "esp_proof", &boot_app0).unwrap();
    let mut c = EspChip::new(model, cfg.clone()).unwrap();
    let baro = slot(Bmp280::new(1));
    baro.lock().unwrap().alive = true;
    let link = I2cLink { addr: 0x76, scl, sda, slot: baro };
    let uart = vec![UartLink { to_chip: gps, from_chip: None, baud: 9600, free: 1 << 5 | 1 << 19 }];
    c.wire(&[2, adc, btn, pwm, sda, scl, gps], vec![link.clone()], uart.clone());
    c.flash(&parts).unwrap();
    c.set_power(true);
    let t = std::time::Instant::now();
    let run = |c: &mut EspChip, ms: u32| {
        for i in 0..ms {
            c.run(1_000_000);
            c.set_volts(adc, 1.65);
            c.set_volts(btn, if i % 1200 < 600 { 3.3 } else { 0.0 });
            if i % 1000 == 999 {
                c.uart_feed(0, b"$GPGGA,hello\r\n");
            }
        }
        text(c)
    };
    let out = run(&mut c, 4000);
    println!("4 s of {} took {:?}\n{out}", model.name(), t.elapsed());
    assert!(out.contains("id=0x58"), "the barometer answered");
    assert!(out.contains("btn=1") && out.contains("btn=0"));
    assert!(out.contains("wifi ip="));
    assert!(out.contains("heard $GPGGA,hello"), "a port with only a receive pin hears its device");
    let mv: i32 = out.split("adc=").last().unwrap().split(' ').next().unwrap().parse().unwrap();
    assert!((mv - 1650).abs() < 40, "ADC read {mv} mV");
    assert_eq!(c.pin(2).mode, PinMode::Output);
    assert_eq!(c.pin(btn).mode, PinMode::PullUp);
    assert_eq!(c.pin(adc).mode, PinMode::Input);
    assert!((c.pin(pwm).pulse_us - 1500.0).abs() < 3.0, "{:?}", c.pin(pwm));
    // The web page, over the emulated Wi-Fi, while the chip runs in lock step.
    let (port, _) = c.web().unwrap();
    let page = std::thread::spawn(move || {
        use std::io::{Read, Write};
        let mut s = std::net::TcpStream::connect(("127.0.0.1", port)).unwrap();
        s.set_read_timeout(Some(std::time::Duration::from_secs(5))).unwrap();
        s.write_all(b"GET / HTTP/1.0\r\n\r\n").unwrap();
        let mut b = String::new();
        let _ = s.read_to_string(&mut b);
        b
    });
    for _ in 0..3000 {
        c.run(1_000_000);
        std::thread::sleep(std::time::Duration::from_micros(300));
    }
    assert!(page.join().unwrap().contains("hello from the bench"));
    // Files survive power loss, a new process and a new upload.
    c.set_power(false);
    drop(c);
    let mut c = EspChip::new(model, cfg).unwrap();
    c.wire(&[2, adc, btn, pwm, sda, scl, gps], vec![link], uart);
    c.flash(&parts).unwrap();
    c.set_power(true);
    let out = run(&mut c, 800);
    println!("{out}");
    assert!(out.contains("boots.txt size=12"), "two boots logged");
}

#[test]
fn esp32c3_runs_a_sketch() {
    esp(Model::Esp32C3, "c3", 0, 3, 4, 8, 9, 10);
}

#[test]
fn esp32_runs_a_sketch() {
    esp(Model::Esp32, "esp32", 34, 4, 18, 21, 22, 16);
}

#[test]
fn esp32s3_runs_a_sketch() {
    esp(Model::Esp32S3, "s3", 1, 3, 4, 6, 7, 10);
}

#[test]
fn esp32c6_runs_a_sketch() {
    esp(Model::Esp32C6, "c6", 1, 3, 4, 6, 7, 10);
}

#[test]
fn many_chips_start_at_once() {
    let dir = root().join("build/board-test/many");
    let _ = std::fs::remove_dir_all(&dir);
    std::thread::scope(|s| {
        for i in 0..16 {
            let flash = dir.join(format!("{i}.bin"));
            s.spawn(move || {
                let cfg = EspConfig {
                    id: 200 + i,
                    emulator: root().join("vendor/esp-emu/esp-emu"),
                    flash,
                    ssid: "garage".into(),
                    password: "solderfumes".into(),
                    own_usb: false,
                    flash_mb: 4,
                    camera: false,
                };
                let model = if i % 2 == 0 { Model::Esp32C3 } else { Model::Esp32 };
                let mut c = EspChip::new(model, cfg).unwrap();
                c.set_power(true);
                (0..20).for_each(|_| c.run(1_000_000));
                assert!(!c.serial_take().is_empty(), "it runs");
                assert!(c.web().is_none(), "but it is on no network");
            });
        }
    });
    let _ = std::fs::remove_dir_all(&dir);
}
