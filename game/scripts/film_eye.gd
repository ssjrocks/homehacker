class_name FilmEye
extends Node
## What the webcams and the cameras for strapping on have in common: it draws the world a second time,
## from where the camera is, keeps the pictures as a film, and notices what there is to see.
##
## Drawing twice costs time, so a camera only draws while it records or somebody looks at its picture,
## a few times a second, and never two cameras in the same frame of the game.

const FPS := 12.0
const LOOK := 0.2  ## seconds between two looks at what is there

static var _last := -1  ## the frame of the game in which a camera drew last

var main: Node
var body: CollisionObject3D  ## what it sits in, which never blocks its view
var where: Callable  ## gives the place of the lens; it looks along -z
var riding: Callable  ## gives the thing it is strapped to, or null
var hides_player := false  ## in the hand, looking ahead: the holder's chest isn't in the way
var recording := false
var watched := false  ## somebody looks at its picture
var film: Film
var seconds := 0.0
var speed := 0.0  ## metres a second

var _view := SubViewport.new()
var _cam := Camera3D.new()
var _wait := 0.0
var _look := 0.0
var _start := 0.0  ## how high it was when it began to record
var _was := Vector3.INF
var _rocket := -9.0  ## the second at which a rocket was last in the picture
var _angles := {}  ## servos, to see them move
var _before := {}  ## and marbles and catapults


func _init(size := Vector2i(480, 270), fov := 62.0) -> void:
	_view.size = size
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_view.mesh_lod_threshold = 3.0
	_cam.fov = fov
	_cam.near = 0.01
	_cam.far = 900.0


func _ready() -> void:
	add_child(_view)
	_view.add_child(_cam)
	_cam.make_current()
	# Without the finest shadows and the glow, which a small picture doesn't show anyway.
	var plain: Environment = main.world.env.duplicate()
	plain.ssao_enabled = false
	plain.glow_enabled = false
	_cam.environment = plain


func texture() -> Texture2D:
	return _view.get_texture()


func start() -> void:
	film = Film.make()
	recording = true
	seconds = 0.0
	_look = 0.0
	_was = Vector3.INF
	_rocket = -9.0
	_angles.clear()
	_before.clear()
	_cam.global_transform = where.call()
	_start = _cam.global_position.y


func stop() -> Film:
	recording = false
	film.finish(seconds)
	var f := film
	film = null
	return f


func _process(delta: float) -> void:
	if not recording and not watched:
		return
	_cam.global_transform = where.call()
	_cam.cull_mask = Player.SELF_HIDDEN if hides_player else 0xFFFFF
	_wait -= delta
	if _wait <= 0.0 and Engine.get_process_frames() != _last and DisplayServer.get_name() != "headless":
		_last = Engine.get_process_frames()
		_wait = maxf(_wait + 1.0 / FPS, 0.0)
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
		if recording:
			_shoot(film, seconds)
	if not recording:
		return
	seconds += delta
	_look -= delta
	if _look <= 0.0:
		_look = LOOK
		_watch()


## Fetches the picture from the graphics card once it is drawn, without making the game wait for it.
func _shoot(to: Film, at: float) -> void:
	await RenderingServer.frame_post_draw
	var size := _view.size
	var rd := RenderingServer.get_rendering_device()
	if rd == null:
		to.add_picture(_plain(_view.get_texture().get_image()), size, at)
		return
	rd.texture_get_data_async(RenderingServer.texture_get_rd_texture(_view.get_texture().get_rid()), 0, func(raw: PackedByteArray):
		if not to.done and is_inside_tree():
			to.add_picture(raw, size, at))


static func _plain(img: Image) -> PackedByteArray:
	img.convert(Image.FORMAT_RGBA8)
	return img.get_data()


# ---- what there is to see

