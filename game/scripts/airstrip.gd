class_name Airstrip
extends Node3D
## The farmer's field beyond the gravel track: his tractor, the board and the shelter of the flying club, and, once it
## is rented, a mown runway along x with a white line across its middle to land on. Its middle is the origin.

const MID := Vector3(0, 0, 78)
const LONG := 110.0
const WIDE := 10.0
const LANES := 3
## The same for Frame's simulator. Mown and rolled it is about as firm as gravel.
const ZONE := {"at": MID, "size": Vector3(LONG, 0, WIDE), "ground": 2}
const PARK := Vector3(13, 0, -7.4)  ## where the tractor stands, from the middle
const BOARD_AT := Vector3(4.4, 0, -11.2)
const SHELTER_AT := Vector3(-3.2, 0, -11.4)
const POST_AT := SHELTER_AT + Vector3(1.98, 1.15, -1.2)  ## the socket on a post of the shelter, for a scooter
const TABLE_AT := SHELTER_AT + Vector3(-0.3, 0.83, -0.86)  ## and those on its table, for cameras
const CORD := 3.5  ## metres that a scooter's charger reaches
const SPEED := 8.0  ## metres a second of the tractor
const OVER := 2.0  ## metres it goes on beyond the ends
const BEHIND := 2.0  ## metres from the tractor's middle to the mower
const SOCK_AT := Vector3(-14, 0, 9.5)
const RED := Color(0.62, 0.07, 0.05)

static var ready_ := false  ## mown from end to end: planes roll on it

signal mown

var done := 0.0: set = _show_mown  ## lanes that are mown
var driven := -1.0  ## metres along its way, less than 0 while the tractor stands

var _way := PackedVector3Array()
var _lanes := []  ## for each lane how many metres of the way lie before it
var _long := 0.0
var _tractor := StaticBody3D.new()
var _wheels: Array[Node3D] = []
var _turf: MeshInstance3D
var _look: ShaderMaterial
var _signs := Node3D.new()
var _blades: ShaderMaterial
var _rows: Array[Label3D] = []
var _live: MeshInstance3D  ## a lamp: the sockets have power
var _head: Label3D
var _sock: Array[MeshInstance3D] = []


static func holds(p: Vector3) -> bool:
	return absf(p.x - MID.x) < LONG / 2 and absf(p.z - MID.z) < WIDE / 2


## The socket for something that stands at `p`, or null. Whoever rents the strip may use what the club's solar panel gives.
static func socket(p: Vector3) -> Variant:
	return MID + POST_AT + Vector3(0.05, 0, 0) if ready_ and p.distance_to(MID + POST_AT) < CORD else null


## Whether something at `p` lies on the table with the sockets.
static func on_table(p: Vector3) -> bool:
	var at := p - MID - SHELTER_AT - Vector3(-0.3, 0.8, -0.5)
	return ready_ and absf(at.x) < 1.25 and absf(at.z) < 0.5 and at.y > -0.05 and at.y < 0.4


func _init(blades: ShaderMaterial) -> void:
	_blades = blades


func _ready() -> void:
	position = MID
	_find_way()
	var where := Vector4(MID.x, MID.z, LONG / 2, WIDE / 2)
	_look = MeshKit.shader_mat("res://shaders/turf.gdshader", {"strip": where})
	_blades.set_shader_parameter("strip", where)
	var plane := PlaneMesh.new()
	plane.size = Vector2(LONG, WIDE)
	_turf = MeshKit.add(self, plane, _look, Vector3(0, 0.002, 0))
	_turf.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_tractor()
	_build_board()
	_build_shelter()
	_build_power()
	_build_signs()
	for n in [_tractor, _signs]:
		_far(n, 160.0)
	done = 0.0


## What is small isn't drawn from far away.
static func _far(n: Node, most: float) -> void:
	for g in n.find_children("*", "GeometryInstance3D", true, false):
		g.visibility_range_end = most


