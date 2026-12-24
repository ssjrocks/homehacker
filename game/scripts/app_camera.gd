class_name AppCamera
extends HBoxContainer
## The webcam program: a live picture, a record button, and the videos that were kept.

var desk: Desk
var _picture: TextureRect
var _button: Button
var _time: Label
var _list := VBoxContainer.new()
var _shown := -1


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(left)
	_picture = TextureRect.new()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_picture.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(_picture)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	left.add_child(row)
	_button = Ui.button(row, "Record", toggle)
	_button.custom_minimum_size = Vector2(140, 40)
	_time = Ui.label(row, "", 18)
	Ui.wrapped(left, "A video is up to a minute long. You can walk away while it records: show it a board that runs, or put the laptop down facing the launch pad and send up a rocket. The more there is to see, the more it earns.", 700, 14)
	var right := VBoxContainer.new()
	right.custom_minimum_size.x = 330
	add_child(right)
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


func _process(_d: float) -> void:
	var on := is_visible_in_tree() and desk.laptop.in_use
	webcam().watched = on
	if not on:
		return
	if _picture.texture == null:
		_picture.texture = webcam().texture()
	var rec := webcam().recording
	_button.text = "Stop" if rec else "Record"
	_time.text = "Recording  0:%02d of 1:00" % int(webcam().seconds) if rec else ""
	_time.add_theme_color_override("font_color", Ui.BAD)
	var videos: Array = desk.main.bank.videos
	var state: int = videos.size() * 1000 + desk.main.bank.waiting().size()
	if state != _shown:
		_shown = state
		PageKit.clear(_list)
		if videos.is_empty():
			Ui.wrapped(_list, "None yet.", 300)
		for i in range(videos.size() - 1, maxi(videos.size() - 21, -1), -1):
			PageTube.show_video(PageKit.card(_list, Vector2(8, 8)), videos[i])
