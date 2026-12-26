extends "res://tests/kit.gd"
## The gentle start, played the way a newcomer would: with keys and clicks only, following what the card
## points at, and with the mistakes that people make. Parts: play, from the empty garage to the first
## flight; light, sensor and rocket, a third of that each, to try them faster. keep, that it goes on after a break, can be left and skipped, and stays out of old garages.

var fs: FirstSteps
var ed: BoardEditor
var bank: Bank


func newcomer() -> bool:
	return true


func steps() -> void:
	fs = _steps_of(main)
	ed = main._editor
	bank = main.bank
	var part := OS.get_environment("HH_PART")
	if part in ["", "play"]:
		await welcome()
		await first_light()
		await first_sketch()
		await first_sensor()
		await first_rocket()
	if part == "light":
		await welcome()
		await first_light()
		await first_sketch()
	if part == "sensor":
		fs.begin(2)
		Builds.lay(main.boards[0], "Blink")
		main.boards[0].plug(main.boards[0].chips()[0].id, main.laptop)
		await to_laptop()
		await first_sensor()
	if part == "rocket":
		fs.begin(3)
		await first_rocket()
	if part in ["", "keep"]:
		await keep()


func _steps_of(m: Node) -> FirstSteps:
	return m.addons.filter(func(a): return a is FirstSteps)[0]


# ---- hands

func step() -> String:
	return fs.lessons.steps[fs.at].id


func arrives(id: String, what: String, most := 6.0) -> void:
	await need(await until(func(): return step() == id, most), "%s (now at \"%s\"; the card says: %s)" % [what, step(), fs._wrong.text if fs._wrong.visible else "nothing wrong"])


## The card notices a mistake, in words that have these in them.
func complains(about: String, most := 6.0) -> void:
	var ok := await until(func(): return fs._wrong.visible and fs._wrong.text.contains(about), most)
	check(ok, "the card says: " + (fs._wrong.text if fs._wrong.visible else "nothing, and should speak of \"%s\"" % about))


func hole(c: int, y: int) -> void:
	await click_at(ed.cam.unproject_position(ed.board.to_global(ed.board.hole_pos(c, y))))


func pick(kind: String) -> void:
	fs._scroll_to(ed._part_buttons[kind])
	await frames(3)
	await click_at(ed._part_buttons[kind].get_global_rect().get_center())


## Clicks what the card points at, once.
func follow() -> bool:
	await until(func(): return not fs._point.is_empty(), 2.0)
	await frames(10)
	await until(func(): return not fs._point.is_empty(), 2.0)
	var p: Dictionary = fs._point
	if p.get("control"):
		await click_at(fs._seen_part(p.control).get_center())
	elif p.get("desk"):
		var r: Rect2 = p.get("rect", p.desk.get_global_rect())
		await click_at(fs._on_glass(r.get_center()))
	elif p.has("holes") and p.holes[0].x >= 0:
		await hole(p.holes[0].x, p.holes[0].y)
	elif p.has("part"):
		await click_at(ed.cam.unproject_position(ed.board.to_global(ed.board.place(ed.board.footprint(ed.board.find(p.part)).get_center()))))
	else:
		return false
	await wait(0.2)
	return true


## Follows until the step is done.
func follow_to(id: String, what: String, most := 12) -> void:
	for i in most:
		if step() == id:
			break
		await follow()
	await arrives(id, what)


func walk_to(at: Vector3, near := 0.3) -> void:
	var p: Player = main.player
	press(KEY_W)
	await until(func():
		face(Vector3(at.x, p.cam.global_position.y, at.z))
		return Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length() < near, 20)
	press(KEY_W, false)
	await wait(0.3)


func look_at_thing(at: Vector3) -> void:
	face(at)
	await wait(0.15)


func to_bench() -> void:
	if main.mode != "walk":
		await tap(KEY_ESCAPE)
		while main.mode == "bench":
			await tap(KEY_ESCAPE)
	await walk_to(Vector3(-0.3, 0, -1.75))
	await look_at_thing(main.boards[0].global_position)
	await tap(KEY_F)
	await need(main.mode == "bench", "F at the board opens the workbench")
	await wait(0.2)


