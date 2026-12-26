class_name Miner
extends Carryable
## A machine without a screen that only mines coins. F switches it on and off.

var model := "miner_stick"
var mining := false
var _lamp: MeshInstance3D
var _fans: Array[Node] = []
var _noise: AudioStreamPlayer3D
var _speed := 0.0


func _init(which := "miner_stick") -> void:
	super()
	model = which
	var m: Dictionary = Goods.MACHINES[model]
	title = m.name
	mass = m.mass
	var size: Vector3 = {"stick": Vector3(0.09, 0.08, 0.05), "box": Vector3(0.2, 0.29, 0.34), "rig": Vector3(0.64, 0.35, 0.34)}[m.form]
	add_shape(size, Vector3(0, size.y / 2, 0))
	if m.form != "stick":
		hold_offset = Vector3(0, -0.42, -0.62 if m.form == "box" else -0.8)
		hold_turn = Vector3(10, 0, 0)


func _ready() -> void:
	Machines.build(self, model)
	_lamp = find_child("lamp", true, false)
	_fans = find_children("fan*", "Node3D", true, false)
	if _fans:
		_noise = AudioStreamPlayer3D.new()
		_noise.stream = Sounds.fan()
		_noise.volume_db = -22.0 if model == "miner_rig" else -18.0
		_noise.pitch_scale = 0.8 if model == "miner_rig" else 1.25
		_noise.unit_size = 1.6
		_noise.max_distance = 18.0
		add_child(_noise)


func use_hint() -> String:
	return "switch it off" if mining else "switch it on"


func use(main: Node) -> void:
	Sounds.play("click", global_position)
	main.mint.toggle(self)


## What a heat eye pointed at it sees.
func heat() -> float:
	return Game.air(global_position) + (38.0 if mining else 0.0)


func _process(delta: float) -> void:
	_speed = lerpf(_speed, 24.0 if mining else 0.0, 1.0 - exp(-delta * 1.2))
	for f in _fans:
		f.rotate_object_local(Vector3.BACK, delta * _speed)
	var blink := fmod(Time.get_ticks_msec() / 1000.0, 0.7) < 0.45
	_lamp.material_override.emission_energy_multiplier = 3.0 if mining and blink else 0.0
	if _noise and mining != _noise.playing:
		_noise.playing = mining
	if mining and _noise:  # the hotter it is, the harder its fans work
		var sweat: float = get_parent().mint.sweat(self) if "mint" in get_parent() else 0.0
		_noise.volume_db = (-22.0 if model == "miner_rig" else -18.0) + 7.0 * sweat
		_noise.pitch_scale = (0.8 if model == "miner_rig" else 1.25) * (1.0 + 0.2 * sweat)
