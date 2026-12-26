class_name AppCircuits
extends HBoxContainer
## The program for designing circuit boards: the schematic, the layout with its checks, and the order.

const SHOP := "Green Slab"

var desk: Desk
var pcb: Pcb
var count := 3
var stencil := false  ## order one with the boards, for the solder paste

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
var _about: Array[VBoxContainer] = []  ## what is known of the part or pin that was clicked, on both pages
var _shelf := ItemList.new()  ## the parts that can be added
var _find: LineEdit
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
	_build_schematic()
	_build_board()
	_order.name = "Order"
	_tabs.add_child(_order)
	_tabs.tab_changed.connect(func(_i): _show_tab())
	schematic.picked.connect(func(i): layout.pick(i))
	schematic.pin_picked.connect(_show_pick)
	schematic.joined.connect(join)
	schematic.cleared.connect(clear)
	schematic.undone.connect(layout.undo)
	layout.changed.connect(_changed)
	layout.picked.connect(func():
		schematic.pick(layout.selected)
		_show_pick())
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
	Ui.wrapped(left, "The safe way to start one: build and test the circuit on a protoboard, then press \"Make a circuit board of it\" at the bench.", 196, 13)
	Ui.button(left, "New design", new_design, "Starts from nothing: add parts and join their pins yourself")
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
	stencil = false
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


func new_design() -> void:
	store()
	var c := Pcb.new()
	c.name = Pcb.new_name()
	c.store()
	open(c.name)
	_tabs.current_tab = 0


func _copy() -> void:
	if pcb == null:
		return
	store()
	var c := Pcb.from_save(pcb.to_save())
	c.name = Pcb.new_name()
	c.version = 0
	c.store()
	open(c.name)


# ---- the schematic

func _build_schematic() -> void:
	var page := HBoxContainer.new()
	page.name = "Schematic"
	_tabs.add_child(page)
	page.add_child(schematic)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 272
	page.add_child(side)
	_about.append(_details(side))
	var row := HBoxContainer.new()
	side.add_child(row)
	Ui.button(row, "Undo", layout.undo, "Ctrl+Z")
	Ui.button(row, "Redo", layout.undo.bind(false), "Ctrl+Y")
	Ui.button(side, "Small parts wherever possible", small_parts, "Swaps every part that comes in a small version for that one. They lie flat on the board, and take solder paste and hot air.")
	Ui.label(side, "Add a part", 16)
	_find = LineEdit.new()
	_find.placeholder_text = "Find..."
	_find.text_changed.connect(func(_t): _list_parts())
	side.add_child(_find)
	_shelf.size_flags_vertical = SIZE_EXPAND_FILL
	_shelf.focus_mode = FOCUS_NONE
	_shelf.auto_width = false
	_shelf.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_shelf.item_activated.connect(func(i): add_part(_shelf.get_item_metadata(i)))
	side.add_child(_shelf)
	Ui.button(side, "Put it in the design", func():
		if _shelf.is_anything_selected():
			add_part(_shelf.get_item_metadata(_shelf.get_selected_items()[0])), "Double-clicking it does the same")
	_list_parts()


func _details(parent: Node) -> VBoxContainer:
	var v := VBoxContainer.new()
	parent.add_child(v)
	return v


func _list_parts() -> void:
	_shelf.clear()
	var words := _find.text.to_lower()
	for s in [Parts.BOARD_SHELF] + Parts.SHELVES.keys().filter(func(k): return k != Parts.BOARD_SHELF):
		for k in Parts.SHELVES[s].keys().filter(func(o): return not DriveParts.PLUGS.has(o)):
			var name_: String = Parts.INFO[k].name
			if words == "" or (name_ + " " + s + " " + Parts.INFO[k].about).to_lower().contains(words):
				var i := _shelf.add_item(name_)
				_shelf.set_item_metadata(i, k)
				_shelf.set_item_tooltip(i, Parts.INFO[k].about)


## Every change by hand goes through here, so that it can be taken back.
func _edit(what: Callable) -> void:
	if pcb == null:
		return
	layout.remember()
	layout.stop()
	what.call()
	pcb.touch()
	_changed()
	_show_pick()


