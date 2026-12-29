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
}

const LIST := {
	"Catapult with a servo": "Throws a marble when you press its button. F pulls it back. An ESP32-C3 and a servo that holds the arm. Sketch: catapult.",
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
	return {}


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
