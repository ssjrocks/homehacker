class_name RobotMowers
extends Addon
## What the blades of a mowing deck do to a lawn, what pushes its bumper, and the base stations that tell
## robots where they are. Nothing here steers: that is up to the sketch.

const STEP := 0.03  ## metres between two cuts
const TILT := 0.94  ## how upright a deck has to be, as the cosine of 20 degrees
const HIGH := 0.075  ## metres of its middle above the ground: more, and it was lifted
const CLOSE := 0.012  ## metres from its bumper to something that pushes it

var bases: Array[BaseStation]
var _decks := {}  ## by frame: {from: where the blades were at the last cut, load: litres a second, cut: litres since then, bits}
var _told := []


static func of(main_: Node) -> RobotMowers:
	for a in main_.addons:
		if a is RobotMowers:
			return a
	return null


func key() -> String:
	return "mowers"


func things() -> Array:
	return bases


func add_base() -> BaseStation:
	var b := BaseStation.new()
	main.add_child(b)
	bases.append(b)
	return b


func unpack(goods: String) -> Carryable:
	if goods != "base_station":
		return null
	main.toast.call_deferred("Base station: put it on the ground outside with E and switch it on with F. Then leave it there.", 7.0)
	return add_base()


func _exit_tree() -> void:
	BoardSim.rtk_tell(PackedFloat64Array())


func _physics_process(delta: float) -> void:
	var now := []
	for b in bases:
		if b.ready_:
			now.append_array(b.told())
	if now != _told:
		_told = now
		BoardSim.rtk_tell(PackedFloat64Array(now))
	for f in Vehicles.of(main).frames:
		if f.board == null:
			continue
		for d in f.board.parts:
			if d.kind == "deck":
				_mow(f, d.id, f.piece_of(d.id), delta)


func _mow(f: Frame, id: int, piece: Dictionary, delta: float) -> void:
	var now: Dictionary = _decks.get_or_add(f, {"from": Vector3.INF, "load": 0.0, "cut": 0.0, "bits": null})
	var lies := f.held or f.editing or f._on_table or piece.is_empty()
	var at: Transform3D = (f.global_transform if lies else f.sim.pose(f.sim.clock())) * piece.get("at", Transform3D.IDENTITY)
	var lifted := lies or at.basis.y.y < TILT or at.origin.y > HIGH
	f.board.set_axis(id, 1, 1.0 if lifted or _pushed(f, at) else 0.0)
	var spins: bool = f.board.looks.has(id) and f.board.looks[id].level >= 1.0
	if lifted or not spins or not now.from.is_finite():
		now.from = at.origin if spins and not lifted else Vector3.INF
	elif now.from.distance_to(at.origin) >= STEP:
		for j in Neighbourhood.of(main).jobs:
			if j.has_method("robot"):
				now.cut += j.robot(now.from, at.origin)
		now.from = at.origin
	# The grass comes in evenly, not in steps.
	var more: float = now.cut * minf(delta * 6.0, 1.0)
	now.cut -= more
	now.load = more / delta
	f.board.set_axis(id, 0, now.load)
	if now.bits == null and now.load > 0.0:
		now.bits = Mower.flying(0.1)
		f.add_child(now.bits)
	if now.bits:
		now.bits.position = piece.at.origin + piece.at.basis * Vector3(0, -0.01, 0.13)
		now.bits.emitting = now.load > 0.15


## Whether something touches the bumper: a wall, a shoe, a chair.
func _pushed(f: Frame, at: Transform3D) -> bool:
	var hoop := at * Vector3(0, MowParts.HOOP_UP, 0)
	var flat := func(p: Vector3): return Vector2(p.x - hoop.x, p.z - hoop.z).length() - MowParts.HOOP - CLOSE
	if flat.call(Game.walker) < 0.2 or Game.creatures.any(func(c): return flat.call(c.global_position) < 0.12):
		return true
	var ring := CylinderShape3D.new()
	ring.radius = MowParts.HOOP + CLOSE
	ring.height = 0.02
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ring
	q.transform = Transform3D(at.basis, hoop)
	q.collision_mask = 1
	q.exclude = [f.get_rid()]
	return not f.get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()


func _process(_d: float) -> void:
	for f in _decks.keys():
		if not is_instance_valid(f):
			_decks.erase(f)


func to_save() -> Variant:
	return {"bases": bases.map(func(b): return b.to_save().merged({"xf": main._xf(b)}))}


func from_save(d: Variant) -> void:
	for s in d.get("bases", []):
		var b := add_base()
		b.global_transform = main._to_xf(s.xf)
		b.from_save(s)
