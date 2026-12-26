class_name AppShapes
extends HBoxContainer
## The program for designing parts to print: pick a shape to start from, change its numbers, then add to
## it and cut into it.

const GRAMS := 1.24  ## what a cubic centimetre of PLA weighs, if it is printed solid
const HINTS := {
	"": "Click a step to pick it, and drag it. Wheel: zoom. Right button: move the picture.",
	"box": "Drag from one corner to the other. A click makes one of 10 x 10 mm.",
	"round": "Drag from the middle outwards.",
	"outline": "Click corner after corner, and the first one again to finish. Right button: start over.",
	"hole": "Click where the hole goes. R turns it.",
}

const ROLES := {
	"fin": "Seen from the top: the edge on the left goes on the rocket, and the rocket's nose is up.",
	"nose": "It stands upright. Its lowest 25 mm slide over the bottle, or into the tube.",
	"bay": "It stands upright. Its lowest 25 mm slide over the bottle, or into the tube, and the nose goes on top.",
	"box": "Open at the top. A board goes in if there is room.",
	"wheel": "Its hole goes on an axle, and is best 5.2 mm wide.",
	"prop": "Its hole goes on a motor's shaft, and is best 5.2 mm wide.",
}

var desk: Desk
var shape: Shape
var view := ShapeView.new()

var _files := ItemList.new()
var _title := LineEdit.new()
var _views := {}
var _tools := {}
var _adds: Button
var _cuts: Button
var _fits := OptionButton.new()
var _hint: Label
var _facts: Label
var printer := PrintPage.new()  ## the page that sends it to a printer
var _prints: Button
var _bar: Control
var _begin := ScrollContainer.new()  ## the page to start a new design on
var _cards := GridContainer.new()
var _values := VBoxContainer.new()  ## the numbers of the shape it started from
var _steps := ItemList.new()
var _step := VBoxContainer.new()  ## the numbers of the selected step
var _side := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _busy := false
var _before := ""  ## the design as it was before a number was changed
var _store_in := -1.0


func _ready() -> void:
	_build_files()
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(mid)
	_build_top(mid)
	view.size_flags_vertical = SIZE_EXPAND_FILL
	mid.add_child(view)
	printer.desk = desk
	mid.add_child(printer)
	_build_begin(mid)
	_hint = Ui.label(mid, "", 13, Ui.DIM)
	_build_side()
	view.changed.connect(_changed)
	view.picked.connect(_show_steps)
	view.said.connect(func(t): desk.main.toast(t))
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
	left.custom_minimum_size.x = 190
	add_child(left)
	Ui.label(left, "Designs", 16)
	_files.size_flags_vertical = SIZE_EXPAND_FILL
	_files.focus_mode = FOCUS_NONE
	_files.item_selected.connect(func(i): open(_files.get_item_text(i)))
	left.add_child(_files)
	Ui.button(left, "New design", new_design, "Pick a shape to start from")
	Ui.button(left, "Copy this design", _copy, "To try something else without losing this one")
	Ui.button(left, "Save as STL file", _export, "For other programs, and for a real printer")
	Ui.button(left, "Open folder", func(): OS.shell_open(Paths.shapes()), "Show these files on your real computer. STL files to start from go into the folder \"stl\" there.")


func _list() -> void:
	_files.clear()
	for f in Shape.files():
		_files.add_item(f)
		if shape and f == shape.name:
			_files.select(_files.item_count - 1)


## Another computer may have been at the same design in the meantime.
func _look_again() -> void:
	if shape and _store_in < 0.0:
		var s := Shape.open(shape.name)
		if s == null:
			_put_away()
		elif s.to_save() != shape.to_save():
			open(shape.name)
	_list()


func open(name_: String) -> void:
	store()
	var s := Shape.open(name_)
	if s == null:
		desk.main.toast("This file can't be read.")
		return
	_take(s)


func _take(s: Shape) -> void:
	shape = s
	view.open(shape)
	pick_tool("")
	look("3d")
	_list()
	_show_all()


## Back to the page where a design is started.
func _put_away() -> void:
	store()
	shape = null
	view.open(null)
	_show_all()


