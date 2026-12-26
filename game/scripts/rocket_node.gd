class_name RocketNode
extends Carryable
## A rocket: what it is built from (see Rocketry), how it looks, and its flight. Origin at the lowest
## nozzle, +Y to the nose.

signal message(text: String)
signal landed(where: Vector3)
signal dropped(stage: SpentStage)
signal burst(stage: int)

const EDGE := 530.0  ## metres from the garage to the hills, where nothing rolls any further
const JET := -3.0  ## dB of a narrow nozzle at full pressure

var design := Rocketry.new_design()
var board: ProtoBoard
var on_pad := false
var flying := false
var waited := 0.0  ## seconds on the pad, for liquids that make their own pressure
var sim := RocketSim.new()
var last_flight := {}
var plan := {}  ## the design as it was launched last, to rebuild it from

var _body := Node3D.new()
var _bay := Node3D.new()
var _chute: Node3D
var _spray: GPUParticles3D
var _smoke: SmokeTrail
var _flame := Node3D.new()
var _roar: AudioStreamPlayer3D
var _full := 1.0  ## bar at the start of this push
var _carry := 0.0
var _peak := 0.0
var _shaken := false
var _phase := ""
var _torn := false  ## a fin has come off on this flight
var _air_time := 0.0
var _fins := []  ## the numbers of the fins each stage started with


func _init() -> void:
	super()
	title = "rocket"
	mass = 0.2
	hold_offset = Vector3(0.24, -0.42, -0.55)
	hold_turn = Vector3(-14, 0, 8)
	stand = 0.015


func _ready() -> void:
	add_child(_body)
	# The board stands in the clear nose with its columns along the rocket.
	_bay.basis = Basis(Vector3.UP, Vector3.BACK, Vector3.RIGHT)
	add_child(_bay)
	_spray = make_spray(0.03, 0.9, 900)
	add_child(_spray)
	_flame.visible = false
	add_child(_flame)
	MeshKit.cyl(_flame, 0.009, 0.11, MeshKit.mat(Color(1.0, 0.72, 0.25, 0.85), 1.0, 0.0, 9.0), Vector3(0, -0.055, 0), Vector3(180, 0, 0), 0.0)
	var glow := OmniLight3D.new()
	glow.light_color = Color(1.0, 0.7, 0.35)
	glow.light_energy = 2.0
	glow.omni_range = 6.0
	glow.position.y = -0.1
	_flame.add_child(glow)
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
	if on_pad and gauge() > 0.05:
		message.emit("You let the pressure out.")
	design.pressure = 0.0
	on_pad = false


# ---- what it is

func full_length() -> float:
	return Rocketry.length(design)


func payload() -> float:
	return board.payload_mass() if board else 0.0


## Cameras strapped to it, or to the board in its nose: mass, place and what the air meets of them.
func loads() -> Array:
	return get_tree().get_nodes_in_group("film_cams").filter(func(c): return c.fixed and c._ridden() == self).map(func(c): return c.load_on(self)) if is_inside_tree() else []


## The design as the flight model wants it, with whatever is in the nose weighed.
func flight_design() -> Dictionary:
	return Rocketry.flight(design, payload(), waited).merged({"loads": loads()})


## What it weighs, and what it would do at this pressure. `stability` is the least of all the ways it
## flies, in bottle widths once the liquid is out, a tenth of a second into the flight.
func check(bar := -1.0) -> Dictionary:
	var d := design.duplicate(true)
	if bar >= 0.0:
		d.pressure = bar
	var full := Rocketry.flight(d, payload()).merged({"loads": loads()})
	var s := RocketSim.new()
	s.setup(full, Vector3.ZERO, Quaternion(), Vector3.ZERO, 1)
	var out := RocketSim.forecast(full)
	out.mass = s.mass()
	out.all = out.stability
	out.stability = Array(out.all).min()
	return out


func fill(litres: float, stage := 0) -> void:
	design.stages[stage].fill = litres
	restyle()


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


# ---- on the pad

## The pressure in one stage: from the pump, and from its own fizz.
func pressure_in(stage: int) -> float:
	var s: Dictionary = design.stages[stage]
	return 0.0 if Rocketry.is_tube(s) else design.pressure + Rocketry.fizz(s, waited)


## What the gauge shows: the highest pressure in any stage.
func gauge() -> float:
	var top := 0.0
	for i in design.stages.size():
		top = maxf(top, pressure_in(i))
	return top


