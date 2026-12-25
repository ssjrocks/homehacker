class_name Greenhouse
extends Node3D
## A house of glass with an air of its own: an oven when the sun is out, chilly when a cloud comes, and earth that
## dries. A fan, a heater and a pump work against that. A switch box on any board that stands in here turns them on;
## as long as there is none, somebody looks after it by hand. Its door is towards +z.

const SIZE := Vector3(4.4, 2.3, 3.2)
const WARM := Vector2(22, 31)  ## degrees that chillies like
const WET := Vector2(35, 85)  ## and percent of water in the earth
const TURN := 110.0  ## seconds from one cloud to the next
const LOOK := 5.0  ## seconds for each entry of `record`
const LONG := 24  ## entries that are kept: two minutes

var main: Node3D
var warm := 24.0
var damp := 60.0
var soil := 0.55  ## how wet the earth is, from 0 to 1
var health := 0.7  ## of the plants, from 0 to 1
var on := {"fan": false, "heater": false, "pump": false}
var keeper: ProtoBoard  ## the board in here whose switch box has power
var record: Array = []  ## for the last while, how much of each LOOK was good for the plants
var _t := TURN * 0.25
var _good := 0.0
var _part := 0.0
var _tick := 0.0
var _blades: Node3D
var _glow: StandardMaterial3D
var _drops: CPUParticles3D
var _sign: Label3D
var _leaf: StandardMaterial3D
var _plants: Array[Node3D] = []
var _hum: AudioStreamPlayer3D
var _cords := Node3D.new()
var _corded := []  ## where the board stood when its cords were drawn


func _ready() -> void:
	_build()
	Game.climates.append(self)


func _exit_tree() -> void:
	Game.climates.erase(self)


# ---- what the sensors of a board in here feel, see Game.climates

func has_point(p: Vector3) -> bool:
	var at := to_local(p)
	return absf(at.x) < SIZE.x / 2 and absf(at.z) < SIZE.z / 2 and at.y > -0.1 and at.y < SIZE.y + 0.5


## How much the sun gets through the clouds, from 0 to 1. It changes without hurry and stays for a while.
func sun() -> float:
	return smoothstep(-0.45, 0.45, sin(_t / TURN * TAU))


func fine() -> bool:
	return warm > WARM.x and warm < WARM.y and soil * 100.0 > WET.x and soil * 100.0 < WET.y


## How much of the time was good for the plants, for as long as `record` goes back.
func share() -> float:
	return record.reduce(func(a, b): return a + b, 0.0) / maxi(record.size(), 1)


func step(delta: float) -> void:
	_t += delta
	var fan := float(on.fan)
	var hot := (24.0 * sun() + 11.0 * float(on.heater)) / (1.0 + 3.2 * fan)
	warm = lerpf(warm, Game.temperature + hot, 1.0 - exp(-delta * (1.0 + 1.5 * fan) / 22.0))
	soil = clampf(soil + delta * (0.05 * float(on.pump) - 0.0022 - 0.0016 * sun()), 0.0, 1.0)
	damp = lerpf(damp, clampf(40.0 + 45.0 * soil - 18.0 * fan, 20.0, 98.0), 1.0 - exp(-delta / 15.0))
	if keeper == null:  # somebody opens a window and carries a can
		warm = clampf(warm, 21.0, 32.0)
		if soil < 0.3:
			soil = 0.7
	health = move_toward(health, float(fine()), delta / (70.0 if fine() else 170.0))
	_good += delta * float(fine())
	_part += delta
	if _part >= LOOK:
		record.append(_good / _part)
		if record.size() > LONG:
			record.pop_front()
		_good = 0.0
		_part = 0.0


func _physics_process(delta: float) -> void:
	_tick -= delta
	if _tick < 0.0:
		_tick = 0.25
		_ask_boards()
	step(delta)


