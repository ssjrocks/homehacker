class_name Shed
extends Furniture
## A wooden shed for the yard: a second workshop with a door, a window, a lamp and sockets on the garage's meter. It is
## furniture, so in the hands it shows where it would stand, in full size, and in green or red. It stands straight to
## the garage, never at an angle, because rooms and the walls for the Wi-Fi are boxes along the axes.
## While it stands it is a climate of its own (Game.climates), so that everything in it asks here how warm it is.

const WIDE := 3.6  ## metres outside, along x. The door is in the front, towards +z
const DEEP := 4.4
const HIGH := 2.2  ## where the roof begins
const RIDGE := 3.1
const WALL := 0.09
const DOOR := 1.5
const DOOR_HIGH := 1.98
const SWINGS := 1.75  ## radians
const YARD := Rect2(-10.9, -9.0, 21.8, 28.0)  ## x and z between the fences
## What has to stay free in it: [place, why].
const FREE := [
	[Rect2(-3.75, 3.0, 5.75, 12.2), "The drive has to stay free."],
	[Rect2(1.7, 2.7, 6.3, 3.2), "The way to the front door has to stay free."],
	[Rect2(-7.3, 8.4, 3.6, 2.6), "That is where the flea market sets up."],
]
const HEAT := 0.015  ## degrees for each watt with the door shut: small, and the wood keeps it in. The garage has 0.0085
const AIRY := 0.45  ## of the heat stays with the door open
const HUSH := 14.0  ## dB that stay in it with the door shut, and with the door open
const HUSH_OPEN := 6.0
const HUSH_FAN := 3.0  ## dB less when its fan runs, because its flaps are open then
const WOOD_TAKES := 1.5  ## dB that a wall takes off a radio signal
## Where the power line can leave the garage and the house.
const LINES := [Vector3(-3.8, 2.8, -2.9), Vector3(-3.8, 2.8, 2.9), Vector3(-2.0, 2.8, -3.32), Vector3(2.6, 2.8, -3.32), Vector3(3.2, 2.8, 3.32), Vector3(7.3, 3.2, -4.75), Vector3(10.85, 3.2, -1.0), Vector3(9.9, 3.2, 2.8)]
const FAN_AT := Vector3(0.5, 1.93, -DEEP / 2 + WALL)  ## below the beam, or that hides it. Its switch box is beside it: a workbench with its board of tools fits below
const MAST := Vector3(0, RIDGE + 0.32, -DEEP / 2 + 0.35)

static var all: Array[Shed] = []  ## those that stand

var open := false
var hot := 0.0  ## degrees warmer than outside
var warm := 19.0  ## these three are what Game.climates asks for
var damp := 44.0
var soil := 0.0
var standing := false
var fan: WallFan  ## high up in the wall at the back

var _swing := 0.0
var _ask := 0.0
var _quarter := 0
var _turned := 0.0
var _room := AABB()
var _walls := []  ## what it has added to Network.walls
var _doors: Array[Usable] = []
var _solids: Array[CollisionObject3D] = []  ## the doors, the roof and what one can press
var _lamp: OmniLight3D
var _probe: ReflectionProbe
var _line: MeshInstance3D
var _switch: Usable


## The one this place is in, or null.
static func around(p: Vector3) -> Shed:
	for s in all:
		if s.has_point(p):
			return s
	return null


func _init() -> void:
	super("shed")


