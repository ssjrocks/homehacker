extends "res://tests/kit.gd"
## Circuit boards of the player's own: from the protoboard through design, order and soldering iron to
## a flight, and what becomes of mistakes.
##   HH_PART=plans     every ready-made board as a design, routed, made and soldered
##   HH_PART=editor    moving, turning, drawing, holes to the other side, taking back
##   HH_PART=logger    the rocket logger on a board of its own, at half the weight, up and back
##   HH_PART=keep      stacks, orders and half-soldered boards in the save file; boards too large for the nose
##   HH_PART=mistakes  a short and a missing track, mended with the knife and a wire
##   HH_PART=packs     every small part and connector, and every ready-made board with all it can have of them
##   HH_PART=drawn     a design from nothing but the schematic, then stencil, paste and hot air
##   HH_PART=plugs     the logger with a bare barometer chip and a battery socket; what shakes off


func steps() -> void:
	var part := OS.get_environment("HH_PART")
	for p in ["plans", "editor", "keep", "mistakes", "logger", "packs", "drawn", "plugs"]:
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
	var cost := circuits().price()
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


## Holds the hot air over a part of a board that is open at the bench, for as long as `on` says.
func blow(b: CircuitBoard, ref: String, on: Callable, most: float) -> bool:
	var at: Vector2 = main._editor.cam.unproject_position(b.to_global(b.place(b.pcb.area_of(b.pcb.find(ref)).get_center() / Pcb.P)))
	move(at)
	await frames(2)
	mouse(at)
	var done: bool = await until(on, most)
	mouse(at, MOUSE_BUTTON_LEFT, false)
	await frames(2)
	return done


## Presses the button of a part in the list to the left of a circuit board.
func from_list(what: String) -> void:
	await click_at(button(main._editor._place_list, what).get_global_rect().get_center())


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
	check(l.selected == c.find("U2") and circuits()._about[1].get_child(0).text.begins_with("U2"), "clicked: %s" % circuits()._about[1].get_child(0).text)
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


# ---- small parts and connectors

func packs() -> void:
	for k in Parts.INFO:
		var info := Parts.look_up(k)
		if not info.has("pads"):
			continue
		var pads: Array = info.pads.map(func(p): return p[0])
		var pins: Array = info.leads if info.has("leads") else info.pins.map(func(p): return p[0])
		var twins: Dictionary = info.get("twins", {})
		var c := Pcb.new()
		c.add(k)
		var ok := pins.all(func(n): return n in pads) and pads.all(func(n): return n in pins or twins.has(n) or n in info.get("unused", [])) and twins.values().all(func(n): return n in pads)
		check(ok and c.state().faults.is_empty() and Goods.price(k) > 0.0, "%s: %d pads, one for each pin, %.1f by %.1f mm" % [info.name, pads.size(), c.area_of(0).size.x, c.area_of(0).size.y])
	for name_ in Builds.LIST:
		var b: ProtoBoard = main.add_board("full" if name_ in Builds.LARGE else "half")
		Builds.lay(b, name_)
		var c := Pcb.from_board(b, name_)
		var plugs := {}
		for i in c.parts.size():
			var kind: String = c.parts[i].kind
			if Parts.sockets_for(kind):
				c.give_socket(i, Parts.sockets_for(kind)[0])
				plugs[i] = kind
		var small := c.repack_all()
		var left := c.route()
		var s := c.state()
		check(left == 0 and s.open.is_empty() and s.faults.is_empty(), "%s: %d small parts, %d connectors, %d open, %s" % [name_, small, plugs.size(), left, s.faults.map(func(f): return f.text)])
		# With everything soldered and plugged in, it joins what the protoboard joins.
		var f: CircuitBoard = main.add_pcb(JSON.parse_string(JSON.stringify(c.to_save())))
		var same := {}  # the parts of the protoboard's, by their number on the other
		for i in c.parts.size():
			var id := f.fit_part(i)
			f.solder(id)
			same[id] = i
		for i in plugs:
			var on := f.pins_of(f.part_at(c.parts[i].ref)).values()
			var d := f.plug_at(plugs[i], Vector2i(on[0].x, CircuitBoard.CONTACT))
			if not d.has("c2") and Parts.INFO[plugs[i]].has("leads"):
				d.merge({"c2": on[1].x, "y2": CircuitBoard.CONTACT})
			same[f.add_part(d)] = i
		var wrong := []
		for id in same:
			var d := f.find(id)
			if d.is_empty() or Parts.INFO[d.kind].has("contact"):
				continue
			var there: Dictionary = b.parts[same[id]]
			for n in b.pins_of(there):
				var want := b.net_at(b.pins_of(there)[n]).map(func(x): return [b.parts.find(x[0]), x[1]])
				var got := f.net_at(f.pins_of(d)[n]).filter(func(x): return not Parts.INFO[x[0].kind].has("contact") and not Parts.of(x[0]).get("twins", {}).has(x[1])).map(func(x): return [same[x[0].id], x[1]])
				want.sort()
				got.sort()
				if want != got:
					wrong.append("%s %s: %s, not %s" % [d.kind, n, got, want])
		check(wrong.is_empty(), "  and does the same as on the protoboard %s" % [wrong])
		for x in [b, f]:
			main.boards.erase(x)
			x.sim.close()
			x.queue_free()
		await frames(1)


