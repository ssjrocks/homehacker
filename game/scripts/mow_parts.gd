class_name MowParts
## What a robot mower has that other vehicles don't: the deck with its blades, and a receiver that knows
## its place to a centimetre when a base station helps. The numbers behind them are in the simulator's
## drive.rs and devices/rtk.rs. What the blades do to a lawn is up to robot_mowers.gd.

const MM := 0.001
const P := Parts.P
const WIDE := 0.30  ## metres that the blades cut
const HOOP := 0.222  ## radius of the bumper around everything
const HOOP_UP := 0.030  ## and how far it is above the middle of the deck
const PLUG := Vector3(-46, 15, 0)  ## where the wires leave the deck, in millimetres
const WIRES := {"GND": "black", "5V": "red", "VBAT": "orange", "BLADE": "white", "STOP": "yellow"}


static func info() -> Dictionary:
	return {
		"deck": {
			"name": "Mowing deck, 30 cm", "size": Vector2(5, 1), "mass": 0.60,
			"about": "A disc with three small blades, a motor for it, and a bumper all around. HIGH at BLADE makes it turn. STOP is joined to GND as long as all is well, and lets go when the bumper hits something or the deck is lifted. Plugs into a flight pack, makes 5 V for your board, and gives the pack's voltage at VBAT.",
			"pins": [["GND", 0, 0], ["5V", 1, 0], ["VBAT", 2, 0], ["BLADE", 3, 0], ["STOP", 4, 0]],
		},
		"rtk": {
			"name": "RTK receiver", "size": Vector2(4, 1), "mass": 0.022, "cover": [3, 12, 3, 0],
			"about": "Satellite navigation to a centimetre, as long as a base station stands within 500 m. Alone it is a metre off, like the cheap one. Sends its position as text at 115200 baud, ten times a second. TX goes to a chip's RX pin.",
			"pins": [["VCC", 0, 0], ["GND", 1, 0], ["TX", 2, 0], ["RX", 3, 0]],
		},
	}


## The piece that the deck is on a frame. It has holes on top in four rows, away from the motor.
static func piece() -> Dictionary:
	var holes := []
	for i in range(5, 15):
		for k in range(-2, 3):
			for at in [Vector3(i, 0, k), Vector3(-i, 0, k), Vector3(k, 0, i), Vector3(k, 0, -i)]:
				holes.append({"at": (at * 10 + Vector3(0, 14, 0)) * MM, "out": Vector3.UP, "wide": Framing.M3, "deep": 3 * MM})
	var feel := []
	for i in 16:
		var a := TAU * i / 16
		feel.append(Vector3(cos(a) * HOOP, HOOP_UP, sin(a) * HOOP))
	for i in 8:
		var a := TAU * i / 8
		feel.append(Vector3(cos(a) * 0.156, -0.012, sin(a) * 0.156))
	return {"part": true, "size": Vector3(300, 28, 300) * MM, "holes": holes, "feel": feel}


## What a part is doing, for the panel on the right.
static func words(d: Dictionary, l: Dictionary) -> String:
	if d.kind == "deck":
		var out := "%d turns a minute   %.1f A   %.1f V" % [roundi(l.level * 1337.0), l.amps, l.volts]
		match l.get("trouble", ""):
			"no_battery": return DriveParts.WHY.no_battery
			"pushed": return out + "\nIts bumper is pushed, or it doesn't stand on the ground: STOP lets go."
			"blades_slow": return out + "\nToo slow to cut. The grass is too much for it: drive slower."
		return out
	if not l.powered:
		return "No power"
	match roundi(l.level):
		0: return "Looks for satellites. It needs a view of the sky."
		1: return "Knows its place to about a metre. No base station is in reach."
		5: return "Hears a base station. Give it ten seconds..."
	return "Knows its place to a centimetre"


# ---- how they look

static func body(n: Node3D) -> void:
	var paint := MeshKit.mat(Color(0.9, 0.33, 0.04), 0.4)
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	var black := MeshKit.mat(Color(0.05, 0.05, 0.06), 0.6)
	var steel := DriveParts.steel_()
	# A bell that is open below, with the disc inside.
	var bell := MeshKit.cyl(n, 157 * MM, 27 * MM, paint, Vector3(0, 0, 0), Vector3.ZERO, 149 * MM, 64)
	(bell.mesh as CylinderMesh).cap_bottom = false
	MeshKit.add(n, _ring(157 * MM, 2.2 * MM), black, Vector3(0, -13, 0) * MM)
	var disc := Node3D.new()
	disc.name = "disc"
	disc.position.y = -2 * MM
	n.add_child(disc)
	MeshKit.cyl(disc, 112 * MM, 2 * MM, MeshKit.mat(Color(0.2, 0.21, 0.23), 0.5), Vector3.ZERO, Vector3.ZERO, -1, 40)
	for k in 3:
		var a := TAU * k / 3
		MeshKit.box(disc, Vector3(46, 1, 17) * MM, steel, Vector3(cos(a) * 127, -2, -sin(a) * 127) * MM, Vector3(0, rad_to_deg(a), 0))
	MeshKit.cyl(n, 24 * MM, 4 * MM, black, Vector3(0, 16, 0) * MM)
	MeshKit.cyl(n, 18 * MM, 24 * MM, steel, Vector3(0, 28, 0) * MM, Vector3.ZERO, -1, 32)
	MeshKit.cyl(n, 18.3 * MM, 5 * MM, black, Vector3(0, 40, 0) * MM, Vector3.ZERO, -1, 32)
	MeshKit.box(n, Vector3(20, 10, 26) * MM, black, (PLUG + Vector3(4, 3, 0)) * MM)
	Parts._led_smd(n, "power", (PLUG + Vector3(4, 8.4, 8)) * MM, Color(0.2, 1.0, 0.3))
	# The bumper, on four springy arms that leave room for wheels at the sides.
	MeshKit.add(n, _ring(HOOP, 4 * MM), black, Vector3(0, HOOP_UP, 0))
	for k in 4:
		var way := Vector3(1, 0, 0).rotated(Vector3.UP, PI / 4 + k * PI / 2)
		MeshKit.add(n, MeshKit.tube(PackedVector3Array([way * 0.128 + Vector3(0, 0.014, 0), way * 0.165 + Vector3(0, 0.024, 0), way * HOOP + Vector3(0, HOOP_UP, 0)]), 2.5 * MM, 7), steel)
		var l := MeshKit.label(n, "BLADES" if k % 2 else "30 cm", way * 0.112 + Vector3(0, 0.0139, 0), 11.0, Color(0.06, 0.06, 0.06), Vector3(-90, -45 - k * 90, 0))
		l.shaded = true
	FrameLook._dots(n, piece().holes, 1.5)


