class_name DriveParts
## The parts that make things drive and fly, as far as they belong to a circuit: motors, speed
## controllers, flight packs and the receiver. The numbers behind them are in the simulator's drive.rs.
## Most have a body that lies beside the board until it is mounted on a frame.

const P := Parts.P
const MM := 0.001
const STEEL := Color(0.78, 0.79, 0.81)
const BLACK := Color(0.05, 0.05, 0.06)
const PACKS := ["lipo2s", "lipo3s"]
const BATTERIES := ["lipo", "batt9v", "lipo2s", "lipo3s"]  ## those with a switch and a charge
const CONTROLLERS := {"esc_car": ["motor380"], "esc": ["motor2212", "motor2826"], "esc_bot": ["botmotor"], "deck": []}  ## and the motors that fit. A mowing deck has its own
const RECEIVERS := ["rc_rx", "rc_ibus"]
## These have plugs of their own that go into a speed controller, and touch no hole of the board.
const PLUGS := {"lipo2s": ["+", "-"], "lipo3s": ["+", "-"], "motor380": ["A", "B"], "motor2212": ["A", "B", "C"], "botmotor": ["A", "B"], "motor2826": ["A", "B", "C"]}
const MOTORS := ["gearmotor", "motor380", "motor2212", "botmotor", "motor2826"]
## Where the wires of a motor for robots come out, in millimetres.
const TAGS := {"motor380": [Vector3(-6, 6, 32), Vector3(6, 6, 32)], "botmotor": [Vector3(-24, 3, -5), Vector3(-24, 3, 5)]}
const WHY := {
	"no_battery": "It gets no power. Its battery is empty, switched off or not plugged in.",
	"no_motor": "No motor is plugged into it.",
}


