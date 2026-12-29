class_name Spectators
extends Node3D
## The people around the ring: other drivers of the club, who look at the fight and cheer or groan. Everybody has a
## favourite. They come when a fight begins, and more of them on tournament day.
##
## They are made of what the neighbours are made of, melted down to four meshes each: body, head and two arms.

const FEW := 5
const MANY := 9
const FAR := 45.0  ## metres; nobody sees or hears them from further away
const PLACES := [  ## seen from above, around the back of the ring: the player stands in front of it
	Vector3(-1.35, 0, 1.95), Vector3(1.4, 0, 1.9), Vector3(0.02, 0, 2.25), Vector3(-1.95, 0, 0.75), Vector3(2.0, 0, 0.55),
	Vector3(-2.05, 0, -0.35), Vector3(-0.95, 0, 2.75), Vector3(0.85, 0, 2.8), Vector3(2.35, 0, 1.45),
]
const FACES := [0.5, 0.95, 0.12]  ## moods of the three heads that each of them has: calm, glad, sad

static var _melted := {}  ## by name of the robot: [body, arm, [three heads]]
static var _sounds := {}
static var _paint: StandardMaterial3D

var arena: Arena
var _them: Array[Dictionary] = []
var _solid := StaticBody3D.new()
var _saw := []  ## the points and the last blows, as they were a moment ago
var _done := false
var _quiet := 0.0
var _look_in := 0.0
var _task := -1  ## the thread that works out the sounds
var _made := {}


func _init(arena_: Arena) -> void:
	arena = arena_


func _ready() -> void:
	_solid.set_meta("moves", true)  # they come and go: see Frame._solid
	add_child(_solid)


func _process(delta: float) -> void:
	_look_in -= delta
	if _look_in <= 0.0:
		_look_in = 0.25
		var t := arena.tournament
		_come(MANY if t and t.phase == "on" else FEW if arena.fight else 0)
		if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
			_fetch()
	var eye := get_viewport().get_camera_3d()
	visible = _them.size() > 0 and eye != null and eye.global_position.distance_to(global_position) < FAR
	if not visible:
		_saw = []
		return
	_quiet -= delta
	if arena.fight:
		_watch(arena.fight)
	else:
		_saw = []
		_done = false
	for s in _them:
		_move(s, delta)


# ---- who is there

## One at a time, because it takes a moment to make somebody.
func _come(many: int) -> void:
	while _them.size() > many:
		var s: Dictionary = _them.pop_back()
		s.node.queue_free()
		s.shape.queue_free()
	if many == _them.size():
		return
	_work_out_sounds()
	var me := to_local(arena.main.player.global_position)
	var places := range(many).filter(func(i): return not _them.any(func(s): return s.place == i) and PLACES[i].distance_to(me * Vector3(1, 0, 1)) > 0.8)
	if places.is_empty():  # the player stands there
		return
	# Those who fight have something else to do.
	var busy: Array = arena.fight.names if arena.fight else []
	if arena.tournament and arena.tournament.phase == "on":
		busy = arena.tournament.names
	var here := _them.map(func(s): return s.name)
	var free := Rivals.LIST.keys().filter(func(n): return not n in busy and not n in here and not Rivals.LIST[n].has("alone"))
	if free:
		_add(free.pick_random(), places[0])
		_look_in = 0.03


func _add(who: String, place: int) -> void:
	var at: Vector3 = PLACES[place]
	if not _melted.has(who):
		_melted[who] = _melt(Rivals.looks(who))
	var m: Array = _melted[who]
	var s := {"name": who, "place": place, "node": Node3D.new(), "side": randi_range(-1, 1), "joy": 0.0, "next": 0.0, "wait": 0.0, "beat": randf() * TAU, "arms": []}
	s.node.position = at + Vector3(randf_range(-0.08, 0.08), 0, randf_range(-0.08, 0.08))
	s.node.rotation.y = atan2(-at.x, -at.z)
	s.home = s.node.rotation.y
	add_child(s.node)
	_part(s.node, m[0], Vector3.ZERO).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	s.head = _part(s.node, m[2][0], Vector3(0, 1.645, 0))
	for k in [1, -1]:
		var arm := _part(s.node, m[1], Vector3(k * 0.185, 1.375, 0))
		arm.scale.x = k  # the left one is the right one in a mirror
		s.arms.append(arm)
	s.shape = CollisionShape3D.new()
	s.shape.shape = CapsuleShape3D.new()
	s.shape.shape.radius = 0.2
	s.shape.shape.height = 1.75
	s.shape.position = s.node.position + Vector3(0, 0.875, 0)
	_solid.add_child(s.shape)
	_them.append(s)


static func _part(on: Node3D, mesh: Mesh, at: Vector3) -> MeshInstance3D:
	var i := MeshKit.add(on, mesh, _paint, at)
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return i


