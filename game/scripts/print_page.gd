class_name PrintPage
extends HBoxContainer
## The last page of the Shapes program: how the design lies on the printer's bed, and what the printer is to do
## with it. What has nothing below it is red.

const GAP := 5.0  ## mm between two copies

var desk: Desk
var shape: Shape
var down := Vector3(0, 0, -1)
var infill := 0.15
var supports := false
var brim := 0.0
var copies := 1
var plan := {}

var _picture := TextureRect.new()
var _world := SubViewport.new()
var _cam: Camera3D
var _bed := Node3D.new()
var _things := Node3D.new()
var _turn := Vector2(-30, 32)
var _drag := Vector2.INF  ## where the mouse went down
var _moved := false
var _laid := PackedVector3Array()
var _size := Vector3.ZERO
var _low := Vector3.ZERO
var _most := 1
var _side := VBoxContainer.new()
var _facts: Label
var _state: Label
var _print: Button
var _copies: SpinBox
var _which: OptionButton
var _color := ""
var _kept := {}  ## the settings of every design that was here


func _ready() -> void:
	size_flags_vertical = SIZE_EXPAND_FILL
	_picture.size_flags_horizontal = SIZE_EXPAND_FILL
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_picture.mouse_filter = MOUSE_FILTER_STOP
	_picture.gui_input.connect(_input_on_picture)
	_picture.resized.connect(func(): _world.size = Vector2i(_picture.size).max(Vector2i(8, 8)))
	add_child(_picture)
	_picture.add_child(_world)
	_picture.texture = _world.get_texture()
	_cam = ShapeView.studio(_world)
	_cam.near = 1.0
	_cam.far = 4000.0
	_world.add_child(_bed)
	_world.add_child(_things)
	MeshKit.box(_bed, Vector3(220, 220, 1), MeshKit.mat(Color(0.2, 0.21, 0.23), 0.9), Vector3(0, 0, -0.55))
	var grid := MeshKit.mat(Color(0.3, 0.32, 0.35), 0.9)
	for i in range(-11, 12):
		MeshKit.box(_bed, Vector3(0.3, 220, 0.02), grid, Vector3(i * 10, 0, -0.03))
		MeshKit.box(_bed, Vector3(220, 0.3, 0.02), grid, Vector3(0, i * 10, -0.03))
	_side.custom_minimum_size.x = 330
	add_child(_side)
	visibility_changed.connect(func(): _world.render_target_update_mode = SubViewport.UPDATE_ALWAYS if is_visible_in_tree() else SubViewport.UPDATE_DISABLED)


func printing() -> Printing:
	return desk.main.addons.filter(func(a): return a is Printing)[0]


func printer() -> Printer3D:
	var all := printing().printers
	return all[clampi(_which.selected if _which else 0, 0, all.size() - 1)] if all else null


func open(s: Shape) -> void:
	shape = s
	var k: Dictionary = _kept.get(s.name, {})
	down = k.get("down", ShapeKit.lay(s.start, s.values) if s.start else Vector3(0, 0, -1))
	infill = k.get("infill", 0.15)
	supports = k.get("supports", ShapeKit.start(s.start).get("supports", false))
	brim = k.get("brim", 0.0)
	copies = k.get("copies", 1)
	_build_side()
	refresh()


func _build_side() -> void:
	for c in _side.get_children():
		_side.remove_child(c)
		c.queue_free()
	Ui.label(_side, "Print it", 20)
	Ui.wrapped(_side, "Click the side of it that should lie on the bed. Drag to look around.", 320, 13)
	_choice("Inside", [["Sparse, light: 15 %", 0.15], ["Half: 40 %", 0.4], ["Solid", 1.0]], infill, func(x): infill = x)
	_choice("Supports", [["None", false], ["Wherever something hangs", true]], supports, func(x): supports = x)
	_choice("Rim around its foot", [["None", 0.0], ["4 mm", 4.0], ["8 mm", 8.0]], brim, func(x): brim = x)
	var row := HBoxContainer.new()
	_side.add_child(row)
	Ui.label(row, "How many", 14).custom_minimum_size.x = 130
	_copies = SpinBox.new()
	_copies.min_value = 1
	_copies.max_value = 60
	_copies.value = copies
	_copies.value_changed.connect(func(x):
		copies = int(x)
		refresh())
	row.add_child(_copies)
	_facts = Ui.wrapped(_side, "", 320, 14, Ui.INK)
	_which = null
	if printing().printers.size() > 1:
		_which = OptionButton.new()
		_which.focus_mode = FOCUS_NONE
		for i in printing().printers.size():
			_which.add_item("Printer %d" % (i + 1))
		_side.add_child(_which)
	_print = Ui.button(_side, "Print", send)
	_print.add_theme_font_size_override("font_size", 18)
	_state = Ui.wrapped(_side, "", 320, 14, Ui.ACCENT)


