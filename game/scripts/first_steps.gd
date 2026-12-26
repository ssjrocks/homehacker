class_name FirstSteps
extends Addon
## The gentle start of a new garage: one small step after the other, from the first LED to the first
## flight. Lessons has the steps. This shows them on a card, points at what is meant, and remembers how
## far the player got. It never appears by itself in a garage that was there before.

const WIDE := 322.0
const EDGE := 16.0
const PATIENCE := 1.4  ## seconds that something is wrong before the card says so
const PRAISE := 9.0  ## seconds

var lessons: Lessons
var on := false
var at := 0  ## of lessons.steps

var _did := []  ## the steps that the player really took, without those skipped
var _asked := true  ## whether the player has said if they want this
var _layer := CanvasLayer.new()
var _marks := Control.new()  ## what is pointed at
var _card := PanelContainer.new()
var _part: Label
var _count: Label
var _bars := Control.new()
var _praise: Label
var _title: Label
var _text := RichTextLabel.new()
var _way: Label
var _wrong: Label
var _keys: Label
var _buttons := HBoxContainer.new()
var _ask: Control  ## the panel in the middle: the question at the start, or the end
var _point := {}
var _look := 0.0
var _trouble := ""  ## what is wrong, and since when
var _trouble_at := 0.0
var _praise_until := 0.0
var _note := ""  ## stays as trouble until something is done about it
var _in_air: RocketNode
var _end_in := -1.0
var _pulse := 0.0


func key() -> String:
	return "first_steps"


func start() -> void:
	lessons = Lessons.new(main)
	_layer.layer = 4  # over the panels, under the messages
	add_child(_layer)
	_marks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_marks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_marks.theme = Ui.theme()
	_marks.draw.connect(_draw_marks)
	_layer.add_child(_marks)
	_build_card()
	_show()


func fresh() -> void:
	if not SelfCheck.wanted():
		_asked = false
		ask.call_deferred()


func to_save() -> Variant:
	return {"asked": _asked, "on": on, "at": lessons.steps[at].id, "did": _did, "board": lessons.number(), "height": lessons.height}


func from_save(d: Variant) -> void:
	at = maxi(lessons.find(d.at), 0)
	lessons.height = d.height
	_did = d.did
	lessons.set_number(int(d.board))
	_asked = d.asked
	if not _asked:
		ask.call_deferred()
	elif d.on:
		on = true
		_show()


# ---- beginning and end

## The question a new garage starts with.
func ask() -> void:
	if _asked or _ask:
		return
	var v := _middle("Welcome to your garage")
	Ui.wrapped(v, "Here you wire up electronics, write programs for them, and fly them on rockets that you built yourself. The parts behave as they do on a real workbench.", 470, 16, Ui.INK)
	Ui.wrapped(v, "Never done any of that? The first steps take you from an LED to your first launch, one small thing at a time. You can skip any of them, and leave at any moment.", 470, 16, Ui.INK)
	var row := HBoxContainer.new()
	v.add_child(row)
	_strong(Ui.button(row, "Show me the first steps", begin))
	Ui.button(row, "I'll look around by myself", leave).custom_minimum_size.y = 42
	Ui.wrapped(v, "The manual on the laptop has all of it as well, and starts the first steps whenever you like.", 470, 14)


## Starts at one of the parts, 0 for the first.
func begin(part := 0) -> void:
	_close_ask()
	if main.mode == "laptop":
		main.close_laptop()
	_asked = true
	on = true
	at = lessons.start_of(part)
	lessons.board()  # picks one
	lessons.forget()
	lessons.try_again()
	_praise_until = 0.0
	_clear_trouble()
	_show()


func leave() -> void:
	var was := on or not _asked
	_close_ask()
	_asked = true
	on = false
	_end_in = -1.0
	_show()
	_restore_laptop()
	if was:
		main.toast("The manual on the laptop tells you how everything works. It also starts the first steps, should you want them later.", 7.0)


func skip() -> void:
	_go(at + 1)
	_praise_until = 0.0
	_show()


func skip_part() -> void:
	var part: int = lessons.steps[at].part
	if part + 1 < Lessons.PARTS.size():
		_go(lessons.start_of(part + 1))
		_praise_until = 0.0
		_show()
	else:
		leave()


