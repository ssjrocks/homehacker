class_name RobotRing
extends Node3D
## The ring of the robot club in the field: a floor of steel at the height of a table, with a low clear wall and a
## pit, a place for the drivers behind a screen, a scale, and a board with what is on. Its middle is at the ground,
## and the drivers stand at -z.

const HALF := 1.0  ## metres from the middle to the wall
const HIGH := 0.5
const WALL := 0.2
const PIT := Vector3(0, HIGH, 0.78)  ## the middle of the hole
const PIT_WIDE := 0.42
const SQUARES := [Vector3(0.62, HIGH, -0.12), Vector3(-0.62, HIGH, -0.12)]  ## where the robots start: red, blue
const SCALE_AT := Vector3(1.75, 0.75, -1.7)
const DRIVER := Vector3(0, 0, -1.85)
const YELLOW := Color(0.95, 0.72, 0.06)

var weighs := ""  ## what the scale shows
var _shown: Label3D
var _clock: Label3D


func _ready() -> void:
	_floor()
	_walls()
	_roof()
	_stand()


## Is this frame still on the floor?
func holds(f: Frame) -> bool:
	var p := to_local(f.global_position)
	return absf(p.x) < HALF + 0.02 and absf(p.z) < HALF + 0.02 and p.y > HIGH - 0.07


func in_pit(p: Vector3) -> bool:
	return absf(p.x - PIT.x) < PIT_WIDE / 2 + 0.05 and absf(p.z - PIT.z) < PIT_WIDE / 2 + 0.08 and p.y < HIGH


## Anywhere in or around it, where pieces of a fight may lie.
func near(p: Vector3) -> bool:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length() < 9.0


## Puts a robot on its square, looking at the other one. With `as_it_is` it stays on its back if it lies there.
func place(f: Frame, which: int, as_it_is := false) -> void:
	var yaw := PI / 2 if which == 0 else -PI / 2
	var way := Basis(Vector3.UP, yaw)
	var up := f.stand + 0.004
	if as_it_is and f.global_basis.y.y < 0.3:
		way = way * Basis(Vector3.BACK, PI)
		up = f.bounds().end.y + 0.004
	f.global_transform = Transform3D(global_basis * way, to_global(SQUARES[which] + Vector3(0, up, 0)))
	f._start(Vector3.ZERO)


## Two small lamps at the back of a robot, red or blue, so that everybody sees whose it is.
func mark(f: Frame, which: int) -> void:
	var c: Color = [Color(1.0, 0.1, 0.05), Color(0.1, 0.35, 1.0)][which]
	var n := Node3D.new()
	n.name = "lamps"
	f.add_child(n)
	for x in [-0.035, 0.035]:
		MeshKit.ball(n, 0.009, MeshKit.mat(c, 0.4, 0.0, 3.0), Vector3(x, 0.004, 0.084 if f.bounds().size.z > 0.18 else 0.055))


func unmark(f: Frame) -> void:
	if f.has_node("lamps"):
		var n := f.get_node("lamps")
		f.remove_child(n)
		n.queue_free()


## Two that are caught in each other go back to their squares.
func part(them: Array) -> void:
	for i in 2:
		place(them[i], i, true)
	Sounds.play("click", global_position + Vector3(0, 1, 0))


func show_clock(text: String) -> void:
	_clock.text = text


func show_weight(text: String) -> void:
	if _shown.text != text:
		_shown.text = text
		weighs = text


# ---- building it

static func _paint(c: Color) -> Material:
	return MeshKit.mat(c, 0.6)