## Writes the design to its file, if there is something new.
func store() -> void:
	if _store_in >= 0.0 and shape:
		shape.store()
	_store_in = -1.0


func _process(delta: float) -> void:
	if _store_in >= 0.0:
		_store_in -= delta
		if _store_in < 0.0:
			shape.store()


func new_design() -> void:
	_put_away()
	_list()


## Starts one from a shape of ShapeKit.STARTS, or from an STL file.
func begin(kind: String, file := "") -> void:
	var s := Shape.new(kind)
	s.file = file
	s.name = Shape.new_name(file.get_basename() if file else "My shape" if kind == "" else ShapeKit.start(kind).name)
	s.store()
	_take(s)
	if kind == "":
		look("top")
		pick_tool("outline")


func _copy() -> void:
	if shape == null:
		return
	store()
	var s := Shape.from_save(shape.to_save())
	s.name = Shape.new_name(shape.name)
	s.store()
	_take(s)


func _rename() -> void:
	var to := _title.text.strip_edges().validate_filename()
	if shape == null or to == shape.name:
		return
	if to == "" or to in Shape.files():
		if to:
			desk.main.toast("There is already a design with this name.")
		_title.text = shape.name
		return
	DirAccess.remove_absolute(Shape.file_of(shape.name))
	shape.name = to
	shape.store()
	_list()


func _export() -> void:
	if shape and shape.faces():
		desk.main.toast("Saved as %s in the folder \"stl\"." % shape.export_stl())
		Sounds.play("click", desk.laptop.global_position, -8.0)


# ---- the page to start on

func _build_begin(mid: Node) -> void:
	_begin.size_flags_vertical = SIZE_EXPAND_FILL
	_begin.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	mid.add_child(_begin)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	_begin.add_child(v)
	Ui.label(v, "What would you like to make?", 22)
	Ui.wrapped(v, "Pick something near to it. All its sizes can be changed, and you can add to it and cut into it afterwards.", 800, 15)
	_cards.columns = 4
	_cards.add_theme_constant_override("h_separation", 12)
	_cards.add_theme_constant_override("v_separation", 12)
	v.add_child(_cards)


func _fill_begin() -> void:
	_clear(_cards)
	for kind in ShapeKit.STARTS:
		if kind != "stl":
			_card(ShapeKit.STARTS[kind].name, ShapeKit.STARTS[kind].about, Shape.new(kind).faces(), begin.bind(kind))
	for f in Shape.stl_files():
		var got := Shape.read_file(f)
		_card(f, got[2] if got[2] else "An STL file.", got[1], begin.bind("stl", f) if got[1] else Callable())
	if Shape.stl_files().is_empty():
		_card("STL file", "To use a shape somebody else has made, put its .stl file into this folder.", PackedVector3Array(), func(): OS.shell_open(Paths.stl()))


func _card(name_: String, about: String, faces: PackedVector3Array, action: Callable) -> void:
	var b := Button.new()
	b.name = name_.validate_node_name()
	b.focus_mode = FOCUS_NONE
	b.custom_minimum_size = Vector2(204, 212)
	b.disabled = not action.is_valid()
	if not b.disabled:
		b.pressed.connect(action)
	_cards.add_child(b)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(PRESET_FULL_RECT, PRESET_MODE_MINSIZE, 10)
	v.mouse_filter = MOUSE_FILTER_IGNORE
	b.add_child(v)
	if faces:
		ShapeView.picture(v, faces, Vector2i(184, 76))
	else:
		var sign_ := Ui.label(v, "STL" if "STL" in name_ else "?" if b.disabled else "+", 44, Ui.LINE.lightened(0.15))
		sign_.custom_minimum_size.y = 76
		sign_.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sign_.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	Ui.label(v, name_, 16).clip_text = true
	Ui.wrapped(v, about, 184, 12).mouse_filter = MOUSE_FILTER_IGNORE


# ---- above the picture

