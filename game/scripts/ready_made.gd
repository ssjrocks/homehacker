class_name ReadyMade
## Vehicles somebody has thought out already: they come finished in a kit, and the frame editor builds
## them from what is in the drawers. Millimetres and degrees, and the front is at -z.

const MM := 0.001

## board: size, place and turn of the board, its parts and wires. pieces: [kind, place, turn, more], where
## `more` can say which piece it is tied to, which servo moves it, and that this one is mirrored.
static func plan(which: String) -> Dictionary:
	if BotPlans.has(which):
		return BotPlans.plan(which)
	if RunPlans.has(which):
		return RunPlans.plan(which)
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
	var ahead := Vector3.UP.rotated(Vector3.RIGHT, deg_to_rad(-93)).rotated(Vector3.UP, deg_to_rad(-0.5))  # where the plane's motor points
	var plane := [
		["plate_60", Vector3(0, 6.5, 100), Vector3.ZERO, {}],
		["tube_700", Vector3.ZERO, Vector3.ZERO, {}],
		["mount", Vector3(0, 5, -350), Vector3.ZERO, {}],
		["motor2212", Vector3(0, 0, -354), Vector3(-93, -0.5, 0), {}],
		["prop_10l", Vector3(0, 0, -354) + ahead * 38, Vector3(-93, -0.5, 0), {}],
		["servo", Vector3(0, -5, 10), Vector3(0, 90, 180), {}],  # ailerons, elevator, rudder
		["servo", Vector3(0, 5, 190), Vector3(0, 90, 0), {}],
		["servo", Vector3(0, 5, 240), Vector3(0, 90, 0), {}],
		["wing", Vector3(0, 5, -40), Vector3.ZERO, {"servo": 5, "back": true, "much": 0.32}],
		["tailplane", Vector3(0, 7, 310), Vector3.ZERO, {"servo": 6, "back": false, "much": 0.32}],
		["fin", Vector3(0, 69, 310), Vector3.ZERO, {"servo": 7, "back": true, "much": 0.45}],
		["gear", Vector3(0, -5, -50), Vector3.ZERO, {}],
		["wheel_air", Vector3(110, -127, -50), Vector3.ZERO, {}],
		["wheel_air", Vector3(-110, -127, -50), Vector3(0, 180, 0), {}],
		["nose_leg", Vector3(0, -5, -300), Vector3.ZERO, {"servo": 7, "back": true, "much": 0.4}],
		["wheel_air", Vector3(0, -137, -300), Vector3.ZERO, {}],
		["lipo2s", Vector3(0, -13, -180), Vector3.ZERO, {"on": 1}],
		["esc", Vector3(0, 9.5, -180), Vector3(0, 180, 0), {"on": 1}],
	]
	match which:
		"Plane":
			return {"size": "half", "at": Vector3(0, 8, 100), "turn": 0.0, "pieces": plane, "parts": [
				{"kind": "rc_rx", "c": 0, "y": 3, "rot": 0},
				{"kind": "esc", "c": 9, "y": 3, "rot": 0},
				{"kind": "servo", "c": 13, "y": 3, "rot": 0},
				{"kind": "servo", "c": 17, "y": 3, "rot": 0},
				{"kind": "servo", "c": 21, "y": 3, "rot": 0},
				{"kind": "motor2212", "c": 0, "y": 3},
				{"kind": "lipo2s", "c": 0, "y": 3, "value": 2200.0},
			], "wires": [
				[0, 4, 0, 1, "black"], [1, 4, 1, 0, "red"], [9, 4, 9, 1, "black"], [10, 4, 10, 0, "red"],
				[13, 4, 13, 1, "black"], [14, 4, 14, 0, "red"], [17, 4, 17, 1, "black"], [18, 4, 18, 0, "red"], [21, 4, 21, 1, "black"], [22, 4, 22, 0, "red"],
				[2, 5, 15, 5, "yellow"], [3, 6, 19, 6, "green"], [4, 7, 11, 7, "white"], [5, 5, 23, 5, "blue"],
			]}
		"Plane with an autopilot":
			return {"size": "half", "at": Vector3(0, 8, 100), "turn": 0.0, "pieces": plane, "parts": [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "esc", "c": 9, "y": 4, "rot": 0},
				{"kind": "servo", "c": 13, "y": 4, "rot": 0},
				{"kind": "servo", "c": 17, "y": 4, "rot": 0},
				{"kind": "servo", "c": 21, "y": 4, "rot": 0},
				{"kind": "rc_ibus", "c": 25, "y": 4, "rot": 0},
				{"kind": "mpu6050", "c": 9, "y": 14, "rot": 0},
				{"kind": "bmp280", "c": 18, "y": 14, "rot": 0},
				{"kind": "motor2212", "c": 0, "y": 3},
				{"kind": "lipo2s", "c": 0, "y": 3, "value": 2200.0},
			], "wires": [
				[0, 4, 0, 0, "red"], [1, 4, 1, 1, "black"], [2, 4, 2, 16, "orange"], [28, 1, 28, 17, "black"],
				[9, 5, 9, 1, "black"], [10, 5, 10, 0, "red"], [13, 5, 13, 1, "black"], [14, 5, 14, 0, "red"],
				[17, 5, 17, 1, "black"], [18, 5, 18, 0, "red"], [21, 5, 21, 1, "black"], [22, 5, 22, 0, "red"],
				[3, 4, 11, 5, "white"], [4, 3, 15, 5, "yellow"], [6, 4, 19, 5, "green"], [7, 3, 23, 5, "blue"],
				[25, 5, 25, 1, "black"], [26, 5, 26, 0, "red"], [5, 13, 27, 5, "yellow"],
				[9, 13, 8, 16, "orange"], [10, 13, 8, 17, "black"], [2, 13, 11, 13, "blue"], [1, 14, 12, 13, "green"],
				[18, 13, 17, 16, "orange"], [19, 13, 17, 17, "black"], [11, 12, 20, 13, "blue"], [12, 12, 21, 13, "green"],
			]}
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
		"Robot mower":  # The axle, the blades and the receiver all lie over the same spot. The battery is in front, so
			# that it stands on its wheels and one caster: with two, a bump under each would lift the wheels.
			return {"size": "half", "at": Vector3(0, 1.5, 0), "turn": 0.0, "pieces": [
				["plate_200", Vector3.ZERO, Vector3.ZERO, {}],
				["deck", Vector3(0, -55.5, 0), Vector3.ZERO, {}],
				["standoff_40", Vector3(-20, -21.5, -70), Vector3.ZERO, {}],
				["standoff_40", Vector3(20, -21.5, -70), Vector3.ZERO, {}],
				["standoff_40", Vector3(-20, -21.5, 70), Vector3.ZERO, {}],
				["standoff_40", Vector3(20, -21.5, 70), Vector3.ZERO, {}],
				["plate_100", Vector3(-130, -40, -20), Vector3(0, 90, 0), {}],
				["plate_100", Vector3(130, -40, -20), Vector3(0, 90, 0), {}],
				["gearmotor", Vector3(-170, -55.5, -20), Vector3(0, 180, 0), {}],
				["gearmotor", Vector3(170, -55.5, -20), Vector3(0, 180, 0), {}],
				["wheel_off", Vector3(-197, -55.5, 0), Vector3(0, 180, 0), {}],
				["wheel_off", Vector3(197, -55.5, 0), Vector3.ZERO, {}],
				["plate_100", Vector3(0, -40, -160), Vector3.ZERO, {}],
				["standoff_20", Vector3(0, -51.5, -180), Vector3.ZERO, {}],
				["standoff_20", Vector3(0, -51.5, -200), Vector3.ZERO, {}],
				["caster", Vector3(0, -74.5, -190), Vector3.ZERO, {}],
				["lipo2s", Vector3(0, -30.5, -150), Vector3(0, 90, 0), {"on": 12}],
			], "parts": [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "drv8833", "c": 10, "y": 6, "rot": 0},
				{"kind": "rtk", "c": 17, "y": 3, "rot": 0},
				{"kind": "rc_ibus", "c": 28, "y": 14, "rot": 2},
				{"kind": "deck", "c": 14, "y": 14, "rot": 0},
				{"kind": "compass", "c": 20, "y": 14, "rot": 0},
				{"kind": "buzzer", "c": 26, "y": 4, "rot": 0},
				{"kind": "gearmotor", "c": 10, "y": 12, "c2": 11, "y2": 12},
				{"kind": "gearmotor", "c": 12, "y": 12, "c2": 13, "y2": 12},
				{"kind": "lipo2s", "c": 0, "y": 3, "value": 2200.0},
			], "wires": [
				[0, 4, 0, 0, "red"], [1, 4, 1, 1, "black"], [2, 4, 2, 16, "orange"], [28, 1, 28, 17, "black"],
				[3, 4, 12, 4, "yellow"], [4, 3, 13, 3, "orange"], [6, 4, 14, 5, "blue"], [7, 5, 15, 5, "white"], [11, 4, 11, 1, "black"],
				[14, 13, 14, 17, "black"], [15, 13, 9, 0, "red"], [16, 13, 10, 4, "orange"], [5, 4, 17, 13, "white"], [6, 13, 18, 13, "yellow"],
				[17, 4, 17, 0, "red"], [18, 4, 18, 1, "black"], [19, 4, 0, 13, "green"],
				[28, 13, 27, 17, "black"], [27, 13, 27, 0, "red"], [26, 13, 5, 13, "yellow"],
				[20, 13, 20, 16, "orange"], [21, 13, 21, 17, "black"], [2, 13, 22, 13, "green"], [1, 14, 23, 13, "blue"],
				[7, 13, 26, 5, "purple"], [29, 5, 29, 1, "black"],
			]}
		"Drone":
			return {"size": "half", "at": Vector3(0, 11.5, 0), "turn": 0.0, "pieces": _cross(), "parts": [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "esc", "c": 9, "y": 4, "rot": 0, "swap": true},  # front left, front right, back left, back right
				{"kind": "esc", "c": 13, "y": 4, "rot": 0},
				{"kind": "esc", "c": 17, "y": 4, "rot": 0},
				{"kind": "esc", "c": 21, "y": 4, "rot": 0, "swap": true},
				{"kind": "rc_ibus", "c": 25, "y": 4, "rot": 0},
				{"kind": "mpu6050", "c": 9, "y": 14, "rot": 0},
				{"kind": "bmp280", "c": 18, "y": 14, "rot": 0},
				{"kind": "flow", "c": 24, "y": 14, "rot": 0},
				{"kind": "motor2212", "c": 0, "y": 3},
				{"kind": "motor2212", "c": 0, "y": 3},
				{"kind": "motor2212", "c": 0, "y": 3},
				{"kind": "motor2212", "c": 0, "y": 3},
				{"kind": "lipo3s", "c": 0, "y": 3, "value": 2200.0},
			], "wires": [
				[0, 4, 0, 0, "red"], [1, 4, 1, 1, "black"], [2, 4, 2, 16, "orange"], [28, 1, 28, 17, "black"],
				[9, 5, 9, 1, "black"], [13, 5, 13, 1, "black"], [17, 5, 17, 1, "black"], [21, 5, 21, 1, "black"], [10, 5, 10, 0, "red"],  # one of them feeds the board
				[3, 4, 11, 5, "white"], [4, 3, 15, 5, "white"], [6, 4, 19, 5, "white"], [7, 3, 23, 5, "white"],
				[25, 5, 25, 1, "black"], [26, 5, 26, 0, "red"], [5, 13, 27, 5, "yellow"],
				[9, 13, 8, 16, "orange"], [10, 13, 8, 17, "black"], [2, 13, 11, 13, "blue"], [1, 14, 12, 13, "green"],
				[18, 13, 17, 16, "orange"], [19, 13, 17, 17, "black"], [11, 12, 20, 13, "blue"], [12, 12, 21, 13, "green"],
				[24, 13, 23, 16, "orange"], [25, 13, 23, 17, "black"], [6, 13, 26, 13, "yellow"], [0, 13, 27, 13, "green"], [7, 13, 28, 13, "blue"], [4, 13, 29, 13, "white"],
			]}
	return {}


