class_name Furniture
extends Carryable
## Tables, benches, chairs and shelves. In the hands they stay upright and show where they would
## stand. Whatever stands on them comes along.

const FROM := 0.1  ## anything lower stands on the ground, not on the furniture

var model := "table_fold"
var turn := 0.0  ## turned by the player while it is carried
var goal := Transform3D.IDENTITY  ## where it would stand if put down now
var trouble := ""  ## why it can't be put down there
var lit := false

var _riders := {}  ## what stands on it while it is carried, and where on it
var _foot: AABB
var _light: SpotLight3D
var _bulb: MeshInstance3D
var _parts: Array[Node]
var _tint := ""


func _init(which := "table_fold") -> void:
	super()
	model = which
	var m: Dictionary = Goods.FURNITURE[model]
	title = m.name.to_lower()
	mass = m.mass


func _ready() -> void:
	_foot = AABB()
	for s in build(self, model):
		add_shape(s[0], s[1])
		_foot = _foot.merge(AABB(s[1] - s[0] / 2, s[0]))
	_parts = find_children("*", "GeometryInstance3D", true, false)
	if model == "light_work":
		_bulb = find_child("bulb", true, false)
		_light = SpotLight3D.new()
		_light.spot_angle = 52.0
		_light.spot_range = 9.0
		_light.light_energy = 3.0
		_light.light_color = Color(1.0, 0.95, 0.85)
		_light.shadow_enabled = true
		_light.position = Vector3(0, 1.5, 0.1)
		_light.rotation_degrees = Vector3(-28, 180, 0)
		_light.visible = false
		add_child(_light)


# ---- using it

## Where one can sit: the middle of the seat, which way one looks (NAN: whichever way one likes), and
## where one stands up.
func seats() -> Array:
	match model:
		"table_picnic":
			var out := []
			for x in [-0.45, 0.45]:
				out.append([Vector3(x, 0.45, 0.68), 0.0, Vector3(x, 0, 1.15)])
				out.append([Vector3(x, 0.45, -0.68), PI, Vector3(x, 0, -1.15)])
			return out
		"bench_garden":
			return [[Vector3(-0.38, 0.44, 0.0), PI, Vector3(-0.38, 0, 0.62)], [Vector3(0.38, 0.44, 0.0), PI, Vector3(0.38, 0, 0.62)]]
		"stool":
			return [[Vector3(0, 0.62, 0), NAN, Vector3(0, 0, 0.5)]]
		"chair_camp":
			return [[Vector3(0, 0.42, 0), PI, Vector3(0, 0, 0.62)]]
	return []


func use_hint() -> String:
	if model == "light_work":
		return "switch it off" if lit else "switch it on"
	return "sit down" if not seats().is_empty() else ""


func use(main: Node) -> void:
	if model == "light_work":
		shine(not lit)
		Sounds.play("click", global_position)
	elif not seats().is_empty():
		main.player.sit(self)


func shine(on: bool) -> void:
	lit = on
	_light.visible = on
	_bulb.material_override = MeshKit.mat(Color(1.0, 0.95, 0.85), 0.3, 0.0, 5.0) if on else MeshKit.mat(Color(0.8, 0.8, 0.78), 0.3)
	Game.lamps.erase(self)
	if on:
		Game.lamps.append(self)


func _exit_tree() -> void:
	Game.lamps.erase(self)


# ---- moving it

func pick_up() -> void:
	_riders.clear()
	var room := _foot.grow(0.04)
	for c in get_tree().get_nodes_in_group("carryable"):
		if c == self or c.held or c.get_parent() != get_parent() or c.collision_layer == 0:
			continue
		var at: Vector3 = to_local(c.global_position)
		if at.y > FROM and at.y < _foot.end.y + 0.8 and room.has_point(Vector3(at.x, 0.05, at.z)):
			_riders[c] = global_transform.affine_inverse() * c.global_transform
			c.freeze = true
			c.collision_layer = 0
	turn = 0.0
	goal = global_transform
	super()


