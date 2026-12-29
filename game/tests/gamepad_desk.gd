extends "res://tests/gamepad.gd"
## At the laptop and the workbenches with a controller that isn't there. HH_PART picks laptop, sketch, bench, whole, frame, shapes or desk_look.


func parts() -> Array:
	return ["laptop", "sketch", "bench", "whole", "frame", "shapes", "desk_look"]


func steps() -> void:
	if DisplayServer.get_name() == "headless":  # there the window is a tiny square. The picture should be as wide as a real one
		root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_IGNORE
	await super()


# ---- helpers

## A control on the laptop, or a point of it, as a point of the screen.
func seen(c: Control, at := Vector2.INF) -> Vector2:
	return pad.pointer._on_screen(c.get_global_transform() * (c.size / 2 if at == Vector2.INF else at))


func click_on(c: Control, at := Vector2.INF) -> void:
	await point_to(seen(c, at))
	await pad_tap(JOY_BUTTON_A)
	await frames(4)


func sit_down() -> void:
	main.laptop.put_down(Vector3(-0.72, World.BENCH_TOP, -2.52), 0.0)
	await wait(0.2)
	main.open_laptop()
	await pad_tap(JOY_BUTTON_DPAD_UP)
	await frames(5)


func covers_nothing() -> void:
	var line := pad.pointer._help.get_global_rect()
	var under := pad.pointer._targets().filter(func(t): return t.box.size.y < 70.0 and t.box.intersects(line))
	check(pad.pointer._help.visible and under.is_empty(), "the line with the buttons covers none of what can be clicked: %s, %s" % [line, under.map(func(t): return t.get("control"))])


## Goes to a key of the keyboard on the screen with the D-pad, as thumbs do, and types it.
func key_by_pad(says: String) -> bool:
	for i in 30:
		var box := pad.keys.box_of(says)
		if box.has_point(pad.pointer.at):
			await pad_tap(JOY_BUTTON_A)
			return true
		var to := box.get_center() - pad.pointer.at
		var way := JOY_BUTTON_DPAD_DOWN if to.y > box.size.y / 2 else JOY_BUTTON_DPAD_UP
		if absf(to.y) <= box.size.y / 2:
			way = JOY_BUTTON_DPAD_RIGHT if to.x > 0 else JOY_BUTTON_DPAD_LEFT
		await pad_tap(way)
	print("  didn't get to the key %s" % says)
	return false


# ---- the parts

func laptop() -> void:
	await sit_down()
	var desk: Desk = main.laptop.desk
	await until(func(): return pad.pointer._help.visible, 1.5)
	covers_nothing()
	check(pad.where == "point" and pad.pointer.there and pad.pointer._help.visible, "at the laptop there is a pointer: " + pad.pointer._help.text)
	await click_on(desk._buttons["Sketchbook"])
	check(desk.ide.is_visible_in_tree(), "the stick and A open the Sketchbook")
	# The D-pad: down to the taskbar and along it.
	var names := []
	for i in 3:
		await pad_tap(JOY_BUTTON_DPAD_RIGHT)
		for n in desk._buttons:
			if desk._buttons[n].is_visible_in_tree() and Rect2(seen(desk._buttons[n], Vector2.ZERO), Vector2.ZERO).expand(seen(desk._buttons[n], desk._buttons[n].size)).has_point(pad.pointer.at):
				names.append(n)
	check(names == ["Circuits", "Browser", "Data"], "the D-pad goes along the taskbar: %s" % [names])
	await pad_tap(JOY_BUTTON_A)
	check(desk.data.is_visible_in_tree(), "and A opens what is there")
	# A page that scrolls.
	desk.show_app("Manual")
	await frames(4)
	var all := desk.manual.find_children("*", "ScrollContainer", true, false) + desk.manual.find_children("*", "RichTextLabel", true, false)
	var long: Control
	for c in all:
		var bar: VScrollBar = c.get_v_scroll_bar()
		if c.is_visible_in_tree() and bar.max_value > bar.page + 50 and (long == null or c.size.x > long.size.x):
			long = c
	if long:
		await point_to(seen(long))
		pad_right(Vector2(0, 0.8))
		await wait(0.8)
		await pad_rest()
		check(long.get_v_scroll_bar().value > 20, "the right stick scrolls: %d" % long.get_v_scroll_bar().value)
	else:
		check(false, "something to scroll in the manual")
	# A row of a list far down comes into view.
	desk.show_app("Sketchbook")
	await frames(4)
	var files: ItemList = desk.ide._files
	await point_to(seen(files, Vector2(60, 30)))
	pad_button(JOY_BUTTON_DPAD_DOWN)
	await wait(2.5)
	pad_button(JOY_BUTTON_DPAD_DOWN, false)
	await frames(4)
	var far := files.get_v_scroll_bar().value
	await pad_tap(JOY_BUTTON_A)
	var chosen: Array = files.get_selected_items()
	check(chosen.size() == 1 and chosen[0] > 8 and desk.ide.sketch != "", "held down it goes through the list: row %s, scrolled %d, sketch %s" % [chosen, far, desk.ide.sketch])
	# B: back.
	await pad_tap(JOY_BUTTON_B)
	check(main.mode == "walk" and not pad.pointer.there, "B leaves the laptop, and the pointer is gone")


