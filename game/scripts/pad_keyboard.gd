class_name PadKeyboard
extends CanvasLayer
## A keyboard on the screen for the controller. It types into whatever has the focus, with the events of a real one, so it
## also reaches the laptop, and shortcuts like Ctrl+S work. The pointer clicks its keys, the D-pad goes from key to key.

const KEY := 50.0  ## the size of one, with the gap
const GAP := 5.0
## [what it types, with Shift, how wide], or [name, Key, how wide]
const ROWS := [
	[["1", "!"], ["2", "@"], ["3", "#"], ["4", "$"], ["5", "%"], ["6", "^"], ["7", "&"], ["8", "*"], ["9", "("], ["0", ")"], ["-", "_"], ["=", "+"], ["Backspace", KEY_BACKSPACE, 2.0], ["(", "<"], [")", ">"]],
	[["q"], ["w"], ["e"], ["r"], ["t"], ["y"], ["u"], ["i"], ["o"], ["p"], ["[", "]"], ["\\", "|"], ["Del", KEY_DELETE, 1.0], ["Tab", KEY_TAB, 1.0], ["{", "`"], ["}", "~"]],
	[["a"], ["s"], ["d"], ["f"], ["g"], ["h"], ["j"], ["k"], ["l"], [";", ":"], ["\"", "'"], ["#", "%"], ["Enter", KEY_ENTER, 2.0], ["<", "&"], [">", "|"]],
	[["Shift", KEY_SHIFT, 1.5], ["z"], ["x"], ["c"], ["v"], ["b"], ["n"], ["m"], [",", ";"], [".", ":"], ["/", "?"], ["_", "-"], ["=", "+"], ["", KEY_UP, 1.0], ["Esc", KEY_ESCAPE, 1.5]],
	[["Ctrl", KEY_CTRL, 1.5], ["Space", KEY_SPACE, 9.5], ["Home", KEY_HOME, 1.25], ["", KEY_LEFT, 1.0], ["", KEY_DOWN, 1.0], ["", KEY_RIGHT, 1.0], ["End", KEY_END, 0.75]],
]
## What sketches are made of, while one is being written.
const WORDS := ["void ", "int ", "if (", "for (", "pinMode(", "digitalWrite(", "digitalRead(", "analogRead(", "delay(", "OUTPUT", "HIGH", "LOW"]

var pad: Gamepad
var open := false
var shift := false  ## for one key, as on a phone
var ctrl := false
var _sheet := Control.new()
var _keys := []  ## {"box", "says", "types", "key"}
var _down := {}  ## the key that is pressed right now
var _words := false
var _shut := 0.0  ## how long nothing has been there to type into


func _init() -> void:
	layer = 110
	add_child(_sheet)
	_sheet.theme = Ui.theme()
	_sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet.draw.connect(_paint)
	_sheet.visible = false


func show_up() -> void:
	open = true
	shift = false
	ctrl = false
	_shut = 0.0
	_lay_out()
	_sheet.visible = true
	_place()
	Sounds.play("click", pad.main.player.global_position, -20.0)


func put_away() -> void:
	open = false
	_sheet.visible = false
	_down = {}