## Works out where it would stand for somebody looking along `look` from `eye`, and whether it can.
func aim(eye: Vector3, look: Vector3, yaw: float) -> void:
	var space := get_world_3d().direct_space_state
	var flat := Vector3(look.x, 0, look.z).normalized()
	var near := maxf(_foot.size.z, 0.5) / 2 + 0.55
	var hit := _ray(space, eye, eye + look * 5.0)
	var at: Vector3 = hit.position if hit else eye + look * 5.0
	if hit and hit.normal.y < 0.7:  # a wall: stand in front of it
		at += Vector3(hit.normal.x, 0, hit.normal.z).normalized() * (_foot.size.z / 2 + 0.03)
	var away := Vector3(at.x - eye.x, 0, at.z - eye.z)
	var far := clampf(away.dot(flat), near, 3.6)
	if absf(away.dot(flat) - far) > 0.001:
		at = eye + flat * far
	# Down to whatever is there: the grass, a floor, another table.
	var top := minf(eye.y, at.y + 0.1) if hit else eye.y
	var low := _ray(space, Vector3(at.x, top, at.z), Vector3(at.x, -1.0, at.z))
	at.y = low.position.y if low else 0.0
	goal = Transform3D(Basis(Vector3.UP, yaw + turn), at)
	trouble = _trouble(space, eye)


func _ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3) -> Dictionary:
	return space.intersect_ray(PhysicsRayQueryParameters3D.create(from, to, 1, [get_rid()]))


func _trouble(space: PhysicsDirectSpaceState3D, eye: Vector3) -> String:
	var pad := World.PAD_AT - goal.origin
	if Vector2(pad.x, pad.z).length() < 1.0 + maxf(_foot.size.x, _foot.size.z) / 2:
		return "The launch pad has to stay free."
	var me := goal.affine_inverse() * eye
	if _foot.grow(0.26).has_point(Vector3(me.x, 0.2, me.z)):
		return "You are standing in the way."
	for c in get_children():
		if c is CollisionShape3D:
			var q := PhysicsShapeQueryParameters3D.new()
			q.shape = c.shape
			q.transform = goal.translated(Vector3(0, 0.012, 0)) * c.transform
			q.collision_mask = 1
			q.margin = 0.0
			q.exclude = [get_rid()]
			if not space.intersect_shape(q, 1).is_empty():
				return "There is no room for it there."
	return ""


## Glides to where it would stand, with everything on it.
func follow(delta: float) -> void:
	global_transform = global_transform.interpolate_with(goal, 1.0 - exp(-delta * 16.0))
	_move_riders()
	_show("no" if trouble else "yes")


func _move_riders() -> void:
	for c in _riders:
		if is_instance_valid(c):
			c.global_transform = global_transform * _riders[c]


func put_down(at: Vector3, yaw: float) -> void:
	super(at, yaw)
	_move_riders()
	for c in _riders:
		if is_instance_valid(c):
			c.collision_layer = 3
	_riders.clear()
	_show("")


## A see-through colour over all of it: green where it can stand, red where it can't.
func _show(what: String) -> void:
	if what == _tint:
		return
	_tint = what
	var m: Material = null
	if what != "":
		m = MeshKit.mat(Color(0.3, 1.0, 0.45, 0.16) if what == "yes" else Color(1.0, 0.15, 0.1, 0.4), 1.0)
	for p in _parts:
		p.material_overlay = m


# ---- models

const PINE := {"plank": 0.14, "light_tone": Color(0.78, 0.60, 0.38), "dark_tone": Color(0.55, 0.38, 0.21)}
const OAK := {"plank": 0.3, "light_tone": Color(0.50, 0.33, 0.19), "dark_tone": Color(0.30, 0.18, 0.10)}


