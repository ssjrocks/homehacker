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

var on := false  ## switched on, and `now` is what happens in it: see Gadgets.power
var now := {}

var _outer := Node3D.new()
var _inner := Node3D.new()
var _lights := Node3D.new()  ## what glows while it is on
var _wheels: Array[Node3D] = []  ## what turns
var _sound := AudioStreamPlayer3D.new()
var _driven := 0.0  ## metres since it was switched on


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
	add_child(_lights)
	_sound.unit_size = 1.6
	_sound.max_distance = 30.0
	add_child(_sound)
	if _flips():
		GadgetLook.outer(_outer, state.model)
	rebuild()


func _flips() -> bool:
	return Gadgets.MODELS[state.model].get("flip", false)


func use_hint() -> String:
	return "work on it" if on or not state.lid else "open it up"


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
		_glow()
		return
	GadgetLook.tray(_inner, state.model)
	if state.lid:
		_lid()
	if not state.lid or opened:
		for ref in Gadgets.MODELS[state.model].bits:
			if state.bits[ref].in:
				_bit(ref)
			elif Gadgets.MODELS[state.model].bits[ref].by != "fixed":
				_place(ref)
	_glow()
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


func _on_board(ref: String) -> bool:
	var spec: Dictionary = Gadgets.MODELS[state.model]
	return spec.board.any(func(r): return r.has_point(spec.bits[ref].at))


## An empty node where a bit belongs.
func _spot(ref: String) -> Node3D:
	var b: Dictionary = Gadgets.MODELS[state.model].bits[ref]
	var n := Node3D.new()
	n.position = Vector3(b.at.x, (GadgetLook.floor_of(state.model) if _on_board(ref) else GadgetLook.WALL) + b.get("up", 0.0), b.at.y) * MM
	n.rotation_degrees.y = b.get("turn", 0)
	_inner.add_child(n)
	return n


## The empty place of a bit: a frame around where it stood, and its two pads.
func _place(ref: String) -> void:
	var b: Dictionary = Gadgets.MODELS[state.model].bits[ref]
	var n := _spot(ref)
	GadgetLook.bit(n, Gadgets.item(state, ref), b.get("look", ""), b.get("lay", false))
	var box := Photo.bounds(n, n.transform)
	_inner.remove_child(n)
	n.free()
	var y := (GadgetLook.floor_of(state.model) if _on_board(ref) else GadgetLook.WALL) * MM + 0.0002
	var frame := Node3D.new()
	frame.position = Vector3(box.get_center().x, y, box.get_center().z)
	_inner.add_child(frame)
	var w := maxf(box.size.x, 0.005)
	var h := maxf(box.size.z, 0.005)
	var white := MeshKit.mat(Color(0.92, 0.92, 0.86), 0.7)
	for s in [-1, 1]:
		MeshKit.box(frame, Vector3(w, 0.0002, 0.0005), white, Vector3(0, 0, s * h / 2))
		MeshKit.box(frame, Vector3(0.0005, 0.0002, h), white, Vector3(s * w / 2, 0, 0))
		if b.by == "solder":
			MeshKit.cyl(frame, 0.0011, 0.0003, MeshKit.mat(Color(0.8, 0.8, 0.83), 0.25, 0.9), Vector3(s * minf(w * 0.3, 0.004), 0, 0))
	_thing("place", ref, 0, frame, 0.0008)
	if _on_board(ref):
		_name(ref, box, GadgetLook.floor_of(state.model))


func _bit(ref: String) -> void:
	var spec: Dictionary = Gadgets.MODELS[state.model]
	var b: Dictionary = spec.bits[ref]
	var on_board := _on_board(ref)
	var up := (GadgetLook.floor_of(state.model) if on_board else GadgetLook.WALL) + float(b.get("up", 0.0))
	var n := _spot(ref)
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
		var tall := maxf(3.0, box.size.y / MM - 2.0) if box.size.y > 0.02 else 3.0  # a tall one would hide screws at its foot
		var spots := [Vector2(-1, -1), Vector2(1, 1), Vector2(1, -1), Vector2(-1, 1)] if count > 2 else [Vector2(-1, 0), Vector2(1, 0)] if count == 2 else [Vector2(0, -1)]
		for i in count:
			var foot := Vector2(c.x + spots[i].x * h.x, c.z + spots[i].y * h.z)
			MeshKit.cyl(_inner, (r + 1.2) * MM, tall * MM, MeshKit.mat(Color(0.5, 0.51, 0.53), 0.4, 0.7), Vector3(foot.x, up + tall / 2, foot.y) * MM)
			if i < state.bits[ref].screws.size() and state.bits[ref].screws[i]:
				_screw(ref, i, Vector3(foot.x, up + tall, foot.y), r)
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


