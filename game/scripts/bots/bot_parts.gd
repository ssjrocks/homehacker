class_name BotParts
## What fighting robots are built of, on top of the pieces that all frames have: metal plates and brackets, wedges,
## a fork that lifts, and weapons that turn. Framing takes PIECES in, DriveParts the motors. The numbers behind
## the motors are in the simulator's drive.rs, and what a blade does to others in clash.rs.
##
## "tough" says how much more a screw holds in a piece than in the plywood and thin tube of the others. A joint is
## as good as the weaker of the two things it joins.
##
## "blade" makes a piece a weapon when it sits on a motor's shaft: "boxes" are what it is made of, as [middle, size],
## "r" is how far it reaches, "wide" half of how thick it is, "bite" the friction of its teeth, "inertia" how hard it
## is to turn, "drag" what the air takes from it. A hammer is "heavy" on one side, at "off", and has "stops".

const MM := 0.001
const SHELF := "Battle bots"
const STEEL := Color(0.62, 0.63, 0.66)
const FLOOR := -18.8  ## millimetres from the middle of a base plate down to the floor, with motors on top of it and wheels of 66 mm
const LEAN := 25.0  ## degrees that a wedge slopes
const FORK_LEAN := 15.0


static func pieces() -> Dictionary:
	return {
		"base_100": {
			"name": "Aluminium plate, 100 x 60 mm", "price": 5.0, "pack": 1, "mass": 0.049, "tough": 5.0, "size": Vector3(60, 3, 100) * MM,
			"holes": Framing._plate(5, 9), "model": _plate.bind(Vector3(60, 3, 100)),
			"about": "3 mm of aluminium. Weighs four times as much as plywood, and screws hold in it five times as well. The floor of a small fighting robot.",
		},
		"base_160": {
			"name": "Aluminium plate, 160 x 100 mm", "price": 9.0, "pack": 1, "mass": 0.130, "tough": 5.0, "size": Vector3(100, 3, 160) * MM,
			"holes": Framing._plate(9, 15), "model": _plate.bind(Vector3(100, 3, 160)),
			"about": "3 mm of aluminium, for the floor or the roof of a fighting robot. Screws hold in it five times as well as in plywood.",
		},
		"plate_steel": {
			"name": "Steel plate, 160 x 100 mm", "price": 14.0, "pack": 1, "mass": 0.377, "tough": 7.0, "size": Vector3(100, 3, 160) * MM,
			"holes": Framing._plate(9, 15), "model": _plate.bind(Vector3(100, 3, 160), Color(0.36, 0.37, 0.4)),
			"about": "3 mm of steel. As large as the one of aluminium and three times as heavy: for the class up to 2.7 kg.",
		},
		"lid_160": {
			"name": "Clear lid, 160 x 100 mm", "price": 4.0, "pack": 1, "mass": 0.037, "tough": 3.0, "size": Vector3(100, 2, 160) * MM,
			"holes": Framing._plate(9, 15), "model": _lid,
			"about": "2 mm of polycarbonate, which bends and doesn't break. Keeps hammers and discs away from wires and chips, and you can see that all is well below it.",
		},
		"wedge_80": {
			"name": "Wedge, 80 mm", "price": 5.0, "pack": 1, "mass": 0.044, "tough": 4.0, "size": Vector3(80, 1, 70) * MM, "grip": 0.7,
			"holes": sloped(LEAN, wedge_at("wedge_80"), _across([-20, 20], 1.5, 0.0, Vector3.DOWN, 1)), "model": _wedge.bind(80.0, 70.0, 1.0, LEAN, [-20, 20]),
			"about": "Sheet steel that slopes down to the floor. What drives against it goes up, and then it has no wheels to push with. Goes on top of the front edge of a plate.",
		},
		"wedge_120": {
			"name": "Wedge, 120 mm", "price": 8.0, "pack": 1, "mass": 0.128, "tough": 5.0, "size": Vector3(120, 1.5, 90) * MM, "grip": 0.7,
			"holes": sloped(LEAN, wedge_at("wedge_120"), _across([-40, -20, 20, 40], 1.5, 0.0, Vector3.DOWN, 1.5)), "model": _wedge.bind(120.0, 90.0, 1.5, LEAN, [-40, -20, 20, 40]),
			"about": "Sheet steel, 1.5 mm thick, that slopes down to the floor. Gets under others and throws blades off. Goes on top of the front edge of a plate.",
		},
		"hinge_steel": {
			"name": "Steel hinge, 60 mm", "price": 3.5, "pack": 1, "mass": 0.024, "tough": 4.0, "size": Vector3(60, 2, 40) * MM,
			"holes": _across([-20, -10, 10, 20], 1, -10, Vector3.UP, 0) + _across([-20, -10, 10, 20], -1, -10, Vector3.DOWN, 0),
			"moving": _across([-20, -10, 10, 20], 1, 10, Vector3.UP, 0) + _across([-20, -10, 10, 20], -1, 10, Vector3.DOWN, 0),
			"turns": {"pivot": Vector3.ZERO, "axis": Vector3.RIGHT}, "model": _hinge, "half": _hinge_half,
			"about": "Wide and strong, for a fork that lifts others. A strong servo moves its second half.",
		},
		"fork": {
			"name": "Lifting fork", "price": 6.0, "pack": 1, "mass": 0.062, "tough": 4.0, "size": Vector3(70, 2, 84) * MM, "grip": 0.7,
			"holes": sloped(FORK_LEAN, fork_at(), _across([-20, -10, 10, 20], 1, 0.0, Vector3.DOWN, 2)), "model": _fork,
			"about": "Two flat tines on the floor in front. Goes on the second half of a hinge: when something stands on it, the servo tips that over.",
		},
		"arm_weapon": {
			"name": "Arm for a weapon motor", "price": 7.0, "pack": 1, "mass": 0.056, "tough": 6.0, "size": Vector3(4, 40, 100) * MM,
			"holes": [[-8, -70], [-8, -50], [12, -70], [12, -50]].map(func(h): return Framing._hole(Vector3(h[0], -20, h[1] + 95), Vector3.DOWN, 2))
				+ [[5, -10], [5, 10], [-5, -10], [-5, 10]].map(func(h): return Framing._hole(Vector3(2, 10 + h[0], -35 + h[1]), Vector3.RIGHT, 4))
				+ [[5, -10], [5, 10], [-5, -10], [-5, 10]].map(func(h): return Framing._hole(Vector3(-2, 10 + h[0], -35 + h[1]), Vector3.LEFT, 4)),
			"model": _arm,
			"about": "Holds a weapon motor in front of a plate, on its side, so that what is on it turns like a wheel. Leaves room for the disc of 90 mm.",
		},
		"wheel_bot": {
			"name": "Wheel for robots, 66 mm", "price": 9.0, "pack": 2, "mass": 0.052, "tough": 3.0, "size": Vector3(26, 66, 66) * MM, "holes": Framing._bore(13),
			"wheel": {"r": 33.0 * MM, "w": 13.0 * MM, "tyre": {"grip": [0.9, 0.5, 0.55, 0.8, 0.2], "roll": [0.03, 0.08, 0.06, 0.03, 0.02], "bite": 9.0, "spring": 25.0}},
			"model": _wheel,
			"about": "Solid rubber on a hub of aluminium with a steel screw through the shaft. It takes three blows of the kind that knock a car's wheel off.",
		},
		"disc_90": {
			"name": "Disc with two teeth, 90 mm", "price": 12.0, "pack": 1, "mass": 0.110, "tough": 8.0, "size": Vector3(64, 8, 64) * MM, "holes": Framing._nut(),
			"blade": {"axis": Vector3.UP, "r": 0.046, "wide": 0.0025, "bite": 0.7, "inertia": 1.1e-4, "drag": 4e-9,
				"boxes": [[Vector3.ZERO, Vector3(56, 5, 56) * MM], [Vector3(40, 0, 0) * MM, Vector3(12, 5, 14) * MM], [Vector3(-40, 0, 0) * MM, Vector3(12, 5, 14) * MM]]},
			"model": _disc,
			"about": "Hard steel on the shaft of a weapon motor. At full speed its teeth pass at 150 km/h. Turning upwards in front it throws others into the air.",
		},
		"bar_160": {
			"name": "Steel bar, 160 mm", "price": 14.0, "pack": 1, "mass": 0.126, "tough": 8.0, "size": Vector3(110, 8, 20) * MM, "holes": Framing._nut(),
			"blade": {"axis": Vector3.UP, "r": 0.081, "wide": 0.0025, "bite": 0.6, "inertia": 2.7e-4, "drag": 6e-8,
				"boxes": [[Vector3(40, 0, 0) * MM, Vector3(80, 5, 20) * MM], [Vector3(-40, 0, 0) * MM, Vector3(80, 5, 20) * MM]]},
			"model": _bar,
			"about": "On an upright weapon motor it sweeps round the whole robot. At full speed it holds as much as a brick that falls from a roof, and gives it away in one blow.",
		},
		"hammer": {
			"name": "Hammer, 150 mm", "price": 9.0, "pack": 1, "mass": 0.125, "tough": 6.0, "size": Vector3(20, 44, 175) * MM, "middle": Vector3(0, 0, 72) * MM,
			"holes": [{"at": Vector3(-10, 0, 0) * MM, "out": Vector3.LEFT, "wide": Framing.AXLE, "deep": 0.0, "bore": true}],
			"blade": {"axis": Vector3.RIGHT, "r": 0.163, "wide": 0.01, "bite": 0.5, "inertia": 2.4e-3, "drag": 0.0, "heavy": 0.115, "off": Vector3(0, 0, 137) * MM, "stops": [0.0, 2.95],
				"boxes": [[Vector3(0, 0, 75) * MM, Vector3(10, 10, 140) * MM], [Vector3(0, 0, 150) * MM, Vector3(20, 44, 20) * MM]]},
			"model": _hammer,
			"about": "100 g of steel on an arm. On a gear motor it swings from the back over the top and down on what stands in front.",
		},
	}


