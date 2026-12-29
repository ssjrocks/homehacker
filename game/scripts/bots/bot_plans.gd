class_name BotPlans
## Fighting robots that somebody has thought out already: the ones in the shop's kits, and those of the others in the
## club. All are made of the same parts, in the form that ReadyMade builds. Millimetres, and the front is at -z.

## The classes, by what a robot weighs at most. Names and numbers are those of the real sport.
const CLASSES := [
	{"name": "Ant", "most": 0.454},
	{"name": "Beetle", "most": 1.361},
	{"name": "Mantis", "most": 2.722},
]

## What is different about each. "small" is one for ants, and "front" what it fights with. "base" is its floor, "roof"
## what lies on top of it, on four spacers: with one it can drive upside down.
const KITS := {
	"Battle bot": {"front": "lifter", "roof": "lid_160"},
	"Battle bot with a disc": {"front": "disc", "roof": "lid_160"},
	"Battle bot with a chip": {"front": "chip"},
	"Battle bot on its own": {"front": "alone"},
}
const LIST := {
	"Battle bot": "A beetle with a fork that a strong servo lifts. No chip and no sketch needed. Up to 1361 g.",
	"Battle bot with a disc": "A beetle with a steel disc that throws others into the air. No chip and no sketch needed. Up to 1361 g.",
	"Battle bot with a chip": "The fork, an ESP32-C3 and a distance sensor: you drive, and the sketch lifts the fork in time. Sketch: battle_bot.",
	"Battle bot on its own": "A wedge, an ESP32-C3, a distance sensor and two infrared eyes that see where the floor ends. No receiver: its sketch fights alone. Sketch: battle_bot_alone.",
}


## The class that something of this weight fights in, or {} when it is too heavy for all.
static func class_of(kg: float) -> Dictionary:
	for c in CLASSES:
		if kg <= c.most + 0.0005:
			return c
	return {}


static func has(which: String) -> bool:
	return KITS.has(which) or Rivals.LIST.has(which)


static func plan(which: String) -> Dictionary:
	return build(KITS[which] if KITS.has(which) else Rivals.LIST[which].built)


static func build(o: Dictionary) -> Dictionary:
	return _ant(o) if o.get("small", false) else _four(o) if o.front == "hammer" else _clever(o) if o.front == "chip" else _alone() if o.front == "alone" else _large(o)


## Two motors with their wheels, at `z`. The right one is wired the other way round, so that both go ahead together.
static func _drive(z: float, wheel: String) -> Array:
	return [
		["botmotor", Vector3(-25, 14, z), Vector3(0, 180, 0), {}],
		["botmotor", Vector3(25, 14, z), Vector3.ZERO, {}],
		[wheel, Vector3(-71, 14, z), Vector3(0, 180, 0), {}],
		[wheel, Vector3(71, 14, z), Vector3.ZERO, {}],
	]


static func _ant(o: Dictionary) -> Dictionary:
	var pieces := [[o.get("base", "base_100"), Vector3.ZERO, Vector3.ZERO, {}]] + _drive(30, o.get("wheel", "wheel_65"))
	pieces += [
		["lipo2s", Vector3(0, 9.5, -2), Vector3(0, 90, 0), {"on": 0, "straps": 2}],
		["esc_bot", Vector3(-25, 30, 30), Vector3.ZERO, {"on": 1}],
		["esc_bot", Vector3(25, 30, 30), Vector3.ZERO, {"on": 2}],
		["wedge_80", BotParts.wedge_at("wedge_80") + Vector3(0, 0, -40), Vector3(-BotParts.LEAN, 0, 0), {}],
	]
	return {"size": "mini", "at": Vector3(0, 17.5, -2), "turn": 0.0, "pieces": pieces, "parts": [
		{"kind": "rc_rx", "c": 0, "y": 3, "rot": 0},
		{"kind": "esc_bot", "c": 9, "y": 3, "rot": 0},
		{"kind": "esc_bot", "c": 13, "y": 3, "rot": 0, "swap": true},
		{"kind": "botmotor", "c": 0, "y": 3},
		{"kind": "botmotor", "c": 0, "y": 3},
		{"kind": "lipo2s", "c": 0, "y": 3, "value": 2200.0},
	], "wires": [
		[0, 4, 9, 4, "black"], [1, 4, 10, 4, "red"], [2, 5, 11, 5, "yellow"], [3, 5, 15, 5, "white"], [9, 6, 13, 6, "black"],
	]}