## Does what the switch boxes of the boards in here say. Their sensors ask by themselves, see Game.climates.
func _ask_boards() -> void:
	var was := keeper
	keeper = null
	var now := {"fan": false, "heater": false, "pump": false}
	for b: ProtoBoard in main.boards:
		if not has_point(b.global_position):
			continue
		for d in b.parts:
			if d.kind == "switchbox" and b.looks.get(d.id, {}).get("powered", false):
				keeper = b
				var bits := int(b.looks[d.id].level)
				now.fan = now.fan or bits & 1 != 0
				now.heater = now.heater or bits & 2 != 0
				now.pump = now.pump or bits & 4 != 0
	if keeper != was:
		record.clear()
		_good = 0.0
		_part = 0.0
	on = now
	_cord()


# ---- looks

func _build() -> void:
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.72, 0.86, 0.84, 0.16)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.roughness = 0.05
	glass.metallic_specular = 0.7
	glass.cull_mode = BaseMaterial3D.CULL_DISABLED
	var frame := MeshKit.mat(Color(0.86, 0.88, 0.85), 0.45, 0.2)
	var h := SIZE / 2
	MeshKit.box(self, Vector3(SIZE.x + 0.1, 0.06, SIZE.z + 0.1), MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": Color(0.5, 0.48, 0.44), "joints": 0.5}), Vector3(0, -0.01, 0))
	# The walls: a low sill, posts, and glass between them. A gap in the front is the door.
	const DOOR := 0.55
	for s in [-1, 1]:
		MeshKit.box(self, Vector3(0.03, SIZE.y, SIZE.z), glass, Vector3(s * h.x, h.y, 0)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		MeshKit.solid(self, Vector3(0.08, SIZE.y, SIZE.z), Vector3(s * h.x, h.y, 0))
		var wide := h.x - DOOR
		MeshKit.box(self, Vector3(wide, SIZE.y, 0.03), glass, Vector3(s * (DOOR + wide / 2), h.y, h.z)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		MeshKit.solid(self, Vector3(wide, SIZE.y, 0.08), Vector3(s * (DOOR + wide / 2), h.y, h.z))
		for z in 5:
			MeshKit.box(self, Vector3(0.05, SIZE.y, 0.04), frame, Vector3(s * h.x, h.y, -h.z + z * SIZE.z / 4))
		for y in [0.35, SIZE.y]:
			MeshKit.box(self, Vector3(0.06, 0.05, SIZE.z), frame, Vector3(s * h.x, y, 0))
			MeshKit.box(self, Vector3(wide, 0.05, 0.05), frame, Vector3(s * (DOOR + wide / 2), y, h.z))
		MeshKit.box(self, Vector3(0.05, SIZE.y, 0.05), frame, Vector3(s * DOOR, h.y, h.z))
		# The roof, in two halves.
		var slope := Vector2(h.x, 0.75)
		var roof := MeshKit.box(self, Vector3(slope.length() + 0.1, 0.02, SIZE.z + 0.1), glass, Vector3(s * h.x / 2, SIZE.y + 0.375, 0), Vector3(0, 0, -s * rad_to_deg(slope.angle())))
		roof.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for z in 5:
			MeshKit.box(self, Vector3(slope.length() + 0.1, 0.04, 0.035), frame, Vector3(s * h.x / 2, SIZE.y + 0.375, -h.z + z * SIZE.z / 4), Vector3(0, 0, -s * rad_to_deg(slope.angle())))
	MeshKit.box(self, Vector3(SIZE.x, SIZE.y, 0.03), glass, Vector3(0, h.y, -h.z)).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	MeshKit.solid(self, Vector3(SIZE.x, SIZE.y, 0.08), Vector3(0, h.y, -h.z))
	MeshKit.box(self, Vector3(0.05, 0.05, SIZE.z + 0.1), frame, Vector3(0, SIZE.y + 0.75, 0))
	MeshKit.box(self, Vector3(SIZE.x, 0.05, 0.05), frame, Vector3(0, SIZE.y, -h.z))
	MeshKit.box(self, Vector3(DOOR * 2, 0.05, 0.05), frame, Vector3(0, SIZE.y, h.z))
	for x in 5:
		MeshKit.box(self, Vector3(0.04, SIZE.y, 0.05), frame, Vector3(-h.x + x * SIZE.x / 4, h.y, -h.z))
	# Benches along the sides for the pots, and one at the back for electronics.
	var wood := MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.14, "light_tone": Color(0.55, 0.42, 0.28), "dark_tone": Color(0.36, 0.26, 0.17), "gloss": 0.8})
	for s in [-1, 1]:
		_bench(Vector3(0.62, 0.72, SIZE.z - 0.35), Vector3(s * (h.x - 0.38), 0, 0), wood)
	_bench(Vector3(1.7, 0.86, 0.6), Vector3(0, 0, -h.z + 0.36), wood)
	_leaf = StandardMaterial3D.new()
	_leaf.roughness = 0.75
	_leaf.cull_mode = BaseMaterial3D.CULL_DISABLED
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for s in [-1, 1]:
		for k in 5:
			_plant(Vector3(s * (h.x - 0.38), 0.72, -1.15 + k * 0.56), rng)
	_machines(frame)
	add_child(_cords)
	_show()


func _bench(size: Vector3, at: Vector3, wood: Material) -> void:
	MeshKit.box(self, Vector3(size.x, 0.04, size.z), wood, at + Vector3(0, size.y - 0.02, 0))
	for x in [-1, 1]:
		for z in [-1, 1]:
			MeshKit.box(self, Vector3(0.05, size.y - 0.04, 0.05), wood, at + Vector3(x * (size.x / 2 - 0.05), size.y / 2 - 0.02, z * (size.z / 2 - 0.05)))
	MeshKit.solid(self, size, at + Vector3(0, size.y / 2, 0))


## A chilli in its pot: a stem, leaves around it, and red fruit.
func _plant(at: Vector3, rng: RandomNumberGenerator) -> void:
	var clay := MeshKit.mat(Color(0.6, 0.3, 0.18), 0.9)
	MeshKit.cyl(self, 0.085, 0.17, clay, at + Vector3(0, 0.085, 0), Vector3.ZERO, 0.115, 20)
	MeshKit.cyl(self, 0.104, 0.01, MeshKit.mat(Color(0.12, 0.075, 0.05), 1.0), at + Vector3(0, 0.162, 0), Vector3.ZERO, -1, 16)
	var p := Node3D.new()
	p.position = at + Vector3(0, 0.165, 0)
	p.rotation.y = rng.randf() * TAU
	add_child(p)
	_plants.append(p)
	var tall := rng.randf_range(0.36, 0.5)
	MeshKit.cyl(p, 0.007, tall, MeshKit.mat(Color(0.2, 0.32, 0.1), 0.9), Vector3(0, tall / 2, 0), Vector3.ZERO, 0.004, 8)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 26:
		var up := 0.25 + 0.75 * k / 25.0
		var a := k * 2.4
		var out := Vector3(cos(a), 0.15, sin(a)) * (0.17 - 0.08 * up)
		var side := Vector3(-sin(a), 0, cos(a)) * 0.032
		var foot := Vector3(0, tall * up, 0)
		var tip := foot + out + Vector3(0, -0.035, 0)
		var mid := foot + out * 0.55 + Vector3(0, 0.012, 0)
		for v in [foot, tip, mid + side, foot, mid - side, tip]:
			st.set_normal((Vector3.UP + out * 2.0).normalized())
			st.add_vertex(v)
	MeshKit.add(p, st.commit(), _leaf)
	var red := MeshKit.mat(Color(0.75, 0.05, 0.03), 0.25)
	for k in 5:
		var a := k * 2.4 + 0.7
		MeshKit.cyl(p, 0.0035, 0.06, red, Vector3(cos(a) * 0.075, tall * (0.45 + 0.1 * k) - 0.05, sin(a) * 0.075), Vector3(rng.randf_range(-12, 12), 0, 8), 0.009, 8)


## The fan in the back wall, the heater under the bench, the pump's hose over the pots, and the panel with the numbers.
func _machines(frame: Material) -> void:
	var h := SIZE / 2
	var dark := MeshKit.mat(Color(0.13, 0.14, 0.15), 0.5, 0.3)
	var steel := MeshKit.mat(Color(0.7, 0.71, 0.73), 0.35, 0.8)
	var fan := Vector3(-0.55, 1.86, -h.z + 0.05)
	MeshKit.box(self, Vector3(0.56, 0.56, 0.05), frame, fan)
	MeshKit.cyl(self, 0.25, 0.03, dark, fan + Vector3(0, 0, 0.02), Vector3(90, 0, 0), -1, 32)
	_blades = Node3D.new()
	_blades.position = fan + Vector3(0, 0, 0.055)
	add_child(_blades)
	for k in 5:
		var arm := Node3D.new()
		arm.rotation.z = TAU * k / 5
		_blades.add_child(arm)
		MeshKit.box(arm, Vector3(0.1, 0.2, 0.004), steel, Vector3(0, 0.125, 0), Vector3(0, 28, 0))
	MeshKit.cyl(_blades, 0.035, 0.04, dark, Vector3.ZERO, Vector3(90, 0, 0))
	var heater := Vector3(0.45, 0.3, -h.z + 0.38)
	MeshKit.box(self, Vector3(0.5, 0.36, 0.2), dark, heater)
	_glow = MeshKit.mat(Color(0.12, 0.06, 0.05), 0.5).duplicate()
	_glow.emission_enabled = true
	_glow.emission = Color(1.0, 0.25, 0.05)
	_glow.emission_energy_multiplier = 0.0
	for k in 4:
		MeshKit.cyl(self, 0.012, 0.42, _glow, heater + Vector3(0, 0.11 - k * 0.075, 0.105), Vector3(0, 0, 90))
	# The pump sits in a barrel at the back, and its hose runs along both benches.
	var barrel := Vector3(-h.x + 0.42, 0.0, -h.z + 0.36)
	MeshKit.cyl(self, 0.03, 0.12, dark, barrel + Vector3(0.45, 0.5, 0))
	MeshKit.cyl(self, 0.2, 0.62, MeshKit.mat(Color(0.1, 0.25, 0.42), 0.5), barrel + Vector3(0.45, 0.31, 0.0), Vector3.ZERO, -1, 28)
	var hose := MeshKit.mat(Color(0.05, 0.05, 0.05), 0.6)
	for s in [-1, 1]:
		var x: float = s * (h.x - 0.38)
		MeshKit.add(self, MeshKit.tube(PackedVector3Array([barrel + Vector3(0.45, 0.6, 0), Vector3(x, 1.0, -h.z + 0.12), Vector3(x + 0.13, 0.92, -1.2), Vector3(x + 0.13, 0.92, 1.25)]), 0.008), hose)
	_drops = CPUParticles3D.new()
	_drops.emission_shape = CPUParticles3D.EMISSION_SHAPE_POINTS
	var from := PackedVector3Array()
	for s in [-1, 1]:
		for k in 5:
			from.append(Vector3(s * (h.x - 0.38) + 0.11, 0.91, -1.15 + k * 0.56))
	_drops.emission_points = from
	_drops.amount = 90
	_drops.lifetime = 0.16
	_drops.direction = Vector3(-0.3, -1, 0)
	_drops.spread = 8.0
	_drops.initial_velocity_min = 0.3
	_drops.initial_velocity_max = 0.6
	var drop := SphereMesh.new()
	drop.radius = 0.004
	drop.height = 0.014
	drop.radial_segments = 6
	drop.rings = 3
	_drops.mesh = drop
	_drops.material_override = MeshKit.mat(Color(0.7, 0.85, 0.95), 0.1)
	_drops.emitting = false
	add_child(_drops)
	# The panel, readable from the bench.
	MeshKit.box(self, Vector3(0.74, 0.34, 0.03), dark, Vector3(0.45, 1.5, -h.z + 0.07))
	_sign = Label3D.new()
	_sign.pixel_size = 0.0011
	_sign.font_size = 44
	_sign.outline_size = 0
	_sign.modulate = Color(0.55, 1.0, 0.6)
	_sign.position = Vector3(0.45, 1.5, -h.z + 0.088)
	_sign.shaded = false
	add_child(_sign)
	# The sockets that the cords of a switch box go into.
	MeshKit.box(self, Vector3(0.4, 0.07, 0.04), MeshKit.mat(Color(0.92, 0.92, 0.9), 0.4), Vector3(0.45, 1.12, -h.z + 0.07))
	for k in 3:
		MeshKit.cyl(self, 0.022, 0.012, dark, Vector3(0.33 + k * 0.12, 1.12, -h.z + 0.09), Vector3(90, 0, 0))
	_hum = AudioStreamPlayer3D.new()
	_hum.stream = Sounds.fan()
	_hum.unit_size = 1.6
	_hum.max_distance = 14.0
	_hum.position = fan
	add_child(_hum)


## Cords from the board in charge to the sockets, and one more into the nearest pot.
func _cord() -> void:
	var now := [keeper.global_transform, keeper.held] if keeper else []
	if now == _corded:
		return
	_corded = now
	for c in _cords.get_children():
		c.queue_free()
	if keeper == null or keeper.held:
		return
	var from := to_local(keeper.global_position) + Vector3(0, 0.02, -0.03)
	for k in 3:
		_hang(from + Vector3(0.012 * k, 0, 0), Vector3(0.33 + k * 0.12, 1.12, -SIZE.z / 2 + 0.1), [Color(0.12, 0.3, 0.65), Color(0.7, 0.15, 0.1), Color(0.12, 0.5, 0.25)][k])
	if keeper.parts.any(func(d): return d.kind == "soil"):
		var pots := _plants.map(func(p): return p.position)
		pots.sort_custom(func(a, b): return a.distance_to(from) < b.distance_to(from))
		_hang(from + Vector3(0, 0, 0.02), pots[0] + Vector3(0.05, 0.02, 0.03), Color(0.08, 0.08, 0.09))


func _hang(a: Vector3, b: Vector3, color: Color) -> void:
	var line := PackedVector3Array()
	for i in 13:
		var t := i / 12.0
		line.append(a.lerp(b, t) - Vector3(0, sin(t * PI) * 0.09 * a.distance_to(b), 0) + Vector3(0, 0.05 * sin(t * PI), 0.02 * sin(t * PI)))
	MeshKit.add(_cords, MeshKit.tube(line, 0.0028, 6), MeshKit.mat(color, 0.6))


func _process(delta: float) -> void:
	if on.fan:
		_blades.rotate_z(-delta * 26.0)
	_glow.emission_energy_multiplier = move_toward(_glow.emission_energy_multiplier, 2.6 if on.heater else 0.0, delta * 1.5)
	_drops.emitting = on.pump
	if on.fan != _hum.playing:
		_hum.playing = on.fan
	if Engine.get_process_frames() % 20 == 0:
		_show()


func _show() -> void:
	_leaf.albedo_color = Color(0.42, 0.33, 0.08).lerp(Color(0.1, 0.3, 0.06), smoothstep(0.05, 0.7, health))
	for i in _plants.size():
		var sag := 1.0 - smoothstep(0.0, 0.65, health)
		_plants[i].scale.y = 1.0 - 0.4 * sag
		_plants[i].rotation.x = sag * 0.35 * (1.0 if i % 2 else -1.0)
	_sign.modulate = Color(0.55, 1.0, 0.6) if fine() else Color(1.0, 0.62, 0.3)
	_sign.text = "%.0f degrees\nearth %.0f %%   air %.0f %%\n%s" % [warm, soil * 100.0, damp, " ".join(["fan", "heater", "pump"].filter(func(k): return on[k])) if keeper else "watched by hand"]


func to_save() -> Dictionary:
	return {"warm": warm, "soil": soil, "health": health, "t": fposmod(_t, TURN), "record": record}


func from_save(d: Dictionary) -> void:
	warm = d.get("warm", warm)
	soil = d.get("soil", soil)
	health = d.get("health", health)
	_t = d.get("t", _t)
	record = d.get("record", [])
