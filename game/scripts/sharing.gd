class_name Sharing
extends Addon
## Gives a build away as a file, and takes one that is dropped on the game's window. Shared has the file itself,
## and SharedPage, in the laptop's Data program, opens it.

const WIDE := 520.0
const PRINTED := "The designs of what you printed for it go along. Others print the parts themselves."

var _layer := CanvasLayer.new()
var _box: VBoxContainer
var _back: Callable  ## to where the player was
var _name := LineEdit.new()
var _note := TextEdit.new()
var _runs := {}  ## chip id to the list to pick its sketch from


static func of(main_: Node) -> Sharing:
	for a in main_.addons:
		if a is Sharing:
			return a
	return null


func key() -> String:
	return "sharing"


func start() -> void:
	_layer.layer = 5
	add_child(_layer)
	get_window().files_dropped.connect(_dropped)


# ---- giving away

func share_board(b: ProtoBoard) -> void:
	if b.parts.is_empty() and not b is CircuitBoard:
		main.toast("There is nothing on it yet.")
		return
	if b.parts.any(func(d): return d.kind == "toy_rx"):
		main.toast("The receiver on it came out of an old toy. Nobody can buy one, so this board can't go along in a file.", 7.0)
		return
	_ask("Share this board", func(): main.open_bench(b))
	var called := _pick_sketches(b)
	_name.text = b.pcb.name if b is CircuitBoard else called.capitalize()
	if b is CircuitBoard:
		_say("What goes along is the design, as you ordered it. Tracks you cut and wires you added since are not in it.")
	elif b.parts.any(func(d): return not b.ribbon_of(d.id).is_empty()):
		_say("Only this board goes along, not the one at the other end of its ribbon cable.")
	_buttons(func(): return Shared.from_board(b, _called(), _note.text, _picked()))


## A list to pick from for every chip on a board. Returns the last sketch that is on one now.
func _pick_sketches(b: ProtoBoard) -> String:
	_runs = {}
	var called := ""
	for d in b.chips():
		var row := HBoxContainer.new()
		_box.add_child(row)
		var l := Ui.label(row, "Sketch for the %s" % Parts.of(d).name.get_slice(",", 0), 15)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var pick := OptionButton.new()
		pick.focus_mode = Control.FOCUS_NONE
		pick.custom_minimum_size.x = 230
		row.add_child(pick)
		pick.add_item("none")
		for s in AppIde.sketches():
			pick.add_item(s)
			if s == d.get("sketch", ""):
				pick.select(pick.item_count - 1)
				called = s
		_runs[d.id] = pick
	if _runs:
		_say("The sketch goes along as it is in Sketchbook, with any password that stands in it.")
	return called


func _picked() -> Dictionary:
	var runs := {}
	for id in _runs:
		if _runs[id].selected > 0:
			runs[id] = _runs[id].get_item_text(_runs[id].selected)
	return runs


func share_frame(f: Frame, back: Callable) -> void:
	_ask("Share this vehicle", back)
	_name.text = f.title.capitalize()
	if f.board:
		_pick_sketches(f.board)
	if f.pieces.any(func(p): return Prints.is_print(p.kind)):
		_say(PRINTED)
	_buttons(func(): return Shared.from_frame(f, _called(), _note.text, _picked() if f.board else {}))


func share_rocket(design: Dictionary, name_: String, back: Callable) -> void:
	_ask("Share this rocket", back)
	_name.text = name_
	_say("A board in its nose isn't part of it. Share that one at the workbench.")
	if Shared.printed_in(design):
		_say(PRINTED)
	_buttons(func(): return Shared.from_rocket(design, _called(), _note.text))


func _called() -> String:
	return _name.text.strip_edges() if _name.text.strip_edges() else "My build"


func _ask(title: String, back: Callable) -> void:
	_back = back
	_open(title)
	Ui.label(_box, "Name", 14, Ui.DIM)
	_name = LineEdit.new()
	_name.max_length = 40
	_name.placeholder_text = "My build"
	_box.add_child(_name)
	Ui.label(_box, "What should others know about it?", 14, Ui.DIM)
	_note = TextEdit.new()
	_note.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_note.custom_minimum_size = Vector2(WIDE, 90)
	_box.add_child(_note)


func _open(title: String) -> void:
	_close()
	main._set_mode("sharing")
	var dark := ColorRect.new()
	dark.color = Color(0.02, 0.03, 0.04, 0.55)
	dark.theme = Ui.theme()
	dark.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(dark)
	_box = Ui.panel(dark, Control.PRESET_CENTER, 0)
	_box.get_parent().add_theme_stylebox_override("panel", Ui.box(Ui.BACK, 10, Ui.LINE, Vector2(30, 26)))
	_box.get_parent().grow_vertical = Control.GROW_DIRECTION_BOTH
	_box.add_theme_constant_override("separation", 10)
	Ui.label(_box, title, 26)


func _close() -> void:
	for c in _layer.get_children():
		_layer.remove_child(c)
		c.queue_free()
	_box = null


func _say(text: String) -> void:
	Ui.wrapped(_box, text, WIDE, 14)


func _buttons(make: Callable) -> void:
	var said := Ui.wrapped(_box, "", WIDE, 15, Ui.BAD)
	said.visible = false
	var row := HBoxContainer.new()
	_box.add_child(row)
	Ui.button(row, "Save the file", func():
		var s: Shared = make.call()
		var file := s.save()
		if file:
			_saved(file)
		else:
			said.text = s.trouble
			said.visible = true)
	Ui.button(row, "Not now", _done)


func _saved(file: String) -> void:
	_open("Saved")
	Ui.wrapped(_box, "\"%s\" is in the game's downloads now. Send it to anybody who has the game." % file, WIDE, 16, Ui.INK)
	_say("They drop it on the game's window, or put it into their own downloads. The Data program on the laptop opens it.")
	var row := HBoxContainer.new()
	_box.add_child(row)
	Ui.button(row, "Done", _done)
	Ui.button(row, "Open folder", func(): OS.shell_open(Paths.downloads()), "Show the file on your real computer")


func _done() -> void:
	_close()
	_back.call()


func _unhandled_input(e: InputEvent) -> void:
	if _box and e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE:
		_done()
		get_viewport().set_input_as_handled()


# ---- taking in

## Files from the player's real desktop. Only a build that can be opened is copied, and only what was understood
## of it.
func _dropped(files: PackedStringArray) -> void:
	for path in files:
		if path.get_extension().to_lower() != Shared.END:
			continue
		var s := Shared.open(path)
		if s.trouble:
			main.toast(s.trouble, 8.0)
			return
		var file := s.save()
		if file == "":
			main.toast(s.trouble, 8.0)
			return
		if not main.mode in ["walk", "laptop"]:  # busy with something else: it keeps
			main.toast("\"%s\" is in the downloads now. The Data program on the laptop opens it." % file, 8.0)
			return
		if main.mode != "laptop":
			main.open_laptop()
		var desk: Desk = main._using.desk
		desk.show_app("Data")
		desk.data.open(file)
		return
