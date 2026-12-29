class_name Framing
## What frames are built of: plates, tubes, brackets, wheels, and the motors and batteries that go on
## them. A frame is a list of pieces and a list of joints; frame.gd keeps them, Craft in the simulator
## moves them.
##
## Every piece says where its holes are, in metres around its own middle: {"at", "out", "wide", "deep"}.
## `out` points out of the hole, `wide` is its diameter and `deep` how much material is behind it. Two
## holes that meet face to face take a screw. "shaft" marks an axle that sticks out there, and "bore" a
## hole that goes onto one. Something else that can be mounted, like a printed part, brings a dictionary
## like those in KINDS as the "info" of its piece.

const MM := 0.001
const GRID := 0.01  ## metres from hole to hole
const M3 := 0.003
const AXLE := 0.005

## size is the box it fills, middle where that is. `strap` things have no holes and are strapped or stuck
## on anywhere. `part` things belong to the circuit: they are parts of the board on the frame.
static var KINDS := {
	"plate_60": {
		"name": "Plate, 60 x 60 mm", "price": 1.5, "pack": 2, "mass": 0.0065, "size": Vector3(60, 3, 60) * MM, "holes": _plate(5, 5),
		"about": "Plywood, 3 mm thick, with holes every 10 mm. Everything else here has its holes the same way apart.",
	},
	"plate_100": {
		"name": "Plate, 100 x 60 mm", "price": 2.0, "pack": 2, "mass": 0.011, "size": Vector3(60, 3, 100) * MM, "holes": _plate(5, 9),
		"about": "Plywood, 3 mm thick, with holes every 10 mm. A good size for a small robot.",
	},
	"plate_200": {
		"name": "Plate, 200 x 60 mm", "price": 3.0, "pack": 1, "mass": 0.022, "size": Vector3(60, 3, 200) * MM, "holes": _plate(5, 19),
		"about": "Plywood, 3 mm thick, with holes every 10 mm. The floor of a car.",
	},
	"plate_drone": {
		"name": "Drone plate, 100 mm", "price": 4.0, "pack": 1, "mass": 0.016, "size": Vector3(100, 3, 100) * MM, "holes": _plate(5, 5) + _corners(),
		"about": "Plywood, 3 mm thick. The holes in its corners stand at 45 degrees, for four tubes that go out like an X. The middle of a drone.",
	},
	"tube_100": {
		"name": "Square tube, 100 mm", "price": 1.5, "pack": 2, "mass": 0.010, "size": Vector3(10, 10, 100) * MM, "holes": _tube(9),
		"about": "Aluminium, 10 x 10 mm, with holes on all four sides. Stiff and light.",
	},
	"tube_200": {
		"name": "Square tube, 200 mm", "price": 2.5, "pack": 2, "mass": 0.019, "size": Vector3(10, 10, 200) * MM, "holes": _tube(19),
		"about": "Aluminium, 10 x 10 mm, with holes on all four sides. Stiff and light.",
	},
	"tube_300": {
		"name": "Square tube, 300 mm", "price": 3.5, "pack": 2, "mass": 0.029, "size": Vector3(10, 10, 300) * MM, "holes": _tube(29),
		"about": "Aluminium, 10 x 10 mm, with holes on all four sides. Long enough to snap things off with.",
	},
	"angle": {
		"name": "Angle bracket", "price": 1.5, "pack": 4, "mass": 0.004, "size": Vector3(20, 20, 20) * MM, "middle": Vector3(0, 10, 10) * MM,
		"holes": _pair(Vector3(0, 0, 10), Vector3.DOWN, 2) + _pair(Vector3(0, 2, 10), Vector3.UP, 2) + _pair(Vector3(0, 10, 0), Vector3.FORWARD, 2) + _pair(Vector3(0, 10, 2), Vector3.BACK, 2),
		"about": "Joins two things at a right angle, with two screws on either side.",
	},
	"standoff_20": {
		"name": "Spacer, 20 mm", "price": 1.0, "pack": 4, "mass": 0.003, "size": Vector3(5.5, 20, 5.5) * MM,
		"holes": [_hole(Vector3(0, 10, 0), Vector3.UP), _hole(Vector3(0, -10, 0), Vector3.DOWN)],
		"about": "Holds two plates 20 mm apart. Four of them make a second floor.",
	},
	"standoff_40": {
		"name": "Spacer, 40 mm", "price": 1.4, "pack": 4, "mass": 0.005, "size": Vector3(5.5, 40, 5.5) * MM,
		"holes": [_hole(Vector3(0, 20, 0), Vector3.UP), _hole(Vector3(0, -20, 0), Vector3.DOWN)],
		"about": "Holds two plates 40 mm apart, or stands under something as a leg.",
	},
	"hinge": {
		"name": "Hinge", "price": 1.2, "pack": 2, "mass": 0.004, "size": Vector3(20, 2, 40) * MM,
		"holes": _pair(Vector3(0, 1, -10), Vector3.UP, 2) + _pair(Vector3(0, -1, -10), Vector3.DOWN, 2),
		"moving": _pair(Vector3(0, 1, 10), Vector3.UP, 2) + _pair(Vector3(0, -1, 10), Vector3.DOWN, 2),
		"turns": {"pivot": Vector3.ZERO, "axis": Vector3.RIGHT},
		"about": "What is on its second half can be tilted. A rod from a servo moves it; without one it stays the way you set it.",
	},
	"steer": {
		"name": "Steering knuckle", "price": 3.0, "pack": 2, "mass": 0.012, "size": Vector3(20, 20, 14) * MM,
		"holes": _pair(Vector3(0, 10, 0), Vector3.UP, 3),
		"moving": [{"at": Vector3(13, 2.5, 0) * MM, "out": Vector3.RIGHT, "wide": AXLE, "deep": 0.0, "shaft": true}],
		"turns": {"pivot": Vector3.ZERO, "axis": Vector3.UP},
		"about": "Holds a front wheel that a servo can turn left and right.",
	},
	"axle": {
		"name": "Axle with bearing", "price": 2.0, "pack": 2, "mass": 0.010, "size": Vector3(20, 20, 14) * MM,
		"holes": _pair(Vector3(0, 10, 0), Vector3.UP, 3) + [{"at": Vector3(13, 2.5, 0) * MM, "out": Vector3.RIGHT, "wide": AXLE, "deep": 0.0, "shaft": true}],
		"about": "For a wheel that just rolls along.",
	},
	"caster": {
		"name": "Ball caster", "price": 1.5, "pack": 1, "mass": 0.009, "size": Vector3(16, 26, 26) * MM,
		"holes": _pair(Vector3(0, 13, 0), Vector3.UP, 3, Vector3.BACK), "slides": Vector3(0, -7.5, 0) * MM,
		"about": "A steel ball that rolls every way. The third leg of a robot with two wheels.",
	},
	"wheel_65": {
		"name": "Robot wheel, 65 mm", "price": 3.0, "pack": 2, "mass": 0.034, "size": Vector3(26, 65, 65) * MM, "holes": _bore(13),
		"wheel": {"r": 32.5 * MM, "w": 13.0 * MM, "tyre": {"grip": [0.8, 0.45, 0.4, 0.75, 0.2], "roll": [0.02, 0.1, 0.08, 0.02, 0.02], "bite": 7.0, "spring": 30.0}},
		"about": "A yellow rim with a rubber tyre. Fits a gear motor.",
	},
	"wheel_rc": {
		"name": "Car wheel, 66 mm", "price": 7.0, "pack": 2, "mass": 0.040, "size": Vector3(26, 66, 66) * MM, "holes": _bore(13),
		"wheel": {"r": 33.0 * MM, "w": 13.0 * MM, "tyre": {"grip": [0.95, 0.5, 0.55, 0.8, 0.2], "roll": [0.02, 0.08, 0.06, 0.02, 0.02], "bite": 9.0, "spring": 25.0}},
		"about": "Soft rubber on a white rim, for speed on tarmac.",
	},
	"prop_10l": {
		"name": "Propeller, turns left", "price": 3.0, "pack": 2, "mass": 0.011, "size": Vector3(180, 10, 180) * MM, "holes": _nut(),
		"prop": {"d": 0.254, "pitch": 0.114, "hand": 1.0},
		"about": "10 x 4.5 inches. Blows down when it turns to the left, seen from above. A drone needs two of these and two of the others.",
	},
	"prop_10r": {
		"name": "Propeller, turns right", "price": 3.0, "pack": 2, "mass": 0.011, "size": Vector3(180, 10, 180) * MM, "holes": _nut(),
		"prop": {"d": 0.254, "pitch": 0.114, "hand": -1.0},
		"about": "10 x 4.5 inches. Blows down when it turns to the right, seen from above. Its motor needs two of its wires swapped.",
	},
	"tube_700": {
		"name": "Square tube, 700 mm", "price": 6.0, "pack": 1, "mass": 0.066, "size": Vector3(10, 10, 700) * MM, "holes": _tube(69),
		"about": "Aluminium, 10 x 10 mm, with holes on all four sides. The back of a plane.",
	},
	"wing": {
		"name": "Foam wing, 1.2 m", "price": 14.0, "pack": 1, "mass": 0.130, "size": Vector3(1200, 22, 200) * MM, "middle": Vector3(0, 11, 0) * MM,
		"holes": _row(Vector3.ZERO, Vector3.DOWN, 9),
		"wings": _half(-1) + _half(1), "horn": Vector3(24, 2, 72) * MM,
		"feel": [Vector3(-595, 73, -90) * MM, Vector3(595, 73, -90) * MM, Vector3(-595, 73, 98) * MM, Vector3(595, 73, 98) * MM, Vector3(0, 21, -60) * MM],
		"turns": {"pivot": Vector3(0, 0, 56) * MM, "axis": Vector3.RIGHT},
		"about": "Both halves are bent up a little, which keeps a plane level by itself. A servo moves its two ailerons, one up and one down.",
	},
	"tailplane": {
		"name": "Tailplane", "price": 5.0, "pack": 1, "mass": 0.016, "size": Vector3(400, 4, 110) * MM,
		"holes": _row(Vector3(0, -2, 0), Vector3.DOWN, 7, 4) + _row(Vector3(0, 2, 0), Vector3.UP, 7, 4),
		"wings": [{"at": Vector3(0, 0, -27.5) * MM, "span": Vector3.LEFT, "ahead": Vector3.FORWARD, "b": 0.4, "c": 0.11, "aspect": 3.6, "camber": -0.045, "share": 0.36, "way": 1.0}],
		"horn": Vector3(12, 2, 24) * MM, "turns": {"pivot": Vector3(0, 0, 15) * MM, "axis": Vector3.RIGHT},
		"about": "Holds the nose of a plane where it is. A servo moves the elevator at its back edge: up, and the plane climbs.",
	},
	"fin": {
		"name": "Fin", "price": 4.0, "pack": 1, "mass": 0.009, "size": Vector3(4, 120, 110) * MM,
		"holes": _row(Vector3(0, -60, 0), Vector3.DOWN, 7, 4),
		"wings": [{"at": Vector3(0, 0, -27.5) * MM, "span": Vector3.UP, "ahead": Vector3.FORWARD, "b": 0.12, "c": 0.11, "aspect": 1.4, "camber": 0.0, "share": 0.36, "way": 1.0}],
		"horn": Vector3(2, -44, 24) * MM, "turns": {"pivot": Vector3(0, 0, 15) * MM, "axis": Vector3.UP},
		"about": "Keeps a plane from flying sideways. A servo moves the rudder at its back edge.",
	},
	"mount": {
		"name": "Motor mount", "price": 1.5, "pack": 1, "mass": 0.006, "size": Vector3(30, 30, 3.5) * MM, "middle": Vector3(0, -5, -2.25) * MM,
		"holes": [_hole(Vector3(0, 0, 10), Vector3.DOWN, 2), _hole(Vector3(0, 0, 20), Vector3.DOWN, 2)] + _pair(Vector3(0, -5, -4), Vector3.FORWARD.rotated(Vector3.RIGHT, deg_to_rad(-3.0)).rotated(Vector3.UP, deg_to_rad(-0.5)), 3.5),
		"about": "Goes on the end of a tube and holds a motor in front of it. It points 3 degrees down, so that a plane doesn't rear up with full power.",
	},
	"gear": {
		"name": "Landing gear", "price": 5.0, "pack": 1, "mass": 0.030, "size": Vector3(40, 2, 26) * MM, "middle": Vector3(0, -1, 0) * MM,
		"holes": _row(Vector3.ZERO, Vector3.UP, 3, 2) + [
			{"at": Vector3(100, -122, 0) * MM, "out": Vector3.RIGHT, "wide": AXLE, "deep": 0.0, "shaft": true},
			{"at": Vector3(-100, -122, 0) * MM, "out": Vector3.LEFT, "wide": AXLE, "deep": 0.0, "shaft": true}],
		"about": "Two springy legs of aluminium with an axle at each end. A little behind the point where the plane balances.",
	},
	"nose_leg": {
		"name": "Nose leg", "price": 4.0, "pack": 1, "mass": 0.014, "size": Vector3(16, 16, 26) * MM, "middle": Vector3(0, -8, 0) * MM,
		"holes": _row(Vector3.ZERO, Vector3.UP, 3, 2),
		"moving": [{"at": Vector3(-10, -132, 0) * MM, "out": Vector3.RIGHT, "wide": AXLE, "deep": 0.0, "shaft": true}],
		"horn": Vector3(-12, -14, 0) * MM, "turns": {"pivot": Vector3.ZERO, "axis": Vector3.UP},
		"about": "The front leg of a plane. The servo of the rudder can turn it as well, to steer on the ground.",
	},
	"wheel_air": {
		"name": "Foam wheel, 60 mm", "price": 3.0, "pack": 3, "mass": 0.008, "size": Vector3(16, 60, 60) * MM, "holes": _bore(8),
		"wheel": {"r": 30.0 * MM, "w": 8.0 * MM, "tyre": {"grip": [0.8, 0.5, 0.5, 0.7, 0.2], "roll": [0.02, 0.05, 0.04, 0.02, 0.02], "bite": 7.0, "spring": 22.0}},
		"about": "Weighs next to nothing. For landing gear.",
	},
	"wheel_off": {
		"name": "Off-road wheel, 70 mm", "price": 8.0, "pack": 2, "mass": 0.046, "size": Vector3(26, 70, 70) * MM, "holes": _bore(13),
		"wheel": {"r": 35.0 * MM, "w": 13.0 * MM, "tyre": {"grip": [0.7, 0.85, 0.8, 0.65, 0.2], "roll": [0.04, 0.05, 0.045, 0.04, 0.03], "bite": 7.0, "spring": 18.0}},
		"about": "Knobs that dig into grass and gravel. On tarmac they squirm, and the smooth car wheel is quicker.",
	},

	# What is on the circuit's side of things: see DriveParts.
	"gearmotor": {
		"part": true, "size": Vector3(19, 22, 70) * MM,
		"holes": _pair(Vector3(0, 14, 0), Vector3.UP, 3, Vector3.BACK) + [
			{"at": Vector3(12, 0, -20) * MM, "out": Vector3.RIGHT, "wide": AXLE, "deep": 0.0, "shaft": true},
			{"at": Vector3(-12, 0, -20) * MM, "out": Vector3.LEFT, "wide": AXLE, "deep": 0.0, "shaft": true}],
	},
	"motor380": {
		"part": true, "size": Vector3(70, 35, 60) * MM,
		"holes": _pair(Vector3(-20, 17.5, 0), Vector3.UP, 3, Vector3.BACK) + _pair(Vector3(20, 17.5, 0), Vector3.UP, 3, Vector3.BACK) + [
			{"at": Vector3(52, 0, -10) * MM, "out": Vector3.RIGHT, "wide": AXLE, "deep": 0.0, "shaft": true},
			{"at": Vector3(-52, 0, -10) * MM, "out": Vector3.LEFT, "wide": AXLE, "deep": 0.0, "shaft": true}],
	},
	"servo": {
		"part": true, "size": Vector3(23, 26, 12) * MM, "middle": Vector3(0, 13, 0) * MM,
		"holes": [_hole(Vector3(-20, 0, 0), Vector3.DOWN, 2), _hole(Vector3(20, 0, 0), Vector3.DOWN, 2)],
	},
	"esc_car": {"part": true, "strap": true, "size": Vector3(28, 14, 34) * MM, "holes": []},
	"motor2212": {
		"part": true, "size": Vector3(28, 26, 28) * MM, "middle": Vector3(0, 13, 0) * MM,
		"holes": _pair(Vector3.ZERO, Vector3.DOWN, 3) + [{"at": Vector3(0, 34, 0) * MM, "out": Vector3.UP, "wide": AXLE, "deep": 0.0, "shaft": true}],
	},
	"esc": {"part": true, "strap": true, "size": Vector3(26, 9, 48) * MM, "holes": []},
	"deck": MowParts.piece(),
	"flow": {"part": true, "strap": true, "size": Vector3(20, 9, 24) * MM, "holes": []},
	"lipo3s": {"part": true, "strap": true, "size": Vector3(34, 24, 105) * MM, "holes": []},
	"lipo2s": {"part": true, "strap": true, "size": Vector3(34, 16, 105) * MM, "holes": []},
	"lipo": {"part": true, "strap": true, "size": Vector3(35, 6, 22) * MM, "holes": []},
}
const SHELF := "Frames and wheels"