func _choice(name_: String, from: Array, now: Variant, action: Callable) -> void:
	var row := HBoxContainer.new()
	row.name = name_.validate_node_name()
	_side.add_child(row)
	Ui.label(row, name_, 14).custom_minimum_size.x = 130
	var o := OptionButton.new()
	o.focus_mode = FOCUS_NONE
	o.clip_text = true
	o.fit_to_longest_item = false
	o.size_flags_horizontal = SIZE_EXPAND_FILL
	for f in from:
		o.add_item(f[0])
		if f[1] == now:
			o.select(o.item_count - 1)
	o.item_selected.connect(func(i):
		action.call(from[i][1])
		refresh())
	row.add_child(o)


## Where the copies stand: [x, y, 1 when it is turned a quarter], in mm from the middle of the bed.
func spots() -> Array:
	var need := Vector2(_size.x, _size.y) + Vector2.ONE * (GAP + brim * 2)
	var room := Vector2(Printer3D.ROOM.x, Printer3D.ROOM.y) + Vector2.ONE * GAP
	var many := Vector2i(maxi(int(room.x / need.x), 1), maxi(int(room.y / need.y), 1))
	_most = many.x * many.y
	var out := []
	if copies <= _most or _most > 8:  # in rows
		var n := mini(copies, _most)
		var cols := clampi(ceili(sqrt(n * need.y / need.x)), 1, many.x)
		while ceili(float(n) / cols) > many.y:
			cols += 1
		for i in n:
			out.append(Rect2(Vector2(i % cols, i / cols) * need, need))
	else:  # turn some of them, if that makes room
		out = _packed(need, room, copies)
	_most = maxi(_most, _packed(need, room, 12).size())
	var all := Rect2(out[0])
	for r in out:
		all = all.merge(r)
	return out.map(func(r):
		var at: Vector2 = r.get_center() - all.get_center()
		return [at.x, at.y, 0 if r.size.is_equal_approx(need) else 1])


## Puts so many of a size next to each other, each as near to the corner as it goes, turned or not.
static func _packed(need: Vector2, room: Vector2, n: int) -> Array:
	var out := []
	var corners := [Vector2.ZERO]
	for i in n:
		var best := Rect2()
		for c: Vector2 in corners:
			for size_: Vector2 in [need, Vector2(need.y, need.x)]:
				var r := Rect2(c, size_)
				if r.end.x <= room.x + 0.01 and r.end.y <= room.y + 0.01 and (best.size == Vector2.ZERO or maxf(r.end.x, r.end.y) < maxf(best.end.x, best.end.y) - 0.01) and not out.any(func(o): return o.grow(-0.01).intersects(r)):
					best = r
		if best.size == Vector2.ZERO:
			break
		out.append(best)
		corners.append_array([Vector2(best.end.x, best.position.y), Vector2(best.position.x, best.end.y), Vector2(best.end.x, 0), Vector2(0, best.end.y)])
	return out if out else [Rect2(Vector2.ZERO, need)]


func fits() -> bool:
	return _size.x + brim * 2 <= Printer3D.ROOM.x and _size.y + brim * 2 <= Printer3D.ROOM.y and _size.z <= Printer3D.ROOM.z


## Lays it out again and asks the slicer what becomes of it.
func refresh() -> void:
	_kept[shape.name] = {"down": down, "infill": infill, "supports": supports, "brim": brim, "copies": copies}
	var turn := Prints.lay(down)
	var faces := Transform3D(turn, Vector3.ZERO) * shape.faces()
	var m := Triangles.measure(faces)
	_size = m.high - m.low
	_low = Vector3((m.low.x + m.high.x) / 2, (m.low.y + m.high.y) / 2, m.low.z)
	_laid = Solid.moved(faces, -_low)
	plan = Slicer.plan(_laid, {"infill": infill, "supports": supports, "brim": brim})
	var at := spots()
	if copies > _most:
		copies = _most
	_copies.set_value_no_signal(copies)
	_copies.max_value = maxi(_most, 1)
	for c in _things.get_children():
		_things.remove_child(c)
		c.queue_free()
	var p := printer()
	_color = p.color() if p and p.spool else "ff8f33"
	var look := ShapeView.plastic(Color(_color))
	var mesh := Solid.mesh(_laid, Triangles.shade(_laid, 32.0))
	var props := Printer3D.support_mesh(plan, [[0.0, 0.0]], brim)
	var faint := ShapeView.plastic(Color(_color).darkened(0.35))
	var red := MeshKit.mat(Color(1.0, 0.1, 0.08), 0.6, 0.0, 1.0)
	var dot := BoxMesh.new()
	dot.size = Vector3(2.2, 2.2, 0.8)
	for s in at:
		var where := Printer3D.spot(s)
		MeshKit.add(_things, mesh, look).transform = where
		if props.get_surface_count():
			MeshKit.add(_things, props, faint).transform = where
		if plan.hanging:
			var many := MultiMesh.new()
			many.transform_format = MultiMesh.TRANSFORM_3D
			many.mesh = dot
			many.instance_count = plan.hanging.size()
			for i in plan.hanging.size():
				many.set_instance_transform(i, Transform3D(Basis(), plan.hanging[i] - Vector3(0, 0, 0.4)))
			var mm := MultiMeshInstance3D.new()
			mm.multimesh = many
			mm.material_override = red
			mm.transform = where
			_things.add_child(mm)
	_look()
	_show()


