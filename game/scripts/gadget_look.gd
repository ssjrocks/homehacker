class_name GadgetLook
## The models of old appliances, outside and in. Everything stands on y = 0, with its middle at the
## origin; sizes in the tables of Gadgets are mm.

const MM := 0.001
const STEEL := Color(0.72, 0.73, 0.75)
const WALL := 2.5  ## mm


## The width of the case without its wheels.
static func wide_of(model: String) -> float:
	return {"buggy": 78.0, "crawler": 100.0}.get(model, Gadgets.MODELS[model].size.x)


static func size(model: String) -> Vector3:
	return Gadgets.MODELS[model].size * MM


## How high the parts of a board sit above the ground, in mm. A large case has its boards on stilts.
static func floor_of(model: String) -> float:
	return 10.0 if Gadgets.MODELS[model].size.y > 80.0 else 5.0


# ---- closed, as it is used

static func outer(n: Node3D, model: String) -> void:
	var s: Vector3 = Gadgets.MODELS[model].size
	var shell := MeshKit.mat(Gadgets.MODELS[model].shell, 0.45)
	var dark := MeshKit.mat(Color(0.05, 0.05, 0.06), 0.5)
	var chrome := MeshKit.mat(Color(0.82, 0.83, 0.85), 0.2, 0.9)
	match model:
		"radio":
			MeshKit.slab(n, s * MM, 0.008, shell)
			var top := s.y * MM
			var grille := MeshKit.mat(Color(0.86, 0.80, 0.66), 0.7)
			MeshKit.slab(n, Vector3(84, 2, 86) * MM, 0.005, grille, Vector3(-41 * MM, top - 0.001, 0))
			for i in 11:
				MeshKit.box(n, Vector3(76, 0.6, 2.2) * MM, dark, Vector3(-41 * MM, top + 0.001, (i - 5) * 7.0 * MM))
			MeshKit.box(n, Vector3(72, 1.4, 26) * MM, MeshKit.mat(Color(0.95, 0.92, 0.80), 0.4), Vector3(46 * MM, top, -26 * MM))
			for i in 9:
				MeshKit.box(n, Vector3(0.7, 0.4, 7.0 if i % 2 else 11.0) * MM, dark, Vector3((16 + i * 7.4) * MM, top + 0.0009, -28 * MM))
			MeshKit.box(n, Vector3(1.0, 0.6, 24) * MM, MeshKit.mat(Color(0.9, 0.15, 0.05), 0.4), Vector3(52 * MM, top + 0.001, -26 * MM))
			MeshKit.label(n, "MURMEL", Vector3(46 * MM, top + 0.001, 0), 9.0, Color(0.95, 0.90, 0.78))
			for x in [30, 62]:
				MeshKit.cyl(n, 0.0115, 0.010, chrome, Vector3(x * MM, top + 0.004, 28 * MM))
				MeshKit.box(n, Vector3(1.2, 0.6, 8) * MM, dark, Vector3(x * MM, top + 0.0094, 24 * MM))
			MeshKit.cyl(n, 0.0022, s.x * 0.92 * MM, chrome, Vector3(0, top - 0.004, -s.z / 2 * MM - 0.001), Vector3(0, 0, 90))
		"phone":
			MeshKit.slab(n, s * MM, 0.012, shell)
			var top := s.y * MM
			MeshKit.slab(n, Vector3(46, 1, 46) * MM, 0.003, MeshKit.mat(Color(0.03, 0.04, 0.05), 0.08), Vector3(0, top - 0.0004, -33 * MM))
			MeshKit.label(n, "Pebblo", Vector3(0, top + 0.0008, -4 * MM), 5.0, Color(0.8, 0.85, 0.95))
			var keys := MeshKit.mat(Color(0.78, 0.82, 0.88), 0.4)
			for i in 12:
				var at := Vector3((i % 3 - 1) * 16 * MM, top - 0.0006, (14 + i / 3 * 12) * MM)
				MeshKit.slab(n, Vector3(13, 1.8, 8) * MM, 0.003, keys, at)
				MeshKit.label(n, "123456789*0#"[i], at + Vector3(0, 0.0019, 0), 5.0, Color(0.1, 0.12, 0.2))
		"buggy":
			_wheels(n, s, 0.0, dark, chrome)
			var body := MeshKit.mat(Gadgets.MODELS[model].shell, 0.3)
			var end := s.z / 2
			MeshKit.slab(n, Vector3(76, 16, s.z - 8) * MM, 0.012, body, Vector3(0, 14 * MM, 0))
			MeshKit.slab(n, Vector3(66, 20, 74) * MM, 0.010, MeshKit.mat(Color(0.12, 0.14, 0.17), 0.15), Vector3(0, 30 * MM, 8 * MM))
			MeshKit.slab(n, Vector3(60, 3, 60) * MM, 0.008, body, Vector3(0, 50 * MM, 8 * MM))
			MeshKit.label(n, "7", Vector3(0, 53.4 * MM, 8 * MM), 34.0, Color(1, 1, 1))
			MeshKit.label(n, "DUNE HOPPER", Vector3(0, 30.4 * MM, -72 * MM), 9.0, Color(0.1, 0.05, 0.0))
			for x in [-26, 26]:
				MeshKit.cyl(n, 0.008, 0.004, MeshKit.mat(Color(1, 1, 0.9), 0.1), Vector3(x, 24, -end + 4) * MM, Vector3(90, 0, 0))
			MeshKit.box(n, Vector3(80, 3, 14) * MM, dark, Vector3(0, 46, end - 10) * MM, Vector3(-8, 0, 0))
			for x in [-24, 24]:
				MeshKit.box(n, Vector3(3, 18, 6) * MM, dark, Vector3(x, 37, end - 10) * MM)
		"crawler":
			_wheels(n, s, 0.0, dark, chrome)
			var body := MeshKit.mat(Gadgets.MODELS[model].shell, 0.35)
			var trim := MeshKit.mat(Color(0.95, 0.80, 0.15), 0.4)
			MeshKit.slab(n, Vector3(98, 24, s.z - 6) * MM, 0.010, body, Vector3(0, 20, 0) * MM)
			MeshKit.slab(n, Vector3(80, 18, 84) * MM, 0.008, MeshKit.mat(Color(0.12, 0.14, 0.17), 0.15), Vector3(0, 44, 26) * MM)
			MeshKit.slab(n, Vector3(76, 3, 76) * MM, 0.006, body, Vector3(0, 61, 26) * MM)
			for x in [-1, 1]:  # bars over the cab, and the eyes of a weasel
				MeshKit.add(n, MeshKit.tube(PackedVector3Array([Vector3(x * 42, 42, 72) * MM, Vector3(x * 42, 67, 60) * MM, Vector3(x * 42, 67, -8) * MM, Vector3(x * 42, 42, -26) * MM]), 0.0022, 8), trim)
				MeshKit.ball(n, 0.009, MeshKit.mat(Color(1, 1, 0.9), 0.1), Vector3(x * 24, 42, -s.z / 2 + 14) * MM)
				MeshKit.ball(n, 0.004, dark, Vector3(x * 24, 44, -s.z / 2 + 6) * MM)
			MeshKit.label(n, "MUD WEASEL", Vector3(0, 44.6, -46) * MM, 11.0, Color(0.95, 0.80, 0.15))
		"laptop":
			MeshKit.slab(n, Vector3(s.x, 15, s.z) * MM, 0.009, shell)
			MeshKit.slab(n, Vector3(s.x, 9.5, s.z - 6) * MM, 0.009, MeshKit.mat(Gadgets.MODELS[model].shell.lightened(0.1), 0.35, 0.3), Vector3(0, 17, 2) * MM)
			MeshKit.box(n, Vector3(s.x - 30, 3, s.z - 12) * MM, dark, Vector3(0, 16, 0) * MM)
			for x in [-100, 100]:
				MeshKit.cyl(n, 0.006, 0.05, dark, Vector3(x, 17, -s.z / 2 + 4) * MM, Vector3(0, 0, 90))
			MeshKit.label(n, "NORVIK", Vector3(0, 26.8 * MM, 0), 17.0, Color(0.7, 0.75, 0.8))
			for x in [-1, 1]:  # what sits in its sides
				MeshKit.box(n, Vector3(1, 5, 13) * MM, dark, Vector3(x * s.x / 2, 8, -40) * MM)
		_:
			tray(n, model)
			lid(n, model)


