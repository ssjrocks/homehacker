class_name FilmCam
extends Carryable
## A camera to put down anywhere, or to strap to something: a rocket, a table, a board, whatever can be
## carried or moves by itself. It records on its own card and battery, and a hard enough blow breaks it,
## but not the card. It looks along its -z, and stands on y = 0.

const TILT := 0.13  ## radians a notch of the mouse wheel
const HOLD := {"cam_phone": Vector3(0.0, -0.1, -0.24), "cam_action": Vector3(0.0, -0.052, -0.13), "cam_stick": Vector3(0.12, -1.42, -0.5)}
const CARD_EMPTY := 3.0  ## seconds: shorter films aren't kept

var main: Node
var model := "cam_action"
var battery := 1.0
var broken := false
var films: Array = []  ## names of the films on its card, oldest first
var host: Node3D  ## what it is strapped to, or null
var fixed := false  ## strapped on: stays true when the thing is gone, until the camera notices
var seat := Transform3D.IDENTITY  ## and where on it
var tilt := 0.0
var eye: FilmEye
var plugged: Laptop  ## the computer it lies next to
var fed := false  ## it charges on the flying club's table

var _hit := Vector3.ZERO  ## where it was strapped on, which way is out there and which way along, in the host's own space
var _out := Vector3.UP
var _along := Vector3.FORWARD
var _way := 0  ## which of the ways it can look
var _yaw := 0.0
var _head := Node3D.new()  ## what tilts
var _lens: Node3D
var _red: StandardMaterial3D
var _screen: MeshInstance3D
var _says: Label3D
var _live := StandardMaterial3D.new()
var _was := Vector3.INF  ## for noticing blows
var _speed := Vector3.ZERO
var _calm := 0


func _init(which := "cam_action") -> void:
	super()
	model = which
	var m := facts()
	title = m.name.to_lower()
	mass = m.mass
	hold_offset = HOLD[model]
	hold_turn = Vector3.ZERO
	process_priority = 10  # after whatever it is strapped to has moved
	process_physics_priority = 10


func _ready() -> void:
	add_to_group("film_cams")
	add_child(_head)
	for s in build(self, _head, model):
		add_shape(s[0], s[1])
	_lens = find_child("lens", true, false)
	_screen = find_child("glass", true, false)
	_red = find_child("red", true, false).material_override
	eye = FilmEye.new(Vector2i(480, 270), facts().view)
	eye.main = main
	eye.body = self
	eye.where = func(): return _lens.global_transform.orthonormalized()
	eye.riding = func(): return _ridden()
	add_child(eye)
	_live.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_live.disable_fog = true
	_live.albedo_texture = eye.texture()
	_says = MeshKit.label(_screen, "", Vector3(0, 0, 0.0006), 1000.0 * _screen.mesh.size.y * 0.3, Color.WHITE, Vector3.ZERO)
	_says.position.y = -_screen.mesh.size.y * 0.33
	_says.outline_size = 14


func facts() -> Dictionary:
	return Goods.CAMERAS[model]


## What there is to know about it, in a few words.
func state() -> String:
	if broken:
		return "broken"
	var charge := ", battery %d %%" % roundi(battery * 100.0) if battery < 0.3 else ""
	return ("recording %s" % FilmView.clock(eye.seconds) if eye.recording else "room for %s" % FilmView.clock(room())) + charge


# ---- its buttons

func use_hint() -> String:
	return "fit a new lens (%s)" % Bank.dollars(mending()) if broken else "stop recording" if eye.recording else "record"


func use(_main: Node) -> void:
	if broken:
		_mend()
	elif eye.recording:
		stop()
	else:
		record()


## What a new lens costs.
func mending() -> float:
	return snappedf(facts().price * 0.4, 0.5)


func _mend() -> void:
	if main.bank.spend(mending(), "new lens"):
		broken = false
		Sounds.play("click", global_position)
		main.toast("As good as new.")
	else:
		main.toast("A new lens costs %s." % Bank.dollars(mending()))


## Seconds of film on the card.
func used() -> float:
	var sum := 0.0
	for id in films:
		var f := Film.find(id)
		sum += f.seconds if f else 0.0
	return sum


func room() -> float:
	return facts().film * 60.0 - used()


func record() -> void:
	if battery <= 0.01:
		main.toast("The %s has a flat battery. It charges next to a computer." % title)
	elif room() < CARD_EMPTY:
		main.toast("The card of the %s is full. Put it next to a computer to copy its films." % title)
	else:
		eye.start()
		Sounds.play("click", global_position, -10.0, 1.4)


