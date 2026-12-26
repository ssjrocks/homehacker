//! The robot mower: its receiver, its deck, and the game's own example sketch that mows a lawn with them, on an
//! emulated chip.
mod common;
use common::*;
use hh_sim::board::*;
use hh_sim::craft::*;
use hh_sim::devices::Env;
use hh_sim::devices::rtk::{Base, bases};
use hh_sim::rocket::Quat;

const RX: u32 = 2;
const DECK: u32 = 5;
const PACK: u32 = 6;
const LEFT: u32 = 20;
const RIGHT: u32 = 21;

/// Blades to their tips, and the hoop around everything that says when it touches something.
const BLADES: f64 = 0.30;
const HOOP: f64 = 0.225;

fn electronics(n: &mut Nets) -> BoardDef {
    let chip = n.chip("esp32c3", &[("5V", "5v"), ("GND", "gnd"), ("3V3", "3v3"), ("4", "l1"), ("3", "l2"), ("1", "r1"), ("0", "r2"),
        ("2", "blade"), ("20", "stop"), ("6", "sda"), ("7", "scl"), ("5", "tx"), ("10", "ibus"), ("21", "beep")]);
    let parts = vec![
        chip,
        n.part(RX, "rc_ibus", 0.0, &[("GND", "gnd"), ("5V", "5v"), ("IBUS", "ibus")]),
        n.part(3, "rtk", 0.0, &[("VCC", "3v3"), ("GND", "gnd"), ("TX", "tx"), ("RX", "none")]),
        n.part(4, "compass", 0.0, &[("VCC", "3v3"), ("GND", "gnd"), ("SCL", "scl"), ("SDA", "sda")]),
        n.part(DECK, "deck", 0.0, &[("GND", "gnd"), ("5V", "5v"), ("VBAT", "vm"), ("BLADE", "blade"), ("STOP", "stop"), ("BAT+", "bat"), ("BAT-", "batgnd")]),
        n.part(PACK, "lipo2s", 2200.0, &[("+", "bat"), ("-", "batgnd")]),
        n.part(7, "drv8833", 0.0, &[("VM", "vm"), ("GND", "gnd"), ("IN1", "l1"), ("IN2", "l2"), ("IN3", "r1"), ("IN4", "r2"),
            ("OUT1", "la"), ("OUT2", "lb"), ("OUT3", "ra"), ("OUT4", "rb")]),
        n.part(8, "buzzer", 0.0, &[("+", "beep"), ("-", "gnd")]),
        n.part(LEFT, "gearmotor", 0.0, &[("+", "la"), ("-", "lb")]),
        n.part(RIGHT, "gearmotor", 0.0, &[("+", "rb"), ("-", "ra")]),
    ];
    BoardDef { parts, wires: vec![] }
}

/// The frame of the kit. Its front is at -z, and y = 0 is the ground.
fn frame() -> Craft {
    let straight = [0.0, 0.0, 0.0, 1.0];
    let piece = |mass, at, size| PieceDef { mass, at, size, turn: straight };
    let tyre = || TyreDef { grip: [0.7, 0.85, 0.8, 0.65, 0.2], roll: [0.04, 0.05, 0.045, 0.04, 0.03], bite: 7.0, spring: 18.0 };
    // Seen from the end of its shaft a motor turns to the left, so the one on the right has its wires swapped.
    let wheel = |i: usize, side: f64| WheelDef { shaft: i, piece: 3 + i, at: [side * 0.197, 0.035, 0.0], r: 0.035, w: 0.013, tyre: tyre() };
    // Three points stand on any ground. The one at the back only keeps it from tipping over.
    let mut balls: Vec<BallDef> = [(-0.19, 0.0085), (0.19, 0.018)].iter().map(|(z, y)| BallDef { piece: 0, at: [0.0, *y, *z], r: 0.006, grip: 0.08, arm: None }).collect();
    balls.extend((0..16).map(|i| {
        let a = i as f64 * std::f64::consts::PI / 8.0;
        BallDef { piece: 0, at: [HOOP * a.cos(), 0.065, HOOP * a.sin()], r: 0.002, grip: 1.0, arm: None }
    }));
    let mut c = Craft::new(CraftDef {
        pieces: vec![
            piece(0.60, [0.0, 0.034, 0.0], [0.30, 0.028, 0.30]),
            piece(0.122, [0.0, 0.06, -0.11], [0.034, 0.016, 0.105]),
            piece(0.09, [0.0, 0.085, 0.0], [0.083, 0.014, 0.055]),
            piece(0.046, [-0.197, 0.035, 0.0], [0.026, 0.07, 0.07]),
            piece(0.046, [0.197, 0.035, 0.0], [0.026, 0.07, 0.07]),
            piece(0.029, [-0.17, 0.035, 0.02], [0.019, 0.022, 0.07]),
            piece(0.029, [0.17, 0.035, 0.02], [0.019, 0.022, 0.07]),
        ],
        shafts: [(LEFT, -1.0), (RIGHT, 1.0)].iter().enumerate()
            .map(|(i, (part, side))| ShaftDef { piece: 5 + i, part: Some(*part), axis: [*side, 0.0, 0.0], inertia: 2e-6 + 0.6 * 0.046 * 0.035 * 0.035, drag: 0.0004, arm: None }).collect(),
        wheels: vec![wheel(0, -1.0), wheel(1, 1.0)],
        balls,
        board: Some(SeatDef { at: [0.0, 0.085, 0.0], turn: straight }),
        ..Default::default()
    });
    c.solids.push(Solid { key: 1, shape: Shape::Plane, at: [0.0; 3], turn: Quat(straight), vel: [0.0; 3], ground: Ground::Grass });
    c
}

