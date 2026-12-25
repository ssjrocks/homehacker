class_name CircuitBoard
extends ProtoBoard
## A circuit board from the player's own design. Its holes are the pads of the design, joined by the
## copper that really came out of the factory, and a part only has contact where it is soldered.

const ROW := 100  ## what a pad has for a row: its column is its place in the design's list of pads
const NEAR := 0.4  ## how far from a pad, in mm, still means that pad

var pcb: Pcb
var design := {}  ## as it was ordered
var cuts: Array = []  ## of {track, x, y}: where the player's knife went through a track

var _made := PackedInt32Array()  ## which copper each pad is part of, and then each track
var _coppers := 0


func _init(design_: Dictionary) -> void:
	super("")
	which = "pcb"
	design = design_
	pcb = Pcb.from_save(design)
	_begin(pcb.name, Vector3(pcb.w, pcb.thick, pcb.h) * MM, pcb.mass())
	_etch()


## Works out what is joined, from the copper that is left.
func _etch() -> void:
	_made = pcb.made(left_of(pcb.tracks, cuts))
	_coppers = 0
	for n in _made:
		_coppers = maxi(_coppers, n + 1)


## The pieces of the tracks once some are cut.
static func left_of(tracks: Array, cuts_: Array) -> Array:
	var out := []
	for i in tracks.size():
		var t: Dictionary = tracks[i]
		var a := Vector2(t.x1, t.y1)
		var b := Vector2(t.x2, t.y2)
		var here := cuts_.filter(func(c): return c.track == i).map(func(c): return a.distance_to(Vector2(c.x, c.y)))
		here.sort()
		var gap: float = 0.3 + t.w / 2
		var from := 0.0
		for c in here + [a.distance_to(b) + gap]:
			if c - gap > from or here.is_empty():
				var one := t.duplicate()
				var p := a.move_toward(b, from)
				var q := a.move_toward(b, c - gap)
				one.merge({"x1": p.x, "y1": p.y, "x2": q.x, "y2": q.y}, true)
				out.append(one)
			from = c + gap
	return out


# ---- pads for holes

func hole_pos(col: float, _y: float) -> Vector3:
	var p: Dictionary = pcb.pads()[int(col)]
	return _spot(Vector2(p.x, p.y))


## A point of the design on the board.
func _spot(at: Vector2) -> Vector3:
	return Vector3((at.x - pcb.w / 2) * MM, TOP, (at.y - pcb.h / 2) * MM)


## And a point on the board in the design.
func drawn_at(local: Vector3) -> Vector2:
	return Vector2(local.x / MM + pcb.w / 2, local.z / MM + pcb.h / 2)


func grid(local: Vector3) -> Vector2:
	return drawn_at(local) / Pcb.P


func place(at: Vector2) -> Vector3:
	return _spot(at * Pcb.P)


## Pads beyond the edge were never made.
func has_hole(c: int, y: int) -> bool:
	return y == ROW and c >= 0 and c < pcb.pads().size() and _made[c] >= 0


func hole_at(local: Vector3) -> Vector2i:
	var at := drawn_at(local)
	var all := pcb.pads()
	var best := -1
	var near := INF
	for i in all.size():
		var p: Dictionary = all[i]
		var off := (Vector2(p.x, p.y) - at).abs() - Vector2(p.w, p.h) / 2
		var far := maxf(off.x, off.y)
		if far < NEAR and far < near and _made[i] >= 0:
			near = far
			best = i
	return Vector2i(best, ROW) if best >= 0 else Vector2i(-1, -1)


func pins_of(d: Dictionary) -> Dictionary:
	var out := {}
	var i := pcb.find(d.ref)
	var all := pcb.pads()
	for k in all.size():
		if all[k].part == i:
			out[all[k].pin] = Vector2i(k, ROW)
	return out


func strip(h: Vector2i) -> int:
	return number(h)


func number(h: Vector2i) -> int:
	return BoardSim.COPPER + (_made[h.x] if _made[h.x] >= 0 else _coppers + h.x)


## A pin that isn't soldered hangs in the air, with a number that nothing else has.
func pin_number(d: Dictionary, pin: String, h: Vector2i) -> int:
	return number(h) if joined(d, pin) else BoardSim.COPPER + _coppers + h.x


func joined(d: Dictionary, pin: String) -> bool:
	return not d.loose and pin in d.joints


func has_joint(d: Dictionary, pin: String) -> bool:
	return pin in d.joints