func to_laptop() -> void:
	while main.mode != "walk":
		await tap(KEY_ESCAPE)
	await walk_to(Vector3(-0.72, 0, -1.75))
	await look_at_thing(main.laptop.global_position + Vector3(0, 0.12, -0.05))
	await tap(KEY_F)
	await need(main.mode == "laptop", "F at the laptop opens it")
	await wait(0.2)


# ---- the parts of it

func welcome() -> void:
	check(fs._ask != null and main.mode == "first_steps" and not fs.on, "a new garage asks first")
	check(Input.mouse_mode != Input.MOUSE_MODE_CAPTURED, "with the mouse free to click")
	await shot("start_01_welcome")
	await click_at(button(fs._ask, "Show me the first steps").get_global_rect().get_center())
	check(fs.on and main.mode == "walk" and fs._card.is_visible_in_tree(), "a click starts the first steps")
	await wait(0.4)
	check(not fs._point.is_empty() and fs._point.name == "your board", "a sign shows where the board is")
	await shot("start_02_garage")


func first_light() -> void:
	# E instead of F.
	var b: ProtoBoard = main.boards[0]
	await walk_to(Vector3(-0.2, 0, -1.75))
	await look_at_thing(b.global_position)
	await tap(KEY_E)
	check(main.player.held == b, "a newcomer picks the board up")
	await complains("Press E again")
	await shot("start_03_wrong_key")
	await look_at_thing(World.BENCH_AT + Vector3(0.02, World.BENCH_TOP, 0.12))
	await tap(KEY_E)
	await wait(0.3)
	await look_at_thing(b.global_position)
	await tap(KEY_F)
	await arrives("chip", "at the workbench")
	await wait(0.3)
	await shot("start_04_bench")

	await follow_to("resistor", "the chip board is in")
	await shot("start_05_resistor")
	# At pin 3 instead of 4.
	var c := fs.lessons.chip()
	check(b.pins_of(c)["4"].x == 3, "the marked hole is at the left end, pin 4 in column %d" % (b.pins_of(c)["4"].x + 1))
	await pick("resistor")
	await hole(4, 4)
	await hole(11, 4)
	await complains("it is at pin 3")
	await shot("start_06_wrong_pin")
	await undo()
	check(b.parts.size() == 1 and step() == "resistor", "Ctrl+Z takes the resistor off")
	# Both legs in one column.
	await pick("resistor")
	await hole(3, 3)
	await hole(3, 5)
	await complains("in the same column")
	await undo()
	# The other end at the chip.
	await pick("resistor")
	await hole(3, 4)
	await hole(6, 4)
	await complains("at pin 1")
	await undo()
	await tap(KEY_ESCAPE)
	await follow_to("led", "the resistor is right")
	await shot("start_07_led")

	# The LED the wrong way round.
	var end := b.pins_of(fs.lessons.lamp().resistor)["2"] as Vector2i
	await pick("led")
	await hole(end.x + 1, 5)
	await hole(end.x, 5)
	await complains("the wrong way round")
	await shot("start_08_wrong_way")
	await tap(KEY_6)
	var led: Dictionary = Wiring.of_kind(b, "led")[0]
	await hole(led.c, led.y)
	check(Wiring.of_kind(b, "led").is_empty() and bank.count("led") == 10, "Delete puts it back into its drawer")
	await tap(KEY_1)
	await follow_to("wire", "now the long leg is at the resistor")
	await shot("start_09_wire")

	# A wire to plus instead of minus.
	await tap(KEY_2)
	await hole(end.x + 1, 4)
	await hole(2, 4)
	await complains("at pin 3V3")
	await undo()
	await tap(KEY_1)
	await follow_to("cable", "the circle is closed")
	await follow_to("sketchbook", "the cable is in, and the chip has power")
	await shot("start_10_powered")


func undo() -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_Z
		e.keycode = KEY_Z
		e.ctrl_pressed = true
		e.pressed = down
		Input.parse_input_event(e)
		await frames(2)