static func _wheels(n: Node3D, s: Vector3, up: float, dark: Material, chrome: Material) -> void:
	for x in [-1, 1]:
		for z in [-1, 1]:
			var at := Vector3(x * (s.x / 2 - 11), 28 + up, z * (s.z / 2 - 36)) * MM
			MeshKit.cyl(n, 0.028, 0.022, dark, at, Vector3(0, 0, 90))
			MeshKit.cyl(n, 0.016, 0.0226, chrome, at, Vector3(0, 0, 90))


# ---- open

## The case without its lid, and the circuit board in it.
static func tray(n: Node3D, model: String) -> void:
	var spec: Dictionary = Gadgets.MODELS[model]
	var s: Vector3 = spec.size
	var wide := wide_of(model)
	var shell := MeshKit.mat(spec.shell, 0.5)
	var inside := MeshKit.mat(spec.shell.darkened(0.45), 0.7)
	var tall := s.y - WALL
	MeshKit.box(n, Vector3(wide, WALL, s.z) * MM, inside, Vector3(0, WALL / 2, 0) * MM)
	for x in [-1, 1]:
		MeshKit.box(n, Vector3(WALL, tall, s.z) * MM, shell, Vector3(x * (wide - WALL) / 2, tall / 2, 0) * MM)
	for z in [-1, 1]:
		MeshKit.box(n, Vector3(wide, tall, WALL) * MM, shell, Vector3(0, tall / 2, z * (s.z - WALL) / 2) * MM)
	for p in spec.screws:  # the posts its screws go into
		MeshKit.cyl(n, post(model) * MM, (tall - 0.5) * MM, inside, Vector3(p.x, tall / 2, p.y) * MM, Vector3.ZERO, -1.0, 12)
	var dark := MeshKit.mat(Color(0.05, 0.05, 0.06), 0.5)
	match model:
		"buggy", "crawler":
			_wheels(n, s, 0.0 if model == "buggy" else 14.0, dark, MeshKit.mat(Color(0.82, 0.83, 0.85), 0.2, 0.9))
		"pc":
			var face := s.z / 2 * MM
			MeshKit.box(n, Vector3(s.x, s.y, 6) * MM, MeshKit.mat(spec.shell.lightened(0.12), 0.5), Vector3(0, s.y / 2, s.z / 2 + 3) * MM)
			MeshKit.box(n, Vector3(150, 40, 1) * MM, dark, Vector3(-85 * MM, 76 * MM, face + 0.0062))
			MeshKit.box(n, Vector3(142, 2, 1.4) * MM, MeshKit.mat(STEEL, 0.3, 0.9), Vector3(-85 * MM, 70 * MM, face + 0.0064))
			MeshKit.cyl(n, 0.011, 0.004, MeshKit.mat(Color(0.75, 0.77, 0.8), 0.3, 0.6), Vector3(130 * MM, 74 * MM, face + 0.007), Vector3(90, 0, 0))
			MeshKit.label(n, "GRUBB", Vector3(125 * MM, 30 * MM, face + 0.0065), 15.0, Color(0.85, 0.86, 0.88), Vector3.ZERO)
			for i in 9:
				MeshKit.box(n, Vector3(110, 2.4, 1) * MM, dark, Vector3(-85 * MM, (14 + i * 4.6) * MM, face + 0.0062))
		"printer":
			MeshKit.box(n, Vector3(300, 34, 2) * MM, dark, Vector3(-20, 44, s.z / 2 + 0.6) * MM)
			MeshKit.box(n, Vector3(290, 3, 70) * MM, MeshKit.mat(spec.shell.darkened(0.15), 0.5), Vector3(-20, 28, s.z / 2 + 34) * MM)
			MeshKit.box(n, Vector3(210, 0.6, 60) * MM, MeshKit.mat(Color(0.96, 0.96, 0.95), 0.9), Vector3(-20, 30.4, s.z / 2 + 32) * MM)
			MeshKit.label(n, "PLONK", Vector3(-150 * MM, 96 * MM, s.z / 2 * MM + 0.001), 20.0, Color(0.15, 0.25, 0.5), Vector3.ZERO)
	var up := floor_of(model)
	for r in spec.board:
		MeshKit.box(n, Vector3(r.size.x, 1.6, r.size.y) * MM, MeshKit.mat(spec.green, 0.45), Vector3(r.get_center().x, up - 0.8, r.get_center().y) * MM)
		for x in [-1, 1]:
			for z in [-1, 1]:
				MeshKit.cyl(n, 1.8 * MM, 0.3 * MM, MeshKit.mat(Color(0.85, 0.72, 0.35), 0.3, 0.8), Vector3(r.get_center().x + x * (r.size.x / 2 - 3), up + 0.05, r.get_center().y + z * (r.size.y / 2 - 3)) * MM)
	_tracks(n, model, up)


