class_name Home
extends Addon
## What a board with a home box runs in the garage: the strip lights, the door and the blind of the window. And the
## box hears the bell at the front door. Without a box, or without power, the light is on, the door open and the
## blind up, as it always was.

const LIGHT := 1
const DOOR := 2
const BLIND := 4
const RINGS := 3.0  ## seconds that BELL stays HIGH
const TRAVEL := 2.49  ## metres that the door goes from open to shut
const DOOR_TIME := 9.0
const BLIND_TIME := 5.0
const PANEL := 0.48
const TOP := 2.5
const FRONT := 2.96
const WINDOW := Vector3(-3.47, 2.22, 0.2)  ## the middle of its upper edge, inside
const AT := Vector3(1.86, 1.15, 2.95)  ## the buttons beside the door, where the cord goes

var shut := 0.0  ## how far the door is, 0 to 1
var down := 0.0  ## and the blind
var keeper: ProtoBoard  ## the board that says so
var asked := 0  ## what its pins say
var _place := Node3D.new()  ## all of it hangs here
var _panels: Array[Node3D] = []
var _solid: StaticBody3D
var _box := BoxShape3D.new()
var _blind := Node3D.new()
var _slats: MeshInstance3D
var _bar: MeshInstance3D
var _cords := Node3D.new()
var _corded := []
var _bell := 0.0
var _rung := false
var _by_hand := false  ## somebody pushed it up, and it stays there until the sketch lets go of DOOR
var _wait := 0.0
var _lit := true


static func info() -> Dictionary:
	return {"homebox": {
		"name": "Home box", "size": Vector2(6, 1), "mass": 0.05, "cover": [5, 17, 5, 0],
		"about": "Runs the garage it is in. LIGHT HIGH turns the light on, DOOR HIGH shuts the garage door, BLIND HIGH lets the blind of the window down. BELL gives HIGH for three seconds when somebody rings at the front door. 3.3 or 5 V.",
		"pins": [["VCC", 0, 0], ["GND", 1, 0], ["LIGHT", 2, 0], ["DOOR", 3, 0], ["BLIND", 4, 0], ["BELL", 5, 0]],
	}}


static func words(l: Dictionary) -> String:
	if not l.powered:
		return "No power: the light stays on, the door open and the blind up"
	var on := int(l.level)
	return "Light %s, door %s, blind %s%s" % ["on" if on & LIGHT else "off", "shut" if on & DOOR else "open", "down" if on & BLIND else "up", "\nThe bell rings: BELL is HIGH" if on & 8 else ""]


static func build(n: Node3D) -> void:
	const MM := 0.001
	var mid := PartModels._breakout(n, "homebox", Vector2(32, 38), Color(0.05, 0.16, 0.30), "")
	MeshKit.box(n, Vector3(31, 13, 29) * MM, MeshKit.mat(Color(0.92, 0.92, 0.90), 0.4), mid + Vector3(0, 7.5, -4) * MM)
	for i in 4:
		var x := (i - 1.5) * 7.4
		Parts._led_smd(n, ["light", "door", "blind", "bell"][i], mid + Vector3(x, 14.2, 6) * MM, Color(0.2, 1.0, 0.3))
		MeshKit.label(n, ["LIGHT", "DOOR", "BLIND", "BELL"][i], mid + Vector3(x, 14.15, 9) * MM, 1.6, Color(0.15, 0.15, 0.16))
	MeshKit.label(n, "HOME", mid + Vector3(0, 14.15, -7) * MM, 4.0, Color(0.05, 0.16, 0.30))


func key() -> String:
	return "home"


func start() -> void:
	Game.strip_light = 1.0
	Game.door_open = 1.0
	Game.blind_up = 1.0
	main.rang.connect(func(): _bell = RINGS)
	add_child(_place)
	_make_door()
	_make_blind()
	_place.add_child(_cords)
	_pose()


func _make_door() -> void:
	var skin := MeshKit.mat(Color(0.82, 0.83, 0.82), 0.45, 0.2)
	for i in 5:
		var p := Node3D.new()
		_place.add_child(p)
		MeshKit.box(p, Vector3(3.2, 0.03, PANEL - 0.006), skin)
		MeshKit.box(p, Vector3(3.2, 0.014, PANEL + 0.004), MeshKit.mat(Color(0.35, 0.36, 0.36), 0.7))  # no daylight between two of them
		MeshKit.box(p, Vector3(3.2, 0.012, 0.02), MeshKit.mat(Color(0.6, 0.61, 0.6), 0.5), Vector3(0, -0.014, 0))
		_panels.append(p)
	_solid = MeshKit.solid(_place, Vector3.ONE, Vector3(0, TOP, FRONT))
	_solid.get_child(0).shape = _box
	# Something to press on both sides of the wall, so that nobody is ever locked in or out.
	for z in [2.94, 3.32]:
		var u := Usable.make(_place, "garage door", "open it by hand", Vector3(0.09, 0.14, 0.05), Vector3(1.86, 1.02, z), by_hand)
		MeshKit.box(u, Vector3(0.09, 0.14, 0.03), MeshKit.mat(Color(0.2, 0.21, 0.22), 0.5), Vector3(0, 0.07, 0))
		for y in [0.045, 0.095]:
			MeshKit.cyl(u, 0.016, 0.012, MeshKit.mat(Color(0.9, 0.9, 0.88), 0.4), Vector3(0, y, -0.02 if z < 3.0 else 0.02), Vector3(90, 0, 0))


