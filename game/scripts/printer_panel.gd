class_name PrinterPanel
extends Control
## The printer's settings, for the player who stands at it: how the print is doing, the filament, the four
## knobs under the bed, and what has been printed so far.

const WIDE := 400.0
const NAMES := ["Front left", "Front right", "Back left", "Back right"]

var printing: Printing
var printer: Printer3D

var _all: VBoxContainer
var _bar: ProgressBar
var _now: Label
var _spool: Label
var _papers := []
var _key := ""


func _ready() -> void:
	theme = Ui.theme()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	visible = false
	_all = Ui.panel(self, PRESET_CENTER_RIGHT, 60)
	_all.custom_minimum_size.x = WIDE


func open(p: Printer3D) -> void:
	printer = p
	visible = true
	_key = ""
	_refresh()


func close() -> void:
	if printer:
		printer.corner = -1
	printer = null
	visible = false


func _process(_delta: float) -> void:
	if printer:
		_refresh()


## Rebuilds the panel when something else is to be seen, and keeps the numbers current.
func _refresh() -> void:
	var bank: Bank = printing.main.bank
	var p := printer
	var key := str([p.job.get("name"), p.job.get("fail"), p.job.get("paused"), p.job.get("done", 0.0) >= 1.0, p.spool.get("goods"), p.on_bed().size(), bank.stock, bank.free_parts])
	if key != _key:
		_key = key
		_build()
	if p.job:
		_bar.value = p.job.done
		_now.text = "%s left, %s mm high, %s g used so far" % [Printer3D.clock(p.seconds() * (1.0 - p.job.done)), Ui.num(p.height()), Ui.num(p.job.used)]
		_now.visible = p.job.done < 1.0
	if _spool:
		_spool.text = "%s: %d g left" % [Goods.title(p.spool.goods), p.spool.grams] if p.spool else "None on it."
	for i in _papers.size():
		_papers[i].text = Printer3D.paper(p.knobs[i])
		_papers[i].add_theme_color_override("font_color", Color(0.45, 0.85, 0.45) if absf(p.knobs[i]) < 0.03 else Ui.INK)


func _build() -> void:
	for c in _all.get_children():
		_all.remove_child(c)
		c.queue_free()
	_papers.clear()
	_spool = null
	var p := printer
	Ui.label(_all, "3D printer", 22)
	if p.job:
		_build_job()
	else:
		Ui.wrapped(_all, p.busy() if p.busy() else "Ready. Open Shapes on a computer, pick a design and press Print.", WIDE, 14, Ui.INK)
	_all.add_child(HSeparator.new())
	Ui.label(_all, "Filament", 17)
	_spool = Ui.label(_all, "", 14)
	var row := HFlowContainer.new()
	_all.add_child(row)
	var bank: Bank = printing.main.bank
	for g in Prints.FILAMENT:
		if (bank.free_parts or bank.count(g) > 0) and g != p.spool.get("goods") and (p.job.is_empty() or Prints.FILAMENT[g].stuff == p.job.stuff):
			var b := Ui.button(row, Prints.FILAMENT[g].name.replace(" filament", "") + ("" if bank.free_parts else ", %d g" % bank.count(g)), p.load_spool.bind(g), "Put it on the printer")
			b.add_theme_font_size_override("font_size", 13)
	if row.get_child_count() == 0:
		Ui.wrapped(_all, "No other%s in your drawers. The Parts Bin sells it." % (" " + Prints.STUFF[p.job.stuff].name if p.job else " filament"), WIDE, 13)
	if p.job.is_empty():
		_all.add_child(HSeparator.new())
		_build_level()
	_build_parts()
	Ui.button(_all, "Esc  Done", printing.close_panel)


func _build_job() -> void:
	var p := printer
	var n: int = p.job.spots.size()
	Ui.label(_all, p.job.name + (" x %d" % n if n > 1 else ""), 16)
	_bar = ProgressBar.new()
	_bar.max_value = 1.0
	_bar.step = 0.001
	_bar.custom_minimum_size.y = 20
	_all.add_child(_bar)
	_now = Ui.label(_all, "", 13, Ui.DIM)
	if p.job.has("fail"):
		var why: Array = Printer3D.WHY[p.job.fail.why]
		Ui.label(_all, why[0], 17, Ui.ACCENT)
		Ui.wrapped(_all, why[1], WIDE, 14, Ui.INK)
		Ui.button(_all, "Clear the bed", p.clear_bed, "Throws away what is there")
		return
	if p.spool.is_empty():
		Ui.wrapped(_all, "It has run out of filament and waits. Put some more on it, and it goes on where it stopped.", WIDE, 14, Ui.ACCENT)
	Ui.button(_all, "Stop and throw it away", p.clear_bed)


## Corners as one sees them from the front.
func _build_level() -> void:
	Ui.label(_all, "Level the bed", 17)
	Ui.wrapped(_all, "Slide a sheet of paper under the nozzle in each corner, and turn the knob below until the paper is just gripped.", WIDE, 13)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 16)
	_all.add_child(g)
	_papers.resize(4)
	for i in [2, 3, 0, 1]:
		var v := VBoxContainer.new()
		v.name = NAMES[i].validate_node_name()
		v.size_flags_horizontal = SIZE_EXPAND_FILL
		g.add_child(v)
		Ui.label(v, NAMES[i], 13, Ui.DIM)
		_papers[i] = Ui.label(v, "", 14)
		var row := HBoxContainer.new()
		v.add_child(row)
		Ui.button(row, "Bed up", _turn.bind(i, -1), "One click of the knob: 0.05 mm")
		Ui.button(row, "Bed down", _turn.bind(i, 1), "One click of the knob: 0.05 mm")


func _turn(corner: int, clicks: int) -> void:
	printer.turn_knob(corner, clicks)
	printer.corner = corner


func _build_parts() -> void:
	var have := printing.in_drawers()
	if have.is_empty():
		return
	_all.add_child(HSeparator.new())
	Ui.label(_all, "Printed parts in your drawers", 17)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = minf(have.size() * 36.0, 150.0)
	_all.add_child(scroll)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(v)
	for g in have:
		var row := HBoxContainer.new()
		v.add_child(row)
		var l := Ui.label(row, "%d x %s, %s g" % [printing.main.bank.count(g), Goods.title(g), Ui.num(Prints.made[g].grams)], 14)
		l.size_flags_horizontal = SIZE_EXPAND_FILL
		l.clip_text = true
		Ui.button(row, "Take out", _take_out.bind(g), "Into your hands")


func _take_out(goods: String) -> void:
	var p := printing
	p.close_panel()
	p.take_out(goods)
