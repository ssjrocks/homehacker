extends "res://tests/kit.gd"
## Circuit boards of the player's own: from the protoboard through design, order and soldering iron to
## a flight, and what becomes of mistakes.
##   HH_PART=plans     every ready-made board as a design, routed, made and soldered
##   HH_PART=editor    moving, turning, drawing, holes to the other side, taking back
##   HH_PART=logger    the rocket logger on a board of its own, at half the weight, up and back
##   HH_PART=keep      stacks, orders and half-soldered boards in the save file; boards too large for the nose
##   HH_PART=mistakes  a short and a missing track, mended with the knife and a wire


func steps() -> void:
	var part := OS.get_environment("HH_PART")
	for p in ["plans", "editor", "keep", "mistakes", "logger"]:
		if part in ["", p]:
			await call(p)


# ---- getting about

func circuits() -> AppCircuits:
	return main.laptop.desk.circuits


## A point of a control on the laptop's screen, in the game's picture.
func on_screen(c: Control, at: Vector2) -> Vector2:
	var l: Laptop = main.laptop
	var on := (c.get_global_rect().position + at) / Vector2(Laptop.DESK)
	return l.cam.unproject_position(l._glass.to_global(Vector3((on.x - 0.5) * l._screen.x, (0.5 - on.y) * l._screen.y, 0)))


## A point of the design in the game's picture.
func on_layout(mm: Vector2) -> Vector2:
	return on_screen(circuits().layout, circuits().layout.to_screen(mm))


func drag(from: Vector2, to: Vector2) -> void:
	move(from)
	await frames(2)
	mouse(from)
	await frames(2)
	for i in range(1, 7):
		move(from.lerp(to, i / 6.0), true)
		await frames(1)
	await frames(1)
	mouse(to, MOUSE_BUTTON_LEFT, false)
	await frames(2)


## Drags a part so that its first pin comes to a place.
func drag_part(ref: String, to: Vector2) -> void:
	var c := circuits().pcb
	var d: Dictionary = c.parts[c.find(ref)]
	var at := Vector2(d.x, d.y)
	await drag(on_layout(at), on_layout(to))


func pad(c: Pcb, ref: String, pin: String) -> int:
	return c.pads().find_custom(func(p): return p.pin == pin and c.parts[p.part].ref == ref)


func pad_at(c: Pcb, ref: String, pin: String) -> Vector2:
	var p: Dictionary = c.pads()[pad(c, ref, pin)]
	return Vector2(p.x, p.y)


func tab(name_: String) -> void:
	var t: TabContainer = circuits()._tabs
	for i in t.get_tab_count():
		if t.get_tab_title(i) == name_:
			var bar := t.get_tab_bar()
			await click_at(on_screen(bar, bar.get_tab_rect(i).get_center()))
	check(t.get_tab_title(t.current_tab) == name_, "the %s page is open" % name_)


## From the protoboard on the bench to a design on the laptop, with the button.
func make_design(b: ProtoBoard, name_: String) -> Pcb:
	main.open_bench(b)
	await frames(3)
	await click_at(button(main._editor, "Make a circuit board of it").get_global_rect().get_center())
	await frames(5)
	check(main.mode == "laptop" and circuits().is_visible_in_tree() and circuits().pcb != null, "the button opens the design on the laptop")
	circuits()._title.text = name_
	circuits()._rename()
	check(FileAccess.file_exists(Pcb.file_of(name_)) and circuits().pcb.name == name_, "it is called %s" % name_)
	return circuits().pcb


## Orders with the button, has the van hurry, unpacks, and takes one board off the stack.
func have_made() -> CircuitBoard:
	await tab("Order")
	await shot("pcb_order")
	var c := circuits().pcb
	var had: float = main.bank.money
	var cost := c.price(3)
	await desk_click(button(circuits()._order, "Order 3 for %s" % Bank.dollars(cost)))
	check(main.bank.orders.size() == 1 and absf(had - cost - main.bank.money) < 0.01, "three boards ordered for %s" % Bank.dollars(cost))
	main.bank.orders[0].left = 0.1
	main.close_laptop()
	await until(func(): return main.parcels.size() > 0, 5)
	main.open_parcel(main.parcels[0])
	var s: PcbStack = main.stacks[-1]
	check(s.count == 3, "a stack of three: %s" % s.title)
	main.take_pcb(s)
	var b := main.player.held as CircuitBoard
	check(b != null and s.count == 2, "one of them in hand")
	main.player.held = null
	main.boards[0].put_down(World.BENCH_AT + Vector3(0.3, World.BENCH_TOP + 0.003, -0.1), 0.0)
	b.put_down(World.BENCH_AT + Vector3(0.02, World.BENCH_TOP + 0.003, 0.12), 0.0)
	return b


