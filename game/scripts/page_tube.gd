class_name PageTube
extends PanelContainer
## tinkertube/: the player's channel. One button uploads every video that isn't online yet, which takes a
## moment, and then the ads on each pay. A video that is online has a page with what people say about it.

const TINT := Color(0.33, 0.24, 0.62)

var desk: Desk
var _head: Label
var _facts: Label
var _upload: Button
var _said: Label
var _grid := GridContainer.new()
var _letter := VBoxContainer.new()  ## from a sponsor
var _bar := ProgressBar.new()
var _list := VBoxContainer.new()  ## the channel
var _page := HBoxContainer.new()  ## or one video
var _view: FilmView
var _about := VBoxContainer.new()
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
	_list.add_theme_constant_override("separation", 14)
	_list.size_flags_vertical = SIZE_EXPAND_FILL
	all.add_child(_list)
	var channel := HBoxContainer.new()
	channel.add_theme_constant_override("separation", 20)
	_list.add_child(channel)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	channel.add_child(words)
	_head = PageKit.label(words, "The Garage", 24)
	_facts = PageKit.label(words, "", 15, PageKit.SOFT)
	_said = PageKit.label(words, "", 16, Color(0.1, 0.45, 0.2))
	_upload = PageKit.button(channel, "Upload", upload, TINT)
	_upload.add_theme_font_size_override("font_size", 20)
	_upload.size_flags_vertical = SIZE_SHRINK_CENTER
	_bar.custom_minimum_size.y = 10
	_bar.show_percentage = false
	_bar.max_value = 1.0
	_bar.add_theme_stylebox_override("background", Ui.box(PageKit.EDGE, 5, Color.TRANSPARENT, Vector2.ZERO))
	_bar.add_theme_stylebox_override("fill", Ui.box(TINT, 5, Color.TRANSPARENT, Vector2.ZERO))
	words.add_child(_bar)
	_list.add_child(_letter)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_list.add_child(scroll)
	_grid.columns = 4
	_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 14)
	_grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(_grid)
	_page.add_theme_constant_override("separation", 18)
	_page.size_flags_vertical = SIZE_EXPAND_FILL
	_page.visible = false
	all.add_child(_page)
	var dark := PanelContainer.new()
	dark.add_theme_stylebox_override("panel", Ui.box(Color(0.075, 0.08, 0.09), 8, Color.TRANSPARENT, Vector2(12, 12)))
	dark.size_flags_horizontal = SIZE_EXPAND_FILL
	_page.add_child(dark)
	_view = FilmView.new()
	dark.add_child(_view)
	var side := ScrollContainer.new()
	side.custom_minimum_size.x = 380
	side.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page.add_child(side)
	_about.size_flags_horizontal = SIZE_EXPAND_FILL
	_about.add_theme_constant_override("separation", 8)
	side.add_child(_about)
	bank().changed.connect(func(): _stale = true)
	cameras().uploads.online.connect(_arrived)
	_refresh()


func bank() -> Bank:
	return desk.main.bank


func cameras() -> Cameras:
	return Cameras.of(desk.main)


func upload() -> void:
	cameras().uploads.send(desk.laptop)
	_said.text = ""
	_refresh()


func _arrived(v: Dictionary) -> void:
	_said.text = "\"%s\" is online. %d people watched it, and the ads brought in %s." % [v.title, int(v.views), Bank.dollars(v.earned)]
	if desk.laptop.in_use:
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
	var sending := not cameras().uploads.now().is_empty()
	_upload.text = "Upload %d new video%s" % [n, "" if n == 1 else "s"] if n else "Uploading" if sending else "Nothing new to upload"
	_upload.disabled = n == 0
	_show_letter()
	PageKit.clear(_grid)
	if videos.is_empty():
		Ui.wrapped(_grid, "No videos yet. Open the Camera program, press Record, and show the webcam what you make: a running board, a rocket launch, or just yourself.", 640, 17, PageKit.SOFT)
	for i in range(videos.size() - 1, maxi(videos.size() - 41, -1), -1):
		var v: Dictionary = videos[i]
		var c := PageKit.card(_grid, Vector2(8, 8))
		c.get_parent().size_flags_horizontal = SIZE_EXPAND_FILL
		show_video(c, v, play)