## Copper on the board, as far as one sees it: from part to part along each net, at right angles.
static func _tracks(n: Node3D, model: String, up: float) -> void:
	var spec: Dictionary = Gadgets.MODELS[model]
	var ends := {}
	for ref in spec.bits:
		var b: Dictionary = spec.bits[ref]
		var on_board: bool = spec.board.any(func(r): return r.has_point(b.at))
		for p in b.nets:
			if not ends.has(b.nets[p]):
				ends[b.nets[p]] = []
			ends[b.nets[p]].append(b.at if on_board else socket(model, ref))
	var copper := MeshKit.mat(spec.green.lightened(0.16), 0.4)
	for net in ends:
		if net == "GND":
			continue  # that is the whole back of the board
		var all: Array = ends[net]
		var shift := (absi(hash(net)) % 7 - 3) * 1.1
		for i in range(1, all.size()):
			var a: Vector2 = all[i - 1] + Vector2(shift, shift)
			var b: Vector2 = all[i] + Vector2(shift, shift)
			MeshKit.box(n, Vector3(absf(a.x - b.x) + 0.9, 0.12, 0.9) * MM, copper, Vector3((a.x + b.x) / 2, up + 0.03, a.y) * MM)
			MeshKit.box(n, Vector3(0.9, 0.12, absf(a.y - b.y) + 0.9) * MM, copper, Vector3(b.x, up + 0.03, (a.y + b.y) / 2) * MM)


