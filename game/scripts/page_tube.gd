class_name PageTube
extends PanelContainer
## tinkertube/: the player's channel. One button uploads every video that isn't online yet, and the
## ads on each pay at once.

const TINT := Color(0.33, 0.24, 0.62)

var desk: Desk
var _head: Label
var _facts: Label
var _upload: Button
var _said: Label
var _grid := GridContainer.new()
var _stale := false


func _ready() -> void:
	PageKit.paper(self)
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", 14)
	add_child(all)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	all.add_child(top)
	PageKit.label(top, "Tinker", 30)
	var tube := PageKit.button(top, "Tube", func(): pass, TINT)
	tube.add_theme_font_size_override("font_size", 24)
	var channel := HBoxContainer.new()
	channel.add_theme_constant_override("separation", 20)
	all.add_child(channel)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	channel.add_child(words)
	_head = PageKit.label(words, "The Garage", 24)
	_facts = PageKit.label(words, "", 15, PageKit.SOFT)
	_said = PageKit.label(words, "", 16, Color(0.1, 0.45, 0.2))
	_upload = PageKit.button(channel, "Upload", upload, TINT)
	_upload.add_theme_font_size_override("font_size", 20)
	_upload.size_flags_vertical = SIZE_SHRINK_CENTER
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	all.add_child(scroll)
	_grid.columns = 4
	_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(_grid)
	bank().changed.connect(func(): _stale = true)
	_refresh()


func bank() -> Bank:
	return desk.main.bank


func upload() -> void:
	var n := bank().waiting().size()
	var sum := bank().upload_all()
	if n > 0:
		_said.text = "%s online. The ads brought in %s." % ["1 video is" if n == 1 else "%d videos are" % n, Bank.dollars(sum)]
		Sounds.tell("coin")
	_refresh()


func _refresh() -> void:
	_stale = false
	var videos := bank().videos
	var online := videos.filter(func(v): return v.earned > 0.0)
	var views := 0
	var earned := 0.0
	for v in online:
		views += int(v.views)
		earned += v.earned
	_facts.text = "%d video%s,  %d views,  %s earned with ads" % [online.size(), "" if online.size() == 1 else "s", views, Bank.dollars(earned)]
	var n := bank().waiting().size()
	_upload.text = "Upload %d new video%s" % [n, "" if n == 1 else "s"] if n else "Nothing new to upload"
	_upload.disabled = n == 0
	PageKit.clear(_grid)
	if videos.is_empty():
		Ui.wrapped(_grid, "No videos yet. Open the Camera program, press Record, and show the webcam what you make: a running board, a rocket launch, or just yourself.", 640, 17, PageKit.SOFT)
	for i in range(videos.size() - 1, maxi(videos.size() - 41, -1), -1):
		var v: Dictionary = videos[i]
		var c := PageKit.card(_grid, Vector2(8, 8))
		c.get_parent().size_flags_horizontal = SIZE_EXPAND_FILL
		show_video(c, v, play)


## Videos are played by the Camera program.
func play(v: Dictionary) -> void:
	desk.show_app("Camera")
	desk.camera.watch(v)


## A card with a video's picture, name and numbers. A click on the picture calls `play` with the video.
static func show_video(c: Node, v: Dictionary, play: Callable) -> void:
	var back := PanelContainer.new()
	back.add_theme_stylebox_override("panel", Ui.box(Color(0.1, 0.11, 0.12), 4, Color.TRANSPARENT, Vector2.ZERO))
	c.add_child(back)
	PageKit.picture(back, Channel.picture(v), Vector2(0, 150))
	var b := Ui.button(back, "", play.bind(v), "Play it")
	for style in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(style, StyleBoxEmpty.new())
	b.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	if not FilmView.playable(v):
		b.tooltip_text = "Only this picture is left of it"
	else:
		b.draw.connect(func():
			var m := b.size / 2
			b.draw_circle(m, 21, Color(0, 0, 0, 0.75 if b.is_hovered() else 0.45))
			b.draw_colored_polygon(PackedVector2Array([m + Vector2(-6, -10), m + Vector2(-6, 10), m + Vector2(11, 0)]), Color.WHITE))
	var t := PageKit.label(c, v.title, 15)
	t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var secs := roundi(v.seconds)
	PageKit.label(c, "%d:%02d,  " % [secs / 60, secs % 60] + ("%d views,  earned %s" % [int(v.views), Bank.dollars(v.earned)] if v.earned > 0.0 else "not uploaded yet"), 13, PageKit.SOFT)


func _process(_d: float) -> void:
	if _stale and is_visible_in_tree():
		_refresh()