func _ready() -> void:
	super()
	var roof := StaticBody3D.new()
	roof.physics_material_override = PhysicsMaterial.new()
	roof.physics_material_override.friction = 0.0  # what lands on it slides off, as on the other roofs
	add_child(roof)
	for s in [-1, 1]:
		var c := CollisionShape3D.new()
		c.shape = BoxShape3D.new()
		c.shape.size = Vector3(_slope().x, 0.08, DEEP + 0.4)
		c.transform = _slab(s, 0.04)
		roof.add_child(c)
	_solids.append(roof)
	var leaf := Vector3(DOOR / 2 - 0.005, DOOR_HIGH - 0.02, 0.05)
	for s in [-1, 1]:
		var u := Usable.make(find_child("hinge_%d" % s, true, false), "shed door", "open it", leaf, Vector3(-s * leaf.x / 2, 0.012, 0), swing)
		_doors.append(u)
		_solids.append(u)
	_switch = Usable.make(self, "light switch", "switch the light on", Vector3(0.12, 0.14, 0.05), Vector3(DOOR / 2 + 0.2, 1.08, DEEP / 2 - WALL - 0.025), func():
		shine(not lit)
		Sounds.play("click", _switch.global_position))
	_solids.append(_switch)
	_solids.append(Usable.make(self, "garden shed", "take it down, and put it up elsewhere", Vector3(0.36, 0.22, 0.05), Vector3(DOOR / 2 + 0.52, 1.44, DEEP / 2 + 0.03), take_down))
	fan = WallFan.new(Vector3(-0.32, 0, 0), WALL + 0.02, has_point, 0.4)
	fan.position = FAN_AT
	find_child("rest", true, false).add_child(fan)
	_solids.append(Usable.make(self, "fan in the wall", "how does it run?", Vector3(0.68, 0.36, 0.08), FAN_AT + Vector3(-0.14, -0.18, 0.04), func():
		get_parent().toast("It blows the heat out of the shed, and lets a little more noise out too. Like the one in the garage it waits for a switch box: put a board with one anywhere in the shed. The ready-made board \"Thermostat\" with the sketch \"thermostat\" runs it when it gets warm.", 11.0)))
	for b in _solids:
		b.set_meta("moves", true)
	_lamp = OmniLight3D.new()
	_lamp.position = Vector3(0, 1.99, 0)
	_lamp.omni_range = 5.0
	_lamp.light_energy = 1.5
	_lamp.light_color = Color(1.0, 0.92, 0.78)
	_lamp.shadow_enabled = true
	_lamp.visible = false
	add_child(_lamp)
	_probe = ReflectionProbe.new()
	_probe.position = Vector3(0, RIDGE / 2, 0)
	_probe.size = Vector3(WIDE - WALL, RIDGE + 0.1, DEEP - WALL)
	_probe.blend_distance = 0.02
	_probe.interior = true
	_probe.box_projection = true
	_probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	_probe.ambient_color = Color(0.66, 0.60, 0.52)
	_probe.visible = false
	add_child(_probe)
	_bulb = find_child("bulb", true, false)
	shine(false)
	_touchable(false)


func _exit_tree() -> void:
	super()
	_leave()


## Nobody carries it off by accident: it has a sign for that.
func can_carry() -> bool:
	return not standing


# ---- finding a place

## It is far too large to hold close: it stands where the player looks, some metres away, with the door towards them.
func aim(eye: Vector3, look: Vector3, yaw: float) -> void:
	if turn != _turned:
		_quarter += 1 if turn > _turned else -1
		_turned = turn
	var flat := Vector3(look.x, 0, look.z)
	var far := clampf(eye.y / -look.y * flat.length() if look.y < -0.02 else INF, DEEP / 2 + 1.1, 9.0)
	goal = Transform3D(Basis(Vector3.UP, snappedf(yaw, PI / 2) + _quarter * PI / 2), Vector3(eye.x, 0, eye.z) + flat.normalized() * far)
	trouble = _trouble(get_world_3d().direct_space_state, eye)


## The ground it takes up at `at`, with `front` metres more before the door.
static func ground(at: Transform3D, front := 0.0) -> Rect2:
	var a := at * Vector3(-WIDE / 2, 0, -DEEP / 2)
	var b := at * Vector3(WIDE / 2, 0, DEEP / 2 + front)
	return Rect2(a.x, a.z, b.x - a.x, b.z - a.z).abs()


func _trouble(space: PhysicsDirectSpaceState3D, eye: Vector3) -> String:
	var spot := ground(goal)
	if not YARD.encloses(spot):
		return "It has to stand in your yard: the power line from the garage gets no further."
	for f in FREE:
		if f[0].intersects(spot):
			return f[1]
	if Rect2(World.PAD_AT.x - 1.5, World.PAD_AT.z - 1.5, 3, 3).intersects(spot):
		return "The launch pad has to stay free."
	if spot.grow(0.3).has_point(Vector2(eye.x, eye.z)):
		return "You are standing in the way."
	var other := _touches(space, goal, AABB(Vector3(-WIDE / 2, 0.02, -DEEP / 2), Vector3(WIDE, RIDGE, DEEP)))
	if other:
		return "The %s is in the way." % other.title if other is Carryable or other is Usable else "There is no room for it there."
	other = _touches(space, goal, AABB(Vector3(-DOOR / 2 - 0.2, 0.05, DEEP / 2), Vector3(DOOR + 0.4, 1.8, 0.8)))
	if other and not other is Carryable:
		return "The door couldn't open there."
	return ""