/// Some lawn, turned a little, with a round bed in it. In squares of 5 cm.
struct Garden {
    size: [f64; 2],
    turned: f64,
    bed: [f64; 3],
    high: Vec<f64>,
    /// The nearest that the middle of the mower came to the middle of the bed.
    near: f64,
}

impl Garden {
    const CELL: f64 = 0.05;

    fn new(size: [f64; 2], turned: f64, bed: [f64; 3]) -> Self {
        Self { size, turned, bed, high: vec![0.15; ((size[0] / Self::CELL) as usize) * ((size[1] / Self::CELL) as usize)], near: 9.0 }
    }

    /// From the lawn's own axes to the world's: its middle is the origin.
    fn world(&self, p: [f64; 2]) -> [f64; 2] {
        let (s, c) = self.turned.sin_cos();
        [p[0] * c - p[1] * s, p[0] * s + p[1] * c]
    }

    fn own(&self, p: [f64; 2]) -> [f64; 2] {
        let (s, c) = self.turned.sin_cos();
        [p[0] * c + p[1] * s, -p[0] * s + p[1] * c]
    }

    /// Blades over a place. Gives the litres that they cut.
    fn mow(&mut self, at: [f64; 2]) -> f64 {
        let p = self.own(at);
        let (w, r) = ((self.size[0] / Self::CELL) as i64, BLADES / 2.0);
        let mut off = 0.0;
        let near = |v: f64, size: f64| ((v + size / 2.0 - r) / Self::CELL) as i64..=((v + size / 2.0 + r) / Self::CELL) as i64;
        for y in near(p[1], self.size[1]) {
            for x in near(p[0], self.size[0]) {
                let q = [(x as f64 + 0.5) * Self::CELL - self.size[0] / 2.0, (y as f64 + 0.5) * Self::CELL - self.size[1] / 2.0];
                if x < 0 || y < 0 || x >= w || (y * w + x) as usize >= self.high.len() || (q[0] - p[0]).hypot(q[1] - p[1]) > r {
                    continue;
                }
                let h = &mut self.high[(y * w + x) as usize];
                off += (*h - 0.035).max(0.0) * Self::CELL * Self::CELL * 1000.0;
                *h = h.min(0.035);
            }
        }
        off
    }

    fn share(&self) -> f64 {
        let (mut all, mut short) = (0, 0);
        let w = (self.size[0] / Self::CELL) as usize;
        for (i, h) in self.high.iter().enumerate() {
            let q = [((i % w) as f64 + 0.5) * Self::CELL - self.size[0] / 2.0, ((i / w) as f64 + 0.5) * Self::CELL - self.size[1] / 2.0];
            if (q[0] - self.bed[0]).hypot(q[1] - self.bed[1]) > self.bed[2] {
                all += 1;
                short += (*h < 0.06) as i32;
            }
        }
        short as f64 / all as f64
    }