func _finish() -> void:
	on = false
	_show()
	_restore_laptop()
	var v := _middle("You did it" if "flight" in _did else "That's all of it")
	var made := []
	for m in [["look", "an LED that blinks"], ["faster", "a program you changed"], ["cover", "a light that feels the dark"], ["flight", "a rocket that went %.0f m high" % lessons.height]]:
		if m[0] in _did:
			made.append(m[1])
	if made:
		var last: String = made.pop_back()
		var all: String = ", ".join(made) + (" and " if made else "") + last
		Ui.wrapped(v, all[0].to_upper() + all.substr(1) + ". Everything else in this garage works the same way: parts, a sketch, and a look at what it does.", 470, 16, Ui.INK)
	Ui.wrapped(v, "Some things to try next. The manual on the laptop has a page for each:\n\u2022  A flight logger that rides in the nose and measures the height\n\u2022  A parachute, and a weather station\n\u2022  Making videos of what you build, to pay for more parts", 470, 16, Ui.INK)
	_strong(Ui.button(v, "Carry on", func():
		_close_ask()
		main._set_mode("walk")))


## A panel in the middle of the screen that has the player's mouse and keys.
func _middle(title: String) -> VBoxContainer:
	main._set_mode("first_steps")
	_ask = ColorRect.new()
	_ask.color = Color(0.02, 0.03, 0.04, 0.55)
	_ask.theme = Ui.theme()
	_ask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_ask)
	var v := Ui.panel(_ask, Control.PRESET_CENTER, 0)
	v.get_parent().add_theme_stylebox_override("panel", Ui.box(Ui.BACK, 10, Ui.LINE, Vector2(30, 26)))
	v.get_parent().grow_vertical = Control.GROW_DIRECTION_BOTH
	v.add_theme_constant_override("separation", 14)
	Ui.label(v, title, 28)
	return v


func _strong(b: Button) -> void:
	b.custom_minimum_size = Vector2(0, 42)
	b.add_theme_stylebox_override("normal", Ui.box(Ui.ACCENT, 6, Color.TRANSPARENT, Vector2(18, 8)))
	b.add_theme_stylebox_override("hover", Ui.box(Ui.ACCENT.lightened(0.2), 6, Color.TRANSPARENT, Vector2(18, 8)))
	b.add_theme_stylebox_override("pressed", Ui.box(Ui.ACCENT.darkened(0.15), 6, Color.TRANSPARENT, Vector2(18, 8)))
	for c in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(c, Color(0.1, 0.07, 0.03))


func _close_ask() -> void:
	if _ask:
		_ask.queue_free()
		_ask = null
		main._set_mode("walk")


# ---- the card

func _build_card() -> void:
	_card.theme = Ui.theme()
	_card.add_theme_stylebox_override("panel", Ui.box(Color(0.075, 0.09, 0.105, 0.97), 10, Ui.ACCENT.darkened(0.35), Vector2(16, 13)))
	_layer.add_child(_card)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = WIDE - 32
	_card.add_child(v)
	var row := HBoxContainer.new()
	v.add_child(row)
	_part = Ui.label(row, "", 14, Ui.ACCENT)
	_part.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count = Ui.label(row, "", 14, Ui.DIM)
	_bars.custom_minimum_size.y = 5
	_bars.draw.connect(_draw_bars)
	v.add_child(_bars)
	_praise = Ui.wrapped(v, "", WIDE - 32, 15, Ui.GOOD)
	_title = Ui.label(v, "", 20)
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.custom_minimum_size.x = WIDE - 32
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.add_theme_font_size_override("normal_font_size", 15)
	_text.add_theme_font_size_override("bold_font_size", 15)
	_text.add_theme_color_override("default_color", Ui.INK.darkened(0.08))
	v.add_child(_text)
	_way = Ui.wrapped(v, "", WIDE - 32, 15, Color(0.62, 0.82, 1.0))
	_wrong = Ui.wrapped(v, "", WIDE - 32, 15, Color(1.0, 0.86, 0.66))
	_wrong.add_theme_stylebox_override("normal", Ui.box(Color(0.34, 0.19, 0.05), 6, Ui.ACCENT.darkened(0.3), Vector2(10, 8)))
	v.add_child(_buttons)
	for b in [["Skip step", skip], ["Skip part", skip_part], ["Leave", leave]]:
		var button := Ui.button(_buttons, b[0], b[1])
		button.add_theme_font_size_override("font_size", 13)
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_keys = Ui.label(v, "Esc  to skip a step, or to leave", 13, Ui.DIM)