## The parts of a circuit: see DriveParts.info().
static func info() -> Dictionary:
	return {
		"botmotor": {
			"name": "Metal gear motor, 12 V", "size": Vector2(1, 1), "mass": 0.060, "pins": [],
			"about": "Steel gears and half a newton metre: 600 turns a minute at 12 V. Its two wires go into a speed controller for robots.",
		},
		"esc_bot": {
			"name": "Speed controller for robots", "size": Vector2(3, 1), "mass": 0.009,
			"about": "Drives one gear motor both ways by the pulses at SIG: 1.5 ms is stop, 2 ms full ahead, 1 ms full back. Goes at once, without a stop first. Makes 5 V for your board.",
			"pins": [["GND", 0, 0], ["5V", 1, 0], ["SIG", 2, 0]],
		},
		"motor2826": {
			"name": "Weapon motor 2826", "size": Vector2(1, 1), "mass": 0.075, "pins": [],
			"about": "Brushless, 700 turns a minute for each volt, on a thick shaft that takes blows. Has three wires, which go into a speed controller for brushless motors.",
		},
		"servo_big": {
			"name": "Strong servo, 25 kg", "size": Vector2(3, 1), "mass": 0.060,
			"about": "Turns to an angle by pulse width, like the small one, with 2.4 newton metres: enough to throw a robot over. Takes 2 A when it has to push.",
			"pins": [["GND", 0, 0], ["VCC", 1, 0], ["SIG", 2, 0]],
		},
		"ireye": {
			"name": "Infrared eye FC-51", "size": Vector2(3, 1), "mass": 0.004,
			"about": "Shines with light you can't see, and looks for what comes back. OUT is LOW while something is within 25 cm in front of it. Pointed at the floor ahead of a robot, it notices where the floor ends. 3.3 or 5 V.",
			"pins": [["VCC", 0, 0], ["GND", 1, 0], ["OUT", 2, 0]],
		},
	}


