class_name SchematicView
extends Control
## A design as a schematic: every part as its symbol, and at every pin the name of what it is joined
## to. Pins with the same name are connected. Pointing at one shows where its connection goes.

signal picked(part: int)

const STUB := 22.0
const ROW := 19.0
const NAME := 74.0  ## room for a connection's name beside a pin
const TALL := 760.0  ## a column of symbols goes no lower
const LINE := Color(0.72, 0.78, 0.82)

var pcb: Pcb
var net := ""
var selected := -1
var zoom := 1.0
var centre := Vector2.ZERO

var _spots: Array = []  ## for each part {box, pins: {name: {at, side}}}
var _pans := false


func _init() -> void:
	clip_contents = true
	mouse_filter = MOUSE_FILTER_STOP
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	resized.connect(show_all)


func open(design: Pcb) -> void:
	pcb = design
	net = ""
	arrange()
	show_all()


func show_all() -> void:
	var r := _all()
	if r.size.x > 1.0 and size.x > 50.0:
		zoom = clampf(minf(size.x / (r.size.x + 40.0), size.y / (r.size.y + 40.0)), 0.3, 1.6)
		centre = r.get_center()
	queue_redraw()


func _all() -> Rect2:
	var r := Rect2()
	for s in _spots:
		var one: Rect2 = s.box.grow_individual(STUB + NAME, 24, STUB + NAME, 6)
		r = one if r.size == Vector2.ZERO else r.merge(one)
	return r


## Finds a place for every symbol: chips first, then the modules, then everything with two legs.
func arrange() -> void:
	_spots = []
	_spots.resize(pcb.parts.size())
	var kinds := [[], [], []]
	for i in pcb.parts.size():
		var info: Dictionary = Parts.INFO[pcb.parts[i].kind]
		kinds[0 if info.get("chip", false) else 2 if info.has("leads") else 1].append(i)
	var x := 0.0
	for list in kinds:
		var y := 0.0
		var wide := 0.0
		for i in list:
			var s := _symbol(pcb.parts[i])
			if y > 0.0 and y + s.box.size.y > TALL:
				x += wide + 2 * (STUB + NAME) + 14.0
				y = 0.0
				wide = 0.0
			_move(s, Vector2(x, y))
			_spots[i] = s
			y += s.box.size.y + 42.0
			wide = maxf(wide, s.box.size.x)
		if list:
			x += wide + 2 * (STUB + NAME) + 14.0


static func _move(s: Dictionary, by: Vector2) -> void:
	s.box.position += by
	for p in s.pins.values():
		p.at += by


## The box of a symbol and the ends of its pins, with the box's corner at zero.
static func _symbol(d: Dictionary) -> Dictionary:
	var info: Dictionary = Parts.INFO[d.kind]
	if info.has("leads"):
		return {"box": Rect2(0, 0, 60, 30), "pins": {info.leads[0]: {"at": Vector2(-STUB, 15), "side": -1}, info.leads[1]: {"at": Vector2(60 + STUB, 15), "side": 1}}}
	# As on the part itself: the two rows of pins of a chip board become the two sides.
	var far := 0
	for p in info.pins:
		far = maxi(far, p[2])
	var sides := [[], []]
	for p in info.pins:
		sides[1 if far >= 2 and p[2] * 2 > far else 0].append(p[0])
	var high := maxi(sides[0].size(), sides[1].size()) * ROW + 12.0
	var wide := 130.0 if sides[1] else 90.0
	var pins := {}
	for side in 2:
		for i in sides[side].size():
			pins[sides[side][i]] = {"at": Vector2(-STUB if side == 0 else wide + STUB, 6.0 + ROW * (i + 0.5)), "side": -1 if side == 0 else 1}
	return {"box": Rect2(0, 0, wide, high), "pins": pins}


func to_page(at: Vector2) -> Vector2:
	return (at - size / 2) / zoom + centre


func to_screen(page: Vector2) -> Vector2:
	return (page - centre) * zoom + size / 2


## The pin under a point of the page: [part, name], or nothing.
func pin_at(at: Vector2) -> Array:
	for i in _spots.size():
		for n in _spots[i].pins:
			var p: Dictionary = _spots[i].pins[n]
			var label := Rect2(p.at.x - (NAME if p.side < 0 else 0.0), p.at.y - ROW / 2, NAME, ROW).grow_individual(STUB if p.side > 0 else 0.0, 0, STUB if p.side < 0 else 0.0, 0)
			if label.has_point(at):
				return [i, n]
	return []


func part_at(at: Vector2) -> int:
	return _spots.find_custom(func(s): return s.box.has_point(at))


func _gui_input(e: InputEvent) -> void:
	if pcb == null:
		return
	if e is InputEventMouseMotion:
		if _pans or e.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			centre -= e.relative / zoom
			queue_redraw()
			return
		var pin := pin_at(to_page(e.position))
		var n: String = pcb.parts[pin[0]].nets.get(pin[1], "") if pin else ""
		if n != net:
			net = n
			queue_redraw()
	elif e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and e.pressed:
			var under := to_page(e.position)
			zoom = clampf(zoom * (1.15 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1 / 1.15), 0.2, 4.0)
			centre += under - to_page(e.position)
			queue_redraw()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			_pans = e.pressed
			if e.pressed:
				selected = part_at(to_page(e.position))
				picked.emit(selected)
				queue_redraw()


