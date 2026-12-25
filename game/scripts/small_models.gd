class_name SmallModels
## Models of what only goes on circuit boards: surface-mount parts and connectors. Parts with pads of
## their own are built around their middle, pin headers around their first pin.

const P := Parts.P
const MM := 0.001
const TIN := Color(0.82, 0.83, 0.85)
const BLACK := Color(0.06, 0.06, 0.07)


static func build(n: Node3D, what: String, d: Dictionary) -> void:
	match what:
		"r0805":
			_chip(n, Vector3(2.0, 0.55, 1.25), Color(0.08, 0.08, 0.09))
			MeshKit.label(n, code(d.get("value", 220.0)), Vector3(0, 0.58, 0) * MM, 0.75, Color(0.92, 0.92, 0.92))
		"c0805": _chip(n, Vector3(2.0, 0.9, 1.25), Color(0.72, 0.58, 0.40))
		"led0805": _led(n, d)
		"diode_sod":
			_body(n, Vector3(2.7, 1.1, 1.6), "")
			MeshKit.box(n, Vector3(0.35, 0.02, 1.6) * MM, MeshKit.mat(Color(0.85, 0.85, 0.85), 0.5), Vector3(0.95, 1.21, 0) * MM)
			_legs(n, what, 0.6)
		"npn_sot", "mosfet_sot":
			_body(n, Vector3(2.9, 0.95, 1.3), "1P" if what == "npn_sot" else "A09T")
			_legs(n, what, 0.42)
		"reg_sot":
			_body(n, Vector3(6.5, 1.6, 3.5), "LD33")
			_legs(n, what, 0.7)
			MeshKit.box(n, Vector3(3.0, 0.25, 1.8) * MM, MeshKit.mat(TIN, 0.3, 0.9), Vector3(0, 0.15, -2.6) * MM)
		"bmp280_lga":
			MeshKit.slab(n, Vector3(2.5, 0.95, 2.0) * MM, 0.15 * MM, MeshKit.mat(Color(0.78, 0.78, 0.80), 0.22, 0.95), Vector3(0, 0.5, 0) * MM)
			MeshKit.cyl(n, 0.16 * MM, 0.02 * MM, MeshKit.mat(BLACK), Vector3(0.75, 0.98, -0.5) * MM, Vector3.ZERO, -1, 10)
		"hc595_so":
			_body(n, Vector3(9.9, 1.6, 3.9), "74HC595D")
			MeshKit.cyl(n, 0.35 * MM, 0.02 * MM, MeshKit.mat(Color(0.2, 0.2, 0.21)), Vector3(-4.2, 1.71, 1.2) * MM, Vector3.ZERO, -1, 12)
			_legs(n, what, 0.42)
		"atmega_tqfp":
			_body(n, Vector3(7.0, 1.0, 7.0), "328P")
			MeshKit.cyl(n, 0.4 * MM, 0.02 * MM, MeshKit.mat(Color(0.2, 0.2, 0.21)), Vector3(-2.7, 1.11, -2.7) * MM, Vector3.ZERO, -1, 12)
			_legs(n, what, 0.35)
		"ap2112":
			_body(n, Vector3(2.9, 1.1, 1.6), "3V3")
			_legs(n, what, 0.42)
		"c3wroom": _wroom(n, Rect2(-9, -13.1, 18, 20), Rect2(-7.9, -6.4, 15.8, 12.6), "ESP32-C3")
		"wroom32": _wroom(n, Rect2(-9, -15.75, 18, 25.5), Rect2(-7.9, -9.0, 15.8, 17.6), "ESP32")
		"jst": _jst(n)
		"screw": _screw(n)
		"usb": _usb(n)
		_: _header(n, Parts.INFO[what].pins.size())


## A resistor's value as it is printed on the part: two digits and how many zeros follow, "4R7" below 10.
static func code(ohms: float) -> String:
	if ohms < 10.0:
		return String.num(ohms, 1).replace(".", "R")
	var zeros := int(floor(log(ohms) / log(10.0) + 1e-9)) - 1
	return "%d%d" % [roundi(ohms / pow(10.0, zeros)), zeros]


## A little block with metal at both ends.
static func _chip(n: Node3D, size: Vector3, color: Color) -> void:
	MeshKit.box(n, (size - Vector3(0.6, 0, 0)) * MM, MeshKit.mat(color, 0.5), Vector3(0, size.y / 2 + 0.03, 0) * MM)
	for s in [-1, 1]:
		MeshKit.box(n, Vector3(0.35, size.y + 0.03, size.z + 0.03) * MM, MeshKit.mat(TIN, 0.3, 0.9), Vector3(s * (size.x / 2 - 0.17), size.y / 2 + 0.03, 0) * MM)


static func _body(n: Node3D, size: Vector3, text: String) -> void:
	MeshKit.slab(n, size * MM, 0.12 * MM, MeshKit.mat(BLACK, 0.45), Vector3(0, size.y / 2 + 0.1, 0) * MM)
	if text:
		MeshKit.label(n, text, Vector3(0, size.y + 0.12, 0) * MM, minf(size.z * 0.42, 1.3), Color(0.8, 0.8, 0.8))


