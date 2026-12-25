extends "res://tests/kit.gd"
## Carrying things with the real keys, and running a board from a battery.

const OLD_SAVE_ROCKET := [0.195, 1.056, 22.027, -0.6036, 0.3583, 0.3521, 0.6192]


func steps() -> void:
	var r: RocketNode = main.rocket
	var p: Player = main.player
	var home := World.PAD_AT + Vector3(0, 0.15, 0)
	check(main._cross.is_visible_in_tree() and main._cross.global_position.distance_to(main.get_viewport().get_visible_rect().size / 2) < 0.6, "a crosshair in the middle of the screen: %s" % main._cross.global_position)
	main._toggle_chase()
	await frames(3)
	check(not main._cross.visible, "no crosshair in the view that follows the rocket")
	main._toggle_chase()
	await zoom_in(p)
	# With a board in the nose, from several places, looking at different heights of the pad.
	var b: ProtoBoard = main.boards[0]
	Builds.lay(b, "Blink on a battery")
	var chip: int = b.chips()[0].id
	check(await until(func(): return b.looks.get(chip, {}).get("powered", false), 5), "the ready-made battery board runs by itself")
	r.load_board(b)
	r.position = Vector3(1.0, 0.02, 20.5)
	var stuck := 0
	var lost := 0.0
	for n in 12:
		p.global_position = r.global_position + Vector3(0.35, 0.05, 0.9)
		await wait(0.05)
		await face(r.global_position + Vector3(0, 0.25, 0))
		await wait(0.1)
		if p.target != r:
			stuck += 1
			continue
		await tap(KEY_E)
		await wait(0.1)
		p.global_position = World.PAD_AT + Vector3(0.1 * n - 0.6, 0.05, 1.0 + 0.12 * n)
		await wait(0.05)
		await face(World.PAD_AT + Vector3(0.02 * n, 0.06 * n, 0))
		await wait(0.15)
		if n == 0:
			check(main._prompt.text.contains("clamp") and main._pad_ring.visible, "at the pad the prompt says: " + main._prompt.text)
			await shot("hands_1_pad")
		await tap(KEY_E)
		await wait(0.15)
		if r.global_position.distance_to(home) > 0.005 or not r.on_pad or p.held:
			stuck += 1
		lost = maxf(lost, b.global_position.distance_to(r.to_global(Vector3(0, 0.389, 0))))
	check(stuck == 0, "E put the rocket on the pad every time (%d of 12 failed)" % stuck)
	check(lost < 0.02, "the board stays in the nose (%.3f m off at most)" % lost)
	check(not main._pad_ring.visible, "the pad's ring goes out again")
	await shot("hands_2_mounted")
	# Put down elsewhere it stays there too.
	p.global_position = home + Vector3(0.35, 0, 0.9)
	await wait(0.05)
	await face(r.global_position + Vector3(0, 0.25, 0))
	await wait(0.1)
	await tap(KEY_E)
	p.global_position = Vector3(3.0, 0.05, 18.0)
	await wait(0.1)
	await face(Vector3(3.0, 0.0, 16.8))
	await wait(0.2)
	await tap(KEY_E)
	await wait(0.2)
	check(r.global_position.distance_to(Vector3(3.0, 0.015, 16.8)) < 0.1 and not r.on_pad, "on the grass it stands where you look: %s" % r.global_position)
	# Quitting with something in hand, and a save from 0.1.1 with the rocket hanging in the air.
	p.global_position = r.global_position + Vector3(0.35, 0.05, 0.9)
	await wait(0.05)
	await face(r.global_position + Vector3(0, 0.25, 0))
	await wait(0.1)
	await tap(KEY_E)
	main.save()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file()))
	check(d.held == "rocket", "the save knows what is in your hands")
	d.erase("held")
	d.on_pad = true
	d.rocket_at = OLD_SAVE_ROCKET
	p.held = null
	r.held = false
	var f := FileAccess.open(Paths.save_file(), FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	r.take_board(main)
	for x in main.boards:
		x.sim.close()
		x.queue_free()
	main.boards.clear()
	main._load()
	await wait(0.2)
	check(r.global_position.distance_to(home) < 0.005 and r.on_pad and r.board != null, "an old save's floating rocket is back on the pad, board and all")
	b = r.take_board(main)

	# A battery wired wrongly, then rightly.
	b.put_down(World.BENCH_AT + Vector3(0.02, World.BENCH_TOP + 0.003, 0.12), 0.0)
	b.parts = []
	b.wires = []
	b.rebuild()
	var said := []
	b.event.connect(func(_id, w): said.append(w))
	chip = b.add_part({"kind": "esp32c3", "c": 0, "y": 6, "rot": 0})
	b.add_part({"kind": "lipo", "c": 0, "y": 16, "c2": 0, "y2": 17, "value": 500.0})
	b.add_wire(Vector2i(0, 4), Vector2i(2, 16), "red")
	var minus := b.add_wire(Vector2i(2, 4), Vector2i(2, 17), "black")
	await until(func(): return b.looks.has(chip), 10)  # with much going on the simulator's first answer takes a while
	await wait(1.8)
	check(not b.looks[chip].broken and not b.looks[chip].powered and said == ["no_ground"], "minus on 3V3 by mistake: nothing burns, and the game says %s" % [said])
	b.remove(minus)
	minus = b.add_wire(Vector2i(1, 4), Vector2i(2, 17), "black")
	check(await until(func(): return b.looks.get(chip, {}).get("powered", false), 3), "minus on GND: it runs")
	var names := b.net_at(Vector2i(20, 16)).map(func(n): return n[1])
	check("5V" in names and "+" in names, "pointing at the rail shows what the wires connect: %s" % [names])
	await wait(1.0)
	main.open_bench(b)
	await wait(1.0)
	check(not main._cross.visible, "no crosshair at the bench")
	await shot("hands_3_battery")
	b.remove(minus)
	b.parts = b.parts.filter(func(x): return x.kind != "lipo")
	b.wires = []
	b.add_part({"kind": "lipo", "c": 1, "y": 3, "c2": 0, "y2": 3, "value": 500.0})
	check(await until(func(): return b.looks.get(chip, {}).get("broken", false), 3) and "chip_reversed" in said, "the wrong way round kills it, and the game says so")
	var ed: BoardEditor = main._editor
	ed._select(chip)
	await wait(0.2)
	await shot("hands_4_burnt")
	b.remove(b.parts.filter(func(x): return x.kind == "lipo")[0].id)
	var fresh := b.replace_part(chip)
	await wait(0.3)
	ed._select(fresh)
	await until(func(): return ed._live.text != "", 5)
	check(ed._live.text.contains("connect a battery"), "a dark chip says what it needs: " + ed._live.text.replace("\n", " / "))
	# Placing the battery with the mouse: the tip names the lead and warns about bad pins.
	main.bank.give("lipo")
	ed._pick_part("lipo")
	await _point(ed, b, Vector2i(1, 3))
	check(ed._tip.text.begins_with("plus (+)") and ed._tip.text.contains("Wrong way round"), "plus over GND: " + ed._tip.text.replace("\n", " / "))
	await _point(ed, b, Vector2i(0, 3))
	check(ed._tip.text.contains("Right"), "plus over 5V: " + ed._tip.text.replace("\n", " / "))
	await _click(ed, b, Vector2i(0, 3))
	await _point(ed, b, Vector2i(2, 3))
	check(ed._tip.text.contains("Not here"), "minus over 3V3: " + ed._tip.text.replace("\n", " / "))
	await shot("hands_5_minus")
	await _click(ed, b, Vector2i(1, 3))
	check(await until(func(): return b.looks.get(fresh, {}).get("powered", false), 4), "a new one fits in the same holes and runs")
	await an_addon()


func _event(ed: BoardEditor, b: ProtoBoard, h: Vector2i, e: InputEventMouse) -> void:
	var at := ed.cam.unproject_position(b.to_global(b.hole_pos(h.x, h.y)))
	e.position = at
	e.global_position = at
	ed._gui_input(e)
	await wait(0.1)


func _point(ed: BoardEditor, b: ProtoBoard, h: Vector2i) -> void:
	await _event(ed, b, h, InputEventMouseMotion.new())


func _click(ed: BoardEditor, b: ProtoBoard, h: Vector2i) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		await _event(ed, b, h, e)


## A part of the game with a file of its own: what it saves comes back, also into the player's hands.
class Pebbles extends Addon:
	var all := []
	var heard: Variant
	func key() -> String:
		return "pebbles"
	func add(n: int) -> void:
		for i in n:
			var c := Carryable.new()
			c.title = "pebble %d" % i
			main.add_child(c)
			all.append(c)
	func to_save() -> Variant:
		return {"count": all.size()}
	func from_save(d: Variant) -> void:
		heard = d
		all.clear()
		add(int(d.count))
	func things() -> Array:
		return all
	func sites() -> Dictionary:
		return {"pebbles": ["Pebbles", "all kinds of small stones", PebblePage]}


class PebblePage extends PanelContainer:
	var desk: Desk


## Loads the garage as if the game had just been started.
func load_again() -> bool:
	for x in main.boards:
		x.sim.close()
		x.queue_free()
	main.boards.clear()
	main.player.held = null
	return main._load()


func an_addon() -> void:
	var a := Pebbles.new()
	main.add_addon(a)
	a.add(3)
	if main.player.held:
		main.player.held.put_down(Vector3(1, 0.02, -1), 0.0)
		main.player.held = null
	main.player.pick_up(a.all[1])
	main.save()
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file()))
	check(saved.addons.pebbles.count == 3.0 and saved.held == "pebbles:1", "an addon's things are saved: %s, held %s" % [saved.addons, saved.held])
	a.add(1)
	load_again()
	check(a.heard != null and a.all.size() == 3 and main.player.held == a.all[1], "and come back, the one in the hand too")
	saved.erase("addons")
	saved.held = "pebbles:1"
	var f := FileAccess.open(Paths.save_file(), FileAccess.WRITE)
	f.store_string(JSON.stringify(saved))
	f.close()
	a.heard = null
	a.all.clear()
	check(load_again() and a.heard == null, "a garage from before it loads as well")
	var l: Laptop = main.add_computer("laptop_silver")
	l.put_down(Vector3(1.0, 0.02, 0.5), 0.0)
	var web := l.desk.browser
	await until(func(): return web.lan() != 0, 5)
	web.go(AppBrowser.HOME)
	check(web._page.text.contains("http://pebbles/") and web.find_children("*", "Button", true, false).any(func(b): return b.text == "Pebbles"), "its site has a button, and is on the router's page")
	web.go("pebbles")
	check(web._sites.has("pebbles") and web._sites.pebbles.desk == l.desk and web._sites.pebbles.visible and not web._page.visible, "and opens in the Browser")
	web.go("http://partsbin/")
	check(not web._sites.pebbles.visible and web._sites.partsbin.visible, "and goes when another one is opened")
	main.computers.erase(l)
	l.queue_free()