## The pieces of fighting robots stand in a file of their own.
static func _static_init() -> void:
	KINDS.merge(BotParts.pieces())
	KINDS.merge(BotParts.bodies())
	KINDS.merge(RunParts.pieces())
	KINDS.merge(LiftParts.pieces())
	KINDS.merge(Conveyor.pieces())
	KINDS.merge(LoopParts.pieces())
	KINDS.merge(LiftParts.bodies())
	KINDS.merge(ScrapParts.pieces())  # out of old cases


## What holds two pieces together: newtons to pull it off or shear it, newton metres to bend it.
const JOINTS := {
	"screw": {"name": "Screws", "pull": 420.0, "shear": 520.0, "bend": 1.6, "about": "The strongest, but only where two holes meet."},
	"glue": {"name": "Glue", "pull": 160.0, "shear": 260.0, "bend": 0.8, "wide": 0.02, "about": "Holds anything anywhere. Hard and brittle: a crash snaps it."},
	"strap": {"name": "Strap", "pull": 260.0, "shear": 230.0, "bend": 2.8, "wide": 0.03, "about": "A band around a battery or a board. Comes off again easily."},
	"press": {"name": "On its axle", "pull": 200.0, "shear": 400.0, "bend": 2.2, "wide": 0.01, "about": "Pushed onto its axle, with a nut in front."},
}
## Newton metres that each kind of servo can push with, see Frame.
const PUSH := {"servo": 0.18, "servo_big": 2.4}
## How far from each other two holes may be to count as meeting.
const MEET := 0.0008


