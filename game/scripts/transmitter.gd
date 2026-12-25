class_name Transmitter
extends Carryable
## The box with two sticks that steers whatever has a receiver. Switched on, the player stands still, the
## keys move its sticks, and the eyes follow what drives. The left hand's stick goes up and down and sticks
## where it is left only on things that fly.

const REACH := 400.0
const EASE := {"steer": 0.10, "gas": 0.22}  ## seconds a stick takes to follow a key

var on := false
var sticks := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]  ## the channels, from -1 to 1
var board: ProtoBoard  ## with the receiver that it steers
var receiver := 0

var _by: Vehicles
var _eye := Camera3D.new()
var _knobs := []
var _box: Control
var _layer: CanvasLayer
var _full := false
var _seen := Vector3.INF


func _init() -> void:
	super()
	title = "transmitter"
	mass = 0.45
	hold_offset = Vector3(0, -0.24, -0.42)
	hold_turn = Vector3(35, 0, 0)
	add_shape(Vector3(0.18, 0.05, 0.14), Vector3(0, 0.025, 0))
	_build()


func _build() -> void:
	const MM := 0.001
	var dark := MeshKit.mat(Color(0.1, 0.105, 0.12), 0.5)
	MeshKit.slab(self, Vector3(178, 40, 130) * MM, 14 * MM, dark, Vector3.ZERO)
	MeshKit.slab(self, Vector3(150, 3, 100) * MM, 8 * MM, MeshKit.mat(Color(0.19, 0.2, 0.225), 0.4), Vector3(0, 39, 0) * MM)
	for x in [-1, 1]:
		MeshKit.cyl(self, 21 * MM, 2 * MM, MeshKit.mat(Color(0.03, 0.03, 0.035), 0.6), Vector3(x * 46, 42.5, -8) * MM)
		var k := Node3D.new()
		k.position = Vector3(x * 46, 38, -8) * MM
		add_child(k)
		MeshKit.cyl(k, 2.5 * MM, 26 * MM, MeshKit.mat(Color(0.8, 0.81, 0.83), 0.25, 0.95), Vector3(0, 14, 0) * MM)
		MeshKit.cyl(k, 5 * MM, 7 * MM, dark, Vector3(0, 28, 0) * MM)
		_knobs.append(k)
	MeshKit.box(self, Vector3(38, 1, 18) * MM, MeshKit.mat(Color(0.35, 0.45, 0.36), 0.2), Vector3(0, 42.6, 32) * MM)
	MeshKit.cyl(self, 4 * MM, 120 * MM, dark, Vector3(0, 58, -76) * MM, Vector3(-35, 0, 0))


func use_hint() -> String:
	return "switch it on"


## Everything with a receiver that is in reach, the nearest first.
func receivers() -> Array:
	var out := []
	for b in _by.main.boards:
		for d in b.parts:
			if d.kind == "rc_rx" and b.global_position.distance_to(global_position) < REACH:
				out.append([b, d.id])
	out.sort_custom(func(a, b): return a[0].global_position.distance_to(global_position) < b[0].global_position.distance_to(global_position))
	return out


func switch_on(by: Vehicles) -> void:
	_by = by
	var all := receivers()
	if all.is_empty():
		by.main.toast("Nothing with a receiver is in reach.", 5.0)
		return
	if not all.any(func(r): return r[0] == board and r[1] == receiver):
		board = all[0][0]
		receiver = all[0][1]
	on = true
	sticks.fill(0.0)
	_seen = Vector3.INF
	by.main._set_mode("pilot")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Sounds.play("click", global_position)
	if _layer == null:
		_show_panel()
	_layer.visible = true
	by.main._toast.visible = false


func switch_off() -> void:
	on = false
	if is_instance_valid(board) and board.find(receiver):
		for i in 6:
			board.set_axis(receiver, i, 0.0)
		board.set_axis(receiver, 7, 0.0)
	_layer.visible = false
	for k in _knobs:
		k.rotation = Vector3.ZERO
	_by.main._set_mode("walk")
	Sounds.play("click", global_position)


func _unhandled_input(e: InputEvent) -> void:
	if not on or not e is InputEventKey or not e.pressed or e.echo:
		return
	match e.physical_keycode:
		KEY_F, KEY_ESCAPE, KEY_E:
			switch_off()
		KEY_C:
			if _eye.current:
				_by.main.player.cam.make_current()
			else:
				_seen = Vector3.INF
				_eye.make_current()
		KEY_TAB:
			_next()
		_:
			return
	get_viewport().set_input_as_handled()


func _next() -> void:
	var all := receivers()
	var now := all.find_custom(func(r): return r[0] == board and r[1] == receiver)
	board.set_axis(receiver, 7, 0.0)
	var to: Array = all[(now + 1) % all.size()] if all else [board, receiver]
	board = to[0]
	receiver = to[1]
	sticks.fill(0.0)
	_seen = Vector3.INF


