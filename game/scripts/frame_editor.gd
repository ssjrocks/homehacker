class_name FrameEditor
extends Control
## Building on a frame: pieces from the drawers snap hole to hole, batteries and boards are strapped on
## anywhere, and what is picked can be looked at, moved and taken off again. The frame stands level on a
## small stand meanwhile, in the place where it was.

signal done

const ORANGE := Color(1.0, 0.6, 0.12)
const LIFT := 0.75  ## metres it stands higher meanwhile, to look at it from below as well
const STEP := 0.005  ## metres between the places for what is strapped or glued on
const HINT := "Pick a piece on the left, or click one on the frame.      Right mouse button  look around      Wheel  closer"

var vehicles: Vehicles
var main: Node
var frame: Frame
var cam := Camera3D.new()
var picked := 0  ## the piece the panel on the right is about

var _new := false  ## goes into the player's hands afterwards
var _home := Transform3D()  ## where it stood
var _floor := 0.0  ## and how high that is
var _hold := {}  ## the piece on the mouse: a piece of a frame without id and place, perhaps with "part" or "from"
var _glue := false
var _which := 0  ## of its holes
var _quarter := 0
var _spot := {}  ## where it would go now: {at, joints} or {at, on, how, out}
var _ghost: Node3D
var _ring: MeshInstance3D
var _stand: Node3D
var _free := []  ## holes nothing is in, in the frame's space
var _past: Array[Dictionary] = []
var _mouse := Vector2.ZERO
var _yaw := 0.6
var _pitch := 0.7
var _dist := 0.5
var _pan := Vector3.ZERO

var _buttons := {}
var _heads := {}
var _mine: VBoxContainer
var _printed: VBoxContainer
var _used: VBoxContainer  ## what the crate of used parts has for a frame
var _hint: Label
var _inspect: VBoxContainer
var _live: Label


func _ready() -> void:
	main = vehicles.main
	theme = Ui.theme()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	cam.near = 0.01
	cam.fov = 42.0
	cam.cull_mask = Player.SELF_HIDDEN
	add_child(cam)
	_build_ui()
	main.bank.changed.connect(func(): if frame: _count.call_deferred())
	UsedBox.here.changed.connect(func(): if frame: _count.call_deferred())
	visible = false


## Opens a frame, or a new one. `b` is a board that goes on it.
func open(f: Frame, b: ProtoBoard = null) -> void:
	_new = f == null
	if _new:
		f = vehicles.add_frame()
		f.global_transform = Transform3D(Basis(), main.player.global_position + main.player.global_basis * Vector3(0, 0.95, -0.7))
	frame = f
	_home = f.global_transform
	_floor = _lowest(_home)
	f.editing = true
	f.global_transform = Transform3D(Basis(Vector3.UP, f.global_rotation.y), f.global_position + Vector3(0, 0.0 if _new else LIFT, 0))
	_yaw = f.global_rotation.y + 0.6
	_pitch = 0.75
	_pan = Vector3.ZERO
	_past.clear()
	picked = 0
	_drop_hold()
	visible = true
	main._set_mode("frame")
	cam.make_current()
	_stand = Node3D.new()
	f.add_child(_stand)
	f.changed.connect(_on_changed)
	_on_changed()
	_dist = clampf(f.bounds().size.length() * 2.6, 0.45, 1.6)
	_place_cam()
	if b:
		b.visible = false
		_take({"kind": "board", "board": b, "info": {"name": b.title.capitalize(), "mass": 0.02, "size": Vector3(b.size.x, 0.014, b.size.z), "middle": Vector3(0, 0.007, 0), "strap": true, "holes": []}})


func close() -> void:
	if frame == null:
		return
	if _hold.has("board"):
		_hand_back(_hold.board)
	_drop_hold()
	var f := frame
	frame = null
	f.changed.disconnect(_on_changed)
	_stand.queue_free()
	visible = false
	main._set_mode("walk")
	if f.pieces.is_empty():
		vehicles.drop_frame(f)
	else:
		if _new:
			f.editing = false
			main.player.pick_up(f)
		else:
			f.global_transform = Transform3D(Basis(Vector3.UP, _home.basis.get_euler().y), Vector3(_home.origin.x, _lowest(_home) + f.stand + 0.004, _home.origin.z))
			f.editing = false
	done.emit()


## The height of what it stood on.
func _lowest(at: Transform3D) -> float:
	var q := PhysicsRayQueryParameters3D.create(at.origin + Vector3(0, 0.1, 0), at.origin + Vector3(0, -3, 0), 1, [frame.get_rid()] if frame else [])
	for f in vehicles.frames:
		q.exclude = q.exclude + [f.get_rid()]
	var hit: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(q)
	return hit.position.y if hit else 0.0


func _hand_back(b: ProtoBoard) -> void:
	b.visible = true
	main.player.pick_up(b)


# ---- the panels

