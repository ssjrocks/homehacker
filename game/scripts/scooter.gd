class_name Scooter
extends CharacterBody3D
## An electric scooter that carries the player. It moves by a simple model of its own: a motor that
## pulls up to a set speed, turns no tighter than its lean allows, and a battery that pays for the wind,
## the grass and the start. Its front is -z, and its origin is on the ground between the wheels.

const EASY := 7.0  ## metres a second, with W
const FAST := 12.5  ## and with Shift as well
const KICK := 3.5  ## with one foot, when the battery is empty
const BACK := 1.3
const PULL := 3.4  ## metres a second, every second
const BRAKE := 6.5
const SIDEWAYS := 5.5  ## how hard it can be pushed out of a bend, in m/s2
const BATTERY := 110.0  ## watt hours
const OWN := 19.0  ## kilograms
const RIDER := 75.0
const HILLS := 535.0  ## metres from the garage to where the hills begin
const EYES := 1.60  ## above the ground, with the knees a little bent
const FEET := Vector3(0, ScooterLook.DECK, 0.12)
const PARKED := 0.09  ## how far it leans on its stand, in radians


## What the player points at.
class Grip extends Usable:
	var scooter: Scooter

	func use_hint() -> String:
		return scooter.offer()

	func use(main: Node) -> void:
		scooter.use(main)


signal told(text: String)

var charge := BATTERY  ## watt hours left
var speed := 0.0  ## metres a second, forwards
var rider: Player
var leaving := false  ## it brakes, and then the player gets off
var plugged := false  ## the charger's cable is in it
var metres := 0.0  ## ridden so far
var rack := ScooterRack.new()
var grip := Grip.new()  ## what one points at, and what a camera sits on
var dash: ScooterDash
var heard := {}  ## what its radio got from a rocket last: {signal, ago, news, at: where it is, if it said so}

var _look := Node3D.new()
var _front: Node3D
var _wheels: Array[Node3D] = []
var _stand: Node3D
var _arms := Node3D.new()
var _limbs: Array[MeshInstance3D] = []
var _was := Transform3D.IDENTITY  ## one step of the physics ago
var _now := Transform3D.IDENTITY
var _steer := 0.0
var _lean := 0.0
var _turned := 0.0  ## radians a second
var _pause := 0.0  ## standing with the brake on, before it goes backwards
var _aside := 0.0  ## where the player looks, from straight ahead
var _last_yaw := 0.0
var _rested := 0.0  ## seconds since the mouse moved
var _settle := 1.0  ## 0 to 1 while the player gets on
var _from := Vector3.ZERO  ## where the eyes were before
var _thud := 0.0
var _kicked := 0.0
var _steep := 0.0
var _hum := AudioStreamPlayer.new()
var _air := AudioStreamPlayer.new()


func _init() -> void:
	collision_layer = 0
	collision_mask = 1
	floor_snap_length = 0.1
	# Low and long like the scooter, and round, so that it rolls over the edge of a slab.
	var low := CapsuleShape3D.new()
	low.radius = 0.18
	low.height = 1.36
	_shape(self, low, Vector3(0, 0.181, 0.02)).rotation.x = PI / 2
	var tall := CapsuleShape3D.new()
	tall.radius = 0.25
	tall.height = 1.35
	_shape(self, tall, Vector3(0, 1.12, 0.0))
	grip.scooter = self
	grip.collision_layer = 3
	for s in [[Vector3(0.62, 0.32, 0.22), Vector3(0, 1.10, -0.42)], [Vector3(0.12, 1.0, 0.34), Vector3(0, 0.5, -0.50)], [Vector3(0.2, 0.2, 0.76), Vector3(0, 0.1, 0.0)], [Vector3(0.30, 0.52, 0.46), Vector3(0, 0.26, 0.55)]]:
		var b := BoxShape3D.new()
		b.size = s[0]
		_shape(grip, b, s[1])


static func _shape(to: Node3D, shape: Shape3D, at: Vector3) -> CollisionShape3D:
	var c := CollisionShape3D.new()
	c.shape = shape
	c.position = at
	to.add_child(c)
	return c


