class_name BoardEditor
extends Control
## Working on a board up close: placing parts, wiring, soldering, measuring, plugging in USB. On a
## circuit board of the player's own every part has its place, and gets soldered pin by pin.

signal done

const TOOLS := [
	["select", "Select", "Click a part to see and change it. Drag to move it, R turns it, Del removes it. Hold the mouse on buttons, keys and sensors to touch them."],
	["wire", "Wire", "Click one hole, then another. Holes in a strip of five are already joined."],
	["solder", "Solder", "Hold the mouse and sweep over parts and wires. What isn't soldered shakes loose in a launch."],
	["meter", "Multimeter", "Click a hole for the red probe, then one for the black. Right-click takes them away."],
	["cable", "Cables", "Click a chip board to plug it into the computer, or a ribbon socket to join it to the nearest other board. Again to unplug."],
	["delete", "Delete", "Click a part or a wire to take it off the board."],
	["scope", "Scope", "Click a hole to hook a probe of the oscilloscope into it, and again to take it out. It has two."],
	["paste", "Paste", "Hold the mouse and sweep over the small pads. Do it before the parts go on, then set them down in it."],
	["air", "Hot air", "Hold the mouse over a small part until its paste melts, and take the air away soon after: chips don't like more."],
]
## The ones for parts that lie flat on a circuit board. They need the hot air station.
const FLAT_TOOLS := ["paste", "air"]
## What some of them do on a circuit board.
const PCB_HINTS := {
	"select": "Click an empty place to put its part there, or a part to see and change it. Hold the mouse on buttons and sensors to touch them.",
	"wire": "Click one pad, then another, to join them with a wire. Onto a pin header or into a screw terminal it goes without solder.",
	"solder": "Hold the mouse and sweep the iron over the pads. Each pin needs its own solder, or it has no contact.",
	"cable": "Click a USB socket or a chip board to plug it into the computer. Again to unplug.",
	"meter": "Click a pad for the red probe, then one for the black. Right-click takes them away.",
	"delete": "Click a part or a wire to take it off. On a bare track the knife cuts it through, for good.",
	"scope": "Click a pad to hook a probe of the oscilloscope onto it, and again to take it off. It has two.",
}

var main: Node
var board: ProtoBoard
var cam := Camera3D.new()
var tool := "select"
var kind := ""
var selected := -1
var hover := Vector2i(-1, -1)

var _rot := 0
var _value := 0.0
var _part_color := "red"
var _wire_color := "red"
var _first := Vector2i(-1, -1)
var _probes: Array[Vector2i] = []
var _drag := {}
var _pressing := -1
var _kept: CheckButton  ## holds the button that is selected down
var _soldering := false
var _pasting := false
var _air_at := Vector3.INF  ## where the hot air blows
var _nozzle: Node3D
var _hiss := AudioStreamPlayer.new()
var _before := {}  ## the layout when the drag or the soldering began, until something changes
var _yaw := 0.0
var _pitch := 1.15
var _dist := 0.17
var _pan := Vector3.ZERO
var _aids := Node3D.new()
var _ghost: Node3D
var _tool_buttons := {}
var _part_buttons := {}
var _part_heads := {}
var _used := {}  ## the used part that is being placed, from the crate
var _used_picks: Array[UsedPick] = []
var _owned := CheckButton.new()
var _stale := false
var _need := {}  ## parts missing for the ready-made board that was asked for last
var _hint: Label
var _tip: Label
var _inspect: VBoxContainer
var _live: Label
var _wire_row: HBoxContainer
var _meter: Label
var _scope_said: Array[Label] = []  ## what the oscilloscope measured, by probe
var _meter_box: PanelContainer
var _supply: Control  ## the list of parts on the left
var _places: Control  ## what a circuit board still needs, in its stead
var _place_list := VBoxContainer.new()
var _empty := -1  ## the empty place of a circuit board that the mouse is over


func _ready() -> void:
	theme = Ui.theme()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	focus_mode = FOCUS_ALL
	cam.near = 0.01
	cam.fov = 42.0
	cam.cull_mask = Player.SELF_HIDDEN
	_hiss.volume_db = -20.0
	_hiss.pitch_scale = 1.7
	add_child(_hiss)
	_build_ui()
	main.bank.changed.connect(func(): _stale = true)
	_count()
	visible = false


## Shows how many of each part are in the drawers.
func _count() -> void:
	_stale = false
	var bank: Bank = main.bank
	for shelf in _part_heads:
		var any := false
		for k in Parts.SHELVES[shelf]:
			var b: Button = _part_buttons[k]
			var n := bank.count(k)
			var have := bank.has(k)
			b.text = Parts.INFO[k].name + ("" if bank.free_parts else "   %d" % n)
			b.modulate.a = 1.0 if have else 0.55
			b.visible = have or not _owned.button_pressed
			any = any or b.visible
		_part_heads[shelf].visible = any


## Takes a part off the board and puts it back in its drawer, unless it is broken.
func _take_off(id: int) -> void:
	if pcb() and pcb().in_use(id):
		main.toast("Something is plugged into it. Take that out first.")
		return
	board.remember(board.to_save())
	var d := board.find(id)
	if d.has("kind") and not board.looks.get(id, {}).get("broken", false):
		UsedBox.put_back(main.bank, board, d)
	board.remove(id)


func open(b: ProtoBoard) -> void:
	board = b
	visible = true
	board.changed.connect(_on_changed)
	board.event.connect(_on_event)
	if pcb():
		pcb().melted.connect(_on_melted)
		pcb().cooked.connect(_on_cooked)
	board.add_child(cam)
	board.add_child(_aids)
	_yaw = 0.0
	_pitch = 1.15
	_dist = clampf(board.size.x * 2.0, 0.13, 0.27)
	if pcb():
		_dist = clampf(maxf(board.size.x, board.size.z * 1.5) * 2.3, 0.06, 0.27)
	_pan = Vector3.ZERO
	if board.parts.any(func(d): return d.kind == "keypad"):
		_pan.x = -board.size.x / 2 + 0.012  # it lies to the left, where the list of parts would cover it
		_dist = maxf(_dist, 0.21)
	var front: bool = board.parts.any(func(d): return d.kind in ["tft", "stepper"])
	var behind: bool = board.parts.any(func(d): return d.kind in ["nema17", "psu"])
	if front or behind:
		_pan.z = 0.0 if front and behind else 0.025 if front else -0.025
		_dist = maxf(_dist, 0.26)
	_place_cam()
	cam.make_current()
	selected = -1
	_need = {}
	_empty = -1
	_supply.visible = pcb() == null
	_places.visible = pcb() != null
	for t in FLAT_TOOLS:
		_tool_buttons[t].visible = pcb() != null and pcb().pcb.has_small()
	_pick_tool("select")
	_show_places()
	_show_inspector()
	grab_focus()


## The board, if it is a circuit board.
func pcb() -> CircuitBoard:
	return board as CircuitBoard


## The camera and the markers belong to no scene while no board is open, so nothing else frees them.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for n in [cam, _aids]:
			if is_instance_valid(n) and n.get_parent() == null:
				n.free()


func close() -> void:
	if board == null:
		return
	_release()
	_clear_probes()
	board.changed.disconnect(_on_changed)
	board.event.disconnect(_on_event)
	if pcb():
		pcb().melted.disconnect(_on_melted)
		pcb().cooked.disconnect(_on_cooked)
	board.remove_child(cam)
	board.remove_child(_aids)
	for c in _aids.get_children():
		c.free()
	_ghost = null
	_nozzle = null
	board = null
	visible = false
	done.emit()


# ---- panels