static func info() -> Dictionary:
	return MowParts.info().merged(ScrapParts.info()).merged(LiftParts.info()).merged(Home.info()).merged({
		"gearmotor": {
			"name": "Gear motor", "leads": ["+", "-"], "min": 1, "mass": 0.029, "far": true,
			"about": "Slow and strong: 200 turns a minute at 6 V. A pin can't feed it: put a DRV8833 in between. Swap its wires and it turns the other way.",
		},
		"drv8833": {
			"name": "DRV8833 motor driver", "wide": true, "size": Vector2(6, 6), "mass": 0.002,
			"about": "Drives two motors in both directions. OUT1 follows IN1, OUT2 follows IN2 and so on, with the strength of the supply at VM: 2.7 to 10.8 V. PWM on an input sets the speed.",
			"pins": Parts._two_rows(["VM", "GND", "IN1", "IN2", "IN3", "IN4"], ["OUT1", "OUT2", "OUT3", "OUT4"], 5),
		},
		"motor380": {
			"name": "Rear axle with motor", "size": Vector2(1, 1), "mass": 0.165, "pins": [],
			"about": "A strong motor and its gears, with an axle for two wheels. Its thick wires go into a speed controller, not into the board.",
		},
		"esc_car": {
			"name": "Speed controller for cars", "size": Vector2(3, 1), "mass": 0.034,
			"about": "Drives a strong motor by the pulses at SIG: 1.5 ms is stop, 2 ms full ahead, 1 ms full back. Wants half a second of stop first. Makes 5 V for your board.",
			"pins": [["GND", 0, 0], ["5V", 1, 0], ["SIG", 2, 0]],
		},
		"lipo2s": {
			"name": "Flight pack 2S, 2200 mAh", "size": Vector2(1, 1), "mass": 0.122, "pins": [], "value": 2200.0,
			"about": "Two lithium cells in a row: 6.0 to 8.4 V and a lot of current. Plugs into a speed controller, which also feeds the board. Needs a charger when it is empty.",
		},
		"motor2212": {
			"name": "Brushless motor 2212", "size": Vector2(1, 1), "mass": 0.053, "pins": [],
			"about": "Turns a propeller: 920 turns a minute for each volt. Has three wires, which go into a speed controller for brushless motors. Swap any two and it turns the other way.",
		},
		"esc": {
			"name": "Speed controller, brushless, 30 A", "size": Vector2(3, 1), "mass": 0.025,
			"about": "Drives one brushless motor by the pulses at SIG: 1 ms is off, 2 ms is everything. Wants to see 1 ms first. Makes 5 V for your board.",
			"pins": [["GND", 0, 0], ["5V", 1, 0], ["SIG", 2, 0]],
		},
		"flow": {
			"name": "Flow sensor ADNS-3080", "size": Vector2(6, 1), "mass": 0.006,
			"about": "Looks down from a drone and sees how the ground moves by, like an optical mouse. With it a drone stays in its place when the wind blows. Speaks SPI. 3.3 or 5 V.",
			"pins": [["VCC", 0, 0], ["GND", 1, 0], ["SCK", 2, 0], ["MISO", 3, 0], ["MOSI", 4, 0], ["CS", 5, 0]],
		},
		"lipo3s": {
			"name": "Flight pack 3S, 2200 mAh", "size": Vector2(1, 1), "mass": 0.180, "pins": [], "value": 2200.0,
			"about": "Three lithium cells in a row: 9.0 to 12.6 V and a lot of current, enough to fly for some ten minutes. Plugs into speed controllers, as many as you like. Needs a charger when it is empty.",
		},
		"rc_ibus": {
			"name": "Small receiver, iBUS", "size": Vector2(3, 1), "mass": 0.002,
			"about": "Hears your transmitter and tells a chip all channels over a single wire, as serial data, 140 times a second. For everything that flies by a sketch. Runs on 5 V.",
			"pins": [["GND", 0, 0], ["5V", 1, 0], ["IBUS", 2, 0]],
		},
		"rc_rx": {
			"name": "Receiver, 6 channels", "size": Vector2(8, 1), "mass": 0.007,
			"about": "Hears your transmitter. Each channel gives the pulses a servo or a speed controller wants, so a car needs no chip: CH1 steers, CH2 is the gas. Runs on 5 V.",
			"pins": [["GND", 0, 0], ["5V", 1, 0], ["CH1", 2, 0], ["CH2", 3, 0], ["CH3", 4, 0], ["CH4", 5, 0], ["CH5", 6, 0], ["CH6", 7, 0]],
		},
	}).merged(BotParts.info())


# ---- plugs

## Plugs what has just come into the first controller that wants one, and forgets what is gone. What the
## player pulled out stays out.
static func join_up(b: ProtoBoard) -> void:
	for d in b.parts:
		if not d.kind in CONTROLLERS:
			continue
		for way in ["bat", "mot"]:
			if d.has(way):
				d[way] = int(d[way])
				if d[way] != 0 and b.find(d[way]).is_empty():
					d.erase(way)
			if not d.has(way):
				var free := candidates(b, d, way)
				if free:
					d[way] = free[0].id


## What could be plugged into a controller: any pack, or a motor that no other one drives.
static func candidates(b: ProtoBoard, d: Dictionary, way: String) -> Array:
	var out := []
	for o in b.parts:
		if o.kind in PACKS if way == "bat" else o.kind in CONTROLLERS[d.kind]:
			if way == "bat" or not b.parts.any(func(c): return c.id != d.id and c.get("mot", 0) == o.id):
				out.append(o)
	return out


## The numbers, for the simulation, of the pins that are not in holes of the board.
static func plugs(b: ProtoBoard, d: Dictionary) -> Dictionary:
	var first := func(id: int) -> int:
		var mine := b.parts.filter(func(o): return PLUGS.has(o.kind) or o.kind in CONTROLLERS).map(func(o): return o.id)
		return BoardSim.HOLES - 1 - mine.find(id) * 8
	if PLUGS.has(d.kind):
		var out := {}
		for n in PLUGS[d.kind]:
			out[n] = first.call(d.id) - (0 if d.kind in PACKS else 2) - PLUGS[d.kind].find(n)
		return out
	if d.kind in CONTROLLERS:
		var bat: int = first.call(d.bat if d.get("bat", 0) else d.id)
		var mot: int = first.call(d.mot if d.get("mot", 0) else d.id) - 2
		if d.kind == "deck":
			return {"BAT+": bat, "BAT-": bat - 1}
		var swap := 1 if d.get("swap", false) else 0
		return {"BAT+": bat, "BAT-": bat - 1, "A": mot - swap, "B": mot - 1 + swap, "C": mot - 2}
	return {}