func stop() -> void:
	if not eye.recording:
		return
	var f := eye.stop()
	if f.seconds < CARD_EMPTY:
		Film.throw_away(f.id)
		main.toast("That film was too short to keep.")
	else:
		films.append(f.id)
	Sounds.play("click", global_position, -10.0, 1.1)


# ---- strapping it on

## The thing it moves with: what it is strapped to, or the rocket that carries that.
func _ridden() -> Node3D:
	if not is_instance_valid(host):
		return null
	if host is ProtoBoard and host.get_parent() != main:
		for r in main.rockets:
			if r.board == host:
				return r
	return host


## Straps it to a thing at a point of its surface. `ahead` is where the player looks.
func strap(to: Node3D, at: Vector3, out: Vector3, ahead: Vector3) -> void:
	held = false
	_point(0.0)
	host = to
	fixed = true
	freeze = true
	if to is ProtoBoard:  # on its top, also when the player points at its edge
		out = to.global_basis.y.normalized()
		var on: Vector3 = to.to_local(at)
		at = to.to_global(Vector3(on.x, 0.02, on.z))
	var home := to.global_transform.affine_inverse()
	_hit = home * at
	_out = (home.basis * out).normalized()
	# Along the thing: down a rocket or a wall, and away from the player on something flat.
	var along := -to.global_basis.y if to is RocketNode or to is SpentStage else Vector3.DOWN
	if absf(along.normalized().dot(out)) > 0.8:
		along = ahead
	_along = (home.basis * (along - out * along.dot(out))).normalized()
	_way = 0 if to is RocketNode or to is SpentStage or absf(out.y) > 0.8 else 1  # out into the open, on a wall
	tilt = 2.0 * TILT if to is RocketNode or to is SpentStage else 0.0  # or the rocket fills half the picture
	_head.rotation.x = 0.0
	_sit()
	_be_seen()
	placed.emit()


## Works out how it sits, touching the surface with whatever is lowest.
func _sit() -> void:
	var look: Vector3 = [_along, _out, -_along][_way]
	var up := _out if _way != 1 else -_along
	var turned := Basis.looking_at(look, up) * Basis(Vector3.RIGHT, tilt)
	var box: AABB = body_box()
	var half: Vector3 = (turned.transposed() * _out).abs() * box.size / 2.0
	seat = Transform3D(turned, _hit + _out * (half.x + half.y + half.z + 0.001) - turned * box.get_center())
	_follow()


func body_box() -> AABB:
	var s: Vector3 = facts().size
	return AABB(Vector3(-s.x / 2, 0, -s.z / 2), s)


func _follow() -> void:
	global_transform = host.global_transform.orthonormalized() * seat


## R turns it to look another way, the wheel tilts it.
func turn() -> void:
	if fixed:
		_way = (_way + 1) % 3
		_sit()
	elif held:
		_point(0.0 if _yaw else PI)
	else:
		rotate_y(PI / 4)
	Sounds.play("tap", global_position, -20.0, 1.4)


## In the hand: ahead, or at arm's length and looking back, to film oneself.
func _point(yaw: float) -> void:
	_yaw = yaw
	hold_turn.y = rad_to_deg(yaw)
	hold_offset = HOLD[model] + (Vector3(0, 0, minf(-0.45 - HOLD[model].z, 0.0)) if yaw else Vector3.ZERO)


func nod(up: float) -> void:
	tilt = clampf(tilt + up * TILT, -1.2, 1.3)
	if fixed:
		_sit()
	else:
		_head.rotation.x = tilt


func loosen() -> void:
	if fixed:
		host = null
		fixed = false
		tilt = 0.0


func can_carry() -> bool:
	var on := _ridden()
	return not (on is RocketNode and on.flying or on is SpentStage and on.sim)


func pick_up() -> void:
	loosen()
	_was = Vector3.INF
	super()


func put_down(at: Vector3, yaw: float) -> void:
	super(at, yaw + _yaw)
	_point(0.0)


## What it weighs and how it stands in the wind on a thing whose long way is y: for a rocket's flight.
func load_on(r: Node3D) -> Dictionary:
	var at: Transform3D = r.global_transform.affine_inverse() * global_transform
	var middle := at * body_box().get_center()
	var s: Vector3 = facts().size
	var side := (at.basis.orthonormalized().transposed() * Vector3.UP).abs()
	return {"mass": mass, "y": middle.y, "x": middle.x, "z": middle.z, "area": side.x * s.y * s.z + side.y * s.x * s.z + side.z * s.x * s.y}


# ---- what happens to it

