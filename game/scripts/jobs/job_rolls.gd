extends Job
## Mo bakes at night and leaves fresh rolls for the neighbours on a counter by the door. They shall come one at a time,
## on a belt that waits until somebody has taken one. Any conveyor the player builds will do, with any sketch: what
## counts is what becomes of the rolls. Mo pays by how many of the last ones were served.

const COUNTER := Vector3(3.95, 0, 4.9)  ## from the middle of the house
const TOP := 0.76
const SIZE := Vector3(1.3, 0.04, 0.56)
const ROLLS := 5
const NEAR := 1.3  ## metres from the counter, for a belt to be meant
const START := 105.0  ## millimetres behind the middle of the belt, where a roll is put on it
const FAR := 0.11  ## metres that it has to be brought
const STOOD := 1.0  ## seconds that it has to wait there
const LAZY := 12.0  ## seconds on a belt that doesn't bring it
const EATS := 1.2  ## seconds until the next one, after somebody took one

var results := []  ## of the last rolls: was it served?
var why := ""  ## what became of the last one that wasn't
var _roll: RigidBody3D
var _from := Vector3.ZERO  ## where it was put, in the space of the belt
var _still := 0.0
var _age := 0.0
var _next := 0.0


static func people() -> Array:
	return ["mo"]


func key() -> String:
	return "rolls"


func title() -> String:
	return "One roll at a time"


func pays() -> float:
	return 45.0 if done == 0 else 16.0


func ask() -> String:
	return "I leave warm rolls on the counter for everybody, and Greta's grandson takes six. Could a machine bring them out one at a time? The next one only when the last one is gone."


func how() -> String:
	var b := belt()
	if b.is_empty():
		return "Build the ready-made \"Conveyor belt\", or one of your own, put its sketch \"conveyor\" on it and stand it on the counter, to the right of Mo's door."
	if results.size() < ROLLS:
		return "Your belt is there, and Mo lays rolls on its start: %d of %d so far%s.%s" % [results.size(), ROLLS, ", %d of them served" % results.count(true) if results else "", " " + why if why else ""]
	return "%d of the last %d rolls were served.%s Go and see Mo." % [results.count(true), ROLLS, " " + why if why else ""]


func build() -> void:
	var wood := MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.14, "light_tone": Color(0.62, 0.45, 0.28), "dark_tone": Color(0.42, 0.28, 0.16)})
	var body := StaticBody3D.new()
	body.position = COUNTER
	add_child(body)
	var solid := func(size: Vector3, at: Vector3) -> void:
		MeshKit.box(body, size, wood, at)
		var c := CollisionShape3D.new()
		c.shape = BoxShape3D.new()
		c.shape.size = size
		c.position = at
		body.add_child(c)
	solid.call(SIZE, Vector3(0, TOP - SIZE.y / 2, 0))
	solid.call(Vector3(SIZE.x - 0.1, TOP - SIZE.y, 0.03), Vector3(0, (TOP - SIZE.y) / 2, SIZE.z / 2 - 0.06))
	for s in [-1, 1]:
		solid.call(Vector3(0.04, TOP - SIZE.y, SIZE.z - 0.1), Vector3(s * (SIZE.x / 2 - 0.07), (TOP - SIZE.y) / 2, 0))
	MeshKit.box(body, Vector3(0.62, 0.2, 0.012), MeshKit.mat(Color(0.13, 0.17, 0.15), 0.9), Vector3(0, 0.5, SIZE.z / 2 - 0.036))
	MeshKit.label(body, "ROLLS", Vector3(0, 0.53, SIZE.z / 2 - 0.028), 66.0, Color(0.93, 0.92, 0.86), Vector3.ZERO).shaded = true
	MeshKit.label(body, "one each, please", Vector3(0, 0.455, SIZE.z / 2 - 0.028), 34.0, Color(0.93, 0.92, 0.86), Vector3.ZERO).shaded = true
	Lawn.keep_clear(hood.main.world, global_transform * Transform3D(Basis(), COUNTER), Vector2(1.7, 1.1))


func begin() -> void:
	results = []
	why = ""


func end() -> void:
	rest = 900.0
	results = []
	why = ""
	_away()


