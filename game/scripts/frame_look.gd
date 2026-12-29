class_name FrameLook
## How the pieces of frames look, and what holds them together.

const MM := 0.001
const BODIES := ["gearmotor", "motor380", "lipo2s", "esc_car", "motor2212", "esc", "lipo3s", "flow", "botmotor", "motor2826", "esc_bot", "deck", "slot", "tcs34725", "ireye"]  ## parts that the shop shows without a board


static func _wood() -> Material:
	return MeshKit.mat(Color(0.72, 0.56, 0.37), 0.75)


static func _alu() -> Material:
	return MeshKit.mat(Color(0.74, 0.75, 0.77), 0.35, 0.85)


static func _dark() -> Material:
	return MeshKit.mat(Color(0.11, 0.115, 0.13), 0.55)


## A piece around its own middle. Hinges and knuckles have only their still half here.
static func piece(n: Node3D, p: Dictionary) -> void:
	var i := Framing.of(p)
	var kind: String = p.kind
	if FramePrints.is_print(p):
		FramePrints.dress(n, p)
	elif i.has("model"):  # something that came with its own
		n.add_child(i.model.call())
	elif i.has("scrap"):
		ScrapParts.look(n, p)
	elif kind.begins_with("plate"):
		var m := MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.4, "light_tone": Color(0.78, 0.63, 0.43), "dark_tone": Color(0.66, 0.50, 0.32)})
		MeshKit.box(n, i.size, m)
		_dots(n, i.holes, 1.5)
	elif kind.begins_with("tube"):
		MeshKit.box(n, i.size, _alu())
		for s in [-1, 1]:
			MeshKit.box(n, Vector3(8, 8, 0.4) * MM, MeshKit.mat(Color(0.07, 0.07, 0.08), 0.9), Vector3(0, 0, s * i.size.z / 2))
		_dots(n, i.holes, 1.5)
	elif kind == "angle":
		MeshKit.box(n, Vector3(20, 2, 20) * MM, _alu(), Vector3(0, 1, 10) * MM)
		MeshKit.box(n, Vector3(20, 20, 2) * MM, _alu(), Vector3(0, 10, 1) * MM)
		_dots(n, i.holes, 1.5)
	elif kind.begins_with("standoff"):
		MeshKit.cyl(n, 2.9 * MM, i.size.y, MeshKit.mat(Color(0.83, 0.66, 0.32), 0.3, 0.9), Vector3.ZERO, Vector3.ZERO, -1, 6)
	elif kind == "hinge":
		MeshKit.box(n, Vector3(20, 2, 19) * MM, _dark(), Vector3(0, 0, -10.5) * MM)
		MeshKit.cyl(n, 1.8 * MM, 20 * MM, _alu(), Vector3.ZERO, Vector3(0, 0, 90))
		_dots(n, i.holes, 1.5)
	elif kind == "steer":
		MeshKit.box(n, Vector3(20, 3, 13) * MM, _dark(), Vector3(0, 8.5, 0) * MM)
		MeshKit.box(n, Vector3(12, 3, 11) * MM, _dark(), Vector3(-3, -8.5, 0) * MM)
		MeshKit.box(n, Vector3(3, 20, 11) * MM, _dark(), Vector3(-8.5, 0, 0) * MM)
	elif kind == "axle":
		MeshKit.box(n, Vector3(20, 20, 12) * MM, _dark())
		_stub(n)
	elif kind == "caster":
		MeshKit.box(n, Vector3(14, 3, 26) * MM, _dark(), Vector3(0, 11.5, 0) * MM)
		MeshKit.cyl(n, 7.5 * MM, 14 * MM, _dark(), Vector3(0, 3.5, 0) * MM)
		MeshKit.ball(n, 6 * MM, MeshKit.mat(Color(0.85, 0.86, 0.88), 0.12, 1.0), Vector3(0, -7.5, 0) * MM)
	elif i.has("wheel"):
		_wheel(n, i.wheel, kind)
	elif i.has("wings"):
		for w in i.wings:
			_foil(n, w, 0.0, 1.0 - w.get("share", 0.0), 0.11 if kind == "wing" else 0.036, _foam(kind))
		if kind == "wing":  # a strip of plywood where the screws go
			MeshKit.box(n, Vector3(26, 1.5, 100) * MM, _wood(), Vector3(0, 0.75, 0) * MM)
			MeshKit.box(n, Vector3(26, 1.0, 120) * MM, _wood(), Vector3(0, 22, -8) * MM)
	elif kind == "mount":
		MeshKit.box(n, Vector3(30, 30, 3.5) * MM, _wood(), Framing.middle(p))
		MeshKit.box(n, Vector3(12, 2, 30) * MM, _alu(), Vector3(0, 1, 14.5) * MM)
	elif kind == "gear":
		MeshKit.box(n, Vector3(40, 2, 26) * MM, _alu(), Vector3(0, -1, 0) * MM)
		for s in [-1, 1]:
			var leg := Vector3(80, -120, 0) * MM
			MeshKit.box(n, Vector3(leg.length(), 0.002, 0.02), _alu(), Vector3(s * 60, -61, 0) * MM, Vector3(0, 0, -s * rad_to_deg(atan2(120, 80))))
			MeshKit.cyl(n, 2.4 * MM, 28 * MM, _alu(), Vector3(s * 108, -122, 0) * MM, Vector3(0, 0, 90))
	elif kind == "nose_leg":
		MeshKit.box(n, Vector3(16, 14, 26) * MM, _dark(), Vector3(0, -7, 0) * MM)
	elif i.has("prop"):
		_prop(n, i.prop)
	else:
		MeshKit.box(n, i.size, _dark(), Framing.middle(p))


