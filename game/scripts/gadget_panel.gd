class_name GadgetPanel
extends Control
## Working on an old appliance: a view from above, tools at the bottom, the crate of used parts on the
## left and what there is to know on the right.

signal done

const TOOLS := [
	["hand", "Hand", "Lift the lid off, pull plugs, take out what isn't held by anything"],
	["driver", "Screwdriver", "Hold it on a screw until the screw is out"],
	["iron", "Soldering iron", "Hold it on a part until the solder melts and it comes off, or on an empty place to solder one in"],
	["meter", "Multimeter", "Click a part to measure at its pins. The black probe is on ground. Volts while it is switched on, ohms while it is off"],
]
const TAKES := {"driver": 0.4, "iron": 0.9}  ## seconds a tool has to be held

var main: Node
var gadget: Gadget
var tool := "hand"
var cam := Camera3D.new()
var list := UsedList.new()

var _light := OmniLight3D.new()
var _tools := {}
var _info: VBoxContainer
var _tip := Label.new()
var _ring := Control.new()
var _over := {}  ## the thing under the mouse
var _on := {}  ## the thing the tool is being held on
var _since := 0.0
var _yaw := 0.0
var _pitch := 1.2
var _dist := 0.5
var _pan := Vector3.ZERO
var _sure := false  ## asked whether the rest may go
var _measured := ""  ## the bit whose pins the multimeter reads
var _mark := MeshInstance3D.new()


func _ready() -> void:
	theme = Ui.theme()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	visible = false
	cam.fov = 32.0
	cam.near = 0.01
	cam.cull_mask = Player.SELF_HIDDEN
	_light.light_energy = 0.35
	_light.light_specular = 0.0
	_light.omni_range = 2.5
	_light.position = Vector3(0.12, 0.10, 0)
	cam.add_child(_light)
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glow.albedo_color = Color(1.0, 0.75, 0.3, 0.28)
	glow.no_depth_test = true
	_mark.mesh = BoxMesh.new()
	_mark.material_override = glow
	_mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var left := Ui.panel(self, PRESET_LEFT_WIDE)
	list.size_flags_vertical = SIZE_EXPAND_FILL
	left.add_child(list)
	_info = Ui.panel(self, PRESET_TOP_RIGHT)
	_info.custom_minimum_size.x = 280
	var row := HBoxContainer.new()
	Ui.panel(self, PRESET_CENTER_BOTTOM).add_child(row)
	for i in TOOLS.size():
		var b := Ui.button(row, "%d  %s" % [i + 1, TOOLS[i][1]], pick_tool.bind(TOOLS[i][0]), TOOLS[i][2])
		b.toggle_mode = true
		_tools[TOOLS[i][0]] = b
	Ui.button(row, "Esc  Done", close)
	_ring.mouse_filter = MOUSE_FILTER_IGNORE
	_ring.draw.connect(_draw_ring)
	add_child(_ring)
	_tip.add_theme_stylebox_override("normal", Ui.box(Color(0.04, 0.05, 0.06, 0.92), 5, Ui.LINE, Vector2(8, 4)))
	_tip.add_theme_font_size_override("font_size", 14)
	_tip.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_tip)


## The camera and the marker belong to no scene while nothing is open, so nothing else frees them.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		for n in [cam, _mark]:
			if is_instance_valid(n) and n.get_parent() == null:
				n.free()


func open(g: Gadget) -> void:
	gadget = g
	g.put_down(g.global_position, g.global_rotation.y)  # upright, if it was dropped
	g.work_on(true)
	g.add_child(cam)
	g.add_child(_mark)
	_yaw = 0.0
	_pitch = 1.2
	_pan = Vector3.ZERO
	_dist = _far_enough()
	_measured = ""
	_place_cam()
	cam.make_current()
	visible = true
	list.refresh()
	pick_tool("driver" if g.state.lid and g.screws_left() else "hand")


func close() -> void:
	if gadget == null:
		return
	_let_go()
	gadget.remove_child(cam)
	gadget.remove_child(_mark)
	gadget.work_on(false)
	gadget = null
	visible = false
	done.emit()