func _show_mown(v: float) -> void:
	done = v
	ready_ = v >= LANES
	if _turf == null:
		return
	_turf.visible = v > 0.0
	_signs.visible = ready_
	_live.material_override = MeshKit.mat(Ui.GOOD if ready_ else Color(0.2, 0.2, 0.2), 0.4, 0.0, 2.0 if ready_ else 0.0)
	_look.set_shader_parameter("done", v)
	_blades.set_shader_parameter("mown", v)


# ---- the tractor

## From where it stands along the board to the west end, up and down the strip, and back in a wide turn.
func _find_way() -> void:
	var wide := WIDE / LANES
	var end := LONG / 2 + OVER
	var z := -WIDE / 2 + wide / 2
	_way = [PARK, Vector3(-end, 0, PARK.z)]
	_bend(Vector3(-end, 0, (PARK.z + z) / 2), (z - PARK.z) / 2, -1)
	for i in LANES:
		var s := 1 if i % 2 == 0 else -1
		_way.append(Vector3(-s * end, 0, z + i * wide))
		_lanes.append(_length())
		_way.append(Vector3(s * end, 0, z + i * wide))
		if i < LANES - 1:
			_bend(Vector3(s * end, 0, z + (i + 0.5) * wide), wide / 2, s)
	var last := z + (LANES - 1) * wide
	_bend(Vector3(end, 0, (last + PARK.z) / 2), (PARK.z - last) / 2, 1)
	_way.append(Vector3(end, 0, PARK.z))
	_way.append(PARK)
	_long = _length()


## Half a circle round `mid`, from z - r to z + r, bulging to the side of `s`.
func _bend(mid: Vector3, r: float, s: int) -> void:
	for i in range(1, 12):
		var a := PI * i / 12.0
		_way.append(mid + Vector3(s * absf(r) * sin(a), 0, -r * cos(a)))


func _length() -> float:
	var l := 0.0
	for i in range(1, _way.size()):
		l += _way[i].distance_to(_way[i - 1])
	return l


func mow() -> void:
	driven = 0.0


func _process(delta: float) -> void:
	if ready_:
		_show_wind()
	if driven < 0.0:
		return
	var at := _place(driven)
	# It waits for whoever stands in its way.
	var to := at.affine_inverse() * (Game.walker - MID) if Game.walker.is_finite() else Vector3(99, 0, 0)
	if absf(to.x) < 2.2 and to.z > -2.5 and to.z < 5.5:
		return
	driven += SPEED * delta
	for w in _wheels:
		w.rotate_object_local(Vector3.UP, SPEED * delta / w.get_meta("r"))
	if driven >= _long:
		driven = -1.0
		_tractor.transform = _place(_long)
		done = LANES
		mown.emit()
		return
	_tractor.transform = _place(driven)
	var n := 0.0
	for l in _lanes:
		n += clampf((driven - l - OVER - BEHIND) / LONG, 0.0, 1.0)
	if n < LANES:
		done = n


func _place(s: float) -> Transform3D:
	for i in range(1, _way.size()):
		var l := _way[i].distance_to(_way[i - 1])
		if s <= l and l > 0.01 or i == _way.size() - 1:
			var way := (_way[i] - _way[i - 1]).normalized()
			return Transform3D(Basis(Vector3.UP, atan2(way.x, way.z)), _way[i - 1] + way * minf(s, l))
		s -= l
	return Transform3D()