## Puts a part into an empty place.
func put_in(ref: String, item: Dictionary) -> void:
	Repair.put_in(state, ref, item)
	rebuild()


func close_lid() -> void:
	state.lid = true
	state.screws = state.screws.map(func(_s): return 1)
	rebuild()


# ---- switched on

func switch(yes: bool) -> void:
	on = yes
	_driven = 0.0
	_glow()


## Shows what the current does in it now: lights, screens, whatever turns, and sound.
func _glow() -> void:
	for c in _lights.get_children():
		_lights.remove_child(c)
		c.queue_free()
	_wheels.clear()
	now = Gadgets.power(state) if on else {}
	var sound: AudioStream = null
	if on and _inner.visible:
		for ref in now.looks:
			var t := thing("bit", ref)
			if t:
				_shine(ref, t, now.looks[ref])
	if on and now.runs:
		sound = Tunes.of(state.model)
	elif on and _wheels:
		sound = Sounds.fan()
	if _sound.stream != sound or not _sound.playing:
		_sound.stream = sound
		_sound.volume_db = -14.0
		if sound:
			_sound.play()


func _shine(ref: String, t: Dictionary, look: Dictionary) -> void:
	var b: Dictionary = Gadgets.MODELS[state.model].bits[ref]
	var top: Vector3 = t.box.get_center() + Vector3(0, t.box.size.y / 2, 0)
	if b.kind == "led" and look.level > 0.05:
		var color: Color = Parts.LED_COLORS[state.bits[ref].get("color", b.color)]
		MeshKit.ball(_lights, 0.0032, MeshKit.mat(color, 0.4, 0.0, 3.0 * look.level), top - Vector3(0, 0.003, 0))
		var l := OmniLight3D.new()
		l.light_color = color
		l.light_energy = 0.12 * look.level
		l.omni_range = 0.09
		l.position = top + Vector3(0, 0.006, 0)
		_lights.add_child(l)
	elif b.kind in ["lcd1602", "tft"] and look.powered:
		var blue: bool = b.kind == "lcd1602"
		MeshKit.box(_lights, Vector3(t.box.size.x * 0.78, 0.0004, t.box.size.z * (0.4 if blue else 0.6)), MeshKit.mat(Color(0.12, 0.3, 0.9) if blue else Color(0.5, 0.75, 0.95), 0.3, 0.0, 1.0), top + Vector3(0, 0.0004, 0))
		MeshKit.label(_lights, "READY" if blue else "Pebblo\nHello!", top + Vector3(0, 0.0009, 0), t.box.size.z * (180.0 if blue else 110.0), Color(1, 1, 1) if blue else Color(0.05, 0.1, 0.3))
	elif b.kind == "motor" and absf(look.level) > 1.0:
		var w: Node3D = t.node.find_child("wheel", true, false)
		if w:
			_wheels.append(w)


func _process(delta: float) -> void:
	for w in _wheels:
		if is_instance_valid(w):
			w.rotate_y(delta * 23.0)


## A toy car that is on, whole and on its wheels drives forwards until it meets something, or an edge.
func _physics_process(delta: float) -> void:
	if not on or held or opened or not state.lid or state.model != "buggy" or not now.get("runs", false):
		return
	var ahead := -global_basis.z
	var nose := global_position + ahead * (size.z / 2 + 0.02) + Vector3(0, 0.03, 0)
	var space := get_world_3d().direct_space_state
	for side in [-0.04, 0.0, 0.04]:
		var ray := PhysicsRayQueryParameters3D.create(nose - ahead * 0.06 + global_basis.x * side, nose + ahead * 0.05 + global_basis.x * side, 1, [get_rid()])
		if space.intersect_ray(ray):
			return
	var ground := space.intersect_ray(PhysicsRayQueryParameters3D.create(nose, nose - Vector3(0, 0.07, 0), 1, [get_rid()]))
	if ground.is_empty() or ground.normal.y < 0.9:
		return
	_driven += 0.7 * delta
	if _driven > 20.0:  # saves its battery, like all of them
		switch(false)
		return
	global_position += ahead * 0.7 * delta
	global_position.y = lerpf(global_position.y, ground.position.y, 0.3)


## How many bits can still be taken out.
func left() -> int:
	return state.bits.keys().filter(func(r): return state.bits[r].in and Gadgets.held_by(state, r) != "").size()
