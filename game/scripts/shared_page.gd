class_name SharedPage
extends ScrollContainer
## A build that somebody else has shared: what is in it, what it takes, its sketches to read, and only then the
## buttons that use it.

const WIDE := 1080.0

var desk: Desk
var build: Shared
var _box := VBoxContainer.new()
var _picture := ""
var _said := ""


func _ready() -> void:
	horizontal_scroll_mode = SCROLL_MODE_DISABLED
	size_flags_vertical = SIZE_EXPAND_FILL
	size_flags_horizontal = SIZE_EXPAND_FILL
	_box.size_flags_horizontal = SIZE_EXPAND_FILL
	_box.add_theme_constant_override("separation", 10)
	add_child(_box)
	visibility_changed.connect(func():
		if is_visible_in_tree() and build:
			_fill())


func open(file: String) -> void:
	build = Shared.open(Paths.downloads().path_join(file))
	_picture = "" if build.trouble else build.picture()
	_said = ""
	scroll_vertical = 0
	_fill()


func bank() -> Bank:
	return desk.main.bank


func _fill() -> void:
	PageKit.clear(_box)
	if build.trouble:
		Ui.label(_box, "This file can't be used", 24)
		Ui.wrapped(_box, build.trouble, WIDE, 16, Ui.BAD)
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	_box.add_child(row)
	var frame := PanelContainer.new()
	frame.add_theme_stylebox_override("panel", Ui.box(Color.WHITE, 8, Ui.LINE, Vector2(6, 6)))
	frame.size_flags_vertical = SIZE_SHRINK_BEGIN
	row.add_child(frame)
	PageKit.picture(frame, Photo.of(_picture), Vector2(560, 315))
	var facts := VBoxContainer.new()
	facts.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(facts)
	Ui.wrapped(facts, build.name, 480, 26, Ui.INK)
	Ui.wrapped(facts, _kind(), 480, 15, Ui.ACCENT)
	if build.note:
		Ui.wrapped(facts, build.note, 480, 16, Ui.INK)
	var need := build.needs()
	var short := bank().short_of(need)
	if need:
		Ui.wrapped(facts, "It takes: %s." % Goods.amounts(need), 480, 14)
	if short:
		Ui.wrapped(facts, "You don't have: %s." % Goods.amounts(short), 480, 14, Ui.ACCENT)
	_actions(short)
	for n in build.sketches:
		_sketch(n)


func _kind() -> String:
	var what: String = {"board": "A %s" % ProtoBoard.SIZES.get(build.size, {}).get("name", ""), "pcb": "The design of a circuit board", "rocket": "A rocket: "}[build.what]
	if build.what == "rocket":
		return what + Rocketry.describe(build.design)
	if build.what == "pcb":
		what += ", %s by %s mm. %s" % [Ui.num(build.design.w), Ui.num(build.design.h), AppCircuits.verdict(Pcb.from_save(build.design).state())]
	return what + ("" if build.sketches.is_empty() else (" with a sketch" if build.sketches.size() == 1 else " with %d sketches" % build.sketches.size()) if build.what == "board" else "")


func _actions(short: Dictionary) -> void:
	var row := HBoxContainer.new()
	_box.add_child(row)
	var why := ""
	match build.what:
		"board":
			var b := _empty_board()
			if short:
				why = "Once you have all the parts, it can be laid out on an empty board."
			elif b == null:
				why = "It needs an empty %s. Take one from the pile next to the drawers and put it on the workbench." % ProtoBoard.SIZES[build.size].name
			Ui.button(row, "Lay it out", _lay_out, "Puts the parts from your drawers on an empty board").disabled = why != ""
		"pcb":
			Ui.button(row, "Keep the design", _keep_circuit, "Puts it among your own designs in Circuits, where you can order it")
		"rocket":
			Ui.button(row, "Keep the design", _keep_rocket, "Puts it among your own designs at the rocket workbench")
	if build.sketches:
		Ui.button(row, "Keep only the sketch" if build.sketches.size() == 1 else "Keep only the sketches", _keep_sketches, "Puts it in your Sketchbook")
	var sold := short.keys().filter(func(k): return Club.locked(bank(), k) == "")
	if sold:
		Ui.button(row, "Put what is missing in the basket", func():
			var want := {}
			for k in sold:
				want[k] = short[k]
			bank().want(want)
			_tell("In your basket at the Parts Bin: %s in all. Order it in the Browser." % Bank.dollars(bank().basket_total())))
	if sold.size() < short.size():
		why = "Some of it is only sold to members of the Rocket Club who have the badge for it."
	if why:
		Ui.wrapped(_box, why, WIDE, 14)
	if _said:
		Ui.wrapped(_box, _said, WIDE, 16, Ui.GOOD)