func _draw_bars() -> void:
	var n := Lessons.PARTS.size()
	var wide := (_bars.size.x - 6.0 * (n - 1)) / n
	for i in n:
		var all: Array = lessons.steps.filter(func(s): return s.part == i)
		var gone: int = range(at).filter(func(k): return lessons.steps[k].part == i).size()
		var r := Rect2(i * (wide + 6.0), 0, wide, 4)
		_bars.draw_rect(r, Ui.LINE)
		_bars.draw_rect(Rect2(r.position, Vector2(wide * gone / all.size(), 4)), Ui.GOOD if gone == all.size() else Ui.ACCENT)


## Fills in the step.
func _show() -> void:
	_card.visible = on
	_marks.visible = on
	_point = {}
	if not on:
		return
	var s: Dictionary = lessons.steps[at]
	_part.text = Lessons.PARTS[s.part]
	_count.text = "%d of %d" % [at - lessons.start_of(s.part) + 1, lessons.steps.filter(func(o): return o.part == s.part).size()]
	_title.text = s.title
	_text.text = s.text
	_bars.queue_redraw()
	# What this step is about should be on the list without searching.
	var kind: String = {"chip": "esp32c3", "resistor": "resistor", "led": "led", "sensor": "ldr", "divider": "resistor"}.get(s.id, "")
	if kind and main._editor:
		_scroll_to(main._editor._part_buttons[kind])
	_refresh()


func _scroll_to(b: Control) -> void:
	var n := b.get_parent()
	while n and not n is ScrollContainer:
		n = n.get_parent()
	if n:
		n.ensure_control_visible.call_deferred(b)


## How to get to where the step happens, from where the player is.
func _directions() -> String:
	var s: Dictionary = lessons.steps[at]
	var m: String = main.mode
	if m == "bench" and (s.where == "bench" or s.id == "bench") and not lessons.at_mine():
		return "This is another one of your boards. Press Esc, look at the one with the sign, and press F."
	if m == s.where or m == "walk" and s.where == "" or m in ["menu", "gear"]:
		return ""
	var up: String = {"laptop": "Press Esc to get up from the laptop. ", "bench": "Press Esc to get up from the workbench. ", "rocket": "Press Esc when you are done here. "}.get(m, "")
	var held := "Put down what you are holding, with E. " if m == "walk" and main.player.held and not (s.where == "rocket" and main.player.held is RocketNode) else ""
	return up + held + {"bench": "Look at your board and press F.", "laptop": "Look at the laptop and press F.", "rocket": "Look at the rocket and press F.", "": ""}[s.where]


func _refresh() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	var free: bool = main.mode != "walk"
	_buttons.visible = free
	_keys.visible = not free
	_praise.visible = now < _praise_until
	var way := _directions()
	_way.visible = way != ""
	_way.text = way
	var wrong := _note if _note else _trouble if now - _trouble_at > PATIENCE else ""
	_wrong.visible = wrong != ""
	_wrong.text = wrong
	_card.reset_size()
	_place()


func _place() -> void:
	var all := _marks.size
	var x := all.x - _card.size.x - EDGE
	if main.mode == "rocket":  # that panel is on the right, and at the workbench there is one on the left as well
		x = EDGE if main._panel.bench == null else (all.x - _card.size.x) / 2
	_card.position = Vector2(x, all.y - _card.size.y - EDGE)


# ---- step by step

func _go(to: int) -> void:
	_clear_trouble()
	if to >= lessons.steps.size():
		_end_in = 0.0
		return
	var before: int = lessons.steps[at].part
	at = to
	if lessons.steps[at].id in ["look", "faster", "cover"]:
		lessons.forget()
	if lessons.steps[at].part != before:
		Sounds.tell("coin", -20.0)


func _clear_trouble() -> void:
	_trouble = ""
	_note = ""
	_trouble_at = Time.get_ticks_msec() / 1000.0


func _process(delta: float) -> void:
	_pulse += delta
	if lessons == null:
		return
	if not on:
		return
	lessons.watch(delta)
	_follow_flight()
	_step_back_from_laptop()
	if _end_in >= 0.0:
		_end_in += delta
		if _end_in > 3.5 and main.mode == "walk" and not main._chase.current:
			_end_in = -1.0
			_finish()
		return
	_look -= delta
	if _look < 0.0:
		_look = 0.12
		_check()
	_marks.queue_redraw()


