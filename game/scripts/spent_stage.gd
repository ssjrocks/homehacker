class_name SpentStage
extends Carryable
## A lower stage that has let go. It falls by itself, and lies in the grass until somebody packs it up.

var stage: Dictionary
var sim: RocketSim
var _carry := 0.0


func _init(what := Rocketry.new_stage()) -> void:
	super()
	stage = what.duplicate()
	stage.fill = 0.0
	stage.motor = ""
	title = "spent stage"
	mass = 0.08
	hold_offset = Vector3(0.24, -0.36, -0.5)
	hold_turn = Vector3(-14, 0, 8)
	stand = 0.015
	var b: Dictionary = Rocketry.BODIES[stage.body]
	add_shape(Vector3(b.wide * 0.9, b.length, b.wide * 0.9), Vector3(0, b.length / 2, 0))


func _ready() -> void:
	RocketLook.stage(self, stage)
	RocketLook.coupler(self, Rocketry.BODIES[stage.body].length, Rocketry.BODIES[stage.body].wide * 0.35)


func fly(s: RocketSim) -> void:
	sim = s
	collision_layer = 0
	_show()


func use_hint() -> String:
	return "pack it up"


func use(main: Node) -> void:
	main.pack_up(self)


func can_carry() -> bool:
	return sim == null


func _show() -> void:
	global_transform = Transform3D(Basis(sim.rotation()), sim.nozzle())


func _physics_process(delta: float) -> void:
	if sim == null:
		return
	_carry += delta * 1000.0
	var ms := int(_carry)
	_carry -= ms
	var before := global_transform
	sim.advance(ms, 0.0, Game.temperature, Game.clock)
	_show()
	var length: float = Rocketry.BODIES[stage.body].length
	var hit := RocketNode.struck(self, before, length)
	var low := minf(global_position.y, (global_position + global_basis.y * length).y) - 0.02
	if low < 0.0 or hit:
		var s := sim
		sim = null
		RocketNode.tumble(self, low, s.velocity(), s.spin(), hit, maxf(s.mass(), 0.04))