static func _foam(kind: String) -> Material:
	return MeshKit.mat(Color(0.92, 0.62, 0.07) if kind == "wing" else Color(0.88, 0.3, 0.12), 0.85)


## A piece of wing, from one share of its depth to another, `thick` as a share of its depth: round in front,
## sharp at the back.
static func _foil(n: Node3D, w: Dictionary, from: float, to: float, thick: float, m: Material) -> void:
	const STEPS := 9
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := PackedVector2Array()
	var half := func(f: float) -> float:
		return thick * w.c * (1.48 * sqrt(f) - 0.63 * f - 1.758 * f * f + 1.42 * f * f * f - 0.508 * f * f * f * f) if thick > 0.05 else thick * w.c / 2
	for k in STEPS + 1:
		var f := lerpf(from, to, pow(float(k) / STEPS, 1.7 if from == 0.0 else 1.0))
		ring.append(Vector2(f, half.call(f) * (1.35 if thick > 0.05 else 1.0)))
	for k in range(STEPS, -1, -1):
		ring.append(Vector2(ring[k].x, -half.call(ring[k].x) * (0.65 if thick > 0.05 else 1.0)))
	var up: Vector3 = w.ahead.cross(w.span)
	var place := func(q: Vector2, s: float) -> Vector3:
		return w.at + w.span * s * w.b / 2 + w.ahead * (0.25 - q.x) * w.c + up * q.y
	for k in ring.size():
		var a := ring[k]
		var b := ring[(k + 1) % ring.size()]
		for v in [place.call(a, -1.0), place.call(a, 1.0), place.call(b, 1.0), place.call(a, -1.0), place.call(b, 1.0), place.call(b, -1.0)]:
			st.add_vertex(v)
	for s in [-1.0, 1.0]:  # its ends
		for k in range(1, ring.size() - 1):
			var three := [place.call(ring[0], s), place.call(ring[k], s), place.call(ring[k + 1], s)]
			if s > 0:
				three.reverse()
			for v in three:
				st.add_vertex(v)
	st.generate_normals()
	var mesh := MeshKit.add(n, st.commit(), m.duplicate())
	(mesh.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED


## The flap at the back edge of a wing. Turns around its own x, which goes along the wing; y is up and z ahead.
static func flap(n: Node3D, w: Dictionary) -> Node3D:
	var hinge := Node3D.new()
	hinge.transform = Transform3D(Basis(w.span, w.ahead.cross(w.span), w.ahead), w.at + w.ahead * (w.share - 0.75) * w.c)
	n.add_child(hinge)
	var own := Node3D.new()
	hinge.add_child(own)
	var flat: bool = w.camber <= 0.0
	var panel := {"at": Vector3(0, 0, (0.75 - w.share) * w.c), "span": Vector3.RIGHT, "ahead": Vector3.BACK, "b": w.b - 0.006, "c": w.c}
	_foil(own, panel, 1.005 - w.share, 1.0, 0.036 if flat else 0.11, MeshKit.mat(Color(0.95, 0.93, 0.88) if flat else Color(0.88, 0.3, 0.12), 0.85))
	return own


static func _stub(n: Node3D) -> void:
	MeshKit.cyl(n, 2.4 * MM, 36 * MM, _alu(), Vector3(22, 2.5, 0) * MM, Vector3(0, 0, 90))


## The half that turns, around the same point.
static func moving(n: Node3D, p: Dictionary) -> void:
	if Framing.of(p).has("half"):
		n.add_child(Framing.of(p).half.call())
	elif p.kind == "hinge":
		MeshKit.box(n, Vector3(20, 2, 19) * MM, _dark(), Vector3(0, 0, 10.5) * MM)
		_dots(n, Framing.of(p).moving, 1.5)
	elif p.kind == "nose_leg":
		MeshKit.add(n, MeshKit.tube(PackedVector3Array([Vector3(0, -8, 0) * MM, Vector3(0, -60, 0) * MM, Vector3(0, -88, 0) * MM, Vector3(-13, -100, 0) * MM, Vector3(-13, -132, 0) * MM]), 1.8 * MM, 8), _alu())
		MeshKit.box(n, Vector3(22, 2, 7) * MM, _dark(), Vector3(-5, -16, 0) * MM)
		MeshKit.cyl(n, 2.4 * MM, 26 * MM, _alu(), Vector3(0, -132, 0) * MM, Vector3(0, 0, 90))
	else:
		MeshKit.cyl(n, 3.5 * MM, 14 * MM, MeshKit.mat(Color(0.75, 0.12, 0.1), 0.5))
		MeshKit.box(n, Vector3(9, 9, 9) * MM, MeshKit.mat(Color(0.75, 0.12, 0.1), 0.5), Vector3(4, 2.5, 0) * MM)
		MeshKit.box(n, Vector3(4, 2.5, 17) * MM, MeshKit.mat(Color(0.75, 0.12, 0.1), 0.5), Vector3(0, -4, 9) * MM)
		_stub(n)


static func _wheel(n: Node3D, w: Dictionary, kind: String) -> void:
	var r: float = w.r
	var half: float = w.w
	var yellow := kind == "wheel_65"
	var rim := MeshKit.mat(Color(0.95, 0.72, 0.06) if yellow else Color(0.92, 0.92, 0.9), 0.45)
	var rubber := MeshKit.mat(Color(0.055, 0.055, 0.06), 0.85)
	var hub := r * (0.76 if yellow else 0.62)
	var tyre := TorusMesh.new()
	tyre.inner_radius = hub * 0.97
	tyre.outer_radius = r
	tyre.rings = 40
	tyre.ring_segments = 14
	var t := MeshKit.add(n, tyre, rubber, Vector3.ZERO, Vector3(0, 0, 90))
	t.scale = Vector3(1, half * 2 / (r - hub * 0.97), 1)
	for k in 20:  # its tread, which also shows that it turns
		var a := TAU * k / 20
		MeshKit.box(n, Vector3(half * 1.3, 1.6 * MM, 3.4 * MM), rubber, Vector3(0, cos(a), sin(a)) * (r - 0.5 * MM), Vector3(rad_to_deg(a), 0, 0))
	MeshKit.cyl(n, hub, half * 1.5, rim, Vector3.ZERO, Vector3(0, 0, 90), -1, 32)
	for k in 5:
		var a := TAU * k / 5
		for s in [-1, 1]:
			MeshKit.cyl(n, hub * 0.24, 0.6 * MM, MeshKit.mat(Color(0.1, 0.1, 0.11), 0.8), Vector3(s * half * 0.76, cos(a) * hub * 0.6, sin(a) * hub * 0.6), Vector3(0, 0, 90), -1, 14)
	MeshKit.cyl(n, 4.5 * MM, half * 1.8, _dark(), Vector3.ZERO, Vector3(0, 0, 90))


## Two blades, thick and steep near the middle, and the disc they become when they spin.
static func _prop(n: Node3D, i: Dictionary) -> void:
	var grey := MeshKit.mat(Color(0.09, 0.095, 0.1), 0.35)
	var blades := Node3D.new()
	blades.name = "blades"
	n.add_child(blades)
	const STEPS := 14
	var r: float = i.d / 2
	for side in 2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for k in STEPS + 1:
			var f := float(k) / STEPS
			var at := lerpf(0.05, 1.0, f) * r
			var wide := r * 0.2 * (0.45 + 1.4 * f - 1.35 * f * f) * (1.0 if k < STEPS else 0.5)
			var steep: float = minf(atan(i.pitch / (TAU * at)), 0.62) * i.hand
			var way := Vector3(0, -sin(steep), cos(steep))  # across the blade
			var out := Vector3(at, 0, 0)
			var up := Vector3(0, cos(steep), sin(steep)) * lerpf(1.6, 0.5, f) * MM
			for v in [out - way * wide * 0.4, out + up, out + way * wide * 0.6, out - up * 0.4]:
				st.add_vertex(v)
		for k in STEPS:
			for q in 4:
				var a := k * 4 + q
				var b := k * 4 + (q + 1) % 4
				for v in [a, b, a + 4, b, b + 4, a + 4]:
					st.add_index(v)
		for v in [0, 1, 2, 0, 2, 3]:
			st.add_index(STEPS * 4 + v)
		st.generate_normals()
		var m := MeshKit.add(blades, st.commit(), grey, Vector3.ZERO, Vector3(0, side * 180, 0))
		(m.material_override as StandardMaterial3D).cull_mode = BaseMaterial3D.CULL_DISABLED
	MeshKit.cyl(n, 6.5 * MM, 8 * MM, grey)
	MeshKit.cyl(n, 4 * MM, 7 * MM, _alu(), Vector3(0, 7, 0) * MM, Vector3.ZERO, 2.5 * MM)
	var disc := MeshKit.cyl(n, r, 1.5 * MM, _haze(), Vector3.ZERO, Vector3.ZERO, -1, 48)
	disc.name = "disc"
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.visible = false


static func _haze() -> Material:
	var m := MeshKit.mat(Color(0.16, 0.17, 0.18, 0.2), 0.6)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


## A propeller at `speed` radians a second, as the eye sees it.
static func blur(n: Node3D, speed: float) -> void:
	var fast := speed > 70.0
	n.find_child("disc", true, false).visible = fast
	n.find_child("blades", true, false).visible = not fast


## A dark spot for each hole that opens to the outside.
static func _dots(n: Node3D, holes: Array, r: float) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var c := CylinderMesh.new()
	c.top_radius = r * MM
	c.bottom_radius = r * MM
	c.height = 0.12 * MM
	c.radial_segments = 10
	c.rings = 0
	mm.mesh = c
	mm.instance_count = holes.size()
	for i in holes.size():
		var out: Vector3 = holes[i].out
		var turn := Basis() if absf(out.y) > 0.9 else Basis(Quaternion(Vector3.UP, out))
		mm.set_instance_transform(i, Transform3D(turn, holes[i].at))
	var m := MultiMeshInstance3D.new()
	m.multimesh = mm
	m.material_override = MeshKit.mat(Color(0.05, 0.045, 0.04), 0.95)
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(m)


## The head of a screw, a drop of glue or a strap. Null when there is nothing to see.
static func joint(n: Node3D, j: Dictionary, a: Dictionary, b: Dictionary) -> Node3D:
	if j.how == "press" or a.is_empty() or b.is_empty():
		return null
	var j_node := Node3D.new()
	n.add_child(j_node)
	if j.how == "screw":
		# The head sits behind the thinner of the two.
		var deep := func(p: Dictionary) -> float:
			for h in Framing.holes(p):
				if (p.at * h.at).distance_to(j.at) < Framing.MEET:
					return h.deep if h.deep > 0.0 else 1.0
			return 1.0
		var da: float = deep.call(a)
		var db: float = deep.call(b)
		var out: Vector3 = -j.out if da <= db else j.out
		if minf(da, db) < 1.0:
			var turn := Basis(Quaternion(Vector3.UP, out)) if absf(out.y) < 0.99 else Basis()
			j_node.transform = Transform3D(turn, j.at + out * (minf(da, db) + 0.0008))
			MeshKit.cyl(j_node, 2.6 * MM, 1.7 * MM, MeshKit.mat(Color(0.82, 0.83, 0.85), 0.25, 0.95), Vector3.ZERO, Vector3.ZERO, -1, 14)
			MeshKit.cyl(j_node, 1.3 * MM, 1.8 * MM, MeshKit.mat(Color(0.08, 0.08, 0.09), 0.8), Vector3.ZERO, Vector3.ZERO, -1, 6)
	elif j.how == "glue":
		j_node.position = j.at
		MeshKit.ball(j_node, 5 * MM, MeshKit.mat(Color(0.95, 0.93, 0.85, 0.8), 0.25), Vector3.ZERO, 0.35)
	else:
		# Around the box of what it holds, in the middle.
		var i := Framing.of(b)
		if b.kind != "board":
			j_node.transform = b.at * Transform3D(Basis(), Framing.middle(b))
			var red := MeshKit.mat(Color(0.75, 0.1, 0.09), 0.8)
			var s: Vector3 = i.size
			for y in [-1, 1]:
				MeshKit.box(j_node, Vector3(s.x + 1.6 * MM, 0.8 * MM, 10 * MM), red, Vector3(0, y * (s.y / 2 + 0.4 * MM), 0))
			for x in [-1, 1]:
				MeshKit.box(j_node, Vector3(0.8 * MM, s.y, 10 * MM), red, Vector3(x * (s.x / 2 + 0.4 * MM), 0, 0))
	return j_node


## The rod from a servo's horn to what it moves.
static func rod(n: Node3D, p: Dictionary, servo: Dictionary) -> Node3D:
	var from: Vector3 = servo.at * (Vector3(5.5, 29, -12) * MM)
	var to: Vector3 = p.at * (Framing.of(p).horn if Framing.of(p).has("horn") else Vector3(0, -4, 16) * MM if p.kind == "steer" else Vector3(0, 4, 12) * MM)
	var r := Node3D.new()
	n.add_child(r)
	MeshKit.add(r, MeshKit.tube(PackedVector3Array([from, from.lerp(to, 0.5), to]), 0.9 * MM, 6), _alu())
	for at in [from, to]:
		MeshKit.ball(r, 2.2 * MM, _dark(), at)
	return r


## Something from the shop's shelf, for its picture.
static func goods(n: Node3D, what: String) -> void:
	if what in BODIES:
		DriveParts.body(n, what)
	elif what in ["transmitter", "base_station"]:
		var t: Carryable = Transmitter.new() if what == "transmitter" else BaseStation.new()
		for c in t.get_children():
			if not c is CollisionShape3D:
				t.remove_child(c)
				n.add_child(c)
		t.free()
	elif Contraptions.GOODS.has(what):
		Contraptions.picture(n, what)
	elif what == "charger":
		_charger(n)
	elif Vehicles.GOODS.has(what):
		_vehicle(n, Vehicles.GOODS[what].plan)
	else:
		_whole(n, what)


## A piece with all that moves on it.
static func _whole(n: Node3D, kind: String) -> void:
	piece(n, {"kind": kind})
	var i := Framing.of({"kind": kind})
	for w in i.get("wings", []):
		if w.has("way"):
			flap(n, w)
	if i.has("turns") and not i.has("wings"):
		moving(n, {"kind": kind})


static func _vehicle(n: Node3D, which: String) -> void:
	var p := ReadyMade.plan(which)
	for q in p.pieces:
		var m := Node3D.new()
		m.position = q[1] * MM
		m.basis = Basis.from_euler(q[2] * PI / 180.0)
		n.add_child(m)
		if Framing.KINDS[q[0]].get("part", false):
			DriveParts.body(m, q[0])
		else:
			_whole(m, q[0])
	var b := Node3D.new()
	b.position = p.at * MM
	b.rotation_degrees.y = p.turn
	n.add_child(b)
	var cols: int = ProtoBoard.SIZES[p.size].cols
	MeshKit.box(b, Vector3(cols * Parts.P + 0.008, 0.0095, 0.045), MeshKit.mat(Color(0.93, 0.93, 0.91), 0.6), Vector3(0, 0.006, 0))
	for d in p.parts:
		if not d.kind in BODIES:
			var m := Parts.build(d)
			m.position = Vector3((d.c - (cols - 1) / 2.0) * Parts.P, 0.0108, (d.y - 8.5) * Parts.P)
			b.add_child(m)


static func _charger(n: Node3D) -> void:
	MeshKit.slab(n, Vector3(76, 24, 48) * MM, 4 * MM, _dark(), Vector3.ZERO)
	MeshKit.label(n, "2S 3S\nCHARGER", Vector3(-12, 24.3, 0) * MM, 8.0, Color(0.95, 0.95, 0.95))
	for i in 3:
		MeshKit.ball(n, 2.2 * MM, MeshKit.mat([Color(0.1, 0.8, 0.2), Color(0.95, 0.6, 0.1), Color(0.8, 0.1, 0.08)][i], 0.3), Vector3(26, 24, (i - 1) * 9) * MM)
	MeshKit.add(n, MeshKit.tube(PackedVector3Array([Vector3(36, 10, 0) * MM, Vector3(60, 14, 8) * MM, Vector3(84, 3, 24) * MM]), 2 * MM, 6), _dark())
