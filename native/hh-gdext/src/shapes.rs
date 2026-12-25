//! Godot's view of solid shapes. A shape is a list of corners, three for each triangle, in millimetres
//! with z up. They go round against the clock when seen from outside, as in an STL file.

use godot::prelude::*;
use hh_sim::shape::{self, Tri, V3};

fn from(v: Vector3) -> V3 {
    [v.x as f64, v.y as f64, v.z as f64]
}

fn to(v: V3) -> Vector3 {
    Vector3::new(v[0] as f32, v[1] as f32, v[2] as f32)
}

pub fn tris(faces: &PackedVector3Array) -> Vec<Tri> {
    faces.as_slice().chunks_exact(3).map(|c| [from(c[0]), from(c[1]), from(c[2])]).collect()
}

#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct Triangles {}

#[godot_api]
impl Triangles {
    /// The "faces" in an STL file, or the "error" that says why there are none.
    #[func]
    fn read_stl(bytes: PackedByteArray) -> VarDictionary {
        match shape::read_stl(bytes.as_slice()) {
            Ok(t) => vdict! { "faces" => &t.into_iter().flatten().map(to).collect::<PackedVector3Array>() },
            Err(e) => vdict! { "error" => &GString::from(&e) },
        }
    }

    #[func]
    fn write_stl(faces: PackedVector3Array) -> PackedByteArray {
        shape::write_stl(&tris(&faces)).into()
    }

    /// "volume" in cubic millimetres, its "middle", the "low" and "high" corners of the space it takes up, and how
    /// many edges are "open": 0 when its skin has no holes.
    #[func]
    fn measure(faces: PackedVector3Array) -> VarDictionary {
        let t = tris(&faces);
        let ((volume, middle), (low, high)) = (shape::volume(&t), shape::bounds(&t));
        vdict! { "volume" => volume, "middle" => to(middle), "low" => to(low), "high" => to(high), "open" => shape::open_edges(&t) as i64 }
    }

    /// A normal for each corner; edges flatter than `crease` degrees look round.
    #[func]
    fn shade(faces: PackedVector3Array, crease: f64) -> PackedVector3Array {
        shape::shade(&tris(&faces), crease).into_iter().map(to).collect()
    }

    /// The lines to draw a shape with, two ends each: edges that bend by more than `crease` degrees.
    #[func]
    fn edges(faces: PackedVector3Array, crease: f64) -> PackedVector3Array {
        shape::edges(&tris(&faces), crease).into_iter().flatten().map(to).collect()
    }

    /// The first thing a ray hits: "at" and "normal". Empty when it hits nothing.
    #[func]
    fn hit(faces: PackedVector3Array, start: Vector3, dir: Vector3) -> VarDictionary {
        let t = tris(&faces);
        let (o, d) = (from(start), shape::unit(from(dir)));
        match shape::hit(&t, o, d) {
            Some((far, i)) => vdict! { "at" => to(shape::add(o, shape::mul(d, far))), "normal" => to(shape::normal(&t[i])) },
            None => VarDictionary::new(),
        }
    }
}