func _ready() -> void:
	add_child(grip)
	add_child(_look)
	ScooterLook.build(_look)
	_front = _look.get_node("front")
	_wheels = [_front.get_node("wheel_front"), _look.get_node("wheel_back")]
	_stand = _look.get_node("stand")
	dash = _front.get_node("dash")
	_look.add_child(rack)
	_build_arms()
	for s in [[_hum, _whirr()], [_air, _wind()]]:
		s[0].stream = s[1]
		add_child(s[0])
	put(global_transform)
	_name_it()


# ---- standing about

func put(at: Transform3D) -> void:
	global_transform = Transform3D(Basis(Vector3.UP, at.basis.get_euler().y), at.origin)
	_was = global_transform
	_now = global_transform


## Where the charger's plug goes in.
func socket() -> Vector3:
	return _look.global_transform * Vector3(0.10, 0.15, 0.1)


## Where it is drawn, in between two steps of the physics.
func shown() -> Transform3D:
	return _look.global_transform


func percent() -> float:
	return charge / BATTERY * 100.0


## Metres it still goes at full speed through the grass.
func reach() -> float:
	return charge * 3600.0 / (_drag(FAST, false) / 0.8)


func _name_it() -> void:
	grip.title = "scooter, battery %d %%" % roundi(percent())


## What F would do, for the prompt.
func offer() -> String:
	var main := get_parent()
	if main.player.held == null:
		return "ride it"
	return "strap it on the rack" if rack.trouble(main.player.held) == "" else "ride it, with empty hands"


func use(main: Node) -> void:
	var c: Carryable = main.player.held
	if c == null:
		get_on(main.player)
	elif rack.trouble(c) != "":
		told.emit(rack.trouble(c))
	else:
		main.player.held = null
		rack.load_up(c)
		Sounds.play("click", global_position, -10.0, 0.8)


# ---- on and off

func get_on(p: Player) -> void:
	rider = p
	leaving = false
	p.ride = self
	p.chair = null
	p.target = null
	p.zooming = false
	speed = 0.0
	velocity = Vector3.ZERO
	_steer = 0.0
	grip.collision_layer = 0
	_from = p.cam.global_position
	_settle = 0.0
	_aside = wrapf(p.rotation.y - rotation.y, -PI, PI)
	_last_yaw = p.rotation.y
	_rested = 9.0
	_arms.visible = true
	_body_arms(p, false)
	_place_rider()
	for s in [_hum, _air]:
		s.volume_db = -80.0
		s.play()


## Slows down first if it is still rolling.
func leave() -> void:
	leaving = true


## Off, on whichever side there is room.
func get_off() -> void:
	leaving = false
	var at: Variant = _beside()
	if at == null:
		told.emit("There is no room to get off here.")
		return
	var p := rider
	rider = null
	speed = 0.0
	velocity = Vector3.ZERO
	p.ride = null
	p.velocity = Vector3.ZERO
	p.global_position = at
	p.cam.position = Vector3(0, Player.EYE, 0)
	p.cam.rotation.z = 0.0
	if p.zoom == 1.0:
		p.cam.fov = Player.FOV
	grip.collision_layer = 3
	_arms.visible = false
	_body_arms(p, true)
	p.get_node("body").rotation = Vector3.ZERO
	_hum.stop()
	_air.stop()
	Sounds.play("click", global_position, -16.0, 0.6)
	_name_it()


func _beside() -> Variant:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = CapsuleShape3D.new()
	q.shape.radius = 0.24
	q.shape.height = 1.7
	q.collision_mask = 1
	for way in [Vector3(-0.68, 0, 0.0), Vector3(0.68, 0, 0.0), Vector3(-0.72, 0, -0.5), Vector3(0.72, 0, -0.5), Vector3(-0.75, 0, 0.5), Vector3(0.75, 0, 0.5), Vector3(0, 0, -1.1), Vector3(0, 0, 1.3)]:
		var at := to_global(way) + Vector3(0, 0.03, 0)
		q.transform = Transform3D(Basis(), at + Vector3(0, 0.89, 0))
		if get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			return at
	return null


# ---- riding

func _physics_process(delta: float) -> void:
	_was = _now
	if rider:
		_ride(delta)
	_now = global_transform