## Those parts as pieces of a frame.
static func bodies() -> Dictionary:
	return {
		"botmotor": {
			"part": true, "tough": 5.0, "size": Vector3(44, 25, 25) * MM,
			"holes": [[-15, -10], [-15, 10], [15, -10], [15, 10]].map(func(h): return Framing._hole(Vector3(h[0], -12.5, h[1]), Vector3.DOWN, 3))
				+ [{"at": Vector3(31, 0, 0) * MM, "out": Vector3.RIGHT, "wide": Framing.AXLE, "deep": 0.0, "shaft": true}],
		},
		"motor2826": {
			"part": true, "tough": 6.0, "size": Vector3(30, 20, 30) * MM, "middle": Vector3(0, 10, 0) * MM,
			"holes": Framing._pair(Vector3(0, 0, -10), Vector3.DOWN, 3) + Framing._pair(Vector3(0, 0, 10), Vector3.DOWN, 3)
				+ [{"at": Vector3(0, 26, 0) * MM, "out": Vector3.UP, "wide": Framing.AXLE, "deep": 0.0, "shaft": true}],
		},
		"servo_big": {
			"part": true, "tough": 3.0, "size": Vector3(40, 38, 20) * MM, "middle": Vector3(0, 19, 0) * MM,
			"holes": [[-25, -5], [-25, 5], [25, -5], [25, 5]].map(func(h): return Framing._hole(Vector3(h[0], 0, h[1]), Vector3.DOWN, 3)),
		},
		"esc_bot": {"part": true, "strap": true, "size": Vector3(16, 7, 26) * MM, "holes": []},
		"ireye": {"part": true, "strap": true, "size": Vector3(14, 8, 32) * MM, "holes": []},
	}


