class_name Lawn
extends Node3D
## A lawn that really grows and really is cut where a mower went, with flower beds in it. It keeps the height of the
## grass for every ten centimetres. Its middle is the origin; x and z run along its sides.

signal flowers_mown(count: int)

const CELL := 0.1
const SHORT := 0.035  ## metres, right after mowing
const MOWN := 0.06  ## grass up to here counts as mown
const TUFTS := 230  ## for each square metre
const GROWS := 0.000075  ## metres a second: knee-high again after half an hour of play

## Each {at: Vector2, size: Vector2 (half, of an oval), flowers: how many, colors: [Color, ...]}
var beds: Array = []
var bare: Array = []  ## Rect2 of paths and other places without grass
var size := Vector2(10, 8)
var cols := 0
var rows := 0
var grown := 0.0  ## how much everything has grown since the heights below were written
var high := PackedFloat32Array()  ## of the grass at that time, for each cell
var most := PackedFloat32Array()  ## how high it gets there, 0 where none grows
var way := PackedVector2Array()  ## which way it was mown
var blooms: Array = []  ## of {at: Vector2, bed: int, alive: bool}

var _map: Image
var _tex := ImageTexture.new()
var _grass: MultiMeshInstance3D
var _ground: MeshInstance3D
var _stems := MultiMesh.new()
var _heads := MultiMesh.new()
var _stale := false
var _area := 0  ## cells with grass


func _init(size_: Vector2, beds_: Array = [], bare_: Array = []) -> void:
	size = size_
	beds = beds_
	bare = bare_
	cols = roundi(size.x / CELL)
	rows = roundi(size.y / CELL)


func _ready() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(global_position.x * 31.0 + global_position.z * 17.0)
	var noise := FastNoiseLite.new()
	noise.seed = rng.seed
	noise.frequency = 0.05
	high.resize(cols * rows)
	most.resize(cols * rows)
	way.resize(cols * rows)
	for i in cols * rows:
		var p := place(i)
		var free := not bare.any(func(r): return r.has_point(p)) and bed_at(p) < 0
		most[i] = 0.15 + 0.05 * noise.get_noise_2d(i % cols, i / cols) + rng.randf_range(-0.012, 0.012) if free else 0.0
		high[i] = most[i]
		_area += int(free)
	_map = Image.create_empty(cols, rows, false, Image.FORMAT_RGBAF)
	_draw_all()
	_build(rng)


## The middle of a cell, in metres from the middle of the lawn.
func place(i: int) -> Vector2:
	return Vector2((i % cols + 0.5) * CELL, (i / cols + 0.5) * CELL) - size / 2


func bed_at(p: Vector2) -> int:
	for b in beds.size():
		if ((p - beds[b].at) / beds[b].size).length() < 1.0:
			return b
	return -1


func height(i: int) -> float:
	return minf(high[i] + grown, most[i])


## How much of the grass is short, from 0 to 1.
func mown() -> float:
	var n := 0
	for i in high.size():
		if most[i] > 0.0 and high[i] + grown <= MOWN:
			n += 1
	return float(n) / _area


## The height of the grass on the whole, in metres.
func average() -> float:
	var sum := 0.0
	for i in high.size():
		sum += height(i)
	return sum / _area


func alive() -> int:
	return blooms.filter(func(f): return f.alive).size()


