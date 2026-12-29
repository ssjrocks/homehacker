class_name World
extends Node3D
## The garage, the garden and the field behind them. South, through the garage door, is +Z.

const BENCH_TOP := 0.92
const BENCH_AT := Vector3(-0.2, 0, -2.55)
const PAD_AT := Vector3(0, 0, 22)
const LAUNCHER_AT := Vector3(-5.5, 0, 16.5)
const ROUTER_AT := Vector3(1.35, 2.16, -2.92)
const DOOR_AT := Vector3(5.3, 0, 2.75)  ## the foot of the house's front door
const HOUSE := AABB(Vector3(3.8, 0, -4.68), Vector3(7, 8, 7.4))  ## what the house takes up

var sun := DirectionalLight3D.new()
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.seed = 41
	Network.walls.clear()
	_sky()
	_ground()
	_garage()
	_bench()
	_clutter()
	_launch_site()
	_trees()
	_neighbours()
	_house()


var env := Environment.new()
var _strips: Array[Node3D] = []
var _probe := ReflectionProbe.new()
var _tube: MeshInstance3D
var _rail := Node3D.new()
var _sock: Array[MeshInstance3D] = []
var _sock_at := Vector3.ZERO
var _sock_wind := Vector3.ZERO
var _blades := MeshKit.shader_mat("res://shaders/blades.gdshader")


func _sky() -> void:
	sun.rotation_degrees = Vector3(-38, 24, 0)
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.9
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	sun.light_angular_distance = 0.5
	add_child(sun)
	var sky := Sky.new()
	sky.sky_material = MeshKit.shader_mat("res://shaders/sky.gdshader")
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.15
	env.ssao_enabled = true
	env.ssao_radius = 0.6
	env.ssao_intensity = 1.6
	env.glow_enabled = true
	env.glow_intensity = 0.5
	env.glow_bloom = 0.03
	env.glow_hdr_threshold = 1.4
	env.fog_enabled = true
	env.fog_light_color = Color(0.66, 0.74, 0.82)
	env.fog_density = 0.0009
	env.fog_sky_affect = 0.0
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)


func _ground() -> void:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = WorldBoundaryShape3D.new()
	b.add_child(c)
	add_child(b)
	var plane := PlaneMesh.new()
	plane.size = Vector2(1600, 1600)
	MeshKit.add(self, plane, MeshKit.shader_mat("res://shaders/ground.gdshader"), Vector3(0, -0.012, 0))
	# Drive and floor.
	MeshKit.box(self, Vector3(3.6, 0.02, 12.2), MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": Color(0.5, 0.49, 0.46), "joints": 1.8}), Vector3(0, -0.008, 9.1))
	MeshKit.box(self, Vector3(7.4, 0.02, 6.4), MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": Color(0.36, 0.36, 0.36)}), Vector3(0, -0.006, 0))
	# Grass blades around the camera.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 5:
		var a := k * 2.4
		var side := Vector3(cos(a), 0, sin(a)) * 0.016
		var foot := Vector3(cos(a * 1.7), 0, sin(a * 1.7)) * 0.05 * k * 0.5
		var lean := Vector3(cos(a + 1.0), 0, sin(a + 1.0)) * 0.05
		for v in [foot - side, foot + side, foot + lean + Vector3.UP]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = st.commit()
	mm.instance_count = 130000
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(_rng.randf_range(-17, 17), 0, _rng.randf_range(-17, 17))))
	var g := MultiMeshInstance3D.new()
	g.multimesh = mm
	g.material_override = _blades
	g.custom_aabb = AABB(Vector3(-2000, -10, -2000), Vector3(4000, 20, 4000))
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(g)


## `takes` is how much a radio signal loses in it, in dB.
func _wall(size: Vector3, pos: Vector3, material: Material, takes := 4.0) -> void:
	Network.walls.append([AABB(pos - size / 2, size), takes])
	MeshKit.box(self, size, material, pos)
	MeshKit.solid(self, size, pos)


## Something solid without any grip. What comes down on a roof slides off, for nobody gets up there to fetch it.
func _slippery(parent: Node3D, shape: ConvexPolygonShape3D, pos := Vector3.ZERO, rot := Vector3.ZERO) -> void:
	var b := MeshKit.solid(parent, Vector3.ONE, pos, rot)
	(b.get_child(0) as CollisionShape3D).shape = shape
	b.physics_material_override = PhysicsMaterial.new()
	b.physics_material_override.friction = 0.0


## A pitched roof, `size.y` high, with its ridge along z.
func _roof(parent: Node3D, size: Vector3, pos: Vector3, rot := Vector3.ZERO) -> void:
	var p := PrismMesh.new()
	p.size = size
	_slippery(parent, p.create_convex_shape(), pos, rot)