# ---- an infrared eye

const SIGHT := 0.25  ## metres


## Tells the infrared eyes of a board what they see. They look along -z of their body.
static func look(b: ProtoBoard) -> void:
	var at := {}
	for d in b.parts:
		if d.kind != "ireye":
			continue
		if at.is_empty():
			at = DriveParts.places(b)
		var eye: Transform3D = b.global_transform * at[d.id]
		var from := eye * (Vector3(0, 1, -14) * MM)
		var q := PhysicsRayQueryParameters3D.create(from, from - eye.basis.z.normalized() * SIGHT, 1 | Marble.LAYER, [b.get_rid()])
		if b.get_parent() is Frame:
			q.exclude = [b.get_rid(), b.get_parent().get_rid()] + Conveyor.bodies(b.get_parent())
		b.sim.set_input(d.id, float(b.hand == "ireye" or not b.get_world_3d().direct_space_state.intersect_ray(q).is_empty()))


static func _eye(n: Node3D) -> void:
	MeshKit.box(n, Vector3(14, 1.4, 30) * MM, MeshKit.mat(Color(0.05, 0.12, 0.36), 0.45), Vector3(0, -2.5, 1) * MM)
	for s in [-1, 1]:  # one shines, one looks
		var m := MeshKit.mat(Color(0.75, 0.8, 0.95) if s < 0 else Color(0.05, 0.04, 0.06), 0.15)
		MeshKit.cyl(n, 2.4 * MM, 6 * MM, m, Vector3(s * 3.6, 1, -13) * MM, Vector3(90, 0, 0))
		MeshKit.ball(n, 2.4 * MM, m, Vector3(s * 3.6, 1, -16) * MM)
	MeshKit.box(n, Vector3(5, 4.6, 5) * MM, MeshKit.mat(Color(0.1, 0.25, 0.7), 0.5), Vector3(0, 0.4, 2) * MM)
	MeshKit.cyl(n, 1.5 * MM, 1 * MM, _steel(), Vector3(0, 3, 2) * MM)
	Parts._led_smd(n, "power", Vector3(-4, -1.6, 9) * MM, Color(0.2, 1.0, 0.3))
	Parts._led_smd(n, "sees", Vector3(4, -1.6, 9) * MM, Color(0.2, 1.0, 0.3))


# ---- where things go

static func _across(xs: Array, y: float, z: float, out: Vector3, deep: float) -> Array:
	return xs.map(func(x): return Framing._hole(Vector3(x, y, z), out, deep))


## Holes for something level, in a piece that leans forward by `deg` and has its middle at `at`, seen from the hole
## in the middle of the row.
static func sloped(deg: float, at: Vector3, holes: Array) -> Array:
	var to := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-deg)), at * MM).affine_inverse()
	return holes.map(func(h): return Framing.moved(h, to))


## The middle of a wedge, seen from the middle of a plate's edge row of holes, which is 10 mm behind the edge. Its
## tip lies on the floor, and it touches the edge of the plate from above.
static func wedge_at(which: String) -> Vector3:
	var long := 90.0 if which == "wedge_120" else 70.0
	var a := deg_to_rad(LEAN)
	var tip := Vector3(0, FLOOR + 0.6, -10.0 - (1.5 - FLOOR + 0.4) / tan(a))
	return tip + Vector3(0, sin(a), cos(a)) * long / 2