## What the sticks move: the frame, or the board alone.
func rides() -> Node3D:
	return board.get_parent() if board.get_parent() is Frame else board


func _ready() -> void:
	_eye.top_level = true
	_eye.fov = 60.0
	_eye.near = 0.02
	_eye.far = 1500.0
	add_child(_eye)


static func _keys(less: Array, more: Array) -> float:
	return float(more.any(Input.is_physical_key_pressed)) - float(less.any(Input.is_physical_key_pressed))


func _process(delta: float) -> void:
	if not on:
		return
	if not is_instance_valid(board) or board.find(receiver).is_empty() or _by.main.mode != "pilot":
		switch_off()
		return
	_full = Input.is_physical_key_pressed(KEY_SHIFT)
	var steer := _keys([KEY_A, KEY_LEFT], [KEY_D, KEY_RIGHT])
	var gas := _keys([KEY_S, KEY_DOWN], [KEY_W, KEY_UP]) * (1.0 if _full else 0.55)
	sticks[0] = move_toward(sticks[0], steer, delta / EASE.steer)
	sticks[1] = move_toward(sticks[1], gas, delta / EASE.gas)
	var near := board.global_position.distance_to(global_position) < REACH
	board.set_axis(receiver, 7, 1.0 if near else 0.0)
	for i in 6:
		board.set_axis(receiver, i, sticks[i])
	_knobs[1].rotation = Vector3(0, 0, -sticks[0] * 0.5)
	_knobs[0].rotation = Vector3(-sticks[1] * 0.5, 0, 0)
	_watch(delta)
	_box.queue_redraw()


## Turns the head after what drives, or flies the camera behind it.
func _watch(delta: float) -> void:
	var it := rides()
	var at: Vector3 = it.global_position + Vector3(0, 0.03, 0)
	var smooth := 1.0 - exp(-delta * 7.0)
	if _eye.current:
		var back := it.global_basis.z
		back.y = 0.0
		var want := at + (back.normalized() if back.length() > 0.1 else Vector3.BACK) * 0.85 + Vector3(0, 0.38, 0)
		if not _seen.is_finite():
			_eye.global_position = want
		_eye.global_position = _eye.global_position.lerp(want, 1.0 - exp(-delta * 4.0))
		_eye.look_at(at + Vector3(0, 0.06, 0))
	else:
		var eye: Camera3D = _by.main.player.cam
		var to := at - eye.global_position
		var yaw := atan2(-to.x, -to.z)
		var pitch := atan2(to.y, Vector2(to.x, to.z).length())
		var p: Player = _by.main.player
		p.look(lerp_angle(p.rotation.y, yaw, smooth), lerpf(p.cam.rotation.x, clampf(pitch, -1.3, 1.3), smooth))
	_seen = at


# ---- the picture of the sticks, in the corner of the screen

func _show_panel() -> void:
	_layer = CanvasLayer.new()
	add_child(_layer)
	_box = Control.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.theme = Ui.theme()
	_layer.add_child(_box)
	_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_box.draw.connect(_paint)


func _paint() -> void:
	var font := _box.get_theme_default_font()
	var low := _box.size.y - 36.0
	var mid := _box.size.x / 2
	var line := func(text: String, y: float, size_: int, color: Color) -> void:
		_box.draw_string_outline(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, _box.size.x, size_, 6, Color(0, 0, 0, 0.7))
		_box.draw_string(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, _box.size.x, size_, color)
	for side in 2:
		var c := Vector2(mid + (side * 2 - 1) * 60.0, low - 75.0)
		_box.draw_rect(Rect2(c - Vector2(42, 42), Vector2(84, 84)), Color(0.05, 0.06, 0.08, 0.72))
		_box.draw_line(c - Vector2(42, 0), c + Vector2(42, 0), Color(1, 1, 1, 0.15))
		_box.draw_line(c - Vector2(0, 42), c + Vector2(0, 42), Color(1, 1, 1, 0.15))
		_box.draw_circle(c + (Vector2(sticks[0], 0) if side else Vector2(0, -sticks[1])) * 34.0, 9.0, Color(0.95, 0.6, 0.15))
	line.call(state(), low - 130.0, 18, Color(0.95, 0.95, 0.92))
	line.call("W S  gas      A D  steer      Shift  full power      C  camera      Tab  next receiver      F  switch off", low, 15, Color(0.85, 0.86, 0.88))


## One line about what is being steered.
func state() -> String:
	var it := rides()
	var out: String = it.title
	if not board.looks.has(receiver) or not board.looks[receiver].powered:
		return out + ":  its receiver has no power"
	if it is Frame:
		out += "   %.1f km/h" % (it.sim.velocity().length() * 3.6)
	for d in board.parts:
		if d.kind in DriveParts.BATTERIES and board.looks.has(d.id):
			out += "   battery %d %%" % roundi(board.looks[d.id].level * 100)
			break
	if board.global_position.distance_to(global_position) > REACH:
		out += "   out of reach"
	return out
