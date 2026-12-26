class_name SharedPrints
## Printed parts in a shared file. What goes along is their design, not the plastic: whoever opens the file gets it
## among their own shapes and prints it. Shapes that are an STL file bring that file.
##
## The game that opens it builds the shape anew from the design. So its mesh, and what the part can do, never
## come from a stranger.

const MOST := 12  ## different parts in one file
const MOST_STEPS := 100
const MOST_POINTS := 400
const MOST_STL := 3_000_000  ## bytes of one, unpacked
const FAR := 2000.0  ## mm


## A part as it is written into a file.
static func pack(goods: String) -> Dictionary:
	var r: Dictionary = Prints.made[goods]
	var out := {}
	for k in ["name", "role", "start", "values", "down", "infill", "stuff", "bands", "grams"]:
		out[k] = r[k]
	var s := Shape.from_save({"start": r.start, "values": r.values, "file": r.get("file", ""), "role": r.role, "steps": r.get("steps", [])})
	out.steps = s.steps
	var raw := PackedByteArray()
	if Prints.name_of(s.faces()) != r.mesh:  # the file has changed since, or it was printed before steps were kept
		raw = Triangles.write_stl(Prints.faces(r.mesh))
		out.merge({"start": "stl", "values": {"size": 100.0}, "steps": []}, true)
	elif s.start == "stl":
		raw = Shape.file_bytes(s.file)
	if raw:
		out.stl = Marshalls.raw_to_base64(raw.compress(FileAccess.COMPRESSION_DEFLATE))
	return out


## Makes a part out of a file known to the game, without writing anything. Returns its goods, or "" with the
## reason in `s.trouble`.
static func unpack(s: Shared, d: Dictionary) -> String:
	var roles := ShapeKit.STARTS.values().map(func(o): return o.role) + [""]
	var called := s._text(d, "name", 28).validate_filename().lstrip(". ")
	var r := {"name": called if called else "Printed part", "role": s._one(d, "role", roles, ""), "start": s._one(d, "start", ShapeKit.STARTS.keys()), "file": "",
		"infill": s._near(d, "infill", [0.15, 0.4, 1.0], 0.15), "stuff": s._one(d, "stuff", Prints.STUFF.keys(), "pla"), "grams": s._num(d, "grams", 0.0, 5000.0, 0.0), "bands": [], "steps": []}
	for b in s._list(d, "bands", 6, TYPE_ARRAY):
		if b.size() != 2 or not b[1] is String or not Shared._matches("^[0-9a-f]{6}\\z", b[1]):
			s._no(Shared.NONSENSE % "colors")
			return ""
		r.bands.append([s._num({"colors": b[0]}, "colors", 0.0, FAR), b[1]])
	if r.bands.is_empty():
		r.bands = [[0.0, "ff7a1a"]]
	var down := _point(s, d.get("down"), 3, 1.0)
	if s.trouble == "" and down.length() < 0.5:
		s._no(Shared.NONSENSE % "the side it stands on")
	for t in s._list(d, "steps", MOST_STEPS):
		r.steps.append(_step(s, t))
	var values := s._dict(d, "values", {})
	if s.trouble:
		return ""
	r.down = [down.x, down.y, down.z]
	r.values = ShapeKit.checked(r.start, values)
	if r.start == "stl":
		var raw := _raw(d.get("stl"))
		if Triangles.read_stl(raw).get("faces", PackedVector3Array()).is_empty():
			s._no(Shared.NONSENSE % "a printed part")
			return ""
		r.file = "%s %s.stl" % [r.name, Prints.hash_of(raw).left(6)]
		Shape.lent[r.file] = raw
	var shape := shape_of(r)
	var skin := shape.faces()
	var box: Vector3 = Vector3.INF if skin.is_empty() else shape.facts().high - shape.facts().low
	if maxf(box.x, maxf(box.y, box.z)) > 400.0 or shape.facts().volume <= 0.0:
		s._no(Shared.NONSENSE % "a printed part")
		return ""
	r.holes = shape.holes_to_save()
	r.mesh = Prints.lend(skin)
	return Prints.add(r)


static func shape_of(r: Dictionary) -> Shape:
	var out := Shape.from_save(r)
	out.name = r.name
	return out


static func _raw(text: Variant) -> PackedByteArray:
	if not text is String or text.length() % 4 or not Shared._matches("^[A-Za-z0-9+/]++={0,2}\\z", text):
		return PackedByteArray()
	return Marshalls.base64_to_raw(text).decompress_dynamic(MOST_STL, FileAccess.COMPRESSION_DEFLATE)


static func _point(s: Shared, from: Variant, size: int, far: float) -> Vector3:
	var out := Vector3.ZERO
	if not from is Array or from.size() != size:
		s._no(Shared.NONSENSE % "a printed part")
		return out
	for i in size:
		out[i] = s._num({"a printed part": from[i]}, "a printed part", -far, far)
	return out


static func _step(s: Shared, t: Dictionary) -> Dictionary:
	var out := Shape.new_step(s._one(t, "kind", ["box", "round", "outline", "hole"]), s._one(t, "view", ["top", "front", "side"]), s._flag(t, "cut", true))
	for k in out:
		if out[k] is float:
			out[k] = s._num(t, k, -FAR, FAR, out[k])
		elif out[k] is bool:
			out[k] = s._flag(t, k, out[k])
	if out.kind == "hole":
		out.fits = s._one(t, "fits", ShapeKit.FITS.keys())
	elif out.kind == "outline":
		for p in s._list(t, "points", MOST_POINTS, TYPE_ARRAY):
			var at := _point(s, p, 2, FAR)
			out.points.append([at.x, at.y])
	return out


## Puts the designs of these parts among the player's own, and returns what they are called there. One that is
## there already stays the only one.
static func keep(all: Dictionary) -> Array:
	var out := []
	for g in all:
		var r: Dictionary = Prints.made[g]
		var shape := shape_of(r)
		if r.file and not FileAccess.file_exists(Paths.stl().path_join(r.file)):
			var f := FileAccess.open(Paths.stl().path_join(r.file), FileAccess.WRITE)
			if f:
				f.store_buffer(Shape.lent[r.file])
		Prints.keep(shape.faces())  # what is planned with it can be seen before it is printed
		var same := Shape.files().filter(func(n):
			var o := Shape.open(n)
			return (n == r.name or n.begins_with(r.name + " ")) and o and Prints.name_of(o.faces()) == r.mesh)
		if same:
			shape.name = same[0]
		else:
			shape.name = Shape.new_name(r.name)
			shape.store()
		if not shape.name in out:
			out.append(shape.name)
	return out


## "My fin (PLA, 15 % inside)"
static func words(goods: String) -> String:
	var r: Dictionary = Prints.made[goods]
	return "%s (%s, %s)" % [r.name, Prints.STUFF[r.stuff].name, "solid" if r.infill >= 1.0 else "%d %% inside" % roundi(r.infill * 100)]