## The same for a fork, seen from the middle of the holes on the hinge's second half.
static func fork_at() -> Vector3:
	var a := deg_to_rad(FORK_LEAN)
	# The hinge lies under the plate, and its upper side is 1 above its middle. The fork passes over its front edge.
	var low := FLOOR + 2.5 + 0.8
	var tip := Vector3(0, low, -(4.75 - low) / tan(a))
	return tip + Vector3(0, sin(a), cos(a)) * 42.0


# ---- how they look

static func _steel() -> Material:
	return MeshKit.mat(STEEL, 0.32, 0.9)


static func _dark() -> Material:
	return MeshKit.mat(Color(0.11, 0.115, 0.13), 0.55)


static func _screws(n: Node3D, xs: Array, at: Vector3) -> void:
	for x in xs:
		MeshKit.cyl(n, 2.8 * MM, 1.6 * MM, MeshKit.mat(Color(0.2, 0.2, 0.22), 0.4, 0.7), (at + Vector3(x, 0, 0)) * MM)


static func _plate(size: Vector3, color := Color(0.72, 0.73, 0.76)) -> Node3D:
	var n := Node3D.new()
	MeshKit.slab(n, size * MM, 3 * MM, MeshKit.mat(color.darkened(0.15), 0.55, 0.7), Vector3(0, -size.y / 2, 0) * MM)
	FrameLook._dots(n, Framing._plate(int(size.x / 10) - 1, int(size.z / 10) - 1), 1.6)
	return n


static func _wheel() -> Node3D:
	var n := Node3D.new()
	var rubber := MeshKit.mat(Color(0.75, 0.2, 0.1), 0.9)
	var side := Vector3(0, 0, 90)
	MeshKit.cyl(n, 0.033, 0.022, rubber, Vector3.ZERO, side, -1, 40)
	MeshKit.cyl(n, 0.0315, 0.026, rubber, Vector3.ZERO, side, -1, 40)
	for s in [-1, 1]:
		MeshKit.cyl(n, 0.019, 0.001, _steel(), Vector3(s * 0.0132, 0, 0), side, -1, 32)
		for k in 5:
			var a := TAU * k / 5
			MeshKit.cyl(n, 0.0032, 0.0012, _dark(), Vector3(s * 0.0134, cos(a) * 0.0125, sin(a) * 0.0125), side, -1, 12)
			MeshKit.cyl(n, 0.0032, 0.0012, _dark(), Vector3(s * 0.0132, cos(a + 0.6) * 0.0262, sin(a + 0.6) * 0.0262), side, -1, 12)
		MeshKit.cyl(n, 0.006, 0.006, _steel(), Vector3(s * 0.0135, 0, 0), side)
	return n


static func _lid() -> Node3D:
	var n := Node3D.new()
	var clear := MeshKit.mat(Color(0.7, 0.85, 0.95, 0.22), 0.08)
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	MeshKit.slab(n, Vector3(100, 2, 160) * MM, 5 * MM, clear, Vector3(0, -1, 0) * MM)
	return n


static func _wedge(wide: float, long: float, thick: float, deg: float, xs: Array) -> Node3D:
	var n := Node3D.new()
	MeshKit.box(n, Vector3(wide, thick, long) * MM, _steel())
	# A strip bent over, that lies on the plate.
	var level := Node3D.new()
	level.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-deg)), wedge_at("wedge_%d" % wide) * MM).affine_inverse()
	n.add_child(level)
	MeshKit.box(level, Vector3(wide * 0.9, thick, 16) * MM, _steel(), Vector3(0, 1.5 + thick / 2, 1) * MM)
	_screws(level, xs, Vector3(0, 1.5 + thick + 0.8, 0))
	for x in [-1, 1]:  # a stripe of paint at each side
		MeshKit.box(n, Vector3(wide * 0.07, 0.2, long * 0.9) * MM, MeshKit.mat(Color(0.95, 0.75, 0.05), 0.6), Vector3(x * wide * 0.44, thick / 2 + 0.05, 0) * MM)
	return n


