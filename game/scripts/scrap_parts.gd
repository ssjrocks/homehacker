class_name ScrapParts
## What a robot can be built of when nothing is bought for it: plates sawn out of old cases, with holes
## drilled in the same places as everything else here has them, a toy's wheels, a printer's rails and rollers. They lie in
## the crate of used parts, and the frame editor offers them from there. Also the receiver board that
## comes out of a remote-controlled toy.

const P := Parts.P
const MM := 0.001
const RUBBER := Color(0.055, 0.055, 0.06)

## What comes out of a case, by model, when nothing is left in it and somebody saws it up.
const CASES := {
	"radio": {"cut_60": 1, "skid": 1},
	"buggy": {"cut_100": 1, "toy_wheel": 4, "skid": 1},
	"crawler": {"cut_100": 1, "cut_60": 1, "toy_wheel": 4, "skid": 1},
	"phone": {"cut_60": 1},
	"printer": {"cut_200": 2, "rail_200": 2, "roller": 2, "skid": 2},
	"pc": {"cut_200": 3, "cut_100": 2},
	"laptop": {"cut_200": 1, "cut_100": 2},
}


## Entries for Framing.KINDS. They have no price, so the Parts Bin doesn't sell them. "scrap" says where to
## look for another one.
static func pieces() -> Dictionary:
	return {
		"cut_60": _cut(60, 5, 0.008, "The size for a small second floor."),
		"cut_100": _cut(100, 9, 0.014, "The size for a small robot."),
		"cut_200": _cut(200, 19, 0.028, "Long enough for the floor of a car."),
		"rail_200": {
			"name": "Rail of a printer, 200 mm", "scrap": true, "mass": 0.034, "size": Vector3(10, 10, 200) * MM, "holes": Framing._tube(19), "paint": Color(0.60, 0.61, 0.63),
			"about": "The steel that a printer's carriage ran along, with holes drilled every 10 mm. Heavier than a tube from the shop, and as stiff.",
		},
		"toy_wheel": {
			"name": "Toy wheel, 56 mm", "scrap": true, "mass": 0.018, "size": Vector3(22, 56, 56) * MM, "holes": Framing._bore(11),
			"wheel": {"r": 28.0 * MM, "w": 11.0 * MM, "tyre": {"grip": [0.65, 0.5, 0.45, 0.6, 0.15], "roll": [0.03, 0.08, 0.07, 0.03, 0.03], "bite": 6.0, "spring": 26.0}},
			"about": "Hollow rubber on a plastic rim, a little hard from age. Fits a gear motor.",
		},
		"roller": {
			"name": "Paper roller, 44 mm", "scrap": true, "mass": 0.024, "size": Vector3(20, 44, 44) * MM, "holes": Framing._bore(10),
			"wheel": {"r": 22.0 * MM, "w": 10.0 * MM, "tyre": {"grip": [0.85, 0.3, 0.3, 0.8, 0.2], "roll": [0.02, 0.12, 0.10, 0.02, 0.02], "bite": 8.0, "spring": 40.0}},
			"about": "Pulled paper through a printer. Smooth, soft rubber: it holds well on a floor and hardly at all on grass. Fits a gear motor.",
		},
		"skid": {
			"name": "Skid out of a case", "scrap": true, "mass": 0.006, "size": Vector3(14, 42, 26) * MM,
			"holes": Framing._pair(Vector3(0, 21, 0), Vector3.UP, 3, Vector3.BACK), "slides": Vector3(0, -15, 0) * MM,
			"about": "A round corner of plastic that slides over the floor. The third leg of a robot with two wheels of 56 mm.",
		},
	}


static func _cut(long: int, holes: int, mass: float, more: String) -> Dictionary:
	return {"name": "Cut plate, %d x 60 mm" % long, "scrap": true, "mass": mass, "size": Vector3(60, 3, long) * MM, "holes": Framing._plate(5, holes),
		"about": "Sawn out of an old case, with holes drilled every 10 mm. " + more}