func has_bottles() -> bool:
	return design.stages.any(func(s): return not Rocketry.is_tube(s))


## One stroke of the pump, in bar. It goes to all bottles. False when one of them burst.
func pump(bar: float) -> bool:
	design.pressure += bar
	return _holds()


func _holds() -> bool:
	for i in design.stages.size():
		if pressure_in(i) > Rocketry.BODIES[design.stages[i].body].get("bar", INF):
			design.pressure = 0.0
			waited = 0.0
			for s in design.stages:
				s.fill = 0.0
			Sounds.play("bang", global_position, 4.0, 1.0, 300.0)
			_color_spray(design.stages[i].liquid)
			_spray.amount_ratio = 1.0
			_spray.emitting = true
			get_tree().create_timer(0.4).timeout.connect(func(): _spray.emitting = false)
			burst.emit(i)
			restyle()
			return false
	return true


## Stands on the launch tube or the rail, clamped.
func mount(yaw: float) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, yaw), World.PAD_AT + Vector3(0, 0.15, 0))
	on_pad = true
	waited = 0.0


func put_down(at: Vector3, yaw: float) -> void:
	super(at, yaw)
	if Vector2(at.x - World.PAD_AT.x, at.z - World.PAD_AT.z).length() < 0.8:
		mount(yaw)
		Sounds.play("click", global_position, -4.0, 0.7)
		if Rocketry.is_tube(design.stages[0]) and not has_bottles():
			message.emit("Clamped on the launch rail. Go to the orange box and press the red button.")
		elif design.stages.any(func(s): return Rocketry.fizz(s, 60.0) > 0.0):
			message.emit("Clamped on the launch pad, and it is fizzing! Watch the gauge on the orange box, and press the red button in time.")
		else:
			message.emit("Clamped on the launch pad. Follow the hose to the pump, then press the red button next to it.")


# ---- flying

func launch() -> void:
	if flying or not on_pad:
		return
	on_pad = false
	flying = true
	plan = design.duplicate(true)
	plan.pressure = 0.0
	_fins = design.stages.map(func(s): return RocketPrints.standing(s))
	for s in plan.stages:
		s.lost = []
	_peak = 0.0
	_shaken = false
	_torn = false
	_phase = ""
	_air_time = 0.0
	_carry = 0.0
	collision_layer = 0
	sim.setup(flight_design(), global_position, global_basis.get_rotation_quaternion(), Game.wind, randi())
	sim.launch()
	if board:
		board.fed_by_rocket = true
	last_flight = {"from": global_position, "clock": Game.clock, "stages": design.stages.size(), "motors": plan.stages.map(func(s): return s.motor).filter(func(m): return m != "")}
	_show_push()


func _physics_process(delta: float) -> void:
	if not flying:
		if board and board.fed_by_rocket:
			board.fed_by_rocket = false
		if on_pad:
			var before := gauge()
			waited += delta
			if gauge() > before:
				_holds()
		return
	_carry += delta * 1000.0
	var ms := int(_carry)
	_carry -= ms
	var before := global_transform
	var felt := sim.advance(ms, 0.0, Game.temperature, Game.clock)
	for i in ms:
		_peak = maxf(_peak, Vector3(felt[i * BoardSim.ENV + 2], felt[i * BoardSim.ENV + 3], felt[i * BoardSim.ENV + 4]).length())
	if board:
		board.sim.follow(felt)
	var lost := sim.lost()
	for s in sim.dropped():
		_drop(s)
	global_transform = Transform3D(Basis(sim.rotation()), sim.nozzle())
	for l in lost:
		if l.x < _fins.size():
			if not _torn:
				message.emit(RocketPrints.why(design.stages[l.x].fin_part, sim.velocity().length()))
			_torn = true
			RocketPrints.tear(self, int(l.x), _fins[l.x][l.y])
	_air_time += delta
	if _smoke:
		_smoke.add(global_position, 1.0 if sim.phase() == "motor" else clampf(sim.pressure() / _full, 0.0, 1.0))
	if not _shaken and _air_time > 0.12:
		_shaken = true
		if board:
			board.shake(_peak)
	_show_push()
	if _roar and sim.phase() in ["water", "air"]:  # it dies down with the pressure
		_roar.volume_db = JET + maxf(linear_to_db(sim.pressure() / _full), -40.0)
	if board and design.chute and not sim.chute_open() and _air_time > 0.15:
		for d in board.parts:
			if d.kind == "servo" and board.looks.get(d.id, {}).get("level", 0.0) > 120.0:
				sim.deploy()
				break
	_show_chute()
	if sim.phase() == "coast" and sim.stage_count() == 1 and sim.max_height() < 0.05 and _air_time > 0.5:
		_stay()
	else:
		_look_for_ground(before)