## Puts a part on the board in holes that nothing is joined to yet, the first that are free. Returns its
## id, or 0 when there is no room. `more` is what else there is to say about it, for a used one.
static func wire_in(b: ProtoBoard, kind: String, more := {}) -> int:
	var d := {"kind": kind, "c": 0, "y": 3, "rot": 0}
	if Parts.INFO[kind].has("value"):
		d.value = Parts.INFO[kind].value
	d.merge(more, true)
	if PLUGS.has(kind):
		return maxi(b.add_part(d), 0)
	if b is CircuitBoard:
		return 0
	var used := {}
	for h in b.taken():
		used[b.strip(h)] = true
	for y in [13, 4]:
		for c in range(b.cols - 1, -1, -1):
			var at := d.merged({"c": c, "y": y}, true)
			if Parts.INFO[kind].has("leads"):
				at.merge({"c2": c + 1, "y2": y})
			if b.fits(at) and not b.pins_of(at).values().any(func(h): return used.has(b.strip(h))):
				return maxi(b.add_part(at), 0)
	return 0


# ---- on the bench

## Charges what is on the charger. Called once a second.
static func charge(b: ProtoBoard) -> void:
	for d in b.parts:
		if d.get("charging", false) and b.looks.has(d.id):
			b.sim.set_charge(d.id, b.looks[d.id].level + 0.02)
			if b.looks[d.id].level > 0.98:
				d.charging = false
				b.sim.set_charge(d.id, 1.0)
				b.set_input(d.id, 1.0)


## What a part is doing, for the panel on the right. Empty for parts of other files.
static func words(b: ProtoBoard, d: Dictionary, l: Dictionary) -> String:
	match d.kind:
		"gearmotor", "motor380", "motor2212", "botmotor", "motor2826":
			return "%.1f turns a second   %.2f A" % [absf(l.level), absf(l.amps)]
		"lipo2s", "lipo3s":
			return "%.2f V   %.1f A   %d %% charged" % [l.volts, l.amps, roundi(l.level * 100)] + ("\nOn the charger" if d.get("charging", false) else "")
		"rc_rx", "rc_ibus":
			return "No power: it wants 5 V." if not l.powered else "Hears the transmitter" if l.level > 0.5 else "Waits for its transmitter"
		"toy_rx":
			return ScrapParts.words(l)
		"flow":
			return "No power" if not l.powered else "Looks at the ground"
		"deck", "rtk":
			return MowParts.words(d, l)
		"slot", "tcs34725":
			return LiftParts.words(d, l)
		"ireye":
			return "No power" if not l.powered else "Sees something close: OUT is LOW" if l.level > 0.5 else "Sees nothing: OUT is HIGH"
		"homebox":
			return Home.words(l)
		"drv8833":
			return "No power at VM" if l.volts < 2.7 else "%.2f V at VM" % l.volts
		"servo_big":
			return "%.0f degrees   %.1f A" % [l.level, l.amps]
		"esc_car", "esc", "esc_bot":
			match l.get("trouble", ""):
				"": return "%d %%   %.1f A   %.1f V" % [roundi(l.level * 100.0), l.amps, l.volts]
				"no_signal": return "No pulses at SIG. A receiver or a sketch has to send them."
				"not_armed": return "It waits for half a second of stop: 1.5 ms at SIG." if d.kind == "esc_car" else "It waits for a moment of off: 1 ms at SIG."
				var why: return WHY.get(why, "")
	return ""


