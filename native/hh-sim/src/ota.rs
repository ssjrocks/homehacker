//! Sends a chip a new program through the game's network, as the Arduino IDE does for its network
//! ports: an invitation by datagram to the sketch's ArduinoOTA library, perhaps a password, and then
//! the chip comes and fetches the program.

use crate::air::{air, datagrams};
use crate::hash::{hex, md5, sha256, stretch};
use std::io::{ErrorKind, Read, Write};
use std::net::{TcpListener, UdpSocket};
use std::sync::{Arc, Mutex};
use std::time::{Duration, Instant};

/// Where the library listens.
pub const PORT: u16 = 3232;

/// How far it is.
#[derive(Clone, Debug, Default, PartialEq)]
pub struct Sending {
    /// From 0 to 1.
    pub done: f64,
    pub end: Option<Result<(), Trouble>>,
}

#[derive(Clone, Debug, PartialEq)]
pub enum Trouble {
    /// Nobody answers the invitation.
    Silent,
    /// The sketch asks for a password and this wasn't it, or there was none.
    Password,
    /// It broke off, with what the chip had to say about it.
    Broken(String),
}

/// Starts sending an image from a laptop to a chip at an address.
pub fn send(from: u32, chip: u32, ip: [u8; 4], image: Vec<u8>, password: String) -> Arc<Mutex<Sending>> {
    let state = Arc::new(Mutex::new(Sending::default()));
    let mine = state.clone();
    std::thread::spawn(move || {
        let end = run(from, chip, ip, &image, &password, &mine);
        mine.lock().unwrap().end = Some(end);
    });
    state
}

fn broken(e: std::io::Error) -> Trouble {
    Trouble::Broken(e.to_string())
}

fn run(from: u32, chip: u32, ip: [u8; 4], image: &[u8], password: &str, state: &Mutex<Sending>) -> Result<(), Trouble> {
    let shop = TcpListener::bind("127.0.0.1:0").map_err(broken)?;
    let port = shop.local_addr().map_err(broken)?.port();
    air().offers.push((chip, from, port));
    let end = invite(from, ip, port, image, password).and_then(|_| serve(&shop, image, state));
    air().offers.retain(|o| o.2 != port);
    end
}

/// Says that there is something to fetch, until the chip agrees.
fn invite(from: u32, ip: [u8; 4], port: u16, image: &[u8], password: &str) -> Result<(), Trouble> {
    let sock = UdpSocket::bind("127.0.0.1:0").map_err(broken)?;
    let own = sock.local_addr().map_err(broken)?.port();
    let ask = |text: &str, tries: usize, patience: u64| {
        let _ = sock.set_read_timeout(Some(Duration::from_secs(patience)));
        let mut b = [0; 256];
        for _ in 0..tries {
            let to = datagrams(from, ip, PORT, own).ok()?;
            let _ = sock.send_to(text.as_bytes(), ("127.0.0.1", to));
            if let Ok((n, _)) = sock.recv_from(&mut b) {
                return Some(String::from_utf8_lossy(&b[..n]).into_owned());
            }
        }
        None
    };
    let sum = hex(&md5(image));
    let reply = ask(&format!("0 {port} {} {sum}\n", image.len()), 6, 2).ok_or(Trouble::Silent)?;
    let Some(nonce) = reply.strip_prefix("AUTH ") else {
        return if reply.starts_with("OK") { Ok(()) } else { Err(Trouble::Broken(reply)) };
    };
    // It waits for an answer now, so it gets one, even without a password.
    let own_nonce = hex(&sha256(format!("{port}{}{sum}", image.len()).as_bytes()));
    let hidden = hex(&sha256(password.as_bytes()));
    let key = hex(&stretch(hidden.as_bytes(), format!("{nonce}:{own_nonce}").as_bytes(), 10_000));
    let proof = hex(&sha256(format!("{key}:{nonce}:{own_nonce}").as_bytes()));
    match ask(&format!("200 {own_nonce} {proof}\n"), 1, 20) {
        Some(r) if r.starts_with("OK") => Ok(()),
        Some(_) => Err(Trouble::Password),
        None => Err(Trouble::Silent),
    }
}

/// Hands the program to the chip when it comes for it.
fn serve(shop: &TcpListener, image: &[u8], state: &Mutex<Sending>) -> Result<(), Trouble> {
    const PATIENCE: Duration = Duration::from_secs(20);
    const PIECE: usize = 1024;
    let _ = shop.set_nonblocking(true);
    let start = Instant::now();
    let mut c = loop {
        match shop.accept() {
            Ok((c, _)) => break c,
            Err(_) if start.elapsed() < PATIENCE => std::thread::sleep(Duration::from_millis(5)),
            Err(_) => return Err(Trouble::Broken("the board didn't come to fetch it".into())),
        }
    };
    let _ = (c.set_nonblocking(true), c.set_nodelay(true));
    let mut said = String::new();
    let (mut sent, mut asked) = (0, 0);
    let mut moved = Instant::now();
    let mut b = [0; 512];
    loop {
        let mut idle = true;
        // As the real tool does, the next piece only goes out when the chip has written the last one:
        // while it erases its flash it can't take any.
        if sent < asked {
            match c.write(&image[sent..asked]) {
                Ok(n) => (sent, idle) = (sent + n, n == 0),
                Err(e) if e.kind() == ErrorKind::WouldBlock => {}
                Err(_) => return Err(Trouble::Broken("the connection broke off".into())),
            }
        }
        match c.read(&mut b) {
            Ok(0) => return Err(Trouble::Broken(gist(&said))),
            Ok(n) => {
                said.push_str(&String::from_utf8_lossy(&b[..n]));
                idle = false;
                if said.contains("OK") {
                    state.lock().unwrap().done = 1.0;
                    return Ok(());
                }
            }
            Err(e) if e.kind() == ErrorKind::WouldBlock => {}
            Err(_) => return Err(Trouble::Broken(gist(&said))),
        }
        if asked == 0 || sent == asked && !said.is_empty() && asked < image.len() {
            said.clear(); // how many bytes it wrote
            asked = image.len().min(asked + PIECE);
            state.lock().unwrap().done = 0.99 * sent as f64 / image.len() as f64;
            continue;
        }
        if idle {
            if moved.elapsed() > PATIENCE {
                return Err(Trouble::Broken("the connection broke off".into()));
            }
            std::thread::sleep(Duration::from_millis(1));
        } else {
            moved = Instant::now();
        }
    }
}

/// The last words of a chip, without the numbers.
fn gist(said: &str) -> String {
    let words = said.trim_start_matches(|c: char| c.is_ascii_digit()).trim();
    if words.is_empty() { "the connection broke off".into() } else { words.into() }
}