## Builds it standing on y = 0 with its front towards +z. Returns its solid boxes, as [size, middle].
static func build(n: Node3D, which: String) -> Array:
	match which:
		"table_fold": return _table_fold(n)
		"table_picnic": return _table_picnic(n)
		"bench_work": return _bench_work(n)
		"bench_steel": return _bench_steel(n)
		"bench_garden": return _bench_garden(n)
		"stool": return _stool(n)
		"chair_camp": return _chair_camp(n)
		"shelf_steel": return _shelf_steel(n)
		"parasol": return _parasol(n)
		"scope": return Oscilloscope.model_of(n)
		"printer": return Printer3D.model_of(n)
		"bench_rocket": return RocketBench.model_of(n)
		"shed": return Shed.model_of(n)
		"bench_long": return LongBench.model_of(n)
		"rack": return Rack.model_of(n)
		"router", "ap_mast", "repeater", "switch", "server": return NetGear.model_of(n, which)
	return _light_work(n)


static func _wood(look: Dictionary, along_x := true) -> ShaderMaterial:
	return MeshKit.shader_mat("res://shaders/wood.gdshader", look.merged({"along_x": along_x}, true))


static func _rod(n: Node3D, a: Vector3, b: Vector3, r: float, m: Material) -> void:
	MeshKit.add(n, MeshKit.tube(PackedVector3Array([a, b]), r, 10), m)


## Four solid legs and a top.
static func _table(size: Vector3, thick: float, leg: float) -> Array:
	var out := [[Vector3(size.x, thick, size.z), Vector3(0, size.y - thick / 2, 0)]]
	for x in [-1, 1]:
		for z in [-1, 1]:
			out.append([Vector3(leg, size.y - thick, leg), Vector3(x * (size.x / 2 - leg), (size.y - thick) / 2, z * (size.z / 2 - leg))])
	return out


static func _table_fold(n: Node3D) -> Array:
	var steel := MeshKit.mat(Color(0.35, 0.36, 0.38), 0.4, 0.7)
	MeshKit.slab(n, Vector3(1.22, 0.04, 0.61), 0.04, MeshKit.mat(Color(0.86, 0.86, 0.83), 0.55), Vector3(0, 0.70, 0))
	for x in [-0.44, 0.44]:
		var foot := PackedVector3Array([Vector3(x * 1.12, 0.012, -0.25), Vector3(x, 0.69, -0.23), Vector3(x, 0.69, 0.23), Vector3(x * 1.12, 0.012, 0.25)])
		MeshKit.add(n, MeshKit.tube(foot, 0.012, 10), steel)
		_rod(n, Vector3(x * 1.08, 0.2, -0.245), Vector3(x * 1.08, 0.2, 0.245), 0.009, steel)
		_rod(n, Vector3(x * 1.04, 0.42, 0), Vector3(x * 0.4, 0.69, 0), 0.008, steel)
	return _table(Vector3(1.22, 0.74, 0.61), 0.04, 0.05)


static func _table_picnic(n: Node3D) -> Array:
	var wood := _wood(PINE)
	var frame := _wood(PINE, false)
	for i in 5:
		MeshKit.box(n, Vector3(1.8, 0.035, 0.135), wood, Vector3(0, 0.7225, -0.29 + i * 0.145))
	for s in [-1, 1]:
		for i in 2:
			MeshKit.box(n, Vector3(1.8, 0.035, 0.125), wood, Vector3(0, 0.4325, s * (0.61 + i * 0.135)))
	for x in [-0.62, 0.62]:
		MeshKit.box(n, Vector3(0.04, 0.09, 0.68), frame, Vector3(x, 0.66, 0))
		MeshKit.box(n, Vector3(0.04, 0.09, 1.56), frame, Vector3(x, 0.37, 0))
		for s in [-1, 1]:
			MeshKit.box(n, Vector3(0.045, 0.80, 0.09), frame, Vector3(x + 0.043, 0.355, s * 0.43), Vector3(-s * 28, 0, 0))
	var out := [[Vector3(1.8, 0.04, 0.72), Vector3(0, 0.72, 0)], [Vector3(1.4, 0.09, 1.56), Vector3(0, 0.37, 0)]]
	for s in [-1, 1]:
		out.append([Vector3(1.8, 0.04, 0.27), Vector3(0, 0.43, s * 0.68)])
		for x in [-0.62, 0.62]:
			out.append([Vector3(0.09, 0.36, 0.2), Vector3(x, 0.19, s * 0.55)])
	return out