func _build_ui() -> void:
	var left := Ui.panel(self, PRESET_LEFT_WIDE)
	Ui.label(left, "Pieces", 18)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.x = 214
	left.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 4)
	scroll.add_child(list)
	_mine = VBoxContainer.new()
	_mine.add_theme_constant_override("separation", 4)
	list.add_child(_mine)
	_printed = VBoxContainer.new()
	_printed.add_theme_constant_override("separation", 4)
	list.add_child(_printed)
	_used = VBoxContainer.new()
	_used.add_theme_constant_override("separation", 4)
	list.add_child(_used)
	Ui.label(list, "In your drawers", 13, Ui.DIM)
	for k in Framing.KINDS:
		var part: bool = Framing.KINDS[k].get("part", false)
		var b := Ui.button(list, k, func(): _take({"kind": k}), Parts.INFO[k].about if part else Framing.KINDS[k].about)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		_buttons[k] = b
	Ui.label(left, "Ready-made vehicles", 15, Ui.DIM)
	var pick := OptionButton.new()
	pick.focus_mode = FOCUS_NONE
	pick.fit_to_longest_item = false
	pick.add_item("Build one...")
	for n in ReadyMade.LIST:
		pick.add_item(n)
		pick.set_item_tooltip(pick.item_count - 1, ReadyMade.LIST[n])
	pick.item_selected.connect(func(i):
		pick.select(0)
		if i > 0:
			build_ready(pick.get_item_text(i)))
	left.add_child(pick)

	var bar := Ui.panel(self, PRESET_CENTER_BOTTOM)
	_hint = Ui.label(bar, HINT, 14, Ui.DIM)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_child(row)
	Ui.button(row, "G  Glue", _toggle_glue, "Sticks a piece on anywhere, without holes. Not as strong as screws.")
	Ui.button(row, "Undo", undo, "Ctrl+Z takes back the last change")
	Ui.button(row, "Esc  Done", close)
	_inspect = Ui.panel(self, PRESET_TOP_RIGHT)
	_inspect.custom_minimum_size.x = 270


func _count() -> void:
	if frame == null:
		return
	var bank: Bank = main.bank
	for k in _buttons:
		var part: bool = Framing.KINDS[k].get("part", false)
		_buttons[k].text = (Parts.INFO[k].name if part else Framing.KINDS[k].name) + ("" if bank.free_parts else "   %d" % bank.count(k))
		_buttons[k].modulate.a = 1.0 if bank.has(k) else 0.5
	PageKit.clear(_used)
	for box in [_mine, _printed]:
		for c in box.get_children():
			c.queue_free()
	var prints := FramePrints.kinds(bank)
	if prints:
		Ui.label(_printed, "Out of your printer", 13, Ui.DIM)
	for k in prints:
		var b := Ui.button(_printed, "%s   %d" % [Prints.made[k].name, bank.count(k)], func(): _take({"kind": k}), Framing.of({"kind": k}).about)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_count_used()
	if frame.board == null:
		return
	var loose := frame.board.parts.filter(func(d): return Framing.KINDS.get(d.kind, {}).get("part", false) and frame.piece_of(d.id).is_empty())
	if loose:
		Ui.label(_mine, "On its board, not mounted yet", 13, Ui.DIM)
	for d in loose:
		var b := Ui.button(_mine, Parts.INFO[d.kind].name, func(): _take({"kind": d.kind, "part": d.id}), "It is wired already. Give it a place on the frame.")
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


## The crate: what came out of old cases by kind and color, and each motor and battery by itself, for no two are alike.
func _count_used() -> void:
	var all := UsedBox.here.items.filter(ScrapParts.fits_frame)
	if all:
		Ui.label(_used, "Out of old things", 13, Ui.DIM)
	var alike := {}
	for i in all:
		var key := "%s of %s" % [i.kind, i.get("model", "")] if ScrapParts.is_cut(i.kind) else str(i.uid)
		if not alike.has(key):
			alike[key] = []
		alike[key].append(i)
	for key in alike:
		var i: Dictionary = alike[key][0]
		var cut := ScrapParts.is_cut(i.kind)
		var b := Ui.button(_used, UsedBox.title(i) + ("   %d" % alike[key].size() if cut else ""), func(): _take_used(i),
			(Framing.KINDS[i.kind].about + "\nIt was a %s." % i.from) if cut else Gadgets.sentence(UsedBox.story(i)) + (", and " + UsedBox.verdict(i) if i.said else ""))
		b.name = "used%d" % i.uid
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		if not cut:
			b.add_theme_color_override("font_color", UsedList.color_of(i))


func _take_used(item: Dictionary) -> void:
	_take({"kind": item.kind, "used": ScrapParts.used_of(item)})