func _build_ui() -> void:
	var places := Ui.panel(self, PRESET_LEFT_WIDE)
	_places = places.get_parent()
	Ui.label(places, "Still to fit", 18)
	var list_scroll := ScrollContainer.new()
	list_scroll.size_flags_vertical = SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_scroll.custom_minimum_size.x = 214
	places.add_child(list_scroll)
	places.add_child(_used_pick())
	_place_list.size_flags_horizontal = SIZE_EXPAND_FILL
	_place_list.add_theme_constant_override("separation", 4)
	list_scroll.add_child(_place_list)
	Ui.button(places, "Fit all I have", fit_all, "Puts every part from your drawers in its place. Soldering is up to you.")
	var left := Ui.panel(self, PRESET_LEFT_WIDE)
	_supply = left.get_parent()
	Ui.label(left, "Parts", 18)
	_owned.text = "Only what I have"
	_owned.focus_mode = FOCUS_NONE
	_owned.toggled.connect(func(_on): _count())
	left.add_child(_owned)
	left.add_child(_used_pick())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.x = 214
	left.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	for shelf in Parts.SHELVES:
		if shelf == Parts.BOARD_SHELF:
			continue  # nothing on it fits a protoboard
		var head := Ui.label(list, shelf, 13, Ui.DIM)
		_part_heads[shelf] = head
		for k in Parts.SHELVES[shelf]:
			var b := Ui.button(list, Parts.INFO[k].name, _pick_part.bind(k), Parts.INFO[k].about)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			b.toggle_mode = true
			_part_buttons[k] = b
	Ui.label(left, "Ready-made boards", 15, Ui.DIM)
	var pick := OptionButton.new()
	pick.focus_mode = FOCUS_NONE
	pick.fit_to_longest_item = false
	pick.add_item("Lay one out...")
	for n in Builds.LIST:
		pick.add_item(n)
		pick.set_item_tooltip(pick.item_count - 1, Builds.LIST[n])
	pick.item_selected.connect(func(i): _lay(pick, i))
	left.add_child(pick)

	var bar := Ui.panel(self, PRESET_CENTER_BOTTOM)
	_hint = Ui.label(bar, "", 14, Ui.DIM)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_child(row)
	for i in TOOLS.size():
		var b := Ui.button(row, "%d  %s" % [i + 1, TOOLS[i][1]], _pick_tool.bind(TOOLS[i][0]), TOOLS[i][2])
		b.toggle_mode = true
		_tool_buttons[TOOLS[i][0]] = b
	Ui.button(row, "Undo", undo, "Ctrl+Z takes back the last change")
	Ui.button(row, "Redo", undo.bind(false), "Ctrl+Y does it again")
	Ui.button(row, "Esc  Done", close)
	_wire_row = HBoxContainer.new()
	_wire_row.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_child(_wire_row)
	for c in ProtoBoard.WIRE_COLORS:
		_swatch(_wire_row, ProtoBoard.WIRE_COLORS[c], c, func(): _wire_color = c)

	_inspect = Ui.panel(self, PRESET_TOP_RIGHT)
	_inspect.custom_minimum_size.x = 270

	_meter_box = PanelContainer.new()
	add_child(_meter_box)
	_meter_box.set_anchors_and_offsets_preset(PRESET_CENTER_TOP, PRESET_MODE_MINSIZE, 16)
	_meter_box.grow_horizontal = GROW_DIRECTION_BOTH
	_meter_box.add_theme_stylebox_override("panel", Ui.box(Color(0.93, 0.72, 0.1), 10, Color(0.3, 0.2, 0.0), Vector2(12, 12)))
	var lcd := PanelContainer.new()
	lcd.add_theme_stylebox_override("panel", Ui.box(Color(0.66, 0.72, 0.62), 4, Color(0.3, 0.33, 0.28), Vector2(22, 6)))
	_meter_box.add_child(lcd)
	_meter = Ui.label(lcd, "- - - -", 34, Color(0.08, 0.1, 0.07))
	_meter.add_theme_font_override("font", Ui.mono())

	_tip = Label.new()
	_tip.add_theme_stylebox_override("normal", Ui.box(Color(0.04, 0.05, 0.06, 0.92), 5, Ui.LINE, Vector2(8, 4)))
	_tip.add_theme_font_size_override("font_size", 13)
	_tip.mouse_filter = MOUSE_FILTER_IGNORE
	_tip.visible = false
	add_child(_tip)


func _used_pick() -> UsedPick:
	var u := UsedPick.new()
	u.picked.connect(func(item):
		_pick_part(item.kind)
		_used = item
		_value = item.get("value", _value)
		_part_color = item.get("color", _part_color)
		_after_pick())
	_used_picks.append(u)
	return u


func _swatch(parent: Node, color: Color, name_: String, action: Callable) -> void:
	var b := Button.new()
	b.custom_minimum_size = Vector2(30, 22)
	b.tooltip_text = name_
	b.focus_mode = FOCUS_NONE
	for s in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(s, Ui.box(color, 4, Color.WHITE if s == "hover" else Color(1, 1, 1, 0.25)))
	b.pressed.connect(action)
	parent.add_child(b)


func _lay(pick: OptionButton, i: int) -> void:
	pick.select(0)
	if i == 0:
		return
	if board.parts.size() + board.wires.size() > 0:
		main.toast("Clear this board first: there is work on it.")
		return
	var large := pick.get_item_text(i) in Builds.LARGE
	if board.which == "mini" or large and board.which != "full":
		main.toast("This board is too small for that one. Take a %s one from the bench." % ("large" if large else "larger"))
		return
	var plan := Builds.plan(pick.get_item_text(i))
	_need = main.bank.missing(plan[0])
	if not _need.is_empty():
		_select(-1)
		main.toast("You don't have all the parts for that one yet.")
		return
	board.remember(board.to_save())
	for d in plan[0]:
		main.bank.take(d.kind)
	Builds.lay(board, pick.get_item_text(i))
	Sounds.play("tap", board.global_position)


func _pick_tool(t: String) -> void:
	tool = t
	kind = ""
	_used = {}
	_first = Vector2i(-1, -1)
	if t != "meter":
		_clear_probes()
	_after_pick()


func _pick_part(k: String) -> void:
	tool = "place"
	kind = k
	_used = {}
	_rot = 0
	_first = Vector2i(-1, -1)
	_value = Parts.INFO[k].get("value", 0.0)
	_after_pick()


func _after_pick() -> void:
	for t in _tool_buttons:
		_tool_buttons[t].set_pressed_no_signal(t == tool)
	for k in _part_buttons:
		_part_buttons[k].set_pressed_no_signal(k == kind and _used.is_empty())
	for u in _used_picks:
		u.show_picked(_used.get("uid", -1))
	_wire_row.visible = tool == "wire"
	_meter_box.visible = tool == "meter"
	if tool == "place" and pcb():
		_hint.text = "Click a connector that takes it. In a screw terminal, plus comes first. Esc puts it back."
	elif tool == "place":
		var two: bool = Parts.INFO[kind].has("leads")
		_hint.text = "Click a hole for %s, then one for %s. Esc puts it back." % Parts.INFO[kind].leads if two else "Click to place it. R turns it. Esc puts it back."
	else:
		for t in TOOLS:
			if t[0] == tool:
				_hint.text = PCB_HINTS.get(tool, t[2]) if pcb() else t[2]
	_draw_aids()
	_show_inspector()


# ---- what the mouse is over

func _local(at: Vector2) -> Vector3:
	var from := board.to_local(cam.project_ray_origin(at))
	var dir := board.global_basis.inverse() * cam.project_ray_normal(at)
	if absf(dir.y) < 1e-6:
		return Vector3.INF
	var t := (ProtoBoard.TOP - from.y) / dir.y
	return from + dir * t if t > 0 else Vector3.INF


## The hole under a point. On a circuit board the contacts of a connector go before its pads, except
## for the iron and the paste.
func _hole(p: Vector3) -> Vector2i:
	return pcb().contact_at(p) if pcb() and not tool in ["solder", "paste", "air"] else board.hole_at(p)


## The part or wire under a point: a pin first, then a wire's run, then a part's body.
func thing_at(p: Vector3) -> int:
	if board.beside_at(p) > 0:
		return board.beside_at(p)
	if pcb():  # a plug hides what it is in
		for d in board.parts:
			if not d.has("ref") and board.footprint(d).has_point(board.grid(p)):
				return d.id
	var g := board.grid(p)
	var h := board.hole_at(p)
	var used := board.taken()
	if used.has(h) and g.distance_to(_spot(h)) < 0.45:
		return used[h]
	var best := -1
	var near := 0.42
	for w in board.wires:
		var d := g.distance_to(Geometry2D.get_closest_point_to_segment(g, _spot(Vector2i(w.c, w.y)), _spot(Vector2i(w.c2, w.y2))))
		if d < near:
			near = d
			best = w.id
	if best > 0:
		return best
	var small := INF
	for d in board.parts:
		var f := _body(d)
		if f.has_point(g) and f.get_area() < small:
			small = f.get_area()
			best = d.id
	return best


## Where a hole is, in hole steps.
func _spot(h: Vector2i) -> Vector2:
	return board.grid(board.hole_pos(h.x, h.y))


## The area a part covers seen from above, wider than its pins for the modules.
func _body(d: Dictionary) -> Rect2:
	var f := board.footprint(d)
	if pcb() or d.has("c2") or d.get("rot", 0) != 0:
		return f
	var cover: Array = Parts.INFO[d.kind].get("cover", [])
	if cover:
		return f.grow_individual(cover[0], cover[1], cover[2], cover[3])
	match d.kind:
		"bmp280", "mpu6050": return f.grow_side(SIDE_TOP, 4.0)
		"gps": return f.grow_individual(3, 9, 3, 0)
		"oled": return f.grow_individual(3, 0, 3, 9)
		"pot": return f.grow(1.2)
	return f


## What a hole is connected to, through the board's copper and through wires, as text.
func _joined(h: Vector2i) -> String:
	var out := []
	for n in board.net_at(h):
		var pin: String = n[1]
		var one := "%s %s" % [n[0].get("ref", Parts.of(n[0]).name.get_slice(" ", 0)), Parts.pin_label(pin)]
		if one != board.spot_name(h):
			out.append(one)
	var text := board.spot_name(h) + ("" if out.is_empty() else ":  " + ", ".join(out.slice(0, 6)))
	if pcb() and not pcb().has_solder(h):
		var paste := pcb().has_paste(h)
		text = "%s: %s" % [board.spot_name(h), ("paste on it" if paste else "nothing on it yet") if pcb().part_on(h).is_empty() else "the paste hasn't melted" if paste else "not soldered"]
	if tool == "place" and Parts.INFO[kind].has("leads"):
		var leads: Array = Parts.INFO[kind].leads
		text = "%s goes here\n%s" % [{"+": "plus (+)", "-": "minus (-)", "A": "leg A, where the current goes in", "K": "leg K, where it comes out"}.get(leads[0 if _first.x < 0 else 1], "this end"), text]
		if kind in ["lipo", "batt9v", "psu"]:
			text += _battery_advice(h)
	return text


## Warns before a battery lead goes where it does harm or no good.
func _battery_advice(h: Vector2i) -> String:
	for n in board.net_at(h):
		var pin: String = n[1]
		var who: String = Parts.INFO[n[0].kind].name
		if not Parts.INFO[n[0].kind].get("chip", false):
			continue
		var power := Parts.power_pin(n[0].kind)
		if _first.x < 0:
			if pin.begins_with("GND"):
				return "\nWrong way round: plus on GND kills the %s." % who
			if pin == power:
				return "\nRight: this pin powers the %s." % who
			return "\nThe %s takes its battery on %s." % [who, power]
		return "\nRight: the current's way back." if pin.begins_with("GND") else "\nNot here: minus belongs on GND."
	return ""