## Whether something comes out of old cases only, and can't be bought.
static func is_cut(kind: String) -> bool:
	return Framing.KINDS.get(kind, {}).get("scrap", false)


# ---- sawing

## What a case gives, in words: "1 plate of 100 mm, 4 wheels and 1 skid".
static func gives(model: String) -> String:
	const WORDS := {"cut_60": ["plate of 60 mm", "plates of 60 mm"], "cut_100": ["plate of 100 mm", "plates of 100 mm"], "cut_200": ["plate of 200 mm", "plates of 200 mm"],
		"rail_200": ["steel rail"], "toy_wheel": ["wheel"], "roller": ["paper roller"], "skid": ["skid"]}
	var all: Array = CASES[model].keys().map(func(k): return Ui.count.callv([CASES[model][k]] + WORDS[k]))
	return ", ".join(all.slice(0, -1)) + " and " + all[-1] if all.size() > 1 else all[0]


## Puts what is left of an old thing into the crate, and says how many pieces it became.
static func saw(g: Dictionary) -> int:
	var n := 0
	for k in CASES[g.model]:
		for i in CASES[g.model][k]:
			UsedBox.here.add({"kind": k, "from": Gadgets.title(g), "age": int(g.age), "model": g.model})
			n += 1
	return n


# ---- on frames

## Whether a used part or piece can go onto a frame.
static func fits_frame(item: Dictionary) -> bool:
	return Framing.KINDS.has(item.kind)


## What a piece of a frame remembers about its life so far.
static func used_of(item: Dictionary) -> Dictionary:
	var out := {}
	for k in UsedBox.OWN + ["model"]:
		if item.has(k):
			out[k] = item[k]
	return out


## A piece comes off a frame: back into the crate with it if it came from there, or into its drawer. `level` is how full
## a battery is.
static func put_back(bank: Bank, p: Dictionary, level := 1.0) -> void:
	if p.has("used"):
		var item: Dictionary = p.used.duplicate()
		item.kind = p.kind
		if p.kind == "lipo":
			item.charge = level
		UsedBox.here.add(item)
	else:
		bank.give(p.kind)


## Another one like it, for one that is bent or gone. One the player calls good comes first.
static func another(kind: String, model := "") -> Dictionary:
	var all := UsedBox.here.items.filter(func(i): return i.kind == kind and i.said != "bad")
	all.sort_custom(func(a, b): return [int(a.get("model", "") == model), a.said] > [int(b.get("model", "") == model), b.said])
	return all[0] if all else {}


# ---- how they look

## The color of the case that a piece was sawn out of.
static func paint(p: Dictionary) -> Color:
	return Gadgets.MODELS.get(p.get("used", p).get("model", ""), {}).get("shell", Color(0.45, 0.46, 0.48))