## Something else that is in this box, in the shed's own space.
func _touches(space: PhysicsDirectSpaceState3D, at: Transform3D, room: AABB) -> Object:
	var q := PhysicsShapeQueryParameters3D.new()
	var b := BoxShape3D.new()
	b.size = room.size
	q.shape = b
	q.transform = at * Transform3D(Basis(), room.get_center())
	q.collision_mask = 3
	q.margin = 0.0
	var mine: Array[RID] = [get_rid()]
	for s in _solids:
		mine.append(s.get_rid())
	q.exclude = mine
	var hit := space.intersect_shape(q, 1)
	return hit[0].collider if hit else null


# ---- up and down

func pick_up() -> void:
	_leave()
	_quarter = 0
	_turned = 0.0
	super()
	_riders.clear()


func put_down(at: Vector3, yaw: float) -> void:
	super(at, yaw)
	stand_there()
	_rise()


## From now on it is a room. Also for one that was loaded, see _process.
func stand_there() -> void:
	_leave()
	standing = true
	all.append(self)
	Game.climates.append(self)
	hot = 0.0
	warm = Game.temperature
	var spot := ground(global_transform).grow(-WALL)
	_room = AABB(Vector3(spot.position.x, -0.1, spot.position.y), Vector3(spot.size.x, RIDGE + 0.1, spot.size.y))
	Game.rooms.append(_room)
	Lawn.keep_clear(get_parent().world, global_transform, Vector2(WIDE + 0.1, DEEP + 0.1))
	_touchable(true)
	_probe.visible = true
	_put_walls()
	_draw_line()


func _leave() -> void:
	if not standing:
		return
	standing = false
	fan.rest()
	all.erase(self)
	Game.climates.erase(self)
	Game.rooms.erase(_room)
	for w in _walls:
		Network.walls.erase(w)
	_walls.clear()
	if is_inside_tree() and get_parent().get("world"):
		Lawn.give_back(get_parent().world, global_transform, Vector2(WIDE + 0.1, DEEP + 0.1))
	_touchable(false)
	_probe.visible = false
	if _line:
		_line.queue_free()
		_line = null


func _touchable(yes: bool) -> void:
	for b in _solids:
		b.collision_layer = 0 if not yes else 1 if not b is Usable else 3


## What it is made of comes one after the other, with a hammer.
func _rise() -> void:
	var all_ := ["floor", "walls", "roof", "rest"].map(func(n): return find_child(n, true, false))
	for i in all_.size():
		all_[i].visible = i == 0
	for i in all_.size():
		Sounds.play("thud" if i % 2 else "clack", global_position, -9.0, 0.8 + 0.12 * i)
		all_[i].visible = true
		if not is_inside_tree():
			return
		await get_tree().create_timer(0.35).timeout


## What keeps it from being taken down, or "".
func in_use() -> String:
	if has_point(Game.walker):
		return "You are standing in it."
	var other := _touches(get_world_3d().direct_space_state, global_transform, AABB(Vector3(-WIDE / 2, 0.05, -DEEP / 2), Vector3(WIDE, RIDGE, DEEP)))
	if other:
		return "It isn't empty: the %s is still there." % other.title if other is Carryable or other is Usable else "It isn't empty."
	return ""


func take_down() -> void:
	var main := get_parent()
	if main.player.held:
		main.toast("Put down the %s first." % main.player.held.title)
	elif in_use():
		main.toast(in_use() + " Clear it out first, and then it can stand elsewhere.", 6.0)
	else:
		Sounds.play("rip", global_position)
		main.player.pick_up(self)


# ---- the door and the lamp

func swing() -> void:
	open = not open
	Sounds.play("clack", to_global(Vector3(0, 1, DEEP / 2)), -8.0, 0.9 if open else 0.7)
	for d in _doors:
		d.hint = "close it" if open else "open it"
	_put_walls()