## A small sketch, written with nothing but the controller.
func sketch() -> void:
	await sit_down()
	var ide: AppIde = main.laptop.desk.ide
	await click_on(main.laptop.desk._buttons["Sketchbook"])
	ide.new_sketch()
	await frames(4)
	var name_ := ide.sketch
	ide._code.text = ""
	await click_on(ide._code, Vector2(200, 60))
	check(pad.keys.open, "a click into the sketch opens the keyboard")
	await shot("gamepad_keyboard")
	await point_to(pad.keys.box_of("void").get_center())
	await pad_tap(JOY_BUTTON_A)
	for k in ["s", "e", "t", "u", "p", "(", ")"]:
		await key_by_pad(k)
	await pad_tap(JOY_BUTTON_Y)
	await key_by_pad("{")
	pad_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await frames(3)
	pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await frames(3)
	check(ide._code.get_line_count() >= 2 and ide._code.get_line(0) == "void setup() {", "typed with the D-pad and A, Y for a space, RT for a new line: %s" % [ide._code.text.split("\n")])
	await key_by_pad("pinMode(")
	await key_by_pad("8")
	await key_by_pad(",")
	pad_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await frames(3)
	pad_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await frames(3)
	await key_by_pad("X" if pad.keys.box_of("X") != Rect2() else "x")
	check("8,X" in ide._code.text, "LT is Shift for one letter")
	await pad_tap(JOY_BUTTON_X)
	check("8," in ide._code.text and not "8,X" in ide._code.text, "X takes it back")
	await key_by_pad("OUTPUT")
	# The code editor puts a closing bracket there itself, and typing one goes over it.
	await key_by_pad(")")
	await key_by_pad(";")
	check("pinMode(8,OUTPUT);" in ide._code.text.replace(" ", ""), "whole words at once: " + ide._code.get_line(1))
	# Ctrl and S.
	await key_by_pad("Ctrl")
	await key_by_pad("s")
	await frames(4)
	var saved := FileAccess.get_file_as_string(ide._path(name_))
	check("OUTPUT" in saved and saved == ide._code.text, "Ctrl and S save the sketch")
	# The keyboard makes way when the line would be behind it.
	var sheet: Control = pad.keys._sheet
	check(sheet.position.y > 400, "the keyboard is at the bottom")
	ide._code.text = "\n".repeat(60)
	ide._code.set_caret_line(ide._code.get_first_visible_line() + 28)
	await frames(6)
	check(sheet.position.y < 100, "and at the top when the line would be behind it")
	# The real keyboard at any time.
	ide._code.text = ""
	ide._code.grab_focus()
	await frames(3)
	type_text("abc")
	await frames(4)
	check(ide._code.text == "abc" and not pad.keys.open and not Gamepad.on, "the real keyboard types too, and the other one goes away")
	pad_left(Vector2(0.6, 0))
	await wait(0.1)
	await pad_rest()
	await pad_tap(JOY_BUTTON_START)
	check(pad.keys.open, "Menu brings it back")
	await pad_tap(JOY_BUTTON_B)
	check(not pad.keys.open and main.mode == "laptop", "B only closes the keyboard")
	# A list that drops down.
	await click_on(main.laptop.desk._buttons["Circuits"])
	await click_on(main.laptop.desk._buttons["Sketchbook"])
	ide.refresh_ports()
	await frames(3)
	if ide._ports.item_count > 1:
		await click_on(ide._ports)
		check(main.laptop.list_open(), "a click opens the list of boards")
		await pad_tap(JOY_BUTTON_DPAD_DOWN)
		await pad_tap(JOY_BUTTON_A)
		await frames(3)
		check(not main.laptop.list_open(), "D-pad and A choose from it")
	await pad_tap(JOY_BUTTON_B)
	check(main.mode == "walk", "and then leaves")