    fn picture(&self) {
        let w = (self.size[0] / Self::CELL) as usize;
        for row in self.high.chunks(w).step_by(3) {
            println!("{}", row.iter().step_by(2).map(|h| if *h < 0.06 { '.' } else { '#' }).collect::<String>());
        }
    }
}

struct Yard {
    b: Board,
    c: Craft,
    g: Garden,
    said: String,
    /// Litres that are cut and not yet felt by the blades.
    cut: f64,
    time: f64,
    /// Something round that stands in the way: place and radius.
    toy: Option<([f64; 2], f64)>,
}

impl Yard {
    fn step(&mut self) {
        self.c.step(&mut self.b);
        let (_, yaw) = (0, heading(&self.c));
        let s = yaw.to_radians();
        // North is at -z. The board's columns run to the mower's right, so its x axis looks 90 degrees further.
        let mag = [-20.0 * s.sin(), 20.0 * s.cos(), -43.0];
        let e = self.c.env(&Env { mag, heading: yaw, ..Env::default() });
        self.b.step(&e);
        self.time += 1e-3;
        let ms = (self.time * 1e3).round() as u64;
        if ms % 8 == 0 {
            let at = [self.c.at[0], self.c.at[2]];
            let p = self.g.own(at);
            self.g.near = self.g.near.min((p[0] - self.g.bed[0]).hypot(p[1] - self.g.bed[1]));
            if look(&self.b, DECK).level > 1.0 {
                self.cut += self.g.mow(at);
            }
            // The blades feel it spread over a while, as the grass comes in.
            self.cut *= 0.92;
            self.b.set_axis(DECK, 0, self.cut / 0.1);
            let near = self.toy.is_some_and(|(p, r)| (at[0] - p[0]).hypot(at[1] - p[1]) < r + HOOP + 0.01);
            self.b.set_axis(DECK, 1, near as u8 as f64);
        }
        if ms % 500 == 0 && std::env::var_os("TRACE").is_some() {
            let p = self.g.own([self.c.at[0], self.c.at[2]]);
            println!("{:.1} {:.2} {:.2} looks {:.0} wheels {:.1} {:.1}", self.time, p[0], p[1], heading(&self.c) - self.g.turned.to_degrees(), look(&self.b, LEFT).level, look(&self.b, RIGHT).level);
        }
        if ms % 50 == 0 {
            self.said += &String::from_utf8_lossy(&self.b.serial_take(1));
        }
    }

    /// Sticks: right, ahead, learn, go. None is a transmitter that is switched off.
    fn sticks(&mut self, s: Option<[f64; 4]>) {
        self.b.set_axis(RX, 7, s.is_some() as u8 as f64);
        for (i, v) in s.iter().flat_map(|s| [0, 1, 4, 5].into_iter().zip(*s)) {
            self.b.set_axis(RX, i, v);
        }
    }

    fn wait(&mut self, seconds: f64) {
        (0..(seconds * 1e3) as usize).for_each(|_| self.step());
    }

    /// Drives it by hand to a place in the garden's own axes, as a player would by sight.
    fn steer(&mut self, to: [f64; 2], learn: f64) {
        let to = self.g.world(to);
        for i in 0..1500 {
            if i % 100 == 99 && std::env::var_os("TELL").is_some() {
                println!("{:.1} at {:.2?} looks {:.0} chip {:?} motors {:.1} {:.1}: {}", self.time, self.c.at, heading(&self.c), look(&self.b, 1), look(&self.b, LEFT).level, look(&self.b, RIGHT).level, self.said);
                self.said.clear();
            }
            let d = [to[0] - self.c.at[0], to[1] - self.c.at[2]];
            if d[0].hypot(d[1]) < 0.12 {
                return;
            }
            let want = d[0].atan2(-d[1]).to_degrees();
            let off = (want - heading(&self.c) + 540.0).rem_euclid(360.0) - 180.0;
            let gas = if off.abs() > 40.0 { 0.0 } else { 0.6 };
            self.sticks(Some([(off / 40.0).clamp(-0.5, 0.5), gas, learn, -1.0]));
            self.wait(0.02);
        }
        panic!("never got to {to:?}, at {:?}", self.c.at);
    }

    fn until(&mut self, word: &str, seconds: f64) -> f64 {
        let start = self.time;
        while !self.said.contains(word) {
            if self.time - start > seconds {
                self.g.picture();
                panic!("no {word} in {seconds} s, at {:.2?} looking {:.0}: {}", self.c.at, heading(&self.c), self.said);
            }
            self.wait(0.05);
        }
        self.time - start
    }
}

