//! Godot's view of what the player builds to drive and fly.

use godot::prelude::*;
use hh_sim::board::Board;
use hh_sim::craft::meet::{Cell, gather};
use hh_sim::craft::{Craft, CraftDef, Ground, Happened, Shape, Solid, Zone};
use hh_sim::devices::Env;
use hh_sim::rocket::Quat;
use std::sync::Arc;

pub type Shared = Arc<Cell>;

/// A millisecond of a craft and of the board that rides on it, one after the other. Craft that are close to it
/// move along with it.
pub fn step(craft: &Shared, board: &mut Board, envs: &[Env]) {
    if !craft.step(board) {
        return board.step_all(envs);
    }
    let felt: Vec<Env> = craft.craft.lock().unwrap().as_ref().map_or_else(|| envs.to_vec(), |c| envs.iter().map(|e| c.env(e)).collect());
    board.step_all(&felt);
}

fn v3(v: Vector3) -> [f64; 3] {
    [v.x as f64, v.y as f64, v.z as f64]
}

fn vec(v: [f64; 3]) -> Vector3 {
    Vector3::new(v[0] as f32, v[1] as f32, v[2] as f32)
}

fn turn(b: Basis) -> Quat {
    let q = b.orthonormalized().get_quaternion();
    Quat([q.x as f64, q.y as f64, q.z as f64, q.w as f64])
}

fn frame(at: [f64; 3], q: Quat) -> Transform3D {
    let q = Quaternion::new(q.0[0] as f32, q.0[1] as f32, q.0[2] as f32, q.0[3] as f32);
    Transform3D::new(Basis::from_quaternion(q), vec(at))
}

/// One thing built from parts. Without a board on it, `advance` moves it; with one, the board does.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
pub struct CraftSim {
    inner: Shared,
}

impl CraftSim {
    pub fn shared(&self) -> Shared {
        self.inner.clone()
    }

    pub(crate) fn with<T: Default>(&self, f: impl FnOnce(&mut Craft) -> T) -> T {
        self.inner.craft.lock().unwrap().as_mut().map(f).unwrap_or_default()
    }
}

#[godot_api]
impl CraftSim {
    /// Builds it from JSON, see `CraftDef`. One that was there before hands on how it moves. Gives
    /// what is wrong with the JSON, or nothing.
    #[func]
    fn build(&mut self, json: GString) -> GString {
        let def: CraftDef = match serde_json::from_str(&json.to_string()) {
            Ok(d) => d,
            Err(e) => return GString::from(&e.to_string()),
        };
        let mut craft = Craft::new(def);
        let mut inner = self.inner.craft.lock().unwrap();
        if let Some(old) = inner.as_ref() {
            craft.follow_on(old);
        }
        *inner = Some(craft);
        GString::new()
    }

    /// Puts its origin somewhere, moving with these speeds.
    #[func]
    fn put(&self, at: Transform3D, vel: Vector3, spin: Vector3) {
        self.with(|c| c.put(v3(at.origin), turn(at.basis), v3(vel), v3(spin)));
    }

    /// What is around it: solids as {key, shape, at, size or points, vel, ground}, a floor with the middle and
    /// the size of its "hole" and "hole_size" as well and its top at its own height 0, stretches of other
    /// ground as {at, size, yaw, ring, ground}, and the wind. Kinds of ground: 0 concrete, 1 grass,
    /// 2 gravel, 3 wood, 4 slippery.
    #[func]
    fn surround(&self, solids: Array<VarDictionary>, zones: Array<VarDictionary>, wind: Vector3) {
        let of = |d: &VarDictionary, k: &str| d.get(k).and_then(|v| v.try_to::<Vector3>().ok()).unwrap_or_default();
        let int = |d: &VarDictionary, k: &str| d.get(k).and_then(|v| v.try_to::<i64>().ok()).unwrap_or_default();
        let list: Vec<Solid> = solids
            .iter_shared()
            .map(|d| {
                let at = d.get("at").and_then(|v| v.try_to::<Transform3D>().ok()).unwrap_or_default();
                let size = v3(of(&d, "size"));
                let shape = match d.get("shape").map(|v| v.to_string()).unwrap_or_default().as_str() {
                    "box" => Shape::Box(size.map(|s| s / 2.0)),
                    "capsule" => Shape::Capsule(size[0], size[1]),
                    "floor" => {
                        let (at, wide) = (v3(of(&d, "hole")), v3(of(&d, "hole_size")));
                        Shape::Floor(size.map(|s| s / 2.0), [at[0], at[2], wide[0] / 2.0, wide[2] / 2.0])
                    }
                    "hull" => {
                        let points = d.get("points").and_then(|v| v.try_to::<PackedVector3Array>().ok()).unwrap_or_default();
                        Shape::hull(&points.as_slice().iter().map(|p| v3(*p)).collect::<Vec<_>>())
                    }
                    _ => Shape::Plane,
                };
                let ground = Ground::from(int(&d, "ground") as usize);
                Solid { key: int(&d, "key") as u64, shape, at: v3(at.origin), turn: turn(at.basis), vel: v3(of(&d, "vel")), ground }
            })
            .collect();
        let zones: Vec<Zone> = zones
            .iter_shared()
            .map(|d| {
                let (at, size) = (v3(of(&d, "at")), v3(of(&d, "size")));
                let num = |k: &str| d.get(k).and_then(|v| v.try_to::<f64>().ok()).unwrap_or_default();
                Zone { x: at[0], z: at[2], hx: size[0] / 2.0, hz: size[2] / 2.0, yaw: num("yaw"), ring: num("ring"), ground: Ground::from(int(&d, "ground") as usize) }
            })
            .collect();
        self.with(|c| (c.solids, c.zones, c.wind) = (list, zones, v3(wind)));
    }