## The radius of a screw's post in the case.
static func post(model: String) -> float:
	return clampf(Gadgets.MODELS[model].size.x * 0.018, 3.2, 6.0)


## The lid with what is printed on it, where it belongs on the case.
static func lid(n: Node3D, model: String) -> void:
	var spec: Dictionary = Gadgets.MODELS[model]
	var s: Vector3 = spec.size
	var wide := wide_of(model)
	var y := (s.y - WALL) * MM
	var shell := MeshKit.mat(spec.shell.darkened(0.08), 0.5)
	MeshKit.slab(n, Vector3(wide, WALL, s.z) * MM, 0.004, shell, Vector3(0, y, 0))
	var top := s.y * MM
	var paper := MeshKit.mat(Color(0.90, 0.90, 0.86), 0.8)
	var dark := MeshKit.mat(Color(0.05, 0.05, 0.06), 0.6)
	match model:
		"printer":
			MeshKit.slab(n, Vector3(260, 6, 180) * MM, 0.01, MeshKit.mat(spec.shell.lightened(0.15), 0.4), Vector3(-60 * MM, top, -20 * MM))
			MeshKit.box(n, Vector3(76, 1, 24) * MM, MeshKit.mat(Color(0.03, 0.08, 0.05), 0.1), Vector3(140, s.y + 0.5, 60) * MM)
			for i in 4:
				MeshKit.cyl(n, 0.007, 0.004, MeshKit.mat([Color(0.2, 0.7, 0.3), Color(0.4, 0.42, 0.45), Color(0.4, 0.42, 0.45), Color(0.8, 0.2, 0.15)][i], 0.5), Vector3(113 + i * 18, s.y + 1.5, 95) * MM)
			MeshKit.label(n, "Plonk Jet 200", Vector3(140 * MM, top + 0.0011, 30 * MM), 11.0, Color(0.2, 0.25, 0.4))
			return
		"pc":
			for i in 14:
				MeshKit.box(n, Vector3(60, 0.4, 3) * MM, dark, Vector3(-90, s.y + 0.1, -130 + i * 8) * MM)
			MeshKit.box(n, Vector3(70, 0.3, 40) * MM, paper, Vector3(100, s.y + 0.1, 110) * MM)
			MeshKit.label(n, "Grubb OfficeBox\nProperty of accounting", Vector3(100 * MM, top + 0.0004, 110 * MM), 7.0, Color(0.1, 0.1, 0.12))
			return
		"laptop":
			for i in 12:
				MeshKit.box(n, Vector3(50, 0.4, 2.2) * MM, dark, Vector3(122, s.y + 0.1, -86 + i * 5) * MM)
			for x in [-1, 1]:
				for z in [-1, 1]:
					MeshKit.cyl(n, 0.007, 0.002, dark, Vector3(x * (s.x / 2 - 28), s.y + 0.8, z * (s.z / 2 - 14)) * MM)
		"radio":
			MeshKit.slab(n, Vector3(60, 0.8, 32) * MM, 0.003, MeshKit.mat(spec.shell.darkened(0.25), 0.6), Vector3(-44 * MM, top, 22 * MM))
			MeshKit.label(n, "9V", Vector3(-44 * MM, top + 0.001, 22 * MM), 9.0, Color(0.9, 0.85, 0.7))
	var at := Vector3(0.0 if model != "radio" else 30.0, s.y + 0.1, 0) if not model in ["buggy", "crawler"] else Vector3(0, s.y + 0.1, 30)
	var w := minf(wide * 0.5, 90.0)
	MeshKit.box(n, Vector3(w, 0.3, w * 0.5) * MM, paper, at * MM)
	MeshKit.label(n, "%s\nNo parts inside for you.\nDo not open." % spec.name, at * MM + Vector3(0, 0.0004, 0), w * 0.085, Color(0.1, 0.1, 0.12))