func _garage() -> void:
	var plaster := MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": Color(0.70, 0.69, 0.64)})
	var brick := MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": Color(0.50, 0.25, 0.18), "bricks": true})
	var t := 0.14
	# Inner skin and outer skin, so each side has its own look.
	for skin in [[plaster, 0.0], [brick, t]]:
		var m: Material = skin[0]
		var o: float = skin[1]
		_wall(Vector3(7.0 + 2 * t + 2 * o, 2.9, t), Vector3(0, 1.45, -3.0 - t / 2 - o), m)
		_wall(Vector3(t, 2.9, 6.0), Vector3(3.5 + t / 2 + o, 1.45, 0), m)
		# West wall has a window.
		var x := -3.5 - t / 2 - o
		_wall(Vector3(t, 1.05, 6.0), Vector3(x, 0.525, 0), m)
		_wall(Vector3(t, 0.7, 6.0), Vector3(x, 2.55, 0), m)
		_wall(Vector3(t, 1.15, 2.3), Vector3(x, 1.625, -1.85), m)
		_wall(Vector3(t, 1.15, 1.9), Vector3(x, 1.625, 2.05), m)
		# Front, either side of and above the door.
		for s in [-1, 1]:
			_wall(Vector3(1.9 + t + o, 2.9, t), Vector3(s * (1.6 + (1.9 + t + o) / 2), 1.45, 3.0 + t / 2 + o), m)
		_wall(Vector3(3.2, 0.5, t), Vector3(0, 2.65, 3.0 + t / 2 + o), m)
	var white := MeshKit.mat(Color(0.85, 0.85, 0.83), 0.5)
	for y in [1.05, 2.2]:
		MeshKit.box(self, Vector3(0.36, 0.05, 1.86), white, Vector3(-3.62, y, 0.2))
	for z in [-0.7, 0.2, 1.1]:
		MeshKit.box(self, Vector3(0.06, 1.15, 0.05), white, Vector3(-3.62, 1.62, z))
	MeshKit.box(self, Vector3(0.008, 1.1, 1.8), MeshKit.mat(Color(0.8, 0.9, 0.95, 0.12), 0.05), Vector3(-3.62, 1.62, 0.2))
	# Roof: ceiling boards on joists, pitched tiles above.
	Network.walls.append([AABB(Vector3(-3.7, 3.0, -3.3), Vector3(7.4, 0.5, 6.6)), 5.0])
	MeshKit.box(self, Vector3(7.3, 0.04, 6.4), MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.2, "light_tone": Color(0.62, 0.52, 0.40), "dark_tone": Color(0.42, 0.33, 0.24)}), Vector3(0, 2.92, 0))
	for i in 6:
		MeshKit.box(self, Vector3(7.0, 0.16, 0.07), MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.3}), Vector3(0, 2.82, -2.6 + i * 1.04))
	var tiles := MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.28, "light_tone": Color(0.27, 0.22, 0.21), "dark_tone": Color(0.15, 0.12, 0.12), "gloss": 0.8})
	for s in [-1, 1]:
		MeshKit.box(self, Vector3(4.6, 0.08, 7.4), tiles, Vector3(s * 2.05, 3.62, 0), Vector3(0, 0, -s * 22))
	_roof(self, Vector3(7.63, 1.54, 7.4), Vector3(0, 3.72, 0))
	# Between this roof and the wall of the house runs a gutter, a little lower towards the drive.
	var gutter := ConvexPolygonShape3D.new()
	gutter.points = PackedVector3Array([
		Vector3(2.6, 3.44, -4.6), Vector3(3.85, 4.6, -4.6), Vector3(3.85, 2.96, -4.6),
		Vector3(3.7, 2.99, 3.0), Vector3(3.85, 3.15, 3.0), Vector3(3.85, 2.96, 3.0)])
	_slippery(self, gutter)
	for z in [-3.25, 3.25]:
		var gable := PrismMesh.new()
		gable.size = Vector3(7.6, 1.5, 0.1)
		MeshKit.add(self, gable, brick, Vector3(0, 3.65, z))
	# The rails of the door. The door itself is in contraptions/home.gd.
	var steel := MeshKit.mat(Color(0.75, 0.76, 0.78), 0.35, 0.8)
	for s in [-1, 1]:
		MeshKit.box(self, Vector3(0.04, 0.06, 2.6), steel, Vector3(s * 1.64, 2.5, 1.7))
		MeshKit.box(self, Vector3(0.05, 2.45, 0.05), steel, Vector3(s * 1.63, 1.22, 2.96))
	# Strip lights.
	for at in [Vector3(-0.2, 2.62, -2.1), Vector3(0.0, 2.62, 0.9)]:
		MeshKit.box(self, Vector3(1.3, 0.06, 0.13), MeshKit.mat(Color(0.9, 0.9, 0.9), 0.4), at + Vector3(0, 0.05, 0))
		_strips.append(MeshKit.cyl(self, 0.014, 1.2, MeshKit.mat(Color(1.0, 0.97, 0.9), 0.3, 0.0, 5.0), at, Vector3(0, 0, 90)))
		for dx in [-0.4, 0.4]:
			var l := SpotLight3D.new()
			l.position = at + Vector3(dx, -0.03, 0)
			l.rotation_degrees.x = -90
			l.spot_angle = 78.0
			l.spot_range = 5.0
			l.spot_attenuation = 0.8
			l.light_color = Color(1.0, 0.95, 0.86)
			l.light_energy = 1.05 if at.z < 0 else 0.75
			l.shadow_enabled = true
			l.light_size = 0.12
			add_child(l)
			_strips.append(l)
	var probe := _probe
	probe.position = Vector3(0, 1.45, 0)
	probe.size = Vector3(7.12, 3.02, 6.12)
	probe.blend_distance = 0.02
	probe.interior = true
	probe.box_projection = true
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = Color(0.62, 0.60, 0.56)
	probe.ambient_color_energy = 0.62
	add_child(probe)


## The strip lights, on or off.
func strips(on: bool) -> void:
	for l in _strips:
		if l is Light3D:
			l.visible = on
		else:
			l.material_override.emission_energy_multiplier = 5.0 if on else 0.0
	_probe.ambient_color_energy = 0.62 if on else 0.16