## What keeps a bare chip from running, by what the simulation calls it.
const BARE := {
	"no_ground": "Its GND isn't connected.",
	"held": "Held in reset: RESET is low, or hangs in the air. It takes 10 k to plus. On an ESP32 the pin is called EN.",
	"loader": "Waits for a sketch, as its button to GND was held when it started. A restart without it runs the one it has.",
	"half": "AVCC has no power. Join it to VCC.",
	"no_crystal": "It has no clock: there is no crystal between XTAL1 and XTAL2.",
	"crystal_load": "The crystal doesn't swing, because its capacitors are too large. It wants 22 pF from each leg to GND.",
}


## What a chip board without power is missing, as far as its wiring shows.
func _why_dark(d: Dictionary) -> String:
	if Parts.INFO[d.kind].get("bare", false):
		var l: Dictionary = board.looks.get(d.id, {})
		return "\n" + BARE.get(l.get("trouble", ""), "%s at %s. It wants %s." % ["No voltage" if l.volts < 0.3 else "Only %.1f V" % l.volts, Parts.power_pin(d.kind), "3.0 to 3.6 V" if d.kind != "atmega" else "4.5 to 5.5 V"])
	var at := board.pins_of(d)
	var power := Parts.power_pin(d.kind)
	var near := board.net_at(at[power])
	var plus := near.filter(func(n): return n[1] == "+" and Parts.INFO[n[0].kind].has("leads"))
	if plus.is_empty() and near.any(func(n): return n[0].kind == "usb" and n[1] == "VBUS"):
		return "\nPut a cable into the board's USB socket."
	if plus.is_empty() and near.any(func(n): return n[0].kind == "jst"):
		return "\nNothing is plugged into its battery socket."
	if plus.is_empty():
		return "\nPlug in USB, or connect a battery: plus to %s, minus to GND." % power
	var back := false
	for g in ["GND", "GND2", "GND3", "GND4"]:
		if at.has(g):
			back = back or board.net_at(at[g]).any(func(n): return n[1] == "-" and n[0].kind != "jst")
	if not back:
		return "\nMinus isn't connected to GND, so no current flows."
	if plus.all(func(n): return n[0].get("input", 1.0) < 0.5):
		return "\nThe %s is switched off." % ("power supply" if plus[0][0].kind == "psu" else "battery")
	return "\nThe battery is too weak or empty." if plus[0][0].kind != "psu" else "\nThe power supply gives too little: click it to set it."


## Which chip a serial adapter or a USB socket is wired to, or what is wrong with the lines between them.
func _on_the_line(d: Dictionary, l: Dictionary) -> String:
	var chip := board.find(l.get("link", -1))
	if chip:
		return "\nWired to the %s." % Parts.of(chip).name
	var why: String = l.get("trouble", "")
	if d.kind == "usb" and why in ["", "no_chip"]:
		return ""  # it only takes power
	return "\nNo chip on it. " + AppIde.PORTS.get(why, AppIde.PORTS.no_chip)


## Why a part that has power does nothing, as far as its wiring shows.
func _why_idle(d: Dictionary, l: Dictionary) -> String:
	var at := board.pins_of(d)
	var joined := func(pin: String, to: String) -> bool:
		return board.net_at(at[pin]).any(func(n): return n[1] == to)
	match d.kind:
		"tft":
			if l.level < 0.1:
				return "The light behind the screen is off. Join BL to 3V3."
			if l.get("frame", PackedByteArray()).is_empty():
				return "RES is low, so the screen does nothing."
		"hc595":
			if l.level < 0.0:
				return "CLR is low, so it forgets every bit. Join it to plus."
			if l.level < 0.5:
				return "OE is high or not connected, so its outputs are off. Join it to GND."
		"a4988":
			if l.level < 0.5:
				if not joined.call("RESET", "SLEEP"):
					return "Asleep. Join RESET to SLEEP."
				if board.net_at(at.VMOT).size() < 2:
					return "It has no supply for the motor. VMOT takes 8 to 35 V."
				return "Off. It wants 8 V or more at VMOT, and ENABLE low or not connected."
		"nema17":
			if not (joined.call("A+", "1A") or joined.call("A+", "1B") or joined.call("A+", "2A") or joined.call("A+", "2B")):
				return "It needs an A4988 driver on its four wires."
	return ""


# ---- input

func _gui_input(e: InputEvent) -> void:
	if board == null:
		return
	if e is InputEventMouseMotion:
		if e.button_mask & MOUSE_BUTTON_MASK_RIGHT and tool != "meter" or e.button_mask & MOUSE_BUTTON_MASK_MIDDLE and e.shift_pressed:
			_yaw -= e.relative.x * 0.005
			_pitch = clampf(_pitch + e.relative.y * 0.005, 0.25, 1.5)
			_place_cam()
		elif e.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			_pan += Basis(Vector3.UP, _yaw) * Vector3(-e.relative.x, 0, -e.relative.y) * _dist * 0.0011
			var most := board.size / 2 + Vector3(0.03, 0, 0.03)
			_pan = _pan.clamp(-most, most)
			_place_cam()
		_moved(e.position)
	elif e is InputEventMouseButton:
		if e.button_index == MOUSE_BUTTON_WHEEL_UP and e.pressed:
			_dist = maxf(0.05, _dist * 0.9)
			_place_cam()
		elif e.button_index == MOUSE_BUTTON_WHEEL_DOWN and e.pressed:
			_dist = minf(0.4, _dist * 1.1)
			_place_cam()
		elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
			if tool == "meter":
				_clear_probes()
			elif _first.x >= 0:
				_first = Vector2i(-1, -1)
				_draw_aids()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_moved(e.position)
				click(_local(e.position))
			else:
				_release()


func key(e: InputEventKey) -> bool:
	if e.ctrl_pressed:
		if e.keycode in [KEY_Z, KEY_Y]:  # as the keys are labelled
			undo(e.keycode == KEY_Z and not e.shift_pressed)
			return true
		return false
	match e.physical_keycode:
		KEY_ESCAPE:
			if _first.x >= 0:
				_first = Vector2i(-1, -1)
				_draw_aids()
			elif tool != "select":
				_pick_tool("select")
			else:
				close()
		KEY_R:
			turn_part()
		KEY_DELETE, KEY_X:
			if selected > 0:
				_take_off(selected)
				_select(-1)
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
			var t: String = TOOLS[e.physical_keycode - KEY_1][0]
			if _tool_buttons[t].visible:
				_pick_tool(t)
		_:
			return false
	return true


## Takes back the last change, or does it again. Parts go back into the drawers, or come out of them.
func undo(back := true) -> void:
	if board == null:
		return
	_release()
	var from := board.past if back else board.future
	if from.is_empty():
		main.toast("Nothing to undo." if back else "Nothing to do again.", 2.0)
		return
	var then: Dictionary = from.back()
	var need := {}
	if not UsedBox.here.can_go_back(board, then):
		main.toast("That needs a used part which isn't in the crate any more.")
		return
	for d in then.parts:
		if board.find(d.id).is_empty() and not d.has("used"):
			need[Parts.drawer(d)] = need.get(Parts.drawer(d), 0) + 1
	var spare := {}
	for d in board.parts:
		if not d.has("used") and not then.parts.any(func(o): return o.id == d.id) and not board.looks.get(d.id, {}).get("broken", false):
			spare[Parts.drawer(d)] = spare.get(Parts.drawer(d), 0) + 1
	for k in need:
		if not main.bank.free_parts and main.bank.count(k) + spare.get(k, 0) < need[k]:
			main.toast("That needs a %s, and there is none left in the drawer." % Parts.INFO[k].name)
			return
	from.pop_back()
	(board.future if back else board.past).append(board.to_save())
	for k in spare:
		main.bank.give(k, spare[k])
	for k in need:
		for i in need[k]:
			main.bank.take(k)
	UsedBox.here.go_back(board, then)
	board.restore(then)
	_first = Vector2i(-1, -1)
	Sounds.play("tap", board.global_position, -14.0, 1.1)
	_select(selected if not board.find(selected).is_empty() else -1)


func turn_part() -> void:
	if tool == "place":
		_rot = (_rot + 1) % 4
		_draw_aids()
	elif selected > 0:
		var d := board.find(selected)
		if d.has("c2") or pcb():
			return
		for i in range(1, 4):
			var n: Dictionary = d.duplicate()
			n.rot = (d.rot + i) % 4
			if board.fits(n):
				board.remember(board.to_save())
				d.rot = n.rot
				d.soldered = false
				board.rebuild()
				return


func _moved(at: Vector2) -> void:
	var p := _local(at)
	var h := _hole(p) if p.is_finite() else Vector2i(-1, -1)
	if _soldering and p.is_finite():
		_solder(p)
	if _pasting and p.is_finite():
		_put_paste(p)
	if _air_at.is_finite() and p.is_finite():
		_air_at = p
	if is_instance_valid(_nozzle) and p.is_finite():
		_nozzle.position = p
	var empty := pcb().empty_at(p) if pcb() and tool == "select" and p.is_finite() and thing_at(p) < 0 else -1
	if h != hover or empty != _empty:
		hover = h
		_empty = empty
		if not _drag.is_empty() and h.x >= 0:
			_drag_to(h)
		_draw_aids()
	_tip.visible = (h.x >= 0 or _empty >= 0) and p.is_finite() and tool != "air"
	if tool == "air":
		_tip.position = at + Vector2(26, -46)
	elif _tip.visible:
		_tip.text = pcb().pcb.title_of(_empty) if _empty >= 0 else _joined(h)
		_tip.reset_size()
		_tip.position = (at + Vector2(18, 20)).clamp(Vector2.ZERO, size - _tip.size)


