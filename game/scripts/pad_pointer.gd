class_name PadPointer
extends CanvasLayer
## The pointer that the left stick moves where there is something to click. It sends the same events as a mouse, so
## everything that takes a mouse works with it.

const FAST := 1150.0  ## units of the screen a second, with the stick pushed all the way
const SLOW := 0.42  ## of that over things that can be clicked

var pad: Gamepad
var at := Vector2(800, 450)
var there := false

var _look := Control.new()
var _mask := 0  ## buttons that are down


func _init() -> void:
	layer = 120
	add_child(_look)
	_look.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_look.draw.connect(_arrow)
	_look.visible = false


## An arrow like that of a mouse, a little larger, with its tip at the place it means.
func _arrow() -> void:
	var arrow := PackedVector2Array([Vector2(0, 0), Vector2(0, 25), Vector2(6, 19.5), Vector2(10.5, 29), Vector2(15, 27), Vector2(10.7, 17.8), Vector2(18.5, 17.5)])
	var shade := PackedVector2Array()
	for p in arrow:
		shade.append(p + Vector2(2, 3))
	_look.draw_colored_polygon(shade, Color(0, 0, 0, 0.35))
	_look.draw_colored_polygon(arrow, Ui.ACCENT if _mask else Color.WHITE)
	arrow.append(arrow[0])
	_look.draw_polyline(arrow, Color(0.03, 0.04, 0.05), 1.8, true)


func _process(delta: float) -> void:
	var now: bool = Gamepad.on and pad.where == "point"
	if now != there:
		there = now
		_look.visible = now
		if now:
			at = _size() / 2
			_move(at)
	if Gamepad.on:
		if now and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	elif Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if not now:
		return
	var s := pad.stick(0, 1.8)
	if s != Vector2.ZERO:
		_move((at + s * FAST * (SLOW if _over() is BaseButton or _over() is Range or _over() is LineEdit else 1.0) * delta).clamp(Vector2.ZERO, _size() - Vector2.ONE))
	_look.position = at


func _size() -> Vector2:
	return get_viewport().get_visible_rect().size


func _over() -> Control:
	return get_viewport().gui_get_hovered_control()


func _move(to: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = _window(to) - _window(at)
	e.screen_relative = e.relative
	at = to
	e.button_mask = _mask
	_send(e)


func button(b: MouseButton, down: bool) -> void:
	var bit := 1 << (b - 1)
	if down == (_mask & bit != 0):
		return
	_mask = _mask | bit if down else _mask & ~bit
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = down
	e.button_mask = _mask
	_send(e)
	_look.queue_redraw()


## One step of the mouse wheel.
func wheel(up: bool) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
		e.pressed = down
		e.factor = 1.0
		e.button_mask = _mask
		_send(e)


func _send(e: InputEventMouse) -> void:
	e.device = Gamepad.MINE
	e.position = _window(at)
	e.global_position = e.position
	Input.parse_input_event(e)


## A point of the picture as a point of the window, which is what a mouse tells.
func _window(p: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * p
