class_name ShapeView
extends Control
## The picture of a design in the Shapes program: from above, from the front, from the right, or from any
## side in 3D. New steps are drawn into the flat views; in all of them a click picks one that is there.

signal changed  ## something was drawn, moved or stretched
signal picked  ## another step, or none
signal said(text: String)

const VIEWS := {"3d": "3D", "top": "Top", "front": "Front", "side": "Side"}
const PLASTIC := Color(1.0, 0.56, 0.2)
const BED := 220.0  ## the printer's, in millimetres
const FOV := 32.0
const GRAB := 9.0  ## how near the mouse has to be to a handle, in pixels
const EDGES := "shader_type spatial; render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec4 ink : source_color; uniform float nearer = 0.2;
void vertex() { POSITION = PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0) + vec4(0.0, 0.0, nearer, 0.0)); }
void fragment() { ALBEDO = ink.rgb; }"

var shape: Shape
var view := "3d"
var tool := ""  ## "box", "round", "outline", "hole", or nothing to pick and move
var cut := false  ## whether the next step cuts
var fits := "m3"  ## what the next hole is for
var turned := false
var selected := -1

var _world := SubViewport.new()
var _cam: Camera3D
var _body := MeshInstance3D.new()
var _lines := MeshInstance3D.new()
var _picture := TextureRect.new()
var _over := Control.new()  ## what is drawn on top of the picture
var _middle := Vector3.ZERO  ## the point in the middle of the picture
var _tall := 200.0  ## millimetres from its lower edge to its upper one
var _turn := Vector2(-35, 28)  ## in 3D: round and up, in degrees
var _mouse := Vector2.ZERO  ## in pixels
var _draft := []  ## corners of what is being drawn
var _drag := {}
var _undo: Array[String] = []
var _redo: Array[String] = []