static func _hinge() -> Node3D:
	var n := Node3D.new()
	MeshKit.box(n, Vector3(60, 2, 19) * MM, _steel(), Vector3(0, 0, -10.5) * MM)
	for x in [-24, 0, 24]:
		MeshKit.cyl(n, 2.4 * MM, 11 * MM, _steel(), Vector3(x, 0, 0) * MM, Vector3(0, 0, 90))
	FrameLook._dots(n, _across([-20, -10, 10, 20], 1, -10, Vector3.UP, 0) + _across([-20, -10, 10, 20], -1, -10, Vector3.DOWN, 0), 1.6)
	return n


static func _hinge_half() -> Node3D:
	var n := Node3D.new()
	MeshKit.box(n, Vector3(60, 2, 19) * MM, _steel(), Vector3(0, 0, 10.5) * MM)
	for x in [-12, 12]:
		MeshKit.cyl(n, 2.4 * MM, 12 * MM, _steel(), Vector3(x, 0, 0) * MM, Vector3(0, 0, 90))
	return n


static func _fork() -> Node3D:
	var n := Node3D.new()
	MeshKit.box(n, Vector3(70, 2, 26) * MM, _steel(), Vector3(0, 0, 29) * MM)
	for x in [-1, 1]:
		MeshKit.box(n, Vector3(24, 2, 60) * MM, _steel(), Vector3(x * 23, 0, -12) * MM)
		MeshKit.box(n, Vector3(24, 0.2, 8) * MM, MeshKit.mat(Color(0.85, 0.12, 0.08), 0.55), Vector3(x * 23, 1.05, -36) * MM)
	var level := Node3D.new()
	level.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(-FORK_LEAN)), fork_at() * MM).affine_inverse()
	n.add_child(level)
	MeshKit.box(level, Vector3(56, 1.5, 14) * MM, _steel(), Vector3(0, 1.75, 0) * MM)
	_screws(level, [-20, -10, 10, 20], Vector3(0, 3.2, 0))
	return n


static func _arm() -> Node3D:
	var n := Node3D.new()
	var alu := MeshKit.mat(Color(0.3, 0.32, 0.36), 0.4, 0.8)
	MeshKit.box(n, Vector3(4, 40, 56) * MM, alu, Vector3(0, 0, 22) * MM)
	MeshKit.box(n, Vector3(4, 30, 62) * MM, alu, Vector3(0, 5, -19) * MM)
	MeshKit.box(n, Vector3(34, 2, 32) * MM, alu, Vector3(2, -19, 35) * MM)
	for z in [-70, -50]:
		_screws(n, [-8, 12], Vector3(0, -17.4, z + 95))
	return n


## What a fast blade looks like: the thing itself, and the disc it becomes, see FrameLook.blur.
static func _spins(n: Node3D, r: float) -> Node3D:
	var own := Node3D.new()
	own.name = "blades"
	n.add_child(own)
	var disc := MeshKit.cyl(n, r, 5 * MM, _haze(), Vector3.ZERO, Vector3.ZERO, -1, 48)
	disc.name = "disc"
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.visible = false
	MeshKit.cyl(n, 5.5 * MM, 8 * MM, _dark())
	return own


static func _haze() -> Material:
	var m := MeshKit.mat(Color(0.75, 0.77, 0.8, 0.3), 0.3, 0.6)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


static func _disc() -> Node3D:
	var n := Node3D.new()
	var own := _spins(n, 0.046)
	MeshKit.cyl(own, 0.036, 5 * MM, _steel(), Vector3.ZERO, Vector3.ZERO, -1, 40)
	for s in [-1, 1]:
		MeshKit.box(own, Vector3(14, 5, 14) * MM, MeshKit.mat(Color(0.85, 0.3, 0.08), 0.45, 0.3), Vector3(s * 39, 0, 0) * MM)
		for z in [-1, 1]:
			MeshKit.cyl(own, 7 * MM, 5.3 * MM, _dark(), Vector3(s * 14, 0, z * 17) * MM)
	return n


static func _bar() -> Node3D:
	var n := Node3D.new()
	var own := _spins(n, 0.081)
	MeshKit.box(own, Vector3(136, 5, 20) * MM, _steel())
	for s in [-1, 1]:
		MeshKit.box(own, Vector3(12, 5.2, 20) * MM, MeshKit.mat(Color(0.85, 0.3, 0.08), 0.45, 0.3), Vector3(s * 74, 0, 0) * MM)
	return n


