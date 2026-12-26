//! An RTK receiver, in the manner of a u-blox ZED-F9P: NMEA sentences at 115200 baud, ten times a second.
//! Alone it is no better than the cheap one, about a metre off. What gets it down to a centimetre is a base
//! station: a second receiver that stands still, sees the same errors of the satellites, and tells them by radio.

use super::gps::{LAT, LON, METRES_PER_DEGREE, checksum};
use super::{Env, Gps, Noise};
use std::sync::{Mutex, MutexGuard};

/// A base station that knows its place and sends corrections. Metres, as in `Env`.
#[derive(Clone, Copy, Debug, Default, PartialEq)]
pub struct Base {
    pub east: f64,
    pub north: f64,
    /// How wrong the place is that it found for itself: east, north, up. Everything measured with its help is
    /// off by just as much, always the same way, for as long as it isn't moved.
    pub off: [f64; 3],
}

/// Metres that its radio reaches.
pub const REACH: f64 = 500.0;

/// The base stations that are ready, of all of the world.
pub fn bases() -> MutexGuard<'static, Vec<Base>> {
    static BASES: Mutex<Vec<Base>> = Mutex::new(Vec::new());
    BASES.lock().unwrap_or_else(|e| e.into_inner())
}

/// How well it knows its place: the number that a GGA sentence has for it.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum Fix {
    None = 0,
    Single = 1,
    Fixed = 4,
    Float = 5,
}

pub struct Rtk {
    noise: Noise,
    since: f64,
    /// Seconds of clear sky so far, then seconds with corrections, and seconds since the last of them.
    lock: f64,
    helped: f64,
    age: f64,
    base: Base,
    wander: [f64; 3],
    out: Vec<u8>,
}

/// Seconds between two places it tells.
const EVERY: f64 = 0.1;

fn degrees(v: f64, width: usize) -> String {
    let v = v.abs();
    format!("{:0width$}{:010.7}", v.trunc() as u32, v.fract() * 60.0)
}

impl Rtk {
    /// Seconds with corrections until it is sure to a centimetre. Real ones need ten seconds to a minute.
    pub const SURE: f64 = 10.0;

    pub fn new(seed: u64) -> Self {
        let mut noise = Noise::new(seed);
        let wander = [0; 3].map(|_| noise.normal() * 1.1);
        Self { noise, since: 0.0, lock: 0.0, helped: 0.0, age: 1e9, base: Base::default(), wander, out: Vec::new() }
    }

    pub fn power_on(&mut self) {
        (self.since, self.lock, self.helped, self.age) = (0.0, 0.0, 0.0, 1e9);
        self.out.clear();
    }

    pub fn fix(&self) -> Fix {
        if self.lock < Gps::FIRST_FIX {
            Fix::None
        } else if self.age > 30.0 {
            Fix::Single
        } else if self.helped < Self::SURE || self.age > 10.0 {
            Fix::Float
        } else {
            Fix::Fixed
        }
    }

    fn say(&mut self, body: String) {
        self.out.extend(format!("${body}*{:02X}\r\n", checksum(&body)).bytes());
    }