    /// Moves one that carries no board.
    #[func]
    fn advance(&self, ms: i64) {
        self.inner.advance(ms.max(0) as usize);
    }

    /// Lets those that are close to each other move together, so that they can touch. Call it now and then with
    /// all that are free to move.
    #[func]
    fn gather(all: Array<Gd<CraftSim>>) {
        gather(&all.iter_shared().map(|c| c.bind().shared()).collect::<Vec<_>>());
    }

    /// Takes it out of its group at once, because somebody has picked it up.
    #[func]
    fn leave(&self) {
        self.inner.leave();
    }

    /// How many move together with it, itself among them.
    #[func]
    fn company(&self) -> i64 {
        self.inner.company() as i64
    }

    /// Milliseconds it has moved in all.
    #[func]
    fn clock(&self) -> i64 {
        self.with(|c| c.clock() as i64)
    }

    /// Where its origin was after so many of them, or is now if that is still to come.
    #[func]
    fn pose(&self, ms: i64) -> Transform3D {
        self.with(|c| {
            let (at, q) = c.pose(ms.max(0) as u64);
            frame(at, q)
        })
    }

    #[func]
    fn velocity(&self) -> Vector3 {
        self.with(|c| vec(c.vel))
    }

    #[func]
    fn spin(&self) -> Vector3 {
        self.with(|c| vec(c.spin))
    }

    /// Its centre of mass, in its own axes.
    #[func]
    fn middle(&self) -> Vector3 {
        self.with(|c| vec(c.middle))
    }

    #[func]
    fn mass(&self) -> f64 {
        self.with(|c| c.mass)
    }

    /// Milliseconds since it last moved.
    #[func]
    fn still(&self) -> i64 {
        self.with(|c| c.still() as i64)
    }

    /// Radians a second of each shaft, as `CraftDef` lists them.
    #[func]
    fn shafts(&self) -> PackedFloat64Array {
        self.with(|c| c.shaft_speeds().collect::<PackedFloat64Array>())
    }

    /// Radians that each shaft has turned in what holds it.
    #[func]
    fn angles(&self) -> PackedFloat64Array {
        self.with(|c| c.shaft_angles().collect::<PackedFloat64Array>())
    }

    /// The most each cut through a printed piece has been loaded so far, as a share of what breaks it.
    #[func]
    fn snaps(&self) -> PackedFloat64Array {
        self.with(|c| c.snaps().collect::<PackedFloat64Array>())
    }

    /// Radians that each blade has turned against what holds it.
    #[func]
    fn blades(&self) -> PackedFloat64Array {
        self.with(|c| c.blade_angles().collect::<PackedFloat64Array>())
    }

    /// Radians that each servo has turned its arm by.
    #[func]
    fn arms(&self) -> PackedFloat64Array {
        self.with(|c| c.arm_angles().collect::<PackedFloat64Array>())
    }

    /// Newtons that press each wheel onto the ground.
    #[func]
    fn pressed(&self) -> PackedFloat64Array {
        self.with(|c| PackedFloat64Array::from(c.pressed()))
    }

    /// Newtons that each wing lifts with.
    #[func]
    fn lifts(&self) -> PackedFloat64Array {
        self.with(|c| PackedFloat64Array::from(c.lifts()))
    }

    /// The most each joint has been loaded so far, as a share of what breaks it.
    #[func]
    fn worst(&self) -> PackedFloat64Array {
        self.with(|c| PackedFloat64Array::from(c.worst()))
    }

    /// A blow in newton seconds, at a point of the world.
    #[func]
    fn kick(&self, at: Vector3, push: Vector3) {
        self.with(|c| c.kick(v3(at), v3(push)));
    }

    /// What happened since the last call: ["broke", joint], ["bump", metres a second],
    /// ["strike", propeller, speed of its tips], ["hit", metres a second, newton seconds, where, by a blade],
    /// ["snapped", cut] or ["burst", propeller, radians a second].
    #[func]
    fn events(&self) -> VarArray {
        let mut out = VarArray::new();
        for e in self.with(|c| c.events()) {
            let one = match e {
                Happened::Broke(j) => varray!["broke", j as i64],
                Happened::Bump(v) => varray!["bump", v],
                Happened::Strike(p, v) => varray!["strike", p as i64, v],
                Happened::Snapped(c) => varray!["snapped", c as i64],
                Happened::Burst(p, v) => varray!["burst", p as i64, v],
                Happened::Hit { speed, push, at, blade } => varray!["hit", speed, push, vec(at), blade],
            };
            out.push(&one.to_variant());
        }
        out
    }
}