func spot_name(h: Vector2i) -> String:
	var p: Dictionary = pcb.pads()[h.x]
	return "%s %s" % [pcb.parts[p.part].ref, Parts.pin_label(p.pin)]


## The pads that hang on the same copper as this one.
func along(h: Vector2i) -> Array:
	return range(pcb.pads().size()).filter(func(i): return _made[i] == _made[h.x]).map(func(i): return Vector2i(i, ROW))


## The part whose pin is on a pad, or nothing.
func part_on(h: Vector2i) -> Dictionary:
	return part_at(pcb.parts[pcb.pads()[h.x].part].ref)


func has_solder(h: Vector2i) -> bool:
	return pcb.pads()[h.x].pin in part_on(h).get("joints", [])


# ---- parts in their places

func part_at(ref: String) -> Dictionary:
	for d in parts:
		if d.ref == ref:
			return d
	return {}


## The parts of the design that aren't on the board yet, by their place in its list.
func missing() -> Array:
	return range(pcb.parts.size()).filter(func(i): return part_at(pcb.parts[i].ref).is_empty())


## The empty place under a point, or -1.
func empty_at(local: Vector3) -> int:
	var at := drawn_at(local)
	var best := -1
	for i in missing():
		if pcb.area_of(i).grow(0.4).has_point(at) and (best < 0 or pcb.area_of(i).get_area() < pcb.area_of(best).get_area()):
			best = i
	return best


## The part that is in the way of another one, by its number in the design, or -1.
func in_the_way_of(i: int) -> int:
	for j in pcb.parts.size():
		if j != i and part_at(pcb.parts[j].ref) and pcb.clash(i, j):
			return j
	return -1


## Puts the part on that belongs in a place. It isn't soldered yet.
func fit_part(i: int) -> int:
	var d: Dictionary = pcb.parts[i]
	var n := {"kind": d.kind, "ref": d.ref}
	for k in ["value", "color"]:
		if d.has(k):
			n[k] = d[k]
	return add_part(n)


func fits(d: Dictionary) -> bool:
	var i := pcb.find(d.get("ref", ""))
	return i >= 0 and pcb.parts[i].kind == d.kind and part_at(d.ref).get("id", -1) == d.get("id", -1) and in_the_way_of(i) < 0


func _set_up(d: Dictionary) -> void:
	super(d)
	d.joints = []


## Every pin of the part, or as many as have a pad.
func solder(id: int) -> void:
	var d := find(id)
	if d.has("joints"):
		var at := pins_of(d)
		d.joints = at.keys().filter(func(n): return has_hole(at[n].x, ROW))
		d.loose = false
		_look_over(d)
		rebuild()
	else:
		super(id)


## Joins one pin to its pad. False when there is no pin there, or it was joined already.
func solder_pad(h: Vector2i) -> bool:
	var d := part_on(h)
	if d.is_empty() or has_solder(h):
		return false
	d.joints.append(pcb.pads()[h.x].pin)
	d.loose = false
	_look_over(d)
	rebuild()
	return true


## Notes whether all of a part's pins are joined.
func _look_over(d: Dictionary) -> void:
	var at := pins_of(d)
	d.soldered = at.keys().all(func(n): return n in d.joints or not has_hole(at[n].x, ROW))


func replace_part(id: int) -> int:
	var d := find(id)
	if d:
		d.joints = []
		d.soldered = false
	return super(id)


## Pins that sit on a pad and aren't soldered.
func dry_pins() -> int:
	var n := 0
	for d in parts:
		var at := pins_of(d)
		n += at.keys().filter(func(p): return not p in d.joints and has_hole(at[p].x, ROW)).size()
	return n


## A wire goes from pad to pad, also where there is a pin already, and is soldered at once.
func add_wire(a: Vector2i, b: Vector2i, wire_color: String) -> int:
	if a == b or not has_hole(a.x, a.y) or not has_hole(b.x, b.y):
		return -1
	wires.append({"id": next_id, "c": a.x, "y": a.y, "c2": b.x, "y2": b.y, "color": wire_color, "soldered": true, "loose": false})
	next_id += 1
	rebuild()
	return next_id - 1


## A pad with a pin on it can still take a wire, so it counts as the part's.
func taken() -> Dictionary:
	var out := {}
	for w in wires:
		out[Vector2i(w.c, w.y)] = w.id
		out[Vector2i(w.c2, w.y2)] = w.id
	for d in parts:
		for h in pins_of(d).values():
			out[h] = d.id
	return out