## One mesh for everything that moves together. The colours go into its corners, so that one material does for all.
static func _melt(looks: Dictionary) -> Array:
	if _paint == null:
		_paint = StandardMaterial3D.new()
		_paint.vertex_color_use_as_albedo = true
		_paint.vertex_color_is_srgb = true
		_paint.roughness = 0.85
	var p := Person.new(looks)
	p._ready()
	# Its left arm hangs down on the body: the only small things out there.
	var body := p.get_children().filter(func(c): return c is MeshInstance3D and not (c.position.x < -0.19 and c.position.y < 1.3))
	var heads := []
	for mood in FACES:
		p.mood = mood
		heads.append(_one(p._head.get_children()))
	var out := [_one(body), _one(p._arm.get_children()), heads]
	p.free()
	return out


static func _one(from: Array) -> ArrayMesh:
	var at := PackedVector3Array()
	var out := PackedVector3Array()
	var colours := PackedColorArray()
	var corners := PackedInt32Array()
	for i: MeshInstance3D in from:
		var m: PrimitiveMesh = i.mesh
		if m is SphereMesh:
			m.radial_segments = 12
			m.rings = 6
		elif m is CylinderMesh:
			m.radial_segments = 12
		elif m is TorusMesh:
			m.rings = 14
			m.ring_segments = 6
		var a := m.get_mesh_arrays()
		var first := at.size()
		at.append_array(i.transform * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array))
		out.append_array(Transform3D(i.basis.orthonormalized(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array))
		var c := PackedColorArray()
		c.resize(at.size() - first)
		c.fill((i.material_override as StandardMaterial3D).albedo_color)
		colours.append_array(c)
		for k in a[Mesh.ARRAY_INDEX]:
			corners.append(first + k)
	var all := []
	all.resize(Mesh.ARRAY_MAX)
	all[Mesh.ARRAY_VERTEX] = at
	all[Mesh.ARRAY_NORMAL] = out
	all[Mesh.ARRAY_COLOR] = colours
	all[Mesh.ARRAY_INDEX] = corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, all)
	return mesh


# ---- what they make of it

func _watch(f: Fight) -> void:
	if not f.them.all(func(x): return is_instance_valid(x)):
		return
	var now := [f.points[0], f.points[1], f.them[0].bumped, f.them[1].bumped]
	if _saw.is_empty():
		_saw = now
	for i in 2:
		if f.result:
			break
		if now[i] - _saw[i] > 2.5:  # a piece came off, or one lies on its back
			feel(i, 1.0)
		elif now[3 - i] != _saw[3 - i] and now[3 - i] > 1.2:
			feel(i, clampf(now[3 - i] * 0.25, 0.35, 0.8))
	_saw = now
	if f.result and not _done:
		_done = true
		_quiet = 0.0
		if f.result.won < 0:
			feel(-1, 0.5)
		else:
			feel(f.result.won, 1.6)


## Something good happened to that one: 0, 1, or -1 for a draw. From 0 to 1, and more when it has won.
func feel(who: int, much: float) -> void:
	var glad := 0
	var sad := 0
	for s in _them:
		if s.wait > 0.0 and absf(s.next) >= much:
			continue
		if s.side == who or s.side < 0 and much >= 0.7 or who < 0:
			s.next = much
			glad += 1
		elif s.side >= 0:
			s.next = -much
			sad += 1
		else:
			continue
		s.wait = randf_range(0.08, 0.35)
	if _quiet > 0.0 and much < 1.5:
		return
	_quiet = 1.1
	var at := to_global(Vector3(0, 1.6, 1.4))
	if glad:
		_sound("cheer", at, -21.0 + much * 5.0 + glad * 0.8)
	if sad:
		_sound("groan", at, -20.0 + much * 4.0 + sad * 0.8)
	if much > 1.5:
		_sound("clap", at, -14.0)


func _move(s: Dictionary, delta: float) -> void:
	if s.wait > 0.0:
		s.wait -= delta
		if s.wait <= 0.0:
			s.joy = s.next
			s.head.mesh = _melted[s.name][2][1 if s.joy > 0.0 else 2]
	elif s.joy != 0.0:
		s.joy = move_toward(s.joy, 0.0, delta * 0.45)
		if s.joy == 0.0:
			s.head.mesh = _melted[s.name][2][0]
	s.beat += delta
	# The head follows the fight, and the body a little.
	var to := Vector3(0, RobotRing.HIGH, 0)
	if arena.fight and arena.fight.them.all(func(x): return is_instance_valid(x)):
		to = to_local((arena.fight.them[0].global_position + arena.fight.them[1].global_position) / 2.0)
	var way: Vector3 = to - s.node.position
	var yaw := atan2(way.x, way.z)
	var soon := 1.0 - exp(-delta * 5.0)
	s.node.rotation.y = lerp_angle(s.node.rotation.y, lerp_angle(s.home, yaw, 0.5), soon)
	var down := atan2(1.6 - way.y, Vector2(way.x, way.z).length()) * 0.7
	s.head.rotation = Vector3(lerpf(s.head.rotation.x, down + maxf(-s.joy, 0.0) * 0.35, soon), lerp_angle(s.head.rotation.y, wrapf(yaw - s.node.rotation.y, -PI, PI), soon), 0.0)
	# Glad ones throw their arms up and hop, sad ones let everything hang.
	var glad := clampf(s.joy * 1.6, 0.0, 1.0)
	s.node.position.y = absf(sin(s.beat * 9.0)) * 0.05 * glad
	s.node.rotation.x = maxf(-s.joy, 0.0) * 0.1
	for k in 2:
		var up: float = glad * (2.55 + sin(s.beat * 11.0 + k * 0.7) * 0.22) + sin(s.beat * 1.3 + k) * 0.015
		s.arms[k].rotation.z = lerpf(s.arms[k].rotation.z, up * (1.0 if k == 0 else -1.0), 1.0 - exp(-delta * 10.0))