static func _hammer() -> Node3D:
	var n := Node3D.new()
	MeshKit.cyl(n, 9 * MM, 18 * MM, _dark(), Vector3.ZERO, Vector3(0, 0, 90))
	MeshKit.box(n, Vector3(10, 10, 140) * MM, MeshKit.mat(Color(0.74, 0.75, 0.77), 0.35, 0.85), Vector3(0, 0, 75) * MM)
	MeshKit.box(n, Vector3(20, 32, 20) * MM, MeshKit.mat(Color(0.75, 0.12, 0.08), 0.5), Vector3(0, 0, 150) * MM)
	for s in [-1, 1]:
		MeshKit.cyl(n, 8 * MM, 6 * MM, _steel(), Vector3(0, s * 19, 150) * MM)
	return n


## The bodies of the parts, around the same point as in `bodies`.
static func body(n: Node3D, kind: String) -> void:
	var steel := _steel()
	var black := MeshKit.mat(Color(0.05, 0.05, 0.06), 0.5)
	match kind:
		"botmotor":
			MeshKit.cyl(n, 12.4 * MM, 18 * MM, steel, Vector3(13, 0, 0) * MM, Vector3(0, 0, 90))
			MeshKit.cyl(n, 11.6 * MM, 26 * MM, black, Vector3(-9, 0, 0) * MM, Vector3(0, 0, 90))
			MeshKit.cyl(n, 2.5 * MM, 16 * MM, steel, Vector3(29, 0, 0) * MM, Vector3(0, 0, 90))
			MeshKit.box(n, Vector3(38, 5, 24) * MM, _dark(), Vector3(0, -10, 0) * MM)
			for z in [-5, 5]:
				MeshKit.box(n, Vector3(4, 1, 3) * MM, MeshKit.mat(Color(0.85, 0.6, 0.25), 0.3, 0.9), Vector3(-23, 3, z) * MM)
		"motor2826":
			MeshKit.cyl(n, 14 * MM, 3 * MM, steel, Vector3(0, 1.5, 0) * MM)
			MeshKit.cyl(n, 12.5 * MM, 4 * MM, MeshKit.mat(Color(0.65, 0.33, 0.12), 0.35, 0.8), Vector3(0, 4.5, 0) * MM)
			MeshKit.cyl(n, 15 * MM, 13 * MM, MeshKit.mat(Color(0.55, 0.06, 0.06), 0.3, 0.6), Vector3(0, 13, 0) * MM, Vector3.ZERO, -1, 36)
			MeshKit.cyl(n, 2.5 * MM, 10 * MM, steel, Vector3(0, 24, 0) * MM)
			for k in 8:
				var a := TAU * k / 8
				MeshKit.cyl(n, 2 * MM, 0.4 * MM, black, Vector3(cos(a) * 9, 19.6, sin(a) * 9) * MM)
		"esc_bot":
			MeshKit.slab(n, Vector3(16, 7, 26) * MM, 1.5 * MM, MeshKit.mat(Color(0.1, 0.42, 0.3), 0.35), Vector3(0, -3.5, 0) * MM)
			MeshKit.label(n, "BOT 10A", Vector3(0, 3.6, 0) * MM, 3.6, Color.WHITE, Vector3(-90, 90, 0))
		"servo_big":
			MeshKit.box(n, Vector3(40, 26, 20) * MM, black, Vector3(0, 13, 0) * MM)
			MeshKit.box(n, Vector3(40, 9, 20) * MM, MeshKit.mat(Color(0.5, 0.08, 0.08), 0.35, 0.6), Vector3(0, 30, 0) * MM)
			MeshKit.box(n, Vector3(56, 3, 18) * MM, MeshKit.mat(Color(0.5, 0.08, 0.08), 0.35, 0.6), Vector3(0, 1.5, 0) * MM)
			MeshKit.cyl(n, 3 * MM, 4 * MM, steel, Vector3(10, 36.5, 0) * MM)
			MeshKit.label(n, "25 kg", Vector3(0, 14, 10.1) * MM, 7.0, Color(0.95, 0.95, 0.95), Vector3.ZERO)
		_:
			return