## Switches and buttons for a part, in the panel on the right. `again` shows the panel anew.
static func options(panel: Node, b: ProtoBoard, d: Dictionary, bank: Bank, again: Callable) -> void:
	if d.kind in PACKS:
		var sw := CheckButton.new()
		sw.text = "Plugged in"
		sw.focus_mode = Control.FOCUS_NONE
		sw.button_pressed = d.get("input", 1.0) > 0.5
		sw.disabled = d.get("charging", false)
		sw.toggled.connect(func(on):
			b.set_input(d.id, 1.0 if on else 0.0)
			Sounds.play("click", b.global_position))
		panel.add_child(sw)
		if bank.has("charger"):
			Ui.button(panel, "Take it off the charger" if d.get("charging", false) else "Put it on the charger", func():
				d.charging = not d.get("charging", false)
				b.set_input(d.id, 0.0 if d.charging else 1.0)
				Sounds.play("click", b.global_position)
				again.call(), "Full in less than a minute. While it charges, the board gets nothing from it.")
		else:
			Ui.wrapped(panel, "The Parts Bin has a charger for it.", 270, 13)
	elif d.kind in CONTROLLERS:
		for way in ["bat", "mot"] if CONTROLLERS[d.kind] else ["bat"]:
			var o := OptionButton.new()
			o.focus_mode = Control.FOCUS_NONE
			o.add_item("No battery" if way == "bat" else "No motor", 0)
			for c in candidates(b, d, way):
				o.add_item("%s (%d)" % [Parts.INFO[c.kind].name, c.id], c.id)
				if d.get(way, 0) == c.id:
					o.select(o.item_count - 1)
			o.item_selected.connect(func(i):
				b.remember(b.to_save())
				d[way] = o.get_item_id(i)
				b.rebuild())
			panel.add_child(o)
		if d.kind == "deck":
			return
		Ui.button(panel, "Swap two wires of the motor", func():
			b.remember(b.to_save())
			d.swap = not d.get("swap", false)
			b.rebuild()
			Sounds.play("tap", b.global_position), "It turns the other way then")


# ---- how they look

## Where the bodies are, in the board's space: on the frame, or in a row in front of the board.
static func places(b: ProtoBoard) -> Dictionary:
	var out := {}
	for d in b.parts:
		if b.bodies.has(d.id):
			out[d.id] = b.bodies[d.id]
		elif d.kind in MOTORS or d.kind in PACKS or d.kind in CONTROLLERS or d.kind in ["flow", "servo_big", "slot", "tcs34725", "ireye"]:
			var k: Dictionary = Framing.KINDS[d.kind]
			var at := b.room_beside(d, Vector3(k.size.x, 0, k.size.z))
			out[d.id] = Transform3D(Basis(), Vector3(at.x, k.size.y / 2 - Framing.middle(d).y, at.y))
	return out


