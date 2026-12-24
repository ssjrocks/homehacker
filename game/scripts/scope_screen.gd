class_name ScopeScreen
extends Control
## The picture an oscilloscope draws: ten squares across, eight high.

const ACROSS := 10
const HIGH := 8

var scope: Oscilloscope

var _font := Ui.mono()  # kept: a font that is let go takes its letters along


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE


func _process(_delta: float) -> void:
	if is_visible_in_tree():
		queue_redraw()


func _draw() -> void:
	var font := _font
	var small := roundi(size.y / 24.0)
	var top := small * 1.7
	var area := Rect2(4, top, size.x - 8, size.y - top * 2)
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.015, 0.03, 0.035))
	var line := Color(0.35, 0.55, 0.55, 0.28)
	for i in ACROSS + 1:
		var x := area.position.x + area.size.x * i / ACROSS
		draw_line(Vector2(x, area.position.y), Vector2(x, area.end.y), line * (Color(1, 1, 1, 2.2) if i == 2 else Color.WHITE), 1.0)
	for i in HIGH + 1:
		var y := area.position.y + area.size.y * i / HIGH
		draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), line, 1.0)
	if scope == null or scope.board == null:
		_say(font, "Hook a probe to a board", area.get_center(), small, Color(0.6, 0.75, 0.75))
		return
	var lanes: Array = scope.picture.get("lanes", [])
	for i in lanes.size():
		if scope.probes[i] != Oscilloscope.NO_HOLE:
			_lane(lanes[i], i, area)
	var head := "%s a square" % Oscilloscope.seconds(Oscilloscope.TIMES[scope.time])
	var state := "HOLD" if scope.hold else "WAITING" if scope.wait and not scope.picture.get("caught", false) else ""
	draw_string(font, Vector2(6, small * 1.2), head, HORIZONTAL_ALIGNMENT_LEFT, -1, small, Color(0.8, 0.9, 0.9))
	draw_string(font, Vector2(0, small * 1.2), "%s V a square" % String.num(Oscilloscope.VOLTS[scope.volts], 1), HORIZONTAL_ALIGNMENT_RIGHT, size.x - 6, small, Color(0.8, 0.9, 0.9))
	draw_string(font, Vector2(0, small * 1.2), state, HORIZONTAL_ALIGNMENT_CENTER, size.x, small, Color(1.0, 0.45, 0.3))
	for i in 2:
		var s := scope.stats(i)
		if scope.probes[i] == Oscilloscope.NO_HOLE or s.is_empty():
			continue
		var text := "%d: %s" % [i + 1, "%.2f V" % s[2] if s[3] == 0.0 else "%s %d %%" % [Oscilloscope.hertz(s[3]), roundi(s[4] * 100.0)]]
		draw_string(font, Vector2(6, size.y - small * 0.5), text, HORIZONTAL_ALIGNMENT_LEFT if i == 0 else HORIZONTAL_ALIGNMENT_RIGHT, size.x - 12, small, Oscilloscope.COLORS[i])


func _say(font: Font, text: String, at: Vector2, px: int, color: Color) -> void:
	draw_string(font, Vector2(0, at.y + px * 0.4), text, HORIZONTAL_ALIGNMENT_CENTER, size.x, px, color)


func _lane(flat: PackedFloat32Array, i: int, area: Rect2) -> void:
	var color: Color = Oscilloscope.COLORS[i]
	var square := area.size.y / HIGH
	var base := area.end.y - scope.zero(i) * square
	var per: float = square / Oscilloscope.VOLTS[scope.volts]
	# Where 0 V is.
	draw_colored_polygon(PackedVector2Array([Vector2(area.position.x, base - 5), Vector2(area.position.x + 8, base), Vector2(area.position.x, base + 5)]), color)
	var n := flat.size() / 2
	if n == 0:
		return
	var pts := PackedVector2Array()
	var last := NAN
	for c in n:
		var lo := flat[c * 2]
		var hi := flat[c * 2 + 1]
		if is_nan(lo):
			last = NAN
			continue
		var x := area.position.x + area.size.x * (c + 0.5) / n
		var a := clampf(base - lo * per, area.position.y, area.end.y)
		var b := clampf(base - hi * per, area.position.y, area.end.y)
		# From the end nearest the last column to the other one, so that the line hangs together.
		var ends := [a, b] if is_nan(last) or absf(last - a) <= absf(last - b) else [b, a]
		pts.append(Vector2(x, ends[0]))
		pts.append(Vector2(x, ends[1]))
		last = ends[1]
	if pts.size() > 1:
		draw_polyline(pts, color, maxf(size.y / 190.0, 1.5), false)
