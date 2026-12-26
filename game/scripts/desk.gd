class_name Desk
extends Control
## The laptop's desktop: a wallpaper, a taskbar and one window per program.

var laptop: Laptop
var main: Node
var ide: AppIde
var browser: AppBrowser
var data: AppData
var manual: AppManual
var camera: AppCamera
var miner: AppMiner
var wifi: AppWifi
var bluetooth: AppBluetooth
var circuits: AppCircuits

var _apps := {}
var _buttons := {}
var _clock: Label
var _net: Button
var _bars := SignalBars.new()
var _money: Label


func _ready() -> void:
	theme = Ui.theme()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var wall := TextureRect.new()
	var g := GradientTexture2D.new()
	g.gradient = Gradient.new()
	g.gradient.set_color(0, Color(0.05, 0.09, 0.13))
	g.gradient.set_color(1, Color(0.32, 0.17, 0.10))
	g.fill_to = Vector2(0.7, 1.0)
	wall.texture = g
	wall.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	wall.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(wall)
	ide = AppIde.new()
	browser = AppBrowser.new()
	data = AppData.new()
	manual = AppManual.new()
	camera = AppCamera.new()
	miner = AppMiner.new()
	wifi = AppWifi.new()
	bluetooth = AppBluetooth.new()
	circuits = AppCircuits.new()
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", Ui.box(Color(0.04, 0.05, 0.06, 0.97), 0, Color.TRANSPARENT, Vector2(10, 6)))
	add_child(bar)
	bar.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE, PRESET_MODE_MINSIZE)
	bar.grow_vertical = GROW_DIRECTION_BEGIN
	var row := HBoxContainer.new()
	bar.add_child(row)
	for a in [["Manual", manual], ["Sketchbook", ide], ["Circuits", circuits], ["Browser", browser], ["Data", data], ["Bluetooth", bluetooth], ["Camera", camera], ["Miner", miner]]:
		_add_app(row, a[0], a[1])
	for add in main.addons:
		for a in add.apps():
			_add_app(row, a[0], a[1])
	var gap := Control.new()
	gap.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(gap)
	_money = Ui.label(row, "", 14, Ui.ACCENT)
	row.add_child(_bars)
	_net = _add_app(row, "Wi-Fi", wifi)
	_net.add_theme_font_size_override("font_size", 14)
	_clock = Ui.label(row, "", 14)
	show_app("Manual")


func _add_app(row: Node, name_: String, app: Control) -> Button:
	var w := PanelContainer.new()
	w.add_theme_stylebox_override("panel", Ui.box(Color(0.075, 0.088, 0.102), 0, Color.TRANSPARENT, Vector2(12, 12)))
	w.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	w.offset_bottom = -46
	w.visible = false
	add_child(w)
	app.set("desk", self)
	w.add_child(app)
	_apps[name_] = w
	var b := Ui.button(row, name_, show_app.bind(name_))
	b.toggle_mode = true
	b.custom_minimum_size.x = 112
	_buttons[name_] = b
	return b


func show_app(name_: String) -> void:
	for a in _apps:
		_apps[a].visible = a == name_
		_buttons[a].set_pressed_no_signal(a == name_)


func let_go() -> void:
	var f := get_viewport().gui_get_focus_owner()
	if f:
		f.release_focus()


func _process(_d: float) -> void:
	_money.text = Bank.dollars(main.bank.money)
	var on: Dictionary = laptop.wifi.on
	_net.text = on.get("ssid", "Not connected")
	_bars.rssi = on.get("rssi", -100)
	_clock.text = "%02d:%02d" % [int(Game.clock / 3600.0) % 24, int(Game.clock / 60.0) % 60]
