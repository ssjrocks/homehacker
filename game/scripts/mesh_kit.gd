class_name MeshKit
## Small helpers for building models in code. Sizes are metres; `mm` makes part models readable.

const MM := 0.001

static var _mats := {}


static func mat(color: Color, rough := 0.6, metal := 0.0, glow := 0.0) -> StandardMaterial3D:
	var key := "%s/%s/%s/%s" % [color.to_html(), rough, metal, glow]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = rough
		m.metallic = metal
		if color.a < 1.0:
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if glow > 0.0:
			m.emission_enabled = true
			m.emission = color
			m.emission_energy_multiplier = glow
		_mats[key] = m
	return _mats[key]


static func shader_mat(path: String, params := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(path)
	for k in params:
		m.set_shader_parameter(k, params[k])
	return m


static func add(parent: Node3D, mesh: Mesh, material: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = mesh
	i.material_override = material
	i.position = pos
	i.rotation_degrees = rot
	parent.add_child(i)
	return i


static func box(parent: Node3D, size: Vector3, material: Material, pos := Vector3.ZERO, rot := Vector3.ZERO) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return add(parent, m, material, pos, rot)


static func cyl(parent: Node3D, r: float, h: float, material: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, r_top := -1.0, sides := 24) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.bottom_radius = r
	m.top_radius = r if r_top < 0.0 else r_top
	m.height = h
	m.radial_segments = sides
	m.rings = 1
	return add(parent, m, material, pos, rot)


static func ball(parent: Node3D, r: float, material: Material, pos := Vector3.ZERO, squash := 1.0) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0 * squash
	m.radial_segments = 20
	m.rings = 10
	return add(parent, m, material, pos)


## A box with rounded vertical edges, lying on its base at y = 0.
static func slab(parent: Node3D, size: Vector3, radius: float, material: Material, pos := Vector3.ZERO) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring: Array[Vector2] = []
	for c in 4:
		var centre := Vector2((size.x / 2 - radius) * (1 if c in [0, 3] else -1), (size.z / 2 - radius) * (1 if c in [0, 1] else -1))
		for s in 7:
			var a := (c + s / 6.0) * PI / 2
			ring.append(centre + Vector2(cos(a), sin(a)) * radius)
	var n := ring.size()
	for i in n:
		var a := ring[i]
		var b := ring[(i + 1) % n]
		var out := (a + b).normalized()
		var side := Vector3(out.x, 0, out.y)
		for v in [[a, 0], [b, 0], [b, 1], [a, 0], [b, 1], [a, 1]]:
			st.set_normal(side)
			st.set_uv(Vector2.ZERO)
			st.add_vertex(Vector3(v[0].x, v[1] * size.y, v[0].y))
		for y in [0, 1]:
			var tri := [Vector2.ZERO, a, b] if y == 1 else [Vector2.ZERO, b, a]
			for v in tri:
				st.set_normal(Vector3.UP if y == 1 else Vector3.DOWN)
				st.set_uv(Vector2(v.x / size.x + 0.5, v.y / size.z + 0.5))
				st.add_vertex(Vector3(v.x, y * size.y, v.y))
	return add(parent, st.commit(), material, pos)


## A round tube through the points.
static func tube(points: PackedVector3Array, r: float, sides := 8) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings: Array = []
	var side := Vector3.ZERO
	for i in points.size():
		var dir := (points[mini(i + 1, points.size() - 1)] - points[maxi(i - 1, 0)]).normalized()
		if side == Vector3.ZERO:
			side = dir.cross(Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT).normalized()
		side = (side - dir * side.dot(dir)).normalized()
		var up := dir.cross(side)
		var ring := []
		for s in sides:
			var a := TAU * s / sides
			ring.append(side * cos(a) + up * sin(a))
		rings.append(ring)
	for i in points.size() - 1:
		for s in sides:
			var t := (s + 1) % sides
			for v in [[i, s], [i + 1, t], [i + 1, s], [i, s], [i, t], [i + 1, t]]:
				var nrm: Vector3 = rings[v[0]][v[1]]
				st.set_normal(nrm)
				st.add_vertex(points[v[0]] + nrm * r)
	return st.commit()


## Points of a cable that hangs or arches between two ends.
static func arch(a: Vector3, b: Vector3, lift: float, steps := 14) -> PackedVector3Array:
	var out := PackedVector3Array()
	var c1 := a + Vector3.UP * lift
	var c2 := b + Vector3.UP * lift
	for i in steps + 1:
		out.append(a.bezier_interpolate(c1, c2, b, float(i) / steps))
	return out


static func label(parent: Node3D, text: String, pos: Vector3, height_mm: float, color := Color.WHITE, rot := Vector3(-90, 0, 0)) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = 48
	l.pixel_size = height_mm * MM / 48.0
	l.modulate = color
	l.outline_size = 0
	l.position = pos
	l.rotation_degrees = rot
	l.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	parent.add_child(l)
	return l


## A solid box for walking into and pointing at.
static func solid(parent: Node3D, size: Vector3, pos := Vector3.ZERO, rot := Vector3.ZERO) -> StaticBody3D:
	var b := StaticBody3D.new()
	var s := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	s.shape = shape
	b.add_child(s)
	b.position = pos
	b.rotation_degrees = rot
	parent.add_child(b)
	return b