func pick_tool(t: String) -> void:
	tool = t
	_let_go()
	for k in _tools:
		_tools[k].set_pressed_no_signal(k == t)
	_show_info()


# ---- what one sees

## From how far away the whole thing fits between the panels.
func _far_enough() -> float:
	var view := get_viewport_rect().size
	var tall := 2.0 * tan(deg_to_rad(cam.fov / 2))  # what one sees from a metre away
	return maxf(maxf(gadget.size.x * 1.12 / (tall * maxf(view.x - 690.0, 300.0) / view.y), gadget.size.z * 1.12 / (tall * maxf(view.y - 170.0, 300.0) / view.y)) + gadget.size.y, 0.24)


func _place_cam() -> void:
	cam.near = maxf(_dist - gadget.size.length() * 0.75, 0.01)  # what stands next to it isn't in the way
	var from := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, -_pitch) * Vector3(0, 0, _dist)
	cam.position = Vector3(0, gadget.size.y * 0.6, 0) + _pan + from
	cam.look_at_from_position(gadget.to_global(cam.position), gadget.to_global(Vector3(0, gadget.size.y * 0.6, 0) + _pan), gadget.global_basis * (Basis(Vector3.UP, _yaw) * Vector3.FORWARD))


func _show_info() -> void:
	PageKit.clear(_info)
	if gadget == null:
		return
	var g := gadget.state
	var spec: Dictionary = Gadgets.MODELS[g.model]
	Ui.label(_info, spec.name, 20)
	Ui.label(_info, "%s, %s old" % [Gadgets.sentence(spec.what), Ui.count(g.age, "year")], 14, Ui.DIM)
	Ui.wrapped(_info, spec.about, 280)
	Ui.wrapped(_info, _next(), 280, 15, Ui.ACCENT)
	Ui.button(_info, "Switch it off" if gadget.on else "Switch it on", switch_on, "Tries what it still does")
	for s in gadget.now.get("says", []):
		Ui.wrapped(_info, s, 280, 15, Ui.INK)
	if tool == "meter" and not g.lid:
		_show_meter()
	if g.lid and gadget.on and gadget.now.runs and Scrap.USES.has(g.model):
		Ui.button(_info, "Use it as a computer", use_it, "It takes its place among your computers. To open it again, pick it up and press F")
	if g.model == "pc" and gadget.on and gadget.now.runs:
		Ui.wrapped(_info, OwnPcs.sentence(g), 280, 15, Ui.GOOD)
	if not g.lid:
		Ui.button(_info, "Put the lid back on", close_lid)
		Ui.button(_info, "Saw up the case", saw_up, "Gives %s, with holes to build with" % ScrapParts.gives(g.model))
		Ui.button(_info, "Throw the rest away" if not _sure else "Yes, away with it", throw_away)
		if _sure:
			Ui.wrapped(_info, "%s still in there that you could take." % Ui.count(gadget.left(), "thing is", "things are"), 280, 14, Ui.BAD)


## What to do next, in a sentence.
func _next() -> String:
	if gadget.state.lid and gadget.on and gadget.now.runs:
		return "It works. Leave it on and stand a screen next to it, or sell it in the small ads." if gadget.state.model == "pc" else "It works. Keep it, or sell it in the small ads."
	if gadget.state.lid:
		var n := gadget.screws_left()
		return "%s its lid. Take the screwdriver and hold it on %s." % ["One screw holds" if n == 1 else "%d screws hold" % n, "it" if n == 1 else "each of them"] if n else "The lid is free. Lift it off by hand."
	if gadget.left() == 0:
		return "It is empty. Its case is good for something, though: sawn up it gives %s, to build with on a frame." % ScrapParts.gives(gadget.state.model)
	if tool == "meter":
		return "Click a part to see what reaches its pins. Follow the current from the battery on, until it stops."
	return "Pull, unscrew and unsolder what you like. It goes into the crate of used parts, on the left."


func switch_on() -> void:
	gadget.switch(not gadget.on)
	Sounds.play("click", gadget.global_position, -10.0)
	_show_info()