func _check() -> void:
	var said := ""
	var from := at
	while on and _end_in < 0.0 and lessons.steps[at].done.call():
		said = lessons.steps[at].said
		if not lessons.steps[at].id in _did:
			_did.append(lessons.steps[at].id)
		_go(at + 1)
	if _end_in >= 0.0:
		_card.visible = false
		_marks.visible = false
		return
	if at != from:
		Sounds.tell("click", -16.0)
		_praise.text = said
		_praise_until = Time.get_ticks_msec() / 1000.0 + PRAISE
		_show()
	var why: String = lessons.steps[at].why.call()
	if why != _trouble:
		_trouble = why
		_trouble_at = Time.get_ticks_msec() / 1000.0
	_point = _pointed()
	_refresh()


func _follow_flight() -> void:
	if main.rocket.flying:
		_in_air = main.rocket
	elif _in_air:
		lessons.landed(_in_air.last_flight)
		_in_air = null
		if lessons.again() and lessons.steps[at].id in ["launch", "flight"]:
			var why := lessons.steps[lessons.find("flight")].why.call() as String
			lessons.try_again()
			_go(lessons.find("rocket"))
			_praise_until = 0.0
			_note = why
			_show()


## What to point at now: what the step says, or the way to it.
func _pointed() -> Dictionary:
	var s: Dictionary = lessons.steps[at]
	if main.mode == "walk":
		match s.where:
			"bench": return lessons.at_board()
			"laptop": return lessons.at_laptop()
		return s.point.call()
	if main.mode == s.where and s.where != "rocket":
		return s.point.call()
	return {}


# ---- the laptop, seen from further back so that the card has room next to it

func _step_back_from_laptop() -> void:
	if main.mode != "laptop":
		return
	var l: Laptop = main._using
	var all := _marks.size
	var t := tan(deg_to_rad(l.cam.fov / 2)) * 2.0
	var near := l._screen.y / t * 1.05
	var z := maxf(near, l._screen.x * all.y / (t * (all.x - WIDE - EDGE * 3)))
	l.cam.position.z = z
	l.cam.h_offset = (WIDE + EDGE) / 2 * z * t / all.y if z > near * 0.999 else 0.0


func _restore_laptop() -> void:
	for l in main.computers:
		l.cam.position.z = l._screen.y / 2 / tan(deg_to_rad(l.cam.fov / 2)) * 1.05
		l.cam.h_offset = 0.0


## At the laptop all keys and clicks go to its screen, except those on the card.
func _input(e: InputEvent) -> void:
	if _ask and e is InputEventKey and e.pressed and not e.echo:
		var first: Array = _ask.find_children("*", "Button", true, false)
		if e.physical_keycode in [KEY_ENTER, KEY_KP_ENTER]:
			first[0].pressed.emit()
			get_viewport().set_input_as_handled()
		elif e.physical_keycode == KEY_ESCAPE:
			first[-1].pressed.emit()
			get_viewport().set_input_as_handled()
	elif on and main.mode == "laptop" and _card.visible and e is InputEventMouseButton and _card.get_global_rect().has_point(e.position):
		if e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			for b in _buttons.get_children():
				if b.get_global_rect().has_point(e.position):
					b.pressed.emit()
		get_viewport().set_input_as_handled()


# ---- pointing

func _draw_marks() -> void:
	var glow := 0.5 + 0.5 * sin(_pulse * 5.0)
	var color := Ui.ACCENT.lightened(0.25 * glow)
	if _point.get("control") and is_instance_valid(_point.control) and _point.control.is_visible_in_tree():
		_frame(_seen_part(_point.control), color, glow)
	elif _point.get("desk") and is_instance_valid(_point.desk) and main.mode == "laptop":
		var r: Rect2 = _point.get("rect", _point.desk.get_global_rect())
		var a := _on_glass(r.position)
		_frame(Rect2(a, _on_glass(r.end) - a), color, glow)
	elif _point.has("part") and main._editor.board:
		var b: ProtoBoard = main._editor.board
		var d := b.find(_point.part)
		if d and not main._editor.tool == "select" or d and _point.size() == 1:
			var f := b.footprint(d)
			_ring(main._editor.cam.unproject_position(b.to_global(b.place(f.get_center()))), 26.0 + 5.0 * glow, color)
	elif _point.has("holes") and main._editor.board:
		var b: ProtoBoard = main._editor.board
		for h in _point.holes:
			if h.x >= 0:
				_ring(main._editor.cam.unproject_position(b.to_global(b.hole_pos(h.x, h.y))), 11.0 + 4.0 * glow, color)
	elif _point.has("at") and main.mode == "walk":
		_signpost(_point.at, _point.name, color)