## Light, a camera and nothing else, for pictures of solid shapes.
static func studio(v: SubViewport) -> Camera3D:
	v.own_world_3d = true
	v.transparent_bg = true
	v.msaa_3d = Viewport.MSAA_4X
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.TRANSPARENT
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.8, 0.86, 1.0)
	env.ambient_light_energy = 0.45
	var we := WorldEnvironment.new()
	we.environment = env
	v.add_child(we)
	var cam := Camera3D.new()
	cam.fov = FOV
	v.add_child(cam)
	for l in [[Vector3(-38, 28, 0), 1.0], [Vector3(20, -60, 0), 0.35]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = l[0]
		sun.light_energy = l[1]
		cam.add_child(sun)
	return cam


## A small picture of a shape, taken once.
static func picture(parent: Node, faces: PackedVector3Array, size_: Vector2i, color := PLASTIC) -> TextureRect:
	var v := SubViewport.new()
	v.size = size_ * 2
	var cam := studio(v)
	var m := MeshInstance3D.new()
	m.mesh = Solid.mesh(faces, Triangles.shade(faces, 32.0))
	m.material_override = plastic(color)
	v.add_child(m)
	var box := m.mesh.get_aabb()
	var back := _back("3d", Vector2(-35, 28))
	cam.transform = _look(back, box.get_center(), maxf(box.size.length(), 1.0) * 0.5 / tan(deg_to_rad(FOV / 2)) * 1.02)
	cam.near = 1.0
	v.render_target_update_mode = SubViewport.UPDATE_ONCE
	var t := TextureRect.new()
	t.add_child(v)
	t.texture = v.get_texture()
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.custom_minimum_size = size_
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t


static func plastic(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.6
	return m


func _ready() -> void:
	clip_contents = true
	focus_mode = FOCUS_CLICK
	custom_minimum_size = Vector2(300, 200)
	_cam = studio(_world)
	_body.material_override = plastic(PLASTIC)
	var ink := ShaderMaterial.new()
	ink.shader = Shader.new()
	ink.shader.code = EDGES
	ink.set_shader_parameter("ink", Color(0.16, 0.07, 0.01))
	_lines.material_override = ink
	_world.add_child(_body)
	_world.add_child(_lines)
	add_child(_world)
	_picture.texture = _world.get_texture()
	_picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	for c: Control in [_picture, _over]:
		c.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(c)
		c.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_over.draw.connect(_draw_over)
	resized.connect(redraw)


# ---- looking at it

func open(s: Shape) -> void:
	shape = s
	selected = -1
	_undo.clear()
	_redo.clear()
	stop()
	refresh()
	show_all()


## Shows the design as it is now. Call this after every change to it.
func refresh() -> void:
	if shape:
		_body.mesh = shape.mesh()
		var m := ArrayMesh.new()
		var ends := Triangles.edges(shape.faces(), 28.0)
		if ends:
			var a := []
			a.resize(Mesh.ARRAY_MAX)
			a[Mesh.ARRAY_VERTEX] = ends
			m.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, a)
		_lines.mesh = m
		selected = mini(selected, shape.steps.size() - 1)
	else:
		_body.mesh = null
		_lines.mesh = null
	redraw()


func redraw() -> void:
	if size.x < 2.0 or size.y < 2.0 or not is_inside_tree():
		return
	_world.size = Vector2i(size * 4.0 / 3.0)  # as fine as the laptop's own screen
	var back := _back(view, _turn)
	var far := _tall / 2 / tan(deg_to_rad(FOV / 2)) if view == "3d" else 1500.0
	_cam.transform = _look(back, _middle, far)
	_cam.projection = Camera3D.PROJECTION_PERSPECTIVE if view == "3d" else Camera3D.PROJECTION_ORTHOGONAL
	_cam.size = _tall
	_cam.near = far / 50.0
	_cam.far = far + 1500.0
	_lines.material_override.set_shader_parameter("nearer", _tall / 600.0)
	_world.render_target_update_mode = SubViewport.UPDATE_ONCE
	queue_redraw()
	_over.queue_redraw()


## From the thing to the eye.
static func _back(view_: String, turn: Vector2) -> Vector3:
	match view_:
		"top": return Vector3(0, 0, 1)
		"front": return Vector3(0, -1, 0)
		"side": return Vector3(1, 0, 0)
	var a := deg_to_rad(turn.x - 90.0)
	var up := deg_to_rad(turn.y)
	return Vector3(cos(a) * cos(up), sin(a) * cos(up), sin(up))


static func _look(back: Vector3, at: Vector3, far: float) -> Transform3D:
	var up := Vector3(0, 1, 0) if back.z > 0.9999 else Vector3(0, 0, 1)
	var right := up.cross(back).normalized()
	return Transform3D(Basis(right, back.cross(right), back), at + back * far)


func look(view_: String) -> void:
	view = view_
	stop()
	show_all()


## So that all of it can be seen, or the bed when there is nothing on it yet.
func show_all() -> void:
	var low := Vector3(-60, -60, 0)
	var high := Vector3(60, 60, 20)
	if shape and shape.faces():
		var f := shape.facts()
		low = f.low
		high = f.high
	_middle = (low + high) / 2
	var wide := high - low
	var room := Vector2(wide.x, wide.z)
	match view:
		"top": room = Vector2(wide.x, wide.y)
		"side": room = Vector2(wide.y, wide.z)
		"3d": room = Vector2.ONE * wide.length() * 0.95
	_tall = maxf(maxf(room.y, room.x * size.y / maxf(size.x, 1.0)) * 1.35, 12.0)
	redraw()


## A point of the shape, in pixels.
func to_screen(p: Vector3) -> Vector2:
	var r := _cam.transform.basis.transposed() * (p - _middle)
	var k := size.y / _tall
	if view == "3d":
		var far := _tall / 2 / tan(deg_to_rad(FOV / 2))
		k = size.y / 2 / tan(deg_to_rad(FOV / 2)) / maxf(far - r.z, 0.1)
	return size / 2 + Vector2(r.x, -r.y) * k


## The same for a point drawn in a view, as deep in it as `deep`.
func spot(p: Vector2, deep := 0.0, in_ := "") -> Vector2:
	return to_screen(Shape.in_view(p, deep, in_ if in_ else view))


## A point of the picture as millimetres in this flat view.
func to_mm(at: Vector2) -> Vector2:
	var p := (at - size / 2) * _tall / size.y
	var m := Shape.from_view(_middle, view)
	return Vector2(m.x + p.x, m.y - p.y)


func _snap(p: Vector2) -> Vector2:
	return p.snappedf(0.5 if size.y / _tall > 12.0 else 1.0)


## 1 when what is nearest in this view has the highest numbers.
func _nearer(in_ := "") -> float:
	return -1.0 if (in_ if in_ else view) == "front" else 1.0


## How deep the surface lies that one sees within these outlines of this flat view, where it is nearest;
## NAN beside the shape.
func surface(lines: Array) -> float:
	var way := Shape.along(view) * _nearer()
	var best := NAN
	for line in lines:
		var box := Rect2(line[0], Vector2.ZERO)
		for p in line:
			box = box.expand(p)
		for i in 49:
			var p := box.position + box.size * Vector2(i % 7 + 0.5, i / 7 + 0.5) / 7.0
			if Geometry2D.is_point_in_polygon(p, line):
				var hit := Triangles.hit(shape.faces(), Shape.in_view(p, 0.0, view) + way * Shape.FAR, -way)
				if hit:
					var deep := Shape.from_view(hit.at, view).z
					best = deep if is_nan(best) else maxf(best * _nearer(), deep * _nearer()) * _nearer()
	return best


# ---- taking back

func remember() -> void:
	_undo.append(JSON.stringify(shape.to_save()))
	if _undo.size() > 60:
		_undo.pop_front()
	_redo.clear()


func undo(back := true) -> void:
	var from := _undo if back else _redo
	var to := _redo if back else _undo
	if shape == null or from.is_empty():
		return
	to.append(JSON.stringify(shape.to_save()))
	shape.take(JSON.parse_string(from.pop_back()))
	stop()
	_after()
	picked.emit()


func _after() -> void:
	shape.changed()
	refresh()
	changed.emit()


# ---- steps

## Puts a step at the end of the list, on the surface where it was drawn.
func add(s: Dictionary) -> void:
	remember()
	var f := shape.facts()
	var deep := surface(Shape.outlines(s))
	if is_nan(deep):  # beside the shape, or there is none yet
		deep = 0.0 if view == "top" or not shape.faces() else Shape.from_view((f.low + f.high) / 2, view).z
	var hole: Dictionary = ShapeKit.FITS[s.fits] if s.kind == "hole" else {}
	if hole.has("deep"):
		s.through = false
		s.high = hole.deep
	# A new piece grows towards the eye, a pocket away from it.
	if (_nearer() > 0.0) == s.cut:
		deep -= s.high
	s.from = snappedf(deep, 0.01)
	shape.steps.append(s)
	pick(shape.steps.size() - 1)
	_after()


func erase() -> void:
	if selected >= 0:
		remember()
		shape.steps.remove_at(selected)
		pick(-1)
		_after()


func copy_step() -> void:
	if selected >= 0:
		remember()
		var s: Dictionary = shape.steps[selected].duplicate(true)
		s.x += 10.0
		shape.steps.append(s)
		pick(shape.steps.size() - 1)
		_after()


func pick(i: int) -> void:
	selected = i
	_over.queue_redraw()
	picked.emit()


## Stops drawing something that isn't finished.
func stop() -> void:
	_draft = []
	_drag = {}
	_over.queue_redraw()


## The last step whose outline has this point of the picture in it, or -1.
func step_at(at: Vector2) -> int:
	var hit := {}
	if view == "3d":
		var from := _cam.transform.origin
		var k := tan(deg_to_rad(FOV / 2)) * 2 / size.y
		var dir := _cam.transform.basis * Vector3((at.x - size.x / 2) * k, (size.y / 2 - at.y) * k, -1.0)
		hit = Triangles.hit(shape.faces(), from, dir)
		if hit.is_empty():
			return -1
	for i in range(shape.steps.size() - 1, -1, -1):
		var s: Dictionary = shape.steps[i]
		if view != "3d":
			if s.view == view and Shape.outlines(s).any(func(l): return Geometry2D.is_point_in_polygon(to_mm(at), l)):
				return i
			continue
		# On the skin that this step made.
		var p := Shape.from_view(hit.at, s.view)
		var deep: bool = s.through or p.z > s.from - 0.05 and p.z < s.from + s.high + 0.05
		if deep and Shape.outlines(s).any(func(l): return Geometry2D.is_point_in_polygon(Vector2(p.x, p.y), l) or _beside(Vector2(p.x, p.y), l)):
			return i
	return -1


static func _beside(p: Vector2, line: PackedVector2Array) -> bool:
	for i in line.size():
		if Geometry2D.get_closest_point_to_segment(p, line[i], line[(i + 1) % line.size()]).distance_to(p) < 0.1:
			return true
	return false


## What the selected step can be pulled by: [name, its place in the picture].
func _handles() -> Array:
	if selected < 0 or tool != "":
		return []
	var s: Dictionary = shape.steps[selected]
	if view == "3d":
		if s.through:
			return []
		var end: float = s.from + (s.high if (_nearer(s.view) > 0.0) != s.cut else 0.0)
		return [["high", spot(Vector2(s.x, s.y), end + (10.0 if (_nearer(s.view) > 0.0) != s.cut else -10.0) * _tall / 200.0, s.view), spot(Vector2(s.x, s.y), end, s.view)]]
	if s.view != view:
		return []
	match s.kind:
		"box":
			return [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)].map(func(c): return [c, spot(Vector2(s.x, s.y) + c * Vector2(s.w, s.h) / 2)])
		"round":
			return [["wide", spot(Vector2(s.x + s.wide / 2, s.y))]]
		"outline":
			return range(s.points.size()).map(func(i): return [i, spot(Vector2(s.x + s.points[i][0], s.y + s.points[i][1]))])
	return []


