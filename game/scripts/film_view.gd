class_name FilmView
extends VBoxContainer
## Plays a video on a computer's screen: the picture, a bar to jump about in, and how high and fast the
## camera was at that moment.

var video := {}
var playing := false
var at := 0.0

var _screen := TextureRect.new()
var _none: Label
var _bar := HSlider.new()
var _go: Button
var _time: Label
var _now := ["", -1]  ## the film and the number of the picture that is on screen
var _own := false  ## the bar is being moved by the film, not by the player


func _ready() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	size_flags_horizontal = SIZE_EXPAND_FILL
	var back := PanelContainer.new()
	back.add_theme_stylebox_override("panel", Ui.box(Color(0.02, 0.022, 0.025), 4, Color.TRANSPARENT, Vector2.ZERO))
	back.size_flags_vertical = SIZE_EXPAND_FILL
	add_child(back)
	_screen.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_screen.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_screen.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			toggle())
	back.add_child(_screen)
	_bar.step = 0.05
	_bar.focus_mode = FOCUS_NONE
	_bar.value_changed.connect(func(v):
		if not _own:
			seek(v))
	add_child(_bar)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	add_child(row)
	_go = Ui.button(row, "Play", toggle)
	_go.custom_minimum_size = Vector2(100, 34)
	_time = Ui.label(row, "", 16)
	_none = Ui.label(self, "", 16, Ui.DIM)


func show_video(v: Dictionary) -> void:
	video = v
	playing = false
	_bar.max_value = maxf(length(), 0.1)
	_bar.visible = playable(v)
	_go.get_parent().visible = _bar.visible
	_none.visible = not _bar.visible
	_none.text = "The film itself isn't on the disk any more, only this picture of it." if _none.visible else ""
	seek(0.0)


## The pieces a video is made of: from which film, and from when to when.
static func pieces(v: Dictionary) -> Array:
	return v.get("pieces", [{"film": v.id, "from": 0.0, "to": v.seconds}])


## False when only a picture is left: of old videos, and of those that had to make room.
static func playable(v: Dictionary) -> bool:
	return pieces(v).any(func(p): return Film.find(p.film) != null and Film.find(p.film).pictures() > 0)


func length() -> float:
	return pieces(video).reduce(func(sum, p): return sum + p.to - p.from, 0.0)


## The film and the second in it that belong to a second of the video.
func spot(t: float) -> Array:
	var last := []
	for p in pieces(video):
		last = [p.film, minf(p.from + t, p.to)]
		if t < p.to - p.from:
			break
		t -= p.to - p.from
	return last


func toggle() -> void:
	if not playing and at >= length() - 0.1:
		at = 0.0
	playing = not playing


func seek(t: float) -> void:
	at = clampf(t, 0.0, length())
	_draw_now()


func _process(delta: float) -> void:
	if video.is_empty() or not is_visible_in_tree():
		playing = false
		return
	if playing:
		at += delta
		if at >= length():
			at = length()
			playing = false
		_draw_now()
	_go.text = "Pause" if playing else "Play"


func _draw_now() -> void:
	_own = true
	_bar.value = at
	_own = false
	var s := spot(at)
	var f := Film.find(s[0]) if s else null
	var text := "%s / %s" % [clock(at), clock(length())]
	if f and f.top_height() > 2.0:
		var i := clampi(int(s[1] / Film.LOG_STEP), 0, f.high.size() - 1)
		text += "      %d m up,  %d m/s" % [roundi(f.high[i]), roundi(f.fast[i])]
	_time.text = text
	if f == null or f.pictures() == 0:
		_now = ["", -1]
		_screen.texture = Channel.picture(video)
		return
	var n := f.number(s[1])
	if _now == [s[0], n]:
		return
	_now = [s[0], n]
	var img := f.picture(n)
	if img:
		if _screen.texture is ImageTexture and _screen.texture.get_size() == Vector2(img.get_size()) and _screen.texture != Channel.picture(video):
			_screen.texture.update(img)
		else:
			_screen.texture = ImageTexture.create_from_image(img)


static func clock(t: float) -> String:
	return "%d:%02d" % [int(t) / 60, int(t) % 60]
