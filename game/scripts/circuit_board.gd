class_name CircuitBoard
extends ProtoBoard
## A circuit board from the player's own design. Its holes are the pads of the design, joined by the
## copper that really came out of the factory, and a part only has contact where it is soldered.
## A connector on it has further holes, its contacts, which take wires and plugs without solder.

signal melted(at: Vector3)  ## paste under a part became solder
signal cooked(id: int)  ## a part got too hot

const ROW := 100  ## what a pad has for a row: its column is its place in the design's list of pads
const CONTACT := 101  ## the row of what a connector on that pad offers
const NEAR := 0.4  ## how far from a pad, in mm, still means that pad
const AIR := 7.0  ## how far hot air reaches, in mm
const AIR_HOT := 390.0  ## degrees where it comes out
const MELTS := 217.0
const TOO_HOT := 330.0

var pcb: Pcb
var design := {}  ## as it was ordered
var cuts: Array = []  ## of {track, x, y}: where the player's knife went through a track
var pasted: Array = []  ## pads with solder paste on them that hasn't melted yet
var warm := {}  ## parts that hot air has been on, by id: degrees Celsius

var _made := PackedInt32Array()  ## which copper each pad is part of, and then each track
var _coppers := 0
var _muffled := {}  ## by a part's number on the design: whether copper lies under its antenna
var _aired := {}  ## parts that hot air is on right now: these don't cool


func _init(design_: Dictionary) -> void:
	super("")
	which = "pcb"
	design = design_
	pcb = Pcb.from_save(design)
	_begin(pcb.name, Vector3(pcb.w, pcb.thick, pcb.h) * MM, pcb.mass())
	_etch()


func muffled(ref: String) -> bool:
	if not _muffled.has(ref):
		_muffled[ref] = ref != "" and pcb.muffled(pcb.find(ref))
	return _muffled[ref]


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

func hole_pos(col: float, y: float) -> Vector3:
	var p: Dictionary = pcb.pads()[int(col)]
	var at := _spot(Vector2(p.x, p.y))
	if int(y) != CONTACT:
		return at
	var d: Dictionary = pcb.parts[p.part]
	var c: Vector3 = Parts.of(d).contact
	var out := Pcb.turned(Vector2(c.x, c.z), d.rot)
	return at + Vector3(out.x, c.y, out.y) * MM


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
	if c < 0 or c >= pcb.pads().size():
		return false
	return _made[c] >= 0 if y == ROW else y == CONTACT and Parts.of(pcb.parts[pcb.pads()[c].part]).has("contact") and not part_on(Vector2i(c, ROW)).is_empty()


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


## The contact of a connector under a point, for a wire or a plug, or else the pad there.
func contact_at(local: Vector3) -> Vector2i:
	var at := drawn_at(local)
	for d in parts:
		var i := pcb.find(d.get("ref", ""))
		if i >= 0 and Parts.of(d).has("contact") and pcb.area_of(i).grow(0.6).has_point(at):
			var best := Vector2i(-1, -1)
			var near := INF
			for h in pins_of(d).values():
				var far := at.distance_to(drawn_at(hole_pos(h.x, ROW)))
				if far < near:
					near = far
					best = Vector2i(h.x, CONTACT)
			return best
	return hole_at(local)


func pins_of(d: Dictionary) -> Dictionary:
	if not d.has("ref"):
		return Parts.pins_of(d)  # it is plugged in: its columns run along the connector's pads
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
	if h.y == CONTACT:
		var d := part_on(h)
		if d.is_empty() or not joined(d, pcb.pads()[h.x].pin):
			return BoardSim.COPPER + _coppers + pcb.pads().size() + h.x
	return BoardSim.COPPER + (_made[h.x] if _made[h.x] >= 0 else _coppers + h.x)


## A pin that isn't soldered hangs in the air, with a number that nothing else has.
func pin_number(d: Dictionary, pin: String, h: Vector2i) -> int:
	return number(h) if joined(d, pin) else BoardSim.COPPER + _coppers + h.x


func joined(d: Dictionary, pin: String) -> bool:
	return not d.loose and (not d.has("ref") or pin in d.joints)