## A click at a point on the board.
func click(p: Vector3) -> void:
	if not p.is_finite():
		return
	var h := _hole(p)
	match tool:
		"select":
			var key_ := board.key_at(p)
			var id: int = key_[0] if key_ else thing_at(p)
			if id <= 0 and pcb() and pcb().empty_at(p) >= 0:
				fit(pcb().empty_at(p))
				return
			_select(id)
			if id > 0:
				var d := board.find(id)
				var what: String = d.get("kind", "")
				if key_ or what in ["button", "touch"]:
					_pressing = id
					board.set_input(id, key_[1] if key_ else 1.0)
					Sounds.play("click", board.global_position, -12.0)
				elif what == "switch":
					board.set_input(id, 0.0 if d.get("input", 0.0) > 0.5 else 1.0)
					Sounds.play("click", board.global_position, -10.0, 0.9)
				board.hand = what if ProtoBoard.HANDS.has(what) else ""
				if key_:
					return
				if h.x >= 0 and pcb() == null:
					var end := 0
					if d.has("c2"):
						end = 1 if h == Vector2i(d.c, d.y) else 2 if h == Vector2i(d.c2, d.y2) else 0
					_drag = {"id": id, "at": h, "end": end}
					_before = board.to_save()
		"place":
			if h.x >= 0:
				_place(h)
		"wire":
			if h.x < 0:
				return
			if _first.x < 0:
				if board.taken().has(h) and (pcb() == null or h.y == CircuitBoard.CONTACT):
					_say_full()
				else:
					_first = h
			else:
				var was := board.to_save()
				if board.add_wire(_first, h, _wire_color) > 0:
					board.remember(was)
					Sounds.play("tap", board.global_position, -14.0, 1.6)
				elif h != _first:
					_say_full()
				_first = Vector2i(-1, -1)
			_draw_aids()
		"solder":
			_soldering = true
			_before = board.to_save()
			if h.x >= 0 and pcb() and Parts.of(pcb().part_on(h)).get("under", false) and not pcb().has_solder(h):
				main.toast("Its pads are underneath, where no iron gets. It needs paste and hot air.")
			_solder(p)
		"paste", "air":
			if not main.bank.has("hotair"):
				main.toast("That takes the hot air station from the Parts Bin.")
				return
			_before = board.to_save()
			if tool == "paste":
				_pasting = true
				if h.x >= 0 and pcb().is_small(h) and not pcb().part_on(h).is_empty() and not pcb().has_solder(h):
					main.toast("%s is in the way. Take it off, put the paste on and set it down again." % pcb().part_on(h).ref)
				_put_paste(p)
			else:
				_air_at = p
				_hiss.stream = Sounds.fan()
				_hiss.play()
		"meter":
			if h.x < 0:
				return
			if _probes.size() >= 2:
				_probes.clear()
			_probes.append(h)
			if _probes.size() == 2:
				board.sim.probe(board.rig.hole(board, _probes[0]), board.rig.hole(board, _probes[1]))
			else:
				board.sim.probe(-1, -1)
			_draw_aids()
		"scope":
			var s := near_scope()
			if s and h.x >= 0:
				var was := s.board
				for other in _scopes():
					if other != s and other.board and other.board.rig == board.rig:
						other.take_off()
				s.clip(board, h)
				Sounds.play("tap", board.global_position, -14.0, 1.5)
				if was != s.board:
					_show_inspector()
		"cable":
			var id := thing_at(p)
			if board.sockets().any(func(d): return d.id == id):
				toggle_cable(id)
			elif board.find(id).get("kind", "") == "ribbon":
				toggle_ribbon(id)
		"delete":
			var id := thing_at(p)
			if id > 0:
				_take_off(id)
				Sounds.play("tap", board.global_position, -14.0, 1.3)
				_select(-1)
			elif pcb():
				var t := pcb().track_at(p)
				if t:
					board.remember(board.to_save())
					pcb().cut(t[0], t[1])
					Sounds.play("rip", board.global_position, -16.0, 1.8)


func _release() -> void:
	if _pressing > 0:
		board.set_input(_pressing, 0.0)
		if is_instance_valid(_kept):
			_kept.set_pressed_no_signal(false)
		Sounds.play("click", board.global_position, -16.0, 0.8)
	_pressing = -1
	if board:
		board.hand = ""
	_drag = {}
	_soldering = false
	_pasting = false
	_air_at = Vector3.INF
	_hiss.stop()
	_before = {}


## The layout from before a drag or a sweep with the iron counts as one step to undo.
func _changing() -> void:
	if not _before.is_empty():
		board.remember(_before)
		_before = {}


## Joins a ribbon socket to the nearest free one on another board, or pulls its cable.
func toggle_ribbon(id: int) -> void:
	if board.ribbon_of(id):
		board.rig.part(id)
	else:
		var from := board.ribbon_point(id).origin
		var best := []
		for b: ProtoBoard in main.boards:
			if b == board or main.rockets.any(func(r): return r.board in [b, board]):
				continue
			for d in b.parts:
				if d.kind == "ribbon" and b.ribbon_of(d.id).is_empty():
					var far := b.ribbon_point(d.id).origin.distance_to(from)
					if far < Rig.REACH and (best.is_empty() or far < best[0]):
						best = [far, b, d.id]
		if best.is_empty():
			main.toast("No other board with a free ribbon socket is close enough. Put one right next to this one.")
			return
		if not Rig.join(board, id, best[1], best[2]):
			main.toast("Those two can't be joined.")
			return
	Sounds.play("click", board.global_position, -8.0, 0.8)
	_show_inspector()


func toggle_cable(id: int) -> void:
	if board.cables.has(id):
		board.unplug(id)
	elif not board.plug(id, main.nearest_computer(board.usb_point(id))):
		main.toast("No computer is close enough for the cable. Bring them closer together.")
		return
	Sounds.play("click", board.global_position, -8.0, 0.6)
	_show_inspector()


func _say_full() -> void:
	main.toast("There is a wire or a plug on that pin already." if pcb() else "That hole is full. Any other hole in its strip joins the same way.")


func _place(h: Vector2i) -> void:
	var info: Dictionary = Parts.INFO[kind]
	var d := {"kind": kind, "c": h.x, "y": h.y}
	if pcb():
		d = pcb().plug_at(kind, h)
		if d.is_empty():
			var into := Parts.INFO.keys().filter(func(k): return kind in Parts.INFO[k].get("takes", [])).map(func(k): return Parts.INFO[k].name.get_slice(",", 0))
			main.toast("It goes into a %s, once that is on the board." % " or a ".join(into.reduce(func(a, n): return a if n in a else a + [n], [])))
			return
	if info.has("value"):
		d.value = _value
	if info.has("colors"):
		d.color = _part_color
	if info.has("leads") and not d.has("c2"):
		if _first.x < 0:
			if board.taken().has(h):
				_say_full()
				return
			_first = h
			_draw_aids()
			return
		if pcb() and _first == h or pcb() == null and Vector2(_first - h).length() < info.min:
			main.toast("Its legs need to be further apart.")
			return
		if pcb() == null and Vector2(_first - h).length() > 8.5 and not info.get("far", false):
			main.toast("Its legs don't reach that far. Use a wire for the rest.")
			return
		d.merge({"c": _first.x, "y": _first.y, "c2": h.x, "y2": h.y}, true)
	elif not info.has("leads"):
		d.rot = 0 if pcb() else _rot
	if _used:
		d.merge(UsedBox.to_part(_used), true)
	elif not main.bank.has(kind):
		main.toast("You have no %s left. Buy one at the Parts Bin, in a computer's Browser." % info.name)
		return
	var was := board.to_save()
	var id := board.add_part(d)
	_first = Vector2i(-1, -1)
	if id > 0:
		board.remember(was)
		if _used:
			UsedBox.here.take(_used.uid)
		else:
			main.bank.take(kind)
	if id < 0:
		main.toast("There is something on these pins already." if pcb() else "It doesn't fit there: a pin would miss the board or land in a full hole.")
	else:
		Sounds.play("tap", board.global_position, -10.0, 1.2)
		if info.get("chip", false) or not info.has("leads") or kind == "psu" or pcb() or _used:
			_pick_tool("select")
			_select(id)
	_draw_aids()


func _drag_to(h: Vector2i) -> void:
	var d := board.find(_drag.id)
	if d.is_empty() or (_pressing > 0 and h == _drag.at):
		return
	var by: Vector2i = h - _drag.at
	var n := d.duplicate()
	if _drag.end != 2:
		n.c += by.x
		n.y += by.y
	if d.has("c2") and _drag.end != 1:
		n.c2 += by.x
		n.y2 += by.y
	var ok := false
	if n.has("kind"):
		ok = board.fits(n)
	else:
		var used := board.taken()
		ok = Vector2i(n.c, n.y) != Vector2i(n.c2, n.y2)
		for p in [Vector2i(n.c, n.y), Vector2i(n.c2, n.y2)]:
			ok = ok and board.has_hole(p.x, p.y) and used.get(p, d.id) == d.id
	if ok:
		_changing()
		_drag.at = h
		d.merge(n, true)
		d.soldered = false
		board.rebuild()