## True when a point is in the picture, near enough, and nothing stands in front of it.
func sees(p: Vector3, reach: float, thing: Object = null) -> bool:
	var from := _cam.global_position
	if from.distance_to(p) > reach or not _cam.is_position_in_frustum(p):
		return false
	var mine: Array[RID] = [body.get_rid()]
	var host: Variant = riding.call() if riding else null
	if host is CollisionObject3D:
		mine.append(host.get_rid())
	var q := PhysicsRayQueryParameters3D.create(from, p, 1, mine)
	var hit := body.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.collider == thing or hit.position.distance_to(p) < 0.12


## How much of the picture's height something of this size takes, 0 when it isn't in there.
func fills(p: Vector3, size: float) -> float:
	return size / (2.0 * _cam.global_position.distance_to(p) * tan(deg_to_rad(_cam.fov) / 2)) if sees(p, 50.0) else 0.0


func note(what: String) -> void:
	film.note(what, seconds)


func _watch() -> void:
	var at := _cam.global_position
	speed = at.distance_to(_was) / LOOK if _was.is_finite() else 0.0
	_was = at
	var host: Variant = riding.call() if riding else null
	var carried: bool = body.get("held") or host is Carryable and host.held
	film.note_move(seconds, maxf(at.y - _start, 0.0), 0.0 if carried else speed)
	if host is RocketNode and host.flying:
		note("onboard")
		_note_flight(host)
		if host.sim.chute_open():
			note("parachute")
	elif host is SpentStage and host.sim:
		note("onboard")
		note("stages")
	elif host and speed > 2.5 and not carried and not (host is RocketNode or host is SpentStage):  # not the last hop of a landing
		note("ride")
	for r in main.rockets:
		if r == host:
			continue
		if sees(r.global_position + r.global_basis.y * 0.3, 250.0, r):
			_rocket = seconds
			if r.flying and r.sim.chute_open():
				note("parachute")
		if r.flying and seconds - _rocket < 1.0:  # it leaves the picture faster than a look around takes
			note("launch")
			_note_flight(r)
	if sees(main.player.global_position + Vector3(0, 1.45, 0), 9.0, main.player):
		note("me")
	for a in main.addons:
		if a is Arena and a.fight and a.fight.going() and a.fight.them.any(func(f): return is_instance_valid(f) and (f == host or sees(f.global_position + Vector3(0, 0.03, 0), 9.0, f))):
			note("fight")
	if Game.creatures.any(func(c): return c.visible and fills(c.global_position + Vector3(0, 0.2, 0), 0.3) > 0.1):
		note("cat")
	for a in main.addons:
		if a is Contraptions:
			for what in a.on_film(sees, _before):
				note(what)
	for m in main.miners:
		if m.mining and sees(m.global_position + Vector3(0, 0.1, 0), 6.0, m):
			note("mining")
	for b in main.boards:
		if sees(b.global_position + Vector3(0, 0.02, 0), 3.0, b):
			_watch_board(b)


func _note_flight(r: RocketNode) -> void:
	if r.last_flight.motors:
		note("motor")
	if r.last_flight.stages > 1:
		note("stages")


func _watch_board(b: ProtoBoard) -> void:
	if Game.smoke(b.global_position) > 300.0:
		note("smoke")
	for d in b.parts:
		var l: Dictionary = b.looks.get(d.id, {})
		if l.is_empty() or l.broken:
			continue
		match d.kind:
			"led", "rgbled", "seg7", "ws2812":
				if l.level > 0.02 or Array(l.get("frame", PackedByteArray())).any(func(v): return v > 20):
					note("lights")
			"oled", "lcd1602":
				if l.powered and not l.get("frame", PackedByteArray()).is_empty():
					note("display")
			"motor":
				if absf(l.level) > 3.0:
					note("motion")
			"servo":
				if absf(l.level - _angles.get(d.id, l.level)) > 8.0:
					note("motion")
				_angles[d.id] = l.level
		if Parts.INFO[d.kind].get("chip", false) and l.powered:
			note("board")