## A drone's frame: four tubes like an X on a plate, with a motor at the end of each.
static func _cross() -> Array:
	var out := [["plate_drone", Vector3.ZERO, Vector3.ZERO, {}], ["lipo3s", Vector3(0, -13.5, 0), Vector3.ZERO, {"on": 0}], ["flow", Vector3(33, -6, 0), Vector3(0, 0, 180), {"on": 0}]]
	for k in 4:
		var way: Vector3 = Vector3([-1, 1, -1, 1][k], 0, [-1, -1, 1, 1][k]).normalized()
		var yaw: float = [45, -45, -45, 45][k]  # of the tube
		var tube := out.size()
		out.append(["tube_200", way * 110 + Vector3(0, 6.5, 0), Vector3(0, yaw, 0), {}])
		out.append(["motor2212", way * 195 + Vector3(0, 11.5, 0), Vector3(0, yaw - 90, 0), {}])
		out.append(["prop_10l" if k in [1, 2] else "prop_10r", way * 195 + Vector3(0, 49.5, 0), Vector3(0, 20 + 50 * k, 0), {}])
		out.append(["esc", way * 115 + Vector3(0, 16, 0), Vector3(0, [-135, 135, -45, 45][k], 0), {"on": tube}])
		out.append(["standoff_40", way * 180 + Vector3(0, -18.5, 0), Vector3.ZERO, {}])
	return out