## What the multimeter reads at the part that was clicked last.
func _show_meter() -> void:
	if _measured == "":
		return
	Ui.label(_info, Gadgets.bit_title(gadget.state, _measured), 16)
	var rows := Repair.measure(gadget.state, _measured, gadget.on)
	if rows.is_empty():
		Ui.wrapped(_info, "Its plug is out." if gadget.state.bits[_measured].loose else "The probes find nothing to measure on it.", 280)
		return
	Ui.wrapped(_info, "Volts against ground%s:" % (", while you press it" if gadget.on and Gadgets.MODELS[gadget.state.model].bits[_measured].kind == "button" else "") if gadget.on else "Ohms to ground, switched off:", 280)
	for r in rows:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Ui.box(Color(0.66, 0.72, 0.62), 4, Color(0.3, 0.33, 0.28), Vector2(10, 1)))
		_info.add_child(p)
		var row := HBoxContainer.new()
		p.add_child(row)
		Ui.label(row, r[0], 15, Color(0.08, 0.1, 0.07)).size_flags_horizontal = SIZE_EXPAND_FILL
		Ui.label(row, r[1], 17, Color(0.08, 0.1, 0.07)).add_theme_font_override("font", Ui.mono())
	var hint := Repair.expect(Gadgets.MODELS[gadget.state.model].bits[_measured].kind, gadget.on)
	if hint:
		Ui.wrapped(_info, hint, 280, 14, Ui.ACCENT)


func close_lid() -> void:
	gadget.close_lid()
	Sounds.play("click", gadget.global_position, -8.0, 0.6)
	_changed()


func use_it() -> void:
	var g := gadget
	close()
	Scrap.it.make_computer(g)


## An empty case becomes plates and wheels, which go into the crate.
func saw_up() -> void:
	if gadget.left() > 0:
		main.toast("%s still in it. Take everything out before you saw." % Ui.count(gadget.left(), "thing is", "things are"), 5.0)
		return
	var g := gadget
	var words := ScrapParts.gives(g.state.model)
	ScrapParts.saw(g.state)
	close()
	Scrap.it.remove(g)
	Sounds.play("rip", main.player.global_position, -8.0, 0.5)
	main.toast("Sawn up and drilled: %s. All of it lies in the crate of used parts, and the frame editor offers it from there." % words, 9.0)


func throw_away() -> void:
	if gadget.left() > 0 and not _sure:
		_sure = true
		_show_info()
		return
	var g := gadget
	close()
	Scrap.it.remove(g)
	Sounds.play("rip", main.player.global_position, -8.0, 0.7)


func _process(delta: float) -> void:
	if gadget == null:
		return
	if _on:
		_since += delta
		if tool == "driver" and is_instance_valid(_on.node):
			_on.node.rotate_y(-delta * 14.0)
			_on.node.position.y += delta * 0.006
		if _since >= TAKES[tool]:
			var t := _on
			_let_go()
			_finish(t)
	_ring.queue_redraw()


func _draw_ring() -> void:
	if _on:
		_ring.draw_arc(get_local_mouse_position(), 20.0, -PI / 2, -PI / 2 + TAU * clampf(_since / TAKES[tool], 0.02, 1.0), 40, Ui.ACCENT, 4.0, true)


## What a thing is and what holds it, for the tip next to the mouse.
func _words(t: Dictionary) -> String:
	match t.what:
		"lid":
			return "Lid" + (", held by %s" % Ui.count(gadget.screws_left(), "screw") if gadget.screws_left() else "")
		"screw":
			return "Screw"
		"place":
			return "Empty: " + Gadgets.bit_title(gadget.state, t.ref)
		"plug":
			var name_ := Gadgets.bit_title(gadget.state, t.ref)
			return "%s of %s" % ["Loose plug" if gadget.state.bits[t.ref].loose else "Plug", name_]
	var held := Gadgets.held_by(gadget.state, t.ref)
	return Gadgets.bit_title(gadget.state, t.ref) + {"under": ", behind something else", "screws": ", screwed down", "solder": ", soldered", "": ", there for good"}.get(held, "")


# ---- working on it

