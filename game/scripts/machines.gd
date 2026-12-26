class_name Machines
## Models of computers and mining gear, for the garage and for the shop's pictures.

const STEEL := Color(0.75, 0.76, 0.78)


## Builds a machine standing on y = 0 and facing +z. The named bits in it are what the game moves
## or lights: glass, usb, eye (the webcam), red (its light), fan0 and up, lamp.
static func build(n: Node3D, model: String) -> void:
	var m: Dictionary = Goods.MACHINES[model]
	match m.form:
		"laptop": _laptop(n, m)
		"desktop": _desktop(n, m)
		"monitor": _monitor(n, m)
		"stick": _stick(n)
		"box": _box(n)
		"rig": _rig(n)


static func screen(model: String) -> Vector2:
	var w: float = Goods.MACHINES[model].wide - 0.025
	return Vector2(w, w / 1.6)


static func _keys(n: Node3D, at: Vector3, s: float) -> void:
	var dark := MeshKit.mat(Color(0.035, 0.037, 0.042), 0.55)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var key := BoxMesh.new()
	key.size = Vector3(0.0158 * s, 0.002, 0.0152 * s)
	mm.mesh = key
	mm.instance_count = 14 * 5
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D(Basis(), at + Vector3((-0.1215 + (i % 14) * 0.0187) * s, 0, (i / 14) * 0.0185 * s)))
	var keys := MultiMeshInstance3D.new()
	keys.multimesh = mm
	keys.material_override = dark
	n.add_child(keys)
	MeshKit.box(n, Vector3(0.095 * s, 0.002, 0.0152 * s), dark, at + Vector3(0, 0, 0.0925 * s))


## The part with the screen, around the middle of its lower edge: used for lids and monitors.
static func _panel(parent: Node3D, size: Vector2, shell: Material, eye: float) -> void:
	var dark := MeshKit.mat(Color(0.035, 0.037, 0.042), 0.55)
	var h := size.y + 0.026
	MeshKit.box(parent, Vector3(size.x + 0.025, h, 0.007), shell, Vector3(0, h / 2, -0.0035))
	MeshKit.box(parent, Vector3(size.x + 0.016, h - 0.009, 0.001), dark, Vector3(0, h / 2, 0.0002))
	var q := QuadMesh.new()
	q.size = size
	var glass := MeshKit.add(parent, q, MeshKit.mat(Color(0.05, 0.08, 0.12), 0.1), Vector3(0, h / 2 + 0.001, 0.0009))
	glass.name = "glass"
	glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The webcam: a lens in the upper edge, and the light that says it is recording.
	MeshKit.cyl(parent, 0.0022, 0.0012, MeshKit.mat(Color(0.01, 0.01, 0.02), 0.05), Vector3(0, h - 0.0055, 0.0008), Vector3(90, 0, 0), -1, 12)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.12, 0.02, 0.02)
	red.emission_enabled = true
	red.emission = Color(1.0, 0.05, 0.02)
	red.emission_energy_multiplier = 0.0
	MeshKit.cyl(parent, 0.0011, 0.0012, red, Vector3(0.008, h - 0.0055, 0.0008), Vector3(90, 0, 0), -1, 8).name = "red"
	var e := Node3D.new()
	e.name = "eye"
	e.position = Vector3(0, h - 0.0055, 0.004)
	e.rotation_degrees.x = eye
	parent.add_child(e)


static func _laptop(n: Node3D, m: Dictionary) -> void:
	var shell := MeshKit.mat(m.shell, 0.38, 0.55)
	var s: float = m.wide / 0.345
	MeshKit.slab(n, Vector3(0.345, 0.017 / s, 0.238) * s, 0.012, shell)
	_keys(n, Vector3(0, 0.0182, -0.082 * s), s)
	MeshKit.box(n, Vector3(0.105 * s, 0.0006, 0.062 * s), MeshKit.mat(Color(0.12, 0.125, 0.14), 0.25, 0.4), Vector3(0, 0.0172, 0.068 * s))
	MeshKit.box(n, Vector3(0.004, 0.0055, 0.013), MeshKit.mat(Color(0.7, 0.7, 0.72), 0.3, 0.9), Vector3(-0.1715 * s, 0.0085, -0.05)).name = "usb"
	# The lid leans back a little.
	var lid := Node3D.new()
	lid.name = "lid"
	lid.position = Vector3(0, 0.016, -0.116 * s)
	lid.rotation_degrees.x = -14
	n.add_child(lid)
	_panel(lid, Vector2(m.wide - 0.025, (m.wide - 0.025) / 1.6), shell, 16.0)
	MeshKit.cyl(n, 0.006, 0.26 * s, shell, Vector3(0, 0.016, -0.116 * s), Vector3(0, 0, 90))