func first_sketch() -> void:
	check(fs._way.text.contains("Press Esc to get up from the workbench"), "the way there: " + fs._way.text)
	await to_laptop()
	await wait(0.3)
	await shot("start_11_laptop")
	var ide: AppIde = main.laptop.desk.ide
	await follow_to("upload", "the sketch blink is open")
	await wait(0.3)
	await shot("start_12_sketch")
	await follow()
	check(ide.busy, "Upload starts the compiler")
	await arrives("look", "the sketch is in the chip", 100)
	check(fs.lessons.chip().sketch == "blink", "the chip knows the name of its sketch")
	await to_bench()
	await arrives("faster", "the LED was seen blinking", 8)
	await shot("start_13_blinks")

	await to_laptop()
	await wait(0.3)
	# One number, a forgotten semicolon, and then right.
	await replace(ide, "delay(500);", "delay(100)")
	await complains("The chip runs the old one")
	await shot("start_14_edited")
	await follow()
	await until(func(): return not ide.busy, 100)
	await complains("doesn't understand your sketch at line")
	await shot("start_15_error")
	await replace(ide, "delay(100)", "delay(100);")
	await replace(ide, "delay(500)", "delay(100)")
	await frames(20)
	await follow()
	await until(func(): return not ide.busy, 100)
	await arrives("order", "the LED blinks faster", 8)


## Types over a piece of the sketch, with real keys.
func replace(ide: AppIde, old: String, new: String) -> void:
	var at := ide._code.search(old, TextEdit.SEARCH_MATCH_CASE, 0, 0)
	ide._code.grab_focus()
	ide._code.select(at.y, at.x, at.y, at.x + old.length())
	var closing := ide._code.auto_brace_completion_enabled
	ide._code.auto_brace_completion_enabled = false
	type_text(new)
	await frames(4)
	ide._code.auto_brace_completion_enabled = closing


func first_sensor() -> void:
	await shot("start_16_order")
	await follow_to("parcel", "the light resistor is ordered")
	check(is_equal_approx(bank.money, 100.0 - Goods.price("ldr")), "for %s" % Bank.dollars(Goods.price("ldr")))
	var desk: Desk = main.laptop.desk
	check(desk._apps["Browser"].get_global_rect().end.y <= desk._buttons["Browser"].get_global_rect().position.y, "the shop leaves the taskbar free")
	await shot("start_17_ordered")
	await tap(KEY_ESCAPE)
	await wait(0.3)
	check(fs._point.name.contains("the van needs"), "the sign at the front door counts down: " + fs._point.name.replace("\n", ", "))
	await shot("start_18_waiting")
	bank.orders[0].left = 0.5
	await until(func(): return main.parcels.size() == 1, 5)
	for way in [Vector3(0.6, 0, 2.0), Vector3(1.2, 0, 4.8), World.DOOR_AT + Vector3(0, 0, 1.6)]:
		await walk_to(way)
	await look_at_thing(main.parcels[0].global_position + Vector3(0, 0.07, 0))
	await tap(KEY_F)
	await arrives("sensor", "the parcel is open")
	await walk_to(Vector3(1.2, 0, 4.8))
	await walk_to(Vector3(0.4, 0, 1.0))
	await to_bench()
	await shot("start_19_sensor")

	# To GND instead of 3V3, put right by dragging the leg.
	var b: ProtoBoard = main.boards[0]
	await pick("ldr")
	await hole(1, 5)
	await hole(6, 5)
	await complains("light and dark are swapped")
	await tap(KEY_1)
	await drag(Vector2i(1, 5), Vector2i(2, 5))
	await arrives("divider", "dragged to 3V3, the light resistor is right")
	# The value that was in the hand last.
	await pick("resistor")
	await hole(6, 3)
	await hole(1, 3)
	await complains("has 220 ohm")
	await shot("start_20_value")
	await undo()
	await tap(KEY_ESCAPE)
	await follow()
	await wait(0.3)
	check(fs._point.get("control") is OptionButton, "the card points at where the value is chosen")
	var values: OptionButton = fs._point.control
	var ten := range(values.item_count).filter(func(i): return values.get_item_text(i) == "10 k")[0] as int
	values.select(ten)
	values.item_selected.emit(ten)
	await follow_to("night", "10 k from pin 1 to GND")
	await shot("start_21_circuit")
	await to_laptop()
	await upload_night()
	await to_bench()
	await wait(1.5)
	await tap(KEY_1)
	var ldr: Dictionary = Wiring.of_kind(b, "ldr")[0]
	var at: Vector2 = ed.cam.unproject_position(b.to_global(b.place(b.footprint(ldr).get_center())))
	move(at)
	await frames(2)
	mouse(at)
	await arrives("rocket", "covered with the hand, the LED comes on", 5)
	await shot("start_22_covered")
	mouse(at, MOUSE_BUTTON_LEFT, false)