func _hover(at: Vector2) -> void:
	_over = gadget.pick(cam.project_ray_origin(at), cam.project_ray_normal(at))
	_mark.visible = not _over.is_empty() and _over.what != "lid"
	if _mark.visible:
		_mark.mesh.size = _over.box.size + Vector3.ONE * 0.0008
		_mark.position = _over.box.get_center()
	_tip.visible = not _over.is_empty()
	if _over:
		_tip.text = _words(_over)
		_tip.reset_size()
		_tip.position = (at + Vector2(18, 20)).clamp(Vector2.ZERO, size - _tip.size)


func _gui_input(e: InputEvent) -> void:
	if gadget == null:
		return
	if e is InputEventMouseMotion:
		if e.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_yaw -= e.relative.x * 0.005
			_pitch = clampf(_pitch + e.relative.y * 0.005, 0.35, 1.5)
			_place_cam()
		elif e.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			_shift(Basis(Vector3.UP, _yaw) * Vector3(-e.relative.x, 0, -e.relative.y) * _dist * 0.0007)
		_hover(e.position)
		if _on and (_over.is_empty() or _over.what != _on.what or _over.ref != _on.ref or _over.i != _on.i):
			_let_go()
	elif e is InputEventMouseButton:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN] and e.pressed:
			var was := _dist
			_dist = clampf(_dist * (0.88 if e.button_index == MOUSE_BUTTON_WHEEL_UP else 1.14), 0.12, maxf(_far_enough() * 1.2, 0.5))
			# Closer means closer to what the mouse points at.
			var to := _ground(e.position)
			if to.is_finite() and _dist < was:
				_shift((to - _pan) * Vector3(1, 0, 1) * (1.0 - _dist / was))
			_place_cam()
			_hover(e.position)
		elif e.button_index == MOUSE_BUTTON_LEFT:
			if e.pressed:
				_hover(e.position)
				if _over:
					use_on(_over)
			else:
				_let_go()


func _ground(at: Vector2) -> Vector3:
	var hit: Variant = Plane(Vector3.UP, gadget.global_position.y + gadget.size.y * 0.6).intersects_ray(cam.project_ray_origin(at), cam.project_ray_normal(at))
	return gadget.to_local(hit) if hit != null else Vector3.INF


func _shift(by: Vector3) -> void:
	var most := Vector3(gadget.size.x, 0, gadget.size.z) * 0.6
	_pan = (_pan + by).clamp(-most, most)
	_place_cam()


func _unhandled_key_input(e: InputEvent) -> void:
	if not visible or not e.pressed or e.echo:
		return
	match e.physical_keycode:
		KEY_ESCAPE:
			close()
		KEY_1, KEY_2, KEY_3, KEY_4:
			pick_tool(TOOLS[e.physical_keycode - KEY_1][0])
		_:
			return
	get_viewport().set_input_as_handled()


func _let_go() -> void:
	if _on and tool == "driver" and gadget:
		gadget.rebuild()  # a screw that was turned halfway goes back in
	_on = {}
	_since = 0.0