static func _hole(at: Vector3, out: Vector3, deep := 0.0) -> Dictionary:
	return {"at": at * MM, "out": out, "wide": M3, "deep": deep * MM}


## Two holes side by side: 10 mm apart along x, or 20 mm along `way`.
static func _pair(at: Vector3, out: Vector3, deep := 0.0, way := Vector3.ZERO) -> Array:
	var off := way * 10.0 if way else Vector3.RIGHT * 5.0
	return [_hole(at - off, out, deep), _hole(at + off, out, deep)]


static func _plate(nx: int, nz: int) -> Array:
	var out := []
	for x in nx:
		for z in nz:
			var at := Vector3((x - (nx - 1) / 2) * 10, 0, (z - (nz - 1) / 2) * 10)
			out.append(_hole(at + Vector3(0, 1.5, 0), Vector3.UP, 3))
			out.append(_hole(at - Vector3(0, 1.5, 0), Vector3.DOWN, 3))
	return out


## Three holes in a row towards each corner of a plate. "turn" is the way they go, seen from above.
static func _corners() -> Array:
	var out := []
	for k in 4:
		var turn := PI / 4 + k * PI / 2
		for r in [40, 50, 60]:
			for up in [Vector3.UP, Vector3.DOWN]:
				out.append(_hole(Vector3(0, 0, r).rotated(Vector3.UP, turn) + up * 1.5, up, 3).merged({"turn": turn}))
	return out