func shine(on: bool) -> void:
	lit = on
	_lamp.visible = on and not held
	_bulb.material_override = MeshKit.mat(Color(1.0, 0.93, 0.8), 0.3, 0.0, 5.0) if on else MeshKit.mat(Color(0.8, 0.8, 0.76), 0.3)
	_switch.hint = "switch the light %s" % ("off" if on else "on")


func _process(delta: float) -> void:
	if held:
		_lamp.visible = false
		return
	if not standing:
		stand_there()
		_lamp.visible = lit
	var to := 1.0 if open else 0.0
	if _swing != to:
		_swing = move_toward(_swing, to, delta / 0.7)
		for s in [-1, 1]:
			find_child("hinge_%d" % s, true, false).rotation.y = s * smoothstep(0.0, 1.0, _swing) * SWINGS
	_lamp.visible = lit
	_probe.ambient_color_energy = 0.14 + 0.34 * float(lit) + 0.16 * _swing
	_ask -= delta
	if _ask <= 0.0:
		_ask = 0.25
		fan.ask(get_parent().boards)
	if fan.on:
		Power.of(get_parent()).draw(WallFan.WATTS)
	var sum := 0.0
	var mint: Mint = get_parent().mint
	for m in mint.machines():
		if m.mining and has_point(m.global_position):
			sum += mint.watts(m)
	hot = lerpf(hot, sum * HEAT * (AIRY if open else 1.0) * (WallFan.LEAVES if fan.on else 1.0), 1.0 - exp(-delta / (20.0 if open else 25.0 if fan.on else 45.0)))
	warm = Game.temperature + hot


# ---- what others ask it

func has_point(p: Vector3) -> bool:
	return _room.has_point(p)


## dB that its walls keep in.
func hush() -> float:
	return HUSH_OPEN if open else HUSH - HUSH_FAN * float(fan.on)


## Lux from the lamp, the window, and the door when it is open.
func light(p: Vector3) -> float:
	var way := maxf(DEEP / 2 - to_local(p).z, 0.0)
	return 40.0 + 260.0 * float(lit) + (2600.0 * exp(-way / 0.9) if open else 0.0)


## A socket for the plug of a scooter: next to the door.
func socket() -> Vector3:
	return to_global(Vector3(-WIDE / 2 + WALL + 0.03, 0.42, DEEP / 2 - 0.6))


## The points a cable takes from the ground inside to the ground outside: through the door.
func doorway(floor_y: float) -> Array:
	return [to_global(Vector3(0, floor_y, DEEP / 2 - 0.25)), to_global(Vector3(0, floor_y, DEEP / 2 + 0.3))]


func _put_walls() -> void:
	for w in _walls:
		Network.walls.erase(w)
	_walls.clear()
	if not standing:
		return
	var boxes := [
		AABB(Vector3(-WIDE / 2, 0, -DEEP / 2), Vector3(WIDE, HIGH, WALL)), AABB(Vector3(-WIDE / 2, 0, -DEEP / 2), Vector3(WALL, HIGH, DEEP)),
		AABB(Vector3(WIDE / 2 - WALL, 0, -DEEP / 2), Vector3(WALL, HIGH, DEEP)), AABB(Vector3(-WIDE / 2, HIGH + 0.1, -DEEP / 2), Vector3(WIDE, 0.4, DEEP))]
	if open:
		for s in [-1, 1]:
			boxes.append(AABB(Vector3(s * (WIDE + DOOR) / 4 - (WIDE - DOOR) / 4, 0, DEEP / 2 - WALL), Vector3((WIDE - DOOR) / 2, HIGH, WALL)))
	else:
		boxes.append(AABB(Vector3(-WIDE / 2, 0, DEEP / 2 - WALL), Vector3(WIDE, HIGH, WALL)))
	for b in boxes:
		_walls.append([global_transform * b, WOOD_TAKES])
	Network.walls.append_array(_walls)


## The power line hangs from the nearest corner of the garage or the house that it can see.
func _draw_line() -> void:
	var to := to_global(MAST + Vector3(0, 0.1, 0))
	var from: Array = LINES.duplicate()
	from.sort_custom(func(a, b): return a.distance_to(to) < b.distance_to(to))
	var best: Vector3 = from[0]
	for p in from:
		if _clear(p, to):
			best = p
			break
	var pts := PackedVector3Array()
	var sag := 0.03 * best.distance_to(to)
	for i in 21:
		var t := i / 20.0
		pts.append(best.lerp(to, t) - Vector3(0, 4.0 * t * (1.0 - t) * sag, 0))
	_line = MeshInstance3D.new()
	_line.mesh = MeshKit.tube(pts, 0.008, 6)
	_line.material_override = MeshKit.mat(Color(0.05, 0.05, 0.055), 0.7)
	_line.top_level = true
	add_child(_line)
	MeshKit.box(_line, Vector3(0.07, 0.12, 0.07), MeshKit.mat(Color(0.75, 0.75, 0.72), 0.5), best)