func _pull(at: Vector2) -> void:
	var s: Dictionary = shape.steps[selected]
	var to := _snap(to_mm(at)) if view != "3d" else Vector2.ZERO
	var was := s.duplicate(true)
	var first: Dictionary = _drag.step
	match _drag.what:
		"move":
			var by := to_mm(at) - to_mm(_drag.from)
			var new := _snap(Vector2(first.x, first.y) + by)
			s.x = new.x
			s.y = new.y
		"wide":
			s.wide = clampf(snappedf(absf(to.x - s.x) * 2, 0.5), 0.5, 400.0)
		"high":
			# Along the line on which the arrow lies.
			var line: Vector2 = _drag.line
			var mm: float = (at - _drag.from).dot(line) / line.length_squared()
			s.high = clampf(snappedf(first.high + mm, 0.5), 0.5, 400.0)
			if (_nearer(s.view) > 0.0) == s.cut:
				s.from = first.from - (s.high - first.high)
		_:
			if _drag.what is Vector2:  # a corner; the one across from it stays
				var stays: Vector2 = Vector2(first.x, first.y) - _drag.what * Vector2(first.w, first.h) / 2
				var wide: Vector2 = (to - stays) * _drag.what
				s.w = clampf(wide.x, 0.5, 400.0)
				s.h = clampf(wide.y, 0.5, 400.0)
				s.x = stays.x + _drag.what.x * s.w / 2
				s.y = stays.y + _drag.what.y * s.h / 2
			else:
				s.points[_drag.what] = [to.x - s.x, to.y - s.y]
	if s != was:
		if not _drag.moved:
			_undo.append(_drag.before)
			_redo.clear()
			_drag.moved = true
		_after()