func _on_changed() -> void:
	var used := {}
	for j in frame.joints:
		for id in [j.a, j.b]:
			if not used.has(id):
				used[id] = []
			used[id].append(j.at)
	_free = frame.holes().filter(func(h): return not used.get(h.piece, []).any(func(at): return at.distance_to(h.at) < 0.0045))
	_draw_stand()
	_count()
	_show_inspector()


func _draw_stand() -> void:
	for c in _stand.get_children():
		c.queue_free()
	var box := frame.bounds()
	var low := box.position.y
	var grey := MeshKit.mat(Color(0.5, 0.52, 0.55, 0.55), 0.5)
	if frame.pieces:
		MeshKit.cyl(_stand, 0.004, 0.13, grey, Vector3(0, low - 0.065, 0))
	MeshKit.cyl(_stand, 0.012, LIFT - 0.13, grey, Vector3(0, low - 0.13 - (LIFT - 0.13) / 2, 0))
	MeshKit.cyl(_stand, 0.1, 0.006, grey, Vector3(0, low - LIFT, 0))
	var front := box.position.z if frame.pieces else -0.05
	MeshKit.label(_stand, "FRONT", Vector3(0, low, front - 0.03), 16.0, ORANGE)


# ---- the panel on the right

func _show_inspector() -> void:
	for c in _inspect.get_children():
		c.queue_free()
	_live = null
	var p := frame.find(picked)
	if p.is_empty():
		_about_frame()
		return
	Ui.label(_inspect, Framing.title(p), 18)
	if p.kind != "board":
		Ui.wrapped(_inspect, (Parts.INFO[p.kind] if Framing.of(p).get("part", false) else Framing.of(p)).get("about", ""), 270, 13)
	if p.has("used") and ScrapParts.is_cut(p.kind):
		Ui.wrapped(_inspect, Gadgets.sentence(UsedBox.story(p.used)) + ".", 270, 14, Ui.ACCENT)
	elif p.has("used"):
		UsedPick.about(_inspect, p.used)
	if frame.board and p.get("part", 0) and frame.board.find(p.part):
		_live = Ui.wrapped(_inspect, "", 270, 14, Ui.INK)
		DriveParts.options(_inspect, frame.board, frame.board.find(p.part), main.bank, _show_inspector)
	var held := {}
	for j in frame.joints_at(p.id):
		held[j.how] = held.get(j.how, 0) + 1
	var ways := held.keys().map(func(h): return ("%d %s" % [held[h], "screw" if held[h] == 1 else "screws"]) if h == "screw" else {"glue": "glue", "strap": "a strap", "press": "an axle"}[h])
	Ui.wrapped(_inspect, "Held by %s." % ", ".join(ways) if ways else "Nothing holds it.", 270, 13)
	if Framing.of(p).has("turns"):
		_about_turning(p)
	RunParts.options(self, _inspect, p)
	if p.kind == "board":
		Ui.button(_inspect, "Wire the board", func():
			var b := frame.board
			close()
			main.open_bench(b), "Opens it on the bench view, where it sits")
	Ui.button(_inspect, "Move it", move_picked)
	Ui.button(_inspect, "Del  Take it off", remove_picked, ("Back into the %s" if not p.get("part", 0) else "Off the frame and off the board, back into the %s") % ("crate of used parts" if p.has("used") else "drawer"))
	if p.get("part", 0):
		Ui.button(_inspect, "Take it off, leave it wired", func(): _unmount(p.id), "It lies beside the board then")


func _about_frame() -> void:
	Ui.label(_inspect, "Frame", 18)
	if frame.pieces.is_empty():
		Ui.wrapped(_inspect, "Start with a plate or a tube. Everything has holes 10 mm apart, and holes that meet are screwed together.", 270)
		return
	var name_ := LineEdit.new()
	name_.text = frame.title
	name_.max_length = 24
	name_.tooltip_text = "Its name"
	name_.text_changed.connect(func(t): frame.title = t.strip_edges() if t.strip_edges() else "frame")
	name_.text_submitted.connect(func(_t): name_.release_focus())
	_inspect.add_child(name_)
	var size_ := frame.bounds().size * 1000.0
	Ui.wrapped(_inspect, "%s, %d g\n%d x %d x %d mm" % [Ui.count(frame.pieces.size(), "piece"), roundi(frame.all_mass() * 1000.0), roundi(size_.x), roundi(size_.z), roundi(size_.y)], 270)
	var ahead := frame.balance()
	if not is_nan(ahead):
		var off := "" if absf(ahead) < 14.0 else ("Nose-heavy: %d mm too far forward. Move the battery back." if ahead > 0.0 else "Tail-heavy: %d mm too far back. Move the battery forward.") % roundi(absf(ahead))
		Ui.wrapped(_inspect, off if off else "Balanced: its weight is a quarter of the way back on the wing.", 270, 14, ORANGE if off else Ui.DIM)
	var apart := frame.groups().size()
	if apart > 1:
		Ui.wrapped(_inspect, "It is in %d parts that nothing holds together. They fall apart when you are done." % apart, 270, 14, ORANGE)
	if frame.board == null:
		Ui.wrapped(_inspect, "It has no board yet. Take one from the bench, look at the frame and press F. Motors and batteries are wired to it.", 270, 13)
	if vehicles.can_repair(frame):
		Ui.button(_inspect, "Repair it", func():
			var short := vehicles.lacks(frame)
			if short:
				main.toast("A printed part broke in two. Print a new one first: %s." % Goods.amounts(short), 8.0)
				return
			_remember()
			var n := vehicles.repair(frame)
			main.toast("%s back in place." % Ui.count(n, "piece")), "Puts back what broke off and lies nearby or in its bag. New parts from your drawers take the place of what is bent or gone.")
	Ui.button(_inspect, "Share this vehicle", share, "Saves it as a file, with its board and sketch, for somebody else who has the game")
	Ui.button(_inspect, "Take it all apart", take_apart, "Everything goes back into your drawers and the crate of used parts, the board into your hands")