const LIST := {
	"RC car": "Steering, a strong motor and a receiver. No chip and no sketch needed: switch the transmitter on and drive.",
	"Robot": "Two gear motors, an ESP32-C3 and a distance sensor. Finds its own way round obstacles. Sketch: robot.",
	"Robot mower": "Two gear motors, a mowing deck, an ESP32-C3 and a receiver that knows its place to a centimetre. Wants a base station as well. Sketch: mower.",
	"Drone": "Four motors, an ESP32-C3 that keeps it level, and a receiver. Sketch: drone.",
	"Plane": "A motor, three servos and a receiver. No chip and no sketch needed: switch the transmitter on and fly.",
	"Plane with an autopilot": "The plane with an ESP32-C3 that keeps it level and can circle by itself. Sketch: plane.",
	"Self-driving car": "The RC car with an ESP32-C3 in place of the receiver. Sketch: self_driving_car.",
	"Battle bot": BotPlans.LIST["Battle bot"],
	"Battle bot with a disc": BotPlans.LIST["Battle bot with a disc"],
	"Battle bot with a chip": BotPlans.LIST["Battle bot with a chip"],
	"Battle bot on its own": BotPlans.LIST["Battle bot on its own"],
	"Catapult with a servo": RunPlans.LIST["Catapult with a servo"],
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
	f.title = which if which == "RC car" or Rivals.LIST.has(which) else which.to_lower()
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
	if BotPlans.has(which):  # the first blow would shake everything out that is only plugged in
		for d in b.parts + b.wires:
			d.soldered = true
	var made := []
	for q in p.pieces:
		var d := {"kind": q[0], "at": Transform3D(Basis.from_euler(q[2] * PI / 180.0), q[1] * MM)}
		if Framing.KINDS[q[0]].get("part", false):
			d.part = ids[q[0]].pop_front()
		if q[3].has("servo"):
			d.link = {"servo": made[q[3].servo], "back": q[3].get("back", true), "much": q[3].get("much", 0.42), "straight": q[3].get("straight", 92.7)}  # 1.5 ms on its wire
		var id := f.add_piece(d)
		if q[3].has("on"):
			var n: int = q[3].get("straps", 1)
			for k in n:
				f.hold(made[q[3].on], id, "strap", d.at.origin + d.at.basis.z * (k - (n - 1) / 2.0) * 45 * MM, Vector3.UP)
		made.append(id)
	f.mount(b, Transform3D(Basis(Vector3.UP, deg_to_rad(p.turn)), p.at * MM), made[0])
	for off in p.get("tied", []):  # more straps over the board, this far from its middle
		f.hold(made[0], f.pieces[-1].id, "strap", (p.at + off) * MM, Vector3.UP)
	f.rebuild()
	b.rebuild()