## One pin with solder is enough to hold a part.
func shake(g: float) -> int:
	var n := 0
	for d in parts:
		if d.joints.is_empty() and not d.loose and randf() < clampf((g - 5.0) / 40.0, 0.0, 1.0):
			d.loose = true
			n += 1
	if n > 0:
		rebuild()
	return n


func payload_mass() -> float:
	var m := pcb.mass() + wires.size() * 0.0003
	for d in parts:
		m += Parts.INFO[d.kind].mass
	return m


# ---- the knife

## The track under a point, on the front first: [its place in the design, the point on it], or nothing.
func track_at(local: Vector3) -> Array:
	var at := drawn_at(local)
	for side in 2:
		for i in pcb.tracks.size():
			var t: Dictionary = pcb.tracks[i]
			var on := Geometry2D.get_closest_point_to_segment(at, Vector2(t.x1, t.y1), Vector2(t.x2, t.y2))
			if t.layer == side and on.distance_to(at) < t.w / 2 + 0.25 and not cuts.any(func(c): return c.track == i and Vector2(c.x, c.y).distance_to(on) < 1.0):
				return [i, on]
	return []


func cut(track: int, at: Vector2) -> void:
	cuts.append({"track": track, "x": at.x, "y": at.y})
	_etch()
	_show_faces()
	rebuild()


# ---- drawing

func _build_pcb() -> void:
	var paint: Color = Pcb.COLORS[pcb.color]
	MeshKit.box(self, size, MeshKit.mat(paint.lerp(Color(0.6, 0.55, 0.35), 0.35), 0.6), Vector3(0, TOP - size.y / 2, 0))
	for side in 2:
		var q := PlaneMesh.new()
		q.size = Vector2(size.x, size.z)
		var m := StandardMaterial3D.new()
		m.roughness = 0.35
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
		var f := MeshKit.add(self, q, m, Vector3(0, TOP + 0.00003 if side == 0 else TOP - size.y - 0.00003, 0), Vector3(0, 0, 180 * side))
		f.name = "face%d" % side
	for x in [-1, 1]:
		for z in [-1, 1]:
			MeshKit.cyl(self, 0.0018, TOP - size.y, MeshKit.mat(Color(0.9, 0.9, 0.85)), Vector3(x * (size.x / 2 - 0.002), (TOP - size.y) / 2, z * (size.z / 2 - 0.002)))
	_show_faces()


func _show_faces() -> void:
	for side in 2:
		get_node("face%d" % side).material_override.albedo_texture = PcbFace.texture(pcb, cuts, side == 1)


func as_laid(d: Dictionary) -> Dictionary:
	var p: Dictionary = pcb.parts[pcb.find(d.ref)]
	var out := d.duplicate()
	out.merge({"c": 0, "y": 0}, true)
	if p.has("span"):
		var to := Parts.turn(p.span, 0, p.rot)
		out.merge({"c2": to.x, "y2": to.y}, true)
	else:
		out.rot = p.rot
	return out


## A part of the design as it would look in its place.
func ghost(i: int) -> Node3D:
	var d: Dictionary = pcb.parts[i].duplicate()
	var m := Parts.build(as_laid(d))
	m.position = seat(d)
	return m


func seat(d: Dictionary) -> Vector3:
	var p: Dictionary = pcb.parts[pcb.find(d.ref)]
	return _spot(Vector2(p.x, p.y))


func footprint(d: Dictionary) -> Rect2:
	var r := pcb.area_of(pcb.find(d.ref))
	return Rect2(r.position / Pcb.P, r.size / Pcb.P)


# ---- saving

func to_save() -> Dictionary:
	var out := super()
	out.merge({"size": "pcb", "design": design, "cuts": cuts.duplicate(true)}, true)
	return out


func from_save(s: Dictionary) -> void:
	cuts = s.get("cuts", [])
	for c in cuts:
		c.track = int(c.track)
	_etch()
	# Parts whose place is gone, should a later version draw them differently, are left out.
	s.parts = s.get("parts", []).filter(func(d): return pcb.find(d.get("ref", "")) >= 0)
	super(s)


func restore(layout: Dictionary) -> void:
	if cuts != layout.get("cuts", cuts):
		cuts = layout.cuts.duplicate(true)
		_etch()
		_show_faces()
	super(layout)