func _bench() -> void:
	var wood := MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.19, "gloss": 0.4})
	var frame := MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.3, "along_x": false, "light_tone": Color(0.72, 0.56, 0.36), "dark_tone": Color(0.52, 0.36, 0.2)})
	var at := BENCH_AT
	var top := Vector3(3.0, 0.045, 0.8)
	MeshKit.box(self, top, wood, at + Vector3(0, BENCH_TOP - 0.0225, 0))
	MeshKit.solid(self, Vector3(3.0, BENCH_TOP, 0.8), at + Vector3(0, BENCH_TOP / 2, 0))
	for x in [-1.42, 1.42]:
		for z in [-0.33, 0.33]:
			MeshKit.box(self, Vector3(0.09, BENCH_TOP - 0.045, 0.09), frame, at + Vector3(x, (BENCH_TOP - 0.045) / 2, z))
	MeshKit.box(self, Vector3(2.8, 0.1, 0.03), wood, at + Vector3(0, BENCH_TOP - 0.1, 0.36))
	MeshKit.box(self, Vector3(2.8, 0.03, 0.66), wood, at + Vector3(0, 0.22, 0))
	# Silicone work mat.
	MeshKit.slab(self, Vector3(0.62, 0.003, 0.42), 0.015, MeshKit.mat(Color(0.07, 0.24, 0.36), 0.75), at + Vector3(0.02, BENCH_TOP, 0.12))
	# Pegboard and tools.
	var peg := MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 2.0, "light_tone": Color(0.55, 0.40, 0.26), "dark_tone": Color(0.47, 0.33, 0.21), "gloss": 0.7})
	MeshKit.box(self, Vector3(2.6, 0.9, 0.012), peg, Vector3(at.x, 1.62, -2.985))
	var hole := MeshKit.mat(Color(0.05, 0.03, 0.02), 1.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var disc := CylinderMesh.new()
	disc.top_radius = 0.0035
	disc.bottom_radius = 0.0035
	disc.height = 0.001
	disc.radial_segments = 8
	mm.mesh = disc
	mm.instance_count = 50 * 17
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.RIGHT, PI / 2), Vector3(at.x - 1.225 + (i % 50) * 0.05, 1.22 + (i / 50) * 0.05, -2.9785)))
	var dots := MultiMeshInstance3D.new()
	dots.multimesh = mm
	dots.material_override = hole
	add_child(dots)
	_tools(Vector3(at.x, 1.62, -2.965))
	_iron(at + Vector3(1.0, BENCH_TOP, -0.16))
	_lamp(at + Vector3(-1.28, BENCH_TOP, -0.25))
	# Drawer cabinet for small parts.
	var cab := at + Vector3(0.55, BENCH_TOP, -0.28)
	MeshKit.box(self, Vector3(0.42, 0.26, 0.17), MeshKit.mat(Color(0.12, 0.14, 0.17), 0.5), cab + Vector3(0, 0.13, 0))
	for i in 20:
		var p := cab + Vector3(-0.16 + (i % 5) * 0.08, 0.04 + (i / 5) * 0.06, 0.086)
		MeshKit.box(self, Vector3(0.074, 0.053, 0.008), MeshKit.mat(Color(0.75, 0.85, 0.92, 0.55), 0.15), p)
		MeshKit.box(self, Vector3(0.022, 0.012, 0.008), MeshKit.mat(Color(0.92, 0.92, 0.9), 0.4), p + Vector3(0, -0.008, 0.007))


func _tools(at: Vector3) -> void:
	var steel := MeshKit.mat(Color(0.72, 0.73, 0.75), 0.28, 0.95)
	var colors := [Color(0.85, 0.15, 0.1), Color(0.95, 0.65, 0.05), Color(0.1, 0.35, 0.75), Color(0.08, 0.08, 0.09)]
	for i in 6:  # screwdrivers
		var x := -1.12 + i * 0.075
		var long := 0.17 - i * 0.012
		MeshKit.cyl(self, 0.012, 0.09, MeshKit.mat(colors[i % 3], 0.35), at + Vector3(x, 0.28, 0.012), Vector3.ZERO, 0.0095, 8)
		MeshKit.cyl(self, 0.0028, long, steel, at + Vector3(x, 0.235 - long / 2, 0.012), Vector3.ZERO, -1, 8)
	for i in 3:  # pliers
		var x := -0.55 + i * 0.14
		for s in [-1, 1]:
			MeshKit.cyl(self, 0.008, 0.12, MeshKit.mat(colors[(i + 1) % 3], 0.45), at + Vector3(x + s * 0.018, 0.12, 0.014), Vector3(0, 0, s * 9))
			MeshKit.box(self, Vector3(0.010, 0.055 + 0.015 * i, 0.010), steel, at + Vector3(x + s * 0.006, 0.21, 0.014), Vector3(0, 0, s * 4))
		MeshKit.cyl(self, 0.012, 0.012, steel, at + Vector3(x, 0.18, 0.016), Vector3(90, 0, 0))
	# Hammer, hacksaw, spanners.
	MeshKit.cyl(self, 0.013, 0.28, MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 1.0, "along_x": false}), at + Vector3(0.02, 0.15, 0.02))
	MeshKit.box(self, Vector3(0.11, 0.028, 0.028), steel, at + Vector3(0.02, 0.3, 0.02))
	for i in 7:
		var x := 0.72 + i * 0.065
		var long := 0.11 + i * 0.012
		MeshKit.box(self, Vector3(0.011, long, 0.005), steel, at + Vector3(x, 0.3 - long / 2, 0.01))
		for y in [0.3, 0.3 - long]:
			MeshKit.cyl(self, 0.012 + i * 0.0006, 0.006, steel, at + Vector3(x, y, 0.01), Vector3(90, 0, 0), -1, 6)
	# Coils of wire.
	for i in 4:
		var tor := TorusMesh.new()
		tor.inner_radius = 0.034
		tor.outer_radius = 0.052
		MeshKit.add(self, tor, MeshKit.mat([Color(0.8, 0.08, 0.06), Color(0.05, 0.05, 0.06), Color(0.95, 0.8, 0.1), Color(0.1, 0.35, 0.8)][i], 0.5), at + Vector3(0.24 + i * 0.12, 0.26, 0.022), Vector3(90, 0, 0))
	# Rolls of tape and solder on a rail below.
	for i in 5:
		var tor := TorusMesh.new()
		tor.inner_radius = 0.026
		tor.outer_radius = 0.045
		MeshKit.add(self, tor, MeshKit.mat([Color(0.65, 0.66, 0.68), Color(0.1, 0.1, 0.1), Color(0.75, 0.6, 0.2), Color(0.2, 0.5, 0.25), Color(0.85, 0.85, 0.85)][i], 0.5), at + Vector3(0.3 + i * 0.1, 0.0, 0.03), Vector3(0, 0, 90))
	MeshKit.cyl(self, 0.006, 0.55, steel, at + Vector3(0.5, 0.025, 0.03), Vector3(0, 0, 90))


