class_name ArenaPanel
extends Control
## The robot club's board: the classes, who is here, and what beating them pays.

const WIDE := 1180.0
const COLUMN := 575.0

var arena: Arena

var _mine: Label
var _rows := {}  ## by name: [the button, how often you have won and lost]


func _ready() -> void:
	arena.main.ready.connect(func(): arena.tournament.changed.connect(func(): if visible: open.call_deferred()))
	theme = Ui.theme()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	visible = false


func open() -> void:
	visible = true
	for c in get_children():
		c.queue_free()
	_rows.clear()
	var middle := CenterContainer.new()
	add_child(middle)
	middle.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var p := PanelContainer.new()
	middle.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.custom_minimum_size.x = WIDE
	p.add_child(v)
	Ui.label(v, "The Bent Axle, robot fight club", 22)
	Ui.wrapped(v, "You lose when your robot can't move for ten seconds, or leaves the floor of the ring. After two minutes points decide: 3 for each piece you knock off, 3 for turning the other one over, and 1 for every two seconds you push it. Nobody may hold the other one still for long: the referee parts you.", WIDE)
	v.add_child(TournamentBox.new(arena.tournament))
	_mine = Ui.label(v, "", 16)
	_mine.visible = arena.tournament.phase != "on"
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", roundi(WIDE - COLUMN * 2))
	columns.visible = _mine.visible
	v.add_child(columns)
	for side in 2:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 6)
		column.custom_minimum_size.x = COLUMN
		columns.add_child(column)
	for i in BotPlans.CLASSES.size():
		var c: Dictionary = BotPlans.CLASSES[i]
		_class(columns.get_child(0 if i < 2 else 1), "%s, up to %d g" % [c.name, roundi(c.most * 1000)], Rivals.in_class(i))
	_class(columns.get_child(1), "Sketches only, up to %d g and without a receiver" % roundi(Arena.ALONE * 1000), Rivals.alone())
	var end := HBoxContainer.new()
	end.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(end)
	Ui.button(end, "Close", arena.close_panel)
	_refresh()


func _class(v: VBoxContainer, title: String, them: Array) -> void:
	Ui.label(v, title, 17, Color(1.0, 0.72, 0.3))
	for n in them:
		_row(v, n)


func _row(v: VBoxContainer, n: String) -> void:
	var r: Dictionary = Rivals.LIST[n]
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	var text := VBoxContainer.new()
	text.add_theme_constant_override("separation", 0)
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(text)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	text.add_child(top)
	Ui.label(top, "%s, %d g.  %s." % [n, roundi(Rivals.weight(n) * 1000), r.who[0].to_upper() + r.who.substr(1)], 15)
	var so_far := Ui.label(top, "", 13, Color(0.55, 0.85, 0.6))
	Ui.wrapped(text, r.about, COLUMN - 145, 13)
	var b := Ui.button(row, "", func():
		arena.close_panel()
		arena.begin(n))
	b.custom_minimum_size.x = 130
	b.size_flags_vertical = SIZE_SHRINK_CENTER
	_rows[n] = [b, so_far]


func _process(_delta: float) -> void:
	if visible:
		_refresh()


func _refresh() -> void:
	var f := arena.entered()
	if f:
		var c := BotPlans.class_of(f.all_mass())
		_mine.text = "In the ring: your %s, %d g, %s." % [f.title, roundi(f.all_mass() * 1000), "class " + c.name if c else "too heavy for every class"]
	else:
		_mine.text = "Your robot isn't in the ring yet. Put it there with E, then come back."
	if f and Arena.alone(f):
		for n in Rivals.alone().filter(func(k): return Rivals.LIST[k].has("sketch")):
			arena.club.prepare(Rivals.LIST[n].sketch)
	for n in _rows:
		var no := arena.why_not(f, n)
		_rows[n][0].disabled = no != ""
		_rows[n][0].tooltip_text = no
		var rest: float = arena.rests.get(n, 0.0)
		_rows[n][0].text = "Ready in %d:%02d" % [int(rest) / 60, int(rest) % 60] if rest > 0.0 else "Compiling, %d s" % arena.club.seconds() if arena.club.making(Rivals.LIST[n].get("sketch", "-")) else "Fight for $%d" % roundi(arena.prize(n))
		var w: int = arena.won.get(n, 0)
		var l: int = arena.lost.get(n, 0)
		_rows[n][1].text = "" if w + l == 0 else "%d won, %d lost" % [w, l]