func _ride(delta: float) -> void:
	var on := rider.active and not leaving
	var gas := float(on and Input.is_physical_key_pressed(KEY_W))
	var brake := float(on and Input.is_physical_key_pressed(KEY_S))
	var top := FAST if Input.is_physical_key_pressed(KEY_SHIFT) and not rider.zooming else EASY
	var turn := (float(Input.is_physical_key_pressed(KEY_A)) - float(Input.is_physical_key_pressed(KEY_D))) if on else 0.0
	var thumbs := Gamepad.ride()
	if on and thumbs:  # how far the trigger is pulled says how fast to go
		gas = thumbs[0]
		brake = thumbs[1]
		turn = -thumbs[2]
		top = FAST * gas if gas > 0.0 else FAST
	var before := speed
	_pull(delta, gas, brake, top)
	_use_power(delta, gas > 0.0 and charge > 0.0 and speed > 0.0, maxf(speed - before, 0.0) / delta)
	# Steering. Slowly it turns on the spot, fast the lean decides.
	_steer = lerpf(_steer, turn, 1.0 - exp(-delta * 6.0))
	var v := absf(speed)
	_turned = _steer * minf(maxf(v / 0.9, 0.9), minf(1.9, SIDEWAYS / maxf(v, 0.1)))
	rotate_y(_turned * delta)
	_lean = lerpf(_lean, atan(v * _turned / 9.81), 1.0 - exp(-delta * 7.0))
	_mind_the_hills()
	var ahead := -global_basis.z
	velocity = ahead * speed + Vector3(0, -0.5 if is_on_floor() else velocity.y - 9.81 * delta, 0)
	move_and_slide()
	_bump(ahead, delta)
	metres += absf(speed) * delta
	_place_rider()
	if leaving and absf(speed) < 0.3:
		get_off()


func _pull(delta: float, gas: float, brake: float, top: float) -> void:
	if charge <= 0.0:
		top = minf(top, KICK)
	if brake <= 0.0:
		_pause = 0.0
	if brake > 0.0 and speed > 0.05:
		speed = maxf(speed - BRAKE * brake * delta, 0.0)
	elif brake > 0.0:
		_pause += delta
		if _pause > 0.25:
			speed = maxf(speed - 1.5 * delta, -BACK)
	elif gas > 0.0 and speed < 0.0:
		speed = minf(speed + BRAKE * delta, 0.0)
	elif gas > 0.0 and speed <= top:
		if charge > 0.0:
			speed = minf(speed + PULL * clampf((top - speed) / 2.5, 0.08, 1.0) * delta, top)
		else:
			_push_off(delta, top)
	else:
		speed = move_toward(speed, 0.0, delta * (0.5 if _paved(global_position) else 1.0) * (1.8 if speed > top else 1.0))
	if leaving or not rider.active:
		speed = move_toward(speed, 0.0, BRAKE * 0.9 * delta)


## No power: one foot on the deck, the other one pushes.
func _push_off(delta: float, top: float) -> void:
	_kicked -= delta
	if _kicked < 0.0:
		_kicked = 0.9
		Sounds.play("step", global_position, -30.0, 0.8)
	speed = minf(speed + 1.6 * clampf(_kicked, 0.0, 1.0) * delta * 2.0, top)


## Newtons that hold it back: the ground and the wind.
func _drag(v: float, paved: bool) -> float:
	return (OWN + RIDER + rack.load_mass()) * 9.81 * (0.02 if paved else 0.05) + 0.36 * v * v


func _use_power(delta: float, pulls: bool, faster: float) -> void:
	if not pulls:
		return
	var push := _drag(speed, _paved(global_position)) + (OWN + RIDER + rack.load_mass()) * faster
	charge = maxf(charge - push * speed / 0.8 * delta / 3600.0, 0.0)
	if charge <= 0.0:
		told.emit("The battery is empty. From here on you push with one foot. It charges in the garage.")


## Concrete, where it rolls more easily.
static func _paved(p: Vector3) -> bool:
	return absf(p.x) < 1.95 and p.z > 0.0 and p.z < 15.2 or absf(p.x) < 3.6 and absf(p.z) < 3.2


func _mind_the_hills() -> void:
	var out := Vector2(global_position.x, global_position.z)
	if out.length() < HILLS or out.dot(Vector2(-global_basis.z.x, -global_basis.z.z)) * speed <= 0.0:
		return
	var most := maxf((HILLS + 20.0 - out.length()) / 20.0 * FAST, 0.0)
	speed = clampf(speed, -most, most)
	if most < 3.0 and Time.get_ticks_msec() / 1000.0 > _steep:
		_steep = Time.get_ticks_msec() / 1000.0 + 20.0
		told.emit("The hills are too steep for the scooter.")