static func _ring(r: float, thick: float) -> ArrayMesh:
	var points := PackedVector3Array()
	for i in 65:
		points.append(Vector3(cos(TAU * i / 64), 0, sin(TAU * i / 64)) * r)
	return MeshKit.tube(points, thick, 8)


## What sits on the board itself, around the first pin.
static func build(n: Node3D, kind: String) -> void:
	if kind == "deck":
		Parts._header(n, 5, 0)
		MeshKit.box(n, Vector3(5 * 2.54, 9, 2.6) * MM, MeshKit.mat(Color(0.1, 0.1, 0.11), 0.5), Vector3(2 * P, 5 * MM, 0))
		return
	var white := MeshKit.mat(Color(0.7, 0.71, 0.7), 0.5)  # not quite, or it can't be seen on a page of the manual
	Parts._header(n, 4, 0)
	var mid := Vector3(1.5 * P, 2.5 * MM, -16 * MM)
	Parts._pcb(n, Vector2(26, 34), Color(0.03, 0.12, 0.09), mid)
	MeshKit.box(n, Vector3(17, 2.4, 9) * MM, DriveParts.steel_(), mid + Vector3(0, 2.4, 9.5) * MM)
	MeshKit.label(n, "RTK", mid + Vector3(0, 3.8, 9.5) * MM, 3.0, Color(0.12, 0.12, 0.13))
	for x in [-1, 1]:
		MeshKit.cyl(n, 1.5 * MM, 9 * MM, DriveParts.steel_(), mid + Vector3(x * 9, 5.5, -6) * MM)
	MeshKit.cyl(n, 19 * MM, 4 * MM, MeshKit.mat(Color(0.12, 0.12, 0.13), 0.6), mid + Vector3(0, 12, -6) * MM, Vector3.ZERO, -1, 36)
	MeshKit.cyl(n, 18.5 * MM, 7 * MM, white, mid + Vector3(0, 17.5, -6) * MM, Vector3.ZERO, 14 * MM, 36)
	Parts._led_smd(n, "power", mid + Vector3(-10.5, 1.8, 13) * MM, Color(1.0, 0.15, 0.05))
	Parts._led_smd(n, "fix", mid + Vector3(10.5, 1.8, 13) * MM, Color(0.15, 0.5, 1.0))
	for p in Parts.INFO.rtk.pins:
		MeshKit.label(n, p[0], Vector3(p[1] * P, 3.75 * MM, -2.6 * MM), 1.1, Color.WHITE, Vector3(-90, 90, 0))


## From the deck to the board, and from the battery to the deck. `back` leads from the board's space into
## that of the model `m`, and `at` has where the bodies of the parts are.
static func wires(b: ProtoBoard, m: Node3D, d: Dictionary, on: Callable, hole: Callable, back: Transform3D, at: Dictionary) -> void:
	for i in 5:
		var pin: String = WIRES.keys()[i]
		DriveParts._wire(m, on.call(PLUG + Vector3(4, 7, (i - 2) * 3)), hole.call(pin), ProtoBoard.WIRE_COLORS[WIRES[pin]], 0.6)
	if at.has(d.get("bat", 0)):
		var pack: Transform3D = back * at[d.bat]
		for i in 2:
			DriveParts._wire(m, on.call(PLUG + Vector3(-5, 4, -4 + 8 * i)), pack * (Vector3(-10 + 4 * i, 3, -52) * MM), ProtoBoard.WIRE_COLORS[["red", "black"][i]], 1.2)


static func animate(b: ProtoBoard, m: Node3D, d: Dictionary, l: Dictionary) -> void:
	b._glow(d.id, "power", 3.0 if l.powered else 0.0)
	if d.kind == "deck":
		var disc := b._bit(d.id, "disc")
		if disc and l.level > 0.02:
			disc.rotation.y = fposmod(disc.rotation.y - minf(l.level * 140.0 * m.get_process_delta_time(), 1.9), TAU)
		b._buzz(d.id, m, l.level * 67.0 if l.level > 0.1 else 0.0, -26.0)  # three blades pass
	else:
		# Its blue lamp: dark while it searches, blinks while it is a metre off, and stays on when it is exact.
		var t := Time.get_ticks_msec() / 1000.0
		var lit: bool = l.powered and (l.level == 4.0 or l.level == 5.0 and fmod(t, 0.3) < 0.15 or l.level == 1.0 and fmod(t, 1.5) < 0.15)
		b._glow(d.id, "fix", 4.0 if lit else 0.0)
