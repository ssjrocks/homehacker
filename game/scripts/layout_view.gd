class_name LayoutView
extends Control
## The board of a design from above: parts are moved and turned here, and tracks drawn. Copper on the
## front is red and on the back blue. Thin lines are connections that have no track yet.

signal changed  ## the design is different now
signal picked  ## another part or net
signal said(text: String)

const FRONT := Color(0.82, 0.24, 0.20)
const BACK := Color(0.25, 0.45, 0.95)
const PAD := Color(0.86, 0.72, 0.34)
const LIT := Color(1.0, 0.95, 0.55)
const OPEN := Color(0.95, 0.95, 0.55, 0.75)
const UNDO := 80

var pcb: Pcb
var tool := "move"  ## or "track"
var layer := 0  ## that new tracks go on
var wide := 0.0  ## of new tracks; 0 goes by what the net carries
var selected := -1  ## part
var net := ""  ## the one that is lit
var past: Array = []
var future: Array = []
var zoom := 10.0  ## pixels per millimetre
var centre := Vector2.ZERO

var _mouse := Vector2.ZERO  ## in millimetres
var _drag := {}
var _pans := false
var _from := Vector2.INF  ## where the track being drawn goes on
var _net := ""  ## and its net
var _shown_name := ""


func _init() -> void:
	clip_contents = true
	focus_mode = FOCUS_ALL
	mouse_filter = MOUSE_FILTER_STOP
	size_flags_horizontal = SIZE_EXPAND_FILL
	size_flags_vertical = SIZE_EXPAND_FILL
	resized.connect(show_all)


func open(design: Pcb) -> void:
	pcb = design
	past = []
	future = []
	selected = -1
	net = ""
	stop()
	show_all()


## Zooms so that the whole board is in view.
func show_all() -> void:
	if pcb and size.x > 50.0:
		zoom = clampf(minf(size.x / (pcb.w + 8.0), size.y / (pcb.h + 8.0)), 3.0, 40.0)
		centre = Vector2(pcb.w, pcb.h) / 2
	queue_redraw()


func to_mm(at: Vector2) -> Vector2:
	return (at - size / 2) / zoom + centre


func to_screen(mm: Vector2) -> Vector2:
	return (mm - centre) * zoom + size / 2


# ---- changes

## Keeps the design as it is now, to go back to.
func remember() -> void:
	past.append(pcb.to_save())
	if past.size() > UNDO:
		past.pop_front()
	future = []


func undo(back := true) -> void:
	var from := past if back else future
	if from.is_empty():
		return
	(future if back else past).append(pcb.to_save())
	var was := Pcb.from_save(from.pop_back())
	for k in ["name", "w", "h", "color", "thick", "fill", "parts", "tracks", "vias"]:
		pcb.set(k, was.get(k))
	stop()
	selected = -1
	_done()


func _done() -> void:
	pcb.touch()
	queue_redraw()
	changed.emit()


func pick(part: int) -> void:
	selected = part
	queue_redraw()
	picked.emit()


func light(net_: String) -> void:
	if net != net_:
		net = net_
		queue_redraw()


func turn() -> void:
	if selected < 0:
		return
	remember()
	pcb.loosen(selected)
	var d: Dictionary = pcb.parts[selected]
	# About its middle, so that it stays where it is.
	var was := pcb.area_of(selected).get_center()
	d.rot = (d.rot + 1) % 4
	var off := ((was - pcb.area_of(selected).get_center()) / Pcb.STEP).round() * Pcb.STEP
	d.x += off.x
	d.y += off.y
	_done()


func route() -> void:
	remember()
	stop()
	var left := pcb.route()
	said.emit("Every connection has its track." if left == 0 else "%s found no way through. Move the parts apart, or give it a larger board." % Ui.count(left, "connection"))
	_done()


## Takes off every track, or only those of one net.
func strip(only := "") -> void:
	remember()
	stop()
	pcb.tracks = pcb.tracks.filter(func(t): return only != "" and t.net != only)
	pcb.vias = pcb.vias.filter(func(v): return only != "" and v.net != only)
	_done()


## Takes one track off, and vias that nothing leads to any more.
func erase(t: Dictionary) -> void:
	remember()
	pcb.tracks.erase(t)
	pcb.vias = pcb.vias.filter(func(v): return pcb.tracks.any(func(o): return o.net == v.net and _on_track(o, Vector2(v.x, v.y)) < 0.05))
	_done()


# ---- drawing tracks

## Ends the track that is being drawn.
func stop() -> void:
	_from = Vector2.INF
	_net = ""
	queue_redraw()


func set_layer(l: int) -> void:
	layer = l
	queue_redraw()
	picked.emit()


func width_for(net_: String) -> float:
	return wide if wide > 0.0 else Pcb.WIDE if pcb.strong(net_) else Pcb.THIN


static func _on_track(t: Dictionary, at: Vector2) -> float:
	return Geometry2D.get_closest_point_to_segment(at, Vector2(t.x1, t.y1), Vector2(t.x2, t.y2)).distance_to(at)