## Puts a part from the drawer in its place on a circuit board.
func fit(i: int) -> void:
	var b := pcb()
	var d: Dictionary = b.pcb.parts[i]
	var other := b.in_the_way_of(i)
	if other >= 0:
		main.toast("%s doesn't fit: %s is in the way." % [d.ref, b.pcb.parts[other].ref])
		return
	var used := UsedBox.here.like(d) if not main.bank.has(Parts.drawer(d)) else {}
	if not main.bank.has(Parts.drawer(d)) and used.is_empty():
		_need = main.bank.missing([d])
		_select(-1)
		main.toast("You have no %s left." % Parts.of(d).name)
		return
	if Parts.of(d).get("under", false) and b.unpasted(i):
		main.toast("%s has its pads underneath. Put solder paste on them before it goes on." % d.ref)
		return
	board.remember(board.to_save())
	_empty = -1
	if used:
		_select(b.fit_part(i, UsedBox.to_part(UsedBox.here.take(used.uid))))
		main.toast("The drawer is empty, so you take one from the crate of used parts, %s." % UsedBox.story(used))
	else:
		main.bank.take(Parts.drawer(d))
		_select(b.fit_part(i))
	Sounds.play("tap", board.global_position, -10.0, 1.2)


## All parts that are in the drawers and fit. What is missing can go in the shop's basket. Small parts
## wait for their paste, if there is any in the house.
func fit_all() -> void:
	var b := pcb()
	var was := board.to_save()
	var before := b.parts.size()
	var waiting := 0
	for i in b.missing():
		var from := Parts.drawer(b.pcb.parts[i])
		if not main.bank.has(from) or b.in_the_way_of(i) >= 0:
			continue
		if b.unpasted(i) and (main.bank.has("hotair") or Parts.of(b.pcb.parts[i]).get("under", false)):
			waiting += 1
			continue
		main.bank.take(from)
		b.fit_part(i)
	if waiting:
		main.toast("%s for solder paste on the pads. Put it on with the Paste tool, then press this again." % Ui.count(waiting, "small part waits", "small parts wait"), 7.0)
	if b.parts.size() > before:
		board.remember(was)
		Sounds.play("tap", board.global_position)
	_need = main.bank.missing(b.missing().map(func(i): return b.pcb.parts[i]))
	_select(-1)


## The list of what a circuit board still needs.
func _show_places() -> void:
	for c in _place_list.get_children():
		_place_list.remove_child(c)
		c.queue_free()
	if pcb() == null:
		return
	for i in pcb().missing():
		var d: Dictionary = pcb().pcb.parts[i]
		var b := Ui.button(_place_list, pcb().pcb.title_of(i), fit.bind(i), "Click to put it in its place")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.modulate.a = 1.0 if main.bank.has(Parts.drawer(d)) or UsedBox.here.like(d) else 0.55
		b.mouse_entered.connect(func(): _point_at(i))
		b.mouse_exited.connect(func(): _point_at(-1))
	if pcb().missing().is_empty():
		Ui.wrapped(_place_list, "Every part is in its place.", 200)
	var plugs := pcb().pluggable()
	_used_picks[0].only(plugs)
	if plugs:
		Ui.label(_place_list, "To plug in", 15, Ui.DIM)
	for k in plugs:
		var b := Ui.button(_place_list, Parts.INFO[k].name, _pick_part.bind(k), "Click this, and then the connector it goes into")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.modulate.a = 1.0 if main.bank.has(k) else 0.55


## Shows on the board where a part goes.
func _point_at(i: int) -> void:
	_empty = i
	_draw_aids()


func _solder(p: Vector3) -> void:
	if pcb():
		var h := board.hole_at(p)
		if h.x >= 0 and not pcb().part_on(h).is_empty() and not pcb().has_solder(h):
			_changing()
			pcb().solder_pad(h)
			Sounds.play("sizzle", board.global_position, -10.0, randf_range(0.9, 1.15))
			_smoke(p)
			_tip.text = _joined(h)
		return
	var id := thing_at(p)
	if id < 0:
		return
	var d := board.find(id)
	if d.loose:
		board.reseat(id)
	if not d.soldered:
		_changing()
		board.solder(id)
		Sounds.play("sizzle", board.global_position, -10.0, randf_range(0.9, 1.15))
		_smoke(p)


func _put_paste(p: Vector3) -> void:
	var h := board.hole_at(p)
	if h.x < 0 or not pcb().is_small(h) or pcb().has_paste(h) or not pcb().part_on(h).is_empty():
		return
	_changing()
	pcb().paste(h)
	Sounds.play("tap", board.global_position, -22.0, 0.7)
	_tip.text = _joined(h)


## Blows for as long as the mouse is held, and says how hot the part under it is by now.
func _blow(delta: float) -> void:
	var top := pcb().blow(_air_at, delta)
	_tip.visible = true
	if top.is_empty():
		_tip.text = "No small part here"
	else:
		var d := board.find(top[0])
		var why := "Broken by the heat" if board.looks.get(d.id, {}).get("broken", false) else "The paste melts at %d" % CircuitBoard.MELTS if pcb().wet_pins(d) \
			else "Soldered. Take the air away." if d.soldered else "There is no paste under it"
		_tip.text = "%s: %d °C\n%s" % [d.ref, roundi(top[1]), why]
	_tip.reset_size()


func _on_melted(at: Vector3) -> void:
	_changing()
	Sounds.play("sizzle", board.global_position, -16.0, 1.3)
	_smoke(at)


func _on_cooked(id: int) -> void:
	var d := board.find(id)
	main.toast("%s got too hot and is broken. Its paste melts at %d °C: take the air away soon after that." % [d.ref, CircuitBoard.MELTS], 8.0)
	Sounds.play("fizz", board.global_position)
	_show_inspector.call_deferred()


func _smoke(p: Vector3) -> void:
	var s := CPUParticles3D.new()
	s.one_shot = true
	s.amount = 14
	s.lifetime = 1.3
	s.explosiveness = 0.5
	s.direction = Vector3.UP
	s.spread = 14.0
	s.gravity = Vector3(0, 0.05, 0)
	s.initial_velocity_min = 0.02
	s.initial_velocity_max = 0.05
	s.scale_amount_min = 0.015 * _dist
	s.scale_amount_max = 0.037 * _dist
	var q := QuadMesh.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.85, 0.87, 0.9, 0.16)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.albedo_texture = RocketNode.dot()
	q.material = m
	s.mesh = q
	board.add_child(s)
	s.position = p
	s.emitting = true
	s.finished.connect(s.queue_free)


func _clear_probes() -> void:
	_probes.clear()
	if board:
		board.sim.probe(-1, -1)
	_draw_aids()


# ---- aids drawn on the board

func _place_cam() -> void:
	var dir := Vector3(0, sin(_pitch), cos(_pitch)).rotated(Vector3.UP, _yaw)
	cam.position = _pan + Vector3(0, ProtoBoard.TOP, 0) + dir * _dist
	cam.basis = Basis.looking_at(-dir, Vector3.UP)


func _dot3(h: Vector2i, color: Color, r := 0.0011) -> void:
	var t := TorusMesh.new()
	t.inner_radius = r * 0.72
	t.outer_radius = r
	var m := MeshKit.mat(color, 0.5, 0.0, 1.2)
	MeshKit.add(_aids, t, m, board.hole_pos(h.x, h.y) + Vector3(0, 0.0003, 0))


## The copper strip that the hole under the mouse belongs to.
func _draw_strip() -> void:
	var row: int = Parts.ROWS[hover.y]
	var strip := []
	if row in [0, 1, 12, 13]:
		strip = [Vector2(0, hover.y), Vector2(board.cols - 1, hover.y)]
	else:
		strip = [Vector2(hover.x, 3 if row < 7 else 10), Vector2(hover.x, 7 if row < 7 else 14)]
	var a := board.hole_pos(strip[0].x, strip[0].y)
	var b := board.hole_pos(strip[1].x, strip[1].y)
	MeshKit.box(_aids, Vector3(absf(b.x - a.x) + 0.0022, 0.0001, absf(b.z - a.z) + 0.0022), MeshKit.mat(Color(1.0, 0.75, 0.25, 0.28), 0.6), (a + b) / 2 + Vector3(0, 0.00015, 0))