static func _bench_work(n: Node3D) -> Array:
	var wood := _wood(PINE)
	var frame := _wood(PINE, false)
	MeshKit.box(n, Vector3(1.8, 0.05, 0.70), wood, Vector3(0, 0.895, 0))
	for x in [-0.82, 0.82]:
		for z in [-0.28, 0.28]:
			MeshKit.box(n, Vector3(0.09, 0.87, 0.09), frame, Vector3(x, 0.435, z))
		MeshKit.box(n, Vector3(0.04, 0.09, 0.5), frame, Vector3(x, 0.24, 0))
	for z in [-0.31, 0.31]:
		MeshKit.box(n, Vector3(1.64, 0.09, 0.03), wood, Vector3(0, 0.82, z))
		MeshKit.box(n, Vector3(1.64, 0.07, 0.03), wood, Vector3(0, 0.245, z))
	MeshKit.box(n, Vector3(1.62, 0.022, 0.62), wood, Vector3(0, 0.289, 0))
	return _table(Vector3(1.8, 0.92, 0.70), 0.05, 0.09) + [[Vector3(1.66, 0.05, 0.62), Vector3(0, 0.275, 0)]]


static func _bench_steel(n: Node3D) -> Array:
	var blue := MeshKit.mat(Color(0.10, 0.22, 0.42), 0.4, 0.4)
	var grey := MeshKit.mat(Color(0.60, 0.62, 0.65), 0.4, 0.6)
	MeshKit.box(n, Vector3(2.0, 0.045, 0.75), _wood({"plank": 0.06, "gloss": 0.35, "light_tone": Color(0.80, 0.63, 0.42), "dark_tone": Color(0.60, 0.42, 0.25)}), Vector3(0, 0.8975, 0))
	for x in [-0.95, 0.95]:
		for z in [-0.32, 0.32]:
			MeshKit.box(n, Vector3(0.06, 0.875, 0.06), blue, Vector3(x, 0.4375, z))
		MeshKit.box(n, Vector3(0.04, 0.05, 0.6), blue, Vector3(x, 0.16, 0))
	for z in [-0.32, 0.32]:
		MeshKit.box(n, Vector3(1.86, 0.06, 0.035), blue, Vector3(0, 0.84, z))
	MeshKit.box(n, Vector3(1.86, 0.02, 0.62), grey, Vector3(0, 0.18, 0))
	# The drawers, and a pegboard with a few things on it.
	MeshKit.box(n, Vector3(0.52, 0.62, 0.62), blue, Vector3(0.64, 0.50, 0.0))
	for i in 4:
		MeshKit.box(n, Vector3(0.49, 0.135, 0.02), grey, Vector3(0.64, 0.27 + i * 0.15, 0.315))
		MeshKit.box(n, Vector3(0.2, 0.014, 0.02), MeshKit.mat(Color(0.1, 0.1, 0.11), 0.4), Vector3(0.64, 0.31 + i * 0.15, 0.33))
	for x in [-0.95, 0.95]:
		MeshKit.box(n, Vector3(0.05, 0.62, 0.03), blue, Vector3(x, 1.23, -0.355))
	MeshKit.box(n, Vector3(1.9, 0.55, 0.012), grey, Vector3(0, 1.24, -0.355))
	var hole := MeshKit.mat(Color(0.12, 0.13, 0.14), 1.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = BoxMesh.new()
	mm.mesh.size = Vector3(0.008, 0.008, 0.002)
	mm.instance_count = 31 * 8
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(-0.9 + (i % 31) * 0.06, 1.03 + (i / 31) * 0.06, -0.349)))
	var holes := MultiMeshInstance3D.new()
	holes.multimesh = mm
	holes.material_override = hole
	n.add_child(holes)
	return _table(Vector3(2.0, 0.92, 0.75), 0.05, 0.06) + [[Vector3(0.52, 0.62, 0.62), Vector3(0.64, 0.5, 0)], [Vector3(1.86, 0.02, 0.62), Vector3(0, 0.18, 0)], [Vector3(1.95, 0.6, 0.03), Vector3(0, 1.22, -0.355)]]


