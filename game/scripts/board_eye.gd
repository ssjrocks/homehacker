class_name BoardEye
extends FilmEye
## What the camera of a board sees, as the pictures its sketch has asked for.

const RATE := 10.0  ## pictures a second
const MOST := Vector2(800, 600)  ## larger ones are drawn this size and enlarged

var wish: PackedInt32Array  ## width, height, 1 for JPEG files, mirrored, upside down
var board: ProtoBoard
var id := 0
var lens: Node3D
var pictures := 0
var last := PackedByteArray()

var _due := 0.0
var _packing := false
var _task := -1
var _closing := false


func _init(wish_: PackedInt32Array) -> void:
	wish = wish_
	super(_size(wish), 52.0)


## Goes away once the picture it is working on is done.
func close() -> void:
	_closing = true


func _process(delta: float) -> void:
	if _closing and not _packing:
		queue_free()
		return
	_due -= delta
	if _due > 0.0 or _packing or Engine.get_process_frames() == _last or not is_instance_valid(lens):
		return
	_due = maxf(_due + 1.0 / RATE, 0.0)
	_packing = true
	_cam.global_transform = lens.global_transform.orthonormalized().translated_local(Vector3(0, 0, -0.005))
	# In a rocket it looks through a hole in the clear nose: sunlight on plastic this close is only a pattern of dots.
	var r: RocketNode = main.rocket
	var inside: bool = r != null and r.board != null and r.board == board
	_cam.near = hole(r.design) if inside else 0.01
	if DisplayServer.get_name() == "headless":  # nothing can be drawn: a plain picture
		var plain := Image.create_empty(_view.size.x, _view.size.y, false, Image.FORMAT_RGBA8)
		plain.fill(Color(0.35, 0.55, 0.8))
		_pack(plain.get_data())
		return
	_last = Engine.get_process_frames()
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	await RenderingServer.frame_post_draw
	var rd := RenderingServer.get_rendering_device()
	if rd == null:
		_pack(_plain(_view.get_texture().get_image()))
	else:
		rd.texture_get_data_async(RenderingServer.texture_get_rd_texture(_view.get_texture().get_rid()), 0, _pack)


## How far a lens in the nose of a rocket has to look to be outside, in metres.
static func hole(design: Dictionary) -> float:
	var wide: float = Rocketry.BODIES[design.stages[-1].body].wide
	for k in ["bay_part", "nose_part"]:
		if design[k]:  # a printed one can be wider than the bottle below it
			wide = maxf(wide, Prints.mesh(RocketPrints.made(design[k]).mesh).get_aabb().size.x / 1000.0)
	return wide / 2 + 0.012


## Turning it into a file takes a moment, so that happens on the side.
func _pack(raw: PackedByteArray) -> void:
	if not is_inside_tree():
		return
	_task = WorkerThreadPool.add_task(_work.bind(raw, wish), false, "board camera")


func _work(raw: PackedByteArray, want: PackedInt32Array) -> void:
	_done.call_deferred(make(raw, _size(want), want))


## The job on the side must not outlive what it works for: that ends in a crash when the game closes.
func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


static func _size(want: PackedInt32Array) -> Vector2i:
	var size := Vector2(want[0], want[1])
	return Vector2i(size * minf(1.0, minf(MOST.x / size.x, MOST.y / size.y)))


static func make(raw: PackedByteArray, size: Vector2i, want: PackedInt32Array) -> PackedByteArray:
	var img := Image.create_from_data(size.x, size.y, false, Image.FORMAT_RGBA8, raw)
	img.convert(Image.FORMAT_RGB8)
	if size != Vector2i(want[0], want[1]):
		img.resize(want[0], want[1], Image.INTERPOLATE_BILINEAR)
	if want[3]:
		img.flip_x()
	if want[4]:
		img.flip_y()
	if want[2] != 1:
		return img.get_data()
	# The driver keeps a fifth of a byte for every point. What doesn't fit gets lost.
	var quality := 0.65
	var jpg := img.save_jpg_to_buffer(quality)
	while jpg.size() > want[0] * want[1] / 5.5 and quality > 0.15:
		quality -= 0.12
		jpg = img.save_jpg_to_buffer(quality)
	return jpg


func _done(data: PackedByteArray) -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	_packing = false
	pictures += 1
	last = data
	if not _closing and is_instance_valid(board) and board.sim:
		board.sim.show_camera(id, wish, data)