## A screen on its foot, with keyboard and mouse.
static func _monitor(n: Node3D, m: Dictionary) -> void:
	var black := MeshKit.mat(Color(0.05, 0.05, 0.055), 0.5)
	var lid := Node3D.new()
	lid.name = "lid"
	lid.position = Vector3(0, 0.10, -0.06)
	lid.rotation_degrees.x = -5
	n.add_child(lid)
	_panel(lid, Vector2(m.wide - 0.025, (m.wide - 0.025) / 1.6), black, 12.0)
	MeshKit.slab(n, Vector3(0.24, 0.012, 0.18), 0.02, black, Vector3(0, 0, -0.08))
	# The screen leans back, so its post stands clear of it and holds it by a plate.
	MeshKit.box(n, Vector3(0.05, 0.26, 0.02), black, Vector3(0, 0.13, -0.097))
	MeshKit.box(lid, Vector3(0.08, 0.08, 0.02), black, Vector3(0, 0.12, -0.016))
	MeshKit.slab(n, Vector3(0.34, 0.014, 0.13), 0.01, black, Vector3(-0.03, 0, 0.13))
	_keys(n, Vector3(-0.03, 0.0155, 0.085), 1.1)
	MeshKit.slab(n, Vector3(0.06, 0.028, 0.1), 0.025, black, Vector3(0.2, 0, 0.13))
	if m.form == "monitor":  # its cables go in at the foot
		MeshKit.box(n, Vector3(0.05, 0.014, 0.01), MeshKit.mat(Color(0.7, 0.7, 0.72), 0.3, 0.9), Vector3(0, 0.03, -0.165)).name = "usb"


static func _desktop(n: Node3D, m: Dictionary) -> void:
	_monitor(n, m)
	var shell := MeshKit.mat(m.shell, 0.4, 0.3)
	var black := MeshKit.mat(Color(0.05, 0.05, 0.055), 0.5)
	# The case stands to the right, with a window onto the cards.
	var c := Vector3(m.wide / 2 + 0.13, 0, -0.04)
	MeshKit.box(n, Vector3(0.19, 0.42, 0.40), shell, c + Vector3(0, 0.215, 0))
	MeshKit.box(n, Vector3(0.165, 0.39, 0.004), black, c + Vector3(0, 0.215, 0.201))
	for i in 3:
		_fan(n, "fan%d" % i, c + Vector3(0, 0.09 + i * 0.125, 0.205), 0.055, Color.from_hsv(0.55 + i * 0.08, 0.7, 1.0))
	MeshKit.box(n, Vector3(0.014, 0.006, 0.006), MeshKit.mat(Color(0.7, 0.7, 0.72), 0.3, 0.9), c + Vector3(-0.05, 0.424, 0.17)).name = "usb"


## A fan that looks towards +z, with a ring of light.
static func _fan(n: Node3D, name_: String, at: Vector3, r: float, glow := Color.TRANSPARENT) -> void:
	var f := Node3D.new()
	f.name = name_
	f.position = at
	n.add_child(f)
	var dark := MeshKit.mat(Color(0.09, 0.09, 0.1), 0.5)
	MeshKit.cyl(f, r * 0.3, 0.006, dark, Vector3.ZERO, Vector3(90, 0, 0))
	for i in 7:
		var arm := Node3D.new()
		arm.rotation.z = TAU * i / 7
		f.add_child(arm)
		MeshKit.box(arm, Vector3(r * 0.66, r * 0.34, 0.0015), dark, Vector3(r * 0.58, 0, 0), Vector3(28, 0, 0))
	if glow.a > 0.0:
		var t := TorusMesh.new()
		t.inner_radius = r * 0.97
		t.outer_radius = r * 1.06
		MeshKit.add(n, t, MeshKit.mat(glow, 0.4, 0.0, 1.6), at, Vector3(90, 0, 0))