## A project from the empty board to the LED that shines, with nothing but the controller.
func whole() -> void:
	main.bank.free_parts = true
	var b: ProtoBoard = main.boards[0]
	b.put_down(World.BENCH_AT + Vector3(0.02, World.BENCH_TOP + 0.003, 0.12), 0.0)
	await start_at(Vector3(0.02, 0.02, -1.2))
	face(b.global_position)
	await wait(0.3)
	await pad_tap(JOY_BUTTON_X)
	await need(main.mode == "bench", "X opens the board at the bench")
	var ed: BoardEditor = main._editor
	for what in [["esp32c3", [Vector2i(0, 6)]], ["resistor", [Vector2i(3, 4), Vector2i(10, 4)]], ["led", [Vector2i(10, 5), Vector2i(11, 5)]],
			["2  Wire", [Vector2i(1, 4), Vector2i(11, 4)]], ["5  Cable", [Vector2i(0, 6)]]]:
		var says: String = Parts.INFO[what[0]].name if Parts.INFO.has(what[0]) else what[0]
		var it: Button = null
		for x in ed.find_children("*", "Button", true, false):
			if it == null and x.text.begins_with(says) and x.is_visible_in_tree():
				it = x
		await need(it != null, "there is a button for %s" % what[0])
		pad.pointer._bring_up(it, -1)
		await frames(3)
		await point_at(it)
		await pad_tap(JOY_BUTTON_A)
		for h in what[1]:
			await point_to(ed.cam.unproject_position(b.to_global(b.hole_pos(h.x, h.y))), 2.5)
			await pad_tap(JOY_BUTTON_A)
	await need(b.parts.size() == 3 and b.wires.size() == 1 and b.cables.size() == 1, "a chip, a resistor, an LED, a wire and the cable (%d, %d, %d)" % [b.parts.size(), b.wires.size(), b.cables.size()])
	for i in 4:
		if main.mode == "bench":
			await pad_tap(JOY_BUTTON_B)
	face(main.laptop.global_position + Vector3(0, 0.12, -0.05))
	await wait(0.3)
	await pad_tap(JOY_BUTTON_X)
	await need(main.mode == "laptop", "B leaves it, and X opens the laptop")
	var ide: AppIde = main.laptop.desk.ide
	await click_on(main.laptop.desk._buttons["Sketchbook"])
	ide.new_sketch()
	await frames(4)
	ide._code.text = ""
	await click_on(ide._code, Vector2(200, 60))
	var led: Dictionary = b.parts.filter(func(d): return d.kind == "led")[0]
	for k in ["void", "s", "e", "t", "u", "p", "(", ")", "{", "pinMode(", "4", ",", "OUTPUT", ")", ";", "digitalWrite(", "4", ",", "HIGH", ")", ";", "}",
			"void", "l", "o", "o", "p", "(", ")", "{", "}"]:
		if not await key_by_pad(k):
			break
	print("  ", ide._code.text.c_escape())
	await pad_tap(JOY_BUTTON_B)
	check(not pad.keys.open and main.mode == "laptop", "B puts the keyboard away")
	await click_on(ide._upload)
	check(ide.busy, "a click on Upload starts it")
	await until(func(): return not ide.busy, 120.0)
	check(await until(func(): return b.looks[led.id].level > 0.2, 15.0), "and the LED shines, with a sketch written by thumb")


