class_name GearPanel
extends Control
## The settings of the network box the player stands at.

signal done

var main: Node
var _box := GearBox.new()


func _ready() -> void:
	theme = Ui.theme()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	visible = false
	var v := Ui.panel(self, PRESET_CENTER_RIGHT, 60)
	_box.net = main.network
	v.add_child(_box)
	Ui.button(v, "Esc  Done", close)


func open(g: NetGear) -> void:
	visible = true
	_box.show_gear(g)


func close() -> void:
	visible = false
	done.emit()