## The lowest stage has let go. From here on it is a thing of its own.
func _drop(s: RocketSim) -> void:
	var old := SpentStage.new(design.stages[0])
	design.stages.remove_at(0)
	_fins.pop_front()
	get_parent().add_child(old)
	old.fly(s)
	restyle()
	Sounds.play("pop", global_position, 2.0, 0.6, 300.0)
	dropped.emit(old)


## Spray, smoke, flame and noise, whenever what pushes it changes.
func _show_push() -> void:
	var now := "%s %d" % [sim.phase(), sim.stage_count()]
	if now == _phase:
		return
	_phase = now
	var phase := sim.phase()
	var narrow: bool = design.stages[0].nozzle != ""
	if phase != "air":
		_quiet()
	# After the liquid comes air with mist in it. Out of an open neck it is gone in a moment.
	_spray.emitting = phase == "water" or phase == "air" and narrow
	_spray.amount_ratio = 1.0 if phase == "water" else 0.25
	if phase == "water":
		_color_spray(design.stages[0].liquid)
		_full = maxf(sim.pressure(), 0.1)
		_smoke = SmokeTrail.new(0.10, design.stages[0].liquid)
		get_parent().add_child(_smoke)
		if narrow:
			_sound(Sounds.jet(), JET, sqrt(9.0 / Rocketry.NOZZLES[design.stages[0].nozzle].mm), 400.0, 4.0)
		else:
			Sounds.play("whoosh", global_position, 2.0, 1.0, 400.0)
	elif phase == "motor":
		var m: Dictionary = Rocketry.MOTORS[design.stages[0].motor]
		_flame.visible = true
		_flame.scale = Vector3.ONE * (m.wide / 18.0)
		_smoke = SmokeTrail.new(0.07 * m.wide / 18.0)
		get_parent().add_child(_smoke)
		if global_position.y < 2.0:
			SmokeTrail.cloud(get_parent(), Vector3(global_position.x, World.PAD_AT.y + 0.1, global_position.z), 0.3 * m.wide / 18.0)
		_sound(Sounds.burn(), 4.0, 18.0 / m.wide, 900.0, 12.0)
	if phase in ["air", "coast"] and design.stages[0].fill > 0.0:
		design.stages[0].fill = 0.0
		restyle()


## A noise that lasts until `_quiet`.
func _sound(clip: AudioStream, db: float, pitch: float, reach: float, size: float) -> void:
	_roar = AudioStreamPlayer3D.new()
	_roar.stream = clip
	_roar.volume_db = db
	_roar.pitch_scale = pitch
	_roar.max_distance = reach
	_roar.unit_size = size
	add_child(_roar)
	_roar.play()


func _quiet() -> void:
	_flame.visible = false
	if _smoke:
		_smoke.finish()
	_smoke = null  # it stays in the air and goes by itself
	if _roar:
		_roar.queue_free()
		_roar = null


## It never left the pad.
func _stay() -> void:
	flying = false
	on_pad = true
	collision_layer = 3
	_use_up()
	restyle()
	message.emit("It didn't lift off: too heavy, or not enough push.")


## What a flight takes: the liquid, the pressure, and motors that have burnt.
func _use_up() -> void:
	design.pressure = 0.0
	waited = 0.0
	for s in design.stages:
		s.fill = 0.0
		s.motor = ""


func _look_for_ground(before: Transform3D) -> void:
	if _air_time < 0.1 or sim.max_height() < 0.05:
		return
	var v := sim.velocity()
	var hit := struck(self, before, full_length())
	var low := minf(global_position.y, (global_position + global_basis.y * full_length()).y) - 0.02
	if low > 0.0 and hit.is_empty():
		return
	# Down: from here it is an ordinary object that bounces and rolls.
	flying = false
	last_flight.merge({"height": sim.max_height(), "time": sim.flight_time(), "peak_g": _peak, "speed": v.length(), "chute": sim.chute_open() and not sim.chute_torn()}, true)
	_spray.emitting = false
	_quiet()
	_use_up()
	tumble(self, low, v, sim.spin(), hit, maxf(sim.mass(), 0.05))
	if board:
		board.fed_by_rocket = false
		board.shake(v.length() * v.length() / (2.0 * 0.06) / 9.81)
	restyle()
	landed.emit(global_position)