func _build_top(mid: Node) -> void:
	var row := HBoxContainer.new()
	mid.add_child(row)
	_title.placeholder_text = "New design"
	_title.max_length = 28
	_title.size_flags_horizontal = SIZE_EXPAND_FILL
	_title.text_submitted.connect(func(_t):
		_rename()
		_title.release_focus())
	_title.focus_exited.connect(_rename)
	row.add_child(_title)
	_facts = Ui.label(row, "", 14, Ui.DIM)
	_prints = _toggle(row, "Print", func(): show_printer(_prints.button_pressed), "How it goes onto the printer")
	var bar := HBoxContainer.new()
	_bar = bar
	mid.add_child(bar)
	for v in ShapeView.VIEWS:
		_views[v] = _toggle(bar, ShapeView.VIEWS[v], look.bind(v), {"3d": "From any side: drag to turn it", "top": "From above", "front": "From the front", "side": "From the right"}[v])
	bar.add_child(VSeparator.new())
	for t in [["", "Pick", "Pick, move and stretch what you have added"], ["box", "Box", "Draw a rectangle"], ["round", "Round", "Draw a circle"], ["outline", "Outline", "Draw any shape with straight edges"], ["hole", "Hole for", "A hole that a real screw or plug fits through"]]:
		_tools[t[0]] = _toggle(bar, t[1], pick_tool.bind(t[0]), t[2])
	_fits.focus_mode = FOCUS_NONE
	for f in ShapeKit.FITS:
		_fits.add_item(ShapeKit.FITS[f].name)
		_fits.set_item_metadata(-1, f)
		_fits.set_item_tooltip(-1, ShapeKit.FITS[f].get("about", ""))
		if f == view.fits:
			_fits.select(_fits.item_count - 1)
	_fits.item_selected.connect(func(i):
		view.fits = _fits.get_item_metadata(i)
		pick_tool("hole"))
	_fits.size_flags_horizontal = SIZE_EXPAND_FILL
	_fits.clip_text = true
	_fits.fit_to_longest_item = false
	bar.add_child(_fits)
	bar.add_child(VSeparator.new())
	_adds = _toggle(bar, "Add", func(): _set_cut(false), "What you draw is added to the shape")
	_cuts = _toggle(bar, "Cut", func(): _set_cut(true), "What you draw is cut out of the shape")
	_set_cut(false)


func _toggle(parent: Node, text: String, action: Callable, tip: String) -> Button:
	var b := Ui.button(parent, text, action, tip)
	b.toggle_mode = true
	return b


## Goes to the page for printing, or back to the drawing.
func show_printer(on: bool) -> void:
	on = on and shape != null and not shape.faces().is_empty()
	_prints.set_pressed_no_signal(on)
	_prints.text = "Back to the drawing" if on else "Print"
	if on:
		printer.open(shape)
	printer.visible = on
	view.visible = shape != null and not on
	_bar.visible = not on
	_scroll.visible = not on
	_show_hint()


func _set_cut(on: bool) -> void:
	view.cut = on
	_adds.set_pressed_no_signal(not on)
	_cuts.set_pressed_no_signal(on)


func look(v: String) -> void:
	if v == "3d" and view.tool != "":
		pick_tool("")
	view.look(v)
	for k in _views:
		_views[k].set_pressed_no_signal(k == v)
	_show_hint()


func pick_tool(t: String) -> void:
	view.tool = t
	if t != "" and view.view == "3d":  # one draws on something flat
		look("top")
	view.stop()
	for k in _tools:
		_tools[k].set_pressed_no_signal(k == t)
	_show_hint()


func _show_hint() -> void:
	_hint.visible = shape != null and not printer.visible
	_hint.text = "Drag to turn it, wheel to zoom. Click a step to pick it. Del: delete, Ctrl+Z: take back." if view.view == "3d" else HINTS[view.tool]


# ---- beside it: numbers and steps

func _build_side() -> void:
	var scroll := _scroll
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.x = 330
	add_child(scroll)
	_side.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(_side)
	_side.add_child(_values)
	Ui.label(_side, "Added and cut", 16)
	_steps.focus_mode = FOCUS_NONE
	_steps.auto_height = true
	_steps.custom_minimum_size.y = 40
	_steps.item_selected.connect(func(i): view.pick(i))
	_side.add_child(_steps)
	_side.add_child(_step)


