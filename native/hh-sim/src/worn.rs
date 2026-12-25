//! Parts that had a life before this one: what wear does to them in a circuit, and a trial run that
//! a multimeter can be held to. A fault belongs to the part, so it comes along wherever the part goes.

use crate::board::{Board, BoardDef, COPPER, Config, Look, PartDef};
use crate::devices::Env;
use serde::Deserialize;
use std::collections::{BTreeMap, HashMap};

/// What is wrong with a used part. No fault at all is a part as good as new.
#[derive(Deserialize, Clone, Debug, Default, PartialEq)]
pub struct Worn {
    /// "dead": broken inside, no contact. "short": its two ends touch. "weak": it still does its work,
    /// but less of it. "stuck": a motor that can't turn, or a button that stays pressed.
    #[serde(default)]
    pub fault: String,
    /// How weak: 0 is as new, 1 is nothing left.
    #[serde(default)]
    pub amount: f64,
}

impl Worn {
    pub fn is(&self, fault: &str) -> bool {
        self.fault == fault
    }

    /// What is left of a weak part's strength, from 0.02 to 1.
    pub fn left(&self) -> f64 {
        if self.is("weak") { (1.0 - self.amount).clamp(0.02, 1.0) } else { 1.0 }
    }
}

/// The two pins that touch inside a shorted part.
pub fn ends(kind: &str) -> Option<(&'static str, &'static str)> {
    Some(match kind {
        "capacitor" => ("1", "2"),
        "diode" | "led" => ("A", "K"),
        "npn" => ("C", "E"),
        "mosfet" => ("D", "S"),
        "buzzer" => ("+", "-"),
        "lm7805" | "ld1117" => ("IN", "GND"),
        "buck" => ("IN+", "IN-"),
        _ => return None,
    })
}

/// What a layout says about a part besides its kind and its pins.
#[derive(Deserialize)]
struct Extra {
    id: u32,
    worn: Option<Worn>,
    input: Option<[f64; 3]>,
    charge: Option<f64>,
}

#[derive(Deserialize)]
struct Extras {
    parts: Vec<Extra>,
}

fn extras(layout: &str) -> Vec<Extra> {
    serde_json::from_str::<Extras>(layout).map(|e| e.parts).unwrap_or_default()
}

/// The worn parts of a layout: the "worn" of each part that has one.
pub fn of(layout: &str) -> HashMap<u32, Worn> {
    extras(layout).into_iter().filter_map(|e| Some((e.id, e.worn?))).collect()
}

/// A circuit that is worked through at once, not in step with the game: a loose part under the
/// multimeter, or the inside of a radio that is being repaired.
pub struct Trial {
    board: Board,
}

/// Number of the meter's own parts. Nothing in a garage gets this far.
const METER: u32 = u32::MAX - 1;
/// Holes for the meter, away from the ones that layouts use.
const LEAD: u16 = COPPER + 3000;

impl Trial {
    /// A layout as `Board::rewire` takes it, in which parts can also have a "worn", an "input" (what
    /// is switched on, and how far a knob is turned) and a "charge".
    pub fn new(layout: &str) -> Result<Self, String> {
        let def: BoardDef = serde_json::from_str(layout).map_err(|e| e.to_string())?;
        Ok(Self::with(def, extras(layout)))
    }

    fn with(def: BoardDef, extras: Vec<Extra>) -> Self {
        let mut board = Board::new(Config { emulator: Default::default(), save_dir: Default::default(), ssid: String::new(), password: String::new() });
        board.set_worn(extras.iter().filter_map(|e| Some((e.id, e.worn.clone()?))).collect());
        board.rewire(def);
        for e in extras {
            for (axis, v) in e.input.into_iter().flatten().enumerate() {
                board.set_axis(e.id, axis, v);
            }
            if let Some(c) = e.charge {
                board.set_charge(e.id, c);
            }
        }
        Trial { board }
    }

    pub fn run(&mut self, ms: usize) {
        for _ in 0..ms {
            self.board.step(&Env::default());
        }
    }

    pub fn looks(&self) -> Vec<(u32, Look)> {
        self.board.looks()
    }

    pub fn volts(&self, red: u16, black: u16) -> Option<f64> {
        self.board.volts(red, black)
    }
}

/// What a multimeter shows between two holes of a layout, by the setting of its dial: "volts",
/// "ohms", "diode" (the volts a diode or an LED takes) or "farads". Infinity is a line that is
/// open. Except for volts, the meter feeds the circuit itself, from its own small battery.
pub fn read(layout: &str, dial: &str, red: u16, black: u16) -> Result<f64, String> {
    let mut def: BoardDef = serde_json::from_str(layout).map_err(|e| e.to_string())?;
    let part = |id: u32, kind: &str, value: f64, pins: [(&str, u16); 2]| PartDef {
        id,
        kind: kind.into(),
        value,
        color: String::new(),
        pins: pins.iter().map(|(n, h)| (n.to_string(), *h)).collect::<BTreeMap<_, _>>(),
        place: 0,
    };
    if dial == "volts" {
        // Ten million ohms of its own keep a line that leads nowhere at zero.
        def.parts.push(part(METER, "resistor", 1e7, [("1", red), ("2", black)]));
        let mut t = Trial::with(def, extras(layout));
        t.run(60);
        return Ok(t.volts(red, black).unwrap_or(0.0));
    }
    // The largest capacitor between the two leads says how long to wait for the reading.
    let largest = def.parts.iter().filter(|p| p.kind == "capacitor").map(|p| p.value).fold(0.0, f64::max);
    let (volts, ohms, ms) = match dial {
        "diode" => (3.4, 1000.0, 200),
        "farads" => {
            let ohms = (0.02 / largest.max(1e-12)).clamp(10.0, 1e7);
            (1.0, ohms, ((ohms * largest * 1e3).round() as usize).clamp(2, 20))
        }
        _ => (0.4, 100.0, if largest > 0.0 { 1200 } else { 60 }),
    };
    def.parts.push(part(METER, "psu", 0.0, [("+", LEAD), ("-", black)]));
    def.parts.push(part(METER - 1, "resistor", ohms, [("1", LEAD), ("2", red)]));
    let mut extras = extras(layout);
    extras.push(Extra { id: METER, worn: None, input: Some([1.0, volts, 0.5]), charge: None });
    let mut t = Trial::with(def, extras);
    t.run(ms);
    let v = t.volts(red, black).unwrap_or(volts);
    let from = t.volts(LEAD, black).unwrap_or(volts);
    let amps = (from - v) / ohms;
    Ok(match dial {
        "diode" if v < 3.3 => v,
        "diode" => f64::INFINITY,
        "farads" => {
            // Charging goes in steps of a millisecond, each of which closes the same share of the gap.
            let gap = (1.0 - v / from).clamp(0.0, 1.0);
            let size = 1e-3 / (ohms * (gap.max(1e-9).powf(-1.0 / ms as f64) - 1.0).max(1e-15));
            // Far too large to be true is one that is shorted.
            if gap < 1e-9 { 0.0 } else if size > largest * 20.0 { f64::INFINITY } else { size }
        }
        _ if v / amps.max(1e-15) > 2e7 => f64::INFINITY,
        _ => (v / amps).max(0.0),
    })
}