## Whether this file draws the part's body, at `at` in the board's space.
static func draw(b: ProtoBoard, m: Node3D, d: Dictionary, at: Dictionary) -> bool:
	if not at.has(d.id):
		return false
	var back := m.transform.affine_inverse()
	var here: Transform3D = at[d.id]
	var body: Node3D = m.get_node("body") if d.kind == "servo" else Node3D.new()
	if d.kind != "servo":
		body.name = "body"
		m.add_child(body)
		DriveParts.body(body, d.kind)
	body.transform = back * here
	var pins := b.pins_of(d)
	var hole := func(n: String) -> Vector3: return back * b.hole_pos(pins[n].x, pins[n].y) + Vector3(0, 0.002, 0)
	var on := func(v: Vector3) -> Vector3: return body.transform * (v * MM)
	match d.kind:
		"servo", "servo_big":
			for i in 3:
				_wire(m, on.call(Vector3(-11.5 if d.kind == "servo" else -20.0, 4, (i - 1) * 1.3)), hole.call(["GND", "VCC", "SIG"][i]), [Color(0.32, 0.17, 0.08), Color(0.8, 0.08, 0.06), Color(0.95, 0.5, 0.08)][i], 0.65)
		"gearmotor":
			for i in 2:
				_wire(m, on.call(Vector3(-2 + 4 * i, 0, 34)), hole.call("+-"[i]), ProtoBoard.WIRE_COLORS[["red", "black"][i]], 0.7)
		"flow":
			for i in 6:
				_wire(m, on.call(Vector3(-6.35 + 2.54 * i, 2, -12)), hole.call(["VCC", "GND", "SCK", "MISO", "MOSI", "CS"][i]), ProtoBoard.WIRE_COLORS[["red", "black", "yellow", "green", "blue", "white"][i]], 0.45)
		"slot", "tcs34725", "ireye":
			var names: Array = Parts.INFO[d.kind].pins.map(func(p): return p[0])
			for i in names.size():
				_wire(m, on.call(Vector3((i - names.size() / 2) * 2, -3, 4.5)), hole.call(names[i]), ProtoBoard.WIRE_COLORS[["red", "black", "yellow", "green"][i]], 0.45)
		"deck":
			MowParts.wires(b, m, d, on, hole, back, at)
		"lipo", "batt9v":
			for i in 2:
				_wire(m, on.call(Vector3(-9 + 2 * i, 0, -11)), hole.call("+-"[i]), ProtoBoard.WIRE_COLORS[["red", "black"][i]], 0.7)
		_:
			if d.kind in CONTROLLERS:
				var small: bool = d.kind == "esc"
				var end := 24 if small else 17 if d.kind == "esc_car" else 13
				for i in 3:
					_wire(m, on.call(Vector3((i - 1) * 1.3 + (8 if small else 0), 2, -end)), hole.call(["GND", "5V", "SIG"][i]), ProtoBoard.WIRE_COLORS[["black", "red", "white"][i]], 0.6)
				if at.has(d.get("bat", 0)):
					var pack: Transform3D = back * at[d.bat]
					for i in 2:
						_wire(m, on.call(Vector3(-8 + 3 * i, 0, -end if small else end)), pack * (Vector3(-10 + 4 * i, 3, -52) * MM), ProtoBoard.WIRE_COLORS[["red", "black"][i]], 1.3)
				if at.has(d.get("mot", 0)):
					var motor: Transform3D = back * at[d.mot]
					var to: Array = TAGS.get(b.find(d.mot).kind, [])
					if small:  # out of the motor's foot, on the side of the controller
						var side := (motor.affine_inverse() * (body.transform * Vector3.ZERO) * Vector3(1, 0, 1)).normalized()
						to = [-1, 0, 1].map(func(k): return (side * 13 + side.cross(Vector3.UP) * k * 3.5) + Vector3(0, 3, 0))
					if d.get("swap", false):
						to = [to[1], to[0]] + to.slice(2)
					for i in to.size():
						var from := Vector3(-4 + 4 * i, 0, end) if small else Vector3(5 + 3 * i, 0, end) if d.kind == "esc_car" else Vector3(2 + 3 * i, 0, end)
						_wire(m, on.call(from), motor * (to[i] * MM), ProtoBoard.WIRE_COLORS[["yellow", "blue", "black"][i]], 1.2 if d.kind == "esc_car" else 0.9)
	return true


## A wire with some slack between two points of the model `m`. r in millimetres.
static func _wire(m: Node3D, a: Vector3, b: Vector3, color: Color, r: float) -> void:
	var lift := Vector3(0, 0.006 + a.distance_to(b) * 0.22, 0)
	var pts := PackedVector3Array()
	for k in 17:
		pts.append(a.bezier_interpolate(a + lift * 0.6, b + lift, b, k / 16.0))
	MeshKit.add(m, MeshKit.tube(pts, r * MM, 7), MeshKit.mat(color, 0.5))


