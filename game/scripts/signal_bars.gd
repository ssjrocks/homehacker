class_name SignalBars
extends Control
## Four bars for the strength of a signal, in dBm. 0 means a cable or nothing to measure.

var rssi := -100:
	set(v):
		if v != rssi:
			rssi = v
			queue_redraw()
var ink := Ui.INK


func _init(v := -100, color := Ui.INK) -> void:
	rssi = v
	ink = color
	custom_minimum_size = Vector2(22, 16)
	size_flags_vertical = SIZE_SHRINK_CENTER
	mouse_filter = MOUSE_FILTER_IGNORE


func _draw() -> void:
	var n := Network.bars(rssi)
	for i in 4:
		var h := 4.0 + i * 4.0
		draw_rect(Rect2(i * 5.5, 16.0 - h, 4.0, h), ink if i < n else Color(ink, 0.22))
