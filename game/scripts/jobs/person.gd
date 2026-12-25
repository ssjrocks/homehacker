class_name Person
extends Node3D
## Somebody who stands about, looks at the player, waves, and wears their mood on their face. Faces +z.

var looks := {}  ## see Neighbourhood.PEOPLE
var mood := 0.5: set = _feel
var _head := Node3D.new()
var _mouth: Array[MeshInstance3D] = []
var _brows: Array[MeshInstance3D] = []
var _arm := Node3D.new()  ## the right one, which waves
var _turn := 0.0
var _home := 0.0
var _wave := 0.0  ## seconds left to wave
var _near := false
var _breath := randf() * TAU


func _init(looks_: Dictionary) -> void:
	looks = looks_


func _ready() -> void:
	_home = rotation.y
	var top := MeshKit.mat(looks.top, 0.9)
	var legs := MeshKit.mat(looks.legs, 0.9)
	var skin := MeshKit.mat(looks.skin, 0.7)
	var hair := MeshKit.mat(looks.hair, 0.9)
	var dark := MeshKit.mat(Color(0.05, 0.05, 0.06), 0.3)
	for s in [-1, 1]:
		MeshKit.cyl(self, 0.07, 0.84, legs, Vector3(s * 0.09, 0.46, 0), Vector3.ZERO, 0.085, 16)
		MeshKit.box(self, Vector3(0.1, 0.07, 0.26), MeshKit.mat(Color(0.22, 0.15, 0.1), 0.6), Vector3(s * 0.09, 0.035, 0.05))
	MeshKit.cyl(self, 0.15, 0.43, top, Vector3(0, 1.085, 0), Vector3.ZERO, 0.166, 24)
	MeshKit.ball(self, 0.166, top, Vector3(0, 1.3, 0), 0.95)
	MeshKit.ball(self, 0.152, legs, Vector3(0, 0.875, 0), 0.5)
	if looks.has("apron"):
		var cloth := MeshKit.mat(looks.apron, 0.95)
		MeshKit.cyl(self, 0.178, 0.55, cloth, Vector3(0, 0.95, 0.012), Vector3.ZERO, 0.162, 24)
		MeshKit.box(self, Vector3(0.2, 0.24, 0.03), cloth, Vector3(0, 1.27, 0.145), Vector3(-6, 0, 0))
	# The left arm hangs down, the right one can wave.
	_limb(self, Vector3(-0.185, 1.375, 0), Vector3(-0.24, 1.1, 0.0), 0.062, 0.05, top)
	_limb(self, Vector3(-0.24, 1.1, 0.0), Vector3(-0.2, 0.88, 0.08), 0.05, 0.04, top)
	MeshKit.ball(self, 0.0505, top, Vector3(-0.24, 1.1, 0.0))
	MeshKit.ball(self, 0.044, skin, Vector3(-0.195, 0.855, 0.09))
	_arm.position = Vector3(0.185, 1.375, 0)
	add_child(_arm)
	_limb(_arm, Vector3.ZERO, Vector3(0.055, -0.275, 0), 0.062, 0.05, top)
	_limb(_arm, Vector3(0.055, -0.275, 0), Vector3(0.015, -0.495, 0.08), 0.05, 0.04, top)
	MeshKit.ball(_arm, 0.0505, top, Vector3(0.055, -0.275, 0))
	MeshKit.ball(_arm, 0.044, skin, Vector3(0.01, -0.52, 0.09))
	for s in [-1, 1]:
		MeshKit.ball(self, 0.066, top, Vector3(s * 0.185, 1.375, 0))
	MeshKit.cyl(self, 0.05, 0.12, skin, Vector3(0, 1.5, 0), Vector3.ZERO, -1, 12)
	_head.position = Vector3(0, 1.645, 0)
	add_child(_head)
	MeshKit.ball(_head, 0.11, skin, Vector3.ZERO, 1.2)
	MeshKit.ball(_head, 0.118, hair, Vector3(0, 0.045, -0.02), 1.05)
	for s in [-1, 1]:
		MeshKit.ball(_head, 0.024, skin, Vector3(s * 0.108, -0.005, 0.0))
		MeshKit.ball(_head, 0.013, dark, Vector3(s * 0.038, 0.012, 0.1))
		_brows.append(MeshKit.box(_head, Vector3(0.034, 0.007, 0.008), hair, Vector3(s * 0.038, 0.042, 0.104)))
	MeshKit.ball(_head, 0.017, skin, Vector3(0, -0.018, 0.115))
	match looks.get("style", ""):
		"bun":
			MeshKit.ball(_head, 0.055, hair, Vector3(0, 0.13, -0.075))
		"long":
			MeshKit.ball(_head, 0.1, hair, Vector3(0, -0.06, -0.06), 1.7)
		"beard":
			MeshKit.ball(_head, 0.082, hair, Vector3(0, -0.075, 0.032), 0.85)
	if looks.get("glasses", false):
		for s in [-1, 1]:
			var ring := TorusMesh.new()
			ring.inner_radius = 0.021
			ring.outer_radius = 0.026
			MeshKit.add(_head, ring, dark, Vector3(s * 0.038, 0.012, 0.117), Vector3(90, 0, 0))
		MeshKit.box(_head, Vector3(0.026, 0.004, 0.004), dark, Vector3(0, 0.014, 0.12))
	for i in 7:
		_mouth.append(MeshKit.box(_head, Vector3(0.0125, 0.0075, 0.006), MeshKit.mat(Color(0.45, 0.16, 0.15), 0.6), Vector3.ZERO))
	_feel(mood)


static func _limb(parent: Node3D, a: Vector3, b: Vector3, ra: float, rb: float, m: Material) -> void:
	var c := MeshKit.cyl(parent, rb, a.distance_to(b), m, (a + b) / 2, Vector3.ZERO, ra, 14)
	c.quaternion = Quaternion(Vector3.UP, (a - b).normalized())


func _feel(v: float) -> void:
	mood = v
	var smile := clampf((v - 0.42) * 2.4, -1.0, 1.0)
	for i in _mouth.size():
		var x := (i - 3) / 3.0
		_mouth[i].position = Vector3(x * 0.034, -0.062 + smile * 0.017 * (x * x - 0.4), 0.104 - x * x * 0.012)
		_mouth[i].rotation.z = smile * x * 0.75
	for i in _brows.size():
		_brows[i].rotation.z = (1.0 if i == 0 else -1.0) * minf(smile, 0.0) * 0.5


func wave() -> void:
	_wave = 2.2


func _process(delta: float) -> void:
	_breath += delta * 1.6
	scale.y = 1.0 + sin(_breath) * 0.003
	var to := Game.walker - global_position if Game.walker.is_finite() else Vector3(0, 0, 99)
	var far := Vector2(to.x, to.z).length()
	# Turns to whoever comes close, and greets them if they are welcome.
	var want := _home
	if far < 9.0:
		want = wrapf(atan2(to.x, to.z) - get_parent_node_3d().global_rotation.y, -PI, PI)
	if (far < 8.0) != _near:
		_near = far < 8.0
		if _near and mood > 0.4:
			wave()
	_turn = lerp_angle(rotation.y, want, 1.0 - exp(-delta * 4.0))
	rotation.y = _turn
	_wave = maxf(_wave - delta, 0.0)
	var up := 2.5 + sin(_breath * 7.0) * 0.25 if _wave > 0.2 else 0.0
	_arm.rotation.z = lerpf(_arm.rotation.z, up, 1.0 - exp(-delta * 9.0))
