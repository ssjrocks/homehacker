class_name RocketLook
## Models of rockets and their parts. Everything stands on y = 0 with its nozzle down.

const FOAM := Color(0.12, 0.13, 0.15)


## The whole rocket. Water is as deep as its fill.
static func rocket(n: Node3D, design: Dictionary) -> void:
	var y := 0.0
	for i in design.stages.size():
		var s: Dictionary = design.stages[i]
		var at := Node3D.new()
		at.position.y = y
		n.add_child(at)
		stage(at, s)
		y += Rocketry.BODIES[s.body].length
		if i < design.stages.size() - 1:
			coupler(n, y, minf(Rocketry.BODIES[s.body].wide, Rocketry.BODIES[design.stages[i + 1].body].wide) / 2)
	if RocketPrints.has_front(design):
		RocketPrints.front_look(n, y, design)
	elif design.nose_cone:
		nose(n, y, Rocketry.BODIES[design.stages[-1].body].wide / 2, Rocketry.nose_length(design), Rocketry.has_bay(design), Rocketry.COLORS[design.stages[-1].color])


static func stage(n: Node3D, s: Dictionary) -> void:
	var b: Dictionary = Rocketry.BODIES[s.body]
	var r: float = b.wide / 2
	var tint: Color = Rocketry.COLORS[s.color]
	body(n, s.body, tint)
	if Rocketry.is_tube(s):
		if s.motor:
			motor(n, s.motor, Vector3(0, -0.006, 0))
	else:
		if s.nozzle:
			cap(n, Rocketry.NOZZLES[s.nozzle].mm / 2000.0)
		var level := _filled(profile(s.body), s.fill / b.volume)
		if level:
			MeshKit.add(n, level, MeshKit.mat(Rocketry.LIQUIDS[s.liquid].color, 0.05))
	if s.get("fin_part", ""):
		RocketPrints.fins(n, s)
		return
	var fins := MeshKit.mat(FOAM, 0.6) if not Rocketry.is_tube(s) else MeshKit.mat(tint.darkened(0.35), 0.5)
	for i in int(s.fins):
		MeshKit.add(n, fin(r, b.fin * s.fin_size, Rocketry.is_tube(s)), fins).rotation.y = TAU * i / s.fins


## An empty bottle or tube.
static func body(n: Node3D, kind: String, tint: Color) -> void:
	var b: Dictionary = Rocketry.BODIES[kind]
	var r: float = b.wide / 2
	var l: float = b.length
	if b.has("tube"):
		MeshKit.cyl(n, r, l, MeshKit.mat(tint, 0.45), Vector3(0, l / 2, 0), Vector3.ZERO, -1, 32)
		MeshKit.cyl(n, r + 0.0004, l * 0.05, MeshKit.mat(Color(0.95, 0.94, 0.9), 0.45), Vector3(0, l * 0.72, 0), Vector3.ZERO, -1, 32)
		MeshKit.cyl(n, r + 0.0004, l * 0.02, MeshKit.mat(Color(0.95, 0.94, 0.9), 0.45), Vector3(0, l * 0.65, 0), Vector3.ZERO, -1, 32)
		MeshKit.cyl(n, r * 0.92, 0.002, MeshKit.mat(Color(0.35, 0.27, 0.19), 0.9), Vector3(0, -0.0005, 0))
		return
	var skin := _clear(Color(0.75, 0.88, 0.92, 0.22))
	if kind == "bottle_1":
		skin = _clear(Color(0.55, 0.75, 0.98, 0.24))
	elif kind == "bottle_fibre":
		skin = MeshKit.mat(Color(0.80, 0.77, 0.58, 0.86), 0.35)
	MeshKit.add(n, lathe(profile(kind)), skin)
	MeshKit.cyl(n, 0.0155, 0.004, _clear(Color(0.75, 0.88, 0.92, 0.22)), Vector3(0, 0.024, 0))
	if kind == "bottle_1":  # ribs, as thin bottles have them
		for i in 5:
			var ring := TorusMesh.new()
			ring.inner_radius = r - 0.0015
			ring.outer_radius = r + 0.0008
			MeshKit.add(n, ring, skin, Vector3(0, l * (0.45 + i * 0.09), 0))
	elif kind == "bottle_fibre":
		for i in 9:
			MeshKit.cyl(n, r + 0.0006, 0.004, MeshKit.mat(Color(0.66, 0.60, 0.38), 0.4), Vector3(0, l * (0.36 + i * 0.06), 0))
		return
	if kind == "bottle_long":
		MeshKit.cyl(n, r + 0.0008, 0.05, MeshKit.mat(Color(0.62, 0.64, 0.66), 0.35, 0.3), Vector3(0, l * 0.53, 0), Vector3.ZERO, -1, 32)
	var label := l * (0.59 if kind != "bottle_long" else 0.78)
	var tall := minf(l * 0.22, 0.075)
	MeshKit.cyl(n, r + 0.0005, tall, MeshKit.mat(tint, 0.45), Vector3(0, label, 0), Vector3.ZERO, -1, 32)
	MeshKit.cyl(n, r + 0.0008, tall * 0.24, MeshKit.mat(Color(0.95, 0.93, 0.86), 0.45), Vector3(0, label, 0), Vector3.ZERO, -1, 32)


