//! NEO-6M style GPS receiver: NMEA sentences at 9600 baud, once a second.

use super::{Env, Noise};

/// The workshop's made-up place on the map.
pub(super) const LAT: f64 = 52.2;
pub(super) const LON: f64 = -1.3;
pub(super) const METRES_PER_DEGREE: f64 = 111_320.0;

pub struct Gps {
    noise: Noise,
    since: f64,
    /// Seconds of clear sky so far; the first fix takes a while.
    lock: f64,
    wander: [f64; 3],
    out: Vec<u8>,
}

pub(super) fn checksum(body: &str) -> u8 {
    body.bytes().fold(0, |a, b| a ^ b)
}

fn degrees(v: f64, width: usize) -> String {
    let v = v.abs();
    format!("{:0width$}{:08.5}", v.trunc() as u32, v.fract() * 60.0)
}

impl Gps {
    /// Cold start time in seconds. A real NEO-6M needs about 27; a game shouldn't.
    pub const FIRST_FIX: f64 = 8.0;

    pub fn new(seed: u64) -> Self {
        Self { noise: Noise::new(seed), since: 0.0, lock: 0.0, wander: [0.0; 3], out: Vec::new() }
    }

    pub fn power_on(&mut self) {
        self.lock = 0.0;
        self.since = 0.0;
        self.out.clear();
    }

    pub fn has_fix(&self) -> bool {
        self.lock >= Self::FIRST_FIX
    }

    fn say(&mut self, body: String) {
        self.out.extend(format!("${body}*{:02X}\r\n", checksum(&body)).bytes());
    }

    /// Advances the receiver and returns the bytes it sends.
    pub fn step(&mut self, env: &Env, dt: f64) -> Vec<u8> {
        self.lock = if env.sky { self.lock + dt } else { (self.lock - dt * 2.0).max(0.0) };
        self.lock = self.lock.min(Self::FIRST_FIX + 4.0);
        self.since += dt;
        if self.since < 1.0 {
            return Vec::new();
        }
        self.since -= 1.0;
        for w in &mut self.wander {
            *w = *w * 0.95 + self.noise.normal() * 0.35;
        }
        let t = env.clock.rem_euclid(86400.0);
        let hms = format!(
            "{:02}{:02}{:05.2}",
            (t / 3600.0) as u32,
            (t / 60.0) as u32 % 60,
            (t % 60.0 * 100.0).floor() / 100.0
        );
        if !self.has_fix() {
            self.say(format!("GPRMC,{hms},V,,,,,,,241226,,,N"));
            self.say(format!("GPGGA,{hms},,,,,0,02,99.99,,,,,,"));
        } else {
            let lat = LAT + (env.north + self.wander[0]) / METRES_PER_DEGREE;
            let lon =
                LON + (env.east + self.wander[1]) / (METRES_PER_DEGREE * LAT.to_radians().cos());
            let place = format!(
                "{},{},{},{}",
                degrees(lat, 2),
                if lat < 0.0 { 'S' } else { 'N' },
                degrees(lon, 3),
                if lon < 0.0 { 'W' } else { 'E' }
            );
            let knots = env.speed * 1.94384;
            let alt = env.altitude + 60.0 + self.wander[2] * 1.8;
            self.say(format!("GPRMC,{hms},A,{place},{knots:.3},{:.2},241226,,,A", env.heading));
            self.say(format!("GPGGA,{hms},{place},1,08,1.01,{alt:.1},M,45.4,M,,"));
        }
        std::mem::take(&mut self.out)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn sentences_have_good_checksums_and_a_fix_comes() {
        let mut g = Gps::new(5);
        let mut text = String::new();
        for _ in 0..12_000 {
            text += &String::from_utf8(g.step(&Env::default(), 1e-3)).unwrap();
        }
        assert!(text.contains(",V,") && text.contains(",A,521"), "{text}");
        for line in text.lines() {
            let (body, sum) = line[1..].split_once('*').unwrap();
            assert_eq!(u8::from_str_radix(sum, 16).unwrap(), checksum(body));
        }
    }

    #[test]
    fn no_fix_indoors() {
        let mut g = Gps::new(5);
        for _ in 0..20 {
            g.step(&Env { sky: false, ..Env::default() }, 1.0);
        }
        assert!(!g.has_fix());
    }
}
