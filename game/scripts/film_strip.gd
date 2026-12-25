class_name FilmStrip
extends Control
## A video laid out from left to right: small pictures of it, how high the camera was, and below them in
## colours what there is to see when. Pieces that were cut lie side by side with a gap between them.

signal picked(at: float)  ## the player points at this second

const GAP := 5.0
const PICTURE := Vector2(96, 54)
const BAND := 18.0

var video := {}
var at := 0.0:
	set(t):
		at = t
		queue_redraw()

var _plan := []  ## for every piece: {runs: [[what, from, to]], line: heights, top}
var _small := {}  ## little pictures, by "film number"
var _wanted := []  ## those that aren't there yet, as [name, film, number]


func _ready() -> void:
	custom_minimum_size.y = PICTURE.y + BAND + 4.0
	clip_contents = true
	mouse_default_cursor_shape = CURSOR_POINTING_HAND
	resized.connect(queue_redraw)


## Call it again whenever the video was cut.
func show_video(v: Dictionary) -> void:
	video = v
	_plan.clear()
	_wanted.clear()
	for p in Channel.pieces(v):
		_plan.append(_look_at(p))
	queue_redraw()


static func _look_at(p: Dictionary) -> Dictionary:
	var f := Film.find(p.film)
	var out := {"runs": [], "line": PackedFloat32Array(), "top": 0.0}
	if f == null:
		return out
	var t: float = p.from
	while t < p.to:
		var best := ""
		for what in f.spans:
			if Channel.POINTS.get(what, 0.0) > Channel.POINTS.get(best, 0.0) and f.spans[what].any(func(s): return t >= s[0] - 0.3 and t <= s[1] + 0.3):
				best = what
		if best and out.runs and out.runs[-1][0] == best and out.runs[-1][2] >= t - 0.01:
			out.runs[-1][2] = minf(t + 0.25, p.to)
		elif best:
			out.runs.append([best, t, minf(t + 0.25, p.to)])
		var h: float = f.high[clampi(int(t / Film.LOG_STEP), 0, f.high.size() - 1)] if f.high else 0.0
		out.line.append(h)
		out.top = maxf(out.top, h)
		t += 0.25
	return out


## Pixels that a second is wide.
func _scale() -> float:
	return (size.x - GAP * (_plan.size() - 1)) / maxf(Channel.length(video), 0.1)


func _gui_input(e: InputEvent) -> void:
	var press: bool = e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT
	if video and (press or e is InputEventMouseMotion and e.button_mask & MOUSE_BUTTON_MASK_LEFT):
		picked.emit(second(e.position.x))


## The second of the video at a place on the strip, and back.
func second(x: float) -> float:
	var t := 0.0
	for p in Channel.pieces(video):
		var w: float = (p.to - p.from) * _scale()
		if x <= w:
			break
		x -= w + GAP
		t += p.to - p.from
	return clampf(t + maxf(x, 0.0) / _scale(), 0.0, Channel.length(video))


func place(t: float) -> float:
	return t * _scale() + GAP * Channel.spot(video, t)[0]


func _draw() -> void:
	if video.is_empty() or size.x < 10.0:
		return
	_wanted.clear()
	var here: int = Channel.spot(video, at)[0]
	var font := get_theme_default_font()
	var x := 0.0
	var most: float = maxf(_plan.reduce(func(a, p): return maxf(a, p.top), 0.0), 3.0)
	var all := Channel.pieces(video)
	for i in mini(all.size(), _plan.size()):
		var p: Dictionary = all[i]
		var w: float = (p.to - p.from) * _scale()
		draw_rect(Rect2(x, 0, w, PICTURE.y), Color(0.1, 0.11, 0.125))
		var f := Film.find(p.film)
		var left := 0.0
		while f and f.pictures() > 0 and left < w:
			var wide := minf(PICTURE.x, w - left)
			var n := f.number(p.from + (left + wide / 2.0) / _scale())
			var name_ := "%s %d" % [p.film, n]
			if _small.has(name_):
				draw_texture_rect_region(_small[name_], Rect2(x + left, 0, wide, PICTURE.y), Rect2((PICTURE.x - wide) / 2.0, 0, wide, PICTURE.y))
			else:
				_wanted.append([name_, f, n])
			left += PICTURE.x
		var plan: Dictionary = _plan[i]
		if plan.top > 2.0:
			var line := PackedVector2Array()
			for k in plan.line.size():
				line.append(Vector2(x + minf(k * 0.25 * _scale(), w), PICTURE.y - 3.0 - plan.line[k] / most * (PICTURE.y - 8.0)))
			if line.size() > 1:
				draw_polyline(line, Color(0, 0, 0, 0.55), 4.0, true)
				draw_polyline(line, Color.WHITE, 1.6, true)
		draw_rect(Rect2(x, PICTURE.y + 3.0, w, BAND), Color(0.16, 0.175, 0.19))
		for r in plan.runs:
			var from: float = x + (r[1] - p.from) * _scale()
			var long: float = (r[2] - r[1]) * _scale()
			draw_rect(Rect2(from, PICTURE.y + 3.0, maxf(long, 2.0), BAND), Channel.LIKES[r[0]][1])
			var text: String = Channel.LIKES[r[0]][0]
			if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x < long - 10.0:
				draw_string(font, Vector2(from + 6.0, PICTURE.y + 16.5), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.05, 0.05, 0.06))
		if i == here and all.size() > 1:
			draw_rect(Rect2(x + 1.0, 1.0, w - 2.0, PICTURE.y - 2.0), Ui.ACCENT, false, 2.0)
		x += w + GAP
	var now := clampf(place(at), 1.0, size.x - 1.0)
	draw_line(Vector2(now, 0), Vector2(now, size.y), Color.BLACK, 5.0)
	draw_line(Vector2(now, 0), Vector2(now, size.y), Color.WHITE, 2.0)


## One small picture a frame, or opening a video would make the game stop for a moment.
func _process(_d: float) -> void:
	if _wanted.is_empty() or not is_visible_in_tree():
		return
	var w: Array = _wanted.pop_front()
	var img: Image = w[1].picture(w[2])
	if img:
		img.resize(int(PICTURE.x), int(PICTURE.y), Image.INTERPOLATE_BILINEAR)
	else:
		img = Image.create_empty(int(PICTURE.x), int(PICTURE.y), false, Image.FORMAT_RGB8)
	if _small.size() > 400:
		_small.clear()
	_small[w[0]] = ImageTexture.create_from_image(img)
	queue_redraw()