## A screw cap over the neck, with a hole of that radius in it.
static func cap(n: Node3D, hole: float) -> void:
	var blue := MeshKit.mat(Color(0.12, 0.35, 0.80), 0.45)
	MeshKit.add(n, lathe([[-0.002, hole], [-0.002, 0.0142], [0.0, 0.0150], [0.015, 0.0150], [0.015, 0.0126]]), blue)
	for i in 20:
		var a := TAU * i / 20
		MeshKit.box(n, Vector3(0.0009, 0.013, 0.0014), blue, Vector3(cos(a) * 0.0151, 0.0075, -sin(a) * 0.0151), Vector3(0, rad_to_deg(a), 0))
	MeshKit.cyl(n, hole, 0.0004, MeshKit.mat(Color(0.03, 0.04, 0.05), 0.9), Vector3(0, -0.0012, 0))


## Height and radius up along a bottle.
static func profile(kind: String) -> Array:
	var b: Dictionary = Rocketry.BODIES[kind]
	var r: float = b.wide / 2
	var l: float = b.length
	var top := 0.034 + r * 1.47
	return [[0.0, 0.0125], [0.028, 0.0125], [0.034, 0.015], [0.034 + r * 1.02, r * 0.873], [top, r], [l - r * 0.91, r], [l - r * 0.364, r * 0.855], [l, r * 0.473]]


static func coupler(n: Node3D, y: float, r: float) -> void:
	var grey := MeshKit.mat(Color(0.30, 0.32, 0.35), 0.5)
	r = maxf(r * 0.8, 0.0135)
	MeshKit.cyl(n, r, 0.03, grey, Vector3(0, y, 0))
	MeshKit.cyl(n, r * 1.12, 0.006, MeshKit.mat(Color(0.95, 0.45, 0.08), 0.4), Vector3(0, y + 0.004, 0))
	for i in 3:
		var a := TAU * i / 3
		MeshKit.box(n, Vector3(0.004, 0.024, 0.006), grey, Vector3(cos(a), 0, -sin(a)) * (r + 0.002) + Vector3(0, y + 0.012, 0), Vector3(0, rad_to_deg(a), 0))


static func nose(n: Node3D, y: float, r: float, long: float, bay: bool, tint: Color) -> void:
	if bay:
		var cone := [[y - 0.03, r + 0.0008], [y + 0.10, r + 0.0008], [y + 0.128, r * 0.855], [y + 0.148, r * 0.545], [y + long, 0.0]]
		MeshKit.add(n, lathe(cone.slice(0, 3)), _clear(Color(0.75, 0.88, 0.92, 0.22)))
		MeshKit.add(n, lathe(cone.slice(2)), MeshKit.mat(tint, 0.4))
		MeshKit.cyl(n, r - 0.001, 0.003, MeshKit.mat(FOAM, 0.6), Vector3(0, y + 0.004, 0))
	else:
		MeshKit.add(n, lathe([[y - 0.001, r + 0.0004], [y + long * 0.25, r * 0.97], [y + long * 0.5, r * 0.80], [y + long * 0.75, r * 0.48], [y + long * 0.92, r * 0.2], [y + long, 0.0]]), MeshKit.mat(tint.darkened(0.15), 0.3))


static func motor(n: Node3D, kind: String, at := Vector3.ZERO) -> void:
	var m: Dictionary = Rocketry.MOTORS[kind]
	var r: float = m.wide / 2000.0
	MeshKit.cyl(n, r - 0.0003, m.length, MeshKit.mat(Color(0.72, 0.56, 0.38), 0.8), at + Vector3(0, m.length / 2, 0))
	MeshKit.cyl(n, r, m.length * 0.6, MeshKit.mat(m.tint, 0.5), at + Vector3(0, m.length * 0.5, 0))
	MeshKit.cyl(n, r * 0.45, 0.002, MeshKit.mat(Color(0.1, 0.1, 0.1), 0.9), at - Vector3(0, 0.0004, 0))