## A push in g, from a launch or a landing.
func shake(g: float) -> void:
	if broken or g < facts().takes:
		return
	if eye.recording:
		eye.note("crash")
		stop()
	broken = true
	Sounds.play("rip", global_position, -4.0, 1.6)
	main.toast("The %s didn't survive that: %d g. The film is safe on its card, so take it to a computer." % [title, roundi(g)], 9.0)


## What stopping from this speed feels like, for something that gives way by a few centimetres.
static func blow(speed: float) -> float:
	return speed * speed / (2.0 * 0.06) / 9.81


func _physics_process(delta: float) -> void:
	if fixed and not is_instance_valid(host):
		loosen()
		let_go(Vector3.ZERO)
	if fixed:
		_follow()
		_be_seen()
	_feel(delta)


## One can point at it, except while it is in the player's hands with the thing, or flies.
func _be_seen() -> void:
	var on := _ridden()
	collision_layer = 0 if on is Carryable and on.held or not can_carry() or on != host else 2


## Notices when it stops all at once. Rockets tell by themselves how they landed.
func _feel(delta: float) -> void:
	var now := (global_position - _was) / delta if _was.is_finite() else Vector3.ZERO
	_was = global_position
	var on := _ridden()
	if held or on is Carryable and on.held or on is RocketNode or not now.is_finite():
		_calm = 0
	elif _calm > 5 and (_speed - now).length() > maxf(_speed.length() * 0.4, 2.5):
		shake(blow(_speed.length()))
		_calm = 0
	else:
		_calm = _calm + 1 if (_speed - now).length() < 2.0 else 0
	_speed = now


## A rocket it was on has come down, or a lower stage has let go of it.
func came_down(r: RocketNode) -> void:
	if _ridden() == r:
		var speed: float = r.last_flight.speed
		if eye.recording and speed > 12.0:
			eye.note("crash")
		shake(maxf(blow(speed), r.last_flight.peak_g))


func dropped(from: RocketNode, old: SpentStage) -> void:
	if host != from:
		return
	var seam: float = Rocketry.BODIES[old.stage.body].length
	if _hit.y < seam:
		host = old
	else:
		_hit.y -= seam
	_sit()


func _process(delta: float) -> void:
	if fixed and is_instance_valid(host):
		_follow()
	if eye.recording:
		battery = maxf(battery - delta / (facts().battery * 60.0), 0.0)
		var why := "its battery is flat" if battery <= 0.0 else "its card is full" if eye.seconds >= room() else ""
		if why:
			stop()
			main.toast("The %s has stopped recording: %s." % [title, why], 7.0)
	_show()


## The little screen at its back shows what it sees, while somebody can look at it.
func _show() -> void:
	var near: bool = not broken and (held or main.player.target == self or main.player.cam.global_position.distance_to(global_position) < 1.2)
	eye.watched = near
	eye.hides_player = held and _yaw == 0.0
	_red.emission_energy_multiplier = 4.0 if eye.recording and fmod(eye.seconds, 1.0) < 0.6 else 0.0
	_screen.material_override = _live if near else MeshKit.mat(Color(0.02, 0.022, 0.026), 0.15)
	_says.visible = near or broken
	if _says.visible:
		_says.text = "broken" if broken else "REC " + FilmView.clock(eye.seconds) if eye.recording else FilmView.clock(room()) + " free"
		_says.modulate = Color(1.0, 0.45, 0.35) if eye.recording or broken else Color.WHITE


# ---- its looks