# ---- the mouse

func _gui_input(e: InputEvent) -> void:
	if shape == null:
		return
	if e is InputEventMouseMotion:
		var by: Vector2 = e.position - _mouse
		_mouse = e.position
		var turns: bool = view == "3d" and (_drag.get("what") == "turn" or e.button_mask & MOUSE_BUTTON_MASK_RIGHT)
		if turns:
			_turn = Vector2(wrapf(_turn.x - by.x * 0.4, -180, 180), clampf(_turn.y + by.y * 0.4, -89, 89))
			redraw()
		elif e.button_mask & (MOUSE_BUTTON_MASK_MIDDLE | MOUSE_BUTTON_MASK_RIGHT):
			_middle -= _cam.transform.basis * Vector3(by.x, -by.y, 0) * _tall / size.y
			redraw()
		elif _drag and _drag.what is not String or _drag.get("what", "turn") != "turn":
			if _mouse.distance_to(_drag.from) > 3.0 or _drag.moved:
				_pull(_mouse)
		_over.queue_redraw()
	elif e is InputEventMouseButton:
		_mouse = e.position
		if e.pressed:
			grab_focus()
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and e.pressed:
			var was := to_mm(_mouse) if view != "3d" else Vector2.ZERO
			_tall = clampf(_tall * (1 / 1.15 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.15), 5.0, 900.0)
			if view != "3d":  # what is under the mouse stays there
				_middle += Shape.in_view(was - to_mm(_mouse), 0.0, view)
			redraw()
		elif e.button_index == MOUSE_BUTTON_RIGHT and e.pressed:
			stop()
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_press(e.double_click)
			else:
				_release()
	elif e is InputEventKey and e.pressed and not e.echo and key(e):
		accept_event()


func key(e: InputEventKey) -> bool:
	if e.ctrl_pressed:
		match e.keycode:
			KEY_Z, KEY_Y: undo(e.keycode == KEY_Z and not e.shift_pressed)
			KEY_D: copy_step()
			_: return false
		return true
	match e.physical_keycode:
		KEY_DELETE, KEY_X: erase()
		KEY_R:
			if tool == "hole":
				turned = not turned
				_over.queue_redraw()
			elif selected >= 0:
				turn_step()
		_: return false
	return true


