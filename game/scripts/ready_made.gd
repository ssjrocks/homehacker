class_name ReadyMade
## Vehicles somebody has thought out already: they come finished in a kit, and the frame editor builds
## them from what is in the drawers. Millimetres and degrees, and the front is at -z.

const MM := 0.001

## board: size, place and turn of the board, its parts and wires. pieces: [kind, place, turn, more], where
## `more` can say which piece it is tied to, which servo moves it, and that this one is mirrored.
static func plan(which: String) -> Dictionary:
	var chassis := [
		["plate_200", Vector3.ZERO, Vector3.ZERO, {}],
		["tube_100", Vector3(0, -6.5, -70), Vector3(0, 90, 0), {}],
		["motor380", Vector3(0, -19, 70), Vector3.ZERO, {}],
		["servo", Vector3(0, -1.5, -40), Vector3(0, 0, 180), {}],
		["steer", Vector3(35, -21.5, -70), Vector3.ZERO, {"servo": 3}],
		["steer", Vector3(-35, -21.5, -70), Vector3(0, 180, 0), {"servo": 3}],
		["wheel_rc", Vector3(63, -19, -70), Vector3.ZERO, {}],
		["wheel_rc", Vector3(-63, -19, -70), Vector3(0, 180, 0), {}],
		["wheel_rc", Vector3(67, -19, 60), Vector3.ZERO, {}],
		["wheel_rc", Vector3(-67, -19, 60), Vector3(0, 180, 0), {}],
		["lipo2s", Vector3(-12, 9.5, 35), Vector3.ZERO, {"on": 0}],
		["esc_car", Vector3(21, 8.5, 10), Vector3.ZERO, {"on": 0}],
	]
	match which:
		"RC car":
			return {"size": "mini", "at": Vector3(0, 1.5, -55), "turn": 0.0, "pieces": chassis, "parts": [
				{"kind": "rc_rx", "c": 0, "y": 3, "rot": 0},
				{"kind": "esc_car", "c": 9, "y": 3, "rot": 0, "swap": true},
				{"kind": "servo", "c": 13, "y": 3, "rot": 0},
				{"kind": "motor380", "c": 0, "y": 3},
				{"kind": "lipo2s", "c": 0, "y": 3, "value": 2200.0},
			], "wires": [
				[0, 4, 9, 4, "black"], [1, 4, 10, 4, "red"], [2, 5, 15, 5, "yellow"], [3, 5, 11, 5, "white"], [9, 6, 13, 6, "black"], [10, 6, 14, 6, "red"],
			]}
		"Self-driving car":
			return {"size": "half", "at": Vector3(0, 1.5, -72), "turn": 180.0, "pieces": chassis, "parts": [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "hcsr04", "c": 13, "y": 14, "rot": 0},
				{"kind": "esc_car", "c": 20, "y": 4, "rot": 0, "swap": true},
				{"kind": "servo", "c": 25, "y": 4, "rot": 0},
				{"kind": "motor380", "c": 0, "y": 3},
				{"kind": "lipo2s", "c": 0, "y": 3, "value": 2200.0},
			], "wires": [
				[0, 4, 0, 0, "red"], [1, 4, 1, 1, "black"], [21, 5, 21, 0, "red"], [20, 5, 20, 1, "black"], [26, 5, 26, 0, "red"], [25, 5, 25, 1, "black"],
				[13, 13, 13, 0, "red"], [16, 13, 16, 1, "black"], [1, 13, 14, 13, "green"], [2, 14, 15, 13, "blue"],
				[3, 4, 22, 5, "white"], [4, 3, 27, 5, "yellow"],
			]}
		"Robot":
			return {"size": "half", "at": Vector3(0, 1.5, -30), "turn": 180.0, "pieces": [
				["plate_100", Vector3.ZERO, Vector3.ZERO, {}],
				["gearmotor", Vector3(-20, -15.5, 10), Vector3(0, 180, 0), {}],
				["gearmotor", Vector3(20, -15.5, 10), Vector3(0, 180, 0), {}],
				["wheel_65", Vector3(-47, -15.5, 30), Vector3(0, 180, 0), {}],
				["wheel_65", Vector3(47, -15.5, 30), Vector3.ZERO, {}],
				["standoff_20", Vector3(0, -11.5, -20), Vector3.ZERO, {}],
				["standoff_20", Vector3(0, -11.5, -40), Vector3.ZERO, {}],
				["caster", Vector3(0, -34.5, -30), Vector3.ZERO, {}],
				["lipo", Vector3(0, 4.5, 30), Vector3.ZERO, {"on": 0}],
			], "parts": [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "drv8833", "c": 10, "y": 6, "rot": 0},
				{"kind": "hcsr04", "c": 20, "y": 14, "rot": 0},
				{"kind": "gearmotor", "c": 10, "y": 12, "c2": 11, "y2": 12},
				{"kind": "gearmotor", "c": 12, "y": 12, "c2": 13, "y2": 12},
				{"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
			], "wires": [
				[0, 4, 0, 0, "red"], [1, 4, 1, 1, "black"], [10, 4, 10, 0, "red"], [11, 4, 11, 1, "black"], [20, 13, 20, 0, "red"], [23, 13, 23, 1, "black"],
				[3, 4, 12, 4, "yellow"], [4, 3, 13, 3, "orange"], [6, 4, 14, 5, "blue"], [7, 5, 15, 5, "white"], [1, 13, 21, 13, "green"], [2, 14, 22, 13, "purple"],
			]}
	return {}


