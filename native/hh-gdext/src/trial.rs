//! `Trial` works a circuit through at once: a loose part under the multimeter, or the inside of an
//! old radio. The layout is the JSON that `BoardSim.rewire` takes, where a part can also have a
//! "worn" ({"fault", "amount"}), an "input" (three numbers) and a "charge".

use godot::prelude::*;
use hh_sim::worn;

#[derive(GodotClass)]
#[class(no_init, base = RefCounted)]
struct Trial;

#[godot_api]
impl Trial {
    /// Switches it all on and waits `ms` milliseconds. Returns "parts", by number, each with
    /// "powered", "broken", "level", "volts" and "amps", and "volts" with the volts at each of
    /// `holes`, against the first of them. Empty when the layout makes no sense.
    #[func]
    fn run(layout: GString, ms: i64, holes: PackedInt32Array) -> VarDictionary {
        let mut out = VarDictionary::new();
        let mut trial = match worn::Trial::new(&layout.to_string()) {
            Ok(t) => t,
            Err(e) => {
                godot_error!("trial: {e}");
                return out;
            }
        };
        trial.run(ms.clamp(1, 20_000) as usize);
        let mut parts = VarDictionary::new();
        for (id, l) in trial.looks() {
            let mut d = VarDictionary::new();
            d.set("powered", l.powered);
            d.set("broken", l.broken);
            d.set("level", l.level);
            d.set("volts", l.volts);
            d.set("amps", l.amps);
            parts.set(id as i64, &d);
        }
        let ground = holes.get(0).unwrap_or(0) as u16;
        let volts: Vec<f64> = holes.as_slice().iter().map(|&h| trial.volts(h as u16, ground).unwrap_or(0.0)).collect();
        out.set("parts", &parts);
        out.set("volts", &PackedFloat64Array::from(volts));
        out
    }

    /// What a multimeter shows between two holes, with its dial at "volts", "ohms", "diode" or
    /// "farads". Infinite where nothing gets through, which the meter shows as OL.
    #[func]
    fn read(layout: GString, dial: GString, red: i64, black: i64) -> f64 {
        worn::read(&layout.to_string(), &dial.to_string(), red as u16, black as u16).unwrap_or_else(|e| {
            godot_error!("trial: {e}");
            f64::NAN
        })
    }
}