func upload_night() -> void:
	var ide: AppIde = main.laptop.desk.ide
	for i in 4:  # Sketchbook, the sketch in the list, Upload
		if step() == "night" and not ide.busy:
			await follow()
	check(ide.sketch == "night_light", "night_light is open")
	await arrives("cover", "night_light is in the chip", 60)


func drag(from: Vector2i, to: Vector2i) -> void:
	var a := ed.cam.unproject_position(ed.board.to_global(ed.board.hole_pos(from.x, from.y)))
	var b := ed.cam.unproject_position(ed.board.to_global(ed.board.hole_pos(to.x, to.y)))
	move(a)
	await frames(2)
	mouse(a)
	for i in 6:
		move(a.lerp(b, (i + 1) / 6.0), true)
		await frames(2)
	mouse(b, MOUSE_BUTTON_LEFT, false)
	await frames(3)


func first_rocket() -> void:
	while main.mode != "walk":
		await tap(KEY_ESCAPE)
	var r: RocketNode = main.rocket
	await walk_to(r.global_position + Vector3(0, 0, 0.9))
	await look_at_thing(r.global_position + Vector3(0, 0.25, 0))
	await wait(0.2)
	await shot("start_23_rocket")
	await tap(KEY_F)
	await need(main.mode == "rocket", "F at the rocket opens its panel")
	await complains("There is no water in it")
	await shot("start_24_panel")
	var slider: HSlider = main._panel._box.find_children("*", "HSlider", true, false)[0]
	var bar := slider.get_global_rect()
	await click_at(Vector2(bar.position.x + bar.size.x * 0.95, bar.get_center().y))
	await complains("hardly any room is left for the air")
	await click_at(Vector2(bar.position.x + bar.size.x * 0.6 / 1.8, bar.get_center().y))
	await complains("weave or tumble")
	await click_at(button(main._panel, "100 g").get_global_rect().get_center())
	await arrives("pad", "filled with %.2f l and stable" % r.design.stages[0].fill)
	await shot("start_25_ready")
	await tap(KEY_ESCAPE)
	await look_at_thing(r.global_position + Vector3(0, 0.25, 0))
	await tap(KEY_E)
	check(main.player.held == r, "E picks the rocket up")
	for way in [Vector3(0.6, 0, 2.0), Vector3(0.6, 0, 8.0)]:
		await walk_to(way)
	press(KEY_SHIFT)
	await walk_to(World.PAD_AT + Vector3(-2.5, 0, -3.5), 0.5)
	press(KEY_SHIFT, false)
	# Into the grass first.
	await look_at_thing(main.player.global_position + Vector3(-1.2, 0, 0.6))
	await tap(KEY_E)
	await complains("stands in the grass")
	await shot("start_26_grass")
	await look_at_thing(r.global_position + Vector3(0, 0.25, 0))
	await tap(KEY_E)
	await walk_to(World.PAD_AT, 1.4)
	await look_at_thing(World.PAD_AT + Vector3(0, 0.1, 0))
	await tap(KEY_E)
	await arrives("pump", "clamped on the pad")
	await wait(0.4)
	await shot("start_27_pad")
	var pump := World.LAUNCHER_AT + Vector3(0.45, 0, 0.1)
	await walk_to(pump + Vector3(0.9, 0, 0.9), 0.4)
	await look_at_thing(pump + Vector3(0, 0.6, 0))
	press(KEY_F)
	await wait(1.2)
	press(KEY_F, false)
	await complains("Keep F pressed")
	press(KEY_F)
	await arrives("launch", "pumped to 5 bar", 20)
	press(KEY_F, false)
	await shot("start_28_pumped")
	await walk_to(World.LAUNCHER_AT + Vector3(-0.3, 0, 1.1), 0.2)
	await look_at_thing(World.LAUNCHER_AT + Vector3(0, 0.6, 0))
	await tap(KEY_F)
	await need(r.flying, "launched")
	await tap(KEY_C)
	await wait(0.5)
	await shot("start_29_flying")
	check(await until(func(): return not r.flying, 30), "it came down again")
	check(r.last_flight.height > 30.0, "%.0f m high" % r.last_flight.height)
	check(await until(func(): return fs._ask != null, 12), "the last panel sums it up")
	check(main.mode == "first_steps" and not fs.on, "and the card is gone")
	await wait(0.3)
	await shot("start_30_end")
	await tap(KEY_ENTER)
	check(main.mode == "walk" and fs._ask == null, "Enter goes on")
	main.save()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file()))
	check(d.addons.first_steps.asked and not d.addons.first_steps.on, "it won't come back by itself")