## What goes on a motor's shaft from above.
static func _nut() -> Array:
	return [{"at": Vector3(0, -4, 0) * MM, "out": Vector3.DOWN, "wide": AXLE, "deep": 0.0, "bore": true}]


static func _tube(n: int) -> Array:
	var out := []
	for i in n:
		for d in [Vector3.UP, Vector3.DOWN, Vector3.LEFT, Vector3.RIGHT]:
			out.append(_hole(Vector3(0, 0, (i - (n - 1) / 2) * 10) + d * 5.0, d, 10))
	return out


## `n` holes one behind the other.
static func _row(at: Vector3, out: Vector3, n: int, deep := 3.0) -> Array:
	return range(n).map(func(i): return _hole(at + Vector3(0, 0, (i - (n - 1) / 2) * 10), out, deep))


## One half of the wing: the inner part, and the outer one with its aileron. Bent up by 7 degrees.
static func _half(side: int) -> Array:
	var along := Vector3(side, 0, 0).rotated(Vector3.BACK, side * deg_to_rad(7.0))
	var out := []
	for part in [[0.0, 0.25], [0.25, 0.6]]:
		var w := {"at": along * (part[0] + part[1]) / 2 + Vector3(0, 11, -50) * MM, "span": along * -side, "ahead": Vector3.FORWARD,
			"b": part[1] - part[0], "c": 0.2, "aspect": 6.0, "camber": 0.06}
		if part[0] > 0.0:
			w.merge({"share": 0.22, "way": float(side)})
		out.append(w)
	return out