func _draw_aids() -> void:
	for c in _aids.get_children():
		c.queue_free()
	_ghost = null
	_nozzle = null
	if board == null:
		return
	if tool == "air" and main.bank.has("hotair"):
		_nozzle = Node3D.new()
		_nozzle.position = _local(get_local_mouse_position())
		if not _nozzle.position.is_finite():
			_nozzle.position = Vector3(0, ProtoBoard.TOP, 0)
		_nozzle.rotation_degrees = Vector3(-52, 0, -30)  # leaning away, so that the part stays in sight
		_nozzle.scale = Vector3.ONE * 0.7
		_aids.add_child(_nozzle)
		SmallModels.nozzle(_nozzle, Vector3(0, 0.005, 0))
	if hover.x >= 0 and tool in ["place", "wire", "meter", "select", "scope"]:
		if pcb():  # every pad on the same copper
			for h in pcb().along(hover):
				_dot3(h, Color(1.0, 0.55, 0.15), 0.0013)
		else:
			_draw_strip()
		_dot3(hover, Color(1, 0.8, 0.3))
	if _first.x >= 0:
		_dot3(_first, Color(0.3, 1.0, 0.5), 0.0014)
	for i in _probes.size():
		var at := board.hole_pos(_probes[i].x, _probes[i].y)
		var c := Color(0.85, 0.1, 0.08) if i == 0 else Color(0.06, 0.06, 0.07)
		var lean := Vector3(18 if i == 0 else 22, 0, 16 if i == 0 else -16)
		var probe := Node3D.new()
		_aids.add_child(probe)
		probe.position = at
		probe.rotation_degrees = lean
		MeshKit.cyl(probe, 0.0003, 0.012, MeshKit.mat(Color(0.85, 0.85, 0.87), 0.2, 0.9), Vector3(0, 0.006, 0), Vector3.ZERO, 0.0008, 8)
		MeshKit.cyl(probe, 0.0028, 0.05, MeshKit.mat(c, 0.4), Vector3(0, 0.037, 0), Vector3.ZERO, 0.004, 14)
	if tool == "wire" and _first.x >= 0 and hover.x >= 0 and hover != _first:
		var a := board.hole_pos(_first.x, _first.y)
		var b := board.hole_pos(hover.x, hover.y)
		MeshKit.add(_aids, MeshKit.tube(MeshKit.arch(a, b, 0.006 + a.distance_to(b) * 0.28), 0.00075), MeshKit.mat(ProtoBoard.WIRE_COLORS[_wire_color], 0.5))
	if tool == "place" and hover.x >= 0:
		var d := {"kind": kind, "c": hover.x, "y": hover.y, "rot": _rot, "value": _value, "color": _part_color}
		if pcb():
			return  # the dot on the contact says enough
		if Parts.INFO[kind].has("leads"):
			if _first.x < 0 or _first == hover:
				return
			d.merge({"c": _first.x, "y": _first.y, "c2": hover.x, "y2": hover.y}, true)
		_ghost = Parts.build(d)
		_aids.add_child(_ghost)
		_ghost.position = board.hole_pos(d.c, d.y)
		if not board.fits(d):
			_tint(_ghost, MeshKit.mat(Color(1.0, 0.2, 0.15, 0.55), 0.6))
	if pcb() and _empty in pcb().missing():
		var lying := pcb().ghost(_empty)
		_aids.add_child(lying)
		_tint(lying, MeshKit.mat(Color(1.0, 0.75, 0.3, 0.45), 0.6))
	if selected > 0:
		var d := board.find(selected)
		if not d.is_empty():
			var a := _spot(Vector2i(d.c, d.y)) if not d.has("kind") else Vector2.ZERO
			var r := _body(d) if d.has("kind") else Rect2(a, Vector2.ZERO).expand(_spot(Vector2i(d.c2, d.y2))).grow(0.5)
			var edge := MeshKit.mat(Color(1.0, 0.7, 0.2), 0.5, 0.0, 1.5)
			var c := board.place(r.get_center()) + Vector3(0, 0.0004, 0)
			var s := r.size * Parts.P
			for z in [-1, 1]:
				MeshKit.box(_aids, Vector3(s.x, 0.0003, 0.0004), edge, c + Vector3(0, 0, z * s.y / 2))
				MeshKit.box(_aids, Vector3(0.0004, 0.0003, s.y), edge, c + Vector3(z * s.x / 2, 0, 0))


func _tint(n: Node, m: Material) -> void:
	if n is MeshInstance3D:
		n.material_override = m
	for c in n.get_children():
		_tint(c, m)


# ---- the selected part

func _select(id: int) -> void:
	selected = id
	_show_inspector()
	_draw_aids()


func _on_changed() -> void:
	if selected > 0 and board.find(selected).is_empty():
		selected = -1
	if pcb():
		_show_places()
		if selected < 0:
			_show_inspector.call_deferred()
	_draw_aids()


func _on_event(id: int, what: String) -> void:
	var d := board.find(id)
	var who: String = Parts.of(d).name if d.has("kind") else "part"
	var bare: bool = d.has("kind") and Parts.INFO[d.kind].get("bare", false)
	if bare and BARE.has(what):
		main.toast("The %s has power but doesn't run. %s" % [who, BARE[what]], 7.0)
		return
	main.toast({
		"unsteady": "The %s restarted by itself: its supply dipped for a moment. It needs %s close to it, from plus to GND." % [who, "10 uF" if bare and d.kind != "atmega" else "100 nF"],
		"led_burnt": "The %s burnt out. It needs a resistor, or a larger one." % who,
		"chip_burnt": "The %s let its smoke out: too much voltage. Click it to fit a new one." % who,
		"chip_reversed": "Plus and minus were the wrong way round, and that killed the %s. Minus goes to GND. Click it to fit a new one." % who,
		"no_ground": "The %s has no ground, so no current flows. Connect minus to its GND pin." % who,
		"weak_battery": "That is too little voltage for the %s." % who if bare else "That is too little voltage to start the %s: VIN wants 5 V or more. Use the 9 V battery, a power supply, or an ESP32-C3." % who,
		"module_burnt": "The %s died: that was too much voltage for it." % who,
		"pin_overload": "Something draws too much current from a pin of the %s. Let a transistor or MOSFET do the switching." % who,
		"transistor_burnt": "The %s burnt out: too much current. It needs a resistor at B, and less load." % who,
		"battery_short": "The battery is shorted! You switched it off just in time.",
		"resistor_hot": "A resistor is getting very hot.",
		"regulator_hot": "The %s is too hot to touch. Feed it a lower voltage or draw less current: every volt left over becomes heat." % who,
		"pin_overvoltage": "Too much voltage on a pin of the %s." % who,
		"cable_pulled": "The USB cable came out.",
	}.get(what, what))
	if what.ends_with("burnt") or what == "chip_reversed":
		_show_inspector.call_deferred()  # a poll later, when it is known to be broken
		Sounds.play("fizz", board.global_position)
		var m := board.model(id)
		if m:
			_smoke(m.position)


func _show_inspector() -> void:
	for c in _inspect.get_children():
		_inspect.remove_child(c)
		c.queue_free()
	_live = null
	_scope_said = []
	if board == null:
		return
	if tool == "place":
		var info: Dictionary = Parts.INFO[kind]
		Ui.label(_inspect, info.name, 18)
		Ui.wrapped(_inspect, info.about, 270)
		if _used:
			UsedPick.about(_inspect, _used)
			return
		if not main.bank.has(kind):
			_offer({kind: 1})
		_options({"value": _value, "color": _part_color}, info, func(k, v):
			if k == "value": _value = v
			else: _part_color = v
			_draw_aids())
		return
	if tool == "scope":
		_show_scope()
		return
	if tool in FLAT_TOOLS:
		_show_station()
		return
	var d := board.find(selected) if selected > 0 else {}
	if d.is_empty() and pcb():
		_show_pcb()
		return
	if d.is_empty():
		Ui.label(_inspect, board.title.capitalize(), 18)
		var loose := board.loose_count()
		var all := board.parts.size() + board.wires.size()
		Ui.wrapped(_inspect, "Empty. Pick a part on the left, or lay out a ready-made board." if all == 0 else "%s, %s, %.0f g.\n%s" % [
			Ui.count(board.parts.size(), "part"), Ui.count(board.wires.size(), "wire"), board.payload_mass() * 1000.0,
			"Everything is soldered." if loose == 0 else "%d not soldered yet." % loose], 270)
		if all > 0:
			Ui.button(_inspect, "Clear the board", _clear_board, "Everything goes back into the drawers")
			if board.parts:
				Ui.button(_inspect, "Make a circuit board of it", design_it, "Opens the Circuits program on the computer with these parts and connections. This board stays as it is.")
				Ui.button(_inspect, "Share this board", share, "Saves it as a file, with its sketch, for somebody else who has the game")
		elif not _need.is_empty():
			_offer(_need)
		return
	if not d.has("kind"):
		Ui.label(_inspect, "Wire", 18)
		Ui.wrapped(_inspect, "%s to %s. %s" % [board.spot_name(Vector2i(d.c, d.y)), board.spot_name(Vector2i(d.c2, d.y2)), _joint(d)], 270)
		Ui.button(_inspect, "Remove", func(): _take_off(selected); _select(-1))
		return
	var info := Parts.of(d)
	Ui.label(_inspect, info.name, 18)
	Ui.wrapped(_inspect, info.about, 270)
	_live = Ui.label(_inspect, "", 15, Ui.ACCENT)
	Ui.label(_inspect, _joint(d), 14, Ui.DIM)
	if d.has("used"):
		UsedPick.about(_inspect, UsedBox.from_part(d))
	else:
		_options(d, info, func(k, v):
			board.remember(board.to_save())
			d[k] = v
			board.rebuild())
	match d.kind:
		"pot":
			Ui.slider(_inspect, 0, 1, 0.01, d.get("input", 0.5), func(v): board.set_input(d.id, v))
		"xiao_sense":
			Ui.label(_inspect, "Tilt of the camera: ahead, up, back", 14, Ui.DIM)
			Ui.slider(_inspect, 0, BoardCams.MOST, 0.01, d.get("input", BoardCams.TILT), func(v): board.set_input(d.id, v))
		"joystick":
			var pad := StickPad.new()
			pad.moved.connect(func(at: Vector2):
				board.set_axis(d.id, 0, at.x)
				board.set_axis(d.id, 1, at.y))
			_inspect.add_child(pad)
			_hold(_inspect, "Press it", d.id, 2)
		"encoder":
			var row := HBoxContainer.new()
			_inspect.add_child(row)
			for by in [-1, 1]:
				Ui.button(row, "Turn left" if by < 0 else "Turn right", func():
					board.set_axis(d.id, 0, board.axis(d.id, 0) + by)
					Sounds.play("click", board.global_position, -18.0, 1.6)).size_flags_horizontal = SIZE_EXPAND_FILL
			_hold(_inspect, "Press it", d.id, 1)
		"lipo", "batt9v":
			var sw := CheckButton.new()
			sw.text = "Switched on"
			sw.focus_mode = FOCUS_NONE
			sw.button_pressed = d.get("input", 1.0) > 0.5
			sw.toggled.connect(func(on):
				board.set_input(d.id, 1.0 if on else 0.0)
				Sounds.play("click", board.global_position))
			_inspect.add_child(sw)
			if d.kind == "batt9v":
				Ui.button(_inspect, "Swap for a fresh one", func():
					if _from_drawer("batt9v"):
						board.sim.set_charge(d.id, 1.0))
		"psu":
			_show_supply(d)
		"buck":
			var said := Ui.label(_inspect, "Set to %.2f V" % d.input, 14)
			Ui.slider(_inspect, 1.25, 30.0, 0.05, d.input, func(v):
				said.text = "Set to %.2f V" % v
				board.set_input(d.id, v))
		"sdcard":
			_show_card(d)
	DriveParts.options(_inspect, board, d, main.bank, _show_inspector)
	if ProtoBoard.HANDS.has(d.kind):
		Ui.wrapped(_inspect, "Hold the mouse on it to %s." % ProtoBoard.HANDS[d.kind], 270, 14, Ui.ACCENT)
	if board.looks.get(d.id, {}).get("broken", false):
		if not main.bank.has(Parts.drawer(d)):
			_offer({Parts.drawer(d): 1})
		Ui.button(_inspect, "Fit a new one", func():
			if not _from_drawer(Parts.drawer(d)):
				return
			_select(board.replace_part(d.id))
			Sounds.play("tap", board.global_position))
	if Parts.has_usb(d.kind):
		Ui.button(_inspect, "Unplug USB" if board.cables.has(d.id) else "Plug USB into the computer", toggle_cable.bind(d.id))
	if d.kind == "button":
		_kept = CheckButton.new()
		_kept.text = "Keep it pressed"
		_kept.tooltip_text = "Then you have the mouse free for another button"
		_kept.focus_mode = FOCUS_NONE
		_kept.button_pressed = board.looks.get(d.id, {}).get("level", 0.0) > 0.5 and _pressing != d.id
		_kept.toggled.connect(func(on):
			board.set_input(d.id, 1.0 if on else 0.0)
			Sounds.play("click", board.global_position, -12.0 if on else -16.0))
		_inspect.add_child(_kept)
	if info.get("chip", false) and not info.get("bare", false):
		Ui.button(_inspect, "Press reset", func():
			board.sim.reset_chip(d.id)
			Sounds.play("click", board.global_position, -12.0))
	if d.kind == "ribbon":
		Ui.button(_inspect, "Pull the ribbon cable" if board.ribbon_of(d.id) else "Join it to the nearest board", toggle_ribbon.bind(d.id))
	if d.loose:
		Ui.button(_inspect, "Push it back in", func(): board.reseat(d.id); _show_inspector())
	Ui.button(_inspect, "Remove", func(): _take_off(selected); _select(-1))