## Flat parts have no hole for the solder to show in: theirs is drawn with the paste.
func has_joint(d: Dictionary, pin: String) -> bool:
	return pin in d.get("joints", []) and not Parts.of(d).get("smd", false)


func spot_name(h: Vector2i) -> String:
	var p: Dictionary = pcb.pads()[h.x]
	return "%s %s" % [pcb.parts[p.part].ref, Parts.pin_label(p.pin)]


## The pads that hang on the same copper as this one.
func along(h: Vector2i) -> Array:
	return range(pcb.pads().size()).filter(func(i): return number(Vector2i(i, ROW)) == number(h)).map(func(i): return Vector2i(i, ROW))


## The part whose pin is on a pad, or nothing.
func part_on(h: Vector2i) -> Dictionary:
	return part_at(pcb.parts[pcb.pads()[h.x].part].ref)


func has_solder(h: Vector2i) -> bool:
	return pcb.pads()[h.x].pin in part_on(h).get("joints", [])


func is_small(h: Vector2i) -> bool:
	return pcb.pads()[h.x].hole <= 0.0


func has_paste(h: Vector2i) -> bool:
	return h.x in pasted


## The pins of a part that stand in paste.
func wet_pins(d: Dictionary) -> Array:
	var at := pins_of(d)
	return at.keys().filter(func(n): return at[n].x in pasted)


## True when a place of the design has a small pad that is still without paste.
func unpasted(i: int) -> bool:
	var all := pcb.pads()
	return range(all.size()).any(func(k): return all[k].part == i and all[k].hole <= 0.0 and _made[k] >= 0 and not k in pasted)


## Small pads that have neither paste nor a part on them.
func unpasted_pads() -> int:
	var all := pcb.pads()
	return range(all.size()).filter(func(k): return all[k].hole <= 0.0 and _made[k] >= 0 and not k in pasted and part_on(Vector2i(k, ROW)).is_empty()).size()


## Soldered, screwed in and in a battery socket is safe. What only sits on pins isn't.
func loose_count() -> int:
	return (parts + wires).filter(func(d): return not d.soldered if d.has("ref") else not _held(d)).size()


## Puts solder paste on a pad. Not on one that has a part on it already.
func paste(h: Vector2i) -> bool:
	if not has_hole(h.x, h.y) or h.y != ROW or not is_small(h) or h.x in pasted or not part_on(h).is_empty():
		return false
	pasted.append(h.x)
	_redraw()
	changed.emit()
	return true


## Paste on every pad that takes it, through a stencil.
func paste_all() -> int:
	var n := 0
	for i in pcb.pads().size():
		var h := Vector2i(i, ROW)
		if is_small(h) and has_hole(i, ROW) and not i in pasted and part_on(h).is_empty():
			pasted.append(i)
			n += 1
	if n:
		_redraw()
		changed.emit()
	return n


## Hot air on a point of the board. Paste under a part melts when that is warm enough, all of its
## pads at once. Returns the hottest part there and how hot it is: [id, degrees].
func blow(local: Vector3, delta: float) -> Array:
	var at := drawn_at(local)
	var top := []
	for d in parts:
		if not d.has("ref") or not Parts.of(d).get("smd", false):
			continue
		var area := pcb.area_of(pcb.find(d.ref))
		var far := at.distance_to(at.clamp(area.position, area.end))
		if far > AIR:
			continue
		var was: float = warm.get(d.id, 25.0)
		var now := was + (AIR_HOT - was) * (1.0 - exp(-0.42 * (1.0 - far / AIR) * delta))
		warm[d.id] = now
		_aired[d.id] = true
		if top.is_empty() or now > top[1]:
			top = [d.id, now]
		if was < MELTS and now >= MELTS:
			_melt(d)
		if was < TOO_HOT and now >= TOO_HOT and not d.kind in ["resistor", "capacitor", "usb"] and not looks.get(d.id, {}).get("broken", false):
			sim.break_part(d.id)
			rebuild()
			cooked.emit(d.id)
	return top


func _melt(d: Dictionary) -> void:
	var at := pins_of(d)
	var wet := wet_pins(d)
	if wet.is_empty():
		return
	for n in wet:
		pasted.erase(at[n].x)
		if not n in d.joints:
			d.joints.append(n)
	d.loose = false
	_look_over(d)
	rebuild()
	melted.emit(hole_pos(at[wet[0]].x, ROW))