const LIST := {
	"RC car": "Steering, a strong motor and a receiver. No chip and no sketch needed: switch the transmitter on and drive.",
	"Robot": "Two gear motors, an ESP32-C3 and a distance sensor. Finds its own way round obstacles. Sketch: robot.",
	"Self-driving car": "The RC car with an ESP32-C3 in place of the receiver. Sketch: self_driving_car.",
}


## Everything it takes: goods to how many.
static func bill(which: String) -> Dictionary:
	var p := plan(which)
	var out := {}
	for d in p.parts:
		out[d.kind] = out.get(d.kind, 0) + 1
	for q in p.pieces:
		if not Framing.KINDS[q[0]].get("part", false):
			out[q[0]] = out.get(q[0], 0) + 1
	return out


## Builds it, on a board that is still empty.
static func build(f: Frame, b: ProtoBoard, which: String) -> void:
	var p := plan(which)
	f.title = which if which == "RC car" else which.to_lower()
	b.parts = []
	b.wires = []
	var ids := {}  # by kind, in the order they are mounted
	for d in p.parts:
		var id := b.add_part(d.duplicate())
		assert(id > 0, "%s doesn't fit" % d.kind)
		if not ids.has(d.kind):
			ids[d.kind] = []
		ids[d.kind].append(id)
	for w in p.wires:
		var id := b.add_wire(Vector2i(w[0], w[1]), Vector2i(w[2], w[3]), w[4])
		assert(id > 0, "wire %s doesn't fit" % [w])
	var made := []
	for q in p.pieces:
		var d := {"kind": q[0], "at": Transform3D(Basis.from_euler(q[2] * PI / 180.0), q[1] * MM)}
		if Framing.KINDS[q[0]].get("part", false):
			d.part = ids[q[0]].pop_front()
		if q[3].has("servo"):
			d.link = {"servo": made[q[3].servo], "back": true, "much": 0.42, "straight": 92.7}  # 1.5 ms on its wire
		var id := f.add_piece(d)
		if q[3].has("on"):
			f.hold(made[q[3].on], id, "strap", d.at.origin, Vector3.UP)
		made.append(id)
	f.mount(b, Transform3D(Basis(Vector3.UP, deg_to_rad(p.turn)), p.at * MM), made[0])
	f.rebuild()
	b.rebuild()