## Sweeps the iron over pads of a board that is open at the bench.
func solder(b: CircuitBoard, pads: Array) -> void:
	await tap(KEY_3)
	for i in pads:
		await click_at(main._editor.cam.unproject_position(b.to_global(b.hole_pos(i, CircuitBoard.ROW))))
	await tap(KEY_1)


# ---- plans

func plans() -> void:
	for name_ in Builds.LIST:
		var b: ProtoBoard = main.add_board("full" if name_ in Builds.LARGE else "half")
		Builds.lay(b, name_)
		var c := Pcb.from_board(b, name_)
		var left := c.route()
		var s := c.state()
		# The copper has to join exactly what the protoboard joined.
		var made := c.made()
		var same := true
		for i in c.pads().size():
			for j in range(i + 1, c.pads().size()):
				var p: Dictionary = c.pads()[i]
				var q: Dictionary = c.pads()[j]
				var pins := [b.pins_of(b.parts[p.part])[p.pin], b.pins_of(b.parts[q.part])[q.pin]]
				var joined: bool = pins[0] == pins[1] or b.net_at(pins[0]).any(func(n): return n[0].id == b.parts[q.part].id and n[1] == q.pin)
				same = same and joined == (made[i] == made[j])
		check(left == 0 and s.open.is_empty() and s.faults.is_empty() and same, "%s: %d tracks, %d vias, joined like the protoboard%s" % [name_, c.tracks.size(), c.vias.size(), "" if same else " (NOT)"])
		# And on the finished board, once every pin is soldered.
		var f: CircuitBoard = main.add_pcb(JSON.parse_string(JSON.stringify(c.to_save())))
		for i in c.parts.size():
			f.solder(f.fit_part(i))
		same = f.parts.size() == b.parts.size()
		for i in b.parts.size():
			var pins := f.pins_of(f.parts[i]) if same else {}
			for n in pins:
				var want := b.net_at(b.pins_of(b.parts[i])[n]).map(func(x): return [b.parts.find(x[0]), x[1]])
				var got := f.net_at(pins[n]).map(func(x): return [f.parts.find(x[0]), x[1]])
				want.sort()
				got.sort()
				same = same and want == got
		await frames(3)
		check(same and f.loose_count() == 0, "  the board from the factory does the same")
		for x in [b, f]:
			main.boards.erase(x)
			x.sim.close()
			x.queue_free()
		await frames(1)


# ---- the editor

