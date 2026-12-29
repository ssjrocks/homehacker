class_name PadPage
extends CanvasLayer
## The controller's page of the menu: what each button does, and what can be set. The sticks are shown as they arrive, so
## one sees whether a worn one stays inside the dead zone.

const WIDE := 860.0
const LETTERS := [["As it says itself", "auto"], ["A B X Y (Xbox)", "xbox"], ["Cross, circle (PlayStation)", "playstation"], ["B A Y X (Nintendo)", "nintendo"]]
const BUTTONS := [
	["Walking", "Left stick  walk\nRight stick  look around\n{L3} or {LB}  run\n{A}  jump\n{X}  use\n{Y}  pick up, put down\n{B}  leave, let go\n{RB}, D-pad  turn things\n{LT}  zoom\n{VIEW}  fly along\n{MENU}  menu"],
	["Transmitter", "Both sticks  as on a real one\n{RT} {LT}  or like this: gas and back,\n      with the left stick to steer\n{RB}  weapon, motors, autopilot\n{LB}  mowing\n{Y}  next receiver\n{VIEW}  camera behind it\n{B}  switch off\n\nScooter\n{RT} {LT}  ride, brake"],
	["Pointer", "Left stick  move it\n{A}  click, hold to drag\n{X}  right mouse button\nD-pad  the next thing to click\nRight stick  scroll, turn, pressed: move\n{RT} {LT}  closer, further\n{LB} {VIEW}  undo, redo\n{RB}  turn a piece\n{Y}  take it off\n{MENU}  keyboard\n{B}  back"],
]

var pad: Gamepad
var _back := ColorRect.new()
var _sticks := Control.new()
var _made := {}  ## the controls of the settings, by name


func _init() -> void:
	layer = 2


func _ready() -> void:
	var v: VBoxContainer = pad.main._free.get_parent()
	v.move_child(Ui.button(v, "Controller", show_up), pad.main._free.get_index())
	_back.color = Color(0.02, 0.03, 0.04, 0.72)
	_back.theme = Ui.theme()
	_back.visible = false
	add_child(_back)
	_back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var all := Ui.panel(_back, Control.PRESET_CENTER, 0)
	all.get_parent().grow_vertical = Control.GROW_DIRECTION_BOTH
	all.custom_minimum_size.x = WIDE
	Ui.label(all, "Controller", 24)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 26)
	all.add_child(row)
	for b in BUTTONS:
		var one := VBoxContainer.new()
		one.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(one)
		Ui.label(one, b[0], 16, Ui.ACCENT)
		Ui.label(one, b[1], 14)
	all.add_child(HSeparator.new())
	var low := HBoxContainer.new()
	low.add_theme_constant_override("separation", 26)
	all.add_child(low)
	var set_ := GridContainer.new()
	set_.columns = 2
	set_.add_theme_constant_override("h_separation", 16)
	set_.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	low.add_child(set_)
	_slider(set_, "Speed of looking", "speed", 0.3, 2.5, 0.05)
	_slider(set_, "Dead zone of the sticks", "dead", 0.03, 0.4, 0.01)
	_choice(set_, "Transmitter", "mode", [["Mode 2: power on the left stick", 2], ["Mode 1: power on the right stick", 1]])
	_choice(set_, "Names of the buttons", "letters", LETTERS)
	_check(set_, "Up and down the other way round", "inverted")
	_check(set_, "Walk with the right stick, look with the left one", "swapped")
	_check(set_, "Vibration", "shakes")
	_sticks.custom_minimum_size = Vector2(250, 130)
	_sticks.draw.connect(_draw_sticks)
	low.add_child(_sticks)
	Ui.button(all, "Back", put_away)


func _slider(parent: Node, says: String, what: String, lo: float, hi: float, step: float) -> void:
	Ui.label(parent, says, 14)
	_made[what] = Ui.slider(parent, lo, hi, step, pad.get(what), func(x): pad.set(what, x))


func _choice(parent: Node, says: String, what: String, from: Array) -> void:
	Ui.label(parent, says, 14)
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	for c in from:
		o.add_item(c[0])
	o.item_selected.connect(func(i):
		pad.set(what, from[i][1])
		Gamepad.words.say_anew())
	o.set_meta("from", from.map(func(c): return c[1]))
	parent.add_child(o)
	_made[what] = o


func _check(parent: Node, says: String, what: String) -> void:
	Ui.label(parent, says, 14)
	var c := CheckButton.new()
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(func(on):
		pad.set(what, on)
		if on and what == "shakes":
			pad.shake(0.6))
	parent.add_child(c)
	_made[what] = c


func show_up() -> void:
	for what in _made:
		var c: Control = _made[what]
		if c is OptionButton:
			c.select(c.get_meta("from").find(pad.get(what)))
		elif c is CheckButton:
			c.set_pressed_no_signal(pad.get(what))
		else:
			c.set_value_no_signal(pad.get(what))
	_back.visible = true


func put_away() -> void:
	_back.visible = false


func _input(e: InputEvent) -> void:
	if _back.visible and e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE and pad.pointer._menu() == null:
		put_away()
		get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if not _back.visible:
		return
	if pad.main.mode != "menu":
		put_away()
	_sticks.queue_redraw()


## Where the sticks are: grey inside the dead zone, where nothing happens.
func _draw_sticks() -> void:
	for i in 2:
		var mid := Vector2(62 + i * 126, 64)
		var at := Vector2(pad.axis(i * 2 as JoyAxis), pad.axis(i * 2 + 1 as JoyAxis))
		_sticks.draw_circle(mid, 56, Color(0.03, 0.04, 0.05))
		_sticks.draw_arc(mid, 56, 0, TAU, 48, Ui.LINE, 2.0, true)
		_sticks.draw_circle(mid, 56 * pad.dead, Color(1, 1, 1, 0.12))
		_sticks.draw_circle(mid + at.limit_length(1.0) * 50, 7, Ui.ACCENT if at.length() > pad.dead else Ui.DIM)