static func _bore(half: float) -> Array:
	return [{"at": Vector3(-half - 2, 0, 0) * MM, "out": Vector3.LEFT, "wide": AXLE, "deep": 0.0, "bore": true}]


# ---- asking about pieces

## What there is to know about a piece: of KINDS, of a printed part, or what it brought along.
static func of(piece: Dictionary) -> Dictionary:
	return piece.info if piece.has("info") else FramePrints.of(piece) if FramePrints.is_print(piece) else KINDS[piece.kind]


static func info(goods: String) -> Dictionary:
	var i: Dictionary = KINDS.get(goods, {})
	return {} if i.get("part", false) else i


static func shelves() -> Dictionary:
	return {SHELF: KINDS.keys().filter(func(k): return KINDS[k].has("price"))}


static func title(piece: Dictionary) -> String:
	return Parts.INFO[piece.kind].name if of(piece).get("part", false) else of(piece).name


static func mass(piece: Dictionary) -> float:
	return Parts.INFO[piece.kind].mass if of(piece).get("part", false) else of(piece).mass


## All holes of a piece, those on its moving half last, each with "moves" saying so.
static func holes(piece: Dictionary) -> Array:
	var i := of(piece)
	return i.holes + i.get("moving", []).map(func(h): return h.merged({"moves": true}))