## A screw with its head up, standing on y = 0.
static func screw(n: Node3D, r: float) -> void:
	MeshKit.cyl(n, r * MM, r * 0.7 * MM, MeshKit.mat(STEEL, 0.3, 0.9), Vector3(0, r * 0.35, 0) * MM, Vector3.ZERO, r * 0.8 * MM, 16)
	for a in [0, 90]:
		MeshKit.box(n, Vector3(r * 1.25, 0.12, r * 0.28) * MM, MeshKit.mat(Color(0.08, 0.08, 0.09), 0.6), Vector3(0, r * 0.7, 0) * MM, Vector3(0, a, 0))


# ---- what is in them

## The model of a bit, standing on y = 0 with its middle at the origin.
static func bit(n: Node3D, item: Dictionary, look := "", lay := false) -> void:
	var m := Node3D.new()
	n.add_child(m)
	var kind: String = item.kind
	match look if look else kind:
		"motor":
			PartModels.motor_body(m, Vector3.ZERO)
			m.get_node("motor/prop").free()
			MeshKit.cyl(m, 5 * MM, 5 * MM, MeshKit.mat(Color(0.9, 0.9, 0.88), 0.5), Vector3(0, 31, 0) * MM, Vector3.ZERO, -1.0, 10)
			m.rotation_degrees = Vector3(0, 0, 90)  # lying down, with a gear on its shaft
		"gearmotor":
			DriveParts.body(m, "gearmotor")
		"toy_remote":
			ToyRemote.look(m)
		"nema17":
			PartModels.nema_body(m, Vector3.ZERO)
		"stepper":
			PartModels.stepper_body(m, Vector3.ZERO)
		"lipo", "batt9v":
			ProtoBoard.battery_body(m, kind, Vector3.ZERO)
			if kind == "lipo":
				cell_text(m, item)
				m.scale = Vector3(1, 1, 1) * pow(item.get("value", 500.0) / 500.0, 0.36)
		"tuner", "brain", "supply", "disk", "memory", "cpu", "gpu", "screen", "fan", "blower", "speaker", "ribbon":
			piece(m, look if look else kind, item.get("value", 0.0))
		_:
			var d := item.duplicate()
			d.merge({"c": 0, "y": 0, "rot": 0, "color": "red"})
			if Parts.INFO[kind].has("leads"):
				d.merge({"c2": 4 if kind in ["resistor", "diode"] else 2, "y2": 0})
			m.add_child(Parts.build(d))
			if lay:
				m.rotation_degrees.x = -90
	var b := Photo.bounds(m, m.transform)
	if look == "ribbon":
		return
	var low := b.position.y if lay or look or kind in ["lipo", "batt9v", "nema17", "stepper", "gearmotor"] or Gadgets.PIECES.has(kind) else 0.0
	m.position -= Vector3(b.get_center().x, low, b.get_center().z)


