//! Godot's view of what a printed part is worth on a rocket.

use godot::prelude::*;
use hh_sim::printed::{self, Made};
use hh_sim::rocket::{Fin, Front};

use crate::num;
use crate::shapes::tris;

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct Printed {}

#[godot_api]
impl Printed {
    /// A shape as a fin of `mass` kg: it lies flat, with its root on the left and the nose towards +y. `made`:
    /// strong and stiff and between (see Prints.STUFF), infill, down. Empty when it can't be one. Metres and kg:
    /// mass, centre, span, area, sweep, lift, reach, drag, flutter (m/s), holds (N m), and base: where its
    /// root begins in the shape's own space.
    #[func]
    fn fin(faces: PackedVector3Array, mass: f64, made: VarDictionary) -> VarDictionary {
        let down = made.get("down").and_then(|v| v.try_to::<Vector3>().ok()).unwrap_or(Vector3::new(0.0, 0.0, -1.0));
        let m = Made {
            strong: num(&made, "strong", 50.0),
            between: num(&made, "between", 0.55),
            stiff: num(&made, "stiff", 1.28),
            infill: num(&made, "infill", 0.15),
            down: [down.x as f64, down.y as f64, down.z as f64],
        };
        match printed::fin(&tris(&faces), mass, &m) {
            Some(f) => vdict! {
                "mass" => f.mass, "centre" => f.centre, "span" => f.span, "area" => f.area, "sweep" => f.sweep,
                "lift" => f.lift, "reach" => f.reach, "drag" => f.drag, "flutter" => f.flutter, "holds" => f.holds, "base" => f.foot,
            },
            None => VarDictionary::new(),
        }
    }

    /// A shape as a nose or a bay that stands on z, for what is above `seam`. In mm: length, wide and top (radius
    /// above the seam and at the upper end), inside and outside (of the skirt below it), lift; and blunt, 0 to 1.
    #[func]
    fn cone(faces: PackedVector3Array, seam: f64) -> VarDictionary {
        let c = printed::cone(&tris(&faces), seam);
        vdict! { "length" => c.length, "wide" => c.wide, "top" => c.top, "inside" => c.inside, "outside" => c.outside, "lift" => c.lift, "blunt" => c.blunt }
    }

    /// From and to which height, above the lower end, a board of that width can stand in the middle of it.
    #[func]
    fn room(faces: PackedVector3Array, wide: f64) -> Vector2 {
        let (a, b) = printed::room(&tris(&faces), wide);
        Vector2::new(a as f32, b as f32)
    }
}

/// The `fin` of a stage, as `Printed.fin` gave it, with `foot`: where on the stage its root begins.
pub fn fin_of(d: &VarDictionary) -> Option<Fin> {
    let d = d.get("fin")?.try_to::<VarDictionary>().ok()?;
    let n = |k: &str| num(&d, k, 0.0);
    (n("span") > 0.0 && n("area") > 0.0).then(|| Fin {
        mass: n("mass"),
        centre: n("centre"),
        span: n("span"),
        area: n("area"),
        sweep: n("sweep"),
        lift: n("lift"),
        reach: n("reach"),
        drag: n("drag"),
        flutter: n("flutter"),
        holds: n("holds"),
        foot: n("foot"),
    })
}

/// The `front` of a design: mass, centre, lift, board, blunt, side.
pub fn front_of(d: &VarDictionary) -> Option<Front> {
    let d = d.get("front")?.try_to::<VarDictionary>().ok()?;
    let n = |k: &str| num(&d, k, 0.0);
    Some(Front { mass: n("mass"), centre: n("centre"), lift: n("lift"), board: n("board"), blunt: n("blunt"), side: n("side") })
}
