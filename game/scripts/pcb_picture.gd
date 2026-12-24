class_name PcbPicture
extends Control
## The protoboard's face: pads, holes, joined strips and silkscreen, drawn once into a texture.

const SCALE := 24.0  # pixels per millimetre
static var _view: SubViewport


static func texture() -> Texture2D:
	if _view == null:
		_view = SubViewport.new()
		_view.size = Vector2i((Vector2(ProtoBoard.SIZE.x, ProtoBoard.SIZE.z) * 1000.0 * SCALE).round())
		_view.disable_3d = true
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
		var c := PcbPicture.new()
		c.size = _view.size
		_view.add_child(c)
		Engine.get_main_loop().root.add_child.call_deferred(_view)
	return _view.get_texture()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.17, 0.12))
	var p := 2.54 * SCALE
	var origin := size / 2 - Vector2(14.5, 8.5) * p
	var copper := Color(0.05, 0.24, 0.17)
	var gold := Color(0.86, 0.71, 0.38)
	var silk := Color(0.86, 0.9, 0.86)
	var font := ThemeDB.fallback_font
	for c in Parts.COLS:
		for r in [[3, 7], [10, 14]]:
			draw_line(origin + Vector2(c, r[0]) * p, origin + Vector2(c, r[1]) * p, copper, p * 0.55)
	for y in [0, 1, 16, 17]:
		draw_line(origin + Vector2(0, y) * p, origin + Vector2(29, y) * p, copper, p * 0.55)
		var col := Color(0.85, 0.2, 0.15) if y in [0, 16] else Color(0.25, 0.45, 0.9)
		var edge := -0.62 if y in [0, 16] else 0.62
		draw_line(origin + Vector2(-0.3, y + edge) * p, origin + Vector2(29.3, y + edge) * p, col, 3.0)
	for y in Parts.ROWS:
		for c in Parts.COLS:
			var at := origin + Vector2(c, y) * p
			draw_circle(at, p * 0.36, gold, true, -1, true)
			draw_circle(at, p * 0.19, Color(0.01, 0.02, 0.02), true, -1, true)
		var name: String = Parts.ROW_NAMES[Parts.ROWS[y]]
		for x in [-1.15, 29.75]:
			draw_string(font, origin + Vector2(x, y + 0.22) * p, name, HORIZONTAL_ALIGNMENT_LEFT, -1, int(p * 0.6), silk)
	for c in range(0, Parts.COLS):
		if c % 5 == 4 or c == 0:
			for y in [2.2, 15.2]:
				draw_string(font, origin + Vector2(c - 0.5, y) * p, str(c + 1), HORIZONTAL_ALIGNMENT_CENTER, p, int(p * 0.5), silk)
	draw_string(font, origin + Vector2(9.5, 8.75) * p, "HOMEHACKER PROTO-30", HORIZONTAL_ALIGNMENT_CENTER, p * 10, int(p * 0.62), silk)
