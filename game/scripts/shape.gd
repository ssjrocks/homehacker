class_name Shape
extends RefCounted
## A part designed in the Shapes program: a shape to start from, and then steps that add something or cut
## something away. In millimetres, see Solid. Kept as a JSON file.
##
## A step has a `view` it was drawn in ("top", "front" or "side"), `cut`, a `kind` ("box", "round", "outline"
## or "hole"), its middle x and y in that view, and either w and h, `wide`, `points` around the middle, or
## what it `fits` and whether it is `turned`. `from` and `high` say where along the view it starts and how
## far it goes; `through` cuts all the way.

const FAR := 2000.0

var name := ""
var start := ""  ## of ShapeKit.STARTS
var values := {}
var file := ""  ## of an STL file it starts from, in Paths.stl()
var role := ""  ## what it can be used for: "fin", "nose", "bay", "box" or nothing in particular
var steps: Array = []

var _faces := PackedVector3Array()
var _holes: Array = []
var _normals := PackedVector3Array()
var _known := {}
var _built := false

static var lent := {}  ## STL files that came with a shared build and aren't among the player's: name to bytes
static var _files := {}  ## STL files that were read: name to [when it was changed, faces, error]


func _init(kind := "") -> void:
	start = kind
	values = ShapeKit.values(kind)
	role = ShapeKit.start(kind).role


## Call this after changing anything.
func changed() -> void:
	_built = false


# ---- the solid

func faces() -> PackedVector3Array:
	if not _built:
		_build()
	return _faces


func normals() -> PackedVector3Array:
	if _normals.is_empty() and not faces().is_empty():
		_normals = Triangles.shade(_faces, 32.0)
	return _normals


func mesh() -> ArrayMesh:
	return Solid.mesh(faces(), normals())


## See Triangles.measure.
func facts() -> Dictionary:
	if _known.is_empty() or not _built:
		_known = Triangles.measure(faces())
	return _known


## Holes that something can be bolted to: {at, out, wide} for either end of each, in millimetres.
func holes() -> Array:
	var out := []
	var skin := faces()
	for h in _holes:
		var beside: Vector3 = h[1].cross(Vector3(0.3, 0.5, 0.8)).normalized() * (h[2] / 2 + 0.2)
		for s in [-1, 1]:
			# From far away, or from just outside of a wall that is as thick as it says.
			var from: Vector3 = h[0] + beside + h[1] * s * (FAR if h.size() < 4 else h[3] / 2 + 0.5)
			var hit := Triangles.hit(skin, from, h[1] * -s)
			if hit:
				out.append({"at": h[0] + h[1] * (hit.at - h[0]).dot(h[1]), "out": h[1] * s, "wide": h[2]})
	return out


## The same as a printed part has them: [at, out and width, as seven numbers].
func holes_to_save() -> Array:
	return holes().map(func(h): return [h.at.x, h.at.y, h.at.z, h.out.x, h.out.y, h.out.z, h.wide])


func _build() -> void:
	_built = true
	_normals = PackedVector3Array()
	_known = {}
	var made := ShapeKit.build(start, values)
	var parts: Array = made.parts.duplicate()
	if start == "stl":
		var raw := read_file(file)
		if raw[1]:
			parts.append([Transform3D(Basis.from_scale(Vector3.ONE * values.size / 100.0), Vector3.ZERO) * raw[1], false])
	_holes = made.holes.duplicate()
	for s in steps:
		var z0: float = -FAR if s.through else s.from
		var z1: float = FAR if s.through else s.from + s.high
		if s.cut and s.view == "front":  # a little more than the surface it starts from
			z0 -= 0.01
		elif s.cut:
			z1 += 0.01
		for line in outlines(s):
			parts.append([Solid.seen(Solid.prism(line, z0, z1), s.view), s.cut])
		if s.kind == "hole" and ShapeKit.FITS[s.fits].get("screw", false) and s.through:
			_holes.append([in_view(Vector2(s.x, s.y), 0.0, s.view), along(s.view), ShapeKit.FITS[s.fits].wide])
	_faces = Solid.combine(parts)


## The lines of a step in its view, ready to become a solid.
static func outlines(s: Dictionary) -> Array:
	var at := Vector2(s.x, s.y)
	match s.kind:
		"box": return [Solid.tidy(Solid.rect(maxf(s.w, 0.1), maxf(s.h, 0.1), 0.0, at))]
		"round": return [Solid.ring(maxf(s.wide, 0.1), at)]
		"hole": return ShapeKit.fit(s.fits, at, s.turned)
	var line := Solid.tidy(PackedVector2Array(s.points.map(func(p): return at + Vector2(p[0], p[1]))))
	return [line] if line.size() > 2 and absf(Solid.area(line)) > 0.01 and Geometry2D.triangulate_polygon(line) else []


## A point of a view as a point of the shape.
static func in_view(p: Vector2, deep: float, view: String) -> Vector3:
	match view:
		"front": return Vector3(p.x, deep, p.y)
		"side": return Vector3(deep, p.x, p.y)
	return Vector3(p.x, p.y, deep)


## The other way round: x and y in the view, z along it.
static func from_view(p: Vector3, view: String) -> Vector3:
	match view:
		"front": return Vector3(p.x, p.z, p.y)
		"side": return Vector3(p.y, p.z, p.x)
	return p