func _about_turning(p: Dictionary) -> void:
	var servos := frame.pieces.filter(func(q): return Framing.PUSH.has(q.kind) and q.has("part"))
	var o := OptionButton.new()
	o.focus_mode = FOCUS_NONE
	o.add_item("Nothing moves it", 0)
	for s in servos:
		o.add_item("Moved by servo %d" % (servos.find(s) + 1), s.id)
		if p.get("link", {}).get("servo", 0) == s.id:
			o.select(o.item_count - 1)
	o.item_selected.connect(func(i):
		_remember()
		if i == 0:
			p.erase("link")
			p.still = true
		else:
			p.erase("still")
			p.link = p.get("link", {"straight": 90.0}).merged({"servo": o.get_item_id(i)}, true)
		frame.rebuild())
	_inspect.add_child(o)
	if not p.has("link"):
		return
	var way := CheckButton.new()
	way.text = "The other way round"
	way.focus_mode = FOCUS_NONE
	way.button_pressed = p.link.get("back", false)
	way.toggled.connect(func(on):
		_remember()
		p.link.back = on
		frame.rebuild())
	_inspect.add_child(way)
	for s in [["How far it goes: %d %%", "much", 0.2, 1.2, 0.05, 0.6, 100.0], ["Straight at %d degrees of the servo", "straight", 60.0, 120.0, 1.0, 90.0, 1.0]]:
		var l := Ui.label(_inspect, s[0] % roundi(p.link.get(s[1], s[5]) * s[6]), 13, Ui.DIM)
		var bar := Ui.slider(_inspect, s[2], s[3], s[4], p.link.get(s[1], s[5]), func(v):
			p.link[s[1]] = v
			l.text = s[0] % roundi(v * s[6]))
		bar.drag_ended.connect(func(_c): frame.rebuild())


# ---- the camera

func _middle() -> Vector3:
	return frame.global_transform * (frame.bounds().get_center() if frame.pieces else Vector3.ZERO) + _pan


func _place_cam() -> void:
	var to := _middle()
	cam.global_position = to + Basis.from_euler(Vector3(-_pitch, _yaw, 0)) * Vector3(0, 0, _dist)
	cam.global_position.y = maxf(cam.global_position.y, _floor + 0.03)
	cam.look_at(to)


func _gui_input(e: InputEvent) -> void:
	if frame == null:
		return
	if e is InputEventMouseMotion:
		_mouse = e.position
		if e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_yaw -= e.relative.x * 0.006
			_pitch = clampf(_pitch + e.relative.y * 0.006, -1.4, 1.5)
			_place_cam()
		elif e.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			_pan = (_pan + cam.global_basis * Vector3(-e.relative.x, e.relative.y, 0) * _dist * 0.0011).limit_length(0.4)
			_place_cam()
		_aim()
	elif e is InputEventMouseButton and e.pressed:
		_mouse = e.position
		get_viewport().gui_release_focus()
		match e.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
				_dist = clampf(_dist * (0.9 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1), 0.12, 2.5)
				_place_cam()
				_aim()
			MOUSE_BUTTON_LEFT:
				_aim()
				if _hold:
					place()
				else:
					var hit := _under()
					picked = hit.get("piece", 0)
					_mark()
					_show_inspector()


func _input(e: InputEvent) -> void:
	if frame == null or not e is InputEventKey or not e.pressed or e.echo or get_viewport().gui_get_focus_owner() is LineEdit and e.physical_keycode != KEY_ESCAPE:
		return
	if e.ctrl_pressed:
		if e.keycode == KEY_Z:
			undo()
			get_viewport().set_input_as_handled()
		return
	match e.physical_keycode:
		KEY_ESCAPE:
			if _hold.has("moved"):
				undo()
			elif _hold.has("board"):
				var b: ProtoBoard = _hold.board
				_drop_hold()
				_hand_back_later(b)
			elif _hold:
				_drop_hold()
			elif picked:
				picked = 0
				_mark()
				_show_inspector()
			else:
				close()
		KEY_R:
			_quarter = (_quarter + 1) % 4
		KEY_TAB, KEY_T:
			_which += -1 if e.shift_pressed else 1
		KEY_G:
			_toggle_glue()
		KEY_DELETE, KEY_X, KEY_BACKSPACE:
			remove_picked()
		_:
			return
	_aim()
	get_viewport().set_input_as_handled()


