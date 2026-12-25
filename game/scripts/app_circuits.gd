class_name AppCircuits
extends HBoxContainer
## The program for designing circuit boards: the schematic, the layout with its checks, and the order.

const SHOP := "Green Slab"

var desk: Desk
var pcb: Pcb
var count := 3

var layout := LayoutView.new()
var schematic := SchematicView.new()
var _files := ItemList.new()
var _title: LineEdit
var _tabs := TabContainer.new()
var _side := VBoxContainer.new()
var _facts: Label
var _checks := ItemList.new()
var _spots: Array = []  ## what each line of the checks is about, in millimetres
var _wide: SpinBox
var _high: SpinBox
var _tools := {}
var _sides := {}
var _widths := {}
var _part: Label
var _turn: Button
var _fill: CheckButton
var _order := HBoxContainer.new()
var _busy := false
var _store_in := -1.0


func _ready() -> void:
	_build_files()
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(mid)
	_title = LineEdit.new()
	_title.placeholder_text = "No design open"
	_title.max_length = 28
	_title.text_submitted.connect(func(_t):
		_rename()
		_title.release_focus())
	_title.focus_exited.connect(_rename)
	mid.add_child(_title)
	_tabs.size_flags_vertical = SIZE_EXPAND_FILL
	_tabs.tab_focus_mode = FOCUS_NONE
	mid.add_child(_tabs)
	schematic.name = "Schematic"
	_tabs.add_child(schematic)
	_build_board()
	_order.name = "Order"
	_tabs.add_child(_order)
	_tabs.tab_changed.connect(func(_i): _show_tab())
	schematic.picked.connect(func(i): layout.pick(i))
	layout.changed.connect(_changed)
	layout.picked.connect(_show_pick)
	layout.said.connect(func(t): desk.main.toast(t))
	visibility_changed.connect(func():
		if is_visible_in_tree():
			get_viewport().msaa_2d = Viewport.MSAA_4X
			_look_again()
		else:
			store())
	_list()
	_show_all()


# ---- the designs

func _build_files() -> void:
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 200
	add_child(left)
	Ui.label(left, "Designs", 16)
	_files.size_flags_vertical = SIZE_EXPAND_FILL
	_files.focus_mode = FOCUS_NONE
	_files.item_selected.connect(func(i): open(_files.get_item_text(i)))
	left.add_child(_files)
	Ui.wrapped(left, "To start one, build and test the circuit on a protoboard. Then press \"Make a circuit board of it\" at the bench.", 196, 13)
	Ui.button(left, "Copy this design", _copy, "To try something else without losing this one")
	Ui.button(left, "Open folder", func(): OS.shell_open(Paths.circuits()), "Show these files on your real computer")


func _list() -> void:
	_files.clear()
	for f in Pcb.files():
		_files.add_item(f)
		if pcb and f == pcb.name:
			_files.select(_files.item_count - 1)


## Another computer may have been at the same design in the meantime.
func _look_again() -> void:
	if pcb and _store_in < 0.0:
		var c := Pcb.open(pcb.name)
		if c == null:
			pcb = null
			_show_all()
		elif c.to_save() != pcb.to_save():
			open(pcb.name)
	_list()


func open(name_: String) -> void:
	store()
	var c := Pcb.open(name_)
	if c == null:
		desk.main.toast("This file can't be read.")
		return
	pcb = c
	layout.open(pcb)
	schematic.open(pcb)
	_list()
	_show_all()


## Writes the design to its file, if there is something new.
func store() -> void:
	if _store_in >= 0.0 and pcb:
		pcb.store()
	_store_in = -1.0


func _process(delta: float) -> void:
	if _store_in >= 0.0:
		_store_in -= delta
		if _store_in < 0.0:
			pcb.store()


func _exit_tree() -> void:
	store()


func _rename() -> void:
	if pcb == null:
		return
	var to := _title.text.strip_edges().validate_filename()
	if to == pcb.name or to == "":
		_title.text = pcb.name
		return
	if FileAccess.file_exists(Pcb.file_of(to)):
		desk.main.toast("There is a design with that name already.")
		_title.text = pcb.name
		return
	DirAccess.remove_absolute(Pcb.file_of(pcb.name))
	pcb.name = to
	pcb.store()
	_list()
	_show_all()


func _copy() -> void:
	if pcb == null:
		return
	store()
	var c := Pcb.from_save(pcb.to_save())
	c.name = Pcb.new_name()
	c.version = 0
	c.store()
	open(c.name)


# ---- the board