func add_part(goods: String) -> void:
	_edit(func(): pcb.add(goods))
	if pcb:
		layout.pick(pcb.parts.size() - 1)


func join(i: int, pin: String, j: int, to: String) -> void:
	_edit(func(): pcb.connect_pins(i, pin, j, to))


## Takes a pin off its connection, or without one the whole part off the design.
func clear(i: int, pin: String) -> void:
	_edit(func():
		if pin:
			pcb.disconnect_pin(i, pin)
		else:
			layout.selected = -1
			pcb.remove(i))


func small_parts() -> void:
	var n := [0]
	_edit(func(): n[0] = pcb.repack_all())
	desk.main.toast("%s now. Their tracks came off: route them again." % Ui.count(n[0], "small part") if n[0] else "Everything that comes in a small version has it already.")


## Everything a bare chip needs to run and to take sketches.
func give(i: int) -> void:
	var n := [0]
	_edit(func(): n[0] = pcb.give(i))
	layout.pick(i)
	desk.main.toast("%s added around %s." % [Ui.count(n[0], "part"), pcb.parts[i].ref])


## The part that was clicked and what can be changed about it, or the pin.
func _show_about(box: VBoxContainer) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
	if pcb == null:
		return
	if schematic.from:
		var i: int = schematic.from[0]
		var pin: String = schematic.from[1]
		var net: String = pcb.parts[i].nets.get(pin, "")
		Ui.wrapped(box, "%s %s" % [pcb.parts[i].ref, Parts.pin_label(pin)], 268, 16, Ui.INK)
		if net:
			var me := "%s %s" % [pcb.parts[i].ref, Parts.pin_label(pin)]
			Ui.wrapped(box, "%s, joined to %s." % [net, ", ".join(pcb.on_net(net).filter(func(t): return t != me).slice(0, 8))], 268, 14)
			Ui.button(box, "Take it off", clear.bind(i, pin), "Del does the same")
		Ui.wrapped(box, "Click another pin to join them.", 268, 14, Ui.ACCENT)
		return
	var i := layout.selected
	if i < 0 or i >= pcb.parts.size():
		Ui.wrapped(box, ("Click a part to see and change it, or a pin to join it to another." if box == _about[0] else
			"Click a part to see and change it." if layout.tool == "move" else "Click a pad to start a track."), 268, 15, Ui.INK)
		return
	var d: Dictionary = pcb.parts[i]
	var info := Parts.of(d)
	Ui.wrapped(box, pcb.title_of(i), 268, 16, Ui.INK)
	if info.has("values"):
		_option(box, info.values.map(func(v): return Parts.value_text(d.kind, v)), info.values.find_custom(func(v): return is_equal_approx(v, d.value)),
			func(k): _edit(func(): d.value = info.values[k]))
	if info.has("colors"):
		var colors: Array = info.colors.keys() if info.colors is Dictionary else info.colors
		_option(box, colors, colors.find(d.get("color", "red")), func(k): _edit(func(): d.color = colors[k]))
	var packs := Parts.packs(d.kind)
	if packs:
		_option(box, ["With legs" if Parts.INFO[d.kind].has("leads") or not Parts.INFO[d.kind].get("wide", false) else "On a module"] + packs.map(func(k): return "Small: %s" % Parts.INFO[k].name),
			packs.find(d.get("pack", "")) + 1, func(k): _edit(func(): pcb.repack(i, packs[k - 1] if k else "")))
	for s in Parts.sockets_for(d.kind):
		Ui.button(box, "Use a %s" % Parts.INFO[s].name.get_slice(",", 0).to_lower().replace("jst", "JST"), func(): _edit(func(): pcb.give_socket(i, s)), "Then it can be plugged in and taken out, instead of being soldered to the board")
	var lacks := pcb.lacks(i)
	if lacks:
		Ui.wrapped(box, "Still needs " + ", ".join(lacks.map(func(l): return l[0].get_slice(", ", 0))) + ".", 268, 13, Ui.ACCENT)
		Ui.button(box, "Add what it needs", give.bind(i), "Puts the parts around it that every board with this chip has, and joins their pins. The page \"Without a board\" in the manual says what each of them is for.")
	if box != _about[0]:
		Ui.button(box, "Turn it  (R)", layout.turn)
	Ui.button(box, "Remove it", clear.bind(i, ""), "Takes it off the design, with its tracks")