func _clear(a: Vector3, b: Vector3) -> bool:
	for w in [World.HOUSE, AABB(Vector3(-3.78, 0, -3.28), Vector3(7.5, 4.3, 6.56))]:
		if w.grow(-0.02).intersects_segment(a.lerp(b, 0.02), b) != null:
			return false
	return true


# ---- looks

static func _slope() -> Vector2:
	return Vector2(Vector2(WIDE / 2, RIDGE - HIGH).length() + 0.22, atan2(RIDGE - HIGH, WIDE / 2))


## One half of the roof: the middle of a board `off` metres above the slope.
static func _slab(side: int, off: float) -> Transform3D:
	var long := _slope().x
	var turned := Basis(Vector3.BACK, -side * _slope().y)
	return Transform3D(turned, Vector3(0, RIDGE, 0) + turned * Vector3(side * long / 2, off, 0))


static func model_of(n: Node3D) -> Array:
	var part := {}
	for k in ["floor", "walls", "roof", "rest"]:
		part[k] = Node3D.new()
		part[k].name = k
		n.add_child(part[k])
	var red := MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.13, "along_x": false, "light_tone": Color(0.47, 0.13, 0.09), "dark_tone": Color(0.33, 0.08, 0.06), "gloss": 0.85})
	var pine := MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.13, "along_x": false, "light_tone": Color(0.76, 0.60, 0.40), "dark_tone": Color(0.58, 0.42, 0.25), "gloss": 0.7})
	var white := MeshKit.mat(Color(0.88, 0.87, 0.83), 0.6)
	var dark := MeshKit.mat(Color(0.13, 0.13, 0.14), 0.95)
	var steel := MeshKit.mat(Color(0.2, 0.2, 0.21), 0.45, 0.7)
	MeshKit.box(part.floor, Vector3(WIDE, 0.02, DEEP), MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.16, "light_tone": Color(0.62, 0.48, 0.32), "dark_tone": Color(0.44, 0.31, 0.19), "gloss": 0.75}), Vector3(0, -0.005, 0))
	# The walls, as boxes: [size, middle]. The window is on the left.
	const SILL := 1.0
	const TOP := 1.86
	const GLASS := 1.3
	var side := DEEP - 2 * WALL
	var beside := (side - GLASS) / 2
	var front := (WIDE - DOOR) / 2
	var walls := [
		[Vector3(WIDE, HIGH, WALL), Vector3(0, HIGH / 2, -DEEP / 2 + WALL / 2)],
		[Vector3(WALL, HIGH, side), Vector3(WIDE / 2 - WALL / 2, HIGH / 2, 0)],
		[Vector3(WALL, SILL, side), Vector3(-WIDE / 2 + WALL / 2, SILL / 2, 0)],
		[Vector3(WALL, HIGH - TOP, side), Vector3(-WIDE / 2 + WALL / 2, (HIGH + TOP) / 2, 0)],
		[Vector3(DOOR, HIGH - DOOR_HIGH, WALL), Vector3(0, (HIGH + DOOR_HIGH) / 2, DEEP / 2 - WALL / 2)],
	]
	for s in [-1, 1]:
		walls.append([Vector3(WALL, TOP - SILL, beside), Vector3(-WIDE / 2 + WALL / 2, (SILL + TOP) / 2, s * (GLASS + beside) / 2)])
		walls.append([Vector3(front, HIGH, WALL), Vector3(s * (DOOR + front) / 2, HIGH / 2, DEEP / 2 - WALL / 2)])
	for w in walls:  # red boards outside, bare ones inside
		var thin: Vector3 = w[0]
		var axis := 0 if is_equal_approx(thin.x, WALL) else 2
		thin[axis] = WALL / 2
		var out := Vector3.ZERO
		out[axis] = signf(w[1][axis]) * WALL / 4
		MeshKit.box(part.walls, thin, red, w[1] + out)
		MeshKit.box(part.walls, thin, pine, w[1] - out)
	for s in [-1, 1]:
		for skin in [[red, WALL / 4], [pine, -WALL / 4]]:
			var gable := PrismMesh.new()
			gable.size = Vector3(WIDE, RIDGE - HIGH, WALL / 2)
			MeshKit.add(part.walls, gable, skin[0], Vector3(0, (HIGH + RIDGE) / 2, s * (DEEP / 2 - WALL / 2 + skin[1])))
		MeshKit.box(part.walls, Vector3(0.04, 0.09, side), pine, Vector3(s * (WIDE / 2 - WALL - 0.015), HIGH + 0.01, 0))  # no daylight under the roof
		for z in [-1, 1]:  # white boards at the corners
			MeshKit.box(part.walls, Vector3(0.11, HIGH, 0.11), white, Vector3(s * (WIDE / 2 - 0.035), HIGH / 2, z * (DEEP / 2 - 0.035)))
		# The roof: bare boards below, felt above, and a white edge.
		for layer in [[0.02, 0.0, pine, 0.0], [0.05, 0.035, dark, 0.02]]:
			var b := MeshKit.box(part.roof, Vector3(_slope().x + layer[3], layer[0], DEEP + 0.4 + layer[3]), layer[2])
			b.transform = _slab(s, 0.012 + layer[1]) * b.transform
		for z in [-1, 1]:
			var edge := MeshKit.box(part.roof, Vector3(_slope().x, 0.13, 0.025), white)
			edge.transform = _slab(s, 0.0) * Transform3D(Basis(), Vector3(0, 0, z * (DEEP / 2 + 0.21))) * edge.transform
	MeshKit.box(part.roof, Vector3(0.24, 0.03, DEEP + 0.42), dark, Vector3(0, RIDGE + 0.055, 0))
	MeshKit.box(part.roof, Vector3(0.1, 0.12, DEEP - 0.1), pine, Vector3(0, RIDGE - 0.07, 0))
	for z in [-1.35, 0.0, 1.35]:
		MeshKit.box(part.roof, Vector3(WIDE - 0.1, 0.1, 0.06), pine, Vector3(0, HIGH + 0.05, z))
	# The window: a frame, a cross, and glass.
	var win := Vector3(-WIDE / 2 + WALL / 2, (SILL + TOP) / 2, 0)
	MeshKit.box(part.rest, Vector3(0.006, TOP - SILL, GLASS), MeshKit.mat(Color(0.8, 0.9, 0.95, 0.12), 0.05), win).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for y in [-1, 1]:
		MeshKit.box(part.rest, Vector3(WALL + 0.07, 0.07, GLASS + 0.14), white, win + Vector3(0, y * (TOP - SILL) / 2, 0))
	for z in [-1, 0, 1]:
		MeshKit.box(part.rest, Vector3(WALL + (0.05 if z else -0.04), TOP - SILL, 0.07 if z else 0.03), white, win + Vector3(0, 0, z * GLASS / 2))
	MeshKit.box(part.rest, Vector3(WALL - 0.04, 0.03, GLASS), white, win)
	# The door: a white frame, and two leaves on hinges.
	var at := Vector3(0, 0, DEEP / 2)
	for s in [-1, 1]:
		MeshKit.box(part.rest, Vector3(0.09, DOOR_HIGH + 0.09, 0.03), white, at + Vector3(s * (DOOR / 2 + 0.045), (DOOR_HIGH + 0.09) / 2, 0.015))
		var hinge := Node3D.new()
		hinge.name = "hinge_%d" % s
		hinge.position = at + Vector3(s * DOOR / 2, 0, 0.0)
		part.rest.add_child(hinge)
		var w := DOOR / 2 - 0.006
		MeshKit.box(hinge, Vector3(w, DOOR_HIGH - 0.02, 0.03), red, Vector3(-s * w / 2, DOOR_HIGH / 2, 0.0))
		for y in [0.25, 1.0, 1.75]:
			MeshKit.box(hinge, Vector3(w - 0.02, 0.1, 0.018), white, Vector3(-s * w / 2, y, 0.022))
			MeshKit.box(hinge, Vector3(w - 0.02, 0.1, 0.018), pine, Vector3(-s * w / 2, y, -0.022))
		for y in [0.25, 1.75]:
			MeshKit.box(hinge, Vector3(0.3, 0.035, 0.006), steel, Vector3(-s * 0.15, y, 0.034))
		for z in [-1, 1]:
			MeshKit.box(hinge, Vector3(0.022, 0.16, 0.022), steel, Vector3(-s * (w - 0.07), 1.0, z * 0.045))
	MeshKit.box(part.rest, Vector3(DOOR + 0.24, 0.09, 0.035), white, at + Vector3(0, DOOR_HIGH + 0.045, 0.018))
	# Its number, which is also what one presses to take it down.
	var plate := at + Vector3(DOOR / 2 + 0.52, 1.55, 0.012)
	MeshKit.slab(part.rest, Vector3(0.32, 0.2, 0.012), 0.02, MeshKit.mat(Color(0.05, 0.14, 0.36), 0.25), plate - Vector3(0, 0.1, 0))
	MeshKit.label(part.rest, "42 b", plate + Vector3(0, 0, 0.008), 120.0, Color(0.95, 0.95, 0.92), Vector3.ZERO)
	# Inside: a lamp from the beam, its switch, sockets, and the box where the power line comes in.
	MeshKit.cyl(part.rest, 0.006, 0.14, steel, Vector3(0, 2.14, 0))
	MeshKit.cyl(part.rest, 0.16, 0.07, MeshKit.mat(Color(0.12, 0.28, 0.2), 0.4, 0.2), Vector3(0, 2.08, 0), Vector3.ZERO, 0.04)
	MeshKit.ball(part.rest, 0.034, white, Vector3(0, 2.03, 0)).name = "bulb"
	var inside := DEEP / 2 - WALL
	_plate(part.rest, Vector3(DOOR / 2 + 0.2, 1.15, inside), PI, false)
	_plate(part.rest, Vector3(-WIDE / 2 + WALL, 0.42, DEEP / 2 - 0.6), PI / 2, true)
	for z in [-1.5, 0.3]:
		_plate(part.rest, Vector3(WIDE / 2 - WALL, 1.12, z), -PI / 2, true)
	for x in [-0.9, 0.9]:
		_plate(part.rest, Vector3(x, 1.12, -inside), 0.0, true)
	var fuses := Vector3(0, 1.75, -inside + 0.04)
	MeshKit.box(part.rest, Vector3(0.24, 0.18, 0.08), MeshKit.mat(Color(0.7, 0.71, 0.7), 0.5), fuses)
	for i in 4:
		MeshKit.box(part.rest, Vector3(0.025, 0.05, 0.02), MeshKit.mat(Color(0.1, 0.1, 0.11), 0.4), fuses + Vector3(-0.066 + i * 0.044, 0, 0.045))
	MeshKit.cyl(part.rest, 0.012, RIDGE - 1.8, steel, Vector3(0, (RIDGE + 1.8) / 2, -inside + 0.02))
	MeshKit.cyl(part.rest, 0.018, 0.5, steel, MAST - Vector3(0, 0.12, 0))
	MeshKit.ball(part.rest, 0.035, MeshKit.mat(Color(0.35, 0.16, 0.1), 0.2), MAST + Vector3(0, 0.12, 0))
	walls.append([Vector3(0.02, TOP - SILL, GLASS), win])
	return walls


## A double socket or a switch on a wall, looking along +z when it isn't turned.
static func _plate(n: Node3D, at: Vector3, yaw: float, socket_: bool) -> void:
	var p := Node3D.new()
	p.transform = Transform3D(Basis(Vector3.UP, yaw), at)
	n.add_child(p)
	var white := MeshKit.mat(Color(0.92, 0.92, 0.89), 0.4)
	var dark := MeshKit.mat(Color(0.1, 0.1, 0.11), 0.5)
	MeshKit.box(p, Vector3(0.16 if socket_ else 0.085, 0.085, 0.02), white, Vector3(0, 0, 0.01))
	if socket_:
		for x in [-0.038, 0.038]:
			MeshKit.cyl(p, 0.023, 0.004, dark, Vector3(x, 0, 0.02), Vector3(90, 0, 0))
	else:
		MeshKit.box(p, Vector3(0.045, 0.055, 0.012), white, Vector3(0, 0, 0.022), Vector3(7, 0, 0))