# ---- drawing

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.06, 0.07))
	if pcb == null:
		return
	var canvas := Transform2D(0.0, Vector2(zoom, zoom), 0.0, size / 2 - centre * zoom)
	set_meta("canvas", canvas)
	draw_set_transform_matrix(canvas)
	var lit := []
	for i in _spots.size():
		var d: Dictionary = pcb.parts[i]
		var s: Dictionary = _spots[i]
		_draw_part(d, s, i == selected)
		for n in s.pins:
			var on: String = d.nets.get(n, "")
			_draw_pin(s.pins[n], on, on != "" and on == net)
			if on != "" and on == net:
				lit.append(s.pins[n].at)
	for i in lit.size() - 1:
		draw_dashed_line(lit[i], lit[i + 1], Color(LayoutView.LIT, 0.55), 1.2, 6.0)
	draw_set_transform_matrix(Transform2D.IDENTITY)


## What a pin is joined to: ground and power have a sign of their own, the rest is written down.
func _draw_pin(p: Dictionary, on: String, lit: bool) -> void:
	var c := LayoutView.LIT if lit else LINE if on else Color(LINE, 0.35)
	var end: Vector2 = p.at
	draw_line(end - Vector2(p.side * STUB, 0), end, c, 1.4)
	if on == "":
		for s in [-1, 1]:
			draw_line(end + Vector2(-3, -3 * s), end + Vector2(3, 3 * s), c, 1.2)
	elif on == "GND":
		for i in 3:
			draw_line(end + Vector2(p.side * i * 4, -7 + i * 2.5), end + Vector2(p.side * i * 4, 7 - i * 2.5), c, 1.6)
	else:
		var strong := pcb.strong(on)
		var ink := LayoutView.LIT if lit else Ui.BAD.lightened(0.25) if strong else Color(0.55, 0.85, 0.95)
		if strong:
			draw_circle(end, 2.6, ink)
		_text(end + Vector2(p.side * 6, 4.5), on, 13, ink, p.side)


## Writes to the right of a point, or so that it ends there.
func _text(at: Vector2, text: String, high: int, color: Color, side := 1) -> void:
	var font := get_theme_default_font()
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, high).x
	draw_string(font, at - Vector2(wide if side < 0 else 0.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, high, color)


func _draw_part(d: Dictionary, s: Dictionary, chosen: bool) -> void:
	var ink := Color(1.0, 0.75, 0.3) if chosen else LINE
	var box: Rect2 = s.box
	_text(box.position + Vector2(0, -7), "%s  %s" % [d.ref, Pcb.what_is(d).trim_prefix("Resistor ").trim_prefix("Capacitor ")], 13, Ui.ACCENT if chosen else Ui.INK)
	var mid := box.get_center()
	match d.kind:
		"resistor":
			draw_rect(Rect2(mid - Vector2(20, 7), Vector2(40, 14)), ink, false, 1.6)
			for side in [-1, 1]:
				draw_line(mid + Vector2(side * 20, 0), mid + Vector2(side * 30, 0), ink, 1.4)
		"capacitor":
			for side in [-1, 1]:
				draw_line(mid + Vector2(side * 4, -12), mid + Vector2(side * 4, 12), ink, 2.2)
				draw_line(mid + Vector2(side * 4, 0), mid + Vector2(side * 30, 0), ink, 1.4)
		"led", "diode":
			# The first leg is A, where the current goes in.
			draw_polyline([mid + Vector2(-9, -10), mid + Vector2(9, 0), mid + Vector2(-9, 10), mid + Vector2(-9, -10)], ink, 1.6)
			draw_line(mid + Vector2(9, -10), mid + Vector2(9, 10), ink, 2.0)
			draw_line(mid - Vector2(30, 0), mid - Vector2(9, 0), ink, 1.4)
			draw_line(mid + Vector2(9, 0), mid + Vector2(30, 0), ink, 1.4)
			if d.kind == "led":
				for i in 2:
					var at := mid + Vector2(-1 + i * 8, -11)
					draw_line(at, at + Vector2(6, -7), ink, 1.2)
		"lipo", "batt9v", "psu":
			draw_line(mid + Vector2(-4, -13), mid + Vector2(-4, 13), ink, 1.8)
			draw_line(mid + Vector2(4, -7), mid + Vector2(4, 7), ink, 3.4)
			draw_line(mid - Vector2(30, 0), mid - Vector2(4, 0), ink, 1.4)
			draw_line(mid + Vector2(4, 0), mid + Vector2(30, 0), ink, 1.4)
			_text(mid + Vector2(-16, -5), "+", 13, ink)
		_:
			draw_rect(box, Color(0.11, 0.13, 0.15))
			draw_rect(box, ink, false, 1.6)
			for n in s.pins:
				var p: Dictionary = s.pins[n]
				_text(Vector2(box.position.x + 7 if p.side < 0 else box.end.x - 7, p.at.y + 4.5), Parts.pin_label(n), 12, Color(LINE, 0.85), -p.side)