## A piece of `pieces` around its own middle.
static func look(n: Node3D, p: Dictionary) -> void:
	var i: Dictionary = Framing.KINDS[p.kind]
	var shell := MeshKit.mat(paint(p), 0.45)
	match p.kind:
		"toy_wheel":
			FrameLook._wheel(n, i.wheel, p.kind)
			MeshKit.cyl(n, 9 * MM, 17.5 * MM, shell, Vector3.ZERO, Vector3(0, 0, 90), -1, 6)
		"roller":
			MeshKit.cyl(n, i.wheel.r, i.size.x, MeshKit.mat(Color(0.16, 0.16, 0.17), 0.9), Vector3.ZERO, Vector3(0, 0, 90), -1, 40)
			MeshKit.cyl(n, 14 * MM, i.size.x + 0.4 * MM, MeshKit.mat(Color(0.85, 0.85, 0.82), 0.5), Vector3.ZERO, Vector3(0, 0, 90), -1, 24)
			for k in 3:  # ribs, which show that it turns
				MeshKit.box(n, Vector3(20.8, 24, 2) * MM, MeshKit.mat(Color(0.6, 0.6, 0.58), 0.5), Vector3.ZERO, Vector3(k * 60, 0, 0))
		"rail_200":
			MeshKit.box(n, i.size, MeshKit.mat(i.paint, 0.28, 0.9))
			FrameLook._dots(n, i.holes, 1.5)
		"skid":
			MeshKit.box(n, Vector3(14, 3, 26) * MM, shell, Vector3(0, 19.5, 0) * MM)
			MeshKit.box(n, Vector3(12, 34, 4) * MM, shell, Vector3(0, 2, 0) * MM)
			MeshKit.box(n, Vector3(4, 34, 12) * MM, shell, Vector3(0, 2, 0) * MM)
			MeshKit.ball(n, 6 * MM, shell, Vector3(0, -15, 0) * MM)
		_:
			MeshKit.box(n, i.size, shell)
			# Where the saw went one sees the bare plastic.
			var raw := MeshKit.mat(paint(p).lightened(0.35), 0.95)
			for s in [-1, 1]:
				MeshKit.box(n, Vector3(i.size.x + 0.2 * MM, 2.4 * MM, 0.3 * MM), raw, Vector3(0, 0, s * i.size.z / 2))
				MeshKit.box(n, Vector3(0.3 * MM, 2.4 * MM, i.size.z), raw, Vector3(s * i.size.x / 2, 0, 0))
			FrameLook._dots(n, i.holes, 1.5)


# ---- the receiver board of a toy

static func info() -> Dictionary:
	return {
		"toy_rx": {
			"name": "Receiver of a toy car", "size": Vector2(6, 1), "mass": 0.006,
			"about": "Hears the remote control that came with the toy, and drives two motors by itself, forwards and back. No chip and no sketch needed: a battery from 3 to 6 V, and a motor on each pair of pins. The shop doesn't have it, only old toys do.",
			"pins": [["VCC", 0, 0], ["GND", 1, 0], ["L+", 2, 0], ["L-", 3, 0], ["R+", 4, 0], ["R-", 5, 0]],
		},
	}


## Around the first pin, as Parts builds it.
static func build(n: Node3D) -> void:
	Parts._header(n, 6, 0)
	var mid := Vector3(2.5 * P, 2.5 * MM, -9 * MM)
	Parts._pcb(n, Vector2(28, 22), Color(0.62, 0.44, 0.18), mid)
	var black := MeshKit.mat(Color(0.05, 0.05, 0.06), 0.5)
	for x in [-1, 1]:  # a driver for each motor
		MeshKit.box(n, Vector3(5, 1.6, 6.4) * MM, black, mid + Vector3(x * 6, 1.6, 4) * MM)
	MeshKit.box(n, Vector3(8, 1.6, 5) * MM, black, mid + Vector3(-3, 1.6, -4.5) * MM)
	MeshKit.box(n, Vector3(10.5, 3.6, 4) * MM, MeshKit.mat(Color(0.75, 0.76, 0.78), 0.3, 0.9), mid + Vector3(7, 2.6, -5) * MM)
	for k in 4:  # its antenna is a coil of wire
		MeshKit.cyl(n, 2.2 * MM, 0.7 * MM, MeshKit.mat(Color(0.72, 0.36, 0.14), 0.35, 0.8), mid + Vector3(-11, 1.8 + k * 1.3, -6) * MM)
	MeshKit.add(n, MeshKit.tube(PackedVector3Array([mid + Vector3(-11, 6, -6) * MM, mid + Vector3(-13, 14, -8) * MM, mid + Vector3(-15, 34, -9) * MM]), 0.4 * MM, 6), MeshKit.mat(Color(0.72, 0.36, 0.14), 0.35, 0.8))
	Parts._pin_labels(n, "toy_rx", 2.7 * MM, 1.7)
	Parts._led_smd(n, "power", mid + Vector3(11, 1.2, 1) * MM, Color(1.0, 0.15, 0.05))


## What it is doing, for the panel beside the board.
static func words(l: Dictionary) -> String:
	return "No power: it wants 3 V or more." if not l.powered else "Hears its remote control" if l.level > 0.5 else "Waits for its remote control"