## Prints on a lithium cell how much it holds: used ones come in more sizes than the shop has.
static func cell_text(m: Node3D, item: Dictionary) -> void:
	for c in m.get_children():
		if c is Label3D and item.kind == "lipo":
			c.text = "3.7V %dmAh" % item.value


## The pieces that aren't parts for a circuit.
static func piece(m: Node3D, what: String, value := 0.0) -> void:
	var tin := MeshKit.mat(STEEL, 0.35, 0.9)
	var dark := MeshKit.mat(Color(0.06, 0.06, 0.07), 0.5)
	var green := MeshKit.mat(Color(0.05, 0.3, 0.14), 0.5)
	var gold := MeshKit.mat(Color(0.85, 0.72, 0.35), 0.3, 0.8)
	match what:
		"tuner":
			MeshKit.box(m, Vector3(26, 13, 34) * MM, tin, Vector3(0, 6.5, 0) * MM)
			for i in 4:
				MeshKit.cyl(m, 2.2 * MM, 0.6 * MM, MeshKit.mat([Color(0.8, 0.2, 0.1), Color(0.9, 0.8, 0.2), Color(0.95, 0.95, 0.9), Color(0.1, 0.1, 0.1)][i], 0.5), Vector3((i % 2) * 11 - 5.5, 13.2, (i / 2) * 14 - 7) * MM)
		"brain":
			MeshKit.box(m, Vector3(22, 2.4, 22) * MM, dark, Vector3(0, 1.4, 0) * MM)
			MeshKit.box(m, Vector3(25, 0.4, 19) * MM, tin, Vector3(0, 0.4, 0) * MM)
			MeshKit.box(m, Vector3(19, 0.4, 25) * MM, tin, Vector3(0, 0.4, 0) * MM)
			MeshKit.label(m, "NK-7702\nC4 1138", Vector3(0, 2.7, 0) * MM, 3.2, Color(0.75, 0.76, 0.78))
		"supply":
			MeshKit.box(m, Vector3(110, 60, 100) * MM, tin, Vector3(0, 30, 0) * MM)
			MeshKit.box(m, Vector3(70, 0.4, 50) * MM, MeshKit.mat(Color(0.98, 0.85, 0.1), 0.6), Vector3(0, 60.1, 8) * MM)
			MeshKit.label(m, "12 V  %.0f A\nDANGER INSIDE\nDO NOT OPEN" % maxf(value, 3.0), Vector3(0, 60.5, 8) * MM, 8.0, Color(0.05, 0.05, 0.05))
			for i in 6:
				MeshKit.box(m, Vector3(60, 0.4, 2) * MM, dark, Vector3(0, 60.1, -42 + i * 4) * MM)
		"disk":
			MeshKit.box(m, Vector3(70, 9.5, 100) * MM, tin, Vector3(0, 4.75, 0) * MM)
			MeshKit.box(m, Vector3(54, 0.3, 40) * MM, MeshKit.mat(Color(0.94, 0.94, 0.92), 0.8), Vector3(0, 9.6, 20) * MM)
			MeshKit.label(m, "KNISTER\n500 GB", Vector3(0, 9.9, 20) * MM, 8.0, Color(0.1, 0.15, 0.3))
			MeshKit.cyl(m, 16 * MM, 0.4 * MM, MeshKit.mat(Color(0.62, 0.63, 0.65), 0.25, 0.95), Vector3(0, 9.6, -22) * MM)
		"memory":
			MeshKit.box(m, Vector3(67, 1.4, 30) * MM, green, Vector3(0, 3.0, 0) * MM)
			for i in 4:
				MeshKit.box(m, Vector3(11, 1.2, 9) * MM, dark, Vector3(-24 + i * 16, 4.2, -3) * MM)
			MeshKit.box(m, Vector3(64, 1.5, 3) * MM, gold, Vector3(0, 3.0, 13.5) * MM)
			MeshKit.box(m, Vector3(72, 5, 5) * MM, dark, Vector3(0, 2.5, 16) * MM)
		"cpu":
			MeshKit.box(m, Vector3(44, 3, 44) * MM, dark, Vector3(0, 1.5, 0) * MM)
			for i in 11:
				MeshKit.box(m, Vector3(2, 34, 70) * MM, MeshKit.mat(Color(0.42, 0.43, 0.46), 0.5, 0.4), Vector3(-35 + i * 7, 23, 0) * MM)
			MeshKit.box(m, Vector3(76, 6, 70) * MM, MeshKit.mat(Color(0.42, 0.43, 0.46), 0.5, 0.4), Vector3(0, 6, 0) * MM)
		"gpu":  # stands on its edge, like in its slot
			var long: float = {10.0: 110.0, 30.0: 140.0}.get(value, 165.0)
			MeshKit.box(m, Vector3(long, 66, 1.6) * MM, green, Vector3(0, 39, -9) * MM)
			MeshKit.box(m, Vector3(long * 0.55, 6, 1.7) * MM, gold, Vector3(0, 4, -9) * MM)
			MeshKit.box(m, Vector3(long - 6, 60, 15) * MM, MeshKit.mat(Color(0.1, 0.1, 0.11), 0.4), Vector3(0, 41, 0) * MM)
			MeshKit.box(m, Vector3(long - 6, 3, 15.4) * MM, MeshKit.mat({10.0: Color(0.3, 0.5, 0.7), 30.0: Color(0.25, 0.65, 0.3)}.get(value, Color(0.8, 0.15, 0.1)), 0.4), Vector3(0, 71, 0) * MM)
			for i in 1 if long < 120 else 2:
				MeshKit.cyl(m, 25 * MM, 0.8 * MM, dark, Vector3((i - 0.5) * 62 if long > 120 else 0.0, 41, 7.8) * MM, Vector3(90, 0, 0))
			MeshKit.box(m, Vector3(1.5, 80, 20) * MM, tin, Vector3(-long / 2, 40, -2) * MM)
		"screen":  # taken out, lying on its back
			MeshKit.box(m, Vector3(312, 5, 196) * MM, dark, Vector3(0, 2.5, 0) * MM)
			MeshKit.box(m, Vector3(304, 0.4, 178) * MM, MeshKit.mat(Color(0.05, 0.06, 0.08), 0.05), Vector3(0, 5.1, -4) * MM)
			MeshKit.box(m, Vector3(60, 1, 14) * MM, green, Vector3(0, 5.2, 90) * MM)
		"ribbon":  # all of the screen that shows from below: the end of its flat cable
			MeshKit.box(m, Vector3(26, 0.5, 26) * MM, MeshKit.mat(Color(0.85, 0.45, 0.08), 0.4), Vector3(0, 2.2, 0) * MM)
			MeshKit.box(m, Vector3(20, 0.52, 3) * MM, MeshKit.mat(Color(0.12, 0.12, 0.13), 0.5), Vector3(0, 2.2, 7) * MM)
		"fan", "blower":
			var big := what == "fan"
			var r := 38.0 if big else 24.0
			if big:
				for s in [[-40, 0, 4, 84], [40, 0, 4, 84], [0, -40, 84, 4], [0, 40, 84, 4]]:
					MeshKit.box(m, Vector3(s[2], 25, s[3]) * MM, dark, Vector3(s[0], 12.5, s[1]) * MM)
			else:
				MeshKit.cyl(m, (r + 3) * MM, 1.5 * MM, dark, Vector3(0, 0.8, 0) * MM)
				MeshKit.box(m, Vector3(6, 12, 40) * MM, tin, Vector3(-r - 4, 6, 0) * MM)
			MeshKit.cyl(m, r * 0.36 * MM, (18 if big else 10) * MM, dark, Vector3(0, 11 if big else 6, 0) * MM)
			MeshKit.cyl(m, r * 0.30 * MM, 0.4 * MM, MeshKit.mat(Color(0.85, 0.85, 0.82), 0.6), Vector3(0, 20.2 if big else 11.2, 0) * MM)
			var blades := 7 if big else 17
			var wheel := Node3D.new()
			wheel.name = "wheel"
			m.add_child(wheel)
			for i in blades:
				var a := TAU * i / blades
				var arm := Node3D.new()
				arm.rotation.y = a
				wheel.add_child(arm)
				MeshKit.box(arm, Vector3(r * 0.62, 1.2 if big else 8.0, 15.0 if big else 1.0) * MM, MeshKit.mat(Color(0.13, 0.13, 0.15), 0.4), Vector3(r * 0.66, 11 if big else 6, 0) * MM, Vector3(38 if big else 0, 0, 0))
		"speaker":
			MeshKit.cyl(m, 26 * MM, 4 * MM, tin, Vector3(0, 2, 0) * MM)
			MeshKit.cyl(m, 13 * MM, 11 * MM, tin, Vector3(0, 9, 0) * MM, Vector3.ZERO, 20 * MM)
			MeshKit.cyl(m, 14 * MM, 9 * MM, dark, Vector3(0, 18, 0) * MM)


