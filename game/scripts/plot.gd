class_name Plot
extends Control
## A line chart: one shared scale, thin lines, and the values under the mouse.

## Colours in fixed order, checked for colour-blind separation on this background.
const SERIES := [Color("338ced"), Color("e76624"), Color("00a888"), Color("d28e05"), Color("e24d8b"), Color("0aac23")]
const SURFACE := Color("0b0e11")

signal hovered(x: float)

var names: PackedStringArray
var xs: PackedFloat64Array
var lines: Array[PackedFloat64Array] = []
var colors: Array = SERIES
var title := ""
var unit_x := ""
## Where the crosshair stands; charts stacked over the same x share it.
var cursor := NAN


func show_data(x: PackedFloat64Array, series: Array[PackedFloat64Array], labels: PackedStringArray) -> void:
	xs = x
	lines = series.slice(0, SERIES.size())
	names = labels.slice(0, SERIES.size())
	queue_redraw()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and xs.size() > 1:
		var a := _area()
		var t := clampf((e.position.x - a.position.x) / a.size.x, 0.0, 1.0)
		hovered.emit(lerpf(xs[0], xs[-1], t))


func _area() -> Rect2:
	return Rect2(58, 24, maxf(size.x - 74, 10), maxf(size.y - 46, 10))


static func _tidy(span: float, count: int) -> float:
	var raw := span / count
	var p := pow(10.0, floor(log(raw) / log(10.0)))
	for m in [1.0, 2.0, 5.0, 10.0]:
		if raw <= m * p:
			return m * p
	return 10.0 * p


static func _num(v: float, step: float) -> String:
	var places := maxi(0, ceili(-log(step) / log(10.0) - 1e-6))
	return String.num(snappedf(v, 10.0 ** -places) + 0.0, places)  # + 0.0 turns -0 into 0


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), SURFACE)
	var font := get_theme_default_font()
	var a := _area()
	if xs.size() < 2:
		draw_string(font, a.position + Vector2(0, 20), "Nothing to plot yet.", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Ui.DIM)
		return
	var lo := INF
	var hi := -INF
	for l in lines:
		for v in l:
			if is_finite(v):
				lo = minf(lo, v)
				hi = maxf(hi, v)
	if lo > hi:
		return
	var room := maxf((hi - lo) * 0.06, maxf(absf(hi) * 0.01, 1e-3))
	lo -= room
	hi += room
	var x0 := xs[0]
	var x1 := maxf(xs[-1], x0 + 1e-9)
	var step := _tidy(hi - lo, maxi(2, int(a.size.y / 42)))
	var y := ceilf(lo / step) * step
	while y <= hi:
		var py := a.end.y - (y - lo) / (hi - lo) * a.size.y
		draw_line(Vector2(a.position.x, py), Vector2(a.end.x, py), Color(1, 1, 1, 0.07), 1.0)
		draw_string(font, Vector2(4, py + 4), _num(y, step), HORIZONTAL_ALIGNMENT_RIGHT, a.position.x - 10, 11, Ui.DIM)
		y += step
	var xstep := _tidy(x1 - x0, maxi(2, int(a.size.x / 90)))
	var x := ceilf(x0 / xstep) * xstep
	while x <= x1:
		var px := a.position.x + (x - x0) / (x1 - x0) * a.size.x
		draw_string(font, Vector2(px - 30, a.end.y + 15), _num(x, xstep) + unit_x, HORIZONTAL_ALIGNMENT_CENTER, 60, 11, Ui.DIM)
		x += xstep
	var at := -1
	if is_finite(cursor):
		at = clampi(xs.bsearch(cursor), 0, xs.size() - 1)
	for i in lines.size():
		var l := lines[i]
		var pts := PackedVector2Array()
		# No more points than the screen can show: keep each pixel column's extremes.
		var every := maxi(1, int(l.size() / (a.size.x * 2.0)))
		for k in range(0, l.size(), every):
			var v := l[k]
			for j in range(k, mini(k + every, l.size())):
				if absf(l[j] - l[maxi(k - 1, 0)]) > absf(v - l[maxi(k - 1, 0)]):
					v = l[j]
			if is_finite(v):
				pts.append(Vector2(a.position.x + (xs[k] - x0) / (x1 - x0) * a.size.x, a.end.y - (v - lo) / (hi - lo) * a.size.y))
		if pts.size() > 1:
			draw_polyline(pts, colors[i], 2.0, true)
	if at >= 0:
		var px := a.position.x + (xs[at] - x0) / (x1 - x0) * a.size.x
		draw_line(Vector2(px, a.position.y), Vector2(px, a.end.y), Color(1, 1, 1, 0.35), 1.0)
		for i in lines.size():
			if at < lines[i].size() and is_finite(lines[i][at]):
				var p := Vector2(px, a.end.y - (lines[i][at] - lo) / (hi - lo) * a.size.y)
				draw_circle(p, 6.0, SURFACE, true, -1, true)
				draw_circle(p, 4.0, colors[i], true, -1, true)
	# Names, each with its line's colour beside it, and the value under the crosshair.
	var tx := a.position.x
	if title != "":
		draw_string(font, Vector2(tx, 16), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Ui.INK)
		tx += font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x + 16
	for i in lines.size():
		var text := names[i] if lines.size() > 1 or title == "" else ""
		if at >= 0 and at < lines[i].size():
			text += " " + _num(lines[i][at], step / 10.0)
		if text.strip_edges() == "":
			continue
		draw_line(Vector2(tx, 12), Vector2(tx + 14, 12), colors[i], 2.0)
		draw_string(font, Vector2(tx + 19, 16), text.strip_edges(), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Ui.DIM if at < 0 else Ui.INK)
		tx += font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 36