fn heading(c: &Craft) -> f64 {
    let f = c.turn.rotate([0.0, 0.0, -1.0]);
    f[0].atan2(-f[2]).to_degrees()
}

fn yard(name: &str, g: Garden) -> Yard {
    let mut n = Nets::default();
    let mut b = board(name);
    b.rewire(electronics(&mut n));
    b.set_input(PACK, 1.0);
    b.set_usb(1, true);
    run(&mut b, 300, &Env::default());
    b.serial_take(1); // what an empty chip says
    if let Some(r) = b.upload(1, &root().join("build/examples/mower"), "mower", &boot_app0()) {
        r.unwrap();
    }
    // The cable stays in, to hear what it says.
    let mut c = frame();
    c.put([0.0, 0.05, 0.0], Quat([0.0, 0.0, 0.0, 1.0]), [0.0; 3], [0.0; 3]);
    Yard { b, c, g, said: String::new(), cut: 0.0, time: 0.0, toy: None }
}

#[test]
fn a_mower_learns_a_lawn_and_mows_it() {
    bases().push(Base { east: 3.0, north: 5.0, off: [0.6, -0.4, 0.2] });
    let mut y = yard("mower", Garden::new([4.0, 3.2], 0.3, [0.5, 0.2, 0.45]));
    y.sticks(Some([0.0, 0.0, -1.0, -1.0]));
    let started = std::time::Instant::now();
    y.wait(25.0);
    println!("25 s took {:?}. {}", started.elapsed(), y.said);
    println!("fix {}, at {:.3?}, deck {:?}", look(&y.b, 3).level, y.c.at, look(&y.b, DECK));
    assert_eq!(look(&y.b, 3).level, 4.0);
    y.until("Exact", 1.0);
    let first = y.c.at;
    y.sticks(Some([0.0, 0.6, -1.0, -1.0]));
    y.wait(1.5);
    println!("ahead: from {first:.2?} to {:.2?}, looks {:.0}", y.c.at, heading(&y.c));
    assert!(y.c.at[2] < first[2] - 0.3, "it goes ahead");
    y.sticks(Some([0.4, 0.0, -1.0, -1.0]));
    y.wait(0.5);
    println!("to the right: looks {:.0}", heading(&y.c));
    assert!(heading(&y.c) > 10.0, "it turns right");
    // Once around the lawn, with the middle of the mower 15 cm inside, and then around the bed.
    let (w, h) = (2.0 - 0.13, 1.6 - 0.13);
    y.steer([-w, h], -1.0);
    for p in [[w, h], [w, -h], [-w, -h], [-w, h]] {
        y.steer(p, 1.0);
    }
    y.sticks(Some([0.0, 0.0, -1.0, -1.0]));
    y.until("A lawn", 2.0);
    let r = 0.45 + 0.24;
    let round = |k: usize| [0.5 + r * (k as f64 * 0.5236).cos(), 0.2 + r * (k as f64 * 0.5236).sin()];
    y.steer(round(0), -1.0);
    y.g.near = 9.0;
    (1..=12).for_each(|k| y.steer(round(k), 1.0));
    y.sticks(Some([0.0, 0.0, -1.0, -1.0]));
    y.until("A bed", 2.0);
    println!("learned after {:.0} s: {}", y.time, y.said);
    let shown = std::mem::replace(&mut y.g.near, 9.0);
    y.sticks(Some([0.0, 0.0, -1.0, 1.0]));
    y.wait(0.5);
    y.sticks(None);
    let before = look(&y.b, PACK).level;
    let took = y.until("Done", 200.0);
    y.g.picture();
    println!("{:.0} s for {:.1} % of it, {:.1} % of the battery, real time {:?}\n{}", took, y.g.share() * 100.0,
        (before - look(&y.b, PACK).level) * 100.0, started.elapsed(), y.said);
    assert!(y.g.share() > 0.95, "{}", y.g.share());
    println!("{:.2} m from the middle of the bed, and {shown:.2} m when it was shown", y.g.near);
    assert!(y.g.near > shown - 0.04 && y.g.near > 0.45 * 0.86 + BLADES / 2.0, "the flowers");
}