## Clicks a pin in the schematic.
func pin(ref: String, name_: String) -> void:
	var s := circuits().schematic
	await click_at(on_screen(s, s.to_screen(s.spot_of(s.pcb.find(ref), name_))))


func join(a: String, a_pin: String, b: String, b_pin: String) -> void:
	await pin(a, a_pin)
	await pin(b, b_pin)


func drawn() -> void:
	main.open_laptop(main.laptop)
	main.laptop.desk.show_app("Circuits")
	await frames(3)
	await desk_click(button(circuits(), "New design"))
	var a := circuits()
	var c := a.pcb
	check(c != null and c.parts.is_empty() and AppCircuits.verdict(c.state()).contains("nothing"), "an empty design: %s" % AppCircuits.verdict(c.state()))
	await shot("pcb_nothing")
	# Parts out of the list, found by a word.
	await desk_click(a._find)
	await type_text("0805")
	await frames(2)
	check(a._shelf.item_count == 3, "looking for 0805 finds %d" % a._shelf.item_count)
	for i in [0, 2]:
		await click_at(on_screen(a._shelf, a._shelf.get_item_rect(i).get_center()))
		await desk_click(button(a, "Put it in the design"))
	for k in ["usb", "reg_sot", "c0805"]:
		a.add_part(k)
	await frames(2)
	a.schematic.show_all()
	await frames(2)
	check(c.parts.map(func(d): return d.ref) == ["R1", "D1", "J1", "U1", "C1"] and c.state().faults.is_empty(), "five parts, none in another's way: %s" % [c.parts.map(func(d): return c.what_is(d))])
	# Pin to pin.
	await join("J1", "VBUS", "U1", "IN")
	await join("J1", "GND", "U1", "GND")
	await join("U1", "OUT", "C1", "1")
	await join("C1", "2", "J1", "GND")
	await join("R1", "1", "C1", "1")
	await join("R1", "2", "D1", "A")
	await join("D1", "K", "U1", "IN")  # wrong on purpose
	check(c.nets().has("GND") and c.nets().has("5V") and c.parts[1].nets.K == "5V", "joined: %s" % [c.nets()])
	await pin("D1", "K")
	check(a._about[0].get_child(1).text.contains("U1 IN"), "it says what the pin is joined to: %s" % a._about[0].get_child(1).text)
	await shot("pcb_joining")
	await tap(KEY_X)
	check(not c.parts[1].nets.has("K") and c.parts[3].nets.IN == "5V", "X takes that pin off again, and only that")
	await tap(KEY_ESCAPE) if main.mode != "laptop" else await frames(1)
	a.schematic._let_go()
	await join("D1", "K", "C1", "2")
	check(c.parts[1].nets.K == "GND" and c.parts[3].nets.TAB == c.parts[3].nets.OUT, "and the tab of the regulator belongs to its output")
	# Its value, and what is taken off comes back.
	await click_at(on_screen(a.schematic, a.schematic.to_screen(a.schematic._spots[0].box.get_center())))
	check(a.layout.selected == 0, "clicked the resistor")
	var values: OptionButton = a._about[0].find_children("*", "OptionButton", true, false)[0]
	for i in values.item_count:
		if values.get_item_text(i).begins_with("330 "):
			values.item_selected.emit(i)
	check(c.parts[0].value == 330.0, "%s" % c.what_is(c.parts[0]))
	await frames(2)
	await desk_click(button(a._about[0], "Remove it"))
	check(c.parts.size() == 4 and not c.parts[0].nets.has("A"), "removed, and the LED's pin is free")
	await desk_click(button(a, "Undo"))
	check(c.parts.size() == 5 and c.parts[0].value == 330.0 and c.parts[1].nets.A == c.parts[0].nets["2"], "Undo brings it back")
	# The board.
	await tab("Board")
	c.w = 24.0
	c.h = 20.0
	c.touch()
	for d in [["J1", Vector2(12.7, 5.08), 2], ["U1", Vector2(7.62, 12.7), 0], ["C1", Vector2(15.24, 10.16), 0], ["R1", Vector2(15.24, 13.97), 0], ["D1", Vector2(20.32, 13.97), 0]]:
		var p: Dictionary = c.parts[c.find(d[0])]
		p.x = d[1].x
		p.y = d[1].y
		p.rot = d[2]
	c.touch()
	a._changed()
	a.layout.show_all()
	await frames(2)
	await desk_click(button(a, "Route the rest"))
	await shot("pcb_small_routed")
	var s := c.state()
	await need(s.open.is_empty() and s.faults.is_empty(), "routed: %s %s" % [AppCircuits.verdict(s), s.faults.map(func(f): return f.text)])
	await tab("Order")
	var plain := a.price()
	a._order.find_children("*", "CheckButton", true, false)[0].button_pressed = true
	await frames(2)
	check(absf(a.price() - plain - Pcb.STENCIL) < 0.01, "the stencil costs %s" % Bank.dollars(Pcb.STENCIL))
	var b := await have_made()
	check(b.design.get("stencil", false), "it came with its stencil")

	# At the bench.
	for d in c.parts:
		main.bank.give(Parts.drawer(d), 2)
	main.open_bench(b)
	await frames(3)
	var ed: BoardEditor = main._editor
	await tap(KEY_8)
	check(ed.tool == "paste" and button(ed._inspect, "Paste through the stencil") == null, "the paste tool wants the station first")
	await shot("pcb_no_station")
	main.bank.give("hotair", 1)
	await tap(KEY_1)
	await click_at(button(ed, "Fit all I have").get_global_rect().get_center())
	check(b.parts.is_empty(), "small parts wait for their paste")
	await tap(KEY_8)
	await click_at(button(ed._inspect, "Paste through the stencil").get_global_rect().get_center())
	check(b.unpasted_pads() == 0 and b.pasted.size() == c.pads().size(), "paste on all %d pads" % b.pasted.size())
	await shot("pcb_pasted")
	await click_at(button(ed, "Fit all I have").get_global_rect().get_center())
	check(b.parts.size() == 5 and b.dry_pins() == c.pads().size(), "five parts lie in it, nothing is soldered")
	var led: int = b.part_at("D1").id
	var usb: int = b.part_at("J1").id
	await tap(KEY_5)
	await click_at(ed.cam.unproject_position(b.to_global(b.place(c.area_of(c.find("J1")).get_center() / Pcb.P))))
	check(b.cables.has(usb), "a cable in the USB socket")
	await wait(0.5)
	check(b.looks[usb].powered and b.looks[led].level < 0.001, "without solder no light")
	await tap(KEY_9)
	await blow(b, "D1", func(): return b.warm.get(led, 0.0) > 150.0, 5.0)
	check(b.pasted.size() == c.pads().size() and not b.part_at("D1").soldered, "150 degrees melt nothing")
	for ref in ["J1", "U1", "C1", "R1", "D1"]:
		var ok: bool = await blow(b, ref, func(): return b.part_at(ref).soldered, 6.0)
		check(ok and b.warm.get(b.part_at(ref).id, 0.0) < 260.0, "%s soldered at %d degrees" % [ref, b.warm.get(b.part_at(ref).id, 0.0)])
	await shot("pcb_hot_air")
	check(b.pasted.is_empty() and b.dry_pins() == 0, "no paste left, no pin without solder")
	check(await until(func(): return b.looks[led].level > 0.05, 3), "the LED shines, behind the regulator: %.1f mA" % (b.looks[led].amps * 1000.0))
	check(absf(b.looks[usb].volts - 5.0) < 0.1, "from the 5 V of the USB socket")
	var ide: AppIde = main.laptop.desk.ide
	ide.refresh_ports()
	check(ide._targets.all(func(t): return t.id != usb), "which is no port for sketches")
	# Too long under the hot air.
	check(await blow(b, "D1", func(): return b.looks[led].broken, 15.0), "too much heat breaks it")
	await tap(KEY_1)
	ed._select(led)
	await frames(2)
	check(b.looks[led].level < 0.001 and button(ed._inspect, "Fit a new one") != null, "dark, and a new one can go in")
	await click_at(button(ed._inspect, "Fit a new one").get_global_rect().get_center())
	led = b.part_at("D1").id
	check(not b.part_at("D1").soldered, "which needs solder")
	await tap(KEY_3)
	for n in b.pins_of(b.part_at("D1")).values():
		await click_at(ed.cam.unproject_position(b.to_global(b.hole_pos(n.x, n.y))))
	check(await until(func(): return b.looks.get(led, {}).get("level", 0.0) > 0.05, 3), "the iron does for that one, and it shines")
	await tap(KEY_1)
	await shot("pcb_small_done")
	# Half pasted, half soldered comes back from the save file.
	b.remove(led)
	await tap(KEY_8)
	b.paste(Vector2i(pad(c, "D1", "A"), CircuitBoard.ROW))
	ed.close()
	var copy := CircuitBoard.new(JSON.parse_string(JSON.stringify(b.design)))
	copy.from_save(JSON.parse_string(JSON.stringify(b.to_save())))
	check(copy.pasted == b.pasted and copy.pasted.size() == 1 and copy.parts.size() == 4 and copy.parts.all(func(d): return Parts.INFO.has(Parts.drawer(d)) and d.soldered), "it is the same when it comes back")
	copy.free()