## Where the plug of a bit with a cable goes on the board, seen from above in mm: at the edge that is
## nearest to it.
static func socket(model: String, ref: String) -> Vector2:
	var spec: Dictionary = Gadgets.MODELS[model]
	var at: Vector2 = spec.bits[ref].at
	var r: Rect2 = spec.board[0].grow(-6.0)
	var edge := at.clamp(r.position, r.end)
	# Plugs next to one another would sit in the same place.
	var before: int = spec.bits.keys().slice(0, spec.bits.keys().find(ref)).filter(func(o): return spec.bits[o].by == "plug" and spec.bits[o].at.clamp(r.position, r.end).distance_to(edge) < 11.0).size()
	return (edge + Vector2(13.0 * before, 0)).clamp(r.position, r.end) if absf(at.y) > absf(at.x) or r.has_point(at) else (edge + Vector2(0, 13.0 * before)).clamp(r.position, r.end)


static func plug(n: Node3D) -> void:
	MeshKit.box(n, Vector3(8, 6, 6) * MM, MeshKit.mat(Color(0.94, 0.93, 0.89), 0.5), Vector3(0, 3, 0) * MM)
	for x in [-2, 2]:
		MeshKit.box(n, Vector3(1.4, 0.5, 2) * MM, MeshKit.mat(Color(0.85, 0.72, 0.35), 0.3, 0.9), Vector3(x, 6.1, 0) * MM)
