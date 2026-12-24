extends "res://tests/kit.gd"
## Board sizes, ribbon cables between boards, and undo.


func steps() -> void:
	var bank: Bank = main.bank
	bank.money = 1000.0
	for k in ["ribbon", "led", "resistor", "esp32c3", "lipo", "bmp280"]:
		bank.give(k, 6)
	var a: ProtoBoard = main.boards[0]

	# Taking boards off the piles, and putting one back.
	var made := []
	for title in ["blank mini protoboards", "blank large protoboards", "blank mini protoboards"]:
		var pile: Usable = main.find_children("*", "Usable", true, false).filter(func(u): return u.title == title)[0]
		pile.use(main)
		check(main.player.held is ProtoBoard and main.player.held.title in title, "a %s off its pile" % main.player.held.title)
		made.append(main.player.held)
		if made.size() < 3:
			main.player.put_down(World.BENCH_AT + Vector3(0.02 + made.size() * 0.0, World.BENCH_TOP, 0.24 if made.size() == 1 else -0.03))
		else:
			pile.use(main)
			check(main.player.held == null and main.boards.size() == 3, "and a blank one goes back on it")
	var mini: ProtoBoard = made[0]
	var full: ProtoBoard = made[1]
	check(not mini.has_hole(3, 0) and mini.has_hole(16, 7) and not mini.has_hole(17, 7) and full.has_hole(62, 0), "with 17 columns and no rails, and with 63")
	check(mini.hole_at(mini.hole_pos(16, 14)) == Vector2i(16, 14) and full.hole_at(full.hole_pos(62, 17)) == Vector2i(62, 17), "every hole is where it is drawn")

	# A chip and its battery on one board, the light on another.
	a.add_part({"kind": "esp32c3", "c": 0, "y": 6, "rot": 0})
	a.add_part({"kind": "ribbon", "c": 12, "y": 4, "rot": 0})
	mini.add_part({"kind": "ribbon", "c": 2, "y": 3, "rot": 0})
	mini.add_part({"kind": "resistor", "c": 2, "y": 5, "c2": 11, "y2": 5, "value": 220.0})
	mini.add_part({"kind": "led", "c": 11, "y": 6, "c2": 12, "y2": 6, "color": "red"})
	mini.add_wire(Vector2i(12, 7), Vector2i(3, 7), "black")
	a.add_wire(Vector2i(0, 4), Vector2i(12, 5), "red")  # 5V to strand 1
	a.add_wire(Vector2i(1, 4), Vector2i(13, 5), "black")
	a.put_down(World.BENCH_AT + Vector3(0.02, World.BENCH_TOP + 0.003, 0.12), 0.0)
	mini.put_down(World.BENCH_AT + Vector3(0.02, World.BENCH_TOP + 0.003, 0.2), 0.0)
	var chip: int = a.parts[0].id
	main.laptop.put_down(a.global_position + Vector3(-0.4, 0, 0), 0.3)
	a.plug(chip, main.laptop)
	await until(func(): return a.looks.get(chip, {}).get("powered", false), 5)
	a.sim.flash(chip, ProjectSettings.globalize_path("res://../build/examples/web_switch"), "web_switch", Paths.boot_app0())
	await until(func(): return a.logs.get(chip, "").contains("http"), 30)
	check(a.logs[chip].contains("http"), "the chip runs")
	main.open_bench(a)
	var ed: BoardEditor = main._editor
	ed._pick_tool("cable")
	var led: int = mini.parts[2].id
	await wait(0.3)
	check(mini.looks[led].level < 0.01, "the light on the other board is dark")
	var said: int = a.logs[chip].length()
	ed.click(a.hole_pos(14, 4))
	check(a.rig == mini.rig and a.rig.boards.size() == 2, "the Cables tool joins the two boards: one circuit")
	await until(func(): return mini.looks.get(led, {}).get("level", 0.0) > 0.3, 3)
	check(mini.looks[led].level > 0.3, "and the light comes on (%.1f mA)" % (mini.looks[led].amps * 1000.0))
	check(a.net_at(Vector2i(12, 5)).any(func(n): return n[1] == "1" and n[0].kind == "resistor"), "the hints follow the ribbon to the other board")
	await wait(1.0)
	check(not a.logs[chip].substr(said).contains("ESP-ROM"), "the chip didn't even notice")
	check(a.looks[chip].get("ip", "") != "", "and is still on the Wi-Fi")
	await shot("joined_1_bench")

	# Save and load.
	main.save()
	var again: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await until(func(): return again.boards[0].looks.get(chip, {}).get("powered", false) or again.boards[0].looks.has(chip) and Engine.get_process_frames() % 600 == 0, 2)
	check(again.boards.size() == 3 and again.boards[1].which == "mini" and again.boards[2].which == "full", "the sizes come back")
	check(again.boards[0].rig == again.boards[1].rig and again.boards[0].rig.ribbons.size() == 1, "and so does the ribbon")
	for x in again.boards:
		x.sim.close()
	again.queue_free()
	await frames(5)
	main.player.cam.make_current()

	# Carrying one board off pulls the cable, and both live on.
	ed.close()
	main.player.pick_up(mini)
	mini.global_position += Vector3(0, 0.6, 1.0)
	await wait(0.4)
	check(a.rig != mini.rig and a.rig.ribbons.is_empty(), "walking off with one pulls the ribbon out")
	await wait(0.5)
	check(mini.looks[led].level < 0.01 and a.looks[chip].powered, "the light goes out, the chip runs on")
	check(not a.logs[chip].substr(said).contains("ESP-ROM"), "without starting again")
	main.player.put_down(World.BENCH_AT + Vector3(0.02, World.BENCH_TOP + 0.003, 0.2))

	# Undo.
	a.unplug(chip)
	main.open_bench(full)
	var leds: int = bank.count("led")
	ed._pick_part("led")
	for h in [Vector2i(40, 4), Vector2i(41, 4)]:
		ed.click(full.hole_pos(h.x, h.y))
	ed._pick_tool("wire")
	for h in [Vector2i(40, 5), Vector2i(62, 0)]:
		ed.click(full.hole_pos(h.x, h.y))
	check(full.parts.size() == 1 and full.wires.size() == 1 and bank.count("led") == leds - 1, "an LED and a wire on the large board")
	await ctrl(KEY_Z)
	check(full.wires.is_empty() and full.parts.size() == 1, "Ctrl+Z takes the wire back")
	await ctrl(KEY_Z)
	check(full.parts.is_empty() and bank.count("led") == leds, "and again the LED, back into its drawer")
	await ctrl(KEY_Y)
	await ctrl(KEY_Y)
	check(full.parts.size() == 1 and full.wires.size() == 1 and bank.count("led") == leds - 1, "Ctrl+Y does both again")
	bank.stock.led = 0
	ed._select(full.parts[0].id)
	await tap(KEY_DELETE)
	bank.stock.led = 0
	await ctrl(KEY_Z)
	check(full.parts.is_empty(), "with the drawer empty it can't come back: " + main._toast.text)
	bank.give("led", 1)
	await ctrl(KEY_Z)
	check(full.parts.size() == 1 and bank.count("led") == 0, "with one in the drawer it does")
	ed.close()

	# A program survives taking its chip off and undoing that.
	main.open_bench(a)
	ed._select(chip)
	await tap(KEY_DELETE)
	check(a.find(chip).is_empty(), "the chip is off the board")
	await ctrl(KEY_Z)
	a.logs[chip] = ""
	a.plug(chip, main.laptop)
	await until(func(): return a.logs.get(chip, "").contains("http"), 30)
	check(a.logs[chip].contains("http"), "undo puts it back with its program")
	await shot("joined_2_undo")
	ed.close()

	# Too large for the rocket.
	main.player.pick_up(full)
	main.load_board(main.rocket)
	check(main.rocket.board == null, "the large board stays out of the rocket: " + main._toast.text)


func ctrl(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.physical_keycode = k
		e.ctrl_pressed = true
		e.pressed = down
		Input.parse_input_event(e)
		await frames(2)