## The middle of the box a piece fills, in its own axes.
static func middle(piece: Dictionary) -> Vector3:
	return of(piece).get("middle", Vector3.ZERO)


## Whether two holes, in the same space, can be joined: face to face, and an axle only with a bore.
static func meets(a: Dictionary, b: Dictionary) -> bool:
	return a.has("shaft") == b.has("bore") and a.has("bore") == b.has("shaft") \
		and a.at.distance_to(b.at) < (0.004 if a.has("shaft") or a.has("bore") else MEET) and a.out.dot(b.out) < -0.99


static func moved(hole: Dictionary, by: Transform3D) -> Dictionary:
	return hole.merged({"at": by * hole.at, "out": by.basis * hole.out}, true)


## How something lies that goes into the hole `to` of a piece: like that piece, when it is turned away from
## right angles, or the way the hole says.
static func askew(at: Basis, to := {}) -> Basis:
	if to.has("turn"):
		return at * Basis(Vector3.UP, to.turn)
	var level := at.x
	for v in [at.y, at.z]:
		if absf(v.y) < absf(level.y) - 0.01:
			level = v
	var over := fposmod(atan2(-level.z, level.x) + 0.01, PI / 2) - 0.01
	return Basis(Vector3.UP, over) if over > 0.01 else Basis.IDENTITY


