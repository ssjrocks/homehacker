class_name Solid
## Solid shapes from simple ones. A shape is a list of corners, three for each triangle, in millimetres and
## the way a printer sees it: x to the right, y to the back, z up. `Triangles` measures and slices such lists.

const SIDES := 64  ## of something round


# ---- outlines, in millimetres on a flat sheet

static func rect(long: float, wide: float, radius := 0.0, at := Vector2.ZERO) -> PackedVector2Array:
	var h := Vector2(long, wide) / 2
	radius = minf(radius, minf(h.x, h.y) - 0.01)
	if radius < 0.05:
		return PackedVector2Array([at + Vector2(-h.x, -h.y), at + Vector2(h.x, -h.y), at + Vector2(h.x, h.y), at + Vector2(-h.x, h.y)])
	var out := PackedVector2Array()
	for c in 4:
		var mid := at + Vector2((h.x - radius) * (1 if c in [0, 3] else -1), (h.y - radius) * (1 if c in [0, 1] else -1))
		for s in 9:
			out.append(mid + Vector2.from_angle((c + s / 8.0) * PI / 2) * radius)
	return out


static func ring(wide: float, at := Vector2.ZERO, sides := SIDES) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in sides:
		out.append(at + Vector2.from_angle(TAU * i / sides) * wide / 2)
	return out


## An outline that goes round against the clock, without corners that lie on each other.
static func tidy(line: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in line:
		if out.is_empty() or out[-1].distance_to(p) > 0.01:
			out.append(p)
	while out.size() > 1 and out[0].distance_to(out[-1]) <= 0.01:
		out.remove_at(out.size() - 1)
	if area(out) < 0.0:
		out.reverse()
	return out


## Square millimetres inside an outline; negative when it goes round with the clock.
static func area(line: PackedVector2Array) -> float:
	var sum := 0.0
	for i in line.size():
		sum += line[i].cross(line[(i + 1) % line.size()])
	return sum / 2


# ---- solids

## An outline pulled up from z0 to z1.
static func prism(line: PackedVector2Array, z0: float, z1: float) -> PackedVector3Array:
	return stack([[line, minf(z0, z1)], [line, maxf(z0, z1)]])


## Outlines with equally many corners at rising heights, joined by their sides: [[outline, z], ...].
static func stack(layers: Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in layers.size() - 1:
		var a: PackedVector2Array = layers[i][0]
		var b: PackedVector2Array = layers[i + 1][0]
		for k in a.size():
			var j := (k + 1) % a.size()
			var p := [_up(a[k], layers[i][1]), _up(a[j], layers[i][1]), _up(b[j], layers[i + 1][1]), _up(b[k], layers[i + 1][1])]
			out.append_array([p[0], p[1], p[2], p[0], p[2], p[3]])
	for end in [0, -1]:
		var line: PackedVector2Array = layers[end][0]
		var t := Geometry2D.triangulate_polygon(line)
		for i in range(0, t.size(), 3):
			var c := [line[t[i]], line[t[i + 1]], line[t[i + 2]]]
			if ((c[1] - c[0]).cross(c[2] - c[0]) > 0.0) != (end == -1):
				c.reverse()
			for p in c:
				out.append(_up(p, layers[end][1]))
	return out


static func _up(p: Vector2, z: float) -> Vector3:
	return Vector3(p.x, p.y, z)


## Turns a closed outline around the z axis. Its x is how far from the axis, its y the height.
static func lathe(line: PackedVector2Array, sides := 96) -> PackedVector3Array:
	line = tidy(line)
	var out := PackedVector3Array()
	for i in line.size():
		var p := line[i]
		var q := line[(i + 1) % line.size()]
		for s in sides:
			var a := Vector2.from_angle(TAU * s / sides)
			var b := Vector2.from_angle(TAU * ((s + 1) % sides) / sides)
			if p.x > 1e-4:
				out.append_array([_up(a * p.x, p.y), _up(b * p.x, p.y), _up(b * q.x, q.y)])
			if q.x > 1e-4:
				out.append_array([_up(a * p.x, p.y), _up(b * q.x, q.y), _up(a * q.x, q.y)])
	return out


## What was drawn in a view, put where it belongs: "top" looks down, "front" to the back, "side" from the
## right to the left. The drawing's z is how far along it lies.
static func seen(faces: PackedVector3Array, view: String) -> PackedVector3Array:
	if view == "top":
		return faces
	var out := PackedVector3Array()
	out.resize(faces.size())
	for i in range(0, faces.size(), 3):
		if view == "side":
			for k in 3:
				out[i + k] = Vector3(faces[i + k].z, faces[i + k].x, faces[i + k].y)
		else:  # this one is a mirror image, so it goes round the other way
			for k in 3:
				out[i + k] = Vector3(faces[i + 2 - k].x, faces[i + 2 - k].z, faces[i + 2 - k].y)
	return out


static func moved(faces: PackedVector3Array, by: Vector3) -> PackedVector3Array:
	return Transform3D(Basis(), by) * faces


# ---- together

## Adds and cuts away in turn: [[faces, cut?], ...]. Godot's own solid modelling does the work.
static func combine(parts: Array) -> PackedVector3Array:
	parts = parts.filter(func(p): return p[0].size() > 0)
	while parts and parts[0][1]:  # there is nothing yet to cut from
		parts.pop_front()
	if parts.is_empty():
		return PackedVector3Array()
	if parts.size() == 1:
		return parts[0][0]
	var all := CSGCombiner3D.new()
	for p in parts:
		var c := CSGMesh3D.new()
		c.mesh = mesh(p[0])
		c.operation = CSGShape3D.OPERATION_SUBTRACTION if p[1] else CSGShape3D.OPERATION_UNION
		all.add_child(c)
	all.call("_update_shape")  # at once, not at the end of the frame
	var made := all.bake_static_mesh()
	var out := flipped(made.get_faces()) if made and made.get_surface_count() > 0 else PackedVector3Array()
	all.free()
	return out


## The same triangles going round the other way. Godot's meshes go with the clock, STL files against it.
static func flipped(faces: PackedVector3Array) -> PackedVector3Array:
	var out := faces.duplicate()
	for i in range(1, faces.size(), 3):
		out[i] = faces[i + 1]
		out[i + 1] = faces[i]
	return out


## A mesh of it, with a normal for each corner if there are any.
static func mesh(faces: PackedVector3Array, normals := PackedVector3Array()) -> ArrayMesh:
	var m := ArrayMesh.new()
	if faces.is_empty():
		return m
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = flipped(faces)
	if normals:
		arrays[Mesh.ARRAY_NORMAL] = flipped(normals)
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return m