func _build_tractor() -> void:
	_tractor.collision_layer = 3
	_tractor.set_meta("moves", true)
	_tractor.transform = _place(0.0)
	add_child(_tractor)
	var red := MeshKit.mat(RED, 0.45, 0.1)
	var grey := MeshKit.mat(Color(0.33, 0.34, 0.35), 0.6, 0.3)
	var rubber := MeshKit.mat(Color(0.045, 0.045, 0.05), 0.95)
	var cream := MeshKit.mat(Color(0.82, 0.76, 0.6), 0.5)
	MeshKit.slab(_tractor, Vector3(0.62, 0.62, 1.5), 0.08, red, Vector3(0, 0.72, 0.95))  # bonnet
	MeshKit.box(_tractor, Vector3(0.5, 0.46, 0.02), grey, Vector3(0, 1.0, 1.705))  # grille
	for x in [-0.18, 0.18]:
		MeshKit.cyl(_tractor, 0.075, 0.05, cream, Vector3(x, 1.16, 1.71), Vector3(90, 0, 0))
	MeshKit.box(_tractor, Vector3(0.42, 0.4, 2.1), grey, Vector3(0, 0.62, 0.35))
	MeshKit.cyl(_tractor, 0.035, 0.8, grey, Vector3(0.2, 1.7, 1.2))
	for s in [-1, 1]:
		_wheel(Vector3(s * 0.72, 0.68, -0.45), 0.68, 0.34, rubber, cream)
		_wheel(Vector3(s * 0.6, 0.38, 1.4), 0.38, 0.2, rubber, cream)
		MeshKit.box(_tractor, Vector3(0.42, 0.05, 1.0), red, Vector3(s * 0.7, 1.42, -0.45))
		MeshKit.box(_tractor, Vector3(0.05, 0.75, 0.95), red, Vector3(s * 0.48, 1.05, -0.45))
	MeshKit.box(_tractor, Vector3(0.46, 0.07, 0.42), grey, Vector3(0, 1.02, -0.5))  # the seat
	MeshKit.box(_tractor, Vector3(0.46, 0.36, 0.06), grey, Vector3(0, 1.22, -0.72))
	MeshKit.cyl(_tractor, 0.02, 0.5, grey, Vector3(0, 1.32, 0.18), Vector3(30, 0, 0))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.17
	ring.outer_radius = 0.2
	MeshKit.add(_tractor, ring, rubber, Vector3(0, 1.52, 0.06), Vector3(-60, 0, 0))
	# The mower behind it, as wide as a lane, and its roller.
	var wide := WIDE / LANES
	MeshKit.slab(_tractor, Vector3(wide, 0.22, 1.0), 0.05, red, Vector3(0, 0.14, -1.85))
	MeshKit.cyl(_tractor, 0.16, wide, grey, Vector3(0, 0.16, -2.55), Vector3(0, 0, 90))
	MeshKit.box(_tractor, Vector3(0.1, 0.1, 1.1), grey, Vector3(0, 0.42, -1.4), Vector3(-14, 0, 0))
	for b in [[Vector3(1.75, 1.45, 2.9), Vector3(0, 0.72, 0.28)], [Vector3(wide, 0.4, 1.5), Vector3(0, 0.2, -1.95)]]:
		var c := CollisionShape3D.new()
		c.shape = BoxShape3D.new()
		c.shape.size = b[0]
		c.position = b[1]
		_tractor.add_child(c)
	var bert := Person.new({"top": Color(0.2, 0.3, 0.45), "legs": Color(0.25, 0.24, 0.2), "skin": Color(0.8, 0.58, 0.47), "hair": Color(0.62, 0.6, 0.56), "style": "beard"})
	bert.position = Vector3(0, 0.22, -0.48)
	_tractor.add_child(bert)
	for s in [-1, 1]:  # his knees: what is below them is in the tractor
		MeshKit.cyl(_tractor, 0.075, 0.46, MeshKit.mat(Color(0.25, 0.24, 0.2), 0.9), Vector3(s * 0.12, 1.11, -0.2), Vector3(82, 0, 0))


func _wheel(at: Vector3, r: float, wide: float, rubber: Material, hub: Material) -> void:
	var n := Node3D.new()
	n.position = at
	n.rotation.z = -PI / 2  # its y points along the axle
	n.set_meta("r", r)
	_tractor.add_child(n)
	_wheels.append(n)
	MeshKit.cyl(n, r, wide, rubber, Vector3.ZERO, Vector3.ZERO, -1, 28)
	MeshKit.cyl(n, r * 0.55, wide + 0.02, hub, Vector3.ZERO, Vector3.ZERO, -1, 20)
	for i in 10:
		MeshKit.box(n, Vector3(0.05, wide * 1.02, r * 0.16), rubber, Vector3(0, 0, r).rotated(Vector3.UP, i * TAU / 10), Vector3(0, i * 36.0, 0))


# ---- the board, the shelter and the signs