func editor() -> void:
	Builds.lay(main.boards[0], "Weather station")
	var c := await make_design(main.boards[0], "Weather")
	await tab("Board")
	var l := circuits().layout
	var at := func(ref: String) -> Vector2: return Vector2(c.parts[c.find(ref)].x, c.parts[c.find(ref)].y)
	# Moving snaps to the grid, and counts as one step to take back.
	var was: Vector2 = at.call("U2")
	await drag_part("U2", was + Vector2(6.0, -3.0))
	check(at.call("U2") != was and (at.call("U2") / Pcb.STEP).distance_to((at.call("U2") / Pcb.STEP).round()) < 0.01, "a part moves on the grid: %s to %s" % [was, at.call("U2")])
	await desk_click(button(circuits(), "Undo"))
	check(at.call("U2") == was, "one Undo puts it back")
	await desk_click(button(circuits(), "Redo"))
	check(at.call("U2") != was, "Redo moves it again")
	# R turns the part that was clicked.
	await click_at(on_layout(at.call("U2")))
	check(l.selected == c.find("U2") and circuits()._part.text.begins_with("U2"), "clicked: %s" % circuits()._part.text)
	await tap(KEY_R)
	check(c.parts[c.find("U2")].rot == 1, "R turns it")
	await desk_click(button(circuits(), "Undo"))
	# All routed; moving a part takes its tracks off, and only those.
	await desk_click(button(circuits(), "Route the rest"))
	var all := c.tracks.size()
	check(all > 5 and c.state().open.is_empty(), "routed with %d tracks" % all)
	was = at.call("U2")
	await drag_part("U2", was + Vector2(2.54, 0))
	check(c.tracks.size() < all and c.tracks.size() > 0 and c.state().open.size() > 0, "moving it took %d tracks off" % (all - c.tracks.size()))
	await desk_click(button(circuits(), "Take all tracks off"))
	check(c.tracks.is_empty() and c.vias.is_empty(), "all tracks off")
	# A track that goes through the board and comes back up.
	var o: Array = c.state().open.filter(func(x): return not c.strong(x[2]))[0]
	var mid: Vector2 = LayoutView.snap(o[0].lerp(o[1], 0.5))
	await desk_click(circuits()._tools.track)
	await click_at(on_layout(o[0]))
	check(l._from.is_finite() and l._net == o[2], "a track of %s begins" % o[2])
	move(on_layout(mid))
	await frames(2)
	await tap(KEY_V)
	check(c.vias.size() == 1 and l.layer == 1, "V goes on at the back")
	await click_at(on_layout(o[1]))
	check(not l._from.is_finite() and not c.state().open.any(func(x): return x[2] == o[2] and x[0] == o[0] and x[1] == o[1]), "and it arrives at the other pad")
	check(c.tracks.any(func(t): return t.layer == 1) and c.tracks.any(func(t): return t.layer == 0), "with copper on both sides")
	# Too wide next to a pad is a fault, and X takes the track off.
	var n := c.tracks.size()
	var t: Dictionary = c.tracks.filter(func(x): return x.layer == 1)[-1]
	move(on_layout(Vector2(t.x1, t.y1).lerp(Vector2(t.x2, t.y2), 0.5)))
	await frames(2)
	await tap(KEY_X)
	check(c.tracks.size() == n - 1, "X takes one off")
	press(KEY_CTRL)
	var e := InputEventKey.new()
	e.keycode = KEY_Z
	e.physical_keycode = KEY_Z
	e.ctrl_pressed = true
	e.pressed = true
	Input.parse_input_event(e)
	await frames(3)
	press(KEY_CTRL, false)
	check(c.tracks.size() == n, "Ctrl+Z brings it back")
	# A name typed in, and a board that is too small.
	circuits()._wide.value = 20.0
	check(c.w == 20.0 and c.state().faults.any(func(f): return f.what in ["edge", "outside"]), "a board that is too small: %s" % AppCircuits.verdict(c.state()))
	await desk_click(circuits()._title)
	circuits()._title.select_all()
	await type_text("Porch weather")
	await frames(3)
	await tap(KEY_ENTER)
	await frames(3)
	check(c.name == "Porch weather" and FileAccess.file_exists(Pcb.file_of("Porch weather")) and not FileAccess.file_exists(Pcb.file_of("Weather")), "renamed by typing: %s" % [Pcb.files()])
	await desk_click(button(circuits(), "Copy this design"))
	check(circuits().pcb.name != "Porch weather" and circuits().pcb.parts.size() == c.parts.size() and Pcb.files().size() == 2, "a copy to play with: %s" % [Pcb.files()])
	await tap(KEY_ESCAPE)
	check(main.mode == "walk", "Esc leaves the laptop")


# ---- the rocket logger