## Drives a blade over the lawn: from one place to another, `wide` metres across, both in the lawn's own space. Leaves
## the grass `down_to` high. Returns how much it cut off, in metres of height summed over the cells.
func cut(from: Vector2, to: Vector2, wide: float, down_to := SHORT) -> float:
	var go := to - from
	var long := go.length()
	if long < 0.0001:
		return 0.0
	var dir := go / long
	var side := dir.orthogonal()
	var low := (from.min(to) - Vector2.ONE * wide + size / 2) / CELL
	var top := (from.max(to) + Vector2.ONE * wide + size / 2) / CELL
	var off := 0.0
	for y in range(maxi(floori(low.y), 0), mini(ceili(top.y), rows)):
		for x in range(maxi(floori(low.x), 0), mini(ceili(top.x), cols)):
			var i := y * cols + x
			if most[i] <= 0.0:
				continue
			var p := place(i) - from
			var along := p.dot(dir)
			# A little to the front and back as well, or the steps between two frames would leave combs.
			if along < -CELL / 2 or along > long + CELL / 2 or absf(p.dot(side)) > wide / 2:
				continue
			var was := height(i)
			if was > down_to + 0.004:
				off += was - down_to
				high[i] = down_to - grown
			if was > down_to - 0.01:
				way[i] = dir
			_dot(i)
	var gone := 0
	for k in blooms.size():
		var f: Dictionary = blooms[k]
		var p: Vector2 = f.at - from
		var along := p.dot(dir)
		if f.alive and along > -0.03 and along < long + 0.03 and absf(p.dot(side)) < wide / 2:
			f.alive = false
			gone += 1
			_show_bloom(k)
	if gone:
		flowers_mown.emit(gone)
	if off > 0.0 or _stale:
		_tex.update(_map)
		_stale = false
	return off


func _dot(i: int) -> void:
	_map.set_pixel(i % cols, i / cols, Color(high[i], most[i], way[i].x, way[i].y))
	_stale = true


func _draw_all() -> void:
	for i in high.size():
		_dot(i)
	_tex.set_image(_map)
	_stale = false


## Lets time pass. Tall grass forgets which way it was mown.
func grow(seconds: float) -> void:
	grown += GROWS * seconds
	if _grass:
		_tell()


func _tell() -> void:
	for m in [_grass.material_override, _ground.material_override]:
		m.set_shader_parameter("grown", grown)


## As it looks when nobody has mown for a long time.
func let_grow() -> void:
	for i in high.size():
		high[i] = most[i]
		way[i] = Vector2.ZERO
	grown = 0.0
	_draw_all()
	_tell()


## New flowers where some are gone.
func plant() -> void:
	for k in blooms.size():
		blooms[k].alive = true
		_show_bloom(k)


# ---- looks

func _build(rng: RandomNumberGenerator) -> void:
	var plane := PlaneMesh.new()
	plane.size = size
	_ground = MeshKit.add(self, plane, MeshKit.shader_mat("res://shaders/lawn.gdshader", {"map": _tex}), Vector3(0, 0.001, 0))
	_ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 5:
		var a := k * 2.4
		var side := Vector3(cos(a), 0, sin(a)) * 0.012
		var foot := Vector3(cos(a * 1.7), 0, sin(a * 1.7)) * 0.05 * k * 0.5
		var lean := Vector3(cos(a + 1.0), 0, sin(a + 1.0)) * 0.05
		for v in [foot - side, foot + side, foot + lean + Vector3.UP]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = st.commit()
	mm.instance_count = roundi(size.x * size.y * TUFTS)
	for i in mm.instance_count:
		var p := Vector2(rng.randf(), rng.randf())
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3((p.x - 0.5) * size.x, 0, (p.y - 0.5) * size.y)))
		mm.set_instance_custom_data(i, Color(p.x, p.y, rng.randf(), rng.randf()))
	_grass = MultiMeshInstance3D.new()
	_grass.multimesh = mm
	_grass.material_override = MeshKit.shader_mat("res://shaders/lawn_blades.gdshader", {"map": _tex, "size": size})
	_grass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_grass.custom_aabb = AABB(Vector3(-size.x / 2, 0, -size.y / 2), Vector3(size.x, 0.3, size.y))
	_grass.visibility_range_end = 75.0
	add_child(_grass)
	_beds(rng)
	_tell()


