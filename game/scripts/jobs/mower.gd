class_name Mower
extends Carryable
## A push mower without a motor. It isn't carried but pushed: it stays on the ground in front of whoever holds it,
## and its blades turn with its wheels. They cut going forwards at a walk. Whoever runs only bends the grass.

const WIDE := 0.44
const AHEAD := 0.98  ## metres from the player to the blades
const WHEEL := 0.125
const FASTEST := 3.4  ## metres a second that the blades can keep up with

signal pushed(from: Vector3, to: Vector3, down_to: float)

var color := Color(0.75, 0.12, 0.08)
var home := Transform3D.IDENTITY  ## where it stands when nobody needs it
var hurried := 0.0  ## seconds it was pushed too fast lately
var _reel := Node3D.new()
var _wheels: Array[Node3D] = []
var _last := Vector3.INF
var _speed := 0.0
var _noise: AudioStreamPlayer3D
var _bits: CPUParticles3D
var _cutting := 0.0  ## 1 while grass flies

static var _clatter: AudioStreamWAV


func _init(color_ := Color(0.75, 0.12, 0.08)) -> void:
	super()
	color = color_
	title = "push mower"
	mass = 9.0
	process_priority = 10  # after the player has moved what is in the hands
	add_shape(Vector3(0.62, 0.26, 0.34), Vector3(0, 0.13, 0))
	add_shape(Vector3(0.5, 0.9, 0.12), Vector3(0, 0.6, -0.45))


## Built looking along +z, which is where it is pushed.
func _ready() -> void:
	var paint := MeshKit.mat(color, 0.4, 0.2)
	var steel := MeshKit.mat(Color(0.72, 0.73, 0.75), 0.3, 0.9)
	var rubber := MeshKit.mat(Color(0.05, 0.05, 0.055), 0.85)
	var wood := MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.5, "light_tone": Color(0.62, 0.44, 0.26), "dark_tone": Color(0.42, 0.28, 0.15)})
	for s in [-1, 1]:
		var w := Node3D.new()
		w.position = Vector3(s * 0.275, WHEEL, 0)
		add_child(w)
		_wheels.append(w)
		MeshKit.cyl(w, WHEEL, 0.045, rubber, Vector3.ZERO, Vector3(0, 0, 90), -1, 28)
		MeshKit.cyl(w, WHEEL * 0.78, 0.048, paint, Vector3.ZERO, Vector3(0, 0, 90), -1, 28)
		for k in 3:
			MeshKit.box(w, Vector3(0.05, WHEEL * 1.3, 0.016), steel, Vector3.ZERO, Vector3(k * 60, 0, 0))
		MeshKit.box(self, Vector3(0.012, 0.13, 0.17), paint, Vector3(s * 0.238, 0.14, -0.02))
	MeshKit.cyl(self, 0.011, 0.5, steel, Vector3(0, 0.2, 0.05), Vector3(0, 0, 90))
	MeshKit.cyl(self, 0.028, 0.46, MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.5}), Vector3(0, 0.03, -0.12), Vector3(0, 0, 90))
	MeshKit.box(self, Vector3(0.46, 0.006, 0.05), steel, Vector3(0, 0.028, -0.02))
	# Five blades, each wound a little around the axle.
	_reel.position = Vector3(0, 0.1, 0.015)
	add_child(_reel)
	MeshKit.cyl(_reel, 0.009, 0.46, steel, Vector3.ZERO, Vector3(0, 0, 90))
	for b in 5:
		var line := PackedVector3Array()
		for i in 9:
			var a := TAU * b / 5 + i * 0.13
			line.append(Vector3(-0.22 + i * 0.055, cos(a) * 0.066, sin(a) * 0.066))
		MeshKit.add(_reel, MeshKit.tube(line, 0.006, 5), steel)
	# The handle leads back and up to the hands.
	var fork := Vector3(0, 0.42, -0.36)
	for s in [-1, 1]:
		MeshKit.add(self, MeshKit.tube(PackedVector3Array([Vector3(s * 0.232, 0.13, -0.04), fork]), 0.009), steel)
	MeshKit.add(self, MeshKit.tube(PackedVector3Array([fork, Vector3(0, 0.98, -0.7)]), 0.014), wood)
	MeshKit.cyl(self, 0.014, 0.42, wood, Vector3(0, 0.98, -0.7), Vector3(0, 0, 90))
	for s in [-1, 1]:
		MeshKit.cyl(self, 0.017, 0.11, rubber, Vector3(s * 0.17, 0.98, -0.7), Vector3(0, 0, 90))
	_bits = flying(WIDE / 2)
	_bits.position = Vector3(0, 0.1, -0.08)
	add_child(_bits)


