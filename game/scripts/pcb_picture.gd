class_name PcbPicture
extends Control
## The protoboard's face: pads, holes, joined strips and silkscreen, drawn once into a texture.

const SCALE := 24.0  # pixels per millimetre
static var _views := {}  ## of SubViewport, by board size

var cols := 30
var rails := true


static func texture(which: String) -> Texture2D:
	if not _views.has(which):
		var s: Dictionary = ProtoBoard.SIZES[which]
		var v := SubViewport.new()
		v.size = Vector2i((Vector2(s.cols * 2.54 + 8.0, (18 if s.rails else 12) * 2.54 + 6.0) * SCALE).round())
		v.disable_3d = true
		v.render_target_update_mode = SubViewport.UPDATE_ONCE
		var c := PcbPicture.new()
		c.size = v.size
		c.cols = s.cols
		c.rails = s.rails
		v.add_child(c)
		Engine.get_main_loop().root.add_child.call_deferred(v)
		_views[which] = v
	return _views[which].get_texture()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.17, 0.12))
	var p := 2.54 * SCALE
	var origin := size / 2 - Vector2((cols - 1) / 2.0, 8.5) * p
	var copper := Color(0.05, 0.24, 0.17)
	var gold := Color(0.86, 0.71, 0.38)
	var silk := Color(0.86, 0.9, 0.86)
	var font := ThemeDB.fallback_font
	for c in cols:
		for r in [[3, 7], [10, 14]]:
			draw_line(origin + Vector2(c, r[0]) * p, origin + Vector2(c, r[1]) * p, copper, p * 0.55)
	for y in [0, 1, 16, 17] if rails else []:
		draw_line(origin + Vector2(0, y) * p, origin + Vector2(cols - 1, y) * p, copper, p * 0.55)
		var col := Color(0.85, 0.2, 0.15) if y in [0, 16] else Color(0.25, 0.45, 0.9)
		var edge := -0.62 if y in [0, 16] else 0.62
		draw_line(origin + Vector2(-0.3, y + edge) * p, origin + Vector2(cols - 0.7, y + edge) * p, col, 3.0)
	for y in Parts.ROWS:
		if not rails and (y < 3 or y > 14):
			continue
		for c in cols:
			var at := origin + Vector2(c, y) * p
			draw_circle(at, p * 0.36, gold, true, -1, true)
			draw_circle(at, p * 0.19, Color(0.01, 0.02, 0.02), true, -1, true)
		var name: String = Parts.ROW_NAMES[Parts.ROWS[y]]
		for x in [-1.15, cols - 0.25]:
			draw_string(font, origin + Vector2(x, y + 0.22) * p, name, HORIZONTAL_ALIGNMENT_LEFT, -1, int(p * 0.6), silk)
	for c in cols:
		if c % 5 == 4 or c == 0:
			for y in [2.2, 15.2]:
				draw_string(font, origin + Vector2(c - 0.5, y) * p, str(c + 1), HORIZONTAL_ALIGNMENT_CENTER, p, int(p * 0.5), silk)
	draw_string(font, origin + Vector2(cols / 2.0 - 5.5, 8.75) * p, "HOMEHACKER PROTO-%d" % cols, HORIZONTAL_ALIGNMENT_CENTER, p * 10, int(p * 0.62), silk)