## The kind of plastic on the printer.
func stuff() -> String:
	var p := printer()
	return Prints.FILAMENT[p.spool.goods].stuff if p and p.spool else "pla"


func grams() -> float:
	return (plan.part + plan.extra) / 1000.0 * Prints.STUFF[stuff()].dense * copies


func _show() -> void:
	var secs := Printer3D.time_of(plan, copies)
	_facts.text = "%s g of plastic. Takes %s; a real printer needs %d h %02d min.\nIt stands %s mm high on %d mm² of the bed.%s" % [Ui.num(grams()), Printer3D.clock(maxf(secs / Printer3D.FASTER, 6.0)), int(secs) / 3600, int(secs) / 60 % 60, Ui.num(_size.z), plan.foot, "\nRed: there is nothing below it there." if plan.hanging and not supports else ""]
	for says in [RocketPrints.promise, FramePrints.promise]:
		_facts.text += says.call(shape, plan.part / 1000.0 * Prints.STUFF[stuff()].dense, stuff(), infill, down)


func _process(_delta: float) -> void:
	if not is_visible_in_tree() or shape == null:
		return
	var p := printer()
	var now := p.color() if p and p.spool else "ff8f33"
	if now != _color:
		refresh()
	var why := trouble()
	_print.disabled = why != ""
	_state.text = why
	_state.add_theme_color_override("font_color", Ui.DIM if p and p.job and not p.job.has("fail") else Ui.ACCENT)


## Why it can't be printed now, or "".
func trouble() -> String:
	var p := printer()
	if p == null:
		return "You have no 3D printer yet. The Parts Bin in the Browser sells one."
	if p.job and not p.job.has("fail") and not p.job.paused:
		return "The printer is at work: %s, %d %% done." % [p.job.name, p.job.done * 100]
	if p.busy():
		return p.busy()
	if shape.faces().is_empty() or plan.tops.is_empty():
		return "There is nothing to print."
	if not fits():
		return "Too big for the printer. It has room for 220 x 220 mm, and 250 mm in height."
	return ""


func send() -> void:
	if trouble():
		return
	var holes := shape.holes().map(func(h): return [h.at.x, h.at.y, h.at.z, h.out.x, h.out.y, h.out.z, h.wide])
	printer().send({"name": shape.name, "mesh": Prints.keep(shape.faces()), "role": shape.role, "start": shape.start, "values": shape.values.duplicate(true), "holes": holes,
		"down": [down.x, down.y, down.z], "spots": spots(), "size": [_size.x, _size.y], "infill": infill, "supports": supports, "brim": brim})
	var short: float = grams() - printer().spool.grams
	desk.main.toast("The printer has started on it." + (" There is less filament on it than this needs: it will stop and wait for more." if short > 0.0 and not desk.main.bank.free_parts else ""), 7.0)


# ---- the picture

func _look() -> void:
	var back := ShapeView._back("3d", _turn)
	_cam.transform = ShapeView._look(back, Vector3(0, 0, minf(_size.z, 250.0) * 0.4), 540.0 + _size.z * 0.6)


func _input_on_picture(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_drag = e.position
			_moved = false
		elif _drag != Vector2.INF:
			if not _moved:
				lay_side(e.position)
			_drag = Vector2.INF
	elif e is InputEventMouseMotion and _drag != Vector2.INF:
		if _moved or e.position.distance_to(_drag) > 5.0:
			_moved = true
			_turn.x -= (e.position.x - _drag.x) * 0.4
			_turn.y = clampf(_turn.y + (e.position.y - _drag.y) * 0.4, -30.0, 89.0)
			_drag = e.position
			_look()


## Turns the side that was clicked onto the bed.
func lay_side(at: Vector2) -> void:
	var from := _cam.project_ray_origin(at)
	var way := _cam.project_ray_normal(at)
	var best := {}
	for s in spots():
		var here := Printer3D.spot(s).affine_inverse()
		var hit := Triangles.hit(_laid, here * from, here.basis * way)
		if hit and (best.is_empty() or hit.at.distance_to(here * from) < best.far):
			best = {"far": hit.at.distance_to(here * from), "normal": hit.normal}
	if best:
		down = (Prints.lay(down).inverse() * best.normal).normalized()
		for i in 3:  # so that straight things lie straight
			if absf(down[i]) > 0.9999:
				down = Vector3.ZERO
				down[i] = signf((Prints.lay(_kept[shape.name].down).inverse() * best.normal)[i])
				break
		refresh()
