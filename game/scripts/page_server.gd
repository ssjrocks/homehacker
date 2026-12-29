class_name PageServer
extends PanelContainer
## server/: what boards have told the garage's server, with a card for each topic, and a line to
## send something oneself.

const TINT := Color(0.12, 0.36, 0.33)
const CARD_WIDE := 372.0

var desk: Desk
var gear: NetGear
var _head: Label
var _who: Label
var _none: Label
var _cards := HFlowContainer.new()
var _by_topic := {}  ## topic to its card
var _topic := LineEdit.new()
var _text := LineEdit.new()
var _said: Label
var _wait := 0.0


func _ready() -> void:
	PageKit.paper(self)
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", 10)
	add_child(all)
	_head = PageKit.label(all, "", 28, TINT)
	_who = PageKit.label(all, "", 15, PageKit.SOFT)
	_none = Ui.wrapped(all, "Nobody has said anything yet. Upload the sketch mqtt_weather to a weather station, or send something yourself, below: for example garage/lamp and on.", 900, 16, PageKit.INK)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	all.add_child(scroll)
	_cards.size_flags_horizontal = SIZE_EXPAND_FILL
	_cards.add_theme_constant_override("h_separation", 14)
	_cards.add_theme_constant_override("v_separation", 14)
	scroll.add_child(_cards)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	all.add_child(row)
	PageKit.label(row, "Send")
	_field(row, _topic, "Topic, like garage/lamp", 300)
	_field(row, _text, "Text, like on", 260)
	PageKit.button(row, "Send", send)
	PageKit.button(row, "Remove topic", forget, Color(0.9, 0.9, 0.88))
	_said = PageKit.label(row, "", 14, PageKit.SOFT)


func _field(row: Node, f: LineEdit, hint: String, wide: float) -> void:
	f.placeholder_text = hint
	f.custom_minimum_size.x = wide
	f.text_submitted.connect(func(_t): send())
	row.add_child(f)


func show_server(g: NetGear) -> void:
	if g != gear:
		PageKit.clear(_cards)
		_by_topic.clear()
	gear = g
	_wait = 0.0
	refresh()


func send() -> void:
	var topic := _topic.text.strip_edges()
	if not is_instance_valid(gear) or topic == "":
		_said.text = "It needs a topic: a name you make up."
	elif BoardSim.server_send(gear.uid, topic, _text.text, true):
		_said.text = "Sent."
	else:
		_said.text = "A topic has no + or # in it."
	refresh()


func forget() -> void:
	if is_instance_valid(gear):
		BoardSim.server_forget(gear.uid, _topic.text.strip_edges())
	_said.text = ""
	refresh()


func refresh() -> void:
	if not is_instance_valid(gear):
		return
	var s: Dictionary = BoardSim.server_state(gear.uid)
	var there: bool = gear.host != "" and desk.main.network.servers(desk.laptop.wifi.on.get("lan", 0)).values().has(gear)
	_head.text = ("Power meter" if gear.called else "Home server") + ("" if there else ", no answer")
	if not there:
		_who.text = "It is switched off, or no longer on this network. This is what it said last."
		return
	var n: int = s.clients.size()
	_who.text = "%s at %s.   %s" % [gear.host, gear.ip, "No board is connected." if n == 0 else "%s: %s" % [Ui.count(n, "board"), ", ".join(s.clients)]]
	_none.visible = s.topics.is_empty()
	var seen := {}
	for t in s.topics:
		seen[t.topic] = true
		if not _by_topic.has(t.topic):
			var c := TopicCard.new(t.topic, self)
			_by_topic[t.topic] = c
			_cards.add_child(c)
			_cards.move_child(c, s.topics.find(t))  # they come in the order of the alphabet
		_by_topic[t.topic].tell(t)
	for t in _by_topic.keys():
		if not seen.has(t):
			_by_topic[t].queue_free()
			_by_topic.erase(t)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait < 0.0 and is_visible_in_tree():
		_wait = 0.25
		refresh()


## What was last said about one thing. A click puts its name in the line below.
class TopicCard:
	extends PanelContainer

	var topic := ""
	var _value: Label
	var _age: Label
	var _curve := Curve_.new()
	var _switch: Button
	var _now := ""

	func _init(t: String, page: PageServer) -> void:
		topic = t
		custom_minimum_size.x = CARD_WIDE
		add_theme_stylebox_override("panel", Ui.box(PageKit.CARD, 8, PageKit.EDGE, Vector2(14, 10)))
		mouse_default_cursor_shape = CURSOR_POINTING_HAND
		gui_input.connect(func(e):
			if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
				page._topic.text = topic
				page._text.grab_focus())
		var v := VBoxContainer.new()
		v.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(v)
		var top := HBoxContainer.new()
		top.mouse_filter = MOUSE_FILTER_IGNORE
		v.add_child(top)
		var name_ := PageKit.label(top, topic, 15, TINT)
		name_.size_flags_horizontal = SIZE_EXPAND_FILL
		name_.clip_text = true
		_age = PageKit.label(top, "", 13, PageKit.SOFT)
		var mid := HBoxContainer.new()
		mid.mouse_filter = MOUSE_FILTER_IGNORE
		v.add_child(mid)
		_value = PageKit.label(mid, "", 26)
		_value.size_flags_horizontal = SIZE_EXPAND_FILL
		_value.clip_text = true
		_switch = PageKit.button(mid, "", func():
			BoardSim.server_send(page.gear.uid, topic, "off" if _now == "on" else "on", true)
			page.refresh())
		_curve.custom_minimum_size.y = 64
		_curve.mouse_filter = MOUSE_FILTER_IGNORE
		v.add_child(_curve)

	func tell(t: Dictionary) -> void:
		_now = t.text
		_value.text = t.text if t.text != "" else "(empty)"
		_age.text = "now" if t.age < 1.5 else "%d s ago" % roundi(t.age) if t.age < 90 else "%d min ago" % roundi(t.age / 60.0)
		_switch.visible = t.text in ["on", "off"]
		_switch.text = "Turn off" if t.text == "on" else "Turn on"
		_curve.visible = t.curve.size() > 1
		_curve.points = t.curve
		_curve.queue_redraw()


## The numbers of a topic over time, with the lowest and the highest at the side.
class Curve_:
	extends Control

	const SIDE := 58.0
	var points := PackedVector2Array()

	func _draw() -> void:
		if points.size() < 2:
			return
		var low := points[0].y
		var high := points[0].y
		for p in points:
			low = minf(low, p.y)
			high = maxf(high, p.y)
		var flat := high - low < 1e-6
		var from := points[0].x
		var span := maxf(points[-1].x - from, 0.001)
		var line := PackedVector2Array()
		for p in points:
			var up := 0.5 if flat else (p.y - low) / (high - low)
			line.append(Vector2((p.x - from) / span * (size.x - SIDE), size.y - 6 - up * (size.y - 12)))
		draw_polyline(line, TINT, 2.0, true)
		draw_circle(line[-1], 3.5, TINT)
		var font := get_theme_default_font()
		for e in ([[high, 0.5]] if flat else [[high, 0.0], [low, 1.0]]):
			draw_string(font, Vector2(size.x - SIDE + 10, 12 + e[1] * (size.y - 16)), String.num(e[0], 2), HORIZONTAL_ALIGNMENT_LEFT, SIDE - 10, 12, PageKit.SOFT)