func _iron(at: Vector3) -> void:
	var dark := MeshKit.mat(Color(0.10, 0.11, 0.12), 0.5)
	MeshKit.slab(self, Vector3(0.13, 0.1, 0.15), 0.012, dark, at)
	MeshKit.box(self, Vector3(0.075, 0.03, 0.002), MeshKit.mat(Color(0.02, 0.05, 0.03), 0.2), at + Vector3(0, 0.07, 0.076))
	MeshKit.label(self, "350", at + Vector3(0, 0.07, 0.078), 22.0, Color(0.3, 1.0, 0.4), Vector3.ZERO)
	MeshKit.cyl(self, 0.012, 0.012, MeshKit.mat(Color(0.8, 0.8, 0.8), 0.4), at + Vector3(0, 0.03, 0.08), Vector3(90, 0, 0))
	var stand := at + Vector3(0.17, 0, 0.02)
	MeshKit.slab(self, Vector3(0.09, 0.016, 0.13), 0.01, dark, stand)
	MeshKit.cyl(self, 0.024, 0.075, MeshKit.mat(Color(0.7, 0.7, 0.72), 0.35, 0.9), stand + Vector3(0, 0.055, -0.02), Vector3(-38, 0, 0), 0.03)
	MeshKit.cyl(self, 0.009, 0.12, MeshKit.mat(Color(0.12, 0.3, 0.75), 0.5), stand + Vector3(0, 0.115, 0.055), Vector3(52, 0, 0))
	MeshKit.ball(self, 0.02, MeshKit.mat(Color(0.75, 0.6, 0.2), 0.4, 0.8), stand + Vector3(-0.02, 0.022, 0.045), 0.6)
	MeshKit.add(self, MeshKit.tube(MeshKit.arch(at + Vector3(0.05, 0.03, 0.07), stand + Vector3(0, 0.15, 0.10), 0.09), 0.0028), dark)


func _lamp(at: Vector3) -> void:
	var black := MeshKit.mat(Color(0.75, 0.16, 0.1), 0.35, 0.3)
	MeshKit.cyl(self, 0.07, 0.018, black, at + Vector3(0, 0.009, 0))
	var elbow := at + Vector3(-0.05, 0.36, -0.02)
	var head := at + Vector3(0.24, 0.52, 0.12)
	for seg in [[at, elbow], [elbow, head]]:
		MeshKit.add(self, MeshKit.tube(PackedVector3Array([seg[0], seg[1]]), 0.006), MeshKit.mat(Color(0.75, 0.75, 0.77), 0.3, 0.9))
	MeshKit.cyl(self, 0.062, 0.09, black, head, Vector3(0, 0, 14), 0.026)
	MeshKit.ball(self, 0.024, MeshKit.mat(Color(1.0, 0.9, 0.7), 0.3, 0.0, 6.0), head + Vector3(0, -0.03, 0))
	var l := SpotLight3D.new()
	l.position = head + Vector3(0.0, -0.05, 0)
	l.look_at_from_position(l.position, at + Vector3(0.95, 0, 0.35), Vector3.UP)
	l.spot_angle = 58.0
	l.spot_range = 2.4
	l.light_energy = 0.4
	l.light_color = Color(1.0, 0.86, 0.66)
	l.shadow_enabled = true
	l.shadow_bias = 0.02
	add_child(l)