## The pad under a point, or nothing.
func pad_at(at: Vector2) -> Dictionary:
	for p in pcb.pads():
		var off := (Vector2(p.x, p.y) - at).abs() - Vector2(p.w, p.h) / 2
		if maxf(off.x, off.y) < 0.1:
			return p
	return {}


## The track under a point: one on the chosen side first.
func track_at(at: Vector2) -> Dictionary:
	for side in [layer, 1 - layer]:
		for t in pcb.tracks:
			if t.layer == side and _on_track(t, at) < maxf(t.w / 2, 3.0 / zoom):
				return t
	return {}


func via_at(at: Vector2) -> Dictionary:
	for v in pcb.vias:
		if Vector2(v.x, v.y).distance_to(at) < 0.5:
			return v
	return {}


## Copper that a track can begin or end on: {net, at, layer (-1 for both)}, or nothing.
func _copper_at(at: Vector2) -> Dictionary:
	var p := pad_at(at)
	if p:
		return {"net": p.net, "at": Vector2(p.x, p.y), "layer": -1 if p.hole > 0.0 else 0}
	var v := via_at(at)
	if v:
		return {"net": v.net, "at": Vector2(v.x, v.y), "layer": -1}
	var t := track_at(at)
	if t:
		return {"net": t.net, "at": Geometry2D.get_closest_point_to_segment(at, Vector2(t.x1, t.y1), Vector2(t.x2, t.y2)), "layer": t.layer}
	return {}


static func snap(at: Vector2) -> Vector2:
	return (at / Pcb.FINE).round() * Pcb.FINE


## The way from one point to another with one bend: straight first, then at 45 degrees.
static func bend(a: Vector2, b: Vector2) -> Array:
	var by := b - a
	var slant := minf(absf(by.x), absf(by.y))
	var corner := b - Vector2(signf(by.x), signf(by.y)) * slant
	if corner.distance_to(a) < 0.01 or corner.distance_to(b) < 0.01:
		return [a, b]
	return [a, corner, b]


## Where the track would go next: the copper of its own net, if the mouse is on it.
func _next() -> Array:
	var c := _copper_at(_mouse)
	if c and c.net == _net and c.layer in [-1, layer]:
		return [c.at, true]
	return [snap(_mouse), false]


func _lay_to(at: Vector2) -> void:
	var way := bend(_from, at)
	for i in way.size() - 1:
		if way[i].distance_to(way[i + 1]) > 0.01:
			pcb.tracks.append({"net": _net, "layer": layer, "x1": way[i].x, "y1": way[i].y, "x2": way[i + 1].x, "y2": way[i + 1].y, "w": width_for(_net)})
	_from = at


func _click_track() -> void:
	if not _from.is_finite():
		var c := _copper_at(_mouse)
		if c.is_empty():
			said.emit("Start at a pad, or on a track that is there already.")
		elif c.net == "":
			said.emit("Nothing is connected to this pin, so it needs no track.")
		else:
			if c.layer >= 0 and c.layer != layer:
				set_layer(c.layer)
			_from = c.at
			_net = c.net
			light(_net)
		queue_redraw()
		return
	var to := _next()
	remember()
	_lay_to(to[0])
	if to[1]:
		stop()
	_done()


## Changes sides: with a via, while a track is being drawn.
func drop_via() -> void:
	if not _from.is_finite():
		set_layer(1 - layer)
		return
	var to := _next()
	remember()
	_lay_to(to[0])
	var on := pad_at(to[0])
	if (on.is_empty() or on.hole <= 0.0) and via_at(to[0]).is_empty():
		pcb.vias.append({"net": _net, "x": to[0].x, "y": to[0].y})
	set_layer(1 - layer)
	_done()


# ---- input

func _gui_input(e: InputEvent) -> void:
	if pcb == null:
		return
	if e is InputEventMouseMotion:
		if _pans or e.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			centre -= e.relative / zoom
			queue_redraw()
		_mouse = to_mm(e.position)
		_moved()
	elif e is InputEventMouseButton:
		_mouse = to_mm(e.position)
		if e.pressed:
			grab_focus()
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and e.pressed:
			zoom = clampf(zoom * (1.15 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1 / 1.15), 3.0, 60.0)
			centre += _mouse - to_mm(e.position)  # what is under the mouse stays there
			queue_redraw()
		elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
			stop()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if not e.pressed:
				_pans = false
				_drag = {}
			elif tool == "track":
				_click_track()
			else:
				_click_move()
	elif e is InputEventKey and e.pressed and not e.echo:
		if key(e):
			accept_event()


func key(e: InputEventKey) -> bool:
	if e.ctrl_pressed:
		if e.keycode in [KEY_Z, KEY_Y]:
			undo(e.keycode == KEY_Z and not e.shift_pressed)
			return true
		return false
	match e.physical_keycode:
		KEY_R: turn()
		KEY_V: drop_via()
		KEY_DELETE, KEY_X:
			var t := track_at(_mouse)
			if t and pad_at(_mouse).is_empty():
				erase(t)
		_: return false
	return true