## Cut grass that flies backwards, from a place `half` metres to either side.
static func flying(half: float) -> CPUParticles3D:
	var bits := CPUParticles3D.new()
	bits.amount = 46
	bits.lifetime = 0.55
	bits.emitting = false
	bits.local_coords = false
	bits.direction = Vector3(0, 0.9, -1)
	bits.spread = 34.0
	bits.initial_velocity_min = 0.9
	bits.initial_velocity_max = 2.0
	bits.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	bits.emission_box_extents = Vector3(half, 0.02, 0.03)
	var blade := QuadMesh.new()
	blade.size = Vector2(0.006, 0.034)
	bits.mesh = blade
	var green := StandardMaterial3D.new()
	green.albedo_color = Color(0.22, 0.36, 0.08)
	green.cull_mode = BaseMaterial3D.CULL_DISABLED
	green.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	bits.material_override = green
	bits.angle_max = 360.0
	return bits


func use_hint() -> String:
	return ""


func pick_up() -> void:
	super()
	_last = Vector3.INF
	if _noise == null:
		if _clatter == null:
			_clatter = Sounds._it._make(0.5, func(t, n):
				var u := fmod(t, 0.05)
				return (n * 0.5 + sin(u * 5200.0) * 0.35) * exp(-u * 130.0) + n * 0.05)
			_clatter.loop_mode = AudioStreamWAV.LOOP_FORWARD
			_clatter.loop_end = _clatter.data.size() / 2
		_noise = AudioStreamPlayer3D.new()
		_noise.stream = _clatter
		_noise.unit_size = 2.5
		_noise.max_distance = 30.0
		add_child(_noise)


## Where it goes for somebody who stands at `at` and looks along `yaw`: on the ground, or against what is in the way.
func ahead(at: Vector3, yaw: float) -> Transform3D:
	var dir := Vector3(-sin(yaw), 0, -cos(yaw))
	var far := AHEAD
	var eye := at + Vector3(0, 0.3, 0)
	var hit := get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(eye, eye + dir * (AHEAD + 0.2), 1, [get_rid()]))
	if hit:
		far = maxf(eye.distance_to(hit.position) - 0.2, 0.35)
	return Transform3D(Basis(Vector3.UP, yaw + PI), Vector3(at.x, 0.0, at.z) + dir * far)


## The player carries things in front of the eyes. This one is put back on the ground right after.
func _physics_process(delta: float) -> void:
	hurried = maxf(hurried - delta, 0.0)
	if not held:
		_speed = 0.0
	else:
		# The body itself, not Game.walker: that only moves with every picture, so at few of them a second it leaps.
		_push(ahead(pusher.global_position, pusher.rotation.y), delta)
	if _noise:
		var loud := clampf(_speed / 2.0, 0.0, 1.2)
		if loud > 0.06 and not _noise.playing:
			_noise.play(randf() * 0.4)
		elif loud <= 0.06 and _noise.playing:
			_noise.stop()
		_noise.volume_db = -30.0 + loud * 10.0 + _cutting * 5.0
		_noise.pitch_scale = clampf(0.4 + _speed * 0.3, 0.3, 1.9)


var pusher: Node3D  ## the player, whose way of looking it follows
var _pose := Transform3D.IDENTITY


func _push(to: Transform3D, delta: float) -> void:
	if _last == Vector3.INF:
		_pose = to
		_last = to.origin
	# It has some weight, so it comes round a moment later than the eyes.
	_pose = Transform3D(_pose.basis.orthonormalized().slerp(to.basis, 1.0 - exp(-delta * 14.0)), to.origin)
	var step := _pose.origin - _last
	var go := step.dot(_pose.basis.z)
	var slip := absf(step.dot(_pose.basis.x))
	var now := maxf(go, 0.0) / delta
	_speed = lerpf(_speed, now, 1.0 - exp(-delta * 10.0))
	for w in _wheels:
		w.rotate_x(go / WHEEL)
	if go > 0.0:  # a ratchet: pulled back, the blades stand still
		_reel.rotate_x(-go / WHEEL * 4.0)
	_cutting = lerpf(_cutting, 0.0, 1.0 - exp(-delta * 6.0))
	if go > 0.0005 and slip < go * 1.2 and step.length() < 0.6:
		if _speed > FASTEST:
			hurried = 1.5
		pushed.emit(_last, _pose.origin, 0.1 if _speed > FASTEST else 0.0)
	_bits.emitting = _cutting > 0.25
	_last = _pose.origin


## Grass is flying.
func bite() -> void:
	_cutting = 1.0


## After the player has moved what is in the hands: on the ground is where it belongs.
func _process(_d: float) -> void:
	if held and _last != Vector3.INF:
		global_transform = _pose


func put_down(at: Vector3, yaw: float) -> void:
	var where := _pose if held and _last != Vector3.INF else Transform3D(Basis(Vector3.UP, yaw), at)
	super(where.origin, where.basis.get_euler().y)
	_bits.emitting = false


## There is no throwing a mower.
func let_go(_velocity: Vector3) -> void:
	put_down(Vector3(global_position.x, 0, global_position.z), global_rotation.y)


func go_home() -> void:
	held = false
	global_transform = home
	collision_layer = 3