# ---- what they sound like

const RATE := 22050


func _sound(what: String, at: Vector3, db: float) -> void:
	if _sounds.has(what):
		Sounds.play(what, at, db, randf_range(0.94, 1.07), FAR)


## Worked out once, on another thread, because voices take some arithmetic. Somebody has to ask for the result, see
## _process: Godot aborts when the game closes and a task was never fetched.
func _work_out_sounds() -> void:
	if _sounds or _task >= 0:
		return
	_task = WorkerThreadPool.add_task(func():
		_made = {"cheer": _voices(1.5, true), "groan": _voices(1.3, false), "clap": _claps(3.0)})


func _fetch() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	for k in _made:
		var w := AudioStreamWAV.new()
		w.format = AudioStreamWAV.FORMAT_16_BITS
		w.mix_rate = RATE
		w.data = _made[k]
		_sounds[k] = w
		Sounds.add(k, w)
	_made = {}


func _exit_tree() -> void:
	if _task >= 0:
		_fetch()


## Some people at once. A voice is a tone with many overtones, and the mouth makes those near two pitches louder: for "eh" at
## 600 and 1700 hertz, for "oh" at 420 and 800. Cheering goes up and comes down again, groaning only comes down.
static func _voices(seconds: float, glad: bool) -> PackedByteArray:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5 if glad else 9
	var count := int(seconds * RATE)
	var sum := PackedFloat32Array()
	sum.resize(count)
	for v in 6:
		var hz: float = [130.0, 155.0, 185.0, 240.0, 270.0, 320.0][v] * (1.45 if glad else 0.95)
		var mouth: Array = [600.0, 1700.0] if glad else [420.0, 800.0]
		var wave := PackedFloat32Array()  # one turn of it
		wave.resize(256)
		for h in range(1, 14):
			var loud := 0.12 / h
			for m in mouth:
				loud += exp(-pow((h * hz - m) / 190.0, 2.0)) * (0.8 if m == mouth[0] else 0.4)
			var turn := rng.randf() * TAU
			for i in 256:
				wave[i] += sin(i * TAU * h / 256.0 + turn) * loud
		var late := rng.randf_range(0.0, 0.14)
		var long := seconds - late - rng.randf_range(0.05, 0.3)
		var shakes := rng.randf_range(4.5, 6.5)
		var place := 0.0
		var breath := 0.0
		for i in range(int(late * RATE), count):
			var t := float(i) / RATE - late
			if t > long:
				break
			var part := t / long
			var pitch := (0.82 + 0.3 * sin(minf(part * 1.5, 1.0) * PI * 0.75)) if glad else 1.12 - 0.34 * part
			place += hz * pitch * (1.0 + sin(t * TAU * shakes) * 0.012) * 256.0 / RATE
			breath = lerpf(rng.randf_range(-1.0, 1.0), breath, 0.6)
			sum[i] += (wave[int(place) & 255] + breath * 0.35) * minf(t * 14.0, 1.0) * minf((1.0 - part) * 3.0, 1.0)
	return _samples(sum)


## Hands that clap, each pair at its own pace.
static func _claps(seconds: float) -> PackedByteArray:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var count := int(seconds * RATE)
	var sum := PackedFloat32Array()
	sum.resize(count)
	for v in 7:
		var t := rng.randf_range(0.0, 0.3)
		var each := rng.randf_range(0.17, 0.26)
		var tone := rng.randf_range(900.0, 1700.0)
		var ends := seconds - rng.randf_range(0.2, 1.1)
		while t < ends:
			var from := int(t * RATE)
			for i in mini(500, count - from):
				var u := float(i) / RATE
				sum[from + i] += (rng.randf_range(-1.0, 1.0) * 0.7 + sin(u * TAU * tone) * 0.5) * exp(-u * 260.0) * minf((ends - t) * 2.0, 1.0)
			t += each * rng.randf_range(0.92, 1.08)
	return _samples(sum)


static func _samples(sum: PackedFloat32Array) -> PackedByteArray:
	var most := 0.01
	for x in sum:
		most = maxf(most, absf(x))
	var data := PackedByteArray()
	data.resize(sum.size() * 2)
	for i in sum.size():
		data.encode_s16(i * 2, int(sum[i] / most * 30000.0))
	return data