func _make_blind() -> void:
	_blind.position = WINDOW
	_place.add_child(_blind)
	MeshKit.box(_blind, Vector3(0.07, 0.08, 1.92), MeshKit.mat(Color(0.88, 0.87, 0.82), 0.6), Vector3(0, 0.03, 0))
	_slats = MeshKit.box(_blind, Vector3(0.006, 1.0, 1.84), MeshKit.mat(Color(0.80, 0.74, 0.60), 0.9))
	_bar = MeshKit.box(_blind, Vector3(0.02, 0.025, 1.86), MeshKit.mat(Color(0.88, 0.87, 0.82), 0.6))


## The player's hand on the button at the wall.
func by_hand() -> void:
	if shut > 0.0 or asked & DOOR:
		_by_hand = true
		Sounds.play("click", AT)
	else:
		main.toast("The door is open. A board with a home box can shut it.")


# ---- every moment

func _process(delta: float) -> void:
	_listen(delta)
	var door := 1.0 if asked & DOOR and not _by_hand else 0.0
	if door > shut and _in_the_way():
		_wait = 1.5
	_wait -= delta
	if _wait > 0.0:
		door = 0.0  # it has eyes, and goes back up
	var was := Vector2(shut, down)
	shut = move_toward(shut, door, delta / DOOR_TIME)
	down = move_toward(down, 1.0 if asked & BLIND else 0.0, delta / BLIND_TIME)
	if was != Vector2(shut, down):
		_pose()
	var lit := keeper == null or asked & LIGHT
	if lit != _lit:
		_lit = lit
		Game.strip_light = 1.0 if lit else 0.0
		main.world.strips(lit)
		Sounds.play("click", Vector3(0, 2.6, 0))


## What the box says, and what it hears.
func _listen(delta: float) -> void:
	var got: ProtoBoard = null
	var pins := 0
	for b: ProtoBoard in main.boards:
		if Game.rooms[0].has_point(b.global_position):
			for d in b.parts:
				if d.kind == "homebox":
					if (_bell > 0.0) != _rung:
						b.sim.set_input(d.id, float(_bell > 0.0))
					if b.looks.get(d.id, {}).get("powered", false):
						got = b
						pins |= int(b.looks[d.id].level)
	_rung = _bell > 0.0
	_bell -= delta
	if not pins & DOOR:
		_by_hand = false
	keeper = got
	asked = pins
	var now := [keeper.global_transform, keeper.held] if keeper else []
	if now != _corded:
		_corded = now
		for c in _cords.get_children():
			c.queue_free()
		if keeper and not keeper.held:
			var box: Dictionary = keeper.parts.filter(func(d): return d.kind == "homebox")[0]
			_lay_cord(keeper.model(box.id).global_transform * Vector3(0.0064, 0.008, -0.035))  # out at its back


## Up to the ceiling, along it and down beside the door, so that nobody trips over it.
func _lay_cord(from: Vector3) -> void:
	var line := [from, Vector3(from.x, TOP, from.z), Vector3(AT.x, TOP, from.z), Vector3(AT.x, TOP, AT.z), AT]
	for i in line.size() - 1:
		if line[i].distance_to(line[i + 1]) > 0.01:
			MeshKit.add(_cords, MeshKit.tube(PackedVector3Array([line[i], line[i + 1]]), 0.0028, 6), MeshKit.mat(Color(0.85, 0.85, 0.83), 0.6))


## Somebody or something under the edge of the door.
func _in_the_way() -> bool:
	var edge := TOP - shut * TRAVEL
	var q := PhysicsShapeQueryParameters3D.new()
	var s := BoxShape3D.new()
	s.size = Vector3(3.1, maxf(minf(edge, 0.5) - 0.06, 0.02), 0.24)
	q.shape = s
	q.transform.origin = Vector3(0, edge - s.size.y / 2 + 0.02, FRONT)
	q.collision_mask = 0xffffffff
	if get_viewport().find_world_3d().direct_space_state.intersect_shape(q, 16).any(func(h): return not h.collider is StaticBody3D):
		return true
	return Vector2(Game.walker.x / 1.75, (Game.walker.z - FRONT) / 0.45).length() < 1.0 and Game.walker.y < 1.0 and edge < 2.0


func _pose() -> void:
	var far := shut * TRAVEL
	for i in 5:
		var u := far - PANEL * (i + 0.5)  # how far its middle is past the corner
		var turn := clampf(u / PANEL + 0.5, 0.0, 1.0) * PI / 2
		_panels[i].position = Vector3(0, TOP - maxf(u, 0.0), FRONT - 0.02 + minf(u, 0.0))
		_panels[i].rotation.x = turn
	_box.size = Vector3(3.2, maxf(far, 0.01), 0.05)
	_solid.position = Vector3(0, TOP - far / 2, FRONT)
	var long := 0.02 + down * 1.13
	_slats.scale.y = long
	_slats.position.y = -long / 2
	_bar.position.y = -long
	Game.door_open = 1.0 - shut
	Game.blind_up = 1.0 - down