func _hand_back_later(b: ProtoBoard) -> void:
	close()
	_hand_back(b)


# ---- what the mouse is over

## The piece under the mouse: {piece, at, out} in the frame's space.
func _under() -> Dictionary:
	var from := cam.project_ray_origin(_mouse)
	var q := PhysicsRayQueryParameters3D.create(from, from + cam.project_ray_normal(_mouse) * 6.0, 2)
	var hit := frame.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or hit.collider != frame:
		return {}
	var shape: Node = frame.shape_owner_get_owner(frame.shape_find_owner(hit.shape))
	return {"piece": shape.get_meta("piece", 0), "at": frame.to_local(hit.position), "out": (frame.global_basis.inverse() * hit.normal).normalized()}


## The free hole nearest to the mouse that the piece in hand could go to, or nothing.
func _hole_near(bore: bool) -> Dictionary:
	var near := []
	for h in _free:
		if h.has("shaft") != bore or h.has("bore"):
			continue
		var at: Vector3 = frame.global_transform * h.at
		if cam.is_position_behind(at) or not bore and (frame.global_basis * h.out).dot(cam.global_position - at) <= 0.0:
			continue
		var d := cam.unproject_position(at).distance_to(_mouse)
		if d < (90.0 if bore else 45.0):
			near.append([d, h, at])
	near.sort_custom(func(a, b): return a[0] < b[0])
	for n in near.slice(0, 6):
		if bore or not _hidden(n[2]):
			return n[1]
	return {}


