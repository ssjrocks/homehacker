class_name Track
extends Addon
## A gravel oval in the field behind the launch pad. Its straight next to the garage is the runway for planes, and
## all of it is a track for cars.

const MID := Vector3(0, 0, 48)
const HALF := 22.0  ## metres from the middle of a straight to its end
const BEND := 8.0  ## radius of the bends
const WIDE := 4.0
## The same for Frame's simulator: gravel all along a line of this shape.
const ZONE := {"at": MID, "size": Vector3(HALF * 2, 0, WIDE), "ring": BEND, "ground": 2}
const START := Vector3(-18, 0, 40)  ## where a plane has the whole runway ahead of it, towards +x


## Is it on the gravel?
static func on(p: Vector3) -> bool:
	return absf(Vector2(p.x - clampf(p.x, MID.x - HALF, MID.x + HALF), p.z - MID.z).length() - BEND) < WIDE / 2


func start() -> void:
	var at := Node3D.new()
	at.position = MID
	main.world.add_child(at)
	var look := MeshKit.shader_mat("res://shaders/gravel.gdshader", {"oval": Vector4(MID.x, MID.z, HALF, BEND), "wide": WIDE})
	MeshKit.add(at, _strip(), look, Vector3(0, 0.002, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_stones(at)
	main.world._blades.set_shader_parameter("oval", Vector4(MID.x, MID.z, HALF, BEND))
	main.world._blades.set_shader_parameter("oval_wide", WIDE)
	_sign(main.world, Vector3(2.6, 0, 36.6))


## A place on it: `along` from 0 to 1 once round, `side` metres from the middle of the way to the outside.
static func place(along: float, side: float) -> Vector3:
	var bend := PI * BEND
	var s := fposmod(along, 1.0) * (4 * HALF + 2 * bend)
	var r := BEND + side
	if s < 2 * HALF:
		return Vector3(-HALF + s, 0, -r)
	s -= 2 * HALF
	if s < bend:
		return Vector3(HALF, 0, 0) + Vector3(0, 0, -r).rotated(Vector3.UP, -s / BEND)
	s -= bend
	if s < 2 * HALF:
		return Vector3(HALF - s, 0, r)
	return Vector3(-HALF, 0, 0) + Vector3(0, 0, r).rotated(Vector3.UP, -(s - 2 * HALF) / BEND)


## A little wider than the gravel: its ragged edge is up to the shader.
func _strip() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_normal(Vector3.UP)
	var n := 160
	var r := WIDE / 2 + 0.3
	for i in n:
		var q := [place(float(i) / n, -r), place(float(i) / n, r), place(float(i + 1) / n, r), place(float(i + 1) / n, -r)]
		for k in [0, 1, 2, 0, 2, 3]:
			st.add_vertex(q[k])
	return st.commit()


## Single stones that lie on top.
func _stones(at: Node3D) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var stone := SphereMesh.new()
	stone.radius = 0.5
	stone.height = 0.7
	stone.radial_segments = 6
	stone.rings = 3
	stone.material = MeshKit.mat(Color.WHITE, 0.95)
	stone.material.vertex_color_use_as_albedo = true
	# In groups, so that those far away aren't drawn.
	for g in 20:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = stone
		mm.instance_count = 450
		for i in mm.instance_count:
			var p := place((g + rng.randf()) / 20.0, WIDE / 2 * 1.06 * sqrt(rng.randf()) * (1 if rng.randf() < 0.5 else -1))
			var size := rng.randf_range(0.008, 0.02) * (1.0 if rng.randf() < 0.93 else 1.6)
			mm.set_instance_transform(i, Transform3D(Basis.from_euler(Vector3(rng.randf() * 0.5, rng.randf() * TAU, 0)).scaled(Vector3(size, size * 0.8, size * rng.randf_range(0.6, 1.0))), p + Vector3(0, 0.003, 0)))
			var light := rng.randf_range(0.22, 0.55)
			mm.set_instance_color(i, Color(light, light * rng.randf_range(0.93, 0.98), light * rng.randf_range(0.82, 0.93)))
		var all := MultiMeshInstance3D.new()
		all.multimesh = mm
		all.visibility_range_end = 30.0
		at.add_child(all)


func _sign(on_: Node3D, at: Vector3) -> void:
	var it := Node3D.new()
	it.position = at
	on_.add_child(it)
	var wood := MeshKit.shader_mat("res://shaders/wood.gdshader")
	for x in [-0.42, 0.42]:
		MeshKit.box(it, Vector3(0.06, 0.95, 0.06), wood, Vector3(x, 0.475, 0))
	MeshKit.box(it, Vector3(1.05, 0.34, 0.025), MeshKit.mat(Color(0.93, 0.9, 0.82), 0.8), Vector3(0, 0.76, -0.042))
	MeshKit.label(it, "GRAVEL TRACK", Vector3(0, 0.815, -0.0555), 78.0, Color(0.12, 0.13, 0.14), Vector3(0, 180, 0))
	MeshKit.label(it, "planes start on this side", Vector3(0, 0.69, -0.0555), 44.0, Color(0.12, 0.13, 0.14), Vector3(0, 180, 0))
	MeshKit.solid(it, Vector3(1.05, 0.95, 0.06), Vector3(0, 0.475, 0))