func _process(delta: float) -> void:
	super(delta)
	for id in warm.keys():
		if _aired.has(id):
			continue
		warm[id] = 25.0 + (warm[id] - 25.0) * exp(-0.12 * delta)
		if warm[id] < 26.0:
			warm.erase(id)
	_aired.clear()


# ---- parts in their places

func part_at(ref: String) -> Dictionary:
	for d in parts:
		if d.get("ref", "") == ref:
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
func fit_part(i: int, used := {}) -> int:
	var d: Dictionary = pcb.parts[i]
	var n := {"kind": d.kind, "ref": d.ref}
	for k in ["pack", "value", "color"]:
		if d.has(k):
			n[k] = d[k]
	n.merge(used)
	return add_part(n)


## What goes into a connector there, as a part with its holes: {} when it takes no such thing. The
## second lead is left out where it is up to the player.
func plug_at(kind: String, h: Vector2i) -> Dictionary:
	if h.y != CONTACT:
		return {}
	var on := part_on(h)
	var info := Parts.of(on)
	if not kind in info.get("takes", []):
		return {}
	var first: int = pins_of(on).values()[0].x
	if info.get("keyed", false):
		return {"kind": kind, "c": first, "y": CONTACT, "c2": first + 1, "y2": CONTACT}
	if Parts.INFO[kind].has("leads"):
		return {"kind": kind, "c": h.x, "y": CONTACT}
	# As near to where the mouse is as its row of pins allows.
	var most: int = first + info.pins.size() - Parts.INFO[kind].pins.size()
	return {"kind": kind, "c": clampi(h.x, first, most), "y": CONTACT, "rot": 0} if most >= first else {}


## The things that a connector on the board takes and that aren't in one yet.
func pluggable() -> Array:
	var out := {}
	var full := taken()
	for d in parts:
		if d.has("ref") and Parts.of(d).has("contact") and not pins_of(d).values().any(func(h): return full.has(Vector2i(h.x, CONTACT))):
			for k in Parts.of(d).takes:
				out[k] = true
	return out.keys()


## Whether anything is plugged into a part.
func in_use(id: int) -> bool:
	var d := find(id)
	var full := taken()
	return d.has("ref") and Parts.of(d).has("contact") and pins_of(d).values().any(func(h): return full.has(Vector2i(h.x, CONTACT)))


func fits(d: Dictionary) -> bool:
	if not d.has("ref"):
		var full := taken()
		var at := pins_of(d).values()
		return at.size() > 1 and at.all(func(h): return has_hole(h.x, h.y) and h.y == CONTACT and full.get(h, d.get("id", -1)) == d.get("id", -1) and d.kind in Parts.of(part_on(h)).takes) \
			and at[0] != at[-1] and (part_on(at[0]) == part_on(at[-1]) or d.has("c2"))
	var i := pcb.find(d.get("ref", ""))
	return i >= 0 and pcb.parts[i].kind == d.kind and pcb.parts[i].get("pack", "") == d.get("pack", "") and part_at(d.ref).get("id", -1) == d.get("id", -1) and in_the_way_of(i) < 0


func _set_up(d: Dictionary) -> void:
	super(d)
	if d.has("ref"):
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
	if d.is_empty() or has_solder(h) or h.y != ROW or Parts.of(d).get("under", false):
		return false
	pasted.erase(h.x)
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
	for d in parts.filter(func(o): return o.has("ref")):
		var at := pins_of(d)
		n += at.keys().filter(func(p): return not p in d.joints and has_hole(at[p].x, ROW)).size()
	return n


## A wire goes from pad to pad, also where there is a pin already, and is soldered at once. On a
## connector it is only pushed on, or screwed in, and there is room for one.
func add_wire(a: Vector2i, b: Vector2i, wire_color: String) -> int:
	var full := taken()
	for h in [a, b]:
		if not has_hole(h.x, h.y) or h.y == CONTACT and (full.has(h) or Parts.of(part_on(h)).get("keyed", false)):
			return -1
	if a == b:
		return -1
	wires.append({"id": next_id, "c": a.x, "y": a.y, "c2": b.x, "y2": b.y, "color": wire_color, "soldered": a.y == ROW and b.y == ROW, "loose": false})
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


