class_name Webcam
extends Node3D
## The camera over a computer's screen. It films what is really in front of it, and what there was to
## see decides what the video is called and what it earns.

const MOST := 60.0  ## seconds in a video
const LEAST := 3.0

var computer: Laptop
var eye: FilmEye
var recording: bool:
	get: return eye.recording
var seconds: float:
	get: return eye.seconds
var watched: bool:  ## the Camera program is on the screen
	set(on): eye.watched = on

var _hole: Node3D
var _red: MeshInstance3D


func _ready() -> void:
	_hole = computer.find_child("eye", true, false)
	_red = computer.find_child("red", true, false)
	eye = FilmEye.new(Vector2i(320, 180) * lens(), 62.0)
	eye.main = computer.desk.main
	eye.body = computer
	eye.where = _aim
	add_child(eye)


func lens() -> float:
	return Goods.MACHINES[computer.model].lens


func texture() -> Texture2D:
	return eye.texture()


func start() -> void:
	eye.start()


func _process(_delta: float) -> void:
	_red.material_override.emission_energy_multiplier = 4.0 if recording else 0.0
	if recording and seconds >= MOST:
		stop()


## The hole looks along its own +z, a camera along its -z.
func _aim() -> Transform3D:
	var t := _hole.global_transform.orthonormalized()
	return Transform3D(t.basis * Basis(Vector3.UP, PI), t.origin)


## Ends the video and keeps it, unless there is nothing much on it.
func stop() -> Dictionary:
	var f := eye.stop()
	var main: Node = eye.main
	if f.seconds < LEAST:
		Film.throw_away(f.id)
		main.toast("That video was too short to keep.")
		return {}
	var video := Channel.add_video(main.bank, f, lens())
	if not computer.in_use:
		main.toast("The %s has finished recording: \"%s\". Upload it on TinkerTube." % [computer.title, video.title])
	return video