## What it ran into takes its speed, all of it head-on and little when it only brushes along.
func _bump(ahead: Vector3, delta: float) -> void:
	var worst := 0.0
	var wall := Vector3.ZERO
	for i in get_slide_collision_count():
		var n := get_slide_collision(i).get_normal()
		if n.y < 0.7:
			n = Vector3(n.x, 0, n.z).normalized()
			var into := -n.dot(ahead) * signf(speed)
			if into > worst:
				worst = into
				wall = n
	if worst < 0.05:
		return
	var lost := absf(speed) * worst * worst
	var now := Time.get_ticks_msec() / 1000.0
	if lost > 1.2 and now > _thud:
		_thud = now + 0.4
		Sounds.play("thud", global_position + ahead * 0.6, lerpf(-24.0, -14.0, clampf(lost / FAST, 0.0, 1.0)), 1.1)
	speed -= signf(speed) * lost
	if worst < 0.75 and speed > 0.0:  # it follows the fence or the wall
		var along := ahead.slide(wall).normalized()
		rotate_y(ahead.signed_angle_to(along, Vector3.UP) * (1.0 - exp(-delta * 9.0)))


func _place_rider() -> void:
	rider.global_position = to_global(FEET)
	rider.velocity = velocity * Vector3(1, 0, 1)


# ---- what one sees and hears

func _process(delta: float) -> void:
	var here := _was.interpolate_with(_now, Engine.get_physics_interpolation_fraction()) if rider else global_transform
	var lean := _lean if rider else PARKED
	if rider == null:
		_steer = lerpf(_steer, 0.35, 1.0 - exp(-delta * 5.0))
		_lean = lerpf(_lean, PARKED, 1.0 - exp(-delta * 5.0))
		lean = _lean
	_look.global_transform = here * Transform3D(Basis(Vector3.BACK, lean), Vector3.ZERO)
	_front.basis = Basis(Vector3.RIGHT, deg_to_rad(ScooterLook.TILT)) * Basis(Vector3.UP, _steer * lerpf(0.42, 0.07, clampf(absf(speed) / EASY, 0.0, 1.0)))
	for w in _wheels:
		w.rotation.x = fposmod(-metres / ScooterLook.WHEEL, TAU)
	_stand.visible = rider == null
	rack.follow()
	if not grip.global_transform.is_equal_approx(_look.global_transform):
		grip.global_transform = _look.global_transform
		for c in get_tree().get_nodes_in_group("carryable"):
			if c is FilmCam and c.fixed and c.host == grip:
				c._follow()  # with what is drawn, and not only with the physics
	dash.show_speed(speed)
	dash.show_power(percent(), plugged and charge < BATTERY)
	if rider:
		_see(delta, here)
		_hold_on()
		_sing(delta)


## North is -z, and headings go clockwise from there.
func heading() -> float:
	return fposmod(-rotation.y, TAU)


## The eyes ride along. The mouse turns the head, and the scooter turns the player with it. After a
## while without the mouse a bend makes the player look ahead again.
func _see(delta: float, here: Transform3D) -> void:
	var moved := wrapf(rider.rotation.y - _last_yaw, -PI, PI)
	_aside = wrapf(_aside + moved, -PI, PI)
	_rested = 0.0 if absf(moved) > 0.0002 else _rested + delta
	_settle = minf(_settle + delta / 0.35, 1.0)
	if _settle < 1.0 or _rested > 1.0 and absf(_steer) > 0.3 and speed > 1.5:
		_aside *= exp(-delta * (9.0 if _settle < 1.0 else 2.0))
	_last_yaw = here.basis.get_euler().y + _aside
	# From the scooter, which one looks at to get on, up to the road.
	rider.look(_last_yaw, lerpf(rider._pitch, maxf(rider._pitch, -0.2), 1.0 - exp(-delta * 9.0)) if _settle < 1.0 else rider._pitch)
	var v := clampf(absf(speed) / FAST, 0.0, 1.0)
	var rough := 0.0 if _paved(global_position) else (sin(metres * 5.1) + sin(metres * 8.3 + 1.0)) * 0.0035 * minf(absf(speed) / 4.0, 1.0)
	var eye := here * Vector3(-sin(_lean) * 0.5, EYES + rough - (1.0 - cos(_lean)) * 0.5, 0.17)
	rider.cam.global_position = _from.lerp(eye, smoothstep(0.0, 1.0, _settle))
	rider.cam.rotation.z = _lean * 0.35 * cos(_aside)
	if rider.zoom == 1.0:
		rider.cam.fov = Player.FOV + 5.0 * v * v
	var body: Node3D = rider.get_node("body")
	body.rotation = Vector3(0, -_aside, _lean)