func _clutter() -> void:
	# Steel shelves on the east wall with boxes and jars.
	var steel := MeshKit.mat(Color(0.32, 0.34, 0.37), 0.45, 0.6)
	var card := MeshKit.mat(Color(0.60, 0.44, 0.28), 0.9)
	var base := Vector3(3.22, 0, -0.9)
	for z in [-0.95, 0.95]:
		for x in [-0.2, 0.2]:
			MeshKit.box(self, Vector3(0.03, 2.0, 0.03), steel, base + Vector3(x, 1.0, z))
	for y in [0.15, 0.75, 1.35, 1.95]:
		MeshKit.box(self, Vector3(0.45, 0.025, 1.95), steel, base + Vector3(0, y, 0))
		var z := -0.85
		while z < 0.75:
			var w := _rng.randf_range(0.16, 0.36)
			var h := _rng.randf_range(0.14, 0.4)
			var pick := _rng.randi() % 5
			var pos := base + Vector3(0, y + 0.0125 + h / 2, z + w / 2)
			if pick < 3:
				MeshKit.box(self, Vector3(_rng.randf_range(0.25, 0.38), h, w), card, pos, Vector3(0, _rng.randf_range(-5, 5), 0))
				MeshKit.box(self, Vector3(0.001, 0.05, w * 0.5), MeshKit.mat(Color(0.9, 0.9, 0.86), 0.9), pos + Vector3(-0.2, 0, 0))
			elif pick == 3:
				MeshKit.box(self, Vector3(0.34, h, w), MeshKit.mat([Color(0.1, 0.3, 0.6), Color(0.65, 0.12, 0.1), Color(0.15, 0.4, 0.2)][_rng.randi() % 3], 0.5), pos)
			else:
				for k in 3:
					MeshKit.cyl(self, 0.04, 0.12, MeshKit.mat(Color(0.8, 0.88, 0.9, 0.35), 0.08), base + Vector3(-0.08, y + 0.075, z + 0.05 + k * 0.095))
					MeshKit.cyl(self, 0.042, 0.018, MeshKit.mat(Color(0.75, 0.6, 0.15), 0.35, 0.8), base + Vector3(-0.08, y + 0.14, z + 0.05 + k * 0.095))
				w = 0.3
			z += w + 0.04
	MeshKit.solid(self, Vector3(0.45, 2.0, 1.95), base + Vector3(0, 1.0, 0))
	# Old television and a scrap box to raid, one day.
	var tv := Vector3(2.9, 0, 1.5)
	MeshKit.box(self, Vector3(0.62, 0.5, 0.5), MeshKit.mat(Color(0.13, 0.12, 0.11), 0.5), tv + Vector3(0, 0.25, 0), Vector3(0, -62, 0))
	MeshKit.box(self, Vector3(0.44, 0.34, 0.02), MeshKit.mat(Color(0.05, 0.07, 0.07), 0.06), tv + Vector3(-0.21, 0.27, 0.13), Vector3(0, -62, 0))
	MeshKit.solid(self, Vector3(0.6, 0.5, 0.6), tv + Vector3(0, 0.25, 0))
	# Bicycle pump and a ladder on the west wall.
	for z in [-2.35, -1.95]:
		MeshKit.box(self, Vector3(0.05, 2.3, 0.03), MeshKit.mat(Color(0.78, 0.79, 0.8), 0.35, 0.85), Vector3(-3.42, 1.2, z), Vector3(0, 0, 3))
	for i in 7:
		MeshKit.cyl(self, 0.014, 0.4, MeshKit.mat(Color(0.78, 0.79, 0.8), 0.35, 0.85), Vector3(-3.48 + i * 0.017, 0.35 + i * 0.29, -2.15), Vector3(90, 0, 0))
	MeshKit.box(self, Vector3(0.9, 0.012, 0.62), MeshKit.mat(Color(0.24, 0.25, 0.26), 0.95), Vector3(0.0, 0.012, -1.6))
	# The shelf for the router that gives the garage its Wi-Fi.
	MeshKit.box(self, Vector3(0.3, 0.02, 0.16), MeshKit.shader_mat("res://shaders/wood.gdshader"), ROUTER_AT - Vector3(0, 0.01, 0))
	MeshKit.solid(self, Vector3(0.3, 0.02, 0.16), ROUTER_AT - Vector3(0, 0.01, 0))
	# Posters.
	for p in [["OHM'S LAW\nV = I x R", Color(0.92, 0.87, 0.72), Vector3(-2.35, 1.75, -2.99)], ["LANDINGS\nARE\nOPTIONAL", Color(0.75, 0.25, 0.16), Vector3(-2.9, 1.7, -2.99)]]:
		MeshKit.box(self, Vector3(0.42, 0.6, 0.003), MeshKit.mat(p[1], 0.85), p[2])
		var l := MeshKit.label(self, p[0], p[2] + Vector3(0, 0.02, 0.004), 58.0, Color(0.13, 0.12, 0.12), Vector3.ZERO)
		l.shaded = true