## The body of a part, around the same point as in Framing.
static func body(n: Node3D, kind: String) -> void:
	var steel := MeshKit.mat(STEEL, 0.3, 0.9)
	var black := MeshKit.mat(BLACK, 0.5)
	match kind:
		"deck": MowParts.body(n)
		"slot", "tcs34725": LiftParts.body(n, kind)
		"ireye": BotParts._eye(n)
		"gearmotor":
			var yellow := MeshKit.mat(Color(0.95, 0.72, 0.06), 0.45)
			MeshKit.box(n, Vector3(18, 22, 37) * MM, yellow, Vector3(0, 0, -16) * MM)
			MeshKit.cyl(n, 10.5 * MM, 26 * MM, steel, Vector3(0, 0, 15) * MM, Vector3(90, 0, 0))
			MeshKit.cyl(n, 10.4 * MM, 6 * MM, MeshKit.mat(Color(0.9, 0.9, 0.88), 0.5), Vector3(0, 0, 31) * MM, Vector3(90, 0, 0))
			MeshKit.box(n, Vector3(20, 23, 3) * MM, MeshKit.mat(Color(0.2, 0.2, 0.22), 0.6), Vector3(0, 0, 4) * MM)
			MeshKit.box(n, Vector3(14, 3, 30) * MM, black, Vector3(0, 12.5, 0) * MM)
			MeshKit.cyl(n, 2.5 * MM, 46 * MM, MeshKit.mat(Color(0.93, 0.93, 0.9), 0.5), Vector3(0, 0, -20) * MM, Vector3(0, 0, 90))
		"motor380":
			var grey := MeshKit.mat(Color(0.13, 0.14, 0.16), 0.55)
			MeshKit.box(n, Vector3(30, 33, 40) * MM, grey, Vector3(0, 0, -8) * MM)
			MeshKit.box(n, Vector3(70, 6, 26) * MM, grey, Vector3(0, 14.5, 0) * MM)
			MeshKit.cyl(n, 7 * MM, 98 * MM, grey, Vector3(0, 0, -10) * MM, Vector3(0, 0, 90))
			MeshKit.cyl(n, 2.5 * MM, 156 * MM, steel, Vector3(0, 0, -10) * MM, Vector3(0, 0, 90))
			MeshKit.cyl(n, 14 * MM, 32 * MM, steel, Vector3(0, 0, 18) * MM, Vector3(90, 0, 0))
			for x in [-6, 6]:
				MeshKit.box(n, Vector3(3, 1, 4) * MM, MeshKit.mat(Color(0.85, 0.6, 0.25), 0.3, 0.9), Vector3(x, 6, 34) * MM)
		"esc_car":
			MeshKit.box(n, Vector3(28, 9, 34) * MM, MeshKit.mat(Color(0.08, 0.2, 0.5), 0.4), Vector3(0, -2.5, 0) * MM)
			for i in 7:
				MeshKit.box(n, Vector3(1.4, 5, 26) * MM, steel, Vector3(-10.5 + i * 3.5, 4.5, 0) * MM)
			MeshKit.label(n, "40A", Vector3(0, 0, 17.2) * MM, 5.0, Color.WHITE, Vector3.ZERO)
			Parts._led_smd(n, "power", Vector3(11, 2.2, -15.5) * MM, Color(0.2, 1.0, 0.3))
		"flow":  # its lens is on the far side from what it sticks to
			Parts._pcb(n, Vector2(20, 24), Color(0.05, 0.25, 0.12), Vector3(0, -3.5, 0) * MM)
			MeshKit.box(n, Vector3(11, 4, 11) * MM, black, Vector3(0, -0.5, 1) * MM)
			MeshKit.cyl(n, 5 * MM, 4 * MM, black, Vector3(0, 2.5, 1) * MM)
			MeshKit.cyl(n, 3.4 * MM, 0.4 * MM, MeshKit.mat(Color(0.12, 0.14, 0.3), 0.05, 0.6), Vector3(0, 4.5, 1) * MM)
		"esc":
			MeshKit.slab(n, Vector3(24, 8, 46) * MM, 2 * MM, MeshKit.mat(Color(0.75, 0.55, 0.05), 0.35), Vector3(0, -4.5, 0) * MM)
			MeshKit.label(n, "30A  BEC 5V", Vector3(0, 3.7, 0) * MM, 5.0, BLACK, Vector3(-90, 90, 0))
		"motor2212":
			MeshKit.cyl(n, 13 * MM, 4 * MM, steel, Vector3(0, 2, 0) * MM)
			MeshKit.cyl(n, 11.5 * MM, 5 * MM, MeshKit.mat(Color(0.65, 0.33, 0.12), 0.35, 0.8), Vector3(0, 6, 0) * MM)
			MeshKit.cyl(n, 14 * MM, 14 * MM, black, Vector3(0, 15.5, 0) * MM, Vector3.ZERO, -1, 36)
			MeshKit.cyl(n, 14 * MM, 3.5 * MM, black, Vector3(0, 24.2, 0) * MM, Vector3.ZERO, 8 * MM, 36)
			for k in 12:
				var a := TAU * k / 12
				MeshKit.box(n, Vector3(0.6, 12, 2.4) * MM, steel, Vector3(cos(a) * 13.9, 15.5, -sin(a) * 13.9) * MM, Vector3(0, rad_to_deg(a), 0))
			MeshKit.cyl(n, 2.5 * MM, 17 * MM, steel, Vector3(0, 33, 0) * MM)
		"lipo3s":
			MeshKit.slab(n, Vector3(34, 24, 105) * MM, 3 * MM, MeshKit.mat(Color(0.1, 0.11, 0.13), 0.35), Vector3(0, -12, 0) * MM)
			MeshKit.box(n, Vector3(34.3, 22, 34) * MM, MeshKit.mat(Color(0.1, 0.45, 0.75), 0.5), Vector3(0, 0, 25) * MM)
			MeshKit.label(n, "3S  11.1 V\n2200 mAh", Vector3(0, 12.2, -16) * MM, 6.5, Color(0.95, 0.95, 0.95))
		"lipo2s":
			MeshKit.slab(n, Vector3(34, 16, 105) * MM, 3 * MM, MeshKit.mat(Color(0.1, 0.11, 0.13), 0.35), Vector3(0, -8, 0) * MM)
			MeshKit.box(n, Vector3(34.3, 14, 34) * MM, MeshKit.mat(Color(0.95, 0.5, 0.05), 0.5), Vector3(0, 0, 25) * MM)
			MeshKit.label(n, "2S  7.4 V\n2200 mAh", Vector3(0, 8.2, -16) * MM, 6.5, Color(0.95, 0.95, 0.95))
		"lipo", "batt9v":
			ProtoBoard.battery_body(n, kind, Vector3.ZERO)
		"servo":
			var s := Node3D.new()
			Parts._servo(s)
			var b := s.get_node("body")
			s.remove_child(b)
			b.position = Vector3.ZERO
			n.add_child(b)
			s.free()
		_:
			BotParts.body(n, kind)