func _beds(rng: RandomNumberGenerator) -> void:
	var soil := MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": Color(0.16, 0.10, 0.065)})
	var stones := MultiMesh.new()
	stones.transform_format = MultiMesh.TRANSFORM_3D
	var pebble := SphereMesh.new()
	pebble.radius = 0.055
	pebble.height = 0.085
	pebble.radial_segments = 8
	pebble.rings = 4
	stones.mesh = pebble
	var around: Array[Transform3D] = []
	for b in beds.size():
		var bed: Dictionary = beds[b]
		var disc := MeshKit.cyl(self, 1.0, 0.03, soil, Vector3(bed.at.x, -0.004, bed.at.y), Vector3.ZERO, 0.97, 40)
		disc.scale = Vector3(bed.size.x, 1.0, bed.size.y)
		var n := roundi(TAU * sqrt((bed.size.x ** 2 + bed.size.y ** 2) / 2.0) / 0.125)
		for i in n:
			var a := TAU * i / n
			var at: Vector2 = bed.at + Vector2(cos(a), sin(a)) * bed.size
			around.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.25)), Vector3(at.x, 0.015, at.y)))
		for i in int(bed.flowers):
			# Spread evenly, like the seeds of a sunflower.
			var a := i * 2.399963
			var r := sqrt((i + 0.5) / bed.flowers) * 0.86
			blooms.append({"at": bed.at + Vector2(cos(a), sin(a)) * r * bed.size, "bed": b, "alive": true})
	stones.instance_count = around.size()
	for i in around.size():
		stones.set_instance_transform(i, around[i])
	_many(stones, MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": Color(0.5, 0.48, 0.45)}))
	# Flowers: a small bush of leaves on a stem, and a blossom of a few petals.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 9:
		var a := k * 2.4
		var out := Vector3(cos(a), 0.35, sin(a)) * 0.09
		var across := Vector3(-sin(a), 0, cos(a)) * 0.026
		var foot := Vector3(0, 0.03 + k * 0.022, 0)
		for v in [foot, foot + out, foot + out * 0.55 + across, foot, foot + out * 0.55 - across, foot + out]:
			st.set_normal(Vector3(cos(a) * 0.4, 0.9, sin(a) * 0.4))
			st.add_vertex(v)
	for k in 3:
		var a := k * TAU / 3
		var foot := Vector3(cos(a), 0, sin(a)) * 0.005
		var next := Vector3(cos(a + TAU / 3), 0, sin(a + TAU / 3)) * 0.005
		for v in [foot, next, next + Vector3(0, 0.27, 0), foot, next + Vector3(0, 0.27, 0), foot + Vector3(0, 0.27, 0)]:
			st.set_normal(Vector3(cos(a), 0, sin(a)))
			st.add_vertex(v)
	_stems.transform_format = MultiMesh.TRANSFORM_3D
	_stems.mesh = st.commit()
	_stems.instance_count = blooms.size()
	st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in 3:
		for k in 6:
			var a := k * TAU / 6 + ring * 0.5
			var r := 0.052 - ring * 0.014
			var lift := 0.004 + ring * 0.017
			var out := Vector3(cos(a) * r, lift + 0.012, sin(a) * r)
			var across := Vector3(-sin(a), 0, cos(a)) * r * 0.62
			var foot := Vector3(0, lift, 0)
			for v in [foot, out * 1.12, out + across * 0.8, foot, out - across * 0.8, out * 1.12]:
				st.set_normal(Vector3(cos(a) * 0.5, 0.8, sin(a) * 0.5))
				st.set_color(Color.WHITE)
				st.add_vertex(v)
	_heads.transform_format = MultiMesh.TRANSFORM_3D
	_heads.use_colors = true
	_heads.mesh = st.commit()
	_heads.instance_count = blooms.size()
	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color(0.09, 0.22, 0.05)
	leaf.roughness = 0.8
	leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	var petal := StandardMaterial3D.new()
	petal.vertex_color_use_as_albedo = true
	petal.roughness = 0.7
	petal.cull_mode = BaseMaterial3D.CULL_DISABLED
	_many(_stems, leaf)
	_many(_heads, petal)
	for k in blooms.size():
		var colors: Array = beds[blooms[k].bed].colors
		_heads.set_instance_color(k, colors[k % colors.size()])
		_show_bloom(k)


func _many(mm: MultiMesh, m: Material) -> void:
	var n := MultiMeshInstance3D.new()
	n.multimesh = mm
	n.material_override = m
	add_child(n)


## A flower that was mown is a stub with its blossom beside it.
func _show_bloom(k: int) -> void:
	var f: Dictionary = blooms[k]
	var turn := Basis(Vector3.UP, k * 1.7)
	var tall := 0.85 + 0.35 * fposmod(k * 0.618, 1.0)
	var foot := Vector3(f.at.x, 0.0, f.at.y)
	if f.alive:
		_stems.set_instance_transform(k, Transform3D(turn.scaled(Vector3.ONE * tall), foot))
		_heads.set_instance_transform(k, Transform3D(turn.scaled(Vector3.ONE * tall), foot + Vector3(0, 0.27 * tall, 0)))
	else:
		_stems.set_instance_transform(k, Transform3D(turn.scaled(Vector3(0.7, 0.16, 0.7)), foot))
		var lies := Basis(Vector3(cos(k), 0, sin(k)), 1.9) * turn
		_heads.set_instance_transform(k, Transform3D(lies.scaled(Vector3.ONE * 0.8), foot + Vector3(cos(k * 2.1) * 0.12, 0.04, sin(k * 2.1) * 0.12)))


# ---- keeping other grass away

static var _plots: Array[Transform3D] = []

## Tells the world's own grass that this place is somebody's lawn, or a path.
static func keep_clear(world: Node3D, at: Transform3D, wide: Vector2) -> void:
	var plot := (at * Transform3D(Basis().scaled(Vector3(wide.x, 1.0, wide.y)), Vector3.ZERO)).affine_inverse()
	if not _plots.has(plot):
		_plots.append(plot)
	_tell_blades(world)


## The other way round: what stood there is gone.
static func give_back(world: Node3D, at: Transform3D, wide: Vector2) -> void:
	_plots.erase((at * Transform3D(Basis().scaled(Vector3(wide.x, 1.0, wide.y)), Vector3.ZERO)).affine_inverse())
	_tell_blades(world)


static func _tell_blades(world: Node3D) -> void:
	for n in world.get_children():
		if n is MultiMeshInstance3D and n.material_override is ShaderMaterial and n.material_override.shader.resource_path.ends_with("/blades.gdshader"):
			n.material_override.set_shader_parameter("plots", _plots)
			n.material_override.set_shader_parameter("plot_count", _plots.size())


# ---- saving

## A byte for each cell: millimetres of grass. Then which flowers are left, as text of ones and zeros.
func to_save() -> Dictionary:
	var b := PackedByteArray()
	b.resize(high.size())
	for i in high.size():
		b[i] = clampi(roundi(height(i) * 1000.0), 0, 255)
	var w := PackedByteArray()
	w.resize(high.size())
	for i in high.size():
		w[i] = 0 if way[i] == Vector2.ZERO else 1 + roundi(fposmod(way[i].angle(), TAU) / TAU * 254.0)
	return {"cols": cols, "grass": _pack(b), "ways": _pack(w), "flowers": "".join(blooms.map(func(f): return str(int(f.alive))))}


func from_save(d: Dictionary) -> void:
	var b := _unpack(d.get("grass", ""), high.size())
	var w := _unpack(d.get("ways", ""), high.size())
	if int(d.get("cols", 0)) == cols and b.size() == high.size() and w.size() == high.size():
		grown = 0.0
		for i in high.size():
			high[i] = minf(b[i] / 1000.0, most[i])
			way[i] = Vector2.from_angle((w[i] - 1) / 254.0 * TAU) if w[i] else Vector2.ZERO
		_draw_all()
		_tell()
	var f: String = d.get("flowers", "")
	if f.length() == blooms.size():
		for k in blooms.size():
			blooms[k].alive = f[k] == "1"
			_show_bloom(k)


static func _pack(b: PackedByteArray) -> String:
	return Marshalls.raw_to_base64(b.compress(FileAccess.COMPRESSION_DEFLATE))


static func _unpack(s: String, count: int) -> PackedByteArray:
	return Marshalls.base64_to_raw(s).decompress(count, FileAccess.COMPRESSION_DEFLATE) if s else PackedByteArray()
