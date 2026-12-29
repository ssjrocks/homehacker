class_name RunPlans
## Ready-made contraptions, and the two helpers that lay them out: rails that follow each other, and posts below
## them. Millimetres and degrees. In the way of ReadyMade: [kind, place, turn, more].

## Where a marble comes into a piece and where it leaves it, and which way it goes then. It comes in towards -z.
const WAYS := {
	"rail_100": [Vector3(0, 5, 50), Vector3(0, -5, -50), Vector3.FORWARD],
	"rail_200": [Vector3(0, 5, 100), Vector3(0, -5, -100), Vector3.FORWARD],
	"funnel": [Vector3(0, 5, 50), Vector3(0, -5, -70), Vector3.FORWARD],
	"bend_l": [Vector3(0, 5, 0), Vector3(-55, -5, -55), Vector3.LEFT],
	"bend_r": [Vector3(0, 5, 0), Vector3(55, -5, -55), Vector3.RIGHT],
	"turn_l": [Vector3(0, 5, 0), Vector3(-60, -5, 0), Vector3.BACK],
	"turn_r": [Vector3(0, 5, 0), Vector3(60, -5, 0), Vector3.BACK],
	"lift": [Vector3(0, 20, 140), Vector3(0, 180, -145), Vector3.FORWARD],
	"loop": [LoopParts.START, LoopParts.END, Vector3.FORWARD],
	"gate": [Vector3(0, 5, 50), Vector3(0, -5, -50), Vector3.FORWARD],
	"points": [Vector3(0, 5, 0), Vector3(-30, -5, -120), Vector3.FORWARD],  # to the left
}

const LIST := {
	"Catapult with a servo": "Throws a marble when you press its button. F pulls it back. An ESP32-C3 and a servo that holds the arm. Sketch: catapult.",
	"Marble sorter": "A lift carries marbles up, a gate holds each one until a sensor knows its colour, and one colour ends up in the tray. An ESP32-C3 runs it. Sketch: marble_sorter.",
	"Conveyor belt": "Brings you what stands on it, and waits at its end until you have taken it. An ESP32-C3, a gear motor and an infrared eye. Sketch: conveyor.",
}


static func has(which: String) -> bool:
	return LIST.has(which)


## As in ReadyMade: all of it stands on a base board.
static func plan(which: String) -> Dictionary:
	match which:
		"Catapult with a servo":
			return {"size": "half", "at": Vector3(65, 2.5, 50), "turn": 180.0, "pieces": [
				["board_300", Vector3.ZERO, Vector3.ZERO, {}],
				["servo", Vector3(0, 2.5, 70), Vector3.ZERO, {}],
				["catapult", Vector3(-60, 4, 0), Vector3.ZERO, {"servo": 1}],
				["lipo", Vector3(60, 5.5, -40), Vector3.ZERO, {"on": 0}],
			], "parts": [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "servo", "c": 11, "y": 12, "rot": 0},
				{"kind": "button", "c": 20, "y": 7, "rot": 0},
				{"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
			], "wires": [
				[0, 4, 0, 0, "red"], [1, 4, 1, 1, "black"], [12, 11, 12, 0, "red"], [11, 11, 11, 1, "black"],
				[0, 13, 13, 11, "yellow"], [3, 4, 20, 4, "blue"], [22, 4, 22, 1, "black"],
			]}
		"Marble sorter":
			return _sorter()
		"Conveyor belt":
			return _conveyor()
	return {}