static func steel_() -> Material:
	return MeshKit.mat(STEEL, 0.3, 0.9)


## What sits on the board itself, around the first pin.
static func build(n: Node3D, kind: String) -> void:
	match kind:
		"deck", "rtk": MowParts.build(n, kind)
		"slot", "tcs34725", "ireye": LiftParts.build(n, kind)
		"homebox": Home.build(n)
		"toy_rx": ScrapParts.build(n)
		"drv8833":
			Parts._header(n, 6, 0)
			Parts._header(n, 4, 5 * P)
			var mid := Vector3(2.5 * P, 2.5 * MM, 2.5 * P)
			Parts._pcb(n, Vector2(17, 16.5), Color(0.55, 0.07, 0.08), mid)
			MeshKit.box(n, Vector3(5, 1, 6.4) * MM, MeshKit.mat(BLACK, 0.4), mid + Vector3(0.5, 1.7, 0) * MM)
			Parts._pin_labels(n, kind, 3.75 * MM, 2.0)
		"rc_ibus":
			Parts._header(n, 3, 0)
			var mid := Vector3(P, 2.5 * MM, -7 * MM)
			Parts._pcb(n, Vector2(12, 19), Color(0.06, 0.07, 0.09), mid)
			MeshKit.box(n, Vector3(8, 1.6, 8) * MM, steel_(), mid + Vector3(0, 2, -2) * MM)
			Parts._pin_labels(n, kind, 2.7 * MM, 1.6)
			for x in [-1, 1]:
				MeshKit.add(n, MeshKit.tube(PackedVector3Array([mid + Vector3(x * 4, 2, -9) * MM, mid + Vector3(x * 6, 10, -15) * MM, mid + Vector3(x * 12, 24, -18) * MM]), 0.45 * MM, 6), MeshKit.mat(BLACK, 0.6))
			Parts._led_smd(n, "power", mid + Vector3(-3.5, 1.8, 5) * MM, Color(1.0, 0.15, 0.05))
		"flow":
			Parts._header(n, 6, 0)
			MeshKit.box(n, Vector3(6 * 2.54, 9, 2.6) * MM, MeshKit.mat(Color(0.1, 0.1, 0.11), 0.5), Vector3(2.5 * P, 5 * MM, 0))
		"esc_car", "esc", "esc_bot", "servo_big":
			Parts._header(n, 3, 0)
			MeshKit.box(n, Vector3(3 * 2.54, 9, 2.6) * MM, MeshKit.mat(Color(0.1, 0.1, 0.11), 0.5), Vector3(P, 5 * MM, 0))
		"rc_rx":
			Parts._header(n, 8, 0)
			var mid := Vector3(3.5 * P, 2.5 * MM, -9 * MM)
			MeshKit.slab(n, Vector3(23, 9, 24) * MM, 1.5 * MM, MeshKit.mat(Color(0.12, 0.13, 0.15), 0.45), mid)
			MeshKit.label(n, "2.4 GHz", mid + Vector3(0, 9.1, -5) * MM, 3.2, Color(0.95, 0.6, 0.2))
			for p in Parts.INFO.rc_rx.pins:
				MeshKit.label(n, p[0], Vector3(p[1] * P, 11.7 * MM, 0.2 * MM), 1.3, Color.WHITE, Vector3(-90, 90, 0))
			for x in [-1, 1]:
				MeshKit.add(n, MeshKit.tube(PackedVector3Array([mid + Vector3(x * 8, 6, -12) * MM, mid + Vector3(x * 12, 14, -20) * MM, mid + Vector3(x * 22, 26, -24) * MM]), 0.5 * MM, 6), MeshKit.mat(BLACK, 0.6))
			Parts._led_smd(n, "power", mid + Vector3(-8, 9.2, 8) * MM, Color(1.0, 0.15, 0.05))


## Lamps, and the sound of the motors.
static func animate(b: ProtoBoard, m: Node3D, d: Dictionary, l: Dictionary) -> void:
	match d.kind:
		"deck", "rtk": MowParts.animate(b, m, d, l)
		"gearmotor": b._buzz(d.id, m, absf(l.level) * 95.0, -30.0)
		"motor380": b._buzz(d.id, m, absf(l.level) * 28.0, -20.0)
		"motor2212": b._buzz(d.id, m, absf(l.level) * 2.0, -15.0)  # two blades pass
		"motor2826": b._buzz(d.id, m, absf(l.level) * 2.0, -13.0)
		"botmotor": b._buzz(d.id, m, absf(l.level) * 60.0, -24.0)
		"rc_rx", "rc_ibus", "toy_rx": b._glow(d.id, "power", 4.0 if l.powered and (l.level > 0.5 or fmod(Time.get_ticks_msec() / 1000.0, 0.4) < 0.2) else 0.0)
		_: b._glow(d.id, "power", 3.0 if l.powered else 0.0)