## Only what shows of a control inside a list that scrolls.
func _seen_part(c: Control) -> Rect2:
	var r := c.get_global_rect()
	var n := c.get_parent()
	while n is Control:
		if n is ScrollContainer:
			r = r.intersection(n.get_global_rect())
		n = n.get_parent()
	return r


func _on_glass(at_: Vector2) -> Vector2:
	var l: Laptop = main._using
	var on_ := at_ / Vector2(Laptop.DESK)
	return l.cam.unproject_position(l._glass.to_global(Vector3((on_.x - 0.5) * l._screen.x, (0.5 - on_.y) * l._screen.y, 0)))


func _frame(r: Rect2, color: Color, glow: float) -> void:
	if r.size.x < 2.0 or r.size.y < 2.0:
		return
	var s := StyleBoxFlat.new()
	s.draw_center = false
	s.border_color = color
	s.set_border_width_all(3)
	s.set_corner_radius_all(8)
	s.shadow_color = Color(color, 0.35)
	s.shadow_size = roundi(3.0 + 5.0 * glow)
	_marks.draw_style_box(s, r.grow(4.0 + 2.0 * glow))


func _ring(p: Vector2, radius: float, color: Color) -> void:
	_marks.draw_arc(p, radius, 0, TAU, 40, Color(0, 0, 0, 0.5), 5.5, true)
	_marks.draw_arc(p, radius, 0, TAU, 40, color, 3.0, true)


## A sign over something in the world. What is out of sight gets it at the edge of the screen, with an arrow.
func _signpost(there: Vector3, name_: String, color: Color) -> void:
	var cam: Camera3D = main.player.cam
	if not cam.current:
		return
	var all := _marks.size
	var room := Rect2(Vector2(110, 130), all - Vector2(220, 330))
	var local := cam.global_transform.affine_inverse() * there
	var p := cam.unproject_position(there) if local.z < -0.05 else Vector2.INF
	var side := 0.0
	if not p.is_finite() or not Rect2(Vector2.ZERO, all).grow(-20).has_point(p):
		side = signf(local.x) if absf(local.x) > 0.05 or local.z > 0.0 else 0.0
		side = side if side != 0.0 or local.z < 0.0 else 1.0
		p = Vector2(room.position.x if side < 0 else room.end.x if side > 0 else p.x, clampf(p.y if p.is_finite() else all.y / 2, room.position.y, room.end.y))
	var far := cam.global_position.distance_to(there)
	var lines := name_.split("\n")
	if far > 4.0 and lines.size() == 1:
		lines.append("%d m" % roundi(far))
	var font := _marks.get_theme_default_font()
	p.y -= 14.0 + 3.0 * sin(_pulse * 4.0)
	var wide := 0.0
	for l in lines:
		wide = maxf(wide, font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x)
	var tall := 21.0 * lines.size()
	var box := Rect2(p - Vector2(wide / 2 + 12, tall + 20), Vector2(wide + 24, tall + 10))
	if side != 0.0:
		box.position.y = p.y - box.size.y / 2
	_marks.draw_style_box(Ui.box(Color(0.05, 0.06, 0.07, 0.85), 7, color), box)
	for i in lines.size():
		_marks.draw_string(font, box.position + Vector2(12, 20 + 21 * i), lines[i], HORIZONTAL_ALIGNMENT_CENTER, wide, 17, Color(1.0, 0.9, 0.72))
	var tip := box.get_center() + (Vector2(side * (box.size.x / 2 + 16), 0) if side != 0.0 else Vector2(0, box.size.y / 2 + 11))
	var dir := Vector2(side, 0) if side != 0.0 else Vector2.DOWN
	_marks.draw_colored_polygon([tip, tip - dir * 11 + dir.orthogonal() * 8, tip - dir * 11 - dir.orthogonal() * 8], color)
