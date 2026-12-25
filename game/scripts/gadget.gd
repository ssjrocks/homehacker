class_name Gadget
extends Carryable
## An old appliance: to carry around, to open up and take apart. What is in it and in which state is
## all in `state`, see Gadgets.make.

signal changed

const MM := 0.001

var state: Dictionary
var size: Vector3
var opened := false  ## someone works on it: the side with the screws is up
var things: Array[Dictionary] = []  ## what can be clicked: {what: "lid", "screw", "bit" or "plug", ref, i, node, box}

var _outer := Node3D.new()
var _inner := Node3D.new()


func _init(g := {}) -> void:
	super()
	state = g
	var spec: Dictionary = Gadgets.MODELS[g.model]
	title = spec.name
	size = spec.size * MM
	mass = spec.mass
	hold_offset = Vector3(0, -0.20 - size.y / 2, -0.34 - size.z / 2)
	hold_turn = Vector3(14, 0, 0)
	add_shape(size, Vector3(0, size.y / 2, 0))


func _ready() -> void:
	add_child(_outer)
	add_child(_inner)
	if _flips():
		GadgetLook.outer(_outer, state.model)
	rebuild()


func _flips() -> bool:
	return Gadgets.MODELS[state.model].get("flip", false)


func use_hint() -> String:
	return "open it up" if state.lid else "work on it"


func use(_main: Node) -> void:
	Scrap.it.open_gadget(self)


func work_on(yes: bool) -> void:
	opened = yes
	rebuild()


## Builds the inside again, as far as it can be seen.
func rebuild() -> void:
	for c in _inner.get_children():
		_inner.remove_child(c)
		c.queue_free()
	things.clear()
	var inside: bool = opened or not state.lid or not _flips()
	_outer.visible = not inside
	_inner.visible = inside
	if not inside:
		return
	GadgetLook.tray(_inner, state.model)
	if state.lid:
		_lid()
	if not state.lid or opened:
		for ref in Gadgets.MODELS[state.model].bits:
			if state.bits[ref].in:
				_bit(ref)
	changed.emit()


func _thing(what: String, ref: String, i: int, node: Node3D, grow := 0.0) -> void:
	things.append({"what": what, "ref": ref, "i": i, "node": node, "box": Photo.bounds(node, node.transform).grow(grow)})


func _lid() -> void:
	var lid := Node3D.new()
	_inner.add_child(lid)
	GadgetLook.lid(lid, state.model)
	_thing("lid", "", 0, lid)
	var spec: Dictionary = Gadgets.MODELS[state.model]
	var r := GadgetLook.post(state.model) * 0.8
	for i in spec.screws.size():
		if state.screws[i]:
			_screw("", i, Vector3(spec.screws[i].x, spec.size.y, spec.screws[i].y), r)


func _screw(ref: String, i: int, at: Vector3, r: float) -> void:
	var s := Node3D.new()
	s.position = at * MM
	s.rotation.y = (i * 37 + ref.length() * 11) % 90
	_inner.add_child(s)
	GadgetLook.screw(s, r)
	_thing("screw", ref, i, s, r * 0.5 * MM)


func _bit(ref: String) -> void:
	var spec: Dictionary = Gadgets.MODELS[state.model]
	var b: Dictionary = spec.bits[ref]
	var on_board: bool = spec.board.any(func(r): return r.has_point(b.at))
	var up := GadgetLook.floor_of(state.model) if on_board else GadgetLook.WALL
	up += b.get("up", 0.0)
	var n := Node3D.new()
	n.position = Vector3(b.at.x, up, b.at.y) * MM
	n.rotation_degrees.y = b.get("turn", 0)
	_inner.add_child(n)
	GadgetLook.bit(n, Gadgets.item(state, ref), b.get("look", ""), b.get("lay", false))
	_thing("bit", ref, 0, n, 0.0006)
	var box: AABB = things[-1].box
	if on_board and b.by != "plug" and state.bits[ref].in:
		_name(ref, box, up)
	# Its screws, at its corners.
	var count: int = b.get("screws", 0)
	if count:
		var c := box.get_center() / MM
		var h := box.size / 2 / MM + Vector3(3.5, 0, 3.5)
		var r := GadgetLook.post(state.model) * 0.62
		var spots := [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1)] if count > 2 else [Vector2(-1, 0), Vector2(1, 0)] if count == 2 else [Vector2(0, -1)]
		for i in count:
			var foot := Vector2(c.x + spots[i].x * h.x, c.z + spots[i].y * h.z)
			MeshKit.cyl(_inner, (r + 1.2) * MM, 3 * MM, MeshKit.mat(Color(0.5, 0.51, 0.53), 0.4, 0.7), Vector3(foot.x, up + 1.5, foot.y) * MM)
			if i < state.bits[ref].screws.size() and state.bits[ref].screws[i]:
				_screw(ref, i, Vector3(foot.x, up + 3, foot.y), r)
	if b.get("look", "") == "ribbon":
		_socket(ref, n)
	elif b.by == "plug":
		_cable(ref, box)


