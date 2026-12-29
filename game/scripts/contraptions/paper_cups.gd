class_name PaperCups
extends Carryable
## Ten paper cups, something for a catapult to shoot at. F with the pack in hand stacks them up where you look,
## wherever they lie by then, and the pack counts how many fall.

const HIGH := 0.085
const RIM := 0.036  ## its radius at the rim, which is below: they stand upside down
const FOOT := 0.026
const ROWS := 4
const COUNT := 10
const WEIGHT := 0.006  ## as much as a marble weighs, or a hit does nothing
const MOVED := 0.03  ## metres from its place, and it has fallen

var cups: Array[RigidBody3D] = []  ## empty while they are in the pack
var _inside := Node3D.new()
var _told := 0  ## how many the player knows of
var _still := 0.0
var _look := 0.0


func _init() -> void:
	super()
	title = "pack of paper cups"
	var long := HIGH + 0.008 * (COUNT - 1)
	mass = 0.08
	add_shape(Vector3(RIM * 2, long, RIM * 2), Vector3(0, long / 2, 0))
	hold_offset = Vector3(0.14, -0.24, -0.42)
	hold_turn = Vector3(8, 0, 0)
	var foil := MeshKit.mat(Color(0.8, 0.9, 1.0, 0.18), 0.1)
	foil.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	MeshKit.cyl(self, RIM * 1.05, long, foil, Vector3(0, long / 2, 0), Vector3.ZERO, -1, 24)
	for i in COUNT:
		var one := look()
		one.position.y = 0.008 * i
		_inside.add_child(one)
	add_child(_inside)


static func look() -> Node3D:
	var n := Node3D.new()
	var paper := MeshKit.mat(Color(0.93, 0.92, 0.88), 0.8)
	MeshKit.cyl(n, RIM, HIGH, paper, Vector3(0, HIGH / 2, 0), Vector3.ZERO, FOOT, 28)
	var at := func(y: float) -> float: return lerpf(RIM, FOOT, y / HIGH) + 0.0004
	MeshKit.cyl(n, at.call(0.03), 0.022, MeshKit.mat(Color(0.80, 0.16, 0.12), 0.7), Vector3(0, 0.041, 0), Vector3.ZERO, at.call(0.052), 28)
	MeshKit.cyl(n, RIM * 0.93, 0.0006, MeshKit.mat(Color(0.33, 0.32, 0.30), 0.9), Vector3(0, -0.0002, 0), Vector3.ZERO, -1, 28)  # one looks into it when it lies
	return n


static func body() -> RigidBody3D:
	var c := RigidBody3D.new()
	c.mass = WEIGHT
	c.collision_layer = Marble.LAYER & ~2  # nobody points at a single one
	c.collision_mask = 1 | 16
	c.continuous_cd = true
	c.angular_damp = 0.8
	c.linear_damp = 0.3  # they are light, and the air holds them back
	c.physics_material_override = PhysicsMaterial.new()
	c.physics_material_override.friction = 0.6
	c.physics_material_override.bounce = 0.2
	var hull := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for k in 16:
		var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 16)
		points.append(way * RIM)
		points.append(way * FOOT + Vector3.UP * HIGH)
	hull.points = points
	var s := CollisionShape3D.new()
	s.shape = hull
	c.add_child(s)
	c.add_child(look())
	return c


## Where each of them stands in a pyramid.
static func places() -> Array:
	var out := []
	for row in ROWS:
		for i in ROWS - row:
			out.append(Vector3((i - (ROWS - row - 1) / 2.0) * (RIM * 2 + 0.003), row * (HIGH + 0.0002), 0))
	return out


func use_hint() -> String:
	return "stack them up here" if held else ""


## All of them in a pyramid at a place, broadside to whoever looks along `yaw`.
func stack(at: Vector3, yaw: float) -> void:
	clear()
	var here := Transform3D(Basis(Vector3.UP, yaw), at)
	for p in places():
		add_cup(here * Transform3D(Basis.IDENTITY, p), here * p)
	_told = 0
	_inside.visible = false


func add_cup(at: Transform3D, home: Vector3) -> void:
	var c := body()
	c.set_meta("home", home)
	get_parent().add_child(c)
	c.global_transform = at
	c.reset_physics_interpolation()
	c.sleeping = true
	cups.append(c)


func clear() -> void:
	for c in cups:
		c.queue_free()
	cups.clear()
	_inside.visible = true


static func fell(c: RigidBody3D) -> bool:
	return c.global_position.distance_to(c.get_meta("home")) > MOVED or c.global_basis.y.y < 0.9


func down() -> int:
	return cups.filter(fell).size()


## Once a fifth of a second is enough to see one fall. When nothing more has fallen for a second, it says how many.
func _process(delta: float) -> void:
	if cups.is_empty():
		return
	_look -= delta
	_still -= delta
	if _look > 0.0:
		return
	_look = 0.2
	var n := down()
	if n > get_meta("seen", 0):
		_still = 1.0
		Sounds.play("clack", cups.filter(fell)[-1].global_position, -16.0, 0.7)
	set_meta("seen", n)
	if n > _told and _still <= 0.0:
		get_parent().toast("All ten, in one go!" if n == COUNT and _told == 0 else "That was the last one. All ten are down." if n == COUNT else "%s down, %d still up." % ["One cup is" if n == 1 else "%d cups are" % n, COUNT - n], 4.0)
		_told = n


func to_save(main: Node) -> Dictionary:
	return {"at": main._xf(self), "told": _told, "cups": cups.map(func(c):
		var h: Vector3 = c.get_meta("home")
		return {"at": main._xf(c), "home": [h.x, h.y, h.z]})}


func from_save(main: Node, d: Dictionary) -> void:
	global_transform = main._to_xf(d.at)
	for s in d.cups:
		add_cup(main._to_xf(s.at), Vector3(s.home[0], s.home[1], s.home[2]))
	_told = int(d.told)
	set_meta("seen", _told)
	_inside.visible = cups.is_empty()