func _launch_site() -> void:
	MeshKit.cyl(self, 0.62, 0.05, MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": Color(0.5, 0.49, 0.47)}), PAD_AT + Vector3(0, 0.012, 0), Vector3.ZERO, -1, 40)
	MeshKit.solid(self, Vector3(1.0, 0.037, 1.0), PAD_AT + Vector3(0, 0.0185, 0))
	var steel := MeshKit.mat(Color(0.7, 0.71, 0.73), 0.3, 0.9)
	# Launch tube for bottles, rail for motors, clamps and legs.
	_tube = MeshKit.cyl(self, 0.0105, 0.36, MeshKit.mat(Color(0.9, 0.9, 0.88), 0.4), PAD_AT + Vector3(0, 0.29, 0))
	RocketLook.rail(_rail)
	_rail.visible = false
	add_child(_rail)
	MeshKit.cyl(self, 0.03, 0.06, MeshKit.mat(Color(0.9, 0.5, 0.05), 0.4), PAD_AT + Vector3(0, 0.12, 0))
	for i in 3:
		var a := i * TAU / 3 + 0.5
		MeshKit.add(self, MeshKit.tube(PackedVector3Array([PAD_AT + Vector3(0, 0.12, 0), PAD_AT + Vector3(cos(a) * 0.3, 0.04, sin(a) * 0.3)]), 0.008), steel)
	# Hose to the pump by the launcher box.
	var pts := PackedVector3Array()
	var pump := LAUNCHER_AT + Vector3(0.45, 0, 0.1)
	for i in 50:
		var t := i / 49.0
		pts.append((PAD_AT + Vector3(0, 0.05, 0)).lerp(pump + Vector3(0, 0.03, 0), t) + Vector3(sin(t * 9.0) * 0.25, 0.0, cos(t * 7.0) * 0.2) * sin(t * PI))
	MeshKit.add(self, MeshKit.tube(pts, 0.008), MeshKit.mat(Color(0.05, 0.05, 0.06), 0.6))
	MeshKit.cyl(self, 0.022, 0.5, MeshKit.mat(Color(0.75, 0.1, 0.08), 0.3, 0.3), pump + Vector3(0, 0.27, 0))
	MeshKit.cyl(self, 0.005, 0.18, steel, pump + Vector3(0, 0.6, 0))
	MeshKit.cyl(self, 0.012, 0.24, MeshKit.mat(Color(0.1, 0.1, 0.1), 0.6), pump + Vector3(0, 0.69, 0), Vector3(0, 0, 90))
	MeshKit.box(self, Vector3(0.2, 0.02, 0.09), steel, pump + Vector3(0, 0.01, 0))
	# Windsock.
	var pole := Vector3(7.5, 0, 24)
	MeshKit.cyl(self, 0.03, 4.0, steel, pole + Vector3(0, 2.0, 0))
	for i in 5:
		_sock.append(MeshKit.cyl(self, 0.16 - i * 0.02, 0.24, MeshKit.mat(Color(0.95, 0.4, 0.08) if i % 2 == 0 else Color(0.95, 0.95, 0.95), 0.8), Vector3.ZERO, Vector3.ZERO, 0.14 - i * 0.02))
	_sock_at = pole + Vector3(0, 3.9, 0)
	show_wind(10.0)


## The pad as a rocket needs it: a tube that goes into a bottle's neck, or a rail beside a motor
## rocket of this radius.
func guide(motor: bool, radius: float) -> void:
	_tube.visible = not motor
	_rail.visible = motor
	_rail.position = PAD_AT + Vector3(-radius - 0.012, 0.05, 0)


## Bends the grass down under the scooter, so that it doesn't grow through the deck.
func press_grass(at: Transform3D) -> void:
	var yaw := at.basis.get_euler().y
	_blades.set_shader_parameter("pressed", Vector4(at.origin.x, at.origin.z, sin(yaw), cos(yaw)))


## Lets the windsock point where the wind goes, the flatter the harder it blows.
func show_wind(delta: float) -> void:
	_sock_wind = _sock_wind.lerp(Game.wind, 1.0 - exp(-delta * 1.5))
	var from := _sock_at
	var flutter := sin(Time.get_ticks_msec() / 170.0) * 0.05 * _sock_wind.length()
	for i in _sock.size():
		var hang := 0.55 + i * 0.12
		var way := (_sock_wind.rotated(Vector3.UP, flutter * i * 0.5) * 0.9 + Vector3(0, -hang, 0)).normalized()
		_sock[i].basis = Basis(Quaternion(Vector3.UP, way))
		_sock[i].position = from + way * 0.12
		from += way * 0.24


func _trees() -> void:
	var spots: Array[Vector3] = []
	while spots.size() < 150:
		var a := _rng.randf() * TAU
		var d := _rng.randf_range(70, 380)
		var p := Vector3(cos(a) * d, 0, sin(a) * d)
		# Keep the field to the south open for landings.
		if p.z > 5 and p.z < 210 and absf(p.x) < 85:
			continue
		spots.append(p)
	for p in [Vector3(-13, 0, 3), Vector3(14, 0, -6), Vector3(-9, 0, -14), Vector3(6, 0, -16), Vector3(19, 0, 12)]:
		spots.append(p)
	var trunk := CylinderMesh.new()
	trunk.bottom_radius = 0.24
	trunk.top_radius = 0.11
	trunk.height = 4.0
	trunk.radial_segments = 8
	# A crown is a cloud of small leaf shapes facing outwards; far trees make do with a ball.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 420:
		var n := Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()).normalized()
		var at := n * _rng.randf_range(0.72, 1.06)
		var u := n.cross(Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn())).normalized()
		var w := n.rotated(u, _rng.randf_range(-0.9, 0.9)).cross(u)
		var long := _rng.randf_range(0.10, 0.19)
		for v in [-u, w * 0.55, u, -u, u, -w * 0.55]:
			st.set_normal(n)
			st.add_vertex(at + v * long)
	var leafy := st.commit()
	var ball := SphereMesh.new()
	ball.radius = 0.9
	ball.height = 1.8
	ball.radial_segments = 16
	ball.rings = 9
	var trunks := MultiMesh.new()
	trunks.transform_format = MultiMesh.TRANSFORM_3D
	trunks.mesh = trunk
	trunks.instance_count = spots.size()
	var crowns := MultiMesh.new()
	crowns.transform_format = MultiMesh.TRANSFORM_3D
	crowns.use_custom_data = true
	crowns.mesh = leafy
	crowns.instance_count = spots.size() * 6
	var cores := MultiMesh.new()
	cores.transform_format = MultiMesh.TRANSFORM_3D
	cores.use_custom_data = true
	cores.mesh = ball
	cores.instance_count = spots.size() * 6
	for i in spots.size():
		var s := _rng.randf_range(0.85, 1.7)
		trunks.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * s), spots[i] + Vector3(0, 1.95 * s, 0)))
		MeshKit.solid(self, Vector3(0.4 * s, 4, 0.4 * s), spots[i] + Vector3(0, 2, 0))
		var tone := _rng.randf()
		for k in 6:
			var off := Vector3(_rng.randf_range(-1.3, 1.3), 3.7 + _rng.randf_range(-0.6, 1.9), _rng.randf_range(-1.3, 1.3)) if k > 0 else Vector3(0, 4.4, 0)
			var r := _rng.randf_range(1.0, 1.7) if k > 0 else 1.9
			var xf := Transform3D(Basis().scaled(Vector3(r, r * 0.85, r) * s), spots[i] + off * s)
			for mm in [crowns, cores]:
				mm.set_instance_transform(i * 6 + k, xf)
				mm.set_instance_custom_data(i * 6 + k, Color(tone, 0, 0))
	for pair in [[cores, MeshKit.shader_mat("res://shaders/leaves.gdshader")], [trunks, MeshKit.mat(Color(0.24, 0.18, 0.13), 0.95)], [crowns, MeshKit.shader_mat("res://shaders/leaves.gdshader")]]:
		var n := MultiMeshInstance3D.new()
		n.multimesh = pair[0]
		n.material_override = pair[1]
		add_child(n)
	# Hills along the horizon.
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.012
	for i in 180:
		var q := []
		for k in [i, i + 1]:
			var a: float = TAU * (k % 180) / 180.0
			var dir := Vector3(cos(a), 0, sin(a))
			q.append([dir * 560.0 + Vector3(0, -2, 0), dir * 760.0 + Vector3(0, 38.0 + 60.0 * noise.get_noise_2d(dir.x * 90, dir.z * 90), 0)])
		for v in [q[0][0], q[0][1], q[1][1], q[0][0], q[1][1], q[1][0]]:
			st.add_vertex(v)
	st.generate_normals()
	MeshKit.add(self, st.commit(), MeshKit.shader_mat("res://shaders/ground.gdshader")).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func _neighbours() -> void:
	var walls := [Color(0.72, 0.62, 0.5), Color(0.62, 0.36, 0.28), Color(0.78, 0.76, 0.7)]
	var i := 0
	for p in [Vector3(-26, 0, -12), Vector3(30, 0, -16), Vector3(3, 0, -34)]:
		var turn := Vector3(0, [18, -24, 4][i], 0)
		var h := Node3D.new()
		h.position = p
		h.rotation_degrees = turn
		add_child(h)
		MeshKit.box(h, Vector3(10, 5.2, 8), MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": walls[i]}), Vector3(0, 2.6, 0))
		MeshKit.solid(h, Vector3(10, 5.2, 8), Vector3(0, 2.6, 0))
		var roof := PrismMesh.new()
		roof.size = Vector3(10.8, 3.0, 8.8)
		_roof(h, roof.size, Vector3(0, 6.7, 0))
		MeshKit.add(h, roof, MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.3, "light_tone": Color(0.36, 0.2, 0.16), "dark_tone": Color(0.22, 0.12, 0.1), "gloss": 0.8}), Vector3(0, 6.7, 0))
		MeshKit.box(h, Vector3(0.7, 1.8, 0.7), MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": Color(0.5, 0.3, 0.24)}), Vector3(2.4, 7.8, 1.0))
		for wx in [-3.2, 0.0, 3.2]:
			for wy in [1.5, 3.9]:
				if wx == 0.0 and wy < 2.0:
					MeshKit.box(h, Vector3(1.0, 2.1, 0.08), MeshKit.mat(Color(0.12, 0.25, 0.2), 0.5), Vector3(0, 1.05, 4.02))
					continue
				MeshKit.box(h, Vector3(1.4, 1.2, 0.08), MeshKit.mat(Color(0.9, 0.9, 0.88), 0.5), Vector3(wx, wy, 4.02))
				MeshKit.box(h, Vector3(1.24, 1.04, 0.09), MeshKit.mat(Color(0.1, 0.13, 0.16), 0.06), Vector3(wx, wy, 4.03))
		i += 1
	# Panel fence along both sides of the garden.
	var fence := MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.12, "along_x": false, "light_tone": Color(0.5, 0.38, 0.26), "dark_tone": Color(0.33, 0.24, 0.16), "gloss": 0.8})
	for s in [-1, 1]:
		for k in 14:
			MeshKit.box(self, Vector3(0.03, 1.55, 1.9), fence, Vector3(s * 11.0, 0.8, -8.0 + k * 2.0))
			MeshKit.box(self, Vector3(0.09, 1.75, 0.09), fence, Vector3(s * 11.0, 0.87, -9.0 + k * 2.0))
		MeshKit.solid(self, Vector3(0.1, 1.6, 28.0), Vector3(s * 11.0, 0.8, 5.0))