## A quarter turn of the selected step.
func turn_step() -> void:
	var s: Dictionary = shape.steps[selected]
	remember()
	match s.kind:
		"box":
			var w: float = s.w
			s.w = s.h
			s.h = w
		"hole": s.turned = not s.turned
		"outline": s.points = s.points.map(func(p): return [-p[1], p[0]])
	_after()


func _press(twice: bool) -> void:
	var p := _snap(to_mm(_mouse)) if view != "3d" else Vector2.ZERO
	match tool:
		"box", "round":
			_draft = [p]
		"outline":
			if _draft.size() > 2 and (twice or spot(_draft[0]).distance_to(_mouse) < GRAB):
				_finish_outline()
			elif _draft.is_empty() or _draft[-1] != p:
				_draft.append(p)
		"hole":
			var s := Shape.new_step("hole", view, true)
			s.merge({"x": p.x, "y": p.y, "fits": fits, "turned": turned}, true)
			add(s)
		_:
			for h in _handles():
				if h[1].distance_to(_mouse) < GRAB + 3.0:
					_hold(h[0])
					if h.size() > 2:  # pixels for one millimetre
						var step: Dictionary = shape.steps[selected]
						var end: float = Shape.from_view(Vector3.ZERO, step.view).z
						_drag.line = spot(Vector2(step.x, step.y), end + 1.0, step.view) - spot(Vector2(step.x, step.y), end, step.view)
						if (_nearer(step.view) > 0.0) == step.cut:
							_drag.line = -_drag.line
					return
			var i := step_at(_mouse)
			if i != selected:
				pick(i)
			if view == "3d":
				_drag = {"what": "turn"}
			elif i >= 0:
				_hold("move")
	_over.queue_redraw()


func _hold(what: Variant) -> void:
	_drag = {"what": what, "from": _mouse, "step": shape.steps[selected].duplicate(true), "moved": false, "before": JSON.stringify(shape.to_save())}


func _release() -> void:
	if _drag:
		_drag = {}
	elif tool in ["box", "round"] and _draft:
		var a: Vector2 = _draft[0]
		var b := _snap(to_mm(_mouse))
		_draft = []
		var s := Shape.new_step(tool, view, cut)
		if tool == "box" and (absf(a.x - b.x) < 0.4 or absf(a.y - b.y) < 0.4) or a.distance_to(b) < 0.4:  # just a click
			s.merge({"x": a.x, "y": a.y}, true)
		elif tool == "box":
			s.merge({"x": (a.x + b.x) / 2, "y": (a.y + b.y) / 2, "w": absf(a.x - b.x), "h": absf(a.y - b.y)}, true)
		else:
			s.merge({"x": a.x, "y": a.y, "wide": snappedf(a.distance_to(b) * 2, 0.5)}, true)
		add(s)
	_over.queue_redraw()


func _finish_outline() -> void:
	var line := Solid.tidy(PackedVector2Array(_draft))
	_draft = []
	if line.size() < 3 or absf(Solid.area(line)) < 0.5 or Geometry2D.triangulate_polygon(line).is_empty():
		said.emit("The lines of an outline can't cross each other.")
		return
	var box := Rect2(line[0], Vector2.ZERO)
	for p in line:
		box = box.expand(p)
	var mid := box.get_center().snappedf(0.5)
	var s := Shape.new_step("outline", view, cut)
	s.merge({"x": mid.x, "y": mid.y, "points": Array(line).map(func(p): return [p.x - mid.x, p.y - mid.y])}, true)
	add(s)


# ---- drawing

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.062, 0.075))
	if shape == null:
		return
	var h := BED / 2
	if view in ["3d", "top"]:  # the printer's bed
		var fine := size.y / _tall > 9.0 and view == "top"
		for i in range(-int(h), int(h) + 1, 1 if fine else 10):
			var strong := i % 10 == 0
			var ink := Color(1, 1, 1, 0.16 if i == 0 else 0.07 if strong else 0.025)
			draw_line(to_screen(Vector3(i, -h, 0)), to_screen(Vector3(i, h, 0)), ink, 1.0, true)
			draw_line(to_screen(Vector3(-h, i, 0)), to_screen(Vector3(h, i, 0)), ink, 1.0, true)
		if view == "3d":
			_words(to_screen(Vector3(0, -h - 6, 0)), "front", Ui.DIM)
	else:
		for i in range(-int(h), int(h) + 1, 10):
			var ink := Color(1, 1, 1, 0.16 if i == 0 else 0.06)
			draw_line(spot(Vector2(i, 0)), spot(Vector2(i, 300)), ink)
			draw_line(spot(Vector2(-h, i + h)), spot(Vector2(h, i + h)), ink)
		draw_line(spot(Vector2(-h, 0)), spot(Vector2(h, 0)), Color(1, 1, 1, 0.4), 2.0)


