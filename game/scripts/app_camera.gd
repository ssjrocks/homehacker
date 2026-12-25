class_name AppCamera
extends HBoxContainer
## The camera program: a live picture from the webcam with a record button, the cameras that lie next to
## the computer, and the videos that were kept, to play them.

const HELP := "A video is up to a minute long. You can walk away while it records: show it a board that runs, or put the laptop down facing the launch pad and send up a rocket. The more there is to see, the more it earns.\nThe Parts Bin has cameras to strap to a rocket. Put one down next to the computer afterwards, and its films come across by themselves."

var desk: Desk
var _live := VBoxContainer.new()
var _picture: TextureRect
var _button: Button
var _time: Label
var _play := VBoxContainer.new()
var _view := FilmView.new()
var _name: Label
var _cams := VBoxContainer.new()
var _list := VBoxContainer.new()
var _shown := []


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	_live.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(_live)
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.size_flags_vertical = SIZE_EXPAND_FILL
	_live.add_child(_picture)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	_live.add_child(row)
	_button = Ui.button(row, "Record", toggle)
	_button.custom_minimum_size = Vector2(140, 40)
	_time = Ui.label(row, "", 18)
	Ui.wrapped(_live, HELP, 700, 14)
	_play.size_flags_horizontal = SIZE_EXPAND_FILL
	_play.visible = false
	add_child(_play)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	_play.add_child(head)
	Ui.button(head, "Back to the webcam", watch.bind({}))
	_name = Ui.label(head, "", 20)
	_play.add_child(_view)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 330
	add_child(right)
	right.add_child(_cams)
	Ui.label(right, "Your videos", 18)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(_list)
	Ui.button(right, "Upload them on TinkerTube", func():
		desk.browser.go("http://tinkertube/")
		desk.show_app("Browser"))


func webcam() -> Webcam:
	return desk.laptop.webcam


func toggle() -> void:
	if webcam().recording:
		webcam().stop()
	else:
		webcam().start()
	Sounds.play("click", desk.laptop.global_position, -12.0)


## Shows a video in place of the webcam's picture; an empty one brings the webcam back.
func watch(v: Dictionary) -> void:
	_live.visible = v.is_empty()
	_play.visible = not v.is_empty()
	if v:
		_name.text = v.title
		_view.show_video(v)
		_view.toggle()


func _process(_d: float) -> void:
	var on := is_visible_in_tree() and desk.laptop.in_use
	webcam().watched = on and _live.visible
	if not on:
		_view.playing = false
		return
	if _picture.texture == null:
		_picture.texture = webcam().texture()
	var rec := webcam().recording
	_button.text = "Stop" if rec else "Record"
	_time.text = "Recording  0:%02d of 1:00" % int(webcam().seconds) if rec else ""
	_time.add_theme_color_override("font_color", Ui.BAD)
	_show_cams()
	var videos: Array = desk.main.bank.videos
	# A picture may come a moment after its video.
	var state := [videos.size(), desk.main.bank.waiting().size(), Channel.picture(videos[-1]) != null if videos else false]
	if state != _shown:
		_shown = state
		PageKit.clear(_list)
		if videos.is_empty():
			Ui.wrapped(_list, "None yet.", 300)
		for i in range(videos.size() - 1, maxi(videos.size() - 21, -1), -1):
			PageTube.show_video(PageKit.card(_list, Vector2(8, 8)), videos[i], watch)


## The cameras that lie next to this computer.
func _show_cams() -> void:
	var all := Cameras.of(desk.main)
	var here := all.cams.filter(func(c): return c.plugged == desk.laptop)
	_cams.visible = not here.is_empty()
	while _cams.get_child_count() < here.size():
		Ui.label(_cams, "", 15, Ui.ACCENT)
	for i in _cams.get_child_count():
		var l: Label = _cams.get_child(i)
		l.visible = i < here.size()
		if l.visible:
			var part := all.copying(here[i])
			l.text = "%s:  %s,  battery %d %%" % [here[i].facts().name, "copying its film, %d %%" % roundi(part * 100.0) if part >= 0.0 else "recording" if here[i].eye.recording else "no film on it", roundi(here[i].battery * 100.0)]