## The arms that others see on the player stay at their sides, so on the scooter they are hidden.
static func _body_arms(p: Player, on: bool) -> void:
	for m in p.get_node("body").get_children():
		if absf(m.position.x) > 0.15:
			m.visible = on


func _build_arms() -> void:
	_look.add_child(_arms)
	_arms.visible = false
	var hoodie := MeshKit.mat(Color(0.85, 0.42, 0.1), 0.9)
	var skin := MeshKit.mat(Color(0.78, 0.56, 0.42), 0.7)
	for s in 2:
		_limbs.append(MeshKit.cyl(_arms, 0.040, 1.0, hoodie, Vector3.ZERO, Vector3.ZERO, 0.046, 18))
		_limbs.append(MeshKit.cyl(_arms, 0.030, 1.0, hoodie, Vector3.ZERO, Vector3.ZERO, 0.040, 18))
		_limbs.append(MeshKit.ball(_arms, 0.041, hoodie))
		_limbs.append(MeshKit.ball(_arms, 0.040, skin, Vector3.ZERO, 0.85))
	for m in _limbs:  # the player casts no shadow on foot either
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


## The hands follow the handlebar.
func _hold_on() -> void:
	for i in 2:
		var s := -1.0 if i == 0 else 1.0
		var shoulder := Vector3(s * 0.20, 1.30, 0.24)
		var hand := _front.transform * Vector3(s * (ScooterLook.GRIP + 0.005), ScooterLook.BAR + 0.018, 0.012)
		var elbow := (shoulder + hand) / 2 + Vector3(s * 0.085, -0.075, 0.03)
		_reach(_limbs[i * 4], shoulder, elbow)
		_reach(_limbs[i * 4 + 1], elbow, elbow.lerp(hand, 0.88))
		_limbs[i * 4 + 2].position = elbow
		_limbs[i * 4 + 3].position = hand


static func _reach(m: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	m.transform = Transform3D(Basis(Quaternion(Vector3.UP, (a - b).normalized())).scaled_local(Vector3(1, a.distance_to(b), 1)), (a + b) / 2)


## A quiet motor, and the wind when it goes fast: together about as loud as footsteps.
func _sing(delta: float) -> void:
	var v := clampf(absf(speed) / FAST, 0.0, 1.0)
	_hum.pitch_scale = 0.45 + 1.15 * v
	_hum.volume_db = lerpf(_hum.volume_db, -80.0 if v < 0.01 else lerpf(-43.0, -33.0, sqrt(v)), 1.0 - exp(-delta * 8.0))
	_air.volume_db = lerpf(_air.volume_db, -80.0 if v < 0.05 else lerpf(-52.0, -29.0, v), 1.0 - exp(-delta * 8.0))


static var _clips := {}


static func _whirr() -> AudioStreamWAV:
	if not _clips.has("whirr"):
		_clips.whirr = _loop(1.0, func(t, n): return sin(t * TAU * 190.0) * 0.34 + sin(t * TAU * 380.0) * 0.16 + sin(t * TAU * 1140.0) * 0.05 + n * 0.10, 0.7)
	return _clips.whirr


static func _wind() -> AudioStreamWAV:
	if not _clips.has("wind"):
		_clips.wind = _loop(2.0, func(t, n): return n * 1.7 * (0.85 + 0.15 * sin(t * TAU * 1.5)), 0.93)
	return _clips.wind


static func _loop(seconds: float, fn: Callable, soft: float) -> AudioStreamWAV:
	var w: AudioStreamWAV = Sounds._it._make(seconds, fn, soft)
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_begin = int(Sounds.RATE * 0.05)
	w.loop_end = w.data.size() / 2
	return w