# ---- breaks, and other garages

func keep() -> void:
	check(fs._ask != null, "the question stands")
	# Closed without an answer: it comes again.
	main.save()
	var other := await garage()
	check(_steps_of(other)._ask != null and other.mode == "first_steps", "closed without an answer, the next start asks again")
	await gone(other)

	await tap(KEY_ESCAPE)
	check(fs._ask == null and main.mode == "walk" and not fs.on and not fs._card.visible, "Esc says no, and nothing is left on the screen")
	main.save()
	other = await garage()
	check(_steps_of(other)._ask == null and other.mode == "walk" and not _steps_of(other).on, "and it stays no")
	await gone(other)

	# Skipping and leaving, with the mouse.
	fs.begin()
	await wait(0.3)
	check(step() == "bench" and not fs._buttons.visible and fs._keys.visible, "on foot the card names Esc")
	await tap(KEY_ESCAPE)
	await wait(0.3)
	check(main.mode == "menu" and fs._buttons.visible, "in the menu it can be clicked")
	await click_at(card("Skip step"))
	check(step() == "chip", "Skip step goes on to the next")
	await tap(KEY_ESCAPE)
	await to_bench()
	await click_at(card("Skip part"))
	await wait(0.2)
	check(step() == "sketchbook", "Skip part goes on to the first sketch")
	await to_laptop()
	await arrives("sketchbook", "the laptop is open")
	await wait(0.3)
	await click_at(card("Skip step"))
	check(step() == "upload", "at the laptop the card takes clicks as well")
	main.save()
	other = await garage()
	var again := _steps_of(other)
	check(again.on and again._ask == null and again.lessons.steps[again.at].id == "upload", "after a break it goes on at the same step")
	await gone(other)
	await click_at(card("Leave"))
	check(not fs.on and not fs._card.visible and main.mode == "laptop", "Leave takes the card away")
	check(main.laptop.cam.h_offset == 0.0, "and the laptop's screen is large again")

	# A garage from before there were first steps.
	main.save()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file()))
	d.addons.erase("first_steps")
	var f := FileAccess.open(Paths.save_file(), FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	other = await garage()
	check(_steps_of(other)._ask == null and not _steps_of(other).on and other.mode == "walk", "an older garage is never asked")
	await gone(other)

	# Later, by the player's own wish: with a board that is in use, on a new one.
	main.close_laptop()
	var used: ProtoBoard = main.boards[0]
	Builds.lay(used, "Weather station")
	fs.lessons._mine = null
	main.open_laptop()
	main.laptop.desk.show_app("Manual")
	await wait(0.3)
	await desk_click(button(main.laptop.desk.manual, "Show me the first steps"))
	check(fs.on and step() == "bench" and main.mode == "walk", "the manual starts the first steps")
	await complains("All your boards are in use")
	main.open_bench(used)
	await wait(0.5)
	check(step() == "bench" and fs._way.text.contains("another one of your boards") and fs._point.is_empty(), "the board with the weather station isn't meant")
	await tap(KEY_ESCAPE)
	var fresh: ProtoBoard = main.add_board()
	fresh.put_down(World.BENCH_AT + Vector3(0.3, World.BENCH_TOP + 0.003, 0.3), 0.0)
	await wait(0.5)
	check(fs.lessons.board() == fresh and fs._point.at.distance_to(fresh.global_position) < 0.1, "the sign stands over a new one")
	main.open_bench(fresh)
	await arrives("chip", "and there it goes on")


func card(text: String) -> Vector2:
	return button(fs._card, text).get_global_rect().get_center()
