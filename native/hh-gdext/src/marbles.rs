//! Godot's view of the marbles on a frame.

use crate::craft::CraftSim;
use godot::prelude::*;
use hh_sim::craft::marbles::Marble;
use hh_sim::rocket::Quat;

fn v3(v: Vector3) -> [f64; 3] {
    [v.x as f64, v.y as f64, v.z as f64]
}

fn vec(v: [f64; 3]) -> Vector3 {
    Vector3::new(v[0] as f32, v[1] as f32, v[2] as f32)
}

fn list(out: &mut PackedFloat32Array, id: u32, at: [f64; 3], q: Quat) {
    for v in [id as f64, at[0], at[1], at[2], q.0[0], q.0[1], q.0[2], q.0[3]] {
        out.push(v as f32);
    }
}

#[godot_api(secondary)]
impl CraftSim {
    /// Puts a marble on it: a number that no other has, its radius and weight, where it is in the world, how
    /// fast, and its colour.
    #[func]
    fn add_marble(&self, id: i64, r: f64, mass: f64, at: Vector3, vel: Vector3, tint: Color) {
        self.with(|c| {
            c.run.marbles.retain(|m| m.id != id as u32);
            c.run.marbles.push(Marble::new(id as u32, r, mass, [tint.r as f64, tint.g as f64, tint.b as f64], v3(at), v3(vel)));
            c.wake();
        });
    }

    /// Takes one off again. Gives where it is and how fast, or nothing.
    #[func]
    fn take_marble(&self, id: i64) -> VarDictionary {
        self.with(|c| {
            let i = c.run.marbles.iter().position(|m| m.id == id as u32);
            i.map(|i| {
                let m = c.run.marbles.remove(i);
                c.wake();
                vdict! { "at" => vec(m.at), "vel" => vec(m.vel), "spin" => vec(m.spin) }
            })
            .unwrap_or_default()
        })
    }

    /// Eight numbers for each marble: which it is, where it was at a millisecond of the frame's clock, and how it
    /// was turned.
    #[func]
    fn marbles(&self, ms: i64) -> PackedFloat32Array {
        self.with(|c| {
            let mut out = PackedFloat32Array::new();
            let ago = (c.clock() as i64 - ms).max(0) as usize;
            for m in &c.run.marbles {
                let (at, turn) = c.run.was(m, ago);
                list(&mut out, m.id, at, turn);
            }
            out
        })
    }

    /// The same in the frame's own axes, as they are now.
    #[func]
    fn marbles_on(&self) -> PackedFloat32Array {
        self.with(|c| {
            let mut out = PackedFloat32Array::new();
            let (at, turn) = (c.origin(), c.turn);
            for m in &c.run.marbles {
                let d = [m.at[0] - at[0], m.at[1] - at[1], m.at[2] - at[2]];
                list(&mut out, m.id, turn.unrotate(d), m.turn);
            }
            out
        })
    }

    /// Pulls a catapult back, or lets go of it.
    #[func]
    fn pull(&self, spring: i64, back: bool) {
        self.with(|c| {
            if back { c.run.pull(spring as usize) } else { c.run.let_go(spring as usize) }
            c.wake();
        });
    }

    /// How far each catapult is pulled back, in radians, and 1 for those whose latch holds them.
    #[func]
    fn springs(&self) -> PackedFloat64Array {
        self.with(|c| c.run.springs.iter().flat_map(|s| [s.angle, s.caught as u8 as f64]).collect())
    }

    /// The loudest click since the last call: [where, metres a second], or nothing.
    #[func]
    fn click(&self) -> VarArray {
        self.with(|c| c.run.click()).map_or_else(VarArray::new, |(at, v)| varray![vec(at), v])
    }

    /// How loud marbles roll on it, about 1 for two at a metre a second.
    #[func]
    fn hum(&self) -> f64 {
        self.with(|c| c.run.hum())
    }
}