func _build_board() -> void:
	var page := HBoxContainer.new()
	page.name = "Board"
	_tabs.add_child(page)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	page.add_child(v)
	var bar := HBoxContainer.new()
	v.add_child(bar)
	for t in [["move", "Move parts", "Drag parts to where they belong. R turns the one you clicked. Its tracks come off when it moves."],
			["track", "Draw tracks", "Click a pad, then every corner, then the pad at the other end. V goes to the other side through a hole, right-click stops, X takes a track off."]]:
		_tools[t[0]] = _toggle(bar, t[1], _pick_tool.bind(t[0]), t[2])
	bar.add_child(VSeparator.new())
	for s in [[0, "Front", LayoutView.FRONT], [1, "Back", LayoutView.BACK]]:
		_sides[s[0]] = _toggle(bar, s[1], layout.set_layer.bind(s[0]), "New tracks go on this side")
		_sides[s[0]].add_theme_color_override("font_color", s[2].lightened(0.35))
	bar.add_child(VSeparator.new())
	for w in [[0.0, "Auto"], [0.3, "0.3 mm"], [0.5, "0.5 mm"], [1.0, "1 mm"]]:
		_widths[w[0]] = _toggle(bar, w[1], _pick_width.bind(w[0]), "How wide new tracks are. Auto makes power and ground wider: they carry the current for everything.")
	var gap := Control.new()
	gap.size_flags_horizontal = SIZE_EXPAND_FILL
	bar.add_child(gap)
	Ui.button(bar, "Undo", layout.undo, "Ctrl+Z")
	Ui.button(bar, "Redo", layout.undo.bind(false), "Ctrl+Y")
	Ui.button(bar, "Show all", layout.show_all, "Wheel zooms, dragging an empty spot moves the view")
	v.add_child(layout)

	_side.custom_minimum_size.x = 272
	page.add_child(_side)
	_part = Ui.wrapped(_side, "", 268, 15, Ui.INK)
	_turn = Ui.button(_side, "Turn it  (R)", layout.turn)
	Ui.label(_side, "Board, in millimetres", 14, Ui.DIM)
	var row := HBoxContainer.new()
	_side.add_child(row)
	_wide = _number(row)
	Ui.label(row, "x")
	_high = _number(row)
	Ui.button(_side, "Fit the board to the parts", func():
		layout.remember()
		pcb.shrink()
		layout.show_all()
		_changed(), "As small as what is on it allows. Small boards are cheap and light.")
	_fill = CheckButton.new()
	_fill.text = "Ground on all of the back"
	_fill.tooltip_text = "Fills what is free on the back with copper that is joined to GND. Most boards have it."
	_fill.focus_mode = FOCUS_NONE
	_fill.toggled.connect(func(on):
		if not _busy:
			layout.remember()
			pcb.fill = on
			pcb.touch()
			_changed())
	_side.add_child(_fill)
	Ui.button(_side, "Route the rest", layout.route, "Finds a way for every connection that has no track yet")
	Ui.button(_side, "Take all tracks off", layout.strip)
	_facts = Ui.wrapped(_side, "", 268, 15)
	_checks.size_flags_vertical = SIZE_EXPAND_FILL
	_checks.focus_mode = FOCUS_NONE
	_checks.auto_width = false
	_checks.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_checks.add_theme_font_size_override("font_size", 13)
	_checks.item_selected.connect(func(i):
		layout.centre = _spots[i]
		layout.zoom = maxf(layout.zoom, 18.0)
		layout.queue_redraw())
	_side.add_child(_checks)
	_pick_tool("move")
	_pick_width(0.0)


func _toggle(parent: Node, text: String, action: Callable, tip: String) -> Button:
	var b := Ui.button(parent, text, action, tip)
	b.toggle_mode = true
	return b


func _number(parent: Node) -> SpinBox:
	var s := SpinBox.new()
	s.min_value = Pcb.LEAST
	s.max_value = Pcb.MOST
	s.step = 0.5
	s.size_flags_horizontal = SIZE_EXPAND_FILL
	s.value_changed.connect(func(_v):
		if not _busy and pcb:
			layout.remember()
			pcb.w = _wide.value
			pcb.h = _high.value
			pcb.touch()
			layout.show_all()
			_changed())
	parent.add_child(s)
	return s


func _pick_tool(t: String) -> void:
	layout.tool = t
	layout.stop()
	for k in _tools:
		_tools[k].set_pressed_no_signal(k == t)
	_show_pick()


func _pick_width(w: float) -> void:
	layout.wide = w
	for k in _widths:
		_widths[k].set_pressed_no_signal(k == w)


## After every change: checks it, shows it, and writes it down a little later.
func _changed() -> void:
	_store_in = 2.0
	_show_board()


func _show_pick() -> void:
	for k in _sides:
		_sides[k].set_pressed_no_signal(k == layout.layer)
	var i := layout.selected
	var on := pcb != null and i >= 0 and i < pcb.parts.size()
	_turn.visible = on
	_part.text = pcb.title_of(i) if on else "Click a part to see what it is." if layout.tool == "move" else "Click a pad to start a track."