## The lift, a U-turn, the gate and the points, and from there back through a funnel, or down into the tray.
static func _sorter() -> Dictionary:
	var way := chain(["turn_l", "gate", "points", "rail_100"], WAYS.lift[1])
	var pieces := [
		["board_300", Vector3(-50, -2.5, 0), Vector3(0, 90, 0), {}],
		["lift", Vector3.ZERO, Vector3.ZERO, {}],
		["servo", Vector3(-120, 0, -10), Vector3(0, 90, 0), {}],
		["servo", Vector3(-120, 0, 40), Vector3(0, 90, 0), {}],
		way[0],
		[way[1][0], way[1][1], way[1][2], {"servo": 2, "back": false, "much": 0.6, "straight": 90.0}],
		[way[2][0], way[2][1], way[2][2], {"servo": 3, "back": false, "much": 0.6, "straight": 90.0}],
		way[3],
		["funnel", Vector3(0, 25, 210), Vector3.ZERO, {}],
		["post_100", Vector3(-100, 0, 130), Vector3.ZERO, {}],
		["tray", Vector3(-100, 101.5, 130), Vector3.ZERO, {}],
		post("post_200", way[0], 1, 1), post("post_200", way[2], 0, 1),
		["post_200", Vector3(-110, 0, 70), Vector3.ZERO, {}],
		["gearmotor", LiftParts.FOOT + Vector3(26, 0, 20), Vector3.ZERO, {}],
		["slot", way[1][1] + Vector3(0, 0, -45), Vector3.ZERO, {}],
		["tcs34725", way[1][1] + Vector3(0, -10, 45), Vector3(0, 180, 0), {}],
		["lipo", Vector3(-130, 3, -127), Vector3(0, 90, 0), {"on": 0}],
	]
	return {"size": "half", "at": Vector3(-105, 0, -82), "turn": 0.0, "pieces": pieces, "parts": [
		{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
		{"kind": "drv8833", "c": 10, "y": 6, "rot": 0},
		{"kind": "servo", "c": 18, "y": 12, "rot": 0},
		{"kind": "servo", "c": 22, "y": 12, "rot": 0},
		{"kind": "gearmotor", "c": 10, "y": 12, "c2": 11, "y2": 12},
		{"kind": "slot", "c": 18, "y": 4, "rot": 0},
		{"kind": "tcs34725", "c": 22, "y": 4, "rot": 0},
		{"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
	], "wires": [
		[0, 4, 0, 0, "red"], [1, 4, 1, 1, "black"], [10, 4, 10, 0, "red"], [11, 4, 11, 1, "black"],
		[4, 4, 12, 4, "yellow"], [13, 4, 13, 1, "black"],
		[18, 11, 18, 1, "black"], [19, 11, 19, 0, "red"], [0, 13, 20, 11, "yellow"],
		[22, 11, 22, 1, "black"], [23, 11, 23, 0, "red"], [1, 13, 24, 11, "green"],
		[2, 4, 18, 5, "orange"], [18, 6, 22, 5, "orange"], [19, 5, 19, 1, "black"], [23, 5, 23, 1, "black"],
		[3, 4, 20, 5, "blue"], [7, 5, 24, 5, "white"], [6, 4, 25, 5, "purple"],
	]}


## A belt beside its board, the motor at its start and the eye at its end, both by its ears.
static func _conveyor() -> Dictionary:
	return {"size": "half", "at": Vector3(-99, 0, -82), "turn": 0.0, "pieces": [
		["board_300", Vector3(-40, -2.5, 0), Vector3(0, 90, 0), {}],
		["conveyor", Vector3.ZERO, Vector3.ZERO, {}],
		["gearmotor", Vector3(-58, Conveyor.AXLES, Conveyor.LONG - 20), Vector3(0, 180, 0), {}],
		["ireye", Vector3(-62, Conveyor.AXLES + 21, 20 - Conveyor.LONG), Vector3(0, -90, 0), {"on": 1}],
		["lipo", Vector3(-120, 3, 60), Vector3(0, 90, 0), {"on": 0}],
	], "parts": [
		{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
		{"kind": "drv8833", "c": 10, "y": 6, "rot": 0},
		{"kind": "gearmotor", "c": 10, "y": 12, "c2": 11, "y2": 12},
		{"kind": "ireye", "c": 22, "y": 12, "rot": 0},
		{"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
	], "wires": [
		[0, 4, 0, 0, "red"], [1, 4, 1, 1, "black"], [10, 4, 10, 0, "red"], [11, 4, 11, 1, "black"],
		[4, 4, 12, 4, "yellow"], [13, 4, 13, 1, "black"],
		[22, 11, 22, 0, "red"], [23, 11, 23, 1, "black"], [3, 4, 24, 11, "green"],
	]}


## Rails and bends that follow each other. The first one starts at `at`, looking along -z turned by `yaw`.
static func chain(kinds: Array, at: Vector3, yaw := 0.0) -> Array:
	var out := []
	for k in kinds:
		var w: Array = WAYS[k]
		var b := Basis(Vector3.UP, deg_to_rad(yaw))
		var place: Vector3 = at - b * w[0]
		out.append([k, place, Vector3(0, yaw, 0), {}])
		at = place + b * w[1]
		yaw += rad_to_deg(atan2(-w[2].x, -w[2].z))
	return out


## A post that stands at height 0 beside a piece of a chain: at its start or at its end, left (-1) or right (1) of
## the marble's way.
static func post(kind: String, piece: Array, end: int, side: int) -> Array:
	var b := Basis(Vector3.UP, deg_to_rad(piece[2].y))
	var way: Vector3 = b * (WAYS[piece[0]][2] if end else Vector3.FORWARD)
	var at: Vector3 = piece[1] + b * WAYS[piece[0]][end] + way * (-5 if end else 5) + way.cross(Vector3.UP) * side * 20
	return [kind, Vector3(at.x, 0, at.z), Vector3.ZERO, {}]