static func canopy(n: Node3D, kind: String) -> void:
	var c: Dictionary = Rocketry.CHUTES[kind]
	var r: float = c.size * 0.4  # filled with air it is narrower than laid out flat
	if kind == "streamer":  # a ribbon in waves
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var at := func(i: int, s: float) -> Vector3: return Vector3(sin(i * 0.8) * 0.004 * i, 0.10 + i * 0.045, s * 0.025)
		for i in 26:
			for v in [[i, -1.0], [i + 1, -1.0], [i + 1, 1.0], [i, -1.0], [i + 1, 1.0], [i, 1.0]]:
				st.add_vertex(at.call(v[0], v[1]))
		st.generate_normals()
		var ribbon := StandardMaterial3D.new()
		ribbon.albedo_color = c.color
		ribbon.cull_mode = BaseMaterial3D.CULL_DISABLED
		ribbon.roughness = 0.8
		MeshKit.add(n, st.commit(), ribbon)
		MeshKit.add(n, MeshKit.tube(PackedVector3Array([Vector3.ZERO, Vector3(0, 0.10, 0)]), 0.001, 4), MeshKit.mat(Color(0.95, 0.95, 0.95)))
		return
	var dome := SphereMesh.new()
	dome.radius = r
	dome.height = r
	dome.is_hemisphere = true
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = c.color
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth.roughness = 0.9
	MeshKit.add(n, dome, cloth, Vector3(0, r * 2.08, 0))
	for i in 8:
		var a := TAU * i / 8
		MeshKit.add(n, MeshKit.tube(PackedVector3Array([Vector3.ZERO, Vector3(cos(a) * r * 0.97, r * 2.1, sin(a) * r * 0.97)]), 0.001, 4), MeshKit.mat(Color(0.95, 0.95, 0.95)))


## A flat fin for a body of radius r, reaching out along +X.
static func fin(r: float, k: float, straight: bool) -> ArrayMesh:
	var shoulder := 0.034 + r * 1.47
	var outline := [Vector2(r - 0.01, shoulder + 0.025 * k), Vector2(r - 0.004, shoulder - 0.07 * k), Vector2(r + 0.08 * k, shoulder - 0.103 * k), Vector2(r + 0.085 * k, shoulder - 0.055 * k)]
	if straight:
		outline = [Vector2(r - 0.001, 0.105 * k), Vector2(r - 0.001, 0.004), Vector2(r + 0.09 * k, -0.02 * k), Vector2(r + 0.09 * k, 0.045 * k)]
	var thick := 0.0022 if not straight else 0.0011
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in [-thick, thick]:
		for t in [[0, 1, 2], [0, 2, 3]]:
			for i in (t if z > 0 else [t[2], t[1], t[0]]):
				st.set_normal(Vector3(0, 0, signf(z)))
				st.add_vertex(Vector3(outline[i].x, outline[i].y, z))
	for i in 4:
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % 4]
		var n := Vector3(-(b.y - a.y), b.x - a.x, 0).normalized()
		for v in [[a, -1], [b, 1], [b, -1], [a, -1], [a, 1], [b, 1]]:
			st.set_normal(-n)
			st.add_vertex(Vector3(v[0].x, v[0].y, v[1] * thick))
	return st.commit()


## Turns a list of [height, radius] around the axis.
static func lathe(points: Array) -> ArrayMesh:
	const N := 40
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for i in points.size() - 1:
		var lo: Array = points[i]
		var hi: Array = points[i + 1]
		for s in N:
			var a := TAU * s / N
			var b := TAU * (s + 1) / N
			var p := [
				Vector3(cos(a) * lo[1], lo[0], sin(a) * lo[1]), Vector3(cos(b) * lo[1], lo[0], sin(b) * lo[1]),
				Vector3(cos(b) * hi[1], hi[0], sin(b) * hi[1]), Vector3(cos(a) * hi[1], hi[0], sin(a) * hi[1]),
			]
			for k in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(p[k])
	st.index()
	st.generate_normals()
	return st.commit()


## The inside of a bottle, from the neck up until this share of its room is used.
static func _filled(shape: Array, share: float) -> Mesh:
	if share < 1e-4:
		return null
	var out := [[0.0, 0.001], [0.0, shape[0][1] * 0.97]]
	var left := 0.0
	for i in shape.size() - 1:
		left += PI / 3 * (shape[i + 1][0] - shape[i][0]) * (shape[i][1] ** 2 + shape[i][1] * shape[i + 1][1] + shape[i + 1][1] ** 2)
	left *= minf(share, 1.0)
	for i in shape.size() - 1:
		var steps := 8
		for s in steps:
			var y0: float = lerpf(shape[i][0], shape[i + 1][0], float(s) / steps)
			var y1: float = lerpf(shape[i][0], shape[i + 1][0], float(s + 1) / steps)
			var r1: float = lerpf(shape[i][1], shape[i + 1][1], float(s + 1) / steps)
			left -= PI * r1 * r1 * (y1 - y0)
			out.append([y1, r1 * 0.97])
			if left <= 0.0:
				out.append([y1, 0.001])
				return lathe(out)
	return lathe(out)


