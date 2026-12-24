class_name RocketNode
extends Carryable
## The bottle rocket: what it is built from, how it looks, and its flight. Origin at the nozzle,
## +Y to the nose.

signal message(text: String)
signal landed(where: Vector3)

const LEN := 0.34
const R := 0.055
const NOSE := 0.16
const CG := 0.25  ## where the flight model's position sits above the nozzle, near enough
const BURST := 9.6  ## bar

var design := {"bottle": 2.0, "water": 0.0, "pressure": 0.0, "fins": 3, "nose_cone": true, "parachute": false}
var board: ProtoBoard
var on_pad := false
var flying := false
var sim := RocketSim.new()
var last_flight := {}

var _body := Node3D.new()
var _bay := Node3D.new()
var _water: MeshInstance3D
var _chute: Node3D
var _spray: GPUParticles3D
var _carry := 0.0
var _peak := 0.0
var _shaken := false
var _wet := false
var _air_time := 0.0


func _init() -> void:
	super()
	title = "bottle rocket"
	mass = 0.2
	hold_offset = Vector3(0.24, -0.42, -0.55)
	hold_turn = Vector3(-14, 0, 8)
	stand = 0.015
	add_shape(Vector3(R * 1.8, LEN + NOSE, R * 1.8), Vector3(0, (LEN + NOSE) / 2, 0))


func _ready() -> void:
	add_child(_body)
	# The board stands in the clear nose with its columns along the rocket.
	_bay.position = Vector3(0, LEN + 0.055, 0)
	_bay.basis = Basis(Vector3.UP, Vector3.BACK, Vector3.RIGHT)
	add_child(_bay)
	_make_spray()
	restyle()


func use_hint() -> String:
	return "set it up"


func use(main: Node) -> void:
	if main.player.held is ProtoBoard:
		main.load_board(self)
	else:
		main.open_rocket(self)


func can_carry() -> bool:
	return not flying


func pick_up() -> void:
	super()
	if on_pad and design.pressure > 0.05:
		message.emit("You let the pressure out.")
		design.pressure = 0.0
	on_pad = false


func full_length() -> float:
	return LEN + (NOSE if design.nose_cone else 0.0)


## The design as the flight model wants it, with whatever is in the nose weighed.
func flight_design() -> Dictionary:
	var d := design.duplicate()
	d.payload = board.payload_mass() if board else 0.0
	return d


## Weight in kg as it stands, and stability in bottle widths once the water is out, which is
## a tenth of a second into the flight.
func check() -> Dictionary:
	var s := RocketSim.new()
	var d := flight_design()
	s.setup(d, Vector3.ZERO, Quaternion(), Vector3.ZERO, 1)
	var weight := s.mass()
	d.water = 0.0
	s.setup(d, Vector3.ZERO, Quaternion(), Vector3.ZERO, 1)
	return {"mass": weight, "stability": s.stability()}


func load_board(b: ProtoBoard) -> void:
	board = b
	if b.get_parent():
		b.get_parent().remove_child(b)
	_bay.add_child(b)
	b.transform = Transform3D(Basis(), Vector3(0, -0.006, 0))
	b.held = false
	b.collision_layer = 0
	b.freeze = true
	restyle()


func take_board(to: Node) -> ProtoBoard:
	var b := board
	board = null
	var at := b.global_transform
	_bay.remove_child(b)
	to.add_child(b)
	b.global_transform = at
	restyle()
	return b


## One stroke of the pump, in bar. False when the bottle burst.
func pump(bar: float) -> bool:
	design.pressure += bar
	if design.pressure > BURST:
		design.pressure = 0.0
		design.water = 0.0
		restyle()
		Sounds.play("bang", global_position, 4.0, 1.0, 300.0)
		_splash(0.4)
		return false
	return true