func _draw_over() -> void:
	if shape == null:
		return
	if view != "3d" and shape.faces():
		_draw_sizes()
	if selected >= 0:
		var s: Dictionary = shape.steps[selected]
		var ends := [s.from, s.from + s.high]
		if s.through:
			var f := shape.facts()
			ends = [Shape.from_view(f.low, s.view).z, Shape.from_view(f.high, s.view).z]
		if view == s.view:
			ends = [ends[0]]
		var ink := Ui.BAD if s.cut else Ui.GOOD
		for line in Shape.outlines(s):
			for deep in ends:
				_line(Array(line).map(func(p): return spot(p, deep, s.view)), ink)
		for hand in _handles():
			if hand.size() > 2:
				_over.draw_line(hand[2], hand[1], ink, 2.5, true)
			var near: bool = hand[1].distance_to(_mouse) < GRAB + 3.0
			_over.draw_circle(hand[1], 6.0 if near else 4.5, Color.WHITE if near else ink)
	if tool == "" or view == "3d":
		return
	var ink := Ui.BAD if cut or tool == "hole" else Ui.GOOD
	var at := _snap(to_mm(_mouse))
	match tool:
		"hole":
			for line in ShapeKit.fit(fits, at, turned):
				_line(Array(line).map(func(p): return spot(p)), ink)
		"box":
			if _draft:
				var a: Vector2 = _draft[0]
				_line([spot(a), spot(Vector2(at.x, a.y)), spot(at), spot(Vector2(a.x, at.y))], ink)
				_words(_mouse + Vector2(16, 24), "%s x %s mm" % [Ui.num(absf(at.x - a.x)), Ui.num(absf(at.y - a.y))], Ui.INK, false)
		"round":
			if _draft:
				var r := at.distance_to(_draft[0])
				if r > 0.1:
					_line(Array(Solid.ring(r * 2, _draft[0])).map(func(p): return spot(p)), ink)
				_words(_mouse + Vector2(16, 24), "%s mm" % Ui.num(r * 2), Ui.INK, false)
		"outline":
			for i in _draft.size():
				var next: Vector2 = _draft[i + 1] if i + 1 < _draft.size() else at
				_over.draw_line(spot(_draft[i]), spot(next), ink, 2.0, true)
				_over.draw_circle(spot(_draft[i]), 6.0 if i == 0 else 3.5, ink)
			if _draft:
				_words(_mouse + Vector2(16, 24), "%s mm" % Ui.num(at.distance_to(_draft[-1])), Ui.INK, false)
	if tool != "hole":
		_over.draw_circle(spot(at), 3.0, ink)


## How long and how high all of it is, outside of it.
func _draw_sizes() -> void:
	var f := shape.facts()
	var low := Shape.from_view(f.low, view)
	var high := Shape.from_view(f.high, view)
	var a := spot(Vector2(low.x, low.y))
	var b := spot(Vector2(high.x, high.y))
	var ink := Color(Ui.DIM, 0.8)
	for l in [[Vector2(a.x, a.y + 22), Vector2(b.x, a.y + 22), Vector2(0, 5)], [Vector2(a.x - 22, b.y), Vector2(a.x - 22, a.y), Vector2(5, 0)]]:
		_over.draw_line(l[0], l[1], ink)
		for e in [l[0], l[1]]:
			_over.draw_line(e - l[2], e + l[2], ink)
	_words(Vector2((a.x + b.x) / 2, a.y + 40), "%s mm" % Ui.num(high.x - low.x), Ui.DIM)
	_words(Vector2(a.x - 54, (a.y + b.y) / 2 + 5), "%s mm" % Ui.num(high.y - low.y), Ui.DIM)


func _line(points: Array, ink: Color) -> void:
	points.append(points[0])
	_over.draw_polyline(PackedVector2Array(points), ink, 2.0, true)


func _words(at: Vector2, text: String, ink: Color, middle := true) -> void:
	var font := get_theme_default_font()
	var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
	var to := _over if middle == false or ink == Ui.DIM and view != "3d" else self
	to.draw_string(font, at - Vector2(wide / 2 if middle else 0.0, 0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, ink)