func judge() -> Dictionary:
	if results.size() < ROLLS:
		if belt().is_empty():
			return {"wait": "The counter is over there, to the right. As soon as your machine stands on it, I'll bring the rolls."}
		return {"wait": "There it is! I'll lay rolls on it, one after the other. %d so far.%s" % [results.size(), " " + why if why else ""]}
	var got := results.count(true)
	if got == 0:
		return {"wait": "Not one of %d rolls got served. %s" % [ROLLS, why]}
	var r := {"share": got / float(ROLLS)}
	if got == ROLLS:
		r.says = "One roll, and it waits. Then the next. This is the best gadget I have, and it isn't even mine."
		r.good = ["rolls", "You built the machine that hands out my rolls."]
	else:
		r.says = "The birds are happy about the others."
		r.sure = "%d of the last %d rolls were served. %s Shall I pay you for that, or do you want to try again?" % [got, ROLLS, why]
	return r


## The belt that stands at the counter: {f: its frame, p: its piece}, or nothing.
func belt() -> Dictionary:
	var middle := to_global(COUNTER + Vector3(0, TOP, 0))
	for f: Frame in Vehicles.of(hood.main).frames:
		if f.loose() and f.global_position.distance_to(middle) < NEAR:
			for p in f.pieces:
				if p.kind == "conveyor" and (f.global_basis * p.at.basis.y).y > 0.97:
					return {"f": f, "p": p}
	return {}


## Oval and flat below, 6 cm long.
static func roll() -> RigidBody3D:
	var r := RigidBody3D.new()
	r.mass = 0.05
	r.collision_layer = Marble.LAYER & ~2
	r.collision_mask = 1 | 16
	r.angular_damp = 2.0
	r.physics_material_override = PhysicsMaterial.new()
	r.physics_material_override.friction = 0.8
	var hull := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for ring in [[0.026, 0.0], [0.031, 0.012], [0.026, 0.028], [0.012, 0.037]]:
		for k in 12:
			points.append(Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 12) * ring[0] * Vector3(1.0, 1, 0.85) + Vector3.UP * ring[1])
	hull.points = points
	var s := CollisionShape3D.new()
	s.shape = hull
	r.add_child(s)
	var crust := MeshKit.mat(Color(0.74, 0.46, 0.2), 0.7)
	var b := MeshKit.ball(r, 0.031, crust, Vector3(0, 0.014, 0))
	b.scale = Vector3(1.0, 0.75, 0.85)
	MeshKit.cyl(r, 0.026, 0.012, crust, Vector3(0, 0.006, 0), Vector3.ZERO, 0.03, 20).scale.z = 0.85
	MeshKit.box(r, Vector3(0.036, 0.002, 0.004), MeshKit.mat(Color(0.93, 0.78, 0.54), 0.9), Vector3(0, 0.0372, 0), Vector3(0, 20, 0))
	return r


func _away() -> void:
	if is_instance_valid(_roll):
		_roll.queue_free()
	_roll = null


func _physics_process(delta: float) -> void:
	if not on:
		return
	var b := belt()
	if b.is_empty() or b.f.moving():
		_away()
		_next = 2.0
		return
	var place: Transform3D = b.f.global_transform * b.p.at
	if _roll == null:
		_next -= delta
		if _next <= 0.0:
			_from = Vector3(0, Conveyor.TOP + 2, START) * 0.001
			_roll = roll()
			hood.main.add_child(_roll)
			_roll.global_transform = place.orthonormalized() * Transform3D(Basis(), _from)
			_still = 0.0
			_age = 0.0
		return
	_age += delta
	var at := place.affine_inverse() * _roll.global_position
	var went := _from.z - at.z
	if at.y < 0.02 or absf(at.x) > 0.06 or absf(at.z) > 0.17:
		_done(false, "The last one fell off at the start: the belt runs the wrong way. Swap the wires of its motor." if went < 0.0 else "The last one fell off at the end: the belt has to stop before that.")
		return
	_still = _still + delta if _roll.linear_velocity.length() < 0.012 else 0.0
	if _still >= STOOD and went >= FAR:
		_done(true)
	elif _age > LAZY:
		_done(false, "The belt doesn't bring them." if went < 0.02 else "The last one never got to the end.")


func _done(good: bool, why_not := "") -> void:
	results.append(good)
	while results.size() > ROLLS:
		results.pop_front()
	why = why_not if not good else "" if results.all(func(r): return r) else why
	_away()
	_next = EATS
	Sounds.play("click", to_global(COUNTER + Vector3(0, TOP, 0)), -12.0, 0.6 if good else 0.4)
	if good and results.size() == ROLLS and results.count(true) == ROLLS:
		hood.say(who, "Look at that. One at a time!", 5.0)


func to_save() -> Variant:
	return {"results": results, "why": why}


func from_save(d: Variant) -> void:
	results = d.get("results", [])
	why = d.get("why", "")