static func _large(o: Dictionary) -> Dictionary:
	var front: String = o.front
	var bar := front == "bar"  # it sweeps over the front half, so everything else sits further back
	var axle := 40 if bar else 20
	var pieces := [[o.get("base", "base_160"), Vector3.ZERO, Vector3.ZERO, {}]] + _drive(axle, o.get("wheel", "wheel_rc"))
	var parts := [
		{"kind": "rc_rx", "c": 0, "y": 3, "rot": 0},
		{"kind": "esc_bot", "c": 9, "y": 3, "rot": 0},
		{"kind": "esc_bot", "c": 13, "y": 3, "rot": 0, "swap": true},
		{"kind": "botmotor", "c": 0, "y": 3},
		{"kind": "botmotor", "c": 0, "y": 3},
		{"kind": "lipo3s", "c": 0, "y": 3, "value": 2200.0},
	]
	var wires := [[0, 4, 9, 4, "black"], [1, 4, 10, 4, "red"], [2, 5, 11, 5, "yellow"], [3, 5, 15, 5, "white"], [9, 6, 13, 6, "black"]]
	pieces += [
		["lipo3s", Vector3(0, 13.5, -26 if bar else -18), Vector3(0, 90, 0), {"on": 0, "straps": 3}],
		["esc_bot", Vector3(-25, 30, axle), Vector3.ZERO, {"on": 1}],
		["esc_bot", Vector3(25, 30, axle), Vector3.ZERO, {"on": 2}],
	]
	const SKIDS := [["standoff_20", Vector3(-40, -11.5, -70), Vector3.ZERO, {}], ["standoff_20", Vector3(40, -11.5, -70), Vector3.ZERO, {}]]
	# Channel 5 is the switch that stays where it is, channel 6 the one that jumps back.
	match front:
		"wedge":
			pieces.append(["wedge_120", BotParts.wedge_at("wedge_120") + Vector3(0, 0, -70), Vector3(-BotParts.LEAN, 0, 0), {}])
		"lifter":
			parts.append({"kind": "servo_big", "c": 0, "y": 12, "rot": 0})
			wires += [[0, 6, 0, 11, "black"], [1, 6, 1, 11, "red"], [7, 5, 2, 11, "blue"]]
			var servo := pieces.size()
			pieces += [
				["servo_big", Vector3(5, 1.5, -55), Vector3.ZERO, {}],
				["hinge_steel", Vector3(0, -2.5, -80), Vector3(0, 180, 0), {"servo": servo, "back": false, "much": 0.8, "straight": 44.2}],  # 1 ms on its wire
				["fork", BotParts.fork_at() + Vector3(0, -2.5, -90), Vector3(-BotParts.FORK_LEAN, 0, 0), {}],
			]
		"disc":
			parts += [{"kind": "esc", "c": 0, "y": 12, "rot": 0}, {"kind": "motor2826", "c": 0, "y": 3}]
			wires += [[0, 6, 0, 11, "black"], [6, 5, 2, 11, "blue"]]
			pieces += [
				["arm_weapon", Vector3(-32, 21.5, -95), Vector3.ZERO, {}],
				["motor2826", Vector3(-30, 31.5, -130), Vector3(0, 0, -90), {}],
				["disc_90", Vector3(0, 31.5, -130), Vector3(0, 0, -90), {}],
				["esc", Vector3(0, 30, -18), Vector3(0, 90, 0), {"on": 5}],
			] + SKIDS
		"bar":
			parts += [{"kind": "esc", "c": 0, "y": 12, "rot": 0}, {"kind": "motor2826", "c": 0, "y": 3}]
			wires += [[0, 6, 0, 11, "black"], [6, 5, 2, 11, "blue"]]
			pieces += [
				["motor2826", Vector3(5, 1.5, -60), Vector3.ZERO, {}],
				["bar_160", Vector3(5, 31.5, -60), Vector3.ZERO, {}],
				["esc", Vector3(0, -6, 20), Vector3(0, 90, 0), {"on": 0}],
			] + SKIDS
	if o.has("roof"):
		pieces += _roof(o.roof, -40)
	return {"size": "mini", "at": Vector3(0, 1.5, 71 if bar else 55), "turn": 180.0, "pieces": pieces, "parts": parts, "wires": wires}


