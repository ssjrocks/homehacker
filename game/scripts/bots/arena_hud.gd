class_name ArenaHud
extends Control
## What the referee calls out during a fight: the time, the points, who doesn't move, and how it ended.

var arena: Arena

var _box: PanelContainer
var _top: Label
var _line: Label


func _ready() -> void:
	theme = Ui.theme()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var v := Ui.panel(self, PRESET_CENTER_TOP)
	_box = v.get_parent()
	_box.mouse_filter = MOUSE_FILTER_IGNORE
	_box.custom_minimum_size.x = 520
	_top = Ui.label(v, "", 22)
	_line = Ui.label(v, "", 15, Ui.DIM)
	for l in [_top, _line]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	visible = false


func _process(_delta: float) -> void:
	var f := arena.fight
	visible = f != null and (f.first == null or not arena.panel.visible)
	if not visible:
		return
	var points := "%s   %d : %d   %s" % [f.names[0], floori(f.points[0]), floori(f.points[1]), f.names[1]]
	if f.result:
		var r := f.result
		_top.text = "You win!" if r.won == 0 and f.first == null else "%s wins" % f.names[r.won] if r.won >= 0 else "A draw"
		_line.text = r.why[0].to_upper() + r.why.substr(1) + "." + ("   %s from the club." % Bank.dollars(r.pays) if r.get("pays", 0.0) > 0.0 else "")
	elif f.ready_in > 0.0:
		_top.text = points
		_line.text = "%s%s.   %d" % [_whose(f.names[0]) + ".   " if f.first else "", _whose(f.names[1]), ceili(f.ready_in)]
	else:
		_top.text = "%d:%02d      %s" % [int(f.left) / 60, int(f.left) % 60, points]
		var calls := []
		for i in 2:
			if f.still[i] > 3.0:
				calls.append("%s doesn't move: %d" % [f.names[i], ceili(Fight.COUNT - f.still[i])])
		_line.text = "      ".join(calls)


static func _whose(which: String) -> String:
	var r: Dictionary = Rivals.LIST[which]
	return "%s, %s %s" % [which, "with a sketch by" if r.has("alone") else "driven by", r.who]