## Flat legs that end on the pads.
static func _legs(n: Node3D, what: String, wide: float) -> void:
	var m := MeshKit.mat(TIN, 0.3, 0.9)
	for p in Parts.INFO[what].pads:
		if p[0] == "TAB":
			continue
		var along := absf(p[1]) > absf(p[2])  # to the side
		var size := Vector3(1.0, 0.16, wide) if along else Vector3(wide, 0.16, 1.0)
		var up := Vector3(-signf(p[1]) * 0.45, 0.3, 0) if along else Vector3(0, 0.3, -signf(p[2]) * 0.45)
		MeshKit.box(n, size * MM, m, Vector3(p[1], 0.09, p[2]) * MM)
		MeshKit.box(n, (Vector3(0.16, 0.6, wide) if along else Vector3(wide, 0.6, 0.16)) * MM, m, (Vector3(p[1], 0.05, p[2]) + up) * MM)


static func _led(n: Node3D, d: Dictionary) -> void:
	var c: Color = Parts.LED_COLORS[d.get("color", "red")]
	_chip(n, Vector3(2.0, 0.35, 1.25), Color(0.93, 0.93, 0.9))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r * 0.4 + 0.5, c.g * 0.4 + 0.5, c.b * 0.4 + 0.5, 0.9)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.2
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 0.0
	MeshKit.box(n, Vector3(1.25, 0.45, 1.2) * MM, m, Vector3(0, 0.6, 0) * MM).name = "lens"
	MeshKit.box(n, Vector3(0.2, 0.02, 0.6) * MM, MeshKit.mat(Color(0.1, 0.6, 0.25)), Vector3(0.75, 0.42, 0) * MM)
	var light := OmniLight3D.new()
	light.name = "light"
	light.light_color = c
	light.light_energy = 0.0
	light.omni_range = 0.25
	light.position = Vector3(0, 5 * MM, 0)
	light.visible = false
	n.add_child(light)


static func _header(n: Node3D, count: int) -> void:
	Parts._header(n, count, 0)
	for i in count:
		MeshKit.box(n, Vector3(0.64, 11.5, 0.64) * MM, MeshKit.mat(Color(0.85, 0.7, 0.35), 0.3, 0.9), Vector3(i * 2.54, 2.85, 0) * MM)


## A module: a small board with half holes at its edges, a lid over the chip and the antenna on one end.
static func _wroom(n: Node3D, board: Rect2, lid: Rect2, text: String) -> void:
	var at := func(r: Rect2, y: float) -> Vector3: return Vector3(r.get_center().x, y, r.get_center().y) * MM
	MeshKit.box(n, Vector3(board.size.x, 0.8, board.size.y) * MM, MeshKit.mat(Color(0.05, 0.06, 0.07), 0.5), at.call(board, 0.45))
	MeshKit.box(n, Vector3(lid.size.x, 2.3, lid.size.y) * MM, MeshKit.mat(Color(0.8, 0.8, 0.82), 0.25, 0.9), at.call(lid, 2.0))
	MeshKit.label(n, text, at.call(lid, 3.17), 2.2, Color(0.25, 0.25, 0.27))
	var gold := MeshKit.mat(Color(0.85, 0.7, 0.35), 0.3, 0.9)
	var x := board.position.x + 2.2
	for i in 6:  # the antenna goes to and fro
		MeshKit.box(n, Vector3(0.5, 0.03, 4.0) * MM, gold, Vector3(x + i * 2.6, 0.87, board.position.y + 2.8) * MM)
		if i < 5:
			MeshKit.box(n, Vector3(3.1, 0.03, 0.5) * MM, gold, Vector3(x + 1.3 + i * 2.6, 0.87, board.position.y + (0.8 if i % 2 else 4.8)) * MM)
	for p in Parts.INFO["c3wroom" if text.ends_with("C3") else "wroom32"].pads:
		var edge := Vector3(signf(p[1]) * 9.0, 0.45, p[2]) if absf(p[1]) > 8.0 else Vector3(p[1], 0.45, board.end.y)
		MeshKit.box(n, (Vector3(0.12, 0.86, p[4]) if absf(p[1]) > 8.0 else Vector3(p[3], 0.86, 0.12)) * MM, gold, edge * MM)