## The part under a point: the smallest, as some lie under others.
func part_at(at: Vector2) -> int:
	var p := pad_at(at)
	if p:
		return p.part
	var best := -1
	for i in pcb.parts.size():
		if pcb.area_of(i).has_point(at) and (best < 0 or pcb.area_of(i).get_area() < pcb.area_of(best).get_area()):
			best = i
	return best


func _click_move() -> void:
	var i := part_at(_mouse)
	pick(i)
	var d: Dictionary = pcb.parts[i] if i >= 0 else {}
	if d:
		_drag = {"part": i, "off": Vector2(d.x, d.y) - _mouse, "fresh": true}
	else:
		_pans = true


func _moved() -> void:
	if _drag:
		var d: Dictionary = pcb.parts[_drag.part]
		var to: Vector2 = ((_mouse + _drag.off) / Pcb.STEP).round() * Pcb.STEP
		if to != Vector2(d.x, d.y):
			if _drag.fresh:
				remember()
				pcb.loosen(_drag.part)
				_drag.fresh = false
			d.x = to.x
			d.y = to.y
			_done()
	elif _from.is_finite():
		queue_redraw()
	else:
		light(_copper_at(_mouse).get("net", ""))
	var p := pad_at(_mouse)
	var name_ := "%s %s%s" % [pcb.parts[p.part].ref, Parts.pin_label(p.pin), ": " + p.net if p.net else ": not connected"] if p else net
	if name_ != _shown_name:
		_shown_name = name_
		queue_redraw()


# ---- drawing

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.06, 0.07))
	if pcb == null:
		return
	var canvas := Transform2D(0.0, Vector2(zoom, zoom), 0.0, size / 2 - centre * zoom)
	set_meta("canvas", canvas)
	draw_set_transform_matrix(canvas)
	var hair := 1.5 / zoom
	var board := Rect2(0, 0, pcb.w, pcb.h)
	var ground := Color(0.10, 0.12, 0.13)
	draw_rect(board, ground)
	for side in [1 - layer, layer]:
		var c := BACK if side == 1 else FRONT
		var dim := 0.95 if side == layer else 0.55
		PcbFace.copper_of(self, pcb, side, func(n: String) -> Color:
			var shade := c.lightened(0.45) if n == net and n != "" else c
			return ground.lerp(shade, dim * (0.42 if side == 1 and n == pcb.ground() and shade == c else 1.0)), ground)
	if pcb.fill and pcb.ground() != "":  # its tracks can't be told from the fill otherwise
		for t in pcb.tracks:
			if t.layer == 1 and t.net == pcb.ground():
				PcbFace.track(self, t, BACK.lightened(0.45) if net == t.net else BACK.darkened(0.25), 0.0)
	for v in pcb.vias:
		draw_circle(Vector2(v.x, v.y), Copper.VIA_UM / 2000.0, LIT if v.net == net else Color(0.75, 0.75, 0.75))
		draw_circle(Vector2(v.x, v.y), 0.2, ground)
	for i in pcb.parts.size():
		draw_rect(pcb.area_of(i), Color(1.0, 0.75, 0.3) if i == selected else Color(0.75, 0.78, 0.8, 0.55), false, hair * (1.6 if i == selected else 1.0))
	for p in pcb.pads():
		PcbFace.pad(self, p, LIT if p.net == net and net != "" else PAD if p.net != "" else Color(0.5, 0.47, 0.4))
		if p.hole > 0.0:
			draw_circle(Vector2(p.x, p.y), p.hole / 2, ground)
	draw_rect(board, Color(0.9, 0.85, 0.3), false, hair * 1.4)
	for o in pcb.state().open:
		draw_line(o[0], o[1], LIT if o[2] == net else OPEN, hair)
	for f in pcb.state().faults:
		draw_arc(f.at, 1.3, 0.0, TAU, 24, Ui.BAD, hair * 1.8)
	if zoom > 7.0:
		for i in pcb.parts.size():
			var r := pcb.area_of(i)
			var low := r.size.y < 5.0
			PcbFace.words(self, Vector2(r.get_center().x, r.position.y - 0.9) if low else r.get_center(), pcb.parts[i].ref, 1.2 if low else 1.8, Color(0.95, 0.96, 0.97, 0.85))
	if zoom > 11.0:
		for p in pcb.pads():
			var label := Parts.pin_label(p.pin)
			var high := minf(0.62, p.w * 1.5 / label.length())  # so that names on narrow pads don't run together
			if high * zoom > 6.0:
				PcbFace.words(self, Vector2(p.x, p.y), label, high, Color.WHITE)
	if _from.is_finite():
		var way := bend(_from, _next()[0])
		for i in way.size() - 1:
			PcbFace.track(self, {"x1": way[i].x, "y1": way[i].y, "x2": way[i + 1].x, "y2": way[i + 1].y, "w": width_for(_net)}, (BACK if layer == 1 else FRONT).lightened(0.3), 0.0)
	draw_set_transform_matrix(Transform2D.IDENTITY)
	if _shown_name:
		draw_string(get_theme_default_font(), Vector2(14, size.y - 14), _shown_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, LIT)