func logger() -> void:
	var proto: ProtoBoard = main.boards[0]
	Builds.lay(proto, "Rocket logger")
	var old_grams := proto.payload_mass() * 1000.0
	var c := await make_design(proto, "Logger")
	await shot("pcb_schematic")
	await tab("Board")
	check(circuits().layout.pcb.state().open.size() >= 8, "%d connections to make" % c.state().open.size())
	# By hand: the sensors move up to the chip, one above the other.
	await drag_part("U2", Vector2(27.94, 15.24))
	await drag_part("U3", Vector2(27.94, 35.56))
	await drag_part("BT1", Vector2(5.08, 7.62))
	await shot("pcb_moved")
	print("  parts: ", c.parts.map(func(d): return [d.ref, d.kind, d.x, d.y, d.rot]))
	await desk_click(button(circuits(), "Fit the board to the parts"))
	print("  board: %.1f x %.1f" % [c.w, c.h])
	# One track by hand, from pad to pad, with a corner.
	await desk_click(circuits()._tools.track)
	var from := pad_at(c, "U2", "SCL")
	var to := pad_at(c, "U3", "SCL")
	await click_at(on_layout(from))
	await click_at(on_layout(from + Vector2(-0.0, 6.35)))
	await click_at(on_layout(to))
	check(c.tracks.size() >= 2 and c.tracks.all(func(t): return t.net == "SCL") and not circuits().layout._from.is_finite(), "a track drawn by hand: %d pieces" % c.tracks.size())
	await desk_click(button(circuits(), "Route the rest"))
	var s := c.state()
	await shot("pcb_routed")
	await need(s.open.is_empty() and s.faults.is_empty(), "routed: %s %s" % [AppCircuits.verdict(s), s.faults])
	await tab("Order")
	await desk_click(button(circuits()._order, "1.0 mm"))
	check(circuits().pcb.thick == 1.0, "one millimetre thick")
	var b := await have_made()

	# At the bench: parts from the drawers, then every pin with the iron.
	for k in ["esp32c3", "bmp280", "mpu6050", "lipo"]:
		main.bank.give(k, 1)
	main.open_bench(b)
	await frames(3)
	await shot("pcb_bare")
	await click_at(button(main._editor, "Fit all I have").get_global_rect().get_center())
	check(b.parts.size() == 4 and b.dry_pins() == c.pads().size(), "all four parts are in their places, with %d pins to solder" % b.dry_pins())
	var chip: int = b.chips()[0].id
	await wait(1.0)
	check(not b.looks.get(chip, {}).get("powered", true), "without solder nothing has contact")
	await solder(b, range(c.pads().size()))
	check(b.dry_pins() == 0 and b.loose_count() == 0, "%d pins soldered" % c.pads().size())
	check(await until(func(): return b.looks[chip].powered, 5), "the battery runs the chip through the board's copper")
	await shot("pcb_soldered")
	var grams := b.payload_mass() * 1000.0
	check(grams < old_grams * 0.52, "%.1f g on the circuit board, %.1f g on the protoboard: %d %%" % [grams, old_grams, roundi(grams / old_grams * 100.0)])

	# The sketch, unchanged.
	check(b.plug(chip, main.laptop), "USB cable plugged in")
	main._editor.close()
	var ide: AppIde = main.laptop.desk.ide
	ide.refresh_ports()
	ide.open("rocket_logger")
	ide.choose(chip)
	ide.compile(true)
	await until(func(): return not ide.busy, 100)
	await need(await until(func(): return b.logs[chip].contains("in the browser"), 30), "logger uploaded, and it joins the Wi-Fi")
	check(b.logs[chip].contains("barometer ok, motion sensor ok"), "both sensors answer over tracks")
	b.unplug(chip)

	# Up and back.
	var r: RocketNode = main.rocket
	main.player.pick_up(b)
	main.load_board(r)
	main._panel.close()
	await need(r.board == b, "it fits in the nose")
	r.design.chute = "chute_bag"
	r.design.stages[0].fill = 0.6
	r.restyle()
	r.put_down(World.PAD_AT, 0.0)
	r.mount(0.0)
	main.player.global_position = World.LAUNCHER_AT + Vector3(-0.2, 0.02, -1.2)
	for i in 25:
		main.pump()
	await wait(3.0)
	main.launch()
	await need(r.flying, "launched")
	check(await until(func(): return not r.flying, 60), "it lands")
	var f: Dictionary = r.last_flight
	check(b.parts.all(func(d): return not d.loose), "every part is still on it after %.0f g" % f.peak_g)
	r.put_down(Vector3(1.5, 0.02, 5.0), 0.0)
	var browser: AppBrowser = main.laptop.desk.browser
	main.laptop.desk.show_app("Browser")
	check(await until(func(): return browser.devices().size() > 0, 25), "the logger is on the Wi-Fi")
	var ip: String = browser.devices().keys()[0]
	var told := false
	for i in 20:
		browser.go("http://%s/" % ip)
		await until(func(): return browser._page.text != "Loading...", 12)
		told = browser._page.text.contains("flight saved")
		if told:
			break
		await wait(2.0)
	await need(told, "its page says the flight is saved")
	browser.go("http://%s/flight.csv" % ip)
	await until(func(): return browser._page.text.contains("Downloaded"), 15)
	var data: AppData = main.laptop.desk.data
	var top := -INF
	for v in data.columns[1]:
		top = maxf(top, v)
	check(absf(top - f.height) < 1.5, "recorded height %.1f m, really %.1f m" % [top, f.height])