static func _bench_garden(n: Node3D) -> Array:
	var wood := _wood(OAK)
	var iron := MeshKit.mat(Color(0.07, 0.08, 0.08), 0.5, 0.5)
	for i in 5:
		MeshKit.box(n, Vector3(1.5, 0.028, 0.078), wood, Vector3(0, 0.426, -0.17 + i * 0.092))
	for i in 4:
		MeshKit.box(n, Vector3(1.5, 0.07, 0.024), wood, Vector3(0, 0.53 + i * 0.09, -0.235 - i * 0.02), Vector3(-12, 0, 0))
	for x in [-0.70, 0.70]:
		for way in [
			[Vector3(x, 0.01, 0.24), Vector3(x, 0.2, 0.2), Vector3(x, 0.40, 0.22), Vector3(x, 0.40, -0.2), Vector3(x, 0.2, -0.2), Vector3(x, 0.01, -0.27)],
			[Vector3(x, 0.40, -0.2), Vector3(x, 0.62, -0.27), Vector3(x, 0.86, -0.32)],
			[Vector3(x, 0.40, 0.22), Vector3(x, 0.64, 0.2), Vector3(x, 0.65, 0.0), Vector3(x, 0.62, -0.26)],
		]:
			MeshKit.add(n, MeshKit.tube(PackedVector3Array(way), 0.014, 10), iron)
	return [[Vector3(1.5, 0.05, 0.48), Vector3(0, 0.415, 0.0)], [Vector3(1.5, 0.42, 0.08), Vector3(0, 0.66, -0.27)], [Vector3(1.42, 0.39, 0.4), Vector3(0, 0.195, 0)]]


static func _stool(n: Node3D) -> Array:
	var steel := MeshKit.mat(Color(0.12, 0.12, 0.13), 0.4, 0.6)
	MeshKit.cyl(n, 0.17, 0.035, _wood(OAK), Vector3(0, 0.6025, 0))
	for i in 4:
		var a := PI / 4 + i * PI / 2
		var out := Vector3(cos(a), 0, sin(a))
		_rod(n, out * 0.11 + Vector3(0, 0.585, 0), out * 0.20 + Vector3(0, 0.008, 0), 0.011, steel)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.158
	ring.outer_radius = 0.176
	MeshKit.add(n, ring, steel, Vector3(0, 0.22, 0))
	return [[Vector3(0.34, 0.62, 0.34), Vector3(0, 0.31, 0)]]


static func _chair_camp(n: Node3D) -> Array:
	var steel := MeshKit.mat(Color(0.62, 0.64, 0.66), 0.35, 0.8)
	var cloth := MeshKit.mat(Color(0.12, 0.32, 0.22), 0.95)
	MeshKit.box(n, Vector3(0.50, 0.012, 0.46), cloth, Vector3(0, 0.415, 0.0), Vector3(-4, 0, 0))
	MeshKit.box(n, Vector3(0.50, 0.50, 0.012), cloth, Vector3(0, 0.68, -0.27), Vector3(-14, 0, 0))
	for x in [-0.27, 0.27]:
		_rod(n, Vector3(x, 0.008, 0.25), Vector3(x, 0.60, -0.24), 0.011, steel)
		_rod(n, Vector3(x, 0.008, -0.27), Vector3(x, 0.62, 0.22), 0.011, steel)
		_rod(n, Vector3(x, 0.42, -0.2), Vector3(x, 0.94, -0.34), 0.011, steel)
		MeshKit.box(n, Vector3(0.05, 0.02, 0.46), MeshKit.mat(Color(0.08, 0.08, 0.09), 0.7), Vector3(x, 0.63, -0.01))
	return [[Vector3(0.56, 0.42, 0.5), Vector3(0, 0.21, 0)], [Vector3(0.54, 0.52, 0.12), Vector3(0, 0.68, -0.28)]]