func bench() -> void:
	main.bank.free_parts = true
	var b: ProtoBoard = main.boards[0]
	b.put_down(World.BENCH_AT + Vector3(0.02, World.BENCH_TOP + 0.003, 0.12), 0.0)
	await start_at(Vector3(0.02, 0.02, -1.2))
	face(b.global_position)
	await wait(0.3)
	await pad_tap(JOY_BUTTON_X)
	await need(main.mode == "bench", "X opens the board at the bench")
	var ed: BoardEditor = main._editor
	check("RB" in ed.atr("R  turn") and "Y takes it off" in ed.atr("Del takes it off") + ed.atr("Y takes it off"), "its hints name the buttons")
	await until(func(): return pad.pointer._help.visible, 1.5)
	covers_nothing()
	var led := button(ed, "LED")
	if led == null:
		for x in ed.find_children("*", "Button", true, false):
			if x.text.begins_with("LED") and x.is_visible_in_tree():
				led = x
				break
	await need(led != null, "there is an LED in the list")
	(led.get_parent() as Control).get_parent()
	pad.pointer._bring_up(led, -1)
	await frames(3)
	await point_at(led)
	await pad_tap(JOY_BUTTON_A)
	await frames(3)
	var had := b.parts.size()
	for c in [20, 21]:
		await point_to(ed.cam.unproject_position(b.to_global(b.hole_pos(c, 3))), 2.5)
		await pad_tap(JOY_BUTTON_A)
	check(b.parts.size() == had + 1 and b.parts[-1].kind.begins_with("led"), "the pointer puts an LED into two holes")
	await pad_tap(JOY_BUTTON_B)
	await pad_tap(JOY_BUTTON_LEFT_SHOULDER)
	check(b.parts.size() == had, "LB takes it back")
	await pad_tap(JOY_BUTTON_BACK)
	check(b.parts.size() == had + 1, "View does it again")
	# Looking around.
	await point_to(ed.cam.unproject_position(b.to_global(b.hole_pos(20, 3))), 4.0)
	var yaw := ed._yaw
	var dist := ed._dist
	pad_right(Vector2(1, 0))
	await wait(0.4)
	await pad_rest()
	check(absf(ed._yaw - yaw) > 0.3, "the right stick turns the board: %.0f degrees" % rad_to_deg(ed._yaw - yaw))
	pad_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await wait(0.5)
	await pad_rest()
	check(ed._dist < dist * 0.8, "RT comes closer: %.2f and %.2f m" % [dist, ed._dist])
	var pan := ed._pan
	pad_button(JOY_BUTTON_RIGHT_STICK)
	pad_right(Vector2(1, 0))
	await wait(0.3)
	await pad_rest()
	pad_button(JOY_BUTTON_RIGHT_STICK, false)
	check(ed._pan.distance_to(pan) > 0.005, "pressed, it moves it along")
	await shot("gamepad_bench")
	# Measuring: the right stick must not take the probes away.
	ed._pick_tool("meter")
	await frames(2)
	yaw = ed._yaw
	pad_right(Vector2(-1, 0))
	await wait(0.3)
	await pad_rest()
	check(absf(ed._yaw - yaw) > 0.2, "with the meter in hand it turns too")
	await pad_tap(JOY_BUTTON_B)
	await pad_tap(JOY_BUTTON_B)
	await pad_tap(JOY_BUTTON_B)
	check(main.mode == "walk", "B leads out")


