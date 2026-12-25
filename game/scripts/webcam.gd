class_name Webcam
extends Node3D
## The camera over a computer's screen. It films what is really in front of it, and remembers what
## there was to see: that decides what the video is called and what it earns.

signal saved(video: Dictionary)

const MOST := 60.0  ## seconds in a video
const LEAST := 3.0
## Dollars that seeing something adds to a video.
const POINTS := {
	"launch": 3.0, "motor": 2.0, "stages": 2.0, "smoke": 1.5, "parachute": 1.0, "display": 0.6, "lights": 0.5, "motion": 0.5, "mining": 0.4, "me": 0.4, "board": 0.3,
}
const TITLES := {
	"launch": "Water rocket launch", "motor": "Rocket motor launch", "stages": "One rocket on top of another", "smoke": "I let the magic smoke out", "parachute": "It floated down", "display": "My own display works",
	"lights": "Blinking lights", "motion": "It moves", "mining": "My mining setup", "me": "Hello from my garage", "board": "This board runs my code", "garage": "My garage, uncut",
}

var computer: Laptop
var recording := false
var watched := false  ## the Camera program is on the screen
var seconds := 0.0
var seen := {}

var _view := SubViewport.new()
var _cam := Camera3D.new()
var _eye: Node3D
var _red: MeshInstance3D
var _picture: Image
var _snap := 0
var _tick := 0.0
var _look := 0.0
var _rocket := -9.0  ## the second at which the rocket was last in the picture
var _angles := {}  ## servos, to see them move


func _ready() -> void:
	_eye = computer.find_child("eye", true, false)
	_red = computer.find_child("red", true, false)
	_view.size = Vector2i(320, 180) * lens()
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_cam.fov = 62.0
	_cam.near = 0.03
	_cam.far = 900.0
	_view.add_child(_cam)
	_cam.make_current()


func lens() -> float:
	return Goods.MACHINES[computer.model].lens


func texture() -> Texture2D:
	return _view.get_texture()


func start() -> void:
	recording = true
	seconds = 0.0
	seen = {}
	_rocket = -9.0
	_picture = null
	_snap = 2


func _process(delta: float) -> void:
	_red.material_override.emission_energy_multiplier = 4.0 if recording else 0.0
	if not recording and not watched:
		return
	_cam.global_transform = _aim()
	_tick += delta
	if _tick > 0.07:  # a webcam doesn't manage more than this
		_tick = 0.0
		if _snap == 1:
			_picture = _shoot()
		_snap = maxi(_snap - 1, 0)
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	if recording:
		seconds += delta
		_look -= delta
		if _look < 0.0:
			_look = 0.2
			_watch()
		if seconds >= MOST:
			stop()


## The eye looks along its own +z, a camera along its -z.
func _aim() -> Transform3D:
	var t := _eye.global_transform.orthonormalized()
	return Transform3D(t.basis * Basis(Vector3.UP, PI), t.origin)


func _shoot() -> Image:
	if DisplayServer.get_name() == "headless":
		return null
	return _view.get_texture().get_image()


## True when a point is in the picture, near enough, and nothing stands in front of it.
func sees(p: Vector3, reach: float, body: Object = null) -> bool:
	var from := _cam.global_position
	if from.distance_to(p) > reach or not _cam.is_position_in_frustum(p):
		return false
	var q := PhysicsRayQueryParameters3D.create(from, p, 1, [computer.get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit.is_empty() or hit.collider == body or hit.position.distance_to(p) < 0.12


func _note(what: String) -> void:
	if not seen.has(what):
		if POINTS[what] > _best():
			_snap = 2  # the best moment so far makes the picture
		seen[what] = POINTS[what]


func _best() -> float:
	return seen.values().max() if seen else 0.0


func _watch() -> void:
	var main: Node = computer.desk.main
	var r: RocketNode = main.rocket
	if sees(r.global_position + r.global_basis.y * 0.3, 250.0, r):
		_rocket = seconds
		if r.flying and r.sim.chute_open():
			_note("parachute")
	if r.flying and seconds - _rocket < 1.0:  # it leaves the picture faster than a look around takes
		_note("launch")
		if r.last_flight.motors:
			_note("motor")
		if r.last_flight.stages > 1:
			_note("stages")
	if sees(main.player.global_position + Vector3(0, 1.45, 0), 9.0):
		_note("me")
	for m in main.miners:
		if m.mining and sees(m.global_position + Vector3(0, 0.1, 0), 6.0, m):
			_note("mining")
	for b in main.boards:
		if not sees(b.global_position + Vector3(0, 0.02, 0), 3.0, b):
			continue
		if Game.smoke(b.global_position) > 300.0:
			_note("smoke")
		for d in b.parts:
			var l: Dictionary = b.looks.get(d.id, {})
			if l.is_empty() or l.broken:
				continue
			match d.kind:
				"led", "rgbled", "seg7", "ws2812":
					if l.level > 0.02 or Array(l.get("frame", PackedByteArray())).any(func(v): return v > 20):
						_note("lights")
				"oled", "lcd1602":
					if l.powered and not l.get("frame", PackedByteArray()).is_empty():
						_note("display")
				"motor":
					if absf(l.level) > 3.0:
						_note("motion")
				"servo":
					if absf(l.level - _angles.get(d.id, l.level)) > 8.0:
						_note("motion")
					_angles[d.id] = l.level
			if Parts.INFO[d.kind].get("chip", false) and l.powered:
				_note("board")


## Ends the video and keeps it, unless there is nothing much on it.
func stop() -> Dictionary:
	recording = false
	var main: Node = computer.desk.main
	if seconds < LEAST:
		main.toast("That video was too short to keep.")
		return {}
	var subject := "garage"
	for what in seen:
		if POINTS[what] > POINTS.get(subject, 0.0):
			subject = what
	var bank: Bank = main.bank
	var again := bank.videos.filter(func(v): return v.subject == subject).size()
	var video := {
		"id": "%d-%d" % [Time.get_unix_time_from_system(), bank.videos.size()], "title": TITLES[subject] + (", part %d" % (again + 1) if again else ""),
		"subject": subject, "seconds": snappedf(seconds, 0.1), "seen": seen.duplicate(), "lens": lens(), "earned": 0.0, "views": 0,
	}
	if _picture:
		_picture.save_jpg(picture_file(video), 0.85)
	bank.videos.append(video)
	bank.changed.emit()
	saved.emit(video)
	if not computer.in_use:
		main.toast("The %s has finished recording: \"%s\". Upload it on TinkerTube." % [computer.title, video.title])
	return video


static func picture_file(video: Dictionary) -> String:
	return Paths.videos().path_join(video.id + ".jpg")


static var _pictures := {}


## The picture that stands for a video, or null.
static func picture(video: Dictionary) -> Texture2D:
	if not _pictures.has(video.id):
		var file := picture_file(video)
		var img := Image.load_from_file(file) if FileAccess.file_exists(file) else null
		_pictures[video.id] = ImageTexture.create_from_image(img) if img else null
	return _pictures[video.id]
