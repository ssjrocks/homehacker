class_name StickPad
extends Control
## A joystick to push with the mouse. It springs back when let go.

signal moved(at: Vector2)

const R := 60.0

var at := Vector2.ZERO  ## -1 to 1: right, and up
var _held := false


func _init() -> void:
	custom_minimum_size = Vector2(R * 2 + 20, R * 2 + 10)
	size_flags_horizontal = SIZE_SHRINK_CENTER
	focus_mode = FOCUS_NONE


func _draw() -> void:
	var mid := size / 2
	draw_circle(mid, R, Color(0.03, 0.04, 0.05))
	draw_arc(mid, R, 0, TAU, 48, Ui.LINE, 2.0, true)
	draw_circle(mid + Vector2(at.x, -at.y) * R * 0.62, 20, Ui.ACCENT)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_held = e.pressed
		_push((e.position - size / 2) / R if e.pressed else Vector2.ZERO)
		accept_event()
	elif e is InputEventMouseMotion and _held:
		_push((e.position - size / 2) / R)
		accept_event()


func _push(p: Vector2) -> void:
	p = p.limit_length(1.0)
	at = Vector2(p.x, -p.y)
	queue_redraw()
	moved.emit(at)
