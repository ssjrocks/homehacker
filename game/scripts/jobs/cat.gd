class_name Cat
extends Node3D
## Ohm, who shares the house with Priya. He comes out through his flap, walks to his bowl, eats, and goes in again.

const PACE := 0.75  ## metres a second
const EATS := 5.0  ## seconds

var way := PackedVector3Array()  ## from inside the house to the bowl, in the space of whatever he belongs to
var speed := 0.0
var out := false
var _at := 0.0  ## metres along the way
var _dir := 0
var _eating := 0.0
var _step := 0.0
var _legs: Array[Node3D] = []
var _head := Node3D.new()
var _tail := Node3D.new()


func _ready() -> void:
	_build()
	position = way[0]
	visible = false
	Game.creatures.append(self)


func _exit_tree() -> void:
	Game.creatures.erase(self)


## Off to the bowl, if he isn't on his way already.
func come() -> void:
	if not out:
		out = true
		visible = true
		_dir = 1
		_at = 0.0


func eats() -> bool:
	return out and _eating > 0.0


func _process(delta: float) -> void:
	if not out:
		return
	speed = 0.0
	if _eating > 0.0:
		_eating -= delta
	else:
		speed = PACE
		_at += PACE * _dir * delta
		if _dir > 0 and _go():
			_dir = -1
			_eating = EATS
		elif _dir < 0 and _at <= 0.0:
			speed = 0.0
			out = false
			visible = false
	var now := Time.get_ticks_msec() / 1000.0
	_step += speed * delta * 17.0
	for i in 4:
		_legs[i].rotation.x = sin(_step + (0.0 if i in [0, 3] else PI)) * 0.5 * speed / PACE
	var down := 0.85 + 0.06 * sin(now * 9.0) if _eating > 0.0 else 0.0
	_head.rotation.x = lerpf(_head.rotation.x, down, 1.0 - exp(-delta * 6.0))
	_tail.rotation = Vector3(0.1 * sin(now * 1.3), 0.35 * sin(now * 1.9), 0)


## Puts him where he is on the way, looking ahead. True at the end of it.
func _go() -> bool:
	var left := _at
	for i in way.size() - 1:
		var piece := way[i + 1] - way[i]
		if left < piece.length() or i == way.size() - 2:
			position = way[i] + piece.limit_length(maxf(left, 0.0))
			var to := piece * _dir
			rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), 0.15)
			return left >= piece.length()
		left -= piece.length()
	return true


func _build() -> void:
	var fur := MeshKit.mat(Color(0.23, 0.22, 0.23), 0.95)
	var white := MeshKit.mat(Color(0.88, 0.86, 0.82), 0.95)
	var eye := MeshKit.mat(Color(0.55, 0.8, 0.2), 0.15, 0.0, 0.4)
	var black := MeshKit.mat(Color(0.02, 0.02, 0.02), 0.2)
	_limb(self, Vector3(0, 0.202, -0.13), Vector3(0, 0.205, 0.12), 0.066, fur)
	MeshKit.ball(self, 0.045, white, Vector3(0, 0.19, 0.153))
	for z in [0.12, -0.14]:
		for x in [-0.035, 0.035]:
			var leg := Node3D.new()
			leg.position = Vector3(x, 0.18, z)
			add_child(leg)
			_legs.append(leg)
			MeshKit.cyl(leg, 0.015, 0.16, fur, Vector3(0, -0.08, 0), Vector3.ZERO, 0.026, 12)
			MeshKit.ball(leg, 0.019, white, Vector3(0, -0.164, 0.008), 0.75)
	_head.position = Vector3(0, 0.235, 0.15)
	add_child(_head)
	MeshKit.cyl(_head, 0.036, 0.09, fur, Vector3(0, 0.02, 0.02), Vector3(50, 0, 0), 0.032, 14)
	MeshKit.cyl(_head, 0.0385, 0.012, MeshKit.mat(Color(0.75, 0.1, 0.08), 0.5), Vector3(0, 0.024, 0.024), Vector3(50, 0, 0), -1, 16)
	var h := Vector3(0, 0.062, 0.075)
	MeshKit.ball(_head, 0.052, fur, h, 0.92)
	MeshKit.ball(_head, 0.024, white, h + Vector3(0, -0.016, 0.038), 0.8)
	MeshKit.ball(_head, 0.006, MeshKit.mat(Color(0.85, 0.45, 0.45), 0.4), h + Vector3(0, -0.007, 0.06))
	for s in [-1, 1]:
		MeshKit.ball(_head, 0.0095, eye, h + Vector3(s * 0.021, 0.01, 0.043))
		MeshKit.ball(_head, 0.005, black, h + Vector3(s * 0.0225, 0.01, 0.0495))
		MeshKit.cyl(_head, 0.02, 0.045, fur, h + Vector3(s * 0.03, 0.053, -0.004), Vector3(0, 0, -s * 14), 0.001, 10)
	_tail.position = Vector3(0, 0.22, -0.18)
	add_child(_tail)
	var bends := [Vector3(0, -0.01, 0.02), Vector3(0, 0.025, -0.06), Vector3(0, 0.07, -0.1), Vector3(0, 0.13, -0.12), Vector3(0, 0.19, -0.115), Vector3(0, 0.235, -0.09)]
	for i in 5:
		_limb(_tail, bends[i], bends[i + 1], 0.0135, fur if i < 4 else white)


## A piece with round ends, from one place to another.
static func _limb(on: Node3D, a: Vector3, b: Vector3, r: float, m: Material) -> void:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = a.distance_to(b) + 2.0 * r
	MeshKit.add(on, c, m, (a + b) / 2).quaternion = Quaternion(Vector3.UP, (b - a).normalized())