func _show_all() -> void:
	_begin.visible = shape == null
	_side.visible = shape != null
	_prints.disabled = shape == null
	for k in _views:
		_views[k].disabled = shape == null
	for k in _tools:
		_tools[k].disabled = shape == null
	for b: BaseButton in [_adds, _cuts, _fits]:
		b.disabled = shape == null
	_title.editable = shape != null
	_title.text = shape.name if shape else ""
	if shape == null:
		_fill_begin()
	show_printer(false)
	_show_values()
	_show_steps()
	_show_facts()


func _show_facts() -> void:
	if shape == null:
		_facts.text = ""
		return
	var f := shape.facts()
	var s: Vector3 = f.high - f.low
	_facts.text = "%s x %s x %s mm, up to %s g" % [Ui.num(s.x), Ui.num(s.y), Ui.num(s.z), Ui.num(f.volume / 1000.0 * GRAMS)] if shape.faces() else "Nothing yet"


## After every change: writes it down a little later.
func _changed() -> void:
	_store_in = 1.0
	_show_facts()
	_show_steps()
	if not _busy:
		_show_values()
		if view.tool in ["box", "round", "outline"]:  # and now it can be moved
			pick_tool("")


## Calls `change` with the design remembered, so that it can be taken back. Turning one number quickly
## counts as one change.
func _change(what: String, change: Callable) -> void:
	if _before != what:
		view.remember()
	_before = what
	_busy = true
	change.call()
	shape.changed()
	view.refresh()
	_changed()
	_busy = false


func _show_values() -> void:
	_clear(_values)
	_before = ""
	if shape == null:
		return
	var kind := ShapeKit.start(shape.start)
	Ui.label(_values, shape.file if shape.file else kind.name, 16)
	Ui.wrapped(_values, kind.about, 310, 13)
	if shape.file and Shape.read_file(shape.file)[2]:
		Ui.wrapped(_values, Shape.read_file(shape.file)[2], 310, 14, Ui.BAD)
	for v in kind.values:
		if v[2] is Array or v[2] == "body":
			var from: Array = v[2] if v[2] is Array else Rocketry.BODIES.keys().map(func(b): return [Rocketry.info(b).name, b])
			_choice(_values, v[1], from, shape.values[v[0]], func(x):
				_change("", func(): shape.values = ShapeKit.suit(shape.start, shape.values, x) if v[0] == "body" else shape.values.merged({v[0]: x}, true))
				_show_values.call_deferred())
		else:
			_number(_values, v[1], v[2], v[3], v[4], v[5], shape.values[v[0]], func(x): _change("start " + v[0], func(): shape.values[v[0]] = x))
	if shape.start in ["box", "bay"]:
		var from := [["Pick one", null], ["Protoboard, 86 x 54", Rocketry.BOARD]]
		for f in Pcb.files():
			var c := Pcb.open(f)
			if c:
				from.append(["%s, %s x %s" % [f, Ui.num(c.w), Ui.num(c.h)], Vector2(c.w, c.h)])
		_choice(_values, "Size it for", from, null, func(x):
			if x != null:
				_change("", _fit_board.bind(x))
				_show_values.call_deferred())
	if kind.role == "":
		_choice(_values, "Use it as", [["Nothing special", ""], ["Rocket fin", "fin"], ["Nose cone", "nose"], ["Electronics bay", "bay"], ["Box for a board", "box"], ["Wheel", "wheel"], ["Propeller", "prop"]], shape.role, func(x):
			_change("", func(): shape.role = x)
			_show_values.call_deferred())
		if ROLES.has(shape.role):
			Ui.wrapped(_values, ROLES[shape.role], 310, 13)
	_values.add_child(HSeparator.new())


## Room for a board of this size, in millimetres.
func _fit_board(mm: Vector2) -> void:
	var now := shape.values.duplicate()
	if shape.start == "box":
		now.long = maxf(mm.x, mm.y) + 2.0
		now.wide = minf(mm.x, mm.y) + 2.0
	else:
		now.board = minf(mm.x, mm.y)
		now.long = maxf(mm.x, mm.y) + 14.0
	shape.values = ShapeKit.checked(shape.start, now)


