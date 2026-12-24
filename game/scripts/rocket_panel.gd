class_name RocketPanel
extends Control
## Setting up the bottle rocket: water, fins, nose, parachute and what rides in it.

signal done

var main: Node
var rocket: RocketNode
var _box: VBoxContainer
var _facts: Label
var _verdict: Label
var _water: Label
var _pick: HBoxContainer


func _ready() -> void:
	theme = Ui.theme()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	visible = false
	_box = Ui.panel(self, PRESET_CENTER_RIGHT, 60)
	_box.custom_minimum_size.x = 380


func open(r: RocketNode) -> void:
	rocket = r
	visible = true
	_fill()


func close() -> void:
	visible = false
	done.emit()


func _fill() -> void:
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	var d := rocket.design
	Ui.label(_box, "Bottle rocket, 2 litres", 20)
	_water = Ui.label(_box, "", 15)
	Ui.slider(_box, 0.0, 1.8, 0.05, d.water, func(v):
		d.water = v
		rocket.restyle()
		_tell())
	_choice("Fins", [["None", 0], ["2", 2], ["3", 3], ["4", 4]], "fins")
	_choice("Nose", [["Bare bottle", false], ["Clear nose cone", true]], "nose_cone")
	_choice("Parachute", [["None", false], ["Packed in the nose", true]], "parachute")
	Ui.label(_box, "In the nose", 15)
	if rocket.board:
		var loose := rocket.board.loose_count()
		var has_battery := rocket.board.parts.any(func(p): return p.kind in ["lipo", "batt9v"])
		Ui.wrapped(_box, "Your protoboard, %.0f g. %s%s" % [rocket.board.payload_mass() * 1000.0,
			"All soldered." if loose == 0 else "%d parts and wires aren't soldered and will shake loose." % loose,
			"" if has_battery else " It has no battery, so it is off."], 380, 14, Ui.DIM if loose == 0 and has_battery else Ui.ACCENT)
		Ui.button(_box, "Take the board out", func():
			main.unload_board(rocket))
	else:
		Ui.wrapped(_box, "Nothing. Carry a protoboard here and press F on the rocket to put it in.", 380)
	if d.parachute and not (rocket.board and rocket.board.parts.any(func(p): return p.kind == "servo")):
		Ui.wrapped(_box, "Nothing will open the parachute: that takes a servo on the board, turned past 120 degrees.", 380, 14, Ui.ACCENT)
	_facts = Ui.label(_box, "", 15)
	_verdict = Ui.wrapped(_box, "", 380)
	Ui.button(_box, "Esc  Done", close)
	_tell()


func _choice(name_: String, options: Array, key: String) -> void:
	var row := HBoxContainer.new()
	_box.add_child(row)
	Ui.label(row, name_).custom_minimum_size.x = 86
	for o in options:
		var b := Ui.button(row, o[0], func():
			rocket.design[key] = o[1]
			rocket.restyle()
			_fill())
		b.toggle_mode = true
		b.button_pressed = rocket.design[key] == o[1]


func _tell() -> void:
	var c := rocket.check()
	_water.text = "Water: %.2f l, %d %% full" % [rocket.design.water, roundi(rocket.design.water / 2.0 * 100)]
	_facts.text = "Weight %.0f g    Stability %.2f" % [c.mass * 1000.0, c.stability]
	if c.stability >= 1.0:
		_verdict.text = "Stable: it will fly nose first."
		_verdict.add_theme_color_override("font_color", Ui.GOOD)
	elif c.stability > 0.2:
		_verdict.text = "Just stable. It may weave, and turn into the wind."
		_verdict.add_theme_color_override("font_color", Ui.ACCENT)
	else:
		_verdict.text = "Unstable: it will tumble. More fins or more weight in the nose help."
		_verdict.add_theme_color_override("font_color", Ui.BAD)
