class_name WallFan
extends Node3D
## A fan in a wall that blows the heat out, with flaps outside and a socket that waits for a switch box. The garage has
## one, and the shed. It stands at the wall's inner face and looks into the room, along +z.

const WATTS := 90.0
const LEAVES := 0.42  ## of the heat stays in a room while it runs

var on := false
var keeper: ProtoBoard  ## the board whose switch box runs it
var _spin := 0.0
var _tick := 0.0
var _inside: Callable
var _socket: Vector3
var _blades := Node3D.new()
var _hum := AudioStreamPlayer3D.new()
var _cords := Node3D.new()
var _corded := []


## `socket` is where it is plugged in, seen from the fan. `inside` says which boards are in its room, and `wide` is its frame.
func _init(socket: Vector3, wall: float, inside: Callable, wide := 0.5) -> void:
	_socket = socket
	_inside = inside
	var big := wide / 0.5
	var frame := MeshKit.mat(Color(0.82, 0.82, 0.79), 0.5)
	var dark := MeshKit.mat(Color(0.13, 0.14, 0.15), 0.5, 0.3)
	var steel := MeshKit.mat(Color(0.7, 0.71, 0.73), 0.35, 0.8)
	var turning := Node3D.new()  # all that is round, and the frame, are as wide as asked
	turning.scale = Vector3(big, big, 1)
	add_child(turning)
	MeshKit.box(turning, Vector3(0.5, 0.5, 0.05), frame, Vector3(0, 0, 0.025))
	MeshKit.cyl(turning, 0.22, 0.03, dark, Vector3(0, 0, 0.045), Vector3(90, 0, 0), -1, 32)
	_blades.position = Vector3(0, 0, 0.08)
	turning.add_child(_blades)
	for k in 5:
		var arm := Node3D.new()
		arm.rotation.z = TAU * k / 5
		_blades.add_child(arm)
		MeshKit.box(arm, Vector3(0.09, 0.175, 0.004), steel, Vector3(0, 0.11, 0), Vector3(0, 28, 0))
	MeshKit.cyl(_blades, 0.032, 0.04, dark, Vector3.ZERO, Vector3(90, 0, 0))
	MeshKit.box(turning, Vector3(0.48, 0.48, 0.01), dark, Vector3(0, 0, -wall + 0.018))
	for k in 6:
		MeshKit.box(turning, Vector3(0.48, 0.07, 0.01), frame, Vector3(0, 0.2 - k * 0.08, -wall), Vector3(-25, 0, 0))
	MeshKit.slab(self, Vector3(0.11, 0.11, 0.035), 0.008, frame, socket + Vector3(0, -0.055, 0.02))
	MeshKit.cyl(self, 0.024, 0.004, dark, socket + Vector3(0, 0, 0.038), Vector3(90, 0, 0))
	MeshKit.label(self, "FAN", socket + Vector3(0, -0.085, 0.02), 24.0, Color(0.92, 0.92, 0.88), Vector3.ZERO)
	MeshKit.add(self, MeshKit.tube(PackedVector3Array([socket + Vector3(0, 0.05, 0.01), Vector3(socket.x * 0.5, -wide * 0.48, 0.005)]), 0.007), frame)
	_hum.stream = Sounds.fan()
	_hum.volume_db = -20.0
	_hum.unit_size = 1.6
	_hum.max_distance = 16.0
	add_child(_hum)
	_cords.top_level = true
	add_child(_cords)


func _process(delta: float) -> void:
	_spin = lerpf(_spin, 26.0 if on else 0.0, 1.0 - exp(-delta * 1.5))
	_blades.rotate_object_local(Vector3.BACK, delta * _spin)
	if on != _hum.playing:
		_hum.playing = on


## A few times a second: does a switch box in the room want it to run?
func ask(boards: Array) -> void:
	var got := SwitchBox.in_room(boards, _inside)
	keeper = got[0]
	turn(got[1] & SwitchBox.FAN)
	var now := [keeper.global_transform, keeper.held] if keeper else []
	if now == _corded:
		return
	_corded = now
	for c in _cords.get_children():
		c.queue_free()
	if keeper and not keeper.held:
		SwitchBox.cord(_cords, keeper.global_position + Vector3(0, 0.02, 0), to_global(_socket + Vector3(0, 0, 0.04)), Color(0.1, 0.1, 0.11))


func turn(yes: bool) -> void:
	if yes != on:
		on = yes
		Sounds.play("click", global_position)


## Out of use, while the wall it is in gets carried about.
func rest() -> void:
	ask([])