# ---- mistakes

func mistakes() -> void:
	var proto: ProtoBoard = main.boards[0]
	Builds.lay(proto, "Blink on a battery")
	var c := await make_design(proto, "Blinker")
	await tab("Board")
	# A track of the LED's own right across ground: ordered anyway, it shorts the LED out.
	c.fill = false
	c.route()
	var led := pad_at(c, "D1", "A")
	var gnd := pad_at(c, "D1", "K")
	print("  LED at %s and %s" % [led, gnd])
	c.tracks.append({"net": "N1", "layer": 1, "x1": led.x, "y1": led.y, "x2": led.x, "y2": led.y - 7.62, "w": 0.3})
	c.tracks.append({"net": "GND", "layer": 1, "x1": gnd.x, "y1": gnd.y, "x2": gnd.x, "y2": gnd.y - 6.35, "w": 0.3})
	c.tracks.append({"net": "GND", "layer": 1, "x1": gnd.x, "y1": gnd.y - 6.35, "x2": gnd.x - 5.08, "y2": gnd.y - 6.35, "w": 0.3})
	# And the track to the resistor is forgotten.
	c.tracks = c.tracks.filter(func(t): return t.net != "IO4")
	c.touch()
	circuits()._changed()
	await shot("pcb_mistakes")
	var s := c.state()
	check(s.faults.any(func(f): return f.what == "short"), "the check sees the short: %s" % [s.faults.map(func(f): return f.text)])
	check(s.open.size() == 1 and s.open[0][2] == "IO4", "and the missing track")
	var b := await have_made()
	for k in ["esp32c3", "resistor", "led", "lipo"]:
		main.bank.give(k, 2)
	main.open_bench(b)
	await frames(3)
	main._editor.fit_all()
	await solder(b, range(c.pads().size()))
	var chip: int = b.chips()[0].id
	var id: int = b.parts.filter(func(d): return d.kind == "led")[0].id
	b.plug(chip, main.laptop)
	var ide: AppIde = main.laptop.desk.ide
	ide.refresh_ports()
	ide.open("blink")
	ide.choose(chip)
	ide.compile(true)
	await until(func(): return not ide.busy, 100)
	await need(await until(func(): return "blink 2" in str(b.logs[chip]), 20), "blink runs on the board")
	check(not await until(func(): return b.looks[id].level > 0.05, 4), "the LED stays dark: its track is missing, and it is shorted")
	check(b.strip(Vector2i(pad(c, "D1", "A"), CircuitBoard.ROW)) == b.strip(Vector2i(pad(c, "D1", "K"), CircuitBoard.ROW)), "the short is in the copper")
	# The knife goes through the stray track, and a wire takes the place of the missing one.
	await tap(KEY_6)
	await shot("pcb_before_knife")
	await click_at(main._editor.cam.unproject_position(b.to_global(b.place((led + Vector2(0, -4.7)) / Pcb.P))))
	check(b.cuts.size() == 1, "one cut: %s" % [b.cuts])
	check(b.strip(Vector2i(pad(c, "D1", "A"), CircuitBoard.ROW)) != b.strip(Vector2i(pad(c, "D1", "K"), CircuitBoard.ROW)), "the short is gone")
	await tap(KEY_2)
	var net := c.pads().filter(func(p): return p.net == "IO4")
	for p in net:
		await click_at(main._editor.cam.unproject_position(b.to_global(b.place(Vector2(p.x, p.y) / Pcb.P))))
	check(b.wires.size() == 1, "one wire")
	await tap(KEY_1)
	check(await until(func(): return b.looks[id].level > 0.05, 5) and await until(func(): return b.looks[id].level < 0.01, 5), "now it blinks")
	await shot("pcb_mended")
	main._editor.close()
	# It all comes back from the save file.
	var copy := CircuitBoard.new(JSON.parse_string(JSON.stringify(b.design)))
	copy.from_save(JSON.parse_string(JSON.stringify(b.to_save())))
	check(copy.cuts.size() == 1 and copy.wires.size() == 1 and copy.dry_pins() == 0 and copy._made == b._made, "a saved board is the same when it comes back")
	copy.free()
	main.save()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file()))
	check(d.stacks.size() == 1 and int(d.stacks[0].count) == 2 and d.boards.any(func(o): return o.layout.size == "pcb"), "the stack and the board are in the save")