## Where a piece goes when its hole number `h` meets the hole `to`, turned by `quarter` turns from the way
## it would lie by itself. `upright` is that way.
static func meet(piece: Dictionary, h: int, to: Dictionary, quarter: float, upright := Basis.IDENTITY) -> Transform3D:
	var mine: Dictionary = holes(piece)[h]
	var from: Vector3 = upright * mine.out
	var want: Vector3 = -to.out
	var turn := Basis.IDENTITY
	if from.dot(want) < -0.9999:  # upside down: over whichever side leaves it straight
		turn = Basis(Vector3.BACK if absf(want.z) < 0.7 else Vector3.UP, PI)
	elif from.dot(want) < 0.9999:
		turn = Basis(Quaternion(from, want))
	var b := Basis(want.normalized(), quarter * PI / 2) * turn * upright
	return Transform3D(b, to.at - b * mine.at).orthonormalized()


## Whether two pieces are in each other's way: their boxes, a little smaller than they are, overlap.
static func clash(a: Dictionary, b: Dictionary) -> bool:
	if of(a).has("prop") and of(b).has("prop"):  # their tips would meet
		var gap: Vector3 = a.at.basis.inverse() * (b.at.origin - a.at.origin)
		return absf(gap.y) < 0.012 and Vector2(gap.x, gap.z).length() < (of(a).prop.d + of(b).prop.d) / 2
	if of(a).has("boxes") or of(b).has("boxes"):  # an angle has room in its corner
		return boxes(a).any(func(m): return boxes(b).any(func(n): return _overlap(a.at, m, b.at, n)))
	return _overlap(a.at, boxes(a)[0], b.at, boxes(b)[0])


## The boxes that a piece fills, in its own axes.
static func boxes(piece: Dictionary) -> Array:
	return of(piece).get("boxes", [AABB(middle(piece) - of(piece).size / 2, of(piece).size)])


static func _overlap(at_a: Transform3D, a: AABB, at_b: Transform3D, b: AABB) -> bool:
	const LESS := 0.0005
	var ha := a.size / 2 - Vector3.ONE * LESS
	var hb := b.size / 2 - Vector3.ONE * LESS
	var ba := at_a.basis
	var bb := at_b.basis
	var off := at_b * b.get_center() - at_a * a.get_center()
	if off.length() > ha.length() + hb.length():
		return false
	var ways := [ba.x, ba.y, ba.z, bb.x, bb.y, bb.z]
	for i in 3:
		for j in 3:
			var c := ba[i].cross(bb[j])
			if c.length() > 0.01:
				ways.append(c.normalized())
	for w in ways:
		var reach := 0.0
		for i in 3:
			reach += absf(ba[i].dot(w)) * ha[i] + absf(bb[i].dot(w)) * hb[i]
		if absf(off.dot(w)) >= reach:
			return false  # they can be told apart along this line
	return true


## The joints that a piece makes with others by its holes: [{a, b, how, at, out}], with `at` and `out` in
## the frame's space, out of the other one.
static func joints_of(piece: Dictionary, others: Array) -> Array:
	var out := []
	var mine := holes(piece).map(func(h): return moved(h, piece.at))
	var box: AABB = (piece.at as Transform3D) * AABB(middle(piece) - of(piece).size / 2, of(piece).size)
	for m in mine:
		box = box.expand(m.at)
	for o in others:
		var its := AABB(middle(o) - of(o).size / 2, of(o).size)
		if of(o).holes.size() < 9:  # a leg has its axle far from its box
			for h in holes(o):
				its = its.expand(h.at)
		if o.id == piece.id or not ((o.at as Transform3D) * its).grow(0.045).intersects(box):
			continue
		for h in holes(o):
			var there := moved(h, o.at)
			if not box.grow(0.006).has_point(there.at):
				continue
			for m in mine:
				if meets(there, m):
					var j := {"a": o.id, "b": piece.id, "how": "press" if there.has("shaft") or there.has("bore") else "screw", "at": there.at, "out": there.out}
					if h.has("moves"):
						j.on_a = true  # it hangs on the half that turns
					if m.has("moves"):
						j.on_b = true
					out.append(j)
	return out