## A video that is online has a page here. The others are for the Camera program, to look at and cut.
func play(v: Dictionary) -> void:
	if v.earned <= 0.0:
		desk.show_app("Camera")
		desk.camera.watch(v)
		return
	_list.visible = false
	_page.visible = true
	_view.show_video(v)
	_view.toggle()
	PageKit.clear(_about)
	PageKit.button(_about, "Back to the channel", back)
	Ui.wrapped(_about, v.title, 360, 22, PageKit.INK)
	PageKit.label(_about, "%d views,  earned %s" % [int(v.views), Bank.dollars(v.earned)], 16, PageKit.SOFT)
	if v.has("why"):
		var c := PageKit.card(_about)
		PageKit.label(c, "What brought it in", 16)
		for l in v.why:
			var row := HBoxContainer.new()
			c.add_child(row)
			var what := Ui.wrapped(row, l[0], 250, 14, PageKit.INK)
			what.size_flags_horizontal = SIZE_EXPAND_FILL
			PageKit.label(row, Bank.dollars(l[1]), 14, PageKit.SOFT)
	for said in Channel.comments(v):
		var c := PageKit.card(_about)
		PageKit.label(c, said[0], 13, TINT)
		Ui.wrapped(c, said[1], 330, 15, PageKit.INK)


func back() -> void:
	_view.playing = false
	_page.visible = false
	_list.visible = true


# ---- sponsors

func _show_letter() -> void:
	PageKit.clear(_letter)
	var s := cameras().sponsors
	var who := s.asking()
	if who:
		var c := PageKit.card(_letter, Vector2(16, 12))
		PageKit.label(c, "A letter from " + who, 18, TINT)
		Ui.wrapped(c, "\"%s\"" % Sponsors.LIST[who].letter, 900, 15, PageKit.INK)
		Ui.wrapped(c, "They would send you: %s. And they pay %s on top for your next video with %s." % [Sponsors.gift(who), Bank.dollars(Sponsors.LIST[who].pays), Channel.LIKES[Sponsors.LIST[who].wants][0]], 900, 15, PageKit.SOFT)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		c.add_child(row)
		PageKit.button(row, "Yes, please", _answer.bind(true))
		PageKit.button(row, "No, thank you", _answer.bind(false), Color(0.9, 0.9, 0.89))
	for w in s.waiting():
		PageKit.label(_letter, "%s pays %s on top for your next video with %s." % [w, Bank.dollars(Sponsors.LIST[w].pays), Channel.LIKES[Sponsors.LIST[w].wants][0]], 15, PageKit.SOFT)


func _answer(yes: bool) -> void:
	var who := cameras().sponsors.asking()
	cameras().sponsors.answer(yes)
	if yes:
		_said.text = "%s has sent off a parcel for you." % who
	_refresh()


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
	PageKit.label(c, "%d:%02d,  " % [secs / 60, secs % 60] + ("%d views,  earned %s" % [int(v.views), Bank.dollars(v.earned)] if v.earned > 0.0 else "being uploaded" if v.has("sent") else "not uploaded yet"), 13, PageKit.SOFT)


func _process(_d: float) -> void:
	if not is_visible_in_tree():
		_view.playing = false
		return
	if _stale:
		_refresh()
	var v := cameras().uploads.now()
	_bar.visible = not v.is_empty()
	if v:
		_bar.value = v.sent
		_said.text = "Uploading \"%s\":  %.1f of %.1f MB%s" % [v.title, v.sent * Uploads.size(v), Uploads.size(v), "" if cameras().uploads.rate > 0.0 else ".  Waiting for a connection."]