func _build_board() -> void:
	var n := Node3D.new()
	n.position = BOARD_AT
	add_child(n)
	var wood := MeshKit.shader_mat("res://shaders/wood.gdshader")
	for x in [-0.95, 0.95]:
		MeshKit.box(n, Vector3(0.09, 2.15, 0.09), wood, Vector3(x, 1.075, 0.06))
	MeshKit.box(n, Vector3(2.1, 1.25, 0.03), MeshKit.mat(Color(0.93, 0.9, 0.82), 0.8), Vector3(0, 1.45, 0))
	MeshKit.box(n, Vector3(2.3, 0.05, 0.3), wood, Vector3(0, 2.17, 0), Vector3(-8, 0, 0))
	_head = MeshKit.label(n, "", Vector3(0, 1.93, -0.017), 120.0, Color(0.6, 0.08, 0.05), Vector3(0, 180, 0))
	for i in 7:
		_rows.append(MeshKit.label(n, "", Vector3(0, 1.75 - i * 0.125, -0.017), 72.0, Color(0.12, 0.13, 0.14), Vector3(0, 180, 0)))


func write(head: String, rows: Array) -> void:
	_head.text = head
	for i in _rows.size():
		_rows[i].text = rows[i] if i < rows.size() else ""


## A roof with a table under it and a bench beside it.
func _build_shelter() -> void:
	var n := Node3D.new()
	n.position = SHELTER_AT
	add_child(n)
	var wood := MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.16})
	var green := MeshKit.mat(Color(0.13, 0.25, 0.17), 0.6, 0.2)
	for x in [-1.9, 1.9]:
		for z in [-1.2, 1.2]:
			MeshKit.box(n, Vector3(0.1, 2.5 if z > 0 else 2.2, 0.1), wood, Vector3(x, 1.25 if z > 0 else 1.1, z))
			MeshKit.solid(n, Vector3(0.1, 2.2, 0.1), Vector3(x, 1.1, z))
	MeshKit.box(n, Vector3(4.3, 0.05, 3.0), green, Vector3(0, 2.4, 0), Vector3(-7.1, 0, 0))
	MeshKit.solid(n, Vector3(4.3, 0.05, 3.0), Vector3(0, 2.4, 0), Vector3(-7.1, 0, 0))
	for t in [[Vector3(2.4, 0.05, 0.9), Vector3(-0.3, 0.79, -0.5)], [Vector3(2.4, 0.05, 0.34), Vector3(-0.3, 0.45, 0.85)]]:
		var size: Vector3 = t[0]
		var at: Vector3 = t[1]
		MeshKit.box(n, size, wood, at)
		MeshKit.solid(n, Vector3(size.x, at.y + size.y / 2, size.z), Vector3(at.x, (at.y + size.y / 2) / 2, at.z)).collision_layer = 3
		for x in [-1, 1]:
			MeshKit.box(n, Vector3(0.07, at.y, size.z * 0.8), wood, at + Vector3(x * (size.x / 2 - 0.15), -at.y / 2, 0))