static func _lamp(n: Node3D, at: Vector3, size := 0.004) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.1, 0.25, 0.12)
	m.emission_enabled = true
	m.emission = Color(0.2, 1.0, 0.35)
	m.emission_energy_multiplier = 0.0
	MeshKit.ball(n, size, m, at).name = "lamp"


static func _stick(n: Node3D) -> void:
	# In a powered hub, since a stick can't stand by itself.
	MeshKit.slab(n, Vector3(0.09, 0.024, 0.05), 0.008, MeshKit.mat(Color(0.88, 0.88, 0.86), 0.4))
	MeshKit.box(n, Vector3(0.028, 0.055, 0.012), MeshKit.mat(Color(0.05, 0.3, 0.16), 0.4), Vector3(-0.015, 0.056, 0))
	for i in 6:
		MeshKit.box(n, Vector3(0.026, 0.0025, 0.012), MeshKit.mat(Color(0.85, 0.45, 0.1), 0.3, 0.8), Vector3(-0.015, 0.042 + i * 0.007, 0.011))
	_lamp(n, Vector3(0.028, 0.027, 0.012), 0.003)


static func _box(n: Node3D) -> void:
	var shell := MeshKit.mat(STEEL, 0.35, 0.8)
	MeshKit.box(n, Vector3(0.20, 0.24, 0.32), shell, Vector3(0, 0.12, 0))
	for z in [-1, 1]:
		MeshKit.box(n, Vector3(0.17, 0.17, 0.02), MeshKit.mat(Color(0.05, 0.05, 0.055), 0.5), Vector3(0, 0.115, z * 0.165))
	_fan(n, "fan0", Vector3(0, 0.115, 0.178), 0.075)
	MeshKit.box(n, Vector3(0.20, 0.05, 0.16), shell, Vector3(0, 0.265, -0.05))
	MeshKit.label(n, "HASHBOX S1", Vector3(0, 0.222, 0.162), 16.0, Color(0.15, 0.15, 0.16), Vector3.ZERO)
	_lamp(n, Vector3(0.08, 0.225, 0.162))


static func _rig(n: Node3D) -> void:
	var alu := MeshKit.mat(STEEL, 0.35, 0.85)
	var size := Vector3(0.62, 0.34, 0.32)
	for x in [-1, 1]:
		for z in [-1, 1]:
			MeshKit.box(n, Vector3(0.02, size.y, 0.02), alu, Vector3(x * size.x / 2, size.y / 2, z * size.z / 2))
		for y in [0.02, 0.19, size.y]:
			MeshKit.box(n, Vector3(0.02, 0.02, size.z), alu, Vector3(x * size.x / 2, y, 0))
	for z in [-1, 1]:
		for y in [0.02, 0.19, size.y]:
			MeshKit.box(n, Vector3(size.x, 0.02, 0.02), alu, Vector3(0, y, z * size.z / 2))
	MeshKit.box(n, Vector3(0.3, 0.004, 0.24), MeshKit.mat(Color(0.03, 0.18, 0.1), 0.4), Vector3(-0.1, 0.05, 0))
	MeshKit.box(n, Vector3(0.16, 0.09, 0.2), MeshKit.mat(Color(0.1, 0.1, 0.11), 0.5), Vector3(0.2, 0.08, 0))
	for i in 6:
		var x := -0.25 + i * 0.1
		MeshKit.box(n, Vector3(0.042, 0.115, 0.27), MeshKit.mat(Color(0.08, 0.08, 0.09), 0.45), Vector3(x, 0.27, 0))
		MeshKit.box(n, Vector3(0.044, 0.006, 0.2), MeshKit.mat(Color.from_hsv(i / 6.0, 0.75, 1.0), 0.4, 0.0, 1.4), Vector3(x, 0.329, 0))
		_fan(n, "fan%d" % i, Vector3(x, 0.27, 0.139), 0.019)
		MeshKit.add(n, MeshKit.tube(MeshKit.arch(Vector3(x, 0.215, -0.08), Vector3(-0.2 + i * 0.03, 0.055, -0.05), -0.04), 0.004), MeshKit.mat(Color(0.05, 0.05, 0.06), 0.6))
	_lamp(n, Vector3(0.24, 0.13, 0.105))