    /// Advances the receiver and returns the bytes it sends.
    pub fn step(&mut self, env: &Env, dt: f64) -> Vec<u8> {
        self.lock = if env.sky { self.lock + dt } else { (self.lock - dt * 4.0).max(0.0) }.min(Gps::FIRST_FIX + 2.0);
        self.age += dt;
        self.since += dt;
        if self.since < EVERY {
            return Vec::new();
        }
        self.since -= EVERY;
        // The nearest base is the one it listens to. Another one means starting over.
        let far = |b: &Base| (b.east - env.east).hypot(b.north - env.north);
        let near = bases().iter().copied().filter(|b| far(b) < REACH).min_by(|a, b| far(a).total_cmp(&far(b)));
        if let Some(b) = near.filter(|_| self.lock >= Gps::FIRST_FIX) {
            if b != self.base {
                (self.base, self.helped) = (b, 0.0);
            }
            self.age = 0.0;
            self.helped += EVERY;
        } else if self.age > 10.0 {
            self.helped = 0.0;
        }
        // The same slow wandering as the cheap one's, about a metre, in smaller steps.
        for w in &mut self.wander {
            *w = *w * 0.9949 + self.noise.normal() * 0.113;
        }
        let t = env.clock.rem_euclid(86400.0);
        let hms = format!("{:02}{:02}{:05.2}", (t / 3600.0) as u32, (t / 60.0) as u32 % 60, (t % 60.0 * 100.0).floor() / 100.0);
        let fix = self.fix();
        if fix == Fix::None {
            self.say(format!("GNRMC,{hms},V,,,,,,,241226,,,N,V"));
            self.say(format!("GNGGA,{hms},,,,,0,02,99.99,,,,,,"));
            return std::mem::take(&mut self.out);
        }
        let (share, jitter) = match fix {
            Fix::Fixed => (0.0, 0.007),
            Fix::Float => (0.25, 0.02),
            _ => (1.0, 0.03),
        };
        let off = [0, 1, 2].map(|i| {
            let from = if fix == Fix::Single { 0.0 } else { self.base.off[i] };
            from + self.wander[i] * share + self.noise.normal() * jitter
        });
        let lat = LAT + (env.north + off[1]) / METRES_PER_DEGREE;
        let lon = LON + (env.east + off[0]) / (METRES_PER_DEGREE * LAT.to_radians().cos());
        let place = format!(
            "{},{},{},{}",
            degrees(lat, 2),
            if lat < 0.0 { 'S' } else { 'N' },
            degrees(lon, 3),
            if lon < 0.0 { 'W' } else { 'E' }
        );
        let (mode, help) = match fix {
            Fix::Fixed => ('R', format!("{:.1},0001", self.age)),
            Fix::Float => ('F', format!("{:.1},0001", self.age)),
            _ => ('A', ",".into()),
        };
        self.say(format!("GNRMC,{hms},A,{place},{:.3},{:.2},241226,,,{mode},V", env.speed * 1.94384, env.heading));
        let alt = env.altitude + 60.0 + off[2] * 1.8;
        self.say(format!("GNGGA,{hms},{place},{},24,0.58,{alt:.3},M,45.400,M,{help}", fix as u8));
        std::mem::take(&mut self.out)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Metres off in the last sentences, and the number for the fix, after so many seconds.
    fn listen(r: &mut Rtk, env: &Env, seconds: usize) -> Vec<(f64, f64, u8)> {
        let mut out = Vec::new();
        for _ in 0..seconds * 1000 {
            let text = String::from_utf8(r.step(env, 1e-3)).unwrap();
            for line in text.lines() {
                let (body, sum) = line[1..].split_once('*').unwrap();
                assert_eq!(u8::from_str_radix(sum, 16).unwrap(), checksum(body));
                let f: Vec<&str> = body.split(',').collect();
                if f[0] == "GNGGA" && f[6] != "0" {
                    let part = |s: &str, n: usize| s[..n].parse::<f64>().unwrap() + s[n..].parse::<f64>().unwrap() / 60.0;
                    let north = (part(f[2], 2) - LAT) * METRES_PER_DEGREE - env.north;
                    let east = (-part(f[4], 3) - LON) * METRES_PER_DEGREE * LAT.to_radians().cos() - env.east;
                    out.push((east, north, f[6].parse().unwrap()));
                }
            }
        }
        out
    }

    #[test]
    fn a_base_station_makes_it_exact() {
        // Far away from where other tests put theirs.
        let env = Env { east: 50_000.0, north: 20.0, ..Env::default() };
        let mut r = Rtk::new(3);
        let alone = listen(&mut r, &env, 120);
        assert!(alone.iter().all(|a| a.2 == 1));
        let worst = |v: &[(f64, f64, u8)], by: [f64; 2]| v.iter().map(|a| (a.0 - by[0]).hypot(a.1 - by[1])).fold(0.0, f64::max);
        assert!(worst(&alone, [0.0; 2]) > 0.8, "{}", worst(&alone, [0.0; 2]));
        let base = Base { east: 50_030.0, north: 0.0, off: [0.4, -0.3, 0.5] };
        bases().push(base);
        let first = listen(&mut r, &env, 5);
        assert!(first[10..].iter().all(|a| a.2 == 5), "{:?}", first.last());
        listen(&mut r, &env, 7);
        let sure = listen(&mut r, &env, 60);
        assert!(sure.iter().all(|a| a.2 == 4));
        assert!(worst(&sure, [0.4, -0.3]) < 0.05, "{}", worst(&sure, [0.4, -0.3]));
        bases().retain(|b| *b != base);
        assert_eq!(listen(&mut r, &env, 9).last().unwrap().2, 4, "it lasts a while without corrections");
        assert_eq!(listen(&mut r, &env, 10).last().unwrap().2, 5);
        assert_eq!(listen(&mut r, &env, 20).last().unwrap().2, 1);
    }
}