## The house the garage belongs to, on its east side. Its front door is where parcels arrive.
func _house() -> void:
	var brick := MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": Color(0.50, 0.25, 0.18), "bricks": true})
	var white := MeshKit.mat(Color(0.88, 0.88, 0.86), 0.5)
	var wood := MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.2, "along_x": false, "light_tone": Color(0.12, 0.30, 0.27), "dark_tone": Color(0.07, 0.20, 0.19), "gloss": 0.35})
	var front := DOOR_AT.z - 0.03
	var w := 7.0
	var deep := 7.4
	var mid := Vector3(3.8 + w / 2, 0, front - deep / 2)
	_wall(Vector3(w, 5.4, deep), mid + Vector3(0, 2.7, 0), brick, 18.0)
	MeshKit.box(self, Vector3(w + 0.04, 0.35, deep + 0.04), MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": Color(0.42, 0.41, 0.40)}), mid + Vector3(0, 0.175, 0))
	var tiles := MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.28, "light_tone": Color(0.27, 0.22, 0.21), "dark_tone": Color(0.15, 0.12, 0.12), "gloss": 0.8})
	for s in [-1, 1]:
		MeshKit.box(self, Vector3(w + 0.7, 0.1, 5.0), tiles, mid + Vector3(0, 6.45, s * 2.15), Vector3(s * 30, 0, 0))
		var gable := PrismMesh.new()
		gable.size = Vector3(deep, 2.15, 0.1)
		MeshKit.add(self, gable, brick, mid + Vector3(s * (w / 2 - 0.05), 6.45, 0), Vector3(0, 90, 0))
	_roof(self, Vector3(8.83, 2.55, w + 0.7), mid + Vector3(0, 6.475, 0), Vector3(0, 90, 0))
	MeshKit.box(self, Vector3(0.6, 1.7, 0.6), brick, mid + Vector3(2.2, 7.3, -0.8))
	# The door in its frame, with a letterbox and a number.
	var d := DOOR_AT + Vector3(0, 0, -0.02)
	MeshKit.box(self, Vector3(1.16, 2.24, 0.1), white, d + Vector3(0, 1.14, 0))
	MeshKit.box(self, Vector3(0.94, 2.04, 0.06), wood, d + Vector3(0, 1.05, 0.045))
	for x in [-0.22, 0.22]:
		MeshKit.box(self, Vector3(0.3, 0.62, 0.012), MeshKit.mat(Color(0.05, 0.07, 0.08), 0.08), d + Vector3(x, 1.62, 0.077))
		MeshKit.box(self, Vector3(0.3, 0.6, 0.014), MeshKit.mat(Color(0.10, 0.26, 0.24), 0.5), d + Vector3(x, 0.5, 0.077))
	var brass := MeshKit.mat(Color(0.85, 0.65, 0.25), 0.3, 0.9)
	MeshKit.box(self, Vector3(0.26, 0.05, 0.012), brass, d + Vector3(0, 1.0, 0.08))
	MeshKit.ball(self, 0.032, brass, d + Vector3(0.39, 1.02, 0.11))
	MeshKit.label(self, "42", d + Vector3(0, 2.0, 0.08), 110.0, Color(0.9, 0.75, 0.35), Vector3.ZERO)
	MeshKit.cyl(self, 0.02, 0.012, brass, d + Vector3(0.68, 1.25, 0.03), Vector3(90, 0, 0))
	# A small roof over it, the step, the mat and a lamp.
	MeshKit.box(self, Vector3(1.9, 0.07, 1.0), tiles, d + Vector3(0, 2.62, 0.45), Vector3(12, 0, 0))
	for x in [-0.82, 0.82]:
		MeshKit.box(self, Vector3(0.06, 0.06, 0.85), white, d + Vector3(x, 2.42, 0.38), Vector3(-28, 0, 0))
	MeshKit.box(self, Vector3(3.0, 0.02, 1.7), MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": Color(0.55, 0.53, 0.49), "joints": 0.6}), DOOR_AT + Vector3(0, 0.0, 0.9))
	MeshKit.solid(self, Vector3(3.0, 0.02, 1.7), DOOR_AT + Vector3(0, 0.0, 0.9))
	MeshKit.box(self, Vector3(0.85, 0.014, 0.5), MeshKit.mat(Color(0.32, 0.22, 0.13), 1.0), DOOR_AT + Vector3(0, 0.014, 0.45))
	MeshKit.label(self, "HELLO WORLD", DOOR_AT + Vector3(0, 0.0225, 0.45), 90.0, Color(0.85, 0.78, 0.62))
	MeshKit.ball(self, 0.06, MeshKit.mat(Color(1.0, 0.93, 0.75), 0.3, 0.0, 2.5), d + Vector3(-0.72, 2.0, 0.1))
	# The path to the drive.
	MeshKit.box(self, Vector3(2.1, 0.02, 0.8), MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": Color(0.55, 0.53, 0.49), "joints": 0.6}), Vector3(2.82, -0.004, 4.03))
	# Windows.
	for at in [Vector3(8.6, 1.5, 0), Vector3(5.3, 4.05, 0), Vector3(8.6, 4.05, 0)]:
		var p := Vector3(at.x, at.y, front + 0.02)
		MeshKit.box(self, Vector3(1.6, 1.3, 0.08), white, p)
		for x in [-0.37, 0.37]:
			MeshKit.box(self, Vector3(0.66, 1.14, 0.02), MeshKit.mat(Color(0.07, 0.10, 0.12), 0.06), p + Vector3(x, 0, 0.035))
		MeshKit.box(self, Vector3(1.8, 0.07, 0.2), white, p + Vector3(0, -0.68, 0.06))
	# A flower box under the lower one, and bushes along the wall.
	for i in 9:
		MeshKit.ball(self, 0.09, MeshKit.mat([Color(0.85, 0.2, 0.25), Color(0.95, 0.75, 0.2), Color(0.2, 0.42, 0.16)][i % 3], 0.9), Vector3(7.95 + i * 0.16, 0.93, front + 0.17))
	MeshKit.box(self, Vector3(1.5, 0.16, 0.2), MeshKit.mat(Color(0.45, 0.28, 0.16), 0.9), Vector3(8.6, 0.8, front + 0.16))