static func _shelf_steel(n: Node3D) -> Array:
	var steel := MeshKit.mat(Color(0.32, 0.34, 0.37), 0.45, 0.6)
	var out := []
	for x in [-0.435, 0.435]:
		for z in [-0.185, 0.185]:
			MeshKit.box(n, Vector3(0.03, 1.8, 0.03), steel, Vector3(x, 0.9, z))
			out.append([Vector3(0.03, 1.8, 0.03), Vector3(x, 0.9, z)])
	for y in [0.14, 0.68, 1.22, 1.76]:
		MeshKit.box(n, Vector3(0.9, 0.028, 0.4), steel, Vector3(0, y, 0))
		out.append([Vector3(0.9, 0.028, 0.4), Vector3(0, y, 0)])
	return out


static func _parasol(n: Node3D) -> Array:
	var pole := MeshKit.mat(Color(0.88, 0.88, 0.86), 0.4, 0.3)
	MeshKit.cyl(n, 0.25, 0.07, MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": Color(0.45, 0.45, 0.44)}), Vector3(0, 0.035, 0))
	MeshKit.cyl(n, 0.02, 2.3, pole, Vector3(0, 1.2, 0), Vector3.ZERO, -1, 14)
	# Eight panels of cloth, every other one white.
	for k in 2:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in range(k, 8, 2):
			var a := Vector3(cos(TAU * i / 8), 0, sin(TAU * i / 8)) * 1.3 + Vector3(0, 1.98, 0)
			var b := Vector3(cos(TAU * (i + 1) / 8), 0, sin(TAU * (i + 1) / 8)) * 1.3 + Vector3(0, 1.98, 0)
			var tip := Vector3(0, 2.36, 0)
			var hem := Vector3(0, -0.13, 0)
			for v in [tip, a, b, a, a + hem, b, b, a + hem, b + hem]:
				st.add_vertex(v)
		st.generate_normals()
		var cloth := StandardMaterial3D.new()
		cloth.albedo_color = Color(0.86, 0.22, 0.12) if k == 0 else Color(0.93, 0.91, 0.86)
		cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
		cloth.roughness = 0.95
		cloth.backlight_enabled = true
		cloth.backlight = Color(0.25, 0.16, 0.12)
		MeshKit.add(n, st.commit(), cloth)
	for i in 8:
		_rod(n, Vector3(0, 2.32, 0), Vector3(cos(TAU * i / 8) * 1.29, 1.975, sin(TAU * i / 8) * 1.29), 0.005, pole)
	MeshKit.ball(n, 0.03, pole, Vector3(0, 2.38, 0))
	return [[Vector3(0.44, 0.07, 0.44), Vector3(0, 0.035, 0)], [Vector3(0.05, 1.9, 0.05), Vector3(0, 1.0, 0)]]


static func _light_work(n: Node3D) -> Array:
	var steel := MeshKit.mat(Color(0.12, 0.12, 0.13), 0.4, 0.5)
	var yellow := MeshKit.mat(Color(0.95, 0.68, 0.05), 0.45)
	for i in 3:
		var a := PI / 2 + i * TAU / 3
		_rod(n, Vector3(0, 0.62, 0), Vector3(cos(a) * 0.36, 0.01, sin(a) * 0.36), 0.011, steel)
	_rod(n, Vector3(0, 0.4, 0), Vector3(0, 1.45, 0), 0.013, steel)
	var head := Node3D.new()
	head.position = Vector3(0, 1.5, 0.02)
	head.rotation_degrees.x = 22
	n.add_child(head)
	MeshKit.box(head, Vector3(0.30, 0.21, 0.05), yellow)
	MeshKit.box(head, Vector3(0.26, 0.17, 0.01), MeshKit.mat(Color(0.8, 0.8, 0.78), 0.3), Vector3(0, 0, 0.026)).name = "bulb"
	for i in 5:
		MeshKit.box(head, Vector3(0.27, 0.008, 0.02), steel, Vector3(0, -0.08 + i * 0.04, -0.034))
	return [[Vector3(0.5, 0.05, 0.5), Vector3(0, 0.05, 0)], [Vector3(0.3, 1.6, 0.12), Vector3(0, 0.82, 0)]]
