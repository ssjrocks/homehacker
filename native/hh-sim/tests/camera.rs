//! The camera of the XIAO ESP32-S3 Sense, with the game's own example on it: tools/build_examples.sh live_camera

use hh_sim::camera::{Form, Wish};
use hh_sim::esp::{EspChip, EspConfig, Model, upload_parts};
use hh_sim::mcu::Mcu;
use std::io::{Read, Write};
use std::path::PathBuf;
use std::time::{Duration, Instant};

/// Runs the chip until the visitor has the text, or for so many of its seconds.
fn fetch(mcu: &mut EspChip, path: &str, enough: impl Fn(&[u8]) -> bool, mut each: impl FnMut(&mut EspChip)) -> Vec<u8> {
    let mut s = std::net::TcpStream::connect(("127.0.0.1", mcu.web().unwrap().0)).unwrap();
    s.set_nonblocking(true).unwrap();
    s.write_all(format!("GET {path} HTTP/1.1\r\nHost: camera\r\n\r\n").as_bytes()).unwrap();
    let (mut got, mut part) = (Vec::new(), [0; 65536]);
    for _ in 0..20_000 {
        mcu.run(1_000_000);
        each(mcu);
        if let Ok(n) = s.read(&mut part) {
            got.extend_from_slice(&part[..n]);
        }
        if enough(&got) {
            return got;
        }
        std::thread::sleep(Duration::from_micros(200));
    }
    panic!("only {} bytes of {path}", got.len());
}

#[test]
fn a_sketch_shows_what_its_camera_sees() {
    let root = PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../..");
    let flash = root.join("build/test-flash-camera.bin");
    for e in ["bin", "sym", "fuses"] {
        let _ = std::fs::remove_file(flash.with_extension(e));
    }
    let model = Model::Esp32S3;
    let cfg = EspConfig {
        id: 170,
        emulator: root.join("vendor/esp-emu/esp-emu"),
        flash,
        ssid: "garage".into(),
        password: "solderfumes".into(),
        own_usb: true,
        flash_mb: 8,
        camera: true,
    };
    let boot = std::env::home_dir().unwrap().join(".arduino15/packages/esp32/hardware/esp32/3.3.12/tools/partitions/boot_app0.bin");
    let parts = upload_parts(model, &root.join("build/examples/live_camera"), "live_camera", &boot).unwrap();
    let mut mcu = EspChip::new(model, cfg).unwrap();
    mcu.set_power(true);
    mcu.flash(&parts).unwrap();

    let (start, mut log) = (Instant::now(), String::new());
    let mut ms = 0;
    while !log.contains("Open http://10.") {
        mcu.run(1_000_000);
        log.push_str(&String::from_utf8_lossy(&mcu.serial_take()));
        ms += 1;
        assert!(ms < 15_000, "no page:\n{log}");
        std::thread::sleep(Duration::from_micros(200));
    }
    println!("ready after {ms} ms of its time, {:?} of ours", start.elapsed());
    assert!(!log.contains("No camera"), "{log}");
    let wish = mcu.wish().expect("it takes pictures");
    assert_eq!(wish, Wish { width: 320, height: 240, form: Form::Jpeg, flip: (false, false) });

    let page = fetch(&mut mcu, "/", |b| b.ends_with(b"</h1><img src='/camera' width=640>"), |_| {});
    assert!(page.starts_with(b"HTTP/1.1 200"));

    // Pictures of different sizes, each one with its number in it.
    let picture = |n: usize| {
        let mut p = vec![0xFF, 0xD8, 0xFF, 0xE0];
        p.extend((0..6000 + n * 500).map(|i| (i * 7 + n) as u8 & 0x7F));
        p.extend([0xFF, 0xD9]);
        p
    };
    let (mut shown, mut steps) = (0, 0);
    let (now, before) = (Instant::now(), mcu.wish());
    let count = |b: &[u8]| b.windows(9).filter(|w| w == b"--picture").count();
    let got = fetch(&mut mcu, "/camera", |b| count(b) > 15, |m| {
        steps += 1;
        if steps % 200 == 1 {
            shown += 1;
            m.camera().unwrap().show(before.unwrap(), picture(shown));
        }
    });
    println!("15 pictures in {steps} ms of its time, {:?} of ours", now.elapsed());
    assert!(steps < 4000, "as fast as Wi-Fi takes them");
    let seen: Vec<usize> = (1..=shown).filter(|&n| got.windows(picture(n).len()).any(|w| w == picture(n))).collect();
    println!("of {shown} pictures, {seen:?} arrived whole");
    assert!(seen.len() + 2 >= shown && seen.len() > 3);

    // Without power it sees nothing.
    mcu.set_power(false);
    assert_eq!(mcu.wish(), None);
}