func _show_steps() -> void:
	_steps.clear()
	if shape:
		for s in shape.steps:
			_steps.add_item(Shape.describe(s))
			_steps.set_item_custom_fg_color(-1, Ui.BAD.lerp(Ui.INK, 0.5) if s.cut else Ui.GOOD.lerp(Ui.INK, 0.5))
		if view.selected >= 0:
			_steps.select(view.selected)
	_steps.visible = _steps.item_count > 0
	if _busy:  # one of these numbers is just being changed
		return
	_clear(_step)
	_before = ""
	if shape == null or shape.steps.is_empty():
		if shape:
			Ui.wrapped(_step, "Nothing yet. Pick a tool above the picture and draw.", 310, 13)
		return
	if view.selected < 0:
		return
	var s: Dictionary = shape.steps[view.selected]
	var number := func(name_: String, k: String, low: float, high: float) -> void:
		_number(_step, name_, "mm", low, high, 0.1, s[k], func(x): _change("step " + k, func(): _set_number(s, k, x)))
	match s.kind:
		"box":
			number.call("Width", "w", 0.4, 400)
			number.call("Height" if s.view != "top" else "Depth", "h", 0.4, 400)
		"round":
			number.call("Diameter", "wide", 0.4, 400)
		"hole":
			var about: String = ShapeKit.FITS[s.fits].get("about", "")
			if about:
				Ui.wrapped(_step, about, 310, 13)
	number.call("Left to right" if s.view != "side" else "Front to back", "x", -200, 200)
	number.call("Front to back" if s.view == "top" else "Up", "y", -200, 300)
	if s.cut:
		var all := CheckButton.new()
		all.text = "All the way through"
		all.button_pressed = s.through
		all.focus_mode = FOCUS_NONE
		all.toggled.connect(func(on): _change("", _set_through.bind(s, on)); _show_steps.call_deferred())
		_step.add_child(all)
	if not s.through:
		number.call("Starts at", "from", -200, 300)
		number.call("Depth" if s.cut else "Height" if s.view == "top" else "Thickness", "high", 0.2, 400)
	var row := HBoxContainer.new()
	_step.add_child(row)
	Ui.button(row, "Copy", view.copy_step, "Ctrl+D")
	if s.kind != "round":
		Ui.button(row, "Turn", view.turn_step, "R")
	Ui.button(row, "Delete", view.erase, "Del")


func _set_number(s: Dictionary, k: String, x: float) -> void:
	# A pocket stays at its surface when it gets deeper.
	if k == "high" and s.cut and s.view != "front" or k == "high" and not s.cut and s.view == "front":
		s.from -= x - s.high
	s[k] = x


## A cut that doesn't go through starts at the outside of the shape.
func _set_through(s: Dictionary, on: bool) -> void:
	s.through = on
	if not on:
		var f := shape.facts()
		s.high = 2.0
		s.from = Shape.from_view(f.low, s.view).z if s.view == "front" else Shape.from_view(f.high, s.view).z - s.high


func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


func _number(parent: Node, name_: String, unit: String, low: float, high: float, step: float, now: float, action: Callable) -> void:
	var row := HBoxContainer.new()
	row.name = name_.validate_node_name()
	parent.add_child(row)
	var l := Ui.label(row, name_, 14)
	l.custom_minimum_size.x = 120
	var slide := Ui.slider(row, low, high, step, now, func(_v): pass)
	slide.custom_minimum_size.x = 60
	var s := SpinBox.new()
	s.min_value = low
	s.max_value = high
	s.step = step
	s.suffix = unit
	s.value = now
	s.custom_minimum_size.x = 96
	row.add_child(s)
	s.share(slide)
	s.value_changed.connect(action)


func _choice(parent: Node, name_: String, from: Array, now: Variant, action: Callable) -> void:
	var row := HBoxContainer.new()
	row.name = name_.validate_node_name()
	parent.add_child(row)
	var l := Ui.label(row, name_, 14)
	l.custom_minimum_size.x = 120
	var o := OptionButton.new()
	o.focus_mode = FOCUS_NONE
	o.clip_text = true
	o.fit_to_longest_item = false
	o.size_flags_horizontal = SIZE_EXPAND_FILL
	for f in from:
		o.add_item(f[0])
		if typeof(f[1]) == typeof(now) and f[1] == now:
			o.select(o.item_count - 1)
	o.item_selected.connect(func(i): action.call(from[i][1]))
	row.add_child(o)
