extends "res://tests/kit.gd"
## Wires a board with real mouse clicks, compiles and flashes a sketch from the laptop, and checks
## that the circuit does what the code says.

var b: ProtoBoard


func steps() -> void:
	b = main.boards[0]
	main.player.global_position = Vector3(-0.2, 0.02, -1.75)
	face(b.global_position)
	await frames(6)
	check(main.player.target == b, "looking at the board finds it")
	await tap(KEY_F)
	check(main.mode == "bench", "F opens the board")
	var ed: BoardEditor = main._editor

	# ESP32-C3, resistor, LED and the ground wire, by hand.
	ed._pick_part("esp32c3")
	await click(0, 6)
	ed._pick_part("resistor")
	await click(3, 4)
	await click(10, 4)
	ed._pick_part("led")
	await click(10, 5)
	await click(11, 5)
	await tap(KEY_2)
	await click(1, 4)
	await click(11, 4)
	await need(b.parts.size() == 3 and b.wires.size() == 1, "mouse clicks placed 3 parts and 1 wire (%d, %d)" % [b.parts.size(), b.wires.size()])
	await click(1, 4)
	await click(20, 4)
	check(b.wires.size() == 1, "a full hole takes no second wire")
	await tap(KEY_ESCAPE)
	await shot("bench_1_wired")

	# Move the LED one column by dragging, and back.
	var led: Dictionary = b.parts.filter(func(d): return d.kind == "led")[0]
	await tap(KEY_1)
	await drag(Vector2i(11, 5), Vector2i(12, 5))
	check(led.c2 == 12, "dragging an LED's leg moves it")
	await drag(Vector2i(12, 5), Vector2i(11, 5))
	check(led.c2 == 11, "and back")

	# Solder everything with the mouse held.
	await tap(KEY_3)
	for h in [Vector2i(0, 6), Vector2i(3, 4), Vector2i(10, 5), Vector2i(1, 4)]:
		await click(h.x, h.y)
	check(b.loose_count() == 0, "sweeping the iron soldered every joint")

	# USB cable, then the laptop.
	await tap(KEY_5)
	await click(0, 6)
	var chip: int = b.chips()[0].id
	check(b.cables.has(chip), "the cable reaches the laptop")
	await tap(KEY_ESCAPE)
	await tap(KEY_ESCAPE)
	check(main.mode == "walk", "Esc leaves the board")
	face(main.laptop.global_position + Vector3(0, 0.12, -0.05))
	await frames(6)
	await tap(KEY_F)
	check(main.mode == "laptop", "F opens the laptop")
	var ide: AppIde = main.laptop.desk.ide
	await desk_click(main.laptop.desk._buttons["Sketchbook"])
	check(ide.is_visible_in_tree(), "clicking the taskbar through the laptop's glass works")
	check(ide.target().id == chip, "Sketchbook lists the board: " + ide._ports.text)
	ide._code.grab_focus()
	ide._code.set_caret_line(3)
	ide._code.set_caret_column(ide._code.get_line(3).length())
	type_text("  // typed")
	await frames(3)
	check(ide._code.get_line(3).ends_with("// typed"), "typing reaches the editor: " + ide._code.get_line(3))
	await desk_click(ide._upload)
	check(ide.busy, "Upload starts")
	var t0 := Time.get_ticks_msec()
	check(await until(func(): return not ide.busy, 120), "compile and upload finish in %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	print(ide._out.get_parsed_text().right(500))
	ide._tabs.current_tab = 1
	check(await until(func(): return b.logs[chip].contains("blink 2"), 15), "serial monitor hears it")
	await shot("bench_2_uploaded")
	print("  log: ", b.logs[chip].left(300).c_escape())
	var seen := [0, 0]
	var end := Time.get_ticks_msec() + 2500
	while Time.get_ticks_msec() < end:
		seen[0 if b.looks[led.id].level > 0.2 else 1] += 1
		await process_frame
	check(seen[0] > 10 and seen[1] > 10, "the LED blinks (on %d frames, off %d)" % seen)
	await tap(KEY_ESCAPE)

	# Measure across the LED with the meter, while it is lit.
	main.open_bench(b)
	await frames(3)
	await tap(KEY_4)
	await click(10, 6)
	await click(11, 6)
	var top := 0.0
	end = Time.get_ticks_msec() + 1500
	while Time.get_ticks_msec() < end:
		top = maxf(top, b.meter if not is_nan(b.meter) else 0.0)
		await process_frame
	check(top > 1.5 and top < 3.4, "the multimeter reads %.2f V across the lit LED" % top)
	await shot("bench_3_meter")
	await tap(KEY_ESCAPE)
	await tap(KEY_ESCAPE)

	# Save, and read it back into a second game.
	main.save()
	var again: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await frames(5)
	var c: ProtoBoard = again.boards[0]
	check(c.parts.size() == 3 and c.wires.size() == 1 and c.loose_count() == 0, "a saved board comes back as it was")
	check(c.global_position.distance_to(b.global_position) < 0.01, "in the same place")
	for x in again.boards:
		x.sim.close()
	again.queue_free()
	await frames(30)


func at(c: int, y: int) -> Vector2:
	return main._editor.cam.unproject_position(b.to_global(b.hole_pos(c, y)))


func mouse(p: Vector2, button := MOUSE_BUTTON_LEFT, down := true) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	Input.parse_input_event(e)


func move(p: Vector2, held := false) -> void:
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	Input.parse_input_event(e)


func click(c: int, y: int) -> void:
	await click_at(at(c, y))


func click_at(p: Vector2) -> void:
	move(p)
	await frames(2)
	mouse(p)
	await frames(2)
	mouse(p, MOUSE_BUTTON_LEFT, false)
	await frames(2)


func drag(from: Vector2i, to: Vector2i) -> void:
	move(at(from.x, from.y))
	await frames(2)
	mouse(at(from.x, from.y))
	await frames(2)
	move(at(to.x, to.y), true)
	await frames(3)
	mouse(at(to.x, to.y), MOUSE_BUTTON_LEFT, false)
	await frames(2)


## Clicks a control on the laptop's desktop, through the 3D screen.
func desk_click(c: Control) -> void:
	var on := c.get_global_rect().get_center() / Vector2(Laptop.DESK)
	var l: Laptop = main.laptop
	await click_at(l.cam.unproject_position(l._glass.to_global(Vector3((on.x - 0.5) * Laptop.SCREEN.x, (0.5 - on.y) * Laptop.SCREEN.y, 0))))


func type_text(t: String) -> void:
	for ch in t:
		for down in [true, false]:
			var e := InputEventKey.new()
			e.unicode = ch.unicode_at(0)
			e.keycode = OS.find_keycode_from_string(ch.to_upper()) if ch != " " else KEY_SPACE
			e.pressed = down
			Input.parse_input_event(e)