## A circuit board as a whole.
func _show_pcb() -> void:
	var b := pcb()
	Ui.label(_inspect, b.title, 18)
	var dry := b.dry_pins()
	var text := "%s by %s mm, %.1f g.\n%d of %d parts on it." % [Ui.num(b.pcb.w), Ui.num(b.pcb.h), b.payload_mass() * 1000.0, b.parts.filter(func(d): return d.has("ref")).size(), b.pcb.parts.size()]
	if b.parts:
		text += "\n%s without solder: no contact there." % Ui.count(dry, "pin") if dry else "\nEverything on it is soldered."
	if b.wires:
		text += "\n%s added." % Ui.count(b.wires.size(), "wire")
	Ui.wrapped(_inspect, text, 270)
	var dull := b.unpasted_pads()
	if dull:
		Ui.wrapped(_inspect, "%s no solder paste on yet." % Ui.count(dull, "small pad has", "small pads have"), 270, 14, Ui.DIM)
		if b.design.get("stencil", false) and main.bank.has("hotair"):
			Ui.button(_inspect, "Paste through the stencil", spread, "Lays the stencil on the board and wipes paste over it: every small pad at once")
	if not _need.is_empty():
		_offer(_need)
	if b.parts.size() + b.wires.size() > 0:
		Ui.button(_inspect, "Take everything off", _clear_board, "The parts go back into the drawers")
	Ui.button(_inspect, "Share this board", share, "Saves its design as a file, with the sketch, for somebody else who has the game")


## Paste on all small pads at once, with the stencil that came with the board.
func spread() -> void:
	board.remember(board.to_save())
	pcb().paste_all()
	Sounds.play("tap", board.global_position, -12.0, 0.6)
	_show_inspector()


## What the paste and hot air tools need, or how to use them.
func _show_station() -> void:
	Ui.label(_inspect, Goods.title("hotair"), 18)
	if not main.bank.has("hotair"):
		Ui.wrapped(_inspect, Goods.about("hotair"), 270)
		_offer({"hotair": 1})
		return
	Ui.wrapped(_inspect, "1. Paste on every small pad.\n2. Set the parts down in it.\n3. Hot air until the paste turns to shiny solder.", 270)
	var dull := pcb().unpasted_pads()
	Ui.label(_inspect, "%s without paste." % Ui.count(dull, "free pad") if dull else "Every free pad has its paste.", 14, Ui.ACCENT)
	if dull and pcb().design.get("stencil", false):
		Ui.button(_inspect, "Paste through the stencil", spread, "Lays the stencil on the board and wipes paste over it: every small pad at once")


## Turns the work on this protoboard into a design, and shows it on the computer.
func design_it() -> void:
	var c := Pcb.from_board(board, Pcb.new_name())
	c.store()
	var computer: Laptop = main.nearest_computer(board.global_position)
	if computer.global_position.distance_to(board.global_position) > 3.0:
		main.toast("The design is ready, as %s. Open it in the Circuits program of a computer." % c.name, 8.0)
		return
	close()
	computer.desk.circuits.open(c.name)
	computer.desk.show_app("Circuits")
	main.open_laptop(computer)


## Out of the way first: Sharing has a window of its own.
func share() -> void:
	var b := board
	close()
	Sharing.of(main).share_board(b)


## What is on an SD card, and a way to get it off.
func _show_card(d: Dictionary) -> void:
	var card := Paths.chips().path_join("card-%d.img" % d.id)
	var files := BoardSim.card_files(card)
	if files.is_empty():
		Ui.wrapped(_inspect, "The card is empty.", 270)
	for f in files.slice(0, 8):
		Ui.label(_inspect, "%s   %s" % [f.path, "%d bytes" % f.size if f.size < 1000 else "%.1f kB" % (f.size / 1000.0)], 14)
	if files.size() > 8:
		Ui.label(_inspect, "and %d more" % (files.size() - 8), 14, Ui.DIM)
	if files:
		Ui.button(_inspect, "Copy to the computer", _copy_card.bind(card), "They go to the Data program")
	Ui.button(_inspect, "Look again", _show_inspector)


func _copy_card(card: String) -> void:
	var last := ""
	for f in BoardSim.card_files(card):
		var name_: String = f.path.replace("/", "_").validate_filename()
		var to := FileAccess.open(Paths.downloads().path_join(name_), FileAccess.WRITE)
		if to:
			to.store_buffer(BoardSim.card_read(card, f.path))
			to.close()
			if name_.get_extension().to_lower() == "csv":
				last = name_
	Sounds.play("click", board.global_position)
	if last != "":
		main.laptop.desk.data.open(last)
	main.toast("Copied. %s" % ("%s is open in the Data program." % last if last else "The files are in the Downloads folder."))


## The switch and the two knobs of a bench supply.
func _show_supply(d: Dictionary) -> void:
	var sw := CheckButton.new()
	sw.text = "Switched on"
	sw.focus_mode = FOCUS_NONE
	sw.button_pressed = d.input > 0.5
	sw.toggled.connect(func(on):
		board.set_input(d.id, 1.0 if on else 0.0)
		Sounds.play("click", board.global_position))
	_inspect.add_child(sw)
	var v := Ui.label(_inspect, "", 14)
	var vs := Ui.slider(_inspect, 0.0, 30.0, 0.1, d.volts, func(_v): pass)
	var row := HBoxContainer.new()
	_inspect.add_child(row)
	for at in [3.3, 5.0, 9.0, 12.0]:
		Ui.button(row, "%s V" % String.num(at, 1), func(): vs.value = at).size_flags_horizontal = SIZE_EXPAND_FILL
	var a := Ui.label(_inspect, "", 14)
	# Steps of a hundredth of the way, finer at the low end.
	var as_ := Ui.slider(_inspect, 0.0, 1.0, 0.005, sqrt(d.amps / 3.0), func(_v): pass)
	var set_ := func(_x := 0.0) -> void:
		var most := maxf(snappedf(as_.value * as_.value * 3.0, 0.005), 0.005)
		v.text = "Voltage: %.1f V" % vs.value
		a.text = "Never more than: %d mA" % roundi(most * 1000.0)
		board.set_supply(d.id, vs.value, most)
	vs.value_changed.connect(set_)
	as_.value_changed.connect(set_)
	v.text = "Voltage: %.1f V" % d.volts
	a.text = "Never more than: %d mA" % roundi(d.amps * 1000.0)


# ---- the oscilloscope

func _scopes() -> Array:
	return main.furniture.filter(func(f): return f is Oscilloscope)


## The oscilloscope this board would use: the one already on it, or the nearest whose leads reach.
func near_scope() -> Oscilloscope:
	var best: Oscilloscope
	for s: Oscilloscope in _scopes():
		if s.board == board:
			return s
		var far := s.global_position.distance_to(board.global_position)
		if not s.held and far < Oscilloscope.REACH and (best == null or far < best.global_position.distance_to(board.global_position)):
			best = s
	return best


