class_name AppBluetooth
extends VBoxContainer
## The laptop's Bluetooth: what is in reach, and a conversation with one of them. Boards and HC-05
## modules with a serial port get a terminal, other Low Energy devices a list of their values.

const NAMES := {
	"180F": "Battery", "2A19": "Battery level", "180A": "About the device", "2A29": "Maker", "2A24": "Model", "181A": "Environment",
	"2A6E": "Temperature", "2A6F": "Humidity", "1800": "General", "2A00": "Name", "2A01": "Appearance", "1801": "Services",
}  ## numbers that the standard gives

var desk: Desk
var text := ""  ## all that was said on the terminal
var _now: Label
var _list := VBoxContainer.new()
var _talk := VBoxContainer.new()
var _values := VBoxContainer.new()
var _screen := TextEdit.new()
var _line := LineEdit.new()
var _pins := {}  ## address to the PIN that was typed for it
var _shown := []
var _seen := []
var _wait := 0.0
var _state := {"stage": 0, "failed": ""}


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	Ui.label(self, "Bluetooth", 26)
	_now = Ui.wrapped(self, "", 900, 16, Ui.INK)
	var row := HBoxContainer.new()
	row.size_flags_vertical = SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 24)
	add_child(row)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 560
	row.add_child(left)
	Ui.label(left, "In reach", 17)
	_list.add_theme_constant_override("separation", 6)
	left.add_child(_list)
	Ui.wrapped(left, "A board shows up here when its sketch starts Bluetooth, with MakerBluetooth.h for example. A board without Bluetooth, like a Nano, needs an HC-05 module. Bluetooth reaches about 20 metres.", 540)
	_talk.size_flags_horizontal = SIZE_EXPAND_FILL
	_talk.visible = false
	row.add_child(_talk)
	_screen.editable = false
	_screen.size_flags_vertical = SIZE_EXPAND_FILL
	_screen.add_theme_font_override("font", Ui.mono())
	_screen.add_theme_color_override("font_readonly_color", Ui.INK)
	_talk.add_child(_screen)
	var bottom := HBoxContainer.new()
	_talk.add_child(bottom)
	_line.placeholder_text = "Type something and press Enter"
	_line.size_flags_horizontal = SIZE_EXPAND_FILL
	_line.text_submitted.connect(send)
	bottom.add_child(_line)
	Ui.button(bottom, "Send", func(): send(_line.text))
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_values.size_flags_horizontal = SIZE_EXPAND_FILL
	_values.add_theme_constant_override("separation", 8)
	scroll.add_child(_values)
	scroll.visible = false
	row.add_child(scroll)


## This computer's number among everything that has a radio.
func me() -> int:
	return Network.LAPTOP + desk.main.computers.find(desk.laptop)


func ready_() -> bool:
	return _state.stage == 3


func connect_to(addr: String, le: bool, pin := "1234") -> void:
	text = ""
	_screen.text = ""
	PageKit.clear(_values)
	_values.set_meta("ids", [])
	_pins[addr] = pin
	BoardSim.bt_connect(me(), addr, pin, le)
	_look()
	fill()


func disconnect_() -> void:
	BoardSim.bt_close(me())
	_look()
	fill()


func send(what: String) -> void:
	if not ready_():
		return
	_line.clear()
	BoardSim.bt_send(me(), (what + "\n").to_utf8_buffer())
	_say("> " + what + "\n")


func _say(t: String) -> void:
	if text and not text.ends_with("\n") and t.begins_with("> "):
		text += "\n"
	text = (text + t).right(20000)
	_screen.text = text
	_screen.scroll_vertical = _screen.get_line_count()


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or not (is_visible_in_tree() or _state.stage > 0):
		return
	_wait = 0.25
	_look()
	if is_visible_in_tree():
		_seen = BoardSim.bt_seen(me())
		var now := _seen.map(func(s): return [s.addr, s.name, s.open]) + [_state.stage]
		if now != _shown:
			_shown = now
			fill()
		else:
			for r in _list.get_children():
				for s in _seen:
					if r.get_meta("addr", "") == s.addr:
						r.get_meta("bars").rssi = s.rssi