## What the lower or the upper end of a flying thing ran into on its way from `before`, if anything.
## The thing is put back to where that happened, or it would be behind it already.
static func struck(c: Carryable, before: Transform3D, length: float) -> Dictionary:
	for y in [0.0, length]:
		var from := before * Vector3(0, y, 0)
		var to := c.global_transform * Vector3(0, y, 0)
		if from.distance_to(to) < 0.001:
			continue
		var q := PhysicsRayQueryParameters3D.create(from, to + from.direction_to(to) * 0.1, 1, [c.get_rid()])
		var hit := c.get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			c.global_position += hit.position + hit.normal * 0.05 - to
			return hit
	return {}


## Hands something that has come down over to the ordinary physics.
static func tumble(c: Carryable, low: float, v: Vector3, turn: Vector3, hit: Dictionary, weight: float) -> void:
	if low < 0.0:
		c.global_position.y -= low - 0.01
	var flat := Vector2(c.global_position.x, c.global_position.z)
	if flat.length() > EDGE:
		flat = flat.normalized() * EDGE
		c.global_position = Vector3(flat.x, 0.05, flat.y)
	c.collision_layer = 3
	c.freeze = false
	c.mass = weight
	c.linear_damp = 0.4
	c.angular_damp = 1.2
	if hit:
		v = v.bounce(hit.normal) * 0.3
	c.linear_velocity = v * 0.45
	c.angular_velocity = turn.limit_length(12.0)
	Sounds.play("thud", c.global_position, 0.0, clampf(1.2 - v.length() * 0.015, 0.6, 1.2), 250.0)


# ---- looks

func restyle() -> void:
	for c in _body.get_children():
		_body.remove_child(c)
		c.queue_free()
	for c in get_children():
		if c is CollisionShape3D:
			remove_child(c)
			c.queue_free()
	RocketLook.rocket(_body, design)
	var y := 0.0
	for s in design.stages:
		var b: Dictionary = Rocketry.BODIES[s.body]
		add_shape(Vector3(b.wide * 0.9, b.length, b.wide * 0.9), Vector3(0, y + b.length / 2, 0))
		y += b.length
	var tip := Rocketry.nose_length(design)
	if tip > 0.0:
		add_shape(Vector3(0.02, tip, 0.02), Vector3(0, y + tip / 2, 0))
	_bay.position = Vector3(0, y + RocketPrints.board_at(design), 0)
	_bay.visible = board != null
	_chute = Node3D.new()
	_chute.visible = false
	_body.add_child(_chute)
	if design.chute:
		RocketLook.canopy(_chute, design.chute)


func _show_chute() -> void:
	if sim.chute_open() and not _chute.visible:
		Sounds.play("pop", global_position, 0.0, 0.5, 200.0)
		var what := "streamer" if design.chute == "streamer" else "parachute"
		message.emit("The %s is out." % what if not sim.chute_torn() else "The %s tore: it came out while the rocket was too fast." % what)
	_chute.visible = sim.chute_open()
	if _chute.visible:
		_chute.position = Vector3(0, full_length(), 0)
		var pull := (Game.wind - sim.velocity()).normalized()
		if pull.length() > 0.5:
			_chute.global_basis = Basis(Quaternion(Vector3.UP, pull)).scaled(Vector3(0.12, 1.0, 0.12) if sim.chute_torn() else Vector3.ONE)


func _color_spray(liquid: String) -> void:
	(_spray.draw_pass_1.surface_get_material(0) as StandardMaterial3D).albedo_color = Rocketry.LIQUIDS[liquid].spray


## Drops of water that fall.
static func make_spray(size: float, seconds: float, amount: int) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = seconds
	p.emitting = false
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-60, -150, -60), Vector3(120, 300, 120))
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
	p.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var w := StandardMaterial3D.new()
	w.albedo_color = Color(0.9, 0.96, 1.0, 0.45)
	w.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	w.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	w.billboard_keep_scale = true
	w.albedo_texture = dot()
	w.roughness = 0.4
	q.material = w
	p.draw_pass_1 = q
	return p


## A round soft spot.
static func dot() -> GradientTexture2D:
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
	return design.merged({"plan": plan}).duplicate(true)


func from_save(s: Dictionary) -> void:
	design = Rocketry.read(s)
	design.erase("plan")
	design.pressure = 0.0
	plan = Rocketry.read(s.plan) if s.get("plan", {}) else {}
	restyle()