func launch() -> void:
	if flying or not on_pad:
		return
	on_pad = false
	flying = true
	_peak = 0.0
	_shaken = false
	_wet = design.water > 0.0
	_air_time = 0.0
	_carry = 0.0
	collision_layer = 0
	var up := global_basis.y
	sim.setup(flight_design(), global_position + up * CG, global_basis.get_rotation_quaternion(), Game.wind, randi())
	sim.launch()
	if board:
		board.fed_by_rocket = true
	_spray.emitting = _wet
	Sounds.play("whoosh", global_position, 2.0, 1.0, 400.0)
	last_flight = {"from": global_position, "clock": Game.clock}


func _physics_process(delta: float) -> void:
	if not flying:
		if board and board.fed_by_rocket:
			board.fed_by_rocket = false
		return
	_carry += delta * 1000.0
	var ms := int(_carry)
	_carry -= ms
	var before := global_position + global_basis.y * CG
	var felt := sim.advance(ms, 0.0, Game.temperature, Game.clock)
	for i in ms:
		_peak = maxf(_peak, Vector3(felt[i * BoardSim.ENV + 2], felt[i * BoardSim.ENV + 3], felt[i * BoardSim.ENV + 4]).length())
	if board:
		board.sim.advance(ms, felt)
	var q := sim.rotation()
	var b := Basis(q)
	var pos := sim.position()
	global_transform = Transform3D(b, pos - b.y * CG)
	_air_time += delta
	if not _shaken and _air_time > 0.12:
		_shaken = true
		if board:
			board.shake(_peak)
	if _spray.emitting and sim.phase() != "water":
		_spray.emitting = false
		design.water = 0.0
		design.pressure = 0.0
		restyle()
	if board and design.parachute and not sim.chute_open() and _air_time > 0.15:
		for d in board.parts:
			if d.kind == "servo" and board.looks.get(d.id, {}).get("level", 0.0) > 120.0:
				sim.deploy()
				message.emit("The parachute is out.")
				Sounds.play("pop", global_position, 0.0, 0.5, 200.0)
				break
	_show_chute()
	_look_for_ground(before, pos)


func _look_for_ground(from: Vector3, to: Vector3) -> void:
	if _air_time < 0.1:
		return
	var v := sim.velocity()
	var tail := global_position
	var tip := global_position + global_basis.y * full_length()
	var low := minf(tail.y, tip.y) - 0.02
	var hit := {}
	if from.distance_to(to) > 0.001:
		var q := PhysicsRayQueryParameters3D.create(from, to + v.normalized() * 0.1, 1, [get_rid()])
		hit = get_world_3d().direct_space_state.intersect_ray(q)
	if low > 0.0 and hit.is_empty():
		return
	# Down: from here it is an ordinary object that bounces and rolls.
	flying = false
	last_flight.merge({"height": sim.max_height(), "time": sim.flight_time(), "peak_g": _peak, "speed": v.length(), "chute": sim.chute_open()}, true)
	if low < 0.0:
		global_position.y -= low - 0.01
	_spray.emitting = false
	design.pressure = 0.0
	design.water = 0.0
	collision_layer = 3
	freeze = false
	mass = maxf(sim.mass(), 0.08)
	linear_damp = 0.4
	angular_damp = 1.2
	if hit:
		v = v.bounce(hit.normal) * 0.3
	linear_velocity = v * 0.45
	angular_velocity = sim.spin().limit_length(12.0)
	Sounds.play("thud", global_position, 0.0, clampf(1.2 - v.length() * 0.015, 0.6, 1.2), 250.0)
	if board:
		board.fed_by_rocket = false
		board.shake(v.length() * v.length() / (2.0 * 0.06) / 9.81)
	restyle()
	landed.emit(global_position)


func put_down(at: Vector3, yaw: float) -> void:
	super(at, yaw)
	if Vector2(at.x - World.PAD_AT.x, at.z - World.PAD_AT.z).length() < 0.8:
		mount(yaw)
		Sounds.play("click", global_position, -4.0, 0.7)
		message.emit("Clamped on the launch pad. Follow the hose to the pump, then press the red button next to it.")