func _tell(text: String) -> void:
	_said = text
	_fill()


func _sketch(n: String) -> void:
	var chip := build.chip_of(n)
	Ui.label(_box, "%s%s" % [n, ", for the " + chip if chip else ""], 18)
	Ui.wrapped(_box, "Somebody else wrote this. Read it before you use it.", WIDE, 14)
	for f in build.sketches[n]:
		if build.sketches[n].size() > 1:
			Ui.label(_box, f, 14, Ui.DIM)
		var t := TextEdit.new()
		t.text = build.sketches[n][f]
		t.editable = false
		t.draw_control_chars = true
		t.custom_minimum_size.y = clampf(t.get_line_count() * 19.0 + 20.0, 80.0, 420.0)
		t.add_theme_font_override("font", Ui.mono())
		t.add_theme_font_size_override("font_size", 14)
		t.add_theme_color_override("font_readonly_color", Ui.INK)
		_box.add_child(t)


# ---- using it

## An empty board of the right size that lies somewhere in the garage, the nearest one.
func _empty_board() -> ProtoBoard:
	var main: Node = desk.main
	var free: Array = main.boards.filter(func(b): return not b is CircuitBoard and b.which == build.size and b.parts.is_empty() and b.wires.is_empty() \
		and main.player.held != b and not main.rockets.any(func(r): return r.board == b))
	free.sort_custom(func(a, b): return a.global_position.distance_to(desk.laptop.global_position) < b.global_position.distance_to(desk.laptop.global_position))
	return free[0] if free else null


func _lay_out() -> void:
	var b := _empty_board()
	var need := build.needs()
	if b == null or bank().short_of(need):
		_fill()
		return
	b.remember(b.to_save())
	for k in need:
		bank().take(k, need[k])
	build.lay(b)
	var names := build.keep_sketches().values()
	var main: Node = desk.main
	main.close_laptop()
	main.open_bench(b)
	Sounds.play("tap", b.global_position)
	main.toast("There it is. %s" % ("Plug in the USB cable, and upload %s in Sketchbook." % _all(names) if names else "Nobody has soldered it yet."), 8.0)


func _keep_circuit() -> void:
	var c := Pcb.from_save(build.design)
	var all := Pcb.files()
	c.name = Shared.unused(Shared.file_name(build.name), func(n): return n in all)
	c.store()
	var names := build.keep_sketches().values()
	desk.show_app("Circuits")
	desk.circuits.open(c.name)
	desk.main.toast("\"%s\" is one of your designs now. Look it over before you order it.%s" % [c.name, " %s is in Sketchbook." % _all(names) if names else ""], 8.0)


func _keep_rocket() -> void:
	var called := Shared.unused(build.name, func(n): return Rocketry.READY.has(n) or bank().designs.has(n))
	bank().designs[called] = build.design.duplicate(true)
	_tell("\"%s\" is among your designs at the rocket workbench now.%s" % [called, "" if desk.main.furniture.any(func(f): return f is RocketBench) else " The Parts Bin sells one."])


func _keep_sketches() -> void:
	var names := build.keep_sketches()
	desk.show_app("Sketchbook")
	desk.ide.open(names.values()[0])


static func _all(names: Array) -> String:
	return " and ".join(names)