func _show_board() -> void:
	layout.queue_redraw()
	_checks.clear()
	_spots = []
	if pcb == null:
		_facts.text = ""
		return
	_busy = true
	_wide.value = pcb.w
	_high.value = pcb.h
	_fill.button_pressed = pcb.fill
	_busy = false
	var s := pcb.state()
	for f in s.faults:
		_checks.add_item(f.text)
		_checks.set_item_custom_fg_color(_checks.item_count - 1, Ui.BAD)
		_checks.set_item_tooltip(_checks.item_count - 1, f.text)
		_spots.append(f.at)
	for o in s.open:
		_checks.add_item("%s has no track here yet" % o[2])
		_spots.append((o[0] + o[1]) / 2)
	_facts.text = verdict(s)
	_facts.add_theme_color_override("font_color", Ui.BAD if s.faults else Ui.ACCENT if s.open else Ui.GOOD)
	_show_pick()


static func verdict(s: Dictionary) -> String:
	if s.faults.is_empty() and s.open.is_empty():
		return "All connected, and nothing wrong with it. Ready to order."
	var out := []
	if s.faults:
		out.append("%s to look at" % Ui.count(s.faults.size(), "problem"))
	if s.open:
		out.append("%s without a track" % Ui.count(s.open.size(), "connection"))
	return ", ".join(out) + "."


func _show_all() -> void:
	_title.editable = pcb != null
	_title.text = pcb.name if pcb else ""
	_tabs.visible = pcb != null
	_show_board()
	_show_tab()


func _show_tab() -> void:
	if pcb and _tabs.current_tab == _order.get_index():
		_show_order()


# ---- the order

func _show_order() -> void:
	for c in _order.get_children():
		_order.remove_child(c)
		c.queue_free()
	if pcb == null:
		return
	var pictures := VBoxContainer.new()
	pictures.size_flags_horizontal = SIZE_EXPAND_FILL
	_order.add_child(pictures)
	for back in [false, true]:
		Ui.label(pictures, "Back, seen from below" if back else "Front", 14, Ui.DIM)
		var t := TextureRect.new()
		t.texture = PcbFace.texture(pcb, [], back)
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		t.size_flags_vertical = SIZE_EXPAND_FILL
		pictures.add_child(t)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = 340
	_order.add_child(v)
	Ui.label(v, SHOP, 22, Ui.GOOD)
	Ui.wrapped(v, "We make what you draw, and nothing else: we don't check whether it works.", 336)
	Ui.label(v, "Colour", 14, Ui.DIM)
	var row := HBoxContainer.new()
	v.add_child(row)
	for c in Pcb.COLORS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(38, 30)
		b.tooltip_text = c
		b.focus_mode = FOCUS_NONE
		for s in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(s, Ui.box(Pcb.COLORS[c].lightened(0.08), 4, Ui.ACCENT if c == pcb.color else Ui.LINE))
		b.pressed.connect(_choose.bind("color", c))
		row.add_child(b)
	Ui.label(v, "Thickness", 14, Ui.DIM)
	_choices(v, Pcb.THICKS, pcb.thick, func(t): return "%s mm" % String.num(t, 1), func(t): _choose("thick", t))
	Ui.label(v, "How many", 14, Ui.DIM)
	_choices(v, Pcb.QUANTITIES, count, func(n): return str(n), func(n):
		count = n
		_show_order())
	Ui.wrapped(v, "%s by %s mm, %.1f g each without parts, %.1f g with them.\n%s for each board." % [
		String.num(pcb.w, 1), String.num(pcb.h, 1), pcb.mass() * 1000.0, pcb.mass_with_parts() * 1000.0, Bank.dollars(pcb.price(count) / count)], 336, 15)
	var s := pcb.state()
	Ui.wrapped(v, verdict(s) + ("" if s.faults.is_empty() and s.open.is_empty() else " You can order it all the same. The boards will be just like this."), 336, 15,
		Ui.BAD if s.faults else Ui.ACCENT if s.open else Ui.GOOD)
	var b := Ui.button(v, "Order %d for %s" % [count, Bank.dollars(pcb.price(count))], order)
	b.disabled = desk.main.bank.money + 0.004 < pcb.price(count)
	if b.disabled:
		Ui.wrapped(v, "You have %s." % Bank.dollars(desk.main.bank.money), 336, 14, Ui.BAD)


func _choices(parent: Node, all: Array, now: Variant, text: Callable, action: Callable) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	for c in all:
		_toggle(row, text.call(c), action.bind(c), "").set_pressed_no_signal(c == now)


func _choose(what: String, value: Variant) -> void:
	layout.remember()
	pcb.set(what, value)
	_changed()
	_show_order()


func order() -> void:
	var cost := pcb.price(count)
	var next := pcb.version + 1
	var bank: Bank = desk.main.bank
	if not bank.spend(cost, SHOP):
		return
	pcb.version = next
	pcb.store()
	bank.order_boards(pcb.to_save(), count)
	_show_order()
	desk.main.toast("Ordered. The van brings your boards in a minute or two.")
