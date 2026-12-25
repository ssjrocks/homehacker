class_name UsedPanel
extends Control
## The crate of used parts, looked through where it stands: sort, measure, throw away.

signal done

var list := UsedList.new()


func _ready() -> void:
	theme = Ui.theme()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	visible = false
	var v := Ui.panel(self, PRESET_LEFT_WIDE)
	list.size_flags_vertical = SIZE_EXPAND_FILL
	v.add_child(list)
	Ui.button(v, "Esc  Done", close)


func open() -> void:
	visible = true
	list.refresh()


func close() -> void:
	visible = false
	done.emit()


func _unhandled_key_input(e: InputEvent) -> void:
	if visible and e.pressed and e.physical_keycode == KEY_ESCAPE:
		close()
		get_viewport().set_input_as_handled()