func _hidden(at: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(cam.global_position, at, 2)
	var hit := frame.get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and hit.collider == frame and hit.position.distance_to(at) > 0.002


## Works out where the piece in hand would go.
func _aim() -> void:
	_spot = {}
	if frame == null:
		return
	if _hold.is_empty():
		_mark()
		return
	var i := Framing.of(_hold)
	var target := {}
	if frame.pieces.is_empty():
		_spot = {"at": Transform3D(Basis(Vector3.UP, _quarter * PI / 2), Vector3.ZERO)}
	elif i.get("strap", false) or _glue:
		var hit := _under()
		if hit:
			target = hit
			_spot = _stuck(hit)
	else:
		if i.holes.any(func(h): return h.has("bore")):
			target = _hole_near(true)
		if target.is_empty() and i.holes.any(func(h): return not h.has("bore")):
			target = _hole_near(false)
		if target:
			_spot = _screwed(target)
	if _spot:
		var p := _hold.merged({"id": -1, "at": _spot.at})
		_spot.blocked = frame.pieces.any(func(o): return Framing.clash(p, o))
	_show_ghost(target)


## On a surface: its underside flat on it, in steps of 5 mm.
func _stuck(hit: Dictionary) -> Dictionary:
	var on := frame.find(hit.piece)
	var i := Framing.of(_hold)
	var out: Vector3 = hit.out
	var turn := Basis() if out.y > 0.99 else Basis(Vector3.BACK, PI) if out.y < -0.99 else Basis(Quaternion(Vector3.UP, out))
	turn = Basis(out, _quarter * PI / 2) * turn * Framing.askew(on.at.basis)
	var back: Transform3D = (on.at as Transform3D).affine_inverse()
	var flat := back * (hit.at as Vector3)
	var axis := (back.basis * out).abs().max_axis_index()
	for k in 3:
		if k != axis:
			flat[k] = snappedf(flat[k], STEP)
	var at: Vector3 = on.at * flat
	return {"at": Transform3D(turn, at + out * (i.size.y / 2 + 0.0001) - turn * Framing.middle(_hold)), "on": on.id, "how": "strap" if i.get("strap", false) else "glue", "touch": at, "out": out}


## Hole to hole. Of its own holes it takes those that leave it upright, if there are any.
func _screwed(to: Dictionary) -> Dictionary:
	var mine := Framing.holes(_hold)
	var fits := range(mine.size()).filter(func(k): return mine[k].has("bore") == to.has("shaft") and not mine[k].has("shaft"))
	var upright := fits.filter(func(k): return mine[k].out.dot(to.out) < -0.99)
	if upright:
		fits = upright
	elif fits:
		# Holes that all face the same way as the first: turning over puts them there.
		fits = fits.filter(func(k): return mine[k].out.dot(mine[fits[0]].out) > 0.99)
	else:
		return {}
	var on := frame.find(to.piece)
	var from := Vector3.ZERO  # the place on it that goes there first: its middle, or so that it reaches outwards
	if to.has("turn"):
		from.z = -Framing.of(_hold).size.z / 2 + (on.at.affine_inverse() * (to.at as Vector3) as Vector3).length() - Framing.GRID
	fits.sort_custom(func(a, b): return mine[a].at.distance_squared_to(from) < mine[b].at.distance_squared_to(from) - 1e-9)
	var first: int = fits[0]
	fits.sort()
	var k: int = fits[posmod(fits.find(first) + _which, fits.size())]
	var lies := Framing.askew(on.at.basis, to)
	var turns := _quarter
	if not to.has("shaft"):
		turns += _most_screws(k, to, lies)
	return {"at": Framing.meet(_hold, k, to, turns, lies)}


var _tried := []  ## what the last answer was for, and the answer

## The turn in which most of its holes meet others; the one it has by itself if that is as good.
func _most_screws(k: int, to: Dictionary, lies: Basis) -> int:
	var what := [_hold.kind, k, to.piece, to.at, frame.joints.size()]
	if _tried.is_empty() or _tried[0] != what:
		var best := [0, 0]
		for q in 4:
			var p := _hold.merged({"id": -1, "at": Framing.meet(_hold, k, to, q, lies)}, true)
			var n := Framing.joints_of(p, frame.pieces).size()
			if n > best[1]:
				best = [q, n]
		_tried = [what, best[0]]
	return _tried[1]


# ---- showing it

func _drop_hold() -> void:
	_hold = {}
	_spot = {}
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	_mark()
	if _hint:
		_hint.text = HINT


## Takes a piece on the mouse.
func _take(piece: Dictionary) -> void:
	var i := Framing.of(piece)
	if not piece.has("moved") and _hold.has("moved"):
		undo()
	if i.get("part", false) and frame.board == null:
		main.toast("Motors and batteries hang on the wires of a board. Put a board on the frame first: take one from the bench, look at the frame and press F.", 7.0)
		return
	if not piece.has("part") and not piece.has("board") and not piece.has("moved") and not piece.has("used") and not main.bank.has(piece.kind):
		main.toast("There is none in your drawers. The Parts Bin has them.")
		return
	if i.get("strap", false) and frame.pieces.is_empty():
		main.toast("It needs something to be strapped to. Start with a plate or a tube.")
		if piece.has("board"):
			_hand_back_later.call_deferred(piece.board)
		return
	_drop_hold()
	picked = 0
	_hold = piece
	_which = 0
	_quarter = 0
	_ghost = Node3D.new()
	frame.add_child(_ghost)
	if i.get("part", false):
		DriveParts.body(_ghost, piece.kind)
	elif piece.kind == "board":
		MeshKit.box(_ghost, i.size, MeshKit.mat(Color(0.93, 0.93, 0.9), 0.5), i.middle)
	elif piece.has("used"):
		FrameLook.piece(_ghost, piece)
	else:
		FrameLook.goods(_ghost, piece.kind)
	_ghost.visible = false
	_tell()
	_show_inspector()
	_aim()


func _tell() -> void:
	if _hold.is_empty():
		_hint.text = HINT
	elif Framing.of(_hold).get("strap", false) or _glue:
		_hint.text = "Click where it goes.      R  turn it      Esc  put it back"
	else:
		_hint.text = "Click a hole.      R  turn it      T  use another of its holes      G  glue it on anywhere      Esc  put it back"


func _toggle_glue() -> void:
	_glue = not _glue
	_tell()
	if _glue:
		main.toast("Glue: the piece in your hand sticks to any surface. G again for screws.", 4.0)


func _show_ghost(target: Dictionary) -> void:
	_ghost.visible = not _spot.is_empty()
	if _spot:
		_ghost.transform = _spot.at
		for n in _ghost.find_children("*", "GeometryInstance3D", true, false):
			n.transparency = 0.35
			n.material_overlay = MeshKit.mat(Color(1, 0.05, 0.02, 0.5), 0.8) if _spot.blocked else null
	_mark(target)


## A ring around the hole that is meant, or a box around the piece that is picked.
func _mark(hole := {}) -> void:
	if _ring:
		_ring.queue_free()
		_ring = null
	if frame == null:
		return
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.albedo_color = ORANGE
	glow.no_depth_test = true
	if hole.has("wide"):
		var t := TorusMesh.new()
		t.inner_radius = hole.wide * 0.8
		t.outer_radius = hole.wide * 1.25
		_ring = MeshKit.add(frame, t, glow, hole.at)
		if absf(hole.out.y) < 0.99:
			_ring.basis = Basis(Quaternion(Vector3.UP, hole.out))
	elif picked and _hold.is_empty() and frame.find(picked):
		var p := frame.find(picked)
		var half: Vector3 = Framing.of(p).size / 2 + Vector3.ONE * 0.0015
		var lines := ImmediateMesh.new()
		lines.surface_begin(Mesh.PRIMITIVE_LINES)
		for a in 3:
			for k in 4:
				var c := Vector3.ZERO
				c[(a + 1) % 3] = half[(a + 1) % 3] * (1 if k & 1 else -1)
				c[(a + 2) % 3] = half[(a + 2) % 3] * (1 if k & 2 else -1)
				for s in [-1, 1]:
					c[a] = half[a] * s
					lines.surface_add_vertex(c)
		lines.surface_end()
		_ring = MeshKit.add(frame, lines, glow)
		_ring.transform = p.at * Transform3D(Basis(), Framing.middle(p))


# ---- changes

func _remember() -> void:
	_past.append({"pieces": frame.pieces.duplicate(true), "joints": frame.joints.duplicate(true), "board": frame.board.to_save() if frame.board else {}, "bank": _all_goods(), "used": _all_used()})
	if _past.size() > 50:
		_past.pop_front()


## What of the drawers is on the frame and its board.
func _all_goods() -> Dictionary:
	var out := {}
	for p in frame.pieces:
		if p.kind != "board" and (not p.get("part", 0) or p.get("torn", false)) and not p.get("cut") and not p.has("used"):
			out[p.kind] = out.get(p.kind, 0) + 1
	if frame.board:
		for d in frame.board.parts:
			if not d.has("used"):
				out[Parts.drawer(d)] = out.get(Parts.drawer(d), 0) + 1
	return out


## And what of the crate is on them, by its number there.
func _all_used() -> Dictionary:
	var out := {}
	for p in frame.pieces + ([_hold] if _hold.has("moved") else []):
		if p.has("used") and (not p.get("part", 0) or p.get("torn", false)):
			out[int(p.used.uid)] = p.used.merged({"kind": p.kind})
	if frame.board:
		for d in frame.board.parts:
			if d.has("used"):
				out[int(d.used.uid)] = UsedBox.from_part(d, frame.board.looks.get(d.id, {}).get("level", 1.0) if d.kind in ["lipo", "batt9v"] else -1.0)
	return out


func undo() -> void:
	if _past.is_empty():
		return
	var to: Dictionary = _past.pop_back()
	var used := _all_used()
	if to.used.keys().any(func(uid): return not used.has(uid) and UsedBox.here.find(uid).is_empty()):
		main.toast("A used part of it isn't in the crate any more.")
		return
	var now := _all_goods()
	if _hold.has("moved") and _hold.kind != "board" and not _hold.has("part") and not _hold.has("used"):
		now[_hold.kind] = now.get(_hold.kind, 0) + 1  # still the player's, only not in its place
	_drop_hold()
	if frame.board and to.board.is_empty():  # it had just come onto the frame
		var b := frame.take_board()
		frame.pieces = to.pieces
		frame.joints = to.joints
		frame.rebuild()
		_hand_back_later(b)
		return
	frame.pieces = to.pieces
	frame.joints = to.joints
	if frame.board:
		frame.board.restore(to.board)
	for k in now.keys() + to.bank.keys():
		var n: int = now.get(k, 0) - to.bank.get(k, 0)
		if n > 0:
			main.bank.give(k, n)
		elif n < 0:
			main.bank.take(k, -n)
		now[k] = to.bank.get(k, 0)
	for uid in used:
		if not to.used.has(uid):
			UsedBox.here.add(used[uid])
	for uid in to.used:
		if not used.has(uid):
			UsedBox.here.take(uid)
	if not frame.find(picked):
		picked = 0
	frame.rebuild()
	Sounds.play("tap", frame.global_position)


## Puts the piece on the mouse where the ghost is.
func place() -> void:
	if _spot.is_empty():
		return
	if _spot.blocked:
		main.toast("Something is in the way there.", 3.0)
		return
	var p := _hold.duplicate()
	if not p.has("moved"):
		_remember()
	if p.has("board"):
		var on: int = _spot.on
		var b: ProtoBoard = p.board
		b.visible = true
		frame.mount(b, _spot.at, on)
		_drop_hold()
		frame.whole = {}
		frame.rebuild()
		Sounds.play("rip", frame.global_position, -16.0, 1.6)
		return
	var part: bool = Framing.of(p).get("part", false)
	var used := UsedBox.here.find(p.used.uid) if p.has("used") and not p.has("moved") else {}
	if part and not p.has("part"):
		p.part = DriveParts.wire_in(frame.board, p.kind, UsedBox.to_part(used) if used else {})
		if p.part <= 0:
			_past.pop_back()
			main.toast("There is no room for its pins on the board.")
			return
	elif part and frame.board.find(p.part).has("used"):
		p.used = frame.board.find(p.part).used.duplicate()
	if used:
		UsedBox.here.take(used.uid)
	elif not p.has("moved") and not _hold.has("part"):
		main.bank.take(p.kind)
	p.erase("moved")
	p.at = _spot.at
	var id := frame.add_piece(p)
	if _spot.has("on"):
		frame.hold(_spot.on, id, _spot.how, _spot.touch, _spot.out)
	Sounds.play("rip" if _spot.get("how", "") == "strap" else "click", frame.global_position, -12.0)
	_link_up()
	frame.whole = {}
	var more: Dictionary = {"kind": p.kind} if not part and not _hold.has("moved") and not used and main.bank.has(p.kind) else {}
	if used and not part:
		var next := ScrapParts.another(p.kind, used.get("model", ""))
		if next and next.get("model", "") == used.get("model", ""):
			more = {"kind": p.kind, "used": ScrapParts.used_of(next)}
	var again := [_which, _quarter]
	_drop_hold()
	if more:  # the next one of the same kind, held the same way
		frame.rebuild()
		_take(more)
		_which = again[0]
		_quarter = again[1]
		_aim()
	else:
		picked = id
		frame.rebuild()
		_mark()


## A knuckle or a hinge goes with the first servo, until the player says otherwise.
func _link_up() -> void:
	var servos := frame.pieces.filter(func(q): return Framing.PUSH.has(q.kind) and q.has("part"))
	for p in frame.pieces:
		if servos and Framing.of(p).has("turns") and not p.has("link") and not p.get("still", false):
			var free := servos.filter(func(s): return not frame.pieces.any(func(q): return q.get("link", {}).get("servo", 0) == s.id))
			p.link = {"servo": free[0].id if free and (Framing.of(p).has("wings") or Framing.of(p).has("swings")) else servos[0].id, "back": p.kind == "steer", "much": 0.42 if p.kind == "steer" else 0.6, "straight": 90.0}


func remove_picked() -> void:
	var p := frame.find(picked)
	if p.is_empty() or _hold:
		return
	_remember()
	if p.kind == "board":
		var b := frame.take_board()
		frame.rebuild()
		_past.clear()  # what the board has been through since can't be taken back here
		_hand_back_later(b)
		return
	frame.remove_piece(p.id)
	if p.get("part", 0) and not p.get("torn", false) and frame.board and frame.board.find(p.part):
		UsedBox.put_back(main.bank, frame.board, frame.board.find(p.part))
		frame.board.remove(p.part)
	elif p.get("cut"):
		main.toast("That goes in the bin.")
	else:
		ScrapParts.put_back(main.bank, p)
	_after_loss()


func _unmount(id: int) -> void:
	_remember()
	frame.remove_piece(id)
	_after_loss()


func _after_loss() -> void:
	picked = 0
	frame.whole = {}
	_mark()
	frame.rebuild()
	Sounds.play("tap", frame.global_position)


func move_picked() -> void:
	var p := frame.find(picked)
	if p.is_empty():
		return
	_remember()
	frame.remove_piece(p.id, false)
	frame.whole = {}
	picked = 0
	var hand := p.duplicate()
	hand.erase("at")
	hand.moved = true
	frame.rebuild()
	_take(hand)


func take_apart() -> void:
	_drop_hold()
	for p in frame.pieces:
		if p.kind != "board" and (not p.get("part", 0) or p.get("torn", false) or frame.board == null) and not p.get("cut"):
			ScrapParts.put_back(main.bank, p)
	var b: ProtoBoard = frame.take_board() if frame.board else null
	frame.pieces = []
	frame.joints = []
	_past.clear()
	Sounds.play("tap", frame.global_position)
	close()
	if b:
		_hand_back(b)


func share() -> void:
	var why := Shared.not_yet(frame)
	if why:
		main.toast(why, 8.0)
		return
	var f := frame
	close()
	if main.player.held == f:  # a new one is in the player's hands now
		Sharing.of(main).share_frame(f, func(): main._set_mode("walk"))
	else:
		Sharing.of(main).share_frame(f, func(): open(f))


## Builds one of ReadyMade out of what is in the drawers.
func build_ready(which: String) -> void:
	if frame.pieces:
		main.toast("Start a new frame for that, from the crate next to the bench.")
		return
	var need := ReadyMade.bill(which)
	var short: Dictionary = main.bank.short_of(need)
	if short:
		main.bank.want(short)
		main.toast("Still missing: %s. It is in your basket at the Parts Bin." % Goods.list(short), 9.0)
		return
	for k in need:
		main.bank.take(k, need[k])
	ReadyMade.build(frame, main.add_board(ReadyMade.plan(which).size), which)
	_past.clear()
	_dist = maxf(0.7, frame.bounds().size.length() * 1.1)
	_place_cam()
	Sounds.play("click", frame.global_position)


func _process(_delta: float) -> void:
	if frame and _live and is_instance_valid(_live):
		var p := frame.find(picked)
		if p and frame.board and frame.board.looks.has(p.get("part", 0)):
			_live.text = DriveParts.words(frame.board, frame.board.find(p.part), frame.board.looks[p.part])