func _floor() -> void:
	var steel := MeshKit.mat(Color(0.25, 0.26, 0.285), 0.78, 0.1)
	var under := MeshKit.mat(Color(0.12, 0.125, 0.14), 0.8)
	var w := HALF * 2
	var edge := PIT.z - PIT_WIDE / 2  # where the pit begins
	var side := (w - PIT_WIDE) / 2
	var rest := HALF - PIT.z - PIT_WIDE / 2  # behind it
	var tiles := [
		[Vector3(w, 0.04, HALF + edge), Vector3(0, HIGH - 0.02, (edge - HALF) / 2)],
		[Vector3(side, 0.04, HALF - edge), Vector3(-(PIT_WIDE + side) / 2, HIGH - 0.02, (HALF + edge) / 2)],
		[Vector3(side, 0.04, HALF - edge), Vector3((PIT_WIDE + side) / 2, HIGH - 0.02, (HALF + edge) / 2)],
	]
	if rest > 0.005:
		tiles.append([Vector3(PIT_WIDE, 0.04, rest), Vector3(0, HIGH - 0.02, HALF - rest / 2)])
	var solid := StaticBody3D.new()
	solid.collision_layer = 3
	for t in tiles:
		MeshKit.box(self, t[0], steel, t[1])
		var s := CollisionShape3D.new()
		s.shape = BoxShape3D.new()
		s.shape.size = t[0]
		s.position = t[1]
		solid.add_child(s)
	add_child(solid)
	# To robots it is one floor with a hole, `from` the middle of its top: see Frame._solid.
	solid.set_meta("floor", {"shape": "floor", "size": Vector3(w, 0.04, w), "from": Vector3(0, HIGH, 0), "hole": Vector3(PIT.x, 0, PIT.z), "hole_size": Vector3(PIT_WIDE, 0, PIT_WIDE), "ground": 0})
	for x in range(-2, 3):  # the seams between its sheets
		MeshKit.box(self, Vector3(0.003, 0.0008, w), under, Vector3(x * 0.4, HIGH + 0.0002, 0)) if absf(x * 0.4) > PIT_WIDE / 2 else MeshKit.box(self, Vector3(0.003, 0.0008, HALF + edge), under, Vector3(x * 0.4, HIGH + 0.0002, (edge - HALF) / 2))
	# The skirt, and the pit with its yellow rim.
	for s in [-1, 1]:
		for turned in [false, true]:
			var at := Vector3(0, (HIGH - 0.04) / 2, s * (HALF - 0.01))
			var one := MeshKit.box(self, Vector3(w, HIGH - 0.04, 0.02), under, Vector3(at.z, at.y, 0) if turned else at)
			one.rotation.y = PI / 2 if turned else 0.0
		MeshKit.box(self, Vector3(0.025, 0.001, PIT_WIDE), _paint(YELLOW), PIT + Vector3(s * (PIT_WIDE / 2 + 0.0125), 0.0006, 0))
	MeshKit.box(self, Vector3(PIT_WIDE + 0.05, 0.001, 0.025), _paint(YELLOW), PIT + Vector3(0, 0.0006, -PIT_WIDE / 2 - 0.0125))
	MeshKit.box(self, Vector3(PIT_WIDE, 0.02, PIT_WIDE), under, Vector3(PIT.x, 0.06, PIT.z))
	MeshKit.solid(self, Vector3(PIT_WIDE, 0.06, PIT_WIDE), Vector3(PIT.x, 0.04, PIT.z)).collision_layer = 3
	for s in [[PIT + Vector3(-PIT_WIDE / 2, -HIGH / 2, 0), 0.0], [PIT + Vector3(PIT_WIDE / 2, -HIGH / 2, 0), 0.0], [PIT + Vector3(0, -HIGH / 2, -PIT_WIDE / 2), 90.0]]:
		MeshKit.box(self, Vector3(0.01, HIGH - 0.04, PIT_WIDE), under, s[0], Vector3(0, s[1], 0))
		MeshKit.solid(self, Vector3(0.01, HIGH - 0.06, PIT_WIDE), s[0] - Vector3(0, 0.02, 0), Vector3(0, s[1], 0))
	for i in 2:  # their squares
		var c: Color = [Color(0.75, 0.1, 0.07), Color(0.08, 0.27, 0.72)][i]
		for s in [-1, 1]:
			MeshKit.box(self, Vector3(0.42, 0.001, 0.02), _paint(c), SQUARES[i] + Vector3(0, 0.0007, s * 0.2))
			MeshKit.box(self, Vector3(0.02, 0.001, 0.42), _paint(c), SQUARES[i] + Vector3(s * 0.2, 0.0007, 0))


func _walls() -> void:
	var clear := _glass()
	var rail := _paint(YELLOW)
	for k in 4:
		var side := Node3D.new()
		side.rotation.y = k * PI / 2
		add_child(side)
		var s := MeshKit.solid(side, Vector3(HALF * 2 + 0.06, WALL + 0.04, 0.03), Vector3(0, HIGH + WALL / 2 - 0.02, HALF + 0.015))
		s.collision_layer = 1  # hands reach over it
		MeshKit.box(side, Vector3(HALF * 2 + 0.03, WALL, 0.008), clear, Vector3(0, HIGH + WALL / 2, HALF + 0.012))
		MeshKit.box(side, Vector3(HALF * 2 + 0.06, 0.05, 0.035), rail, Vector3(0, HIGH - 0.025, HALF + 0.0175))
		MeshKit.box(side, Vector3(HALF * 2 + 0.03, 0.012, 0.016), rail, Vector3(0, HIGH + WALL, HALF + 0.012))
		MeshKit.box(side, Vector3(0.035, HIGH + WALL + 0.02, 0.035), rail, Vector3(HALF + 0.0175, (HIGH + WALL + 0.02) / 2, HALF + 0.0175))


static func _glass() -> Material:
	var clear := MeshKit.mat(Color(0.75, 0.88, 0.95, 0.13), 0.06)
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return clear