## The club's solar panel looks at the sun from the shelter's roof. A box on a post has a socket for a scooter, and a strip on the table some for cameras.
func _build_power() -> void:
	var n := Node3D.new()
	n.position = SHELTER_AT
	add_child(n)
	var metal := MeshKit.mat(Color(0.75, 0.76, 0.78), 0.35, 0.8)
	var white := MeshKit.mat(Color(0.86, 0.87, 0.86), 0.5)
	var black := MeshKit.mat(Color(0.05, 0.05, 0.06), 0.6)
	var panel := Node3D.new()
	panel.position = Vector3(0, 2.86, 0.1)
	panel.rotation_degrees = Vector3(40, 0, 0)
	n.add_child(panel)
	MeshKit.box(panel, Vector3(1.7, 0.035, 1.0), metal)
	MeshKit.box(panel, Vector3(1.64, 0.004, 0.94), MeshKit.mat(Color(0.02, 0.035, 0.1), 0.12, 0.3), Vector3(0, 0.0185, 0))
	for i in range(1, 10):
		MeshKit.box(panel, Vector3(0.006, 0.001, 0.94), metal, Vector3(-0.82 + i * 0.164, 0.021, 0))
	for i in range(1, 6):
		MeshKit.box(panel, Vector3(1.64, 0.001, 0.006), metal, Vector3(0, 0.021, -0.47 + i * 0.157))
	for x in [-0.7, 0.7]:
		MeshKit.box(n, Vector3(0.03, 0.8, 0.03), metal, Vector3(x, 2.75, -0.24))
		MeshKit.box(n, Vector3(0.03, 0.1, 0.03), metal, Vector3(x, 2.5, 0.44))
	# The box on the post, and the pipe with its cable down from the roof.
	var at := POST_AT - SHELTER_AT
	MeshKit.cyl(n, 0.011, 0.85, metal, at + Vector3(-0.015, 0.64, 0))
	MeshKit.box(n, Vector3(0.06, 0.34, 0.2), white, at + Vector3(0, 0.05, 0))
	MeshKit.cyl(n, 0.028, 0.012, black, at + Vector3(0.03, 0, 0), Vector3(0, 0, 90))
	MeshKit.label(n, "SOLAR", at + Vector3(0.0312, 0.165, 0), 34.0, Color(0.1, 0.12, 0.13), Vector3(0, 90, 0))
	MeshKit.label(n, "for scooters", at + Vector3(0.0312, 0.125, 0), 22.0, Color(0.1, 0.12, 0.13), Vector3(0, 90, 0))
	_live = MeshKit.cyl(n, 0.009, 0.01, black, at + Vector3(0.031, 0.075, 0), Vector3(0, 0, 90))
	at = TABLE_AT - SHELTER_AT
	MeshKit.box(n, Vector3(0.42, 0.035, 0.06), white, at + Vector3(0, 0.0025, 0))
	for x in [-0.15, -0.05, 0.05, 0.15]:
		MeshKit.cyl(n, 0.017, 0.004, black, at + Vector3(x, 0.02, 0))


## Along the far side how far it is to the line, small white markers along both, and a windsock.
func _build_signs() -> void:
	add_child(_signs)
	var white := MeshKit.mat(Color(0.93, 0.93, 0.9), 0.7)
	for i in range(-5, 6):
		var at := Vector3(i * 10, 0, WIDE / 2 + 1.0)
		MeshKit.box(_signs, Vector3(0.62, 0.4, 0.02), MeshKit.mat(RED, 0.6) if i == 0 else white, at + Vector3(0, 0.42, 0))
		for x in [-0.22, 0.22]:
			MeshKit.box(_signs, Vector3(0.03, 0.25, 0.03), white, at + Vector3(x, 0.12, 0))
		MeshKit.label(_signs, str(absi(i) * 10) if i else "LINE", at + Vector3(0, 0.42, -0.0115), 230.0 if i else 170.0, Color(0.1, 0.1, 0.12) if i else Color.WHITE, Vector3(0, 180, 0))
	var cone := CylinderMesh.new()
	cone.top_radius = 0.02
	cone.bottom_radius = 0.09
	cone.height = 0.2
	cone.radial_segments = 10
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = cone
	mm.instance_count = 46
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3((i / 2 - 11) * 5.0, 0.1, (WIDE / 2 + 0.25) * (1 if i % 2 else -1))))
	var cones := MultiMeshInstance3D.new()
	cones.multimesh = mm
	cones.material_override = white
	_signs.add_child(cones)
	MeshKit.cyl(_signs, 0.03, 4.0, MeshKit.mat(Color(0.75, 0.76, 0.78), 0.35, 0.8), SOCK_AT + Vector3(0, 2, 0))
	for i in 5:
		_sock.append(MeshKit.cyl(_signs, 0.16 - i * 0.02, 0.24, MeshKit.mat(Color(0.95, 0.4, 0.08) if i % 2 == 0 else Color(0.95, 0.95, 0.95), 0.8), Vector3.ZERO, Vector3.ZERO, 0.14 - i * 0.02))


## The windsock hangs like the one next to the launch pad.
func _show_wind() -> void:
	var w := get_parent() as World
	for i in _sock.size():
		_sock[i].transform = Transform3D(w._sock[i].basis, w._sock[i].position - w._sock_at + SOCK_AT + Vector3(0, 3.9, 0))
