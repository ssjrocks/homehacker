class_name BaseStation
extends Carryable
## A satellite receiver on a tripod that stands still. It hears the same satellites as those that drive
## around, so it can tell them by radio how wrong they are. That gets RTK receivers down to a centimetre.
##
## Where it stands itself it has to find out first, and it is wrong by half a metre or so. Everything that
## is measured with its help is off by the same: no matter as long as it stays where it is.

const SURVEY := 12.0  ## seconds until it knows its place
const TALL := 0.62

var on := false:
	set(v):
		on = v
		_heard = 0.0
var ready_ := false  ## it knows its place and helps others
var off := Vector3.ZERO  ## metres it is wrong by: east, north, up
var _heard := 0.0  ## seconds it has listened to satellites
var _knows := Vector3.INF  ## the place that it found out about
var _lamp: MeshInstance3D


func _init() -> void:
	super()
	title = "base station"
	mass = 1.1
	hold_offset = Vector3(0.12, -0.62, -0.6)
	hold_turn = Vector3(6, 0, 0)
	add_shape(Vector3(0.34, 0.06, 0.34), Vector3(0, 0.03, 0))
	add_shape(Vector3(0.13, TALL, 0.13), Vector3(0, TALL / 2, 0))
	_build()


func _build() -> void:
	const MM := 0.001
	var black := MeshKit.mat(Color(0.07, 0.07, 0.08), 0.6)
	var yellow := MeshKit.mat(Color(0.95, 0.72, 0.06), 0.45)
	var white := MeshKit.mat(Color(0.93, 0.93, 0.9), 0.4)
	for k in 3:
		var way := Vector3(0, 0, 1).rotated(Vector3.UP, k * TAU / 3)
		MeshKit.add(self, MeshKit.tube(PackedVector3Array([way * 0.03 + Vector3(0, 0.44, 0), way * 0.17 + Vector3(0, 0.006, 0)]), 6 * MM, 8), yellow)
		MeshKit.ball(self, 9 * MM, black, way * 0.17 + Vector3(0, 0.008, 0))
	MeshKit.cyl(self, 24 * MM, 34 * MM, black, Vector3(0, 0.45, 0))
	MeshKit.cyl(self, 7 * MM, 130 * MM, DriveParts.steel_(), Vector3(0, 0.52, 0))
	MeshKit.slab(self, Vector3(74, 96, 34) * MM, 5 * MM, MeshKit.mat(Color(0.16, 0.17, 0.19), 0.45), Vector3(0, 0.325, 0.048))
	MeshKit.label(self, "RTK BASE", Vector3(0, 0.401, 0.0655), 9.0, Color(0.95, 0.95, 0.95), Vector3.ZERO)
	MeshKit.cyl(self, 64 * MM, 14 * MM, black, Vector3(0, 0.585, 0), Vector3.ZERO, -1, 40)
	MeshKit.cyl(self, 62 * MM, 26 * MM, white, Vector3(0, 0.605, 0), Vector3.ZERO, 44 * MM, 40)
	MeshKit.cyl(self, 3 * MM, 120 * MM, black, Vector3(0.028, 0.47, 0.05))
	var glow := StandardMaterial3D.new()
	glow.emission_enabled = true
	_lamp = MeshKit.ball(self, 5 * MM, glow, Vector3(0, 0.368, 0.066))
	_shine()


func use_hint() -> String:
	return "switch it off" if on else "switch it on"


func use(main: Node) -> void:
	on = not on
	if not on:
		ready_ = false
	Sounds.play("click", global_position)
	if on:
		main.toast("It needs a view of the sky. Take it outside." if not Game.open_sky(global_position) else "It has to stand on its legs." if not _stands() else "It looks for its place in the world for a few seconds. Leave it where it is from now on.", 6.0)


func _stands() -> bool:
	return global_basis.y.y > 0.97


func _physics_process(delta: float) -> void:
	# Moved, it has to find out its new place. Switched off and on in the same one it remembers.
	if held or not on or not _stands() or ready_ and _knows.distance_to(global_position) > 0.01 or not Game.open_sky(global_position):
		ready_ = false
		_heard = 0.0
		return
	if ready_:
		return
	_heard += delta
	if _knows.is_finite() and _knows.distance_to(global_position) < 0.01:
		ready_ = _heard > 2.0
	elif _heard > SURVEY:
		_knows = global_position
		off = Vector3(randfn(0.0, 0.35), randfn(0.0, 0.35), randfn(0.0, 0.5)).limit_length(0.9)
		ready_ = true
	if ready_:
		Sounds.play("click", global_position, -6.0, 1.6)


func _process(_d: float) -> void:
	_shine()


## Red without sky, yellow blinks while it finds out where it is, green when others can use it.
func _shine() -> void:
	var m: StandardMaterial3D = _lamp.material_override
	var blink := fmod(Time.get_ticks_msec() / 1000.0, 0.5) < 0.25
	var c := Color(0.1, 1.0, 0.25) if ready_ else Color(1.0, 0.75, 0.05) if _heard > 0.0 and blink else Color(1.0, 0.1, 0.05) if on and _heard == 0.0 else Color.BLACK
	m.albedo_color = Color(0.25, 0.25, 0.24).lerp(c, 0.5)
	m.emission = c
	m.emission_energy_multiplier = 3.0


## The five numbers that the simulation wants, see BoardSim.rtk_tell.
func told() -> Array:
	return [global_position.x, -global_position.z, off.x, off.y, off.z]


func to_save() -> Dictionary:
	return {"on": on, "knows": [_knows.x, _knows.y, _knows.z] if _knows.is_finite() else [], "off": [off.x, off.y, off.z]}


func from_save(d: Dictionary) -> void:
	on = d.on
	if d.knows:
		_knows = Vector3(d.knows[0], d.knows[1], d.knows[2])
	off = Vector3(d.off[0], d.off[1], d.off[2])