func _look() -> void:
	_state = BoardSim.bt_state(me())
	var name_: String = _state.get("name", "")
	if name_ == "":
		name_ = _state.get("addr", "")
	_now.text = ["Not connected." if _state.failed == "" else _state.failed, "Calling %s..." % name_, "Connected to %s. Asking what it can do..." % name_, "Connected to %s." % name_][_state.stage]
	_now.add_theme_color_override("font_color", Ui.BAD if _state.failed else Ui.GOOD if ready_() else Ui.ACCENT)
	_talk.visible = ready_() and _state.serial
	_values.get_parent().visible = ready_() and not _state.serial
	if ready_() and _state.serial:
		var came: String = BoardSim.bt_take(me()).get_string_from_utf8().replace("\r", "")
		if came:
			_say(came)
	elif ready_():
		_show_values()


func fill() -> void:
	PageKit.clear(_list)
	if _state.stage > 0:
		var row := _row("%s" % (_state.name if _state.get("name", "") else _state.addr), "connected" if ready_() else "connecting", null, true)
		Ui.button(row, "Disconnect", disconnect_)
	for s in _seen:
		if _state.stage > 0 and s.addr == _state.addr:
			continue
		var bars := SignalBars.new(s.rssi)
		var row := _row(s.name if s.name else "(no name)", "Low Energy" if s.le else "Classic", bars, false)
		row.get_parent().set_meta("addr", s.addr)
		row.get_parent().set_meta("bars", bars)
		if not s.open:
			Ui.label(row, "only tells", 14, Ui.DIM)
			continue
		var pin: LineEdit = null
		if not s.le:
			Ui.label(row, "PIN", 14, Ui.DIM)
			pin = LineEdit.new()
			pin.text = _pins.get(s.addr, "1234")
			pin.custom_minimum_size.x = 70
			pin.text_submitted.connect(func(t): connect_to(s.addr, false, t))
			row.add_child(pin)
		Ui.button(row, "Connect", func(): connect_to(s.addr, s.le, pin.text if pin else ""))
	if _list.get_child_count() == 0:
		Ui.label(_list, "Nothing shows itself.", 15, Ui.DIM)


func _row(name_: String, kind: String, bars: Control, here: bool) -> HBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.box(Ui.RAISED, 6, Ui.ACCENT if here else Ui.LINE, Vector2(14, 8)))
	_list.add_child(p)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	p.add_child(row)
	if bars:
		row.add_child(bars)
	var t := Ui.label(row, name_, 17)
	t.size_flags_horizontal = SIZE_EXPAND_FILL
	t.clip_text = true
	Ui.label(row, kind, 14, Ui.DIM)
	return row


# ---- values of a Low Energy device

static func readable(value: PackedByteArray) -> String:
	if value.is_empty():
		return "-"
	if Array(value).all(func(b): return b >= 32 and b < 127):
		return value.get_string_from_ascii()
	return value.hex_encode().to_upper() + ("   (%d)" % value.decode_u8(0) if value.size() == 1 else "   (%d)" % value.decode_s16(0) if value.size() == 2 else "")


func _show_values() -> void:
	var ids: Array = _state.entries.map(func(e): return e.handle)
	if _values.get_meta("ids", []) != ids:
		_values.set_meta("ids", ids)
		PageKit.clear(_values)
		var service := ""
		for e in _state.entries:
			if e.service != service:
				service = e.service
				Ui.label(_values, NAMES.get(service, "Service " + service), 15, Ui.ACCENT)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			_values.add_child(row)
			var t := Ui.label(row, NAMES.get(e.id, e.id.left(8)), 14)
			t.custom_minimum_size.x = 130
			var v := Ui.label(row, "", 15)
			v.size_flags_horizontal = SIZE_EXPAND_FILL
			v.clip_text = true
			row.set_meta("handle", e.handle)
			row.set_meta("value", v)
			if e.can & 2:
				Ui.button(row, "Read", func(): BoardSim.bt_read(me(), e.handle))
			if e.can & 48:
				var follow := CheckButton.new()
				follow.text = "Follow"
				follow.focus_mode = FOCUS_NONE
				follow.toggled.connect(func(on): BoardSim.bt_follow(me(), e.handle, on))
				row.add_child(follow)
			if e.can & 12:
				var f := LineEdit.new()
				f.placeholder_text = "Write"
				f.custom_minimum_size.x = 110
				f.text_submitted.connect(func(s):
					BoardSim.bt_write(me(), e.handle, s.to_utf8_buffer())
					f.clear())
				row.add_child(f)
	for row in _values.get_children():
		if row.has_meta("handle"):
			for e in _state.entries:
				if e.handle == row.get_meta("handle"):
					row.get_meta("value").text = readable(e.value)