## Lies on its side, its mouth to the front.
static func _jst(n: Node3D) -> void:
	var white := MeshKit.mat(Color(0.93, 0.92, 0.87), 0.55)
	MeshKit.box(n, Vector3(5.9, 0.8, 7.6) * MM, white, Vector3(0, 0.5, 1.6) * MM)
	MeshKit.box(n, Vector3(5.9, 0.6, 7.6) * MM, white, Vector3(0, 4.7, 1.6) * MM)
	MeshKit.box(n, Vector3(5.9, 4.6, 1.6) * MM, white, Vector3(0, 2.6, -1.4) * MM)
	for s in [-1, 1]:
		MeshKit.box(n, Vector3(0.7, 4.6, 7.6) * MM, white, Vector3(s * 2.6, 2.6, 1.6) * MM)
		MeshKit.box(n, Vector3(0.5, 0.5, 5.0) * MM, MeshKit.mat(TIN, 0.3, 0.9), Vector3(s, 2.7, 1.6) * MM)
		MeshKit.box(n, Vector3(0.5, 5.0, 0.5) * MM, MeshKit.mat(TIN, 0.3, 0.9), Vector3(s, 0.2, 0) * MM)


static func _screw(n: Node3D) -> void:
	var green := MeshKit.mat(Color(0.10, 0.42, 0.24), 0.5)
	MeshKit.box(n, Vector3(10.1, 6.2, 7.6) * MM, green, Vector3(0, 3.2, 0) * MM)
	MeshKit.box(n, Vector3(10.1, 3.6, 4.6) * MM, green, Vector3(0, 8.1, -0.4) * MM)
	for s in [-1, 1]:
		MeshKit.box(n, Vector3(3.4, 3.2, 0.2) * MM, MeshKit.mat(Color(0.03, 0.06, 0.04), 0.9), Vector3(s * 2.54, 3.6, 3.8) * MM)
		MeshKit.cyl(n, 1.7 * MM, 0.4 * MM, MeshKit.mat(TIN, 0.3, 0.9), Vector3(s * 2.54, 10.0, -0.4) * MM, Vector3.ZERO, -1, 16)
		MeshKit.box(n, Vector3(3.0, 0.1, 0.5) * MM, MeshKit.mat(Color(0.25, 0.25, 0.26)), Vector3(s * 2.54, 10.22, -0.4) * MM, Vector3(0, s * 25, 0))


## Its mouth is at the front edge.
static func _usb(n: Node3D) -> void:
	Parts._usb(n, Vector3(0, 1.4, 1.2) * MM, Vector3(7.5, 2.5, 5.2))
	MeshKit.box(n, Vector3(6.2, 1.5, 0.1) * MM, MeshKit.mat(Color(0.03, 0.03, 0.03), 0.9), Vector3(0, 1.5, 3.8) * MM)
	for i in 5:
		MeshKit.box(n, Vector3(0.25, 0.2, 1.0) * MM, MeshKit.mat(TIN, 0.3, 0.9), Vector3(-1.3 + i * 0.65, 0.12, -1.7) * MM)


## The hot air station, with the syringe in front of it.
static func station(n: Node3D) -> void:
	var dark := MeshKit.mat(Color(0.10, 0.11, 0.13), 0.5)
	MeshKit.slab(n, Vector3(110, 120, 150) * MM, 5 * MM, dark, Vector3(0, 60, 0) * MM)
	MeshKit.box(n, Vector3(80, 34, 1) * MM, MeshKit.mat(Color(0.02, 0.03, 0.05), 0.15), Vector3(0, 88, 75.5) * MM)
	MeshKit.label(n, "380", Vector3(0, 88, 76.5) * MM, 22, Color(1.0, 0.45, 0.15), Vector3.ZERO)
	for i in 2:
		MeshKit.cyl(n, 9 * MM, 10 * MM, MeshKit.mat(Color(0.75, 0.75, 0.77), 0.35, 0.6), Vector3(-24 + i * 48, 42, 79) * MM, Vector3(90, 0, 0))
	nozzle(n, Vector3(92, 30, 20) * MM)
	var tube := Node3D.new()
	tube.position = Vector3(-10, 9, 105) * MM
	tube.rotation_degrees = Vector3(0, 0, 90)
	n.add_child(tube)
	MeshKit.cyl(tube, 8 * MM, 70 * MM, MeshKit.mat(Color(0.62, 0.64, 0.66), 0.4), Vector3.ZERO)
	MeshKit.cyl(tube, 8.4 * MM, 26 * MM, MeshKit.mat(Color(0.85, 0.75, 0.2), 0.6), Vector3(0, 4, 0) * MM)
	MeshKit.cyl(tube, 1.2 * MM, 20 * MM, MeshKit.mat(TIN, 0.3, 0.9), Vector3(0, -45, 0) * MM)


## Its handle, with the opening at `at` and pointing down.
static func nozzle(n: Node3D, at: Vector3) -> void:
	var steel := MeshKit.mat(Color(0.72, 0.72, 0.74), 0.3, 0.9)
	MeshKit.cyl(n, 2.6 * MM, 14 * MM, steel, at + Vector3(0, 7, 0) * MM)
	MeshKit.cyl(n, 7 * MM, 34 * MM, steel, at + Vector3(0, 31, 0) * MM)
	MeshKit.cyl(n, 11 * MM, 60 * MM, MeshKit.mat(Color(0.12, 0.13, 0.15), 0.6), at + Vector3(0, 78, 0) * MM)