func _show_scope() -> void:
	Ui.label(_inspect, "Oscilloscope", 18)
	var s := near_scope()
	if s == null:
		if _scopes().is_empty():
			Ui.wrapped(_inspect, Goods.about("scope"), 270)
			_offer({"scope": 1})
		else:
			Ui.wrapped(_inspect, "Its leads don't reach this board. Stand it on the bench next to it.", 270, 14, Ui.ACCENT)
		return
	var screen := ScopeScreen.new()
	screen.scope = s
	screen.custom_minimum_size = Vector2(450, 322)
	_inspect.add_child(screen)
	if s.board != board:
		return
	var grid := GridContainer.new()
	grid.columns = 4
	_inspect.add_child(grid)
	var values: Array[Label] = []
	for k in [["Time a square", s.step_time], ["Volts a square", s.step_volts]]:
		var step: Callable = k[1]
		Ui.label(grid, k[0], 14, Ui.DIM).custom_minimum_size.x = 150
		Ui.button(grid, "  -  ", func(): step.call(-1))
		var l := Ui.label(grid, "", 15)
		l.custom_minimum_size.x = 80
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		values.append(l)
		Ui.button(grid, "  +  ", func(): step.call(1))
	var row := HBoxContainer.new()
	_inspect.add_child(row)
	Ui.button(row, "Fit the signal", s.fit, "Looks at the signal and picks the time and volts for you")
	var hold := Ui.button(row, "", func(): s.set_hold(not s.hold), "A held picture can still be stretched with the time buttons")
	var edge := Ui.button(row, "", func():
		s.rising = not s.rising
		s.changed.emit(), "What the picture is lined up on, at the second line from the left")
	var wait := CheckButton.new()
	wait.text = "Only show a new picture when that happens"
	wait.focus_mode = FOCUS_NONE
	wait.toggled.connect(func(on):
		s.wait = on
		s.changed.emit())
	_inspect.add_child(wait)
	var said: Array[Label] = []
	for i in 2:
		var l := Ui.wrapped(_inspect, "", 450, 14, Oscilloscope.COLORS[i])
		said.append(l)
	var show := func() -> void:
		values[0].text = Oscilloscope.seconds(Oscilloscope.TIMES[s.time])
		values[1].text = "%s V" % String.num(Oscilloscope.VOLTS[s.volts], 1)
		hold.text = "Run on" if s.hold else "Hold"
		edge.text = "Starts where it goes up" if s.rising else "Starts where it goes down"
		wait.set_pressed_no_signal(s.wait)
	show.call()
	s.changed.connect(show)
	screen.tree_exited.connect(func(): s.changed.disconnect(show))
	_scope_said = said


## Takes one of these out of its drawer. False, and a word about it, when the drawer is empty.
func _from_drawer(k: String) -> bool:
	if not main.bank.has(k):
		main.toast("You have no %s left. Buy one at the Parts Bin, in a computer's Browser." % Parts.INFO[k].name)
		return false
	main.bank.take(k)
	return true


## Says which parts are missing, and puts them in the shop's basket on request.
func _offer(need: Dictionary) -> void:
	var cost := 0.0
	for k in need:
		cost += ceili(float(need[k]) / Goods.pack(k)) * Goods.price(k)
	Ui.wrapped(_inspect, "You still need %s." % Goods.list(need), 270, 14, Ui.ACCENT)
	Ui.button(_inspect, "Put in the shop's basket (%s)" % Bank.dollars(cost), func():
		main.bank.want(need)
		_need = {}
		_show_inspector()
		main.toast("In the basket. Order at the Parts Bin, in a computer's Browser."))


## A button that pushes a part for as long as the mouse holds it.
func _hold(parent: Node, text: String, id: int, axis: int) -> void:
	var b := Ui.button(parent, text, func(): pass)
	b.button_down.connect(func(): board.set_axis(id, axis, 1.0))
	b.button_up.connect(func(): board.set_axis(id, axis, 0.0))


func _joint(d: Dictionary) -> String:
	if pcb() and d.has("kind") and not d.has("ref"):
		return "It has come out." if d.loose else "Plugged in."
	if pcb() and not d.has("kind") and not d.soldered:
		return "It has come off." if d.loose else "It is held by a connector."
	if d.has("joints") and not d.loose and not d.soldered:
		return "%d of %d pins soldered." % [d.joints.size(), board.pins_of(d).size()]
	return "It has come loose." if d.loose else "Soldered." if d.soldered else "Not soldered."


func _clear_board() -> void:
	board.remember(board.to_save())
	board.pull_ribbons()
	for id in board.cables.keys():
		board.unplug(id)
	for d in board.parts:
		if not board.looks.get(d.id, {}).get("broken", false):
			UsedBox.put_back(main.bank, board, d)
	board.parts = []
	board.wires = []
	board.rebuild()
	_select(-1)


func _options(now: Dictionary, info: Dictionary, set_: Callable) -> void:
	if info.has("values"):
		var o := OptionButton.new()
		o.focus_mode = FOCUS_NONE
		for v in info.values:
			o.add_item(Parts.value_text(now.get("kind", kind), v))
			if is_equal_approx(v, now.value):
				o.select(o.item_count - 1)
		o.item_selected.connect(func(i): set_.call("value", info.values[i]))
		_inspect.add_child(o)
	if info.has("colors"):
		var row := HBoxContainer.new()
		_inspect.add_child(row)
		for c in info.colors:
			_swatch(row, Parts.LED_COLORS[c], c, func(): set_.call("color", c))


func _process(delta: float) -> void:
	if board == null:
		return
	if _stale:
		_count()
	if _air_at.is_finite():
		_blow(delta)
	if tool == "meter":
		_meter.text = "- - - -" if is_nan(board.meter) or _probes.size() < 2 else "%.3f V" % board.meter if absf(board.meter) < 10.0 else "%.2f V" % board.meter
	for i in _scope_said.size():
		var s := near_scope()
		var on := s != null and s.board == board and s.probes[i] != Oscilloscope.NO_HOLE
		_scope_said[i].visible = on
		if on:
			_scope_said[i].text = "%s: %s" % [_joined(s.probes[i]).get_slice(":", 0), s.words(i)]
	if _live and selected > 0:
		var l: Dictionary = board.looks.get(selected, {})
		var d := board.find(selected)
		if d.is_empty() or l.is_empty() and not (d.has("kind") and Parts.INFO[d.kind].has("contact")):
			return
		l.merge({"volts": 0.0, "amps": 0.0, "broken": false, "powered": false, "level": 0.0})
		var t := "%.2f V   %.1f mA" % [l.volts, l.amps * 1000.0]
		if l.broken:
			t = "Broken."
		elif DriveParts.words(board, d, l):
			t = DriveParts.words(board, d, l)
		elif d.kind in ["lipo", "batt9v"]:
			t = "%.2f V   %.0f mA   %d %% charged" % [l.volts, l.amps * 1000.0, roundi(l.level * 100)]
		elif d.kind == "psu":
			t = "Off" if not l.powered else "%.2f V   %.0f mA%s" % [l.volts, l.amps * 1000.0, "\nAt its current limit" if l.level > 0.5 else ""]
		elif d.kind == "usb":
			t = "No cable in it" if not l.powered else "%.2f V   %.0f mA%s" % [l.volts, l.amps * 1000.0, "\nMore than the port gives" if l.level > 0.5 else ""]
			t += _on_the_line(d, l)
		elif d.kind == "serial":
			t = ("No cable in it" if not l.powered else "%.0f mA" % (l.amps * 1000.0)) + _on_the_line(d, l)
		elif Parts.INFO[d.kind].has("contact"):
			t = "Something is plugged in." if pcb().in_use(d.id) else "Nothing is plugged in."
		elif d.kind == "servo":
			t = "%.0f degrees" % l.level
		elif d.kind == "buzzer":
			t = "%.0f Hz" % l.level if l.level > 0 else "silent"
		elif Parts.INFO[d.kind].get("chip", false):
			t = ("Running" if l.powered else "No power" if not l.get("trouble", "") in ["held", "loader", "half", "no_crystal", "crystal_load"] else "Not running") + "   %.2f V   %.0f mA" % [l.volts, l.amps * 1000.0]
			if not l.powered:
				t += _why_dark(d)
			elif l.get("ip", "") != "":
				var c: Dictionary = main.network.chips.get(d.id, {})
				t += "\nWi-Fi: %s %s" % [c.get("ssid", c.get("own", {}).get("ssid", "")), l.ip]
		elif d.kind == "motor":
			t = "%.0f turns a second   %.0f mA" % [absf(l.level), absf(l.amps) * 1000.0]
		elif d.kind in ["stepper", "nema17"]:
			t = "%.2f turns" % l.level
			var why := _why_idle(d, l)
			t = "No power" if d.kind == "stepper" and not l.powered else why if why else t
		elif d.kind in ["lm7805", "ld1117", "ap2112", "buck"]:
			t = "Nothing comes in" if not l.powered else "%.2f V out   %.0f mA\n%.0f °C" % [l.volts, l.amps * 1000.0, Game.air(board.global_position) + l.level]
		elif d.kind == "hc05" and l.powered:
			t = ["Off", "Waits for a connection", "Connected", "Takes commands"][clampi(roundi(l.level), 0, 3)]
			if board.net_at(board.pins_of(d).RXD).any(func(n): return n[0].kind in ["nano", "uno"]):
				t += "\nRXD gets 5 V and takes 3.3. Go through two resistors, as in Nano with Bluetooth."
		elif d.kind in ["nrf24", "lora"] and l.powered:
			t = "Heard nothing yet" if l.level > -1.0 else "Last heard at %d dBm" % roundi(l.level)
		elif d.kind == "switch":
			t = "C joined to 3" if d.get("input", 0.0) > 0.5 else "C joined to 1"
		elif not l.powered and Parts.INFO[d.kind].has("pins") and Parts.INFO[d.kind].pins.any(func(p): return p[0] == "VCC"):
			t = "No power"
		elif _why_idle(d, l):
			t = _why_idle(d, l)
		_live.text = t