## Puts the tool to a thing.
func use_on(t: Dictionary) -> void:
	if tool == "meter":
		if t.what in ["bit", "plug"]:
			_measured = t.ref
			Sounds.play("tap", gadget.global_position, -16.0, 1.6)
			_show_info()
		return
	if t.what == "place":
		var soldered: bool = Gadgets.MODELS[gadget.state.model].bits[t.ref].by == "solder"
		if _choice(t.ref).is_empty():
			main.toast(_none(t.ref), 6.0)
		elif soldered and tool != "iron":
			main.toast("It gets soldered in. Take the iron: press 3.")
		elif not soldered and tool != "hand":
			main.toast("That goes in by hand: press 1.")
		elif soldered:
			_hold(t, "sizzle", randf_range(0.9, 1.1))
		else:
			put_in(t.ref)
		return
	var held := Gadgets.held_by(gadget.state, t.ref) if t.what == "bit" else ""
	match tool:
		"driver":
			if t.what == "screw":
				_hold(t, "click", 0.8)
			else:
				main.toast("The screwdriver is for screws.", 3.0)
		"iron":
			if t.what == "bit" and held == "solder":
				_hold(t, "sizzle", randf_range(0.9, 1.1))
			elif t.what == "bit" and held == "under":
				main.toast(_blocked(t.ref))
			elif t.what == "bit" and held == "":
				main.toast("Hundreds of pins, put there by a machine. That one stays." if Gadgets.MODELS[gadget.state.model].bits[t.ref].kind == "brain" else "It is sealed and tuned. That one stays.")
			else:
				main.toast("That isn't soldered.", 3.0)
		"hand":
			match t.what:
				"screw":
					main.toast("That takes the screwdriver: press 2.")
				"lid":
					if gadget.screws_left():
						main.toast("%s it. Take the screwdriver: press 2." % ("One screw still holds" if gadget.screws_left() == 1 else "%d screws still hold" % gadget.screws_left()))
					else:
						gadget.lift_lid()
						Sounds.play("pop", gadget.global_position, -12.0, 0.7)
						_changed()
				"plug":
					var there := gadget.replug(t.ref)
					Sounds.play("click", gadget.global_position, -8.0, 0.7 if there else 1.1)
					main.toast("The plug is in." if there else "Unplugged. Click it again to put it back, or take out what hangs on it.", 4.0)
					_changed()
				"bit":
					match held:
						"plug", "clip":
							take(t.ref)
						"solder":
							main.toast("It is soldered on. Take the iron: press 3.")
						"screws":
							main.toast("%s it down. Take the screwdriver: press 2." % ("One screw holds" if gadget.screws_left(t.ref) == 1 else "%d screws hold" % gadget.screws_left(t.ref)))
						"under":
							main.toast(_blocked(t.ref))
						_:
							main.toast("That one stays where it is.", 3.0)


func _blocked(ref: String) -> String:
	return "%s is in the way. Take that out first." % Gadgets.bit_title(gadget.state, Gadgets.on_top(gadget.state, ref)[0])


func _hold(t: Dictionary, sound: String, pitch: float) -> void:
	_on = t
	_since = 0.0
	Sounds.play(sound, gadget.global_position, -14.0, pitch)


func _finish(t: Dictionary) -> void:
	if t.what == "screw":
		gadget.unscrew(t.ref, t.i)
		Sounds.play("tap", gadget.global_position, -12.0, 1.8)
		if t.ref == "" and gadget.screws_left() == 0:
			main.toast("That was the last one. Now lift the lid off by hand: press 1.", 4.0)
		_changed()
	elif t.what == "place":
		put_in(t.ref)
	else:
		take(t.ref)


func _choice(ref: String) -> Dictionary:
	return Repair.choose(gadget.state.model, ref, UsedBox.here.find(list.picked) if list.chosen else {}, main.bank)


func _none(ref: String) -> String:
	var b: Dictionary = Gadgets.MODELS[gadget.state.model].bits[ref]
	return "You have no %s. %s" % [Gadgets.bit_title(gadget.state, ref).get_slice(", ", 1), "Another old thing may have one, or the flea market." if Gadgets.PIECES.has(b.kind) else "The Parts Bin sells them."]


## Puts the part that is picked in the crate into an empty place, or a new one from the drawers.
func put_in(ref: String) -> void:
	var item := _choice(ref)
	if item.has("new"):
		main.bank.take(item.kind)
		item.erase("new")
	else:
		UsedBox.here.take(item.uid)
	gadget.put_in(ref, item)
	Sounds.play("click", gadget.global_position, -10.0, 0.8)
	main.toast("%s is in, %s." % [Gadgets.bit_title(gadget.state, ref), "new from the drawers" if item.age == 0 else UsedBox.story(item)], 4.0)
	_changed()


## Takes a bit out and puts it into the crate.
func take(ref: String) -> void:
	var item := UsedBox.here.add(gadget.take_out(ref))
	Sounds.play("tap", gadget.global_position, -10.0, 1.3)
	list.pick(item.uid, false)
	_changed()


func _changed() -> void:
	_sure = false
	if _measured and not gadget.state.bits[_measured].in:
		_measured = ""
	_over = {}
	_mark.visible = false
	_tip.visible = false
	_show_info()