## Stands on the launch tube, clamped.
func mount(yaw: float) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, yaw), World.PAD_AT + Vector3(0, 0.15, 0))
	on_pad = true


# ---- looks

func restyle() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	var clear := StandardMaterial3D.new()
	clear.albedo_color = Color(0.75, 0.88, 0.92, 0.22)
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	clear.roughness = 0.06
	clear.metallic_specular = 0.7
	clear.cull_mode = BaseMaterial3D.CULL_DISABLED
	clear.rim_enabled = true
	clear.rim = 0.4
	var profile := [[0.0, 0.0125], [0.028, 0.0125], [0.034, 0.015], [0.09, 0.048], [0.115, R], [0.29, R], [0.32, 0.047], [LEN, 0.026]]
	MeshKit.add(_body, _lathe(profile), clear)
	MeshKit.cyl(_body, 0.0555, 0.075, MeshKit.mat(Color(0.86, 0.22, 0.12), 0.45), Vector3(0, 0.2, 0))
	MeshKit.cyl(_body, 0.0558, 0.018, MeshKit.mat(Color(0.95, 0.93, 0.86), 0.45), Vector3(0, 0.2, 0))
	MeshKit.cyl(_body, 0.0155, 0.004, clear, Vector3(0, 0.024, 0))
	_water = MeshKit.add(_body, _water_mesh(profile), _water_mat())
	var foam := MeshKit.mat(Color(0.12, 0.13, 0.15), 0.6)
	for i in int(design.fins):
		var a: float = TAU * i / design.fins
		var f := MeshKit.add(_body, _fin(), foam, Vector3(cos(a), 0, -sin(a)) * 0.0)
		f.rotation.y = a
	if design.nose_cone:
		var cone := [[LEN - 0.03, R + 0.0008], [LEN + 0.10, R + 0.0008], [LEN + 0.128, 0.047], [LEN + 0.148, 0.030], [LEN + NOSE, 0.0]]
		MeshKit.add(_body, _lathe(cone.slice(0, 3)), clear)
		MeshKit.add(_body, _lathe(cone.slice(2)), MeshKit.mat(Color(0.86, 0.22, 0.12), 0.4))
		MeshKit.cyl(_body, R - 0.001, 0.003, foam, Vector3(0, LEN + 0.004, 0))
	_bay.visible = board != null
	_chute = Node3D.new()
	_chute.visible = false
	_body.add_child(_chute)
	var canopy := SphereMesh.new()
	canopy.radius = 0.36
	canopy.height = 0.36
	canopy.is_hemisphere = true
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.98, 0.45, 0.08)
	cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
	cloth.roughness = 0.9
	MeshKit.add(_chute, canopy, cloth, Vector3(0, 0.75, 0))
	for i in 8:
		var a := TAU * i / 8
		MeshKit.add(_chute, MeshKit.tube(PackedVector3Array([Vector3.ZERO, Vector3(cos(a) * 0.35, 0.76, sin(a) * 0.35)]), 0.001, 4), MeshKit.mat(Color(0.95, 0.95, 0.95)))


func _show_chute() -> void:
	_chute.visible = sim.chute_open()
	if _chute.visible:
		_chute.position = Vector3(0, full_length(), 0)
		var pull := (Game.wind - sim.velocity()).normalized()
		if pull.length() > 0.5:
			_chute.global_basis = Basis(Quaternion(Vector3.UP, pull))


func _lathe(profile: Array) -> ArrayMesh:
	const N := 40
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for i in profile.size() - 1:
		var lo: Array = profile[i]
		var hi: Array = profile[i + 1]
		for s in N:
			var a := TAU * s / N
			var b := TAU * (s + 1) / N
			var p := [
				Vector3(cos(a) * lo[1], lo[0], sin(a) * lo[1]), Vector3(cos(b) * lo[1], lo[0], sin(b) * lo[1]),
				Vector3(cos(b) * hi[1], hi[0], sin(b) * hi[1]), Vector3(cos(a) * hi[1], hi[0], sin(a) * hi[1]),
			]
			for k in [0, 1, 2, 0, 2, 3]:
				st.add_vertex(p[k])
	st.index()
	st.generate_normals()
	return st.commit()