## Builds it, with the parts that tilt under `head`. Returns its solid boxes, as [size, middle].
static func build(n: Node3D, head: Node3D, which: String) -> Array:
	var s: Vector3 = Goods.CAMERAS[which].size
	var dark := MeshKit.mat(Color(0.05, 0.053, 0.06), 0.45)
	var glass := MeshKit.mat(Color(0.01, 0.01, 0.02), 0.05)
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.25, 0.03, 0.02)
	red.emission_enabled = true
	red.emission = Color(1.0, 0.06, 0.02)
	red.emission_energy_multiplier = 0.0
	var screen := Vector2(0.0, 0.0)
	var back := Vector3(0, s.y / 2, s.z / 2 + 0.0006)
	var at := Vector3(0, s.y / 2, -s.z / 2)
	match which:
		"cam_phone":
			screen = Vector2(0.118, 0.0664)
			MeshKit.box(head, s, MeshKit.mat(Color(0.13, 0.19, 0.30), 0.3, 0.3), Vector3(0, s.y / 2, 0))
			MeshKit.box(head, Vector3(s.x - 0.004, s.y - 0.003, 0.0005), dark, back - Vector3(0, 0, 0.0005))
			at = Vector3(-0.052, 0.054, -s.z / 2)
			MeshKit.box(head, Vector3(0.026, 0.026, 0.0016), dark, at)
			# Two pegs, or it wouldn't stand.
			for x in [-1, 1]:
				MeshKit.box(head, Vector3(0.012, 0.012, 0.042), MeshKit.mat(Color(0.72, 0.55, 0.34), 0.8), Vector3(x * 0.045, 0.006, 0))
			for i in 4:  # cracks
				MeshKit.box(head, Vector3(0.0004, 0.03 - i * 0.004, 0.0002), MeshKit.mat(Color(0.8, 0.85, 0.9, 0.5), 0.2), Vector3(0.052 - i * 0.006, 0.055 + i * 0.002, back.z + 0.0004), Vector3(0, 0, -50 + i * 34))
		"cam_action":
			screen = Vector2(0.0196, 0.0110)
			MeshKit.box(head, s, dark, Vector3(0, s.y / 2, 0))
			MeshKit.box(head, Vector3(s.x + 0.0012, s.y * 0.5, s.z * 0.5), MeshKit.mat(Color(0.92, 0.42, 0.06), 0.45), Vector3(0, s.y / 2, 0.004))
			MeshKit.cyl(head, 0.0095, 0.004, dark, at + Vector3(0, 0, -0.001), Vector3(90, 0, 0))
			at.z -= 0.003
		"cam_stick":
			screen = Vector2(0.075, 0.0422)
			at = Vector3(0, 0.025, -0.027)
			back = Vector3(0, 0.025, 0.0262)
			MeshKit.box(head, s, dark, Vector3(0, 0.025, 0))
			MeshKit.cyl(n, 0.012, 1.25, MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 1.0, "along_x": false}), Vector3(0, 0.645, 0))
			MeshKit.cyl(n, 0.16, 0.02, MeshKit.mat(Color(0.30, 0.31, 0.33), 0.5, 0.4), Vector3(0, 0.01, 0))
			MeshKit.box(n, Vector3(0.07, 0.14, 0.024), MeshKit.mat(Color(0.85, 0.86, 0.88), 0.4), Vector3(0, 1.0, 0.024))
			MeshKit.add(n, MeshKit.tube(MeshKit.arch(Vector3(0, 1.07, 0.024), Vector3(0, 1.27, 0.02), 0.03), 0.002), dark)
	if head.get_parent() == n and which == "cam_stick":
		head.position.y = 1.27
	MeshKit.cyl(head, minf(s.y * 0.26, 0.009), 0.002, glass, at + Vector3(0, 0, -0.0012), Vector3(90, 0, 0), -1, 20)
	var lens := Node3D.new()
	lens.name = "lens"
	lens.position = at + Vector3(0, 0, -0.004)
	head.add_child(lens)
	MeshKit.ball(head, 0.0016, red, Vector3(s.x * 0.36, s.y * 0.86, -s.z / 2 - 0.0004)).name = "red"
	var q := QuadMesh.new()
	q.size = screen
	var g := MeshKit.add(head, q, MeshKit.mat(Color(0.02, 0.022, 0.026), 0.15), back + Vector3(0, 0, 0.0002))
	g.name = "glass"
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if which == "cam_stick":
		return [[Vector3(0.05, 1.27, 0.05), Vector3(0, 0.635, 0)], [Vector3(0.3, 0.02, 0.3), Vector3(0, 0.01, 0)], [Vector3(0.09, 0.05, 0.05), Vector3(0, 1.295, 0)]]
	return [[s.max(Vector3(0.03, 0.03, 0.03)), Vector3(0, maxf(s.y, 0.03) / 2, 0)]]


# ---- saving

func to_save() -> Dictionary:
	return {"model": model, "battery": snappedf(battery, 0.001), "broken": broken, "films": films.duplicate(), "tilt": tilt, "way": _way,
		"hit": _three(_hit), "out": _three(_out), "along": _three(_along)}


static func _three(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func _vector(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


## `on` is what it was strapped to, or null.
func from_save(d: Dictionary, on: Node3D) -> void:
	battery = d.get("battery", 1.0)
	broken = d.get("broken", false)
	films = d.get("films", []).filter(func(id): return Film.find(id) != null)
	tilt = d.get("tilt", 0.0)
	if on:
		host = on
		fixed = true
		_way = int(d.get("way", 0))
		_hit = _vector(d.hit)
		_out = _vector(d.out)
		_along = _vector(d.along)
		_sit()
		_be_seen()
	else:
		_head.rotation.x = tilt