## One pin with solder is enough to hold a part. Plugs and wires come off a pin header, but not out
## of a battery socket or a screw terminal.
func shake(g: float) -> int:
	var n := 0
	for d in parts + wires:
		var holds: bool = not d.joints.is_empty() if d.has("ref") else _held(d)
		if not holds and not d.loose and randf() < clampf((g - 5.0) / 40.0 if d.has("ref") else (g - 15.0) / 120.0, 0.0, 1.0):
			d.loose = true
			n += 1
	if n > 0:
		rebuild()
	return n


## True for a plug or a wire that no knock takes off its connectors.
func _held(d: Dictionary) -> bool:
	return (pins_of(d).values() if d.has("kind") else [Vector2i(d.c, d.y), Vector2i(d.c2, d.y2)]).all(func(h): return h.y == ROW or not part_on(h).kind.begins_with("header"))


func payload_mass() -> float:
	var m := pcb.mass() + wires.size() * 0.0003
	for d in parts:
		m += Parts.of(d).mass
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
	if not d.has("ref"):
		var plug := d.duplicate()
		plug.merge({"c": 0, "y": 0}, true)
		if d.has("c2"):
			var to := (hole_pos(d.c2, d.y2) - hole_pos(d.c, d.y)) / P
			plug.merge({"c2": to.x, "y2": to.z}, true)
		else:
			plug.rot = pcb.parts[pcb.pads()[d.c].part].rot
		return plug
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
	if not d.has("ref"):
		return hole_pos(d.c, d.y)
	var p: Dictionary = pcb.parts[pcb.find(d.ref)]
	return _spot(Vector2(p.x, p.y))


func footprint(d: Dictionary) -> Rect2:
	if not d.has("ref"):
		var out := Rect2(grid(seat(d)), Vector2.ZERO)
		for h in pins_of(d).values():
			out = out.expand(grid(hole_pos(h.x, h.y)))
		return out.grow(0.5)
	var r := pcb.area_of(pcb.find(d.ref))
	return Rect2(r.position / Pcb.P, r.size / Pcb.P)


func _redraw() -> void:
	super()
	var old := get_node_or_null("paste")
	if old:
		remove_child(old)
		old.queue_free()
	var on := Node3D.new()
	on.name = "paste"
	add_child(on)
	var all := pcb.pads()
	for i in pasted:
		var p: Dictionary = all[i]
		MeshKit.box(on, Vector3(p.w * 0.86, 0.14, p.h * 0.86) * MM, MeshKit.mat(Color(0.42, 0.43, 0.45), 0.9, 0.2), hole_pos(i, ROW) + Vector3(0, 0.07, 0) * MM)
	for d in parts:
		if d.has("ref") and Parts.of(d).get("smd", false):
			var at := pins_of(d)
			for n in d.joints:
				var p: Dictionary = all[at[n].x]
				MeshKit.box(on, Vector3(p.w * 0.94, 0.2, p.h * 0.94) * MM, MeshKit.mat(Color(0.86, 0.87, 0.89), 0.12, 0.95), hole_pos(at[n].x, ROW) + Vector3(0, 0.08, 0) * MM)


# ---- saving

func to_save() -> Dictionary:
	var out := super()
	out.merge({"size": "pcb", "design": design, "cuts": cuts.duplicate(true), "pasted": pasted.duplicate()}, true)
	return out


func from_save(s: Dictionary) -> void:
	cuts = s.get("cuts", [])
	for c in cuts:
		c.track = int(c.track)
	pasted = s.get("pasted", []).map(func(i): return int(i))
	_etch()
	# Parts whose place is gone, should a later version draw them differently, are left out.
	s.parts = s.get("parts", []).filter(func(d): return not d.has("ref") or pcb.find(d.ref) >= 0)
	super(s)


func restore(layout: Dictionary) -> void:
	pasted = layout.get("pasted", []).duplicate()
	if cuts != layout.get("cuts", cuts):
		cuts = layout.cuts.duplicate(true)
		_etch()
		_show_faces()
	super(layout)