func plugs() -> void:
	Builds.lay(main.boards[0], "Rocket logger")
	var old: float = main.boards[0].payload_mass() * 1000.0
	var c := await make_design(main.boards[0], "Light logger")
	var a := circuits()
	await tab("Schematic")
	await click_at(on_screen(a.schematic, a.schematic.to_screen(a.schematic._spots[c.find("BT1")].box.get_center())))
	await desk_click(button(a._about[0], "Use a JST battery socket"))
	check(c.find("BT1") < 0 and c.parts[c.find("J1")].nets["-"] == "GND", "a socket for the battery: %s" % [c.parts[c.find("J1")].nets])
	await click_at(on_screen(a.schematic, a.schematic.to_screen(a.schematic._spots[c.find("U2")].box.get_center())))
	var o: OptionButton = a._about[0].find_children("*", "OptionButton", true, false)[0]
	o.item_selected.emit(1)
	check(c.parts[c.find("U2")].get("pack", "") == "bmp280_lga" and c.parts[c.find("U2")].nets.VDDIO == c.parts[c.find("U2")].nets.VCC, "the bare barometer chip: %s" % c.title_of(c.find("U2")))
	await tab("Board")
	c.thick = 1.0
	for d in [["U3", Vector2(29.21, 22.86)], ["U2", Vector2(40.64, 30.48)], ["J1", Vector2(31.75, 29.21)]]:
		c.parts[c.find(d[0])].x = d[1].x
		c.parts[c.find(d[0])].y = d[1].y
	c.touch()
	print("  parts: ", c.parts.map(func(d): return [d.ref, d.kind, d.x, d.y, d.rot, c.area_of(c.find(d.ref))]))
	await desk_click(button(a, "Fit the board to the parts"))
	await desk_click(button(a, "Route the rest"))
	await shot("pcb_plugs_routed")
	var s := c.state()
	await need(s.open.is_empty() and s.faults.is_empty(), "routed on %.1f by %.1f mm: %s %s" % [c.w, c.h, AppCircuits.verdict(s), s.faults.map(func(f): return f.text)])
	var b := await have_made()
	for d in c.parts:
		main.bank.give(Parts.drawer(d), 1)
	main.bank.give("lipo", 1)
	main.bank.give("hotair", 1)
	main.open_bench(b)
	await frames(3)
	var ed: BoardEditor = main._editor
	ed.fit(c.find("U2"))
	check(b.parts.is_empty(), "the bare chip doesn't go on without paste")
	await tap(KEY_8)
	for i in c.pads().size():
		if c.pads()[i].part == c.find("U2"):
			await click_at(ed.cam.unproject_position(b.to_global(b.hole_pos(i, CircuitBoard.ROW))))
	check(b.pasted.size() == 8, "paste on its %d pads, by hand" % b.pasted.size())
	await click_at(button(ed, "Fit all I have").get_global_rect().get_center())
	check(b.parts.size() == 4, "everything is in its place")
	await tap(KEY_3)
	await click_at(ed.cam.unproject_position(b.to_global(b.hole_pos(pad(c, "U2", "SDA"), CircuitBoard.ROW))))
	check(b.part_at("U2").joints.is_empty(), "the iron doesn't get under it")
	await tap(KEY_9)
	check(await blow(b, "U2", func(): return b.part_at("U2").soldered, 6.0), "hot air does")
	await solder(b, range(c.pads().size()).filter(func(i): return c.pads()[i].hole > 0.0))
	check(b.dry_pins() == 0 and b.loose_count() == 0, "the rest with the iron")
	var chip: int = b.chips()[0].id
	await wait(0.5)
	check(not b.looks[chip].powered, "no battery yet")
	await from_list("LiPo cell" if button(ed._place_list, "LiPo cell") else Parts.INFO.lipo.name)
	await click_at(ed.cam.unproject_position(b.to_global(b.hole_pos(pad(c, "J1", "+"), CircuitBoard.CONTACT))))
	var cell: Array = b.parts.filter(func(d): return d.kind == "lipo")
	check(cell.size() == 1 and b.pins_of(cell[0])["+"].x == pad(c, "J1", "+"), "the battery is plugged in, plus on plus")
	check(await until(func(): return b.looks[chip].powered, 5), "and the chip runs")
	await shot("pcb_plugged")
	ed._take_off(b.part_at("J1").id)
	check(not b.part_at("J1").is_empty(), "the socket stays while the battery is in it")
	check(b.plug(chip, main.laptop), "USB cable plugged in")
	ed.close()
	var ide: AppIde = main.laptop.desk.ide
	ide.refresh_ports()
	ide.open("rocket_logger")
	ide.choose(chip)
	ide.compile(true)
	await until(func(): return not ide.busy, 100)
	await need(await until(func(): return b.logs[chip].contains("barometer ok, motion sensor ok"), 30), "the logger reads the bare chip like the module")
	var grams := b.payload_mass() * 1000.0
	check(grams < old * 0.5, "%.1f g, %.1f g on the protoboard" % [grams, old])
	for i in 20:
		b.shake(250.0)
	check(b.parts.all(func(d): return not d.loose), "hard knocks take nothing off")
	b.unplug(chip)
	# The same cell in a screw terminal, a servo and a wire on pins: the first holds, the others don't.
	var p := Pcb.new()
	for k in ["screw", "header4", "header3", "r0805"]:
		p.add(k)
	p.connect_pins(0, "1", 1, "1")
	p.connect_pins(1, "2", 3, "1")
	p.connect_pins(0, "2", 3, "2")
	check(p.route() == 0 and p.state().faults.is_empty(), "a board with a terminal and pins")
	var t: CircuitBoard = main.add_pcb(JSON.parse_string(JSON.stringify(p.to_save())))
	for i in 4:
		t.solder(t.fit_part(i))
	var at := func(ref: String, n: String) -> Vector2i: return Vector2i(pad(p, ref, n), CircuitBoard.CONTACT)
	var from: Vector2i = at.call("J1", "1")
	var to: Vector2i = at.call("J1", "2")
	check(t.plug_at("lipo", from) == {"kind": "lipo", "c": from.x, "y": from.y}, "a screw terminal takes one end at a time")
	var bat := t.add_part({"kind": "lipo", "c": from.x, "y": from.y, "c2": to.x, "y2": to.y})
	var r: int = t.part_at("R1").id
	await wait(0.5)
	check(bat > 0 and t.looks[r].amps < 1e-6, "one side of the resistor hangs on nothing")
	var wire := t.add_wire(at.call("J2", "1"), at.call("J2", "2"), "red")
	check(wire > 0 and not t.is_small(Vector2i(at.call("J2", "1").x, 100)), "a wire from pin to pin")
	check(await until(func(): return t.looks[r].amps > 0.001, 3), "closes the circuit: %.1f mA" % (t.looks[r].amps * 1000.0))
	check(t.add_wire(at.call("J2", "1"), at.call("J2", "3"), "red") < 0, "one pin takes one wire")
	var servo := t.add_part(t.plug_at("servo", at.call("J3", "2")))
	check(servo > 0 and t.loose_count() == 2, "a servo on its header: %d things that a knock can take off" % t.loose_count())
	for i in 30:
		t.shake(250.0)
	check(t.find(servo).loose and t.find(wire).loose and not t.find(bat).loose, "a launch does: servo and wire are off, the battery holds")
	check(await until(func(): return t.looks[r].amps < 1e-6, 3), "and the circuit is open")
	t.reseat(wire)
	check(await until(func(): return t.looks[r].amps > 0.001, 3), "pushed back on, it works again")
	var copy := CircuitBoard.new(JSON.parse_string(JSON.stringify(t.design)))
	copy.from_save(JSON.parse_string(JSON.stringify(t.to_save())))
	check(copy.parts.size() == t.parts.size() and copy.wires.size() == 1 and copy.pins_of(copy.find(bat)) == t.pins_of(t.find(bat)), "saved with everything plugged in")
	copy.free()