## A lifter whose fork listens to a chip. The board needs its place in the middle, so the wheels are at the back, and
## there is no room for a lid.
static func _clever(o: Dictionary) -> Dictionary:
	return {"size": "half", "at": Vector3(0, 1.5, -17), "turn": 180.0, "pieces": [["base_160", Vector3.ZERO, Vector3.ZERO, {}]] + _drive(60, "wheel_rc") + [
		["lipo3s", Vector3(0, 13.5, 29), Vector3(0, 90, 0), {"on": 0, "straps": 3}],
		["esc_bot", Vector3(-25, 30, 60), Vector3.ZERO, {"on": 1}],
		["esc_bot", Vector3(25, 30, 60), Vector3.ZERO, {"on": 2}],
		["servo_big", Vector3(5, 1.5, -55), Vector3.ZERO, {}],
		["hinge_steel", Vector3(0, -2.5, -80), Vector3(0, 180, 0), {"servo": 8, "back": false, "much": 0.8, "straight": 44.2}],
		["fork", BotParts.fork_at() + Vector3(0, -2.5, -90), Vector3(-BotParts.FORK_LEAN, 0, 0), {}],
	], "parts": [
		{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
		{"kind": "rc_rx", "c": 9, "y": 3, "rot": 0},
		{"kind": "esc_bot", "c": 18, "y": 3, "rot": 0},
		{"kind": "esc_bot", "c": 22, "y": 3, "rot": 0, "swap": true},
		{"kind": "servo_big", "c": 11, "y": 12, "rot": 0},
		{"kind": "hcsr04", "c": 25, "y": 14, "rot": 0},
		{"kind": "botmotor", "c": 0, "y": 3},
		{"kind": "botmotor", "c": 0, "y": 3},
		{"kind": "lipo3s", "c": 0, "y": 3, "value": 2200.0},
	], "wires": [
		[0, 4, 0, 0, "red"], [1, 4, 1, 1, "black"], [10, 4, 10, 0, "red"], [9, 4, 9, 1, "black"], [19, 4, 19, 0, "red"], [18, 4, 18, 1, "black"], [22, 4, 22, 1, "black"],
		[12, 11, 12, 0, "red"], [11, 11, 11, 1, "black"], [25, 13, 25, 0, "red"], [28, 13, 28, 1, "black"],
		[11, 5, 20, 5, "yellow"], [12, 6, 24, 6, "white"], [0, 13, 13, 11, "blue"], [3, 4, 16, 5, "orange"], [1, 13, 26, 13, "green"], [2, 14, 27, 13, "purple"],
	]}


## One that nobody drives. The infrared eyes look at the floor to both sides of the wedge, a hand ahead of its edge.
## Its battery is off: otherwise it would drive off the bench as soon as it has its sketch.
static func _alone() -> Dictionary:
	return {"size": "half", "at": Vector3(0, 1.5, -17), "turn": 180.0, "tied": [Vector3(-30, 0, -18), Vector3(30, 0, -18), Vector3(-30, 0, 18), Vector3(30, 0, 18)], "pieces": [["plate_steel", Vector3.ZERO, Vector3.ZERO, {}]] + _drive(60, "wheel_rc") + [
		["lipo3s", Vector3(0, 13.5, 29), Vector3(0, 90, 0), {"on": 0, "straps": 3}],
		["esc_bot", Vector3(-25, 30, 60), Vector3.ZERO, {"on": 1}],
		["esc_bot", Vector3(25, 30, 60), Vector3.ZERO, {"on": 2}],
		["wedge_80", BotParts.wedge_at("wedge_80") + Vector3(0, 0, -70), Vector3(-BotParts.LEAN, 0, 0), {}],
		["plate_steel", Vector3(0, -3, 20), Vector3.ZERO, {}],  # weight, for the grip of the wheels
		["standoff_40", Vector3(-40, 21.5, -50), Vector3.ZERO, {}],
		["standoff_40", Vector3(40, 21.5, -50), Vector3.ZERO, {}],
		["standoff_40", Vector3(0, 21.5, 50), Vector3.ZERO, {}],  # these two stand between the motors
		["standoff_40", Vector3(0, 21.5, 70), Vector3.ZERO, {}],
		["lid_160", Vector3(0, 43, 0), Vector3.ZERO, {}],
		["ireye", Vector3(-40, 55, -64), Vector3(-29, 0, 0), {"on": 14, "straps": 1}],
		["ireye", Vector3(40, 55, -64), Vector3(-29, 0, 0), {"on": 14, "straps": 1}],
	], "parts": [
		{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
		{"kind": "esc_bot", "c": 18, "y": 3, "rot": 0},
		{"kind": "esc_bot", "c": 22, "y": 3, "rot": 0, "swap": true},
		{"kind": "ireye", "c": 9, "y": 12, "rot": 0},
		{"kind": "ireye", "c": 13, "y": 12, "rot": 0},
		{"kind": "hcsr04", "c": 25, "y": 14, "rot": 0},
		{"kind": "botmotor", "c": 0, "y": 3},
		{"kind": "botmotor", "c": 0, "y": 3},
		{"kind": "lipo3s", "c": 0, "y": 3, "value": 2200.0, "input": 0.0},
	], "wires": [
		[0, 4, 0, 0, "red"], [1, 4, 1, 1, "black"], [19, 4, 19, 0, "red"], [18, 4, 18, 1, "black"], [22, 4, 22, 1, "black"],
		[25, 13, 25, 0, "red"], [28, 13, 28, 1, "black"], [2, 4, 2, 16, "orange"], [29, 1, 29, 17, "black"],
		[9, 13, 9, 16, "orange"], [10, 13, 10, 17, "black"], [13, 13, 13, 16, "orange"], [14, 13, 14, 17, "black"],
		[3, 4, 20, 5, "yellow"], [4, 3, 24, 5, "white"], [6, 4, 11, 11, "green"], [7, 3, 15, 11, "blue"], [1, 13, 26, 13, "green"], [2, 14, 27, 13, "purple"],
	]}


## A plate on four spacers, the front ones at `z`. Low enough for the wheels to reach the floor upside down.
static func _roof(kind: String, z: float) -> Array:
	return [[-40, z], [40, z], [-40, 70], [40, 70]].map(func(at): return ["standoff_40", Vector3(at[0], 21.5, at[1]), Vector3.ZERO, {}]) + [[kind, Vector3(0, 43, 0), Vector3.ZERO, {}]]


## Four motors, and a hammer on the roof.
static func _four(o: Dictionary) -> Dictionary:
	var pieces := [[o.get("base", "base_160"), Vector3.ZERO, Vector3.ZERO, {}]] + _drive(50, "wheel_bot") + _drive(-50, "wheel_bot") + [
		["lipo3s", Vector3(0, 13.5, -19), Vector3(0, 90, 0), {"on": 0, "straps": 3}],
		["esc_bot", Vector3(-25, 30, 50), Vector3.ZERO, {"on": 1}],
		["esc_bot", Vector3(25, 30, 50), Vector3.ZERO, {"on": 2}],
		["esc_bot", Vector3(-25, 30, -50), Vector3.ZERO, {"on": 5}],
		["esc_bot", Vector3(25, 30, -50), Vector3.ZERO, {"on": 6}],
	]
	pieces += [[-40, -70], [40, -70], [-40, 70], [40, 70]].map(func(at): return ["standoff_40", Vector3(at[0], 21.5, at[1]), Vector3.ZERO, {}])
	var roof := pieces.size()
	pieces += [
		[o.roof, Vector3(0, 43, 0), Vector3.ZERO, {}],
		["botmotor", Vector3(-25, 57, 10), Vector3.ZERO, {}],
		["hammer", Vector3(16, 57, 10), Vector3(-20, 0, 0), {}],
		["esc_bot", Vector3(-25, 48, 50), Vector3.ZERO, {"on": roof}],
	]
	return {"size": "mini", "at": Vector3(0, 1.5, 19), "turn": 180.0, "pieces": pieces, "parts": [
		{"kind": "rc_rx", "c": 0, "y": 3, "rot": 0},
		{"kind": "esc_bot", "c": 9, "y": 3, "rot": 0},
		{"kind": "esc_bot", "c": 13, "y": 3, "rot": 0, "swap": true},
		{"kind": "esc_bot", "c": 0, "y": 12, "rot": 0},
		{"kind": "esc_bot", "c": 4, "y": 12, "rot": 0, "swap": true},
		{"kind": "esc_bot", "c": 8, "y": 12, "rot": 0, "swap": true},
		{"kind": "botmotor", "c": 0, "y": 3},
		{"kind": "botmotor", "c": 0, "y": 3},
		{"kind": "botmotor", "c": 0, "y": 3},
		{"kind": "botmotor", "c": 0, "y": 3},
		{"kind": "botmotor", "c": 0, "y": 3},
		{"kind": "lipo3s", "c": 0, "y": 3, "value": 2200.0},
	], "wires": [
		[0, 4, 9, 4, "black"], [1, 4, 10, 4, "red"], [2, 5, 11, 5, "yellow"], [3, 5, 15, 5, "white"], [9, 6, 13, 6, "black"],
		[0, 6, 0, 11, "black"], [0, 13, 4, 13, "black"], [4, 11, 8, 11, "black"], [2, 7, 2, 11, "yellow"], [3, 7, 6, 11, "white"], [7, 5, 10, 11, "blue"],
	]}