## Four posts with a beam all round, lamps, and the name of the club.
func _roof() -> void:
	var alu := MeshKit.mat(Color(0.55, 0.56, 0.58), 0.65, 0.5)
	const R := 1.45
	const TOP := 2.75
	for x in [-1, 1]:
		for z in [-1, 1]:
			MeshKit.cyl(self, 0.03, TOP, alu, Vector3(x * R, TOP / 2, z * R))
			MeshKit.box(self, Vector3(0.3, 0.02, 0.3), alu, Vector3(x * R, 0.01, z * R))
			MeshKit.solid(self, Vector3(0.08, TOP, 0.08), Vector3(x * R, TOP / 2, z * R))
	for s in [-1, 1]:
		for y in [TOP, TOP - 0.18]:
			MeshKit.cyl(self, 0.02, R * 2, alu, Vector3(0, y, s * R), Vector3(0, 0, 90))
			MeshKit.cyl(self, 0.02, R * 2, alu, Vector3(s * R, y, 0), Vector3(90, 0, 0))
		for k in 8:
			var a := (k - 3.5) * R / 4.0
			MeshKit.cyl(self, 0.01, 0.28, alu, Vector3(a, TOP - 0.09, s * R), Vector3(0, 0, 50.0 * (1 if k % 2 else -1)))
			MeshKit.cyl(self, 0.01, 0.28, alu, Vector3(s * R, TOP - 0.09, a), Vector3(50.0 * (1 if k % 2 else -1), 0, 0))
		for x in [-1, 1]:
			var lamp := Node3D.new()
			lamp.position = Vector3(x * 0.75, TOP - 0.24, s * R)
			lamp.rotation.x = s * -0.75
			add_child(lamp)
			MeshKit.box(lamp, Vector3(0.24, 0.09, 0.16), MeshKit.mat(Color(0.08, 0.08, 0.09), 0.5))
			MeshKit.box(lamp, Vector3(0.21, 0.004, 0.13), MeshKit.mat(Color(1.0, 0.95, 0.85), 0.4, 0.0, 1.6), Vector3(0, -0.046, 0))
	var name_ := MeshKit.box(self, Vector3(2.3, 0.42, 0.02), MeshKit.mat(Color(0.09, 0.095, 0.11), 0.7), Vector3(0, TOP + 0.24, -R))
	name_.rotation.y = 0.0
	MeshKit.label(self, "THE BENT AXLE", Vector3(0, TOP + 0.3, -R - 0.012), 215.0, YELLOW, Vector3(0, 180, 0))
	MeshKit.label(self, "robot fight club", Vector3(0, TOP + 0.12, -R - 0.012), 100.0, Color(0.92, 0.92, 0.9), Vector3(0, 180, 0))
	# The clock, over the far side.
	MeshKit.box(self, Vector3(0.8, 0.26, 0.05), MeshKit.mat(Color(0.03, 0.03, 0.035), 0.5), Vector3(0, TOP - 0.4, R))
	_clock = MeshKit.label(self, "", Vector3(0, TOP - 0.4, R - 0.027), 200.0, Color(1.0, 0.25, 0.1), Vector3(0, 180, 0))


func _stand() -> void:
	var wood := MeshKit.shader_mat("res://shaders/wood.gdshader")
	var frame := MeshKit.mat(Color(0.2, 0.21, 0.24), 0.5, 0.4)
	# Boards to stand on, and the screen between the drivers and the ring.
	MeshKit.box(self, Vector3(4.6, 0.03, 1.1), wood, Vector3(0, 0.015, DRIVER.z - 0.12))
	MeshKit.solid(self, Vector3(4.6, 0.03, 1.1), Vector3(0, 0.015, DRIVER.z - 0.12))
	for x in [-1.05, 1.05]:
		MeshKit.box(self, Vector3(0.04, 1.95, 0.04), frame, Vector3(x, 0.975, -1.32))
	for y in [0.8, 1.93]:
		MeshKit.box(self, Vector3(2.1, 0.035, 0.03), frame, Vector3(0, y, -1.32))
	MeshKit.box(self, Vector3(2.06, 1.1, 0.006), _glass(), Vector3(0, 1.365, -1.32))
	MeshKit.solid(self, Vector3(2.14, 1.95, 0.04), Vector3(0, 0.975, -1.32)).collision_layer = 1  # hands reach round it
	# A small table with the scale.
	var at := SCALE_AT
	MeshKit.box(self, Vector3(0.6, 0.03, 0.5), wood, Vector3(at.x, at.y - 0.055, at.z))
	for x in [-0.26, 0.26]:
		for z in [-0.21, 0.21]:
			MeshKit.box(self, Vector3(0.04, at.y - 0.07, 0.04), wood, Vector3(at.x + x, (at.y - 0.07) / 2, at.z + z))
	MeshKit.solid(self, Vector3(0.6, at.y - 0.04, 0.5), Vector3(at.x, (at.y - 0.04) / 2, at.z)).collision_layer = 3
	MeshKit.slab(self, Vector3(0.36, 0.035, 0.36), 0.02, MeshKit.mat(Color(0.5, 0.51, 0.53), 0.6, 0.3), Vector3(at.x, at.y - 0.04, at.z + 0.03))
	MeshKit.solid(self, Vector3(0.36, 0.04, 0.36), Vector3(at.x, at.y - 0.02, at.z + 0.03)).collision_layer = 3
	MeshKit.box(self, Vector3(0.3, 0.085, 0.02), MeshKit.mat(Color(0.05, 0.055, 0.065), 0.5), Vector3(at.x, at.y + 0.012, at.z - 0.19), Vector3(35, 0, 0))
	_shown = MeshKit.label(self, "0 g", Vector3(at.x, at.y + 0.0185, at.z - 0.2), 34.0, Color(0.4, 1.0, 0.5), Vector3(-35, 180, 0))
