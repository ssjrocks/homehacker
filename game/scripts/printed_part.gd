class_name PrintedPart
extends Carryable
## Something that came out of the printer. It lies as it was printed.

var goods := ""
var about := {}  ## its entry in Prints.made

var _body := MeshInstance3D.new()
var _size := Vector3.ZERO
var _room := {}  ## of a box: see `hollow`
var _walls: CollisionShape3D  ## of a box, so that one can look into it
var _riders := {}  ## boards in it while it is carried, and where in it


func _init(which: String) -> void:
	super()
	goods = which
	about = Prints.made[goods]
	title = about.name
	mass = maxf(about.grams / 1000.0, 0.001)


func _ready() -> void:
	dress(self)
	add_shape(Vector3(maxf(_size.x, 0.012), maxf(_size.y, 0.006), maxf(_size.z, 0.012)), Vector3(0, maxf(_size.y, 0.006) / 2, 0))
	hold_offset = Vector3(0, -0.1 - _size.y / 2, -0.34 - maxf(_size.x, _size.z) * 0.6)
	if hollow():
		_walls = CollisionShape3D.new()
		_walls.shape = ConcavePolygonShape3D.new()
		_walls.shape.set_faces(_body.transform * Solid.flipped(Prints.faces(about.mesh)))
		add_child(_walls)
		_solid(false)


## A thing that falls has to be a plain block; a box that stands can be open.
func _solid(on: bool) -> void:
	if _walls:
		_walls.disabled = on
		(get_children().filter(func(c): return c is CollisionShape3D and c != _walls)[0] as CollisionShape3D).disabled = not on


# ---- a box with a board in it

## For a printed box: the middle of its floor and its size inside, in metres, in its own space. Empty for others.
func hollow() -> Dictionary:
	if about.role != "box" or _body.mesh == null:
		return {}
	if _room.is_empty():
		var skin := Prints.faces(about.mesh)
		var m := Triangles.measure(skin)
		var mid: Vector3 = (m.low + m.high) / 2.0
		var low := Triangles.hit(skin, Vector3(mid.x + 0.13, mid.y + 0.17, m.high.z + 1.0), Vector3(0, 0, -1))
		_room = {"wide": 0.0}
		if low and low.at.z < m.high.z - 4.0:
			var from: Vector3 = low.at + Vector3(0, 0, 1.5)
			var ends := [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, -1, 0)].map(func(d): return Triangles.hit(skin, from, d))
			if ends.all(func(e): return not e.is_empty()):
				var at := Vector3((ends[0].at.x + ends[1].at.x) / 2, (ends[2].at.y + ends[3].at.y) / 2, low.at.z)
				_room = {"at": _body.transform * at, "long": (ends[0].at.x - ends[1].at.x) / 1000.0, "wide": (ends[2].at.y - ends[3].at.y) / 1000.0}
	return _room if _room.wide > 0.0 else {}


## Why a board doesn't go in, or "".
func no_room(b: ProtoBoard) -> String:
	if boards():
		return "There is a board in it already."
	var h := hollow()
	if maxf(b.size.x, b.size.z) <= maxf(h.long, h.wide) + 0.0005 and minf(b.size.x, b.size.z) <= minf(h.long, h.wide) + 0.0005:
		return ""
	return "The board is too large: %s x %s mm, and there is room for %s x %s." % [Ui.num(b.size.x * 1000), Ui.num(b.size.z * 1000), Ui.num(h.long * 1000), Ui.num(h.wide * 1000)]


func take_in(b: ProtoBoard) -> void:
	var h := hollow()
	var turn := 0.0 if (h.long >= h.wide) == (b.size.x >= b.size.z) else PI / 2
	b.put_down(global_transform * h.at, global_rotation.y + turn)


## The boards that lie in it.
func boards() -> Array:
	var h := hollow()
	if h.is_empty() or not is_inside_tree():
		return []
	return get_tree().get_nodes_in_group("carryable").filter(func(c):
		if not c is ProtoBoard or c.held or c.get_parent() != get_parent():
			return false
		var at: Vector3 = to_local(c.global_position) - h.at
		return absf(at.x) < h.long / 2 and absf(at.z) < h.wide / 2 and at.y > -0.01 and at.y < 0.05)


func pick_up() -> void:
	_riders.clear()
	for b in boards():
		_riders[b] = global_transform.affine_inverse() * b.global_transform
		b.freeze = true
		b.collision_layer = 0
	_solid(true)
	super()


func put_down(at: Vector3, yaw: float) -> void:
	super(at, yaw)
	_solid(false)
	_let_out()


func let_go(velocity: Vector3) -> void:
	_solid(true)
	super(velocity)


func _let_out() -> void:
	_carry_along()
	for b in _riders:
		if is_instance_valid(b):
			b.collision_layer = 3
	_riders.clear()


func _carry_along() -> void:
	for b in _riders:
		if is_instance_valid(b):
			b.global_transform = global_transform * _riders[b]


func _process(_delta: float) -> void:
	if _riders:
		_carry_along()
	if _walls and _walls.disabled and not held and (freeze or sleeping):  # it fell, and has come to rest
		freeze = true
		_solid(false)
		_let_out()


## Hangs its model into `n`, standing on y = 0.
func dress(n: Node3D) -> void:
	_body.mesh = Prints.mesh(about.mesh)
	var down := Vector3(about.down[0], about.down[1], about.down[2])
	var turn := Prints.lay(down)
	var box := Transform3D(turn, Vector3.ZERO) * _body.mesh.get_aabb()
	_body.material_override = Prints.plastic(about.bands, down, box.position.z, about.infill)
	var mid := box.get_center()
	_body.transform = Transform3D(Prints.to_world(), Vector3.ZERO) * Transform3D(turn, -Vector3(mid.x, mid.y, box.position.z))
	n.add_child(_body)
	_size = Vector3(box.size.x, box.size.z, box.size.y) / 1000.0


## Where something can be bolted to it: {at, out, wide} in metres, in its own space. `out` points out of the hole.
func holes() -> Array:
	return about.holes.map(func(h): return {"at": _body.transform * Vector3(h[0], h[1], h[2]), "out": (_body.basis * Vector3(h[3], h[4], h[5])).normalized(), "wide": h[6] / 1000.0})