# ---- what the save file keeps, and what fits in the nose

func keep() -> void:
	Builds.lay(main.boards[0], "Blink on a battery")
	var c := Pcb.from_board(main.boards[0], "Keeper")
	c.route()
	var design: Dictionary = JSON.parse_string(JSON.stringify(c.to_save()))
	# Taking one off the stack and putting it back, bare and with something on it.
	var s: PcbStack = main.add_stack(design, 3)
	s.global_position = Vector3(0, 1, 0)
	main.take_pcb(s)
	var b := main.player.held as CircuitBoard
	check(b != null and s.count == 2 and main.boards.has(b), "one off the stack")
	b.fit_part(0)
	main.take_pcb(s)
	check(main.player.held == b and s.count == 2, "with a part on it, it doesn't go back")
	b.remove(b.parts[0].id)
	main.take_pcb(s)
	await frames(2)
	check(main.player.held == null and s.count == 3 and main.boards.size() == 1, "bare again, it does")
	# One half done, with a cut and a wire; one order on its way, one parcel on the floor.
	main.take_pcb(s)
	b = main.player.held
	main.player.held = null
	b.put_down(World.BENCH_AT + Vector3(0.02, World.BENCH_TOP + 0.003, 0.12), 0.0)
	for i in c.parts.size():
		b.fit_part(i)
	for i in 5:
		b.solder_pad(Vector2i(i, CircuitBoard.ROW))
	var t: Dictionary = c.tracks[0]
	b.cut(0, Vector2(t.x1, t.y1).lerp(Vector2(t.x2, t.y2), 0.5))
	b.add_wire(Vector2i(0, CircuitBoard.ROW), Vector2i(3, CircuitBoard.ROW), "red")
	main.bank.order_boards(design, 5)
	main.bank.orders[-1].left = 0.1
	await until(func(): return main.parcels.size() > 0, 5)
	var blue := design.duplicate(true)
	blue.color = "blue"
	main.bank.order_boards(blue, 10)
	main.bank.orders[-1].left = 60.0
	main.save()
	var again: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await frames(5)
	check(again.boards.size() == 2 and again.boards[1] is CircuitBoard, "the next day: a protoboard and a circuit board")
	var o: CircuitBoard = again.boards[1]
	check(o.parts.size() == b.parts.size() and o.wires.size() == 1 and o.cuts.size() == 1 and o.dry_pins() == b.dry_pins() and b.dry_pins() > 0, "as far as it was: %d parts, %d pins still dry" % [o.parts.size(), o.dry_pins()])
	check(again.stacks.size() == 1 and again.stacks[0].count == 2 and again.stacks[0].takes(CircuitBoard.new(design)), "two bare ones: %s" % again.stacks.map(func(x): return x.title))
	check(again.parcels.size() == 1 and again.bank.orders.size() == 1 and again.bank.orders[0].left > 50.0, "a parcel here and an order on its way")
	again.open_parcel(again.parcels[0])
	check(again.stacks.size() == 2 and again.stacks[1].count == 5, "the parcel still knows what is in it")
	again.bank.orders[0].left = 0.1
	await until(func(): return again.parcels.size() > 0, 5)
	again.open_parcel(again.parcels[0])
	check(again.stacks.size() == 3 and again.stacks[2].count == 10 and again.stacks[2].design.color == "blue", "and so does the van")
	for x in again.boards:
		x.sim.close()
	again.queue_free()
	await frames(10)
	# The nose takes boards of 86 by 54 mm, either way round.
	var r: RocketNode = main.rocket
	for size: Vector2 in [Vector2(90, 40), Vector2(60, 60), Vector2(54, 86)]:
		var d := design.duplicate(true)
		d.w = size.x
		d.h = size.y
		var x: CircuitBoard = main.add_pcb(d)
		main.player.pick_up(x)
		main.load_board(r)
		await frames(2)
		var fits := size == Vector2(54, 86)
		check((r.board == x) == fits, "%d by %d mm %s the nose" % [size.x, size.y, "goes into" if fits else "is too large for"])
		main.player.held = null