## Shift and the right mouse button bring things closer, and the wheel says how much.
func zoom_in(p: Player) -> void:
	var mid := Vector2(800, 450)
	mouse(mid, MOUSE_BUTTON_RIGHT)
	await wait(0.2)
	check(not p.zooming and p.cam.fov == Player.FOV, "the right button alone does nothing")
	mouse(mid, MOUSE_BUTTON_RIGHT, false)
	press(KEY_SHIFT)
	await frames(2)
	mouse(mid, MOUSE_BUTTON_RIGHT)
	await wait(0.6)
	check(p.zoom == 4.0 and main._zoom.visible and p.cam.fov < 21.0, "with Shift things are 4 times closer: %s" % main._zoom.text)
	press(KEY_SHIFT, false)
	for i in 12:
		mouse(mid, MOUSE_BUTTON_WHEEL_UP)
		await frames(1)
	await wait(0.6)
	check(p.zoom == 24.0, "the wheel goes up to %d times" % roundi(p.zoom))
	for i in 12:
		mouse(mid, MOUSE_BUTTON_WHEEL_DOWN)
		await frames(1)
	await wait(0.6)
	check(p.zoom == 2.0, "and down to %d" % roundi(p.zoom))
	mouse(mid, MOUSE_BUTTON_RIGHT, false)
	await wait(0.6)
	check(p.zoom == 1.0 and is_equal_approx(p.cam.fov, Player.FOV) and not main._zoom.visible, "letting go ends it")
	press(KEY_SHIFT)
	await frames(2)
	mouse(mid, MOUSE_BUTTON_RIGHT)
	await wait(0.6)
	check(p.zoom == 2.0, "next time it is as strong as it was: %d times" % roundi(p.zoom))
	main.open_laptop(main.laptop)
	await wait(0.6)
	check(p.zoom == 1.0, "and a computer takes over from it")
	main.close_laptop()
	mouse(mid, MOUSE_BUTTON_RIGHT, false)
	press(KEY_SHIFT, false)
	await frames(2)
	p._zoom_step = 2