func _lay_out() -> void:
	_keys.clear()
	_words = pad.pointer.focus() is CodeEdit
	var y := GAP * 2
	var wide := 16.0 * KEY
	if _words:
		var f: Font = _sheet.get_theme_default_font()
		var x := GAP * 2
		var room := WORDS.map(func(w): return f.get_string_size(w.strip_edges(), HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 14.0)
		var more: float = (wide - room.reduce(func(a, b): return a + b, 0.0) - GAP * (WORDS.size() - 1) - GAP) / WORDS.size()
		for i in WORDS.size():
			_keys.append({"box": Rect2(x, y, room[i] + more, KEY * 0.72), "says": WORDS[i].strip_edges(), "types": WORDS[i]})
			x += room[i] + more + GAP
		y += KEY * 0.72 + GAP
	for row in ROWS:
		var x := GAP * 2
		for k in row:
			var special: bool = k.size() > 1 and not k[1] is String
			var w: float = k[2] if special else 1.0
			var it := {"box": Rect2(x, y, w * KEY - GAP, KEY - GAP), "says": k[0]}
			if special:
				it.key = k[1]
			else:
				it.types = k[0]
				it.shifted = k[1] if k.size() > 1 else k[0].to_upper()
			_keys.append(it)
			x += w * KEY
		y += KEY
	_sheet.size = Vector2(wide + GAP * 3, y + GAP)


## At the bottom, or at the top when what is being typed would be behind it.
func _place() -> void:
	var all := _sheet.get_viewport_rect().size
	var line := pad.pointer.typing_at()
	var top := all.y - _sheet.size.y - 14
	if line > top - 12 and line > all.y / 2:
		top = 14.0
	var to := Vector2((all.x - _sheet.size.x) / 2, top).round()
	if to != _sheet.position:
		var with := has(pad.pointer.at)
		var by := to - _sheet.position
		_sheet.position = to
		if with:  # the pointer stays on its key
			pad.pointer.go_to(pad.pointer.at + by)


func _process(delta: float) -> void:
	if not open:
		return
	if not Gamepad.on or pad.where != "point":
		put_away()
		return
	_shut = 0.0 if pad.pointer.focus() else _shut + delta
	if _shut > 0.25 and not pad.asked_for_keys:
		put_away()
		return
	_place()
	_sheet.queue_redraw()


## Is this point of the screen on the keyboard?
func has(p: Vector2) -> bool:
	return open and Rect2(_sheet.position, _sheet.size).has_point(p)


func boxes() -> Array:
	return _keys.map(func(k): return Rect2(k.box.position + _sheet.position, k.box.size))


## The box of the key that types this, for the first one the pointer goes to and for tests.
func box_of(what: String) -> Rect2:
	for k in _keys:
		if k.says == what:
			return Rect2(k.box.position + _sheet.position, k.box.size)
	return Rect2()


func _at(p: Vector2) -> Dictionary:
	for k in _keys:
		if k.box.has_point(p - _sheet.position):
			return k
	return {}


## Clicks on the keyboard are for nobody else, or the laptop behind it would get them.
func _input(e: InputEvent) -> void:
	if not open or not e is InputEventMouse:
		return
	var p: Vector2 = e.position
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and _down:
		_down = {}
		get_viewport().set_input_as_handled()
	elif has(p):
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and e.pressed:
			_down = _at(p)
			if _down:
				_type(_down)
		get_viewport().set_input_as_handled()


func _type(k: Dictionary) -> void:
	Sounds.play("tap", pad.main.player.global_position, -30.0, 1.6)
	if k.has("types"):
		write(k.shifted if shift and k.has("shifted") else k.types)
	elif k.key == KEY_SHIFT:
		shift = not shift
		return
	elif k.key == KEY_CTRL:
		ctrl = not ctrl
		return
	else:
		stroke(k.key)
	shift = false
	ctrl = false


## Types a text, letter by letter.
func write(text: String) -> void:
	for ch in text:
		var code := KEY_SPACE if ch == " " else OS.find_keycode_from_string(ch.to_upper())
		_send(code, 0 if ctrl else ch.unicode_at(0))


func stroke(code: Key) -> void:
	_send(code, 32 if code == KEY_SPACE else 0)


func _send(code: Key, letter: int) -> void:
	for down in [true, false]:
		Gamepad.send_key(code, down, letter, ctrl, shift)


func _paint() -> void:
	var all := Rect2(Vector2.ZERO, _sheet.size)
	_sheet.draw_style_box(Ui.box(Color(0.05, 0.06, 0.07, 0.97), 10, Ui.LINE), all)
	var f: Font = _sheet.get_theme_default_font()
	var over := _at(pad.pointer.at)
	for k in _keys:
		var on: bool = k.get("key") == KEY_SHIFT and shift or k.get("key") == KEY_CTRL and ctrl
		var color := Ui.ACCENT.darkened(0.35) if k == _down or on else Ui.RAISED.lightened(0.14) if k == over else Ui.RAISED if k.has("types") else Ui.RAISED.darkened(0.25)
		_sheet.draw_style_box(Ui.box(color, 5, Ui.ACCENT if k == over else Color.TRANSPARENT), k.box)
		var says: String = k.shifted if shift and k.has("shifted") else k.says
		var mid: Vector2 = k.box.get_center()
		if says == "" and k.has("key"):
			var way: Vector2 = {KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN, KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT}[k.key] * 7.0
			_sheet.draw_colored_polygon(PackedVector2Array([mid + way, mid - way * 0.6 + way.orthogonal(), mid - way * 0.6 - way.orthogonal()]), Ui.INK)
			continue
		var size := 14 if says.length() > 1 else 20
		var room := f.get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, size)
		_sheet.draw_string(f, mid + Vector2(-room.x / 2, f.get_ascent(size) - room.y / 2), says, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Ui.INK)
		if k.has("shifted") and not shift and k.shifted != k.types.to_upper():
			_sheet.draw_string(f, k.box.position + Vector2(k.box.size.x - 13, 15), k.shifted, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Ui.DIM)