func _option(parent: Node, texts: Array, now: int, action: Callable) -> void:
	var o := OptionButton.new()
	o.focus_mode = FOCUS_NONE
	o.fit_to_longest_item = false
	for t in texts:
		o.add_item(t)
	o.select(now)
	o.item_selected.connect(action)
	parent.add_child(o)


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
	_about.append(_details(_side))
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
	schematic.refresh()
	_show_board()


func _show_pick() -> void:
	for k in _sides:
		_sides[k].set_pressed_no_signal(k == layout.layer)
	for box in _about:
		_show_about(box)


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
	for n in s.notes:
		_checks.add_item(n.text)
		_checks.set_item_custom_fg_color(_checks.item_count - 1, Ui.ACCENT)
		_checks.set_item_tooltip(_checks.item_count - 1, n.text)
		_spots.append(n.at)
	_facts.text = verdict(s)
	_facts.add_theme_color_override("font_color", _mood(s))
	_show_pick()


static func _mood(s: Dictionary) -> Color:
	return Ui.BAD if s.faults else Ui.ACCENT if s.open or s.notes else Ui.GOOD


static func verdict(s: Dictionary) -> String:
	if s.get("empty", false):
		return "There is nothing on it yet."
	if s.faults.is_empty() and s.open.is_empty():
		return "All connected, but it isn't complete. The list on the Board page says what is missing." if s.get("notes", []) else "All connected, and nothing wrong with it. Ready to order."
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
	if pcb.has_small():
		var with := CheckButton.new()
		with.text = "A stencil for the solder paste, %s" % Bank.dollars(Pcb.STENCIL)
		with.tooltip_text = "A thin steel sheet with a hole over every small pad. It puts the paste on all of them at once."
		with.focus_mode = FOCUS_NONE
		with.button_pressed = stencil
		with.toggled.connect(func(on):
			stencil = on
			_show_order.call_deferred())
		v.add_child(with)
	Ui.wrapped(v, "%s by %s mm, %.1f g each without parts, %.1f g with them.\n%s for each board." % [
		Ui.num(pcb.w), Ui.num(pcb.h), pcb.mass() * 1000.0, pcb.mass_with_parts() * 1000.0, Bank.dollars(price() / count)], 336, 15)
	var s := pcb.state()
	Ui.wrapped(v, verdict(s) + ("" if s.faults.is_empty() and s.open.is_empty() else " You can order it all the same. The boards will be just like this."), 336, 15,
		_mood(s))
	var b := Ui.button(v, "Order %d for %s" % [count, Bank.dollars(price())], order)
	b.disabled = desk.main.bank.money + 0.004 < price() or pcb.parts.is_empty()
	Ui.button(v, "Save the files for a real factory", save_files, "Gerber and drill files in one zip, in your downloads. Look at them in a viewer and compare the pads with your parts before you spend real money.").disabled = pcb.parts.is_empty()
	if desk.main.bank.money + 0.004 < price():
		Ui.wrapped(v, "You have %s." % Bank.dollars(desk.main.bank.money), 336, 14, Ui.BAD)


func save_files() -> void:
	var path := Gerber.save(pcb)
	desk.main.toast("Saved as %s" % path if path else "The files couldn't be written to your downloads.", 8.0)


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


func price() -> float:
	return pcb.price(count, stencil and pcb.has_small())


func order() -> void:
	var cost := price()
	var next := pcb.version + 1
	var bank: Bank = desk.main.bank
	if not bank.spend(cost, SHOP):
		return
	pcb.version = next
	pcb.store()
	var made := pcb.to_save()
	if stencil and pcb.has_small():
		made.stencil = true
	bank.order_boards(made, count)
	_show_order()
	desk.main.toast("Ordered. The van brings your boards in a minute or two.")