static func _clear(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.06
	m.metallic_specular = 0.7
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.rim_enabled = true
	m.rim = 0.4
	return m


# ---- for the shop's pictures

static func goods(n: Node3D, kind: String) -> void:
	if Rocketry.BODIES.has(kind):
		body(n, kind, Rocketry.COLORS[{"bottle_1": 1, "bottle_3": 3, "bottle_15": 2, "tube_41": 1, "tube_66": 4}.get(kind, 0)])
	elif Rocketry.MOTORS.has(kind):
		for i in mini(Rocketry.MOTORS[kind].pack, 3):
			var at := Node3D.new()
			at.position = Vector3(i * Rocketry.MOTORS[kind].wide * 0.0014, 0, i * 0.004)
			n.add_child(at)
			motor(at, kind)
			MeshKit.label(at, Rocketry.MOTORS[kind].short, Vector3(0, Rocketry.MOTORS[kind].length * 0.5, Rocketry.MOTORS[kind].wide / 2000.0 + 0.0006), Rocketry.MOTORS[kind].wide * 0.42, Color.WHITE, Vector3.ZERO)
	elif Rocketry.CHUTES.has(kind):
		canopy(n, kind)
	elif Rocketry.LIQUIDS.has(kind):
		_groceries(n, kind)
	elif kind == "coupler":
		coupler(n, 0.02, 0.03)
	else:
		rail(n)
		var orange := MeshKit.mat(Color(0.92, 0.42, 0.06), 0.45)
		MeshKit.box(n, Vector3(0.20, 0.12, 0.09), orange, Vector3(0.28, 0.06, 0.05))
		MeshKit.cyl(n, 0.025, 0.02, MeshKit.mat(Color(0.8, 0.05, 0.04), 0.3), Vector3(0.28, 0.125, 0.05))


## The launch rail, as it stands on the pad.
static func rail(n: Node3D) -> void:
	var steel := MeshKit.mat(Color(0.75, 0.76, 0.78), 0.3, 0.8)
	MeshKit.box(n, Vector3(0.014, 1.15, 0.014), steel, Vector3(0, 0.575, 0))
	MeshKit.box(n, Vector3(0.10, 0.012, 0.10), steel, Vector3(0, 0.006, 0))


static func _groceries(n: Node3D, kind: String) -> void:
	var tint: Color = Rocketry.LIQUIDS[kind].color
	tint.a = 1.0
	if kind == "salt":
		MeshKit.cyl(n, 0.035, 0.12, MeshKit.mat(Color(0.12, 0.25, 0.55), 0.6), Vector3(0, 0.06, 0))
		MeshKit.cyl(n, 0.0352, 0.045, MeshKit.mat(Color(0.95, 0.95, 0.95), 0.6), Vector3(0, 0.06, 0))
		MeshKit.label(n, "SALT", Vector3(0, 0.06, 0.0358), 16.0, Color(0.1, 0.2, 0.5), Vector3.ZERO)
		return
	var glass := _clear(Color(tint, 0.82))
	MeshKit.add(n, lathe([[0.0, 0.001], [0.0, 0.034], [0.006, 0.037], [0.13, 0.037], [0.165, 0.014], [0.19, 0.013], [0.19, 0.001]]), glass)
	MeshKit.cyl(n, 0.0145, 0.018, MeshKit.mat(Color(0.8, 0.1, 0.1) if kind in ["cola", "oil"] else Color(0.95, 0.95, 0.95), 0.5), Vector3(0, 0.196, 0))
	MeshKit.cyl(n, 0.0374, 0.06, MeshKit.mat(Color(0.96, 0.95, 0.90), 0.7), Vector3(0, 0.075, 0))
	MeshKit.label(n, {"soap": "SOAP", "syrup": "SYRUP", "oil": "OIL", "cola": "COLA", "vinegar": "VINEGAR"}[kind], Vector3(0, 0.075, 0.0381), 11.0, Color(0.2, 0.2, 0.2), Vector3.ZERO)
	if kind == "cola":
		for i in 3:
			MeshKit.ball(n, 0.011, MeshKit.mat(Color(0.95, 0.97, 0.97), 0.4), Vector3(0.062 + i * 0.012, 0.007, 0.02 - i * 0.018), 0.6)
	elif kind == "vinegar":
		MeshKit.box(n, Vector3(0.06, 0.085, 0.03), MeshKit.mat(Color(0.95, 0.55, 0.10), 0.7), Vector3(0.082, 0.0425, 0))
		MeshKit.label(n, "SODA", Vector3(0.082, 0.05, 0.0155), 12.0, Color.WHITE, Vector3.ZERO)