## The socket of a flat cable, which is a plug as well: a lever on it holds the cable or lets go.
func _socket(ref: String, ribbon: Node3D) -> void:
	var loose: bool = state.bits[ref].loose
	var p := Node3D.new()
	p.transform = ribbon.transform
	_inner.add_child(p)
	MeshKit.box(p, Vector3(30, 4, 7) * MM, MeshKit.mat(Color(0.93, 0.92, 0.88), 0.5), Vector3(0, 2, -14) * MM)
	MeshKit.box(p, Vector3(27, 1, 5) * MM, MeshKit.mat(Color(0.12, 0.12, 0.13), 0.5), Vector3(0, 6.5 if loose else 4.4, -16 if loose else -14) * MM, Vector3(70 if loose else 0, 0, 0))
	MeshKit.label(p, "SCREEN", Vector3(0, 0.3, -21) * MM, 3.6, Color(0.9, 0.9, 0.86))
	_thing("plug", ref, 0, p, 0.001)
	if loose:
		ribbon.position += Vector3(5, 3, 9) * MM
		ribbon.rotation_degrees = Vector3(-6, 14, 0)
		for t in things:
			if t.node == ribbon:
				t.box = Photo.bounds(ribbon, ribbon.transform).grow(0.0006)


## The cable from a bit to its plug on the board. A loose one lies beside its socket.
func _cable(ref: String, box: AABB) -> void:
	var spec: Dictionary = Gadgets.MODELS[state.model]
	var up := GadgetLook.floor_of(state.model)
	var at := GadgetLook.socket(state.model, ref)
	var base := Vector3(at.x, up, at.y) * MM
	MeshKit.box(_inner, Vector3(10, 2.4, 8) * MM, MeshKit.mat(Color(0.86, 0.85, 0.80), 0.5), base + Vector3(0, 0.0012, 0))
	var loose: bool = state.bits[ref].loose
	var p := Node3D.new()
	p.position = base + (Vector3(5, 5, 13) * MM if loose else Vector3(0, 0.0015, 0))
	p.rotation_degrees = Vector3(0, 40, 8) if loose else Vector3.ZERO
	_inner.add_child(p)
	GadgetLook.plug(p)
	_thing("plug", ref, 0, p, 0.001)
	var from := Vector3(clampf(p.position.x, box.position.x, box.end.x), box.position.y + minf(box.size.y * 0.5, 0.02), clampf(p.position.z, box.position.z, box.end.z))
	var room: float = spec.size.y * MM - maxf(from.y, p.position.y) - 0.006
	for i in 2:
		var side := Vector3(i * 2.6 - 1.3, 0, 0) * MM
		MeshKit.add(_inner, MeshKit.tube(MeshKit.arch(from + side, p.position + Vector3(0, 0.004, 0) + side, clampf(from.distance_to(p.position) * 0.35, 0.002, maxf(room, 0.002))), 0.0009, 6), MeshKit.mat([Color(0.75, 0.08, 0.06), Color(0.07, 0.07, 0.08)][i], 0.5))


## What is printed on the board next to a part.
func _name(ref: String, box: AABB, up: float) -> void:
	var tall := 2.6 if Gadgets.MODELS[state.model].size.x < 340 else 4.0
	MeshKit.label(_inner, ref, Vector3(box.get_center().x, up * MM + 0.0002, box.end.z + tall * 0.55 * MM), tall, Color(0.93, 0.93, 0.88))


# ---- clicking

## The nearest thing on a line of sight, or {}.
func pick(from: Vector3, way: Vector3) -> Dictionary:
	var a := _inner.global_transform.affine_inverse() * from
	var d := (_inner.global_basis.inverse() * way).normalized()
	var best := {}
	var near := INF
	for t in things:
		var hit: Variant = t.box.intersects_ray(a, d)
		if hit != null and a.distance_to(hit) < near:
			near = a.distance_to(hit)
			best = t
	return best


func thing(what: String, ref := "", i := 0) -> Dictionary:
	for t in things:
		if t.what == what and t.ref == ref and t.i == i:
			return t
	return {}


## The middle of a thing's upper side, in the world.
func point_of(t: Dictionary) -> Vector3:
	return _inner.global_transform * (t.box.get_center() + Vector3(0, t.box.size.y / 2, 0))


# ---- taking apart

func unscrew(ref: String, i: int) -> void:
	(state.screws if ref == "" else state.bits[ref].screws)[i] = 0
	rebuild()


func screws_left(ref := "") -> int:
	return (state.screws if ref == "" else state.bits[ref].screws).count(1)


## Pulls the plug of a bit, or pushes it back in. True when it is in now.
func replug(ref: String) -> bool:
	state.bits[ref].loose = not state.bits[ref].loose
	rebuild()
	return not state.bits[ref].loose


func lift_lid() -> void:
	state.lid = false
	rebuild()


## Takes a bit out. Returns it the way the crate of used parts keeps it.
func take_out(ref: String) -> Dictionary:
	var item := Gadgets.item(state, ref)
	state.bits[ref].in = false
	rebuild()
	return item


## How many bits can still be taken out.
func left() -> int:
	return state.bits.keys().filter(func(r): return state.bits[r].in and Gadgets.held_by(state, r) != "").size()
