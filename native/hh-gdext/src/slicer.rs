//! Godot's view of what a 3D printer makes of a shape.

use godot::prelude::*;
use hh_sim::print::{self, Settings};

use crate::shapes::tris;

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct Slicer {}

#[godot_api]
impl Slicer {
    /// Cuts a shape that stands on z = 0 into layers. `settings`: infill (0 to 1), walls and brim in mm, supports.
    /// Gives "part" and "extra" in mm3 of plastic, the seconds a real printer spends "melting" it and "moving", "foot" in mm2, "hold" in mm, "hanging" (places without
    /// anything below), "air" (the height where that ruins the print, -1 for never), "pillars" of support (x, y,
    /// from, to), and for each layer: "tops", the share of plastic "used" by then, and where its points
    /// "start" in "path".
    #[func]
    fn plan(faces: PackedVector3Array, settings: VarDictionary) -> VarDictionary {
        let n = |k: &str, or: f64| settings.get(k).and_then(|v| v.try_to::<f64>().ok().or(v.try_to::<i64>().ok().map(|i| i as f64))).unwrap_or(or);
        let base = Settings::default();
        let s = Settings { infill: n("infill", base.infill), walls: n("walls", base.walls), brim: n("brim", 0.0), supports: settings.get("supports").is_some_and(|v| v.booleanize()) };
        let p = print::plan(&tris(&faces), &s);
        let all = (p.part + p.extra).max(1e-9);
        let mut sum = 0.0;
        let used: PackedFloat32Array = p.layers.iter().map(|l| {
            sum += l.mm3 / all;
            sum as f32
        }).collect();
        let mut at = 0;
        let start: PackedInt32Array = p.layers.iter().map(|l| {
            at += l.path.len() as i32;
            at - l.path.len() as i32
        }).collect();
        let spot = |v: &[f64; 3]| Vector3::new(v[0] as f32, v[1] as f32, v[2] as f32);
        vdict! {
            "part" => p.part,
            "extra" => p.extra,
            "melting" => p.melting,
            "moving" => p.moving,
            "foot" => p.foot,
            "hold" => p.hold,
            "air" => p.air.unwrap_or(-1.0),
            "hanging" => &p.hanging.iter().map(spot).collect::<PackedVector3Array>(),
            "pillars" => &p.pillars.iter().map(|q| Vector4::new(q[0] as f32, q[1] as f32, q[2] as f32, q[3] as f32)).collect::<PackedVector4Array>(),
            "tops" => &p.layers.iter().map(|l| l.top as f32).collect::<PackedFloat32Array>(),
            "used" => &used,
            "start" => &start,
            "path" => &p.layers.iter().flat_map(|l| &l.path).map(|q| Vector2::new(q[0] as f32, q[1] as f32)).collect::<PackedVector2Array>(),
        }
    }
}