## Water as deep as the bottle's shape makes it for its volume.
func _water_mesh(profile: Array) -> Mesh:
	var left: float = design.water * 1e-3
	if left < 1e-6:
		return null
	var out := [[0.0, 0.001], [0.0, profile[0][1] * 0.97]]
	var total := 0.0
	for i in profile.size() - 1:
		total += PI / 3 * (profile[i + 1][0] - profile[i][0]) * (profile[i][1] ** 2 + profile[i][1] * profile[i + 1][1] + profile[i + 1][1] ** 2)
	left *= total / (design.bottle * 1e-3)
	for i in profile.size() - 1:
		var steps := 8
		for s in steps:
			var y0: float = lerpf(profile[i][0], profile[i + 1][0], float(s) / steps)
			var y1: float = lerpf(profile[i][0], profile[i + 1][0], float(s + 1) / steps)
			var r1: float = lerpf(profile[i][1], profile[i + 1][1], float(s + 1) / steps)
			left -= PI * r1 * r1 * (y1 - y0)
			out.append([y1, r1 * 0.97])
			if left <= 0.0:
				out.append([y1, 0.001])
				return _lathe(out)
	return _lathe(out)


func _water_mat() -> StandardMaterial3D:
	return MeshKit.mat(Color(0.25, 0.55, 0.85, 0.5), 0.05)


func _fin() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var outline := [Vector2(0.045, 0.14), Vector2(0.052, 0.045), Vector2(0.135, 0.012), Vector2(0.14, 0.06)]
	for z in [-0.0022, 0.0022]:
		for t in [[0, 1, 2], [0, 2, 3]]:
			for k in (t if z > 0 else [t[2], t[1], t[0]]):
				st.set_normal(Vector3(0, 0, signf(z)))
				st.add_vertex(Vector3(outline[k].x, outline[k].y, z))
	for i in 4:
		var a: Vector2 = outline[i]
		var b: Vector2 = outline[(i + 1) % 4]
		var n := Vector3(-(b.y - a.y), b.x - a.x, 0).normalized()
		for v in [[a, -1], [b, 1], [b, -1], [a, -1], [a, 1], [b, 1]]:
			st.set_normal(-n)
			st.add_vertex(Vector3(v[0].x, v[0].y, v[1] * 0.0022))
	return st.commit()


func _make_spray() -> void:
	_spray = GPUParticles3D.new()
	_spray.amount = 900
	_spray.lifetime = 0.9
	_spray.emitting = false
	_spray.local_coords = false
	_spray.visibility_aabb = AABB(Vector3(-40, -80, -40), Vector3(80, 160, 80))
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.DOWN
	m.spread = 7.0
	m.initial_velocity_min = 14.0
	m.initial_velocity_max = 26.0
	m.gravity = Vector3(0, -9.8, 0)
	m.damping_min = 6.0
	m.damping_max = 14.0
	m.scale_min = 0.5
	m.scale_max = 1.6
	_spray.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(0.03, 0.03)
	var w := StandardMaterial3D.new()
	w.albedo_color = Color(0.9, 0.96, 1.0, 0.45)
	w.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	w.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	w.billboard_keep_scale = true
	w.albedo_texture = _dot()
	w.roughness = 0.4
	q.material = w
	_spray.draw_pass_1 = q
	add_child(_spray)


func _splash(seconds: float) -> void:
	_spray.emitting = true
	get_tree().create_timer(seconds).timeout.connect(func(): _spray.emitting = false)


func _dot() -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, Color.WHITE)
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.5, 0.0)
	t.width = 32
	t.height = 32
	return t


func to_save() -> Dictionary:
	return design.duplicate()


func from_save(s: Dictionary) -> void:
	design.merge(s, true)
	design.fins = int(design.fins)
	design.pressure = 0.0
	restyle()