func frame() -> void:
	main.bank.free_parts = true
	var v := Vehicles.of(main)
	var f := v.make("RC car")
	f.put_down(Vector3(0, 0, 0.6), 0.0)
	await wait(0.5)
	await start_at(Vector3(0, 0.02, 1.7))
	face(f.global_position)
	await wait(0.3)
	await pad_tap(JOY_BUTTON_X)
	var ed: FrameEditor
	for c in root.find_children("*", "Control", true, false):
		if c is FrameEditor:
			ed = c
	await need(main.mode == "frame" and ed != null, "X works on the car")
	await point_to(Vector2(800, 420))
	var yaw := ed._yaw
	pad_right(Vector2(-1, 0))
	await wait(0.4)
	await pad_rest()
	check(absf(ed._yaw - yaw) > 0.3, "the right stick looks around it")
	var had := f.pieces.size()
	var wheel: Dictionary = f.pieces.filter(func(x): return Framing.of(x).get("name", x.kind).to_lower().contains("wheel"))[0]
	await point_to(ed.cam.unproject_position(f.to_global(wheel.at.origin)), 3.0)
	await pad_tap(JOY_BUTTON_A)
	check(ed.picked != 0, "A picks a piece")
	await pad_tap(JOY_BUTTON_Y)
	check(f.pieces.size() < had, "Y takes it off")
	await pad_tap(JOY_BUTTON_LEFT_SHOULDER)
	await frames(4)
	check(f.pieces.size() == had, "LB puts it back")
	await shot("gamepad_frame")
	for i in 3:
		if main.mode == "frame":
			await pad_tap(JOY_BUTTON_B)
	check(main.mode == "walk", "B leads out")


func shapes() -> void:
	await sit_down()
	var desk: Desk = main.laptop.desk
	await click_on(desk._buttons["Shapes"])
	var app: AppShapes = desk._apps["Shapes"].get_child(0)
	app.begin("bracket")
	await frames(6)
	var view := app.view
	if view.view != "3d":
		await click_on(app._views["3d"])
	await point_to(seen(view))
	var turn := view._turn
	pad_right(Vector2(0.8, 0.3))
	await wait(0.4)
	await pad_rest()
	check(view._turn.distance_to(turn) > 10.0, "the right stick turns the shape: %s to %s" % [turn, view._turn])
	var tall := view._tall
	pad_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await wait(0.4)
	await pad_rest()
	check(view._tall > tall * 1.2, "LT goes further away")
	# A number typed in.
	var all := app.find_children("*", "SpinBox", true, false).filter(func(c): return c.is_visible_in_tree())
	await need(not all.is_empty(), "there are numbers to type in")
	var box: SpinBox = all[0]
	await click_on(box.get_line_edit())
	check(pad.keys.open, "a click on a number opens the keyboard")
	box.get_line_edit().select_all()
	for k in ["4", "3"]:
		await key_by_pad(k)
	pad_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await frames(4)
	pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await frames(4)
	check(is_equal_approx(box.value, clampf(43.0, box.min_value, box.max_value)) and not pad.keys.open, "it takes what is typed, and RT finishes: %s" % box.value)
	# The circuit's page moves.
	await click_on(desk._buttons["Circuits"])
	await pad_tap(JOY_BUTTON_B)
	check(main.mode == "walk", "B leaves")


## Drawn on the processor this has a picture a second, too few for a thumb: the pointer is put where it belongs.
func desk_look() -> void:
	await sit_down()
	var desk: Desk = main.laptop.desk
	desk.show_app("Sketchbook")
	desk.ide.open("blink")
	await frames(3)
	pad.pointer.go_to(seen(desk.ide._upload))
	await until(func(): return pad.pointer._help.visible, 1.5)
	await shot("gamepad_laptop")
	desk.ide._code.grab_focus()
	pad.keys.show_up()
	pad.pointer.go_to(pad.keys.box_of("g").get_center())
	await frames(3)
	await shot("gamepad_keyboard")
	pad.keys.put_away()
	await pad_tap(JOY_BUTTON_B)
	await pad_tap(JOY_BUTTON_START)
	pad.page.show_up()
	await shot("gamepad_page")
	pad.page.put_away()
	await pad_tap(JOY_BUTTON_B)
	main.open_bench(main.boards[0])
	await wait(0.6)
	await until(func(): return pad.pointer._help.visible, 1.5)
	await shot("gamepad_bench")
