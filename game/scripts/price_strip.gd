class_name PriceStrip
extends Control
## The prices of electricity for the next 24 hours, as bars. The first one is now, and shrinks as it runs out.

const GAP := 3.0

var power: Power
var _was := -1


func _init() -> void:
	custom_minimum_size.y = 64


func _process(_delta: float) -> void:
	if power and int(power.clock * 2.0) != _was and is_visible_in_tree():
		_was = int(power.clock * 2.0)
		queue_redraw()


func _draw() -> void:
	if power == null:
		return
	var all := PowerPrice.ahead(power.clock)
	var most := PowerPrice.NORMAL * 3.2
	var wide := size.x / all.size()
	var low := size.y - 16.0
	for i in all.size():
		var high := all[i] / most * low
		var left := fmod(power.clock, PowerPrice.HOUR) / PowerPrice.HOUR if i == 0 else 0.0
		draw_rect(Rect2(i * wide + left * (wide - GAP), low - high, (1.0 - left) * (wide - GAP), high), PowerPrice.color(all[i]) * (Color.WHITE if i == 0 else Color(1, 1, 1, 0.6)))
	var font := get_theme_default_font()
	draw_dashed_line(Vector2(0, low * (1.0 - PowerPrice.NORMAL / most)), Vector2(size.x, low * (1.0 - PowerPrice.NORMAL / most)), Color(1, 1, 1, 0.35), 1.0, 5.0)
	for i in range(0, all.size(), 3):
		draw_string(font, Vector2(i * wide, size.y - 2.0), "now" if i == 0 else "+%d min" % roundi(i * PowerPrice.HOUR / 60.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Ui.DIM)