## Which way a view is measured.
static func along(view: String) -> Vector3:
	return {"front": Vector3(0, 1, 0), "side": Vector3(1, 0, 0)}.get(view, Vector3(0, 0, 1))


# ---- steps

static func new_step(kind: String, view: String, cut: bool) -> Dictionary:
	var s := {"kind": kind, "view": view, "cut": cut, "x": 0.0, "y": 0.0, "from": 0.0, "high": 5.0, "through": cut}
	match kind:
		"box": s.merge({"w": 10.0, "h": 10.0})
		"round": s.merge({"wide": 10.0})
		"outline": s.merge({"points": []})
		"hole": s.merge({"fits": "m3", "turned": false})
	return s


static func describe(s: Dictionary) -> String:
	var what := ""
	match s.kind:
		"box": what = "Box %s x %s" % [Ui.num(s.w), Ui.num(s.h)]
		"round": what = "Round %s" % Ui.num(s.wide)
		"outline": what = "Outline"
		"hole": return ShapeKit.FITS[s.fits].name
	return ("Cut: " if s.cut else "Add: ") + what.to_lower()


# ---- STL files

static func file_bytes(file_: String) -> PackedByteArray:
	var at := Paths.stl().path_join(file_)
	return FileAccess.get_file_as_bytes(at) if FileAccess.file_exists(at) else lent.get(file_, PackedByteArray())


## [when it was changed, faces, what is wrong with it]
static func read_file(file_: String) -> Array:
	var at := Paths.stl().path_join(file_)
	var there := file_ != "" and FileAccess.file_exists(at)
	if not there and not lent.has(file_):
		return [0, PackedVector3Array(), "The file %s is gone." % file_]
	var when := FileAccess.get_modified_time(at) if there else 0
	if not _files.has(file_) or _files[file_][0] != when:
		var got := Triangles.read_stl(file_bytes(file_))
		var error: String = got.get("error", "")
		var skin: PackedVector3Array = got.get("faces", PackedVector3Array())
		if skin:
			var m := Triangles.measure(skin)
			if m.open > 0:
				error = "The skin of this shape has holes in it (%s don't meet). A printer couldn't tell inside from outside." % Ui.count(m.open, "edge")
				skin = PackedVector3Array()
			else:
				if m.volume < 0.0:
					skin = Solid.flipped(skin)
				# Onto the middle of the bed.
				skin = Solid.moved(skin, -Vector3((m.low.x + m.high.x) / 2, (m.low.y + m.high.y) / 2, m.low.z))
		_files[file_] = [when, skin, error]
	return _files[file_]


## Writes the shape for other programs, and for real printers. Returns the name of the file.
func export_stl() -> String:
	var f := FileAccess.open(Paths.stl().path_join(name.validate_filename() + ".stl"), FileAccess.WRITE)
	if f == null:
		return ""
	f.store_buffer(Triangles.write_stl(faces()))
	return f.get_path().get_file()


# ---- files

func to_save() -> Dictionary:
	return {"shape": 1, "start": start, "values": values, "file": file, "role": role, "steps": steps}.duplicate(true)


static func from_save(d: Dictionary) -> Shape:
	var s := Shape.new()
	s.take(d)
	return s


## Becomes what was saved. What can't be is left out.
func take(d: Dictionary) -> void:
	start = d.start if ShapeKit.STARTS.has(d.get("start", "")) else ""
	values = ShapeKit.checked(start, d.get("values", {}))
	file = d.get("file", "")
	role = d.get("role", ShapeKit.start(start).role)
	steps = []
	for t in d.get("steps", []):
		if t is Dictionary and t.get("kind", "") in ["box", "round", "outline", "hole"]:
			var good := new_step(t.kind, t.get("view", "top"), t.get("cut", true))
			for k in good:
				if typeof(t.get(k)) == typeof(good[k]) or good[k] is float and t.get(k) is int:
					good[k] = t[k]
			if good.view in ["top", "front", "side"] and (good.kind != "hole" or ShapeKit.FITS.has(good.fits)):
				steps.append(good.duplicate(true))
	changed()


static func files() -> Array:
	var out := Array(DirAccess.get_files_at(Paths.shapes())).filter(func(f): return f.get_extension() == "json").map(func(f): return f.get_basename())
	out.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) < 0)
	return out


static func stl_files() -> Array:
	var out := Array(DirAccess.get_files_at(Paths.stl())).filter(func(f): return f.get_extension().to_lower() == "stl")
	out.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) < 0)
	return out


static func file_of(name_: String) -> String:
	return Paths.shapes().path_join(name_.validate_filename() + ".json")


## Null when there is none, or it can't be read.
static func open(name_: String) -> Shape:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(file_of(name_))) if FileAccess.file_exists(file_of(name_)) else null
	if not d is Dictionary or not d.has("shape"):
		return null
	var s := from_save(d)
	s.name = name_
	return s


func store() -> void:
	var f := FileAccess.open(file_of(name), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(to_save(), " "))


## "Rocket fin", "Rocket fin 2": a name no design has yet.
static func new_name(like: String) -> String:
	var all := files()
	var out := like
	var i := 2
	if like in all and like.get_slice(" ", like.get_slice_count(" ") - 1).is_valid_int():
		like = like.left(like.rfind(" "))
	while out in all:
		out = "%s %d" % [like, i]
		i += 1
	return out
