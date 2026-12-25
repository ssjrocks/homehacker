extends "res://tests/pcb.gd"
## Chips without a board: what they need around them, and how a sketch gets in.
##   HH_PART=adapter   an ATmega328P on a protoboard with a serial adapter, and what happens when a part is missing
##   HH_PART=module    an ESP32-C3 module on a board drawn in the game, with sketches through its own USB socket
##   HH_PART=buttons   an ESP32 module and a flat ATmega on boards with an adapter plugged on; BOOT and RESET
##   HH_PART=gerber    the files a real factory takes


func steps() -> void:
	var part := OS.get_environment("HH_PART")
	for p in ["adapter", "module", "buttons", "gerber"]:
		if part in ["", p]:
			await call(p)


func sketchbook() -> AppIde:
	return main.laptop.desk.ide


func said() -> String:
	return sketchbook()._out.get_parsed_text()


## Uploads with the Sketchbook to whatever is on a cable. Returns what it said last.
func upload(sketch: String, port: int, most := 200.0) -> String:
	var ide := sketchbook()
	ide.refresh_ports()
	ide.open(sketch)
	ide.choose(port)
	ide.compile(true)
	await until(func(): return not ide.busy, most)
	return said()


func one(b: ProtoBoard, kind: String, nth := 0) -> Dictionary:
	return b.parts.filter(func(d): return d.kind == kind)[nth]


func adapter() -> void:
	var b: ProtoBoard = main.boards[0]
	Builds.lay(b, "Bare chip")
	var chip: int = b.chips()[0].id
	var port: int = one(b, "serial").id
	check(b.sockets().map(func(d): return d.id) == [port], "the cable goes into the adapter, not into the chip")
	main.open_bench(b)
	await frames(3)
	var ed: BoardEditor = main._editor
	ed._select(chip)
	await wait(0.5)
	check(not b.looks[chip].powered and ed._live.text.contains("No voltage at VCC"), "without the cable: %s" % ed._live.text.c_escape())
	check(b.plug(port, main.laptop), "cable in the adapter")
	check(await until(func(): return b.looks.has(chip) and b.looks[chip].powered, 3), "the chip runs on its 5 V")
	ed._select(port)
	await wait(0.3)
	check(ed._live.text.contains("Wired to the ATmega328P"), ed._live.text.c_escape())
	await shot("bare_adapter")
	var text: String = await upload("blink", port)
	check(sketchbook().target().kind == "atmega" and sketchbook()._ports.get_item_text(sketchbook()._ports.selected) == "ATmega328P on ttyUSB0", sketchbook()._ports.get_item_text(sketchbook()._ports.selected))
	await need(text.contains("Uploaded in"), "uploaded through the adapter: %s" % text.get_slice("\n", text.count("\n") - 1))
	check(await until(func(): return "blink 2" in str(b.logs[port]), 15), "the monitor hears it: %s" % str(b.logs[port]).left(40).c_escape())
	var led: int = one(b, "led").id
	check(await until(func(): return b.looks[led].level > 0.1, 3) and await until(func(): return b.looks[led].level < 0.01, 3), "the LED on D4 blinks")

	# Without its clock.
	b.remember(b.to_save())
	b.remove(one(b, "crystal").id)
	ed._select(chip)
	check(await until(func(): return ed._live.text.contains("no crystal"), 3), "no crystal: %s" % ed._live.text.c_escape())
	check(await until(func(): return main._toast.text.contains("has power but doesn't run"), 8), main._toast.text)
	b.restore(b.past.pop_back())
	check(await until(func(): return b.looks.has(chip) and b.looks[chip].powered, 3), "back in, it runs")
	# Without the resistor at RESET.
	var r := b.parts.filter(func(d): return d.kind == "resistor" and d.value == 10000.0)
	b.remember(b.to_save())
	b.remove(r[0].id)
	ed._select(chip)
	await wait(0.5)
	check(b.looks[chip].powered, "the chip's own pull-up keeps it running without the 10 k")
	b.restore(b.past.pop_back())
	# Without the capacitor at DTR nothing restarts it.
	b.remember(b.to_save())
	b.remove(b.parts.filter(func(d): return d.kind == "capacitor" and d.c == 5)[0].id)
	await wait(0.5)
	text = await upload("blink", port, 60)
	check(text.contains("the chip doesn't answer") and text.contains("DTR"), "without DTR: %s" % text.right(230).c_escape())
	b.restore(b.past.pop_back())
	# Its two lines the wrong way round.
	b.remember(b.to_save())
	for w in b.wires.filter(func(w): return w.c in [1, 2] and w.y == 4):
		b.remove(w.id)
	b.add_wire(Vector2i(1, 4), Vector2i(9, 14), "yellow")
	b.add_wire(Vector2i(2, 4), Vector2i(10, 14), "green")
	b.rebuild()
	await wait(0.5)
	text = await upload("blink", port, 60)
	check(text.contains("no chip on the serial adapter") and text.contains("wrong way round"), "crossed: %s" % text.c_escape())
	b.restore(b.past.pop_back())
	await wait(0.5)
	text = await upload("blink", port, 60)
	check(text.contains("Uploaded in"), "put right, it takes the sketch again")
	ed.close()


## Orders what the Circuits program shows, puts everything on it and solders it.
func made_of(c: Pcb) -> CircuitBoard:
	var b := await have_made()
	for i in c.parts.size():
		b.solder(b.fit_part(i))
	check(b.parts.size() == c.parts.size() and b.dry_pins() == 0, "%d parts, all soldered" % b.parts.size())
	return b


## A design made without the mouse, as a board on the bench with everything on it.
func quick(c: Pcb, at: Vector3) -> CircuitBoard:
	c.shrink()
	var left := c.route()
	var s := c.state()
	check(left == 0 and s.faults.is_empty() and s.notes.is_empty(), "%s: routed on %s by %s mm %s %s" % [c.name, Ui.num(c.w), Ui.num(c.h), s.faults.map(func(f): return f.text), s.notes])
	var b: CircuitBoard = main.add_pcb(JSON.parse_string(JSON.stringify(c.to_save())))
	b.put_down(at, 0.0)
	for i in c.parts.size():
		b.solder(b.fit_part(i))
	return b


## The nets of a new part with a light on a pin of the first one.
func light(c: Pcb, pin_: String) -> void:
	var r := c._add_near(0, "resistor", pin_)
	c.connect_pins(0, pin_, r, "1")
	var d := c._add_near(0, "led", "2", r)
	c.connect_pins(r, "2", d, "A")
	c.connect_pins(0, "GND", d, "K")


func module() -> void:
	main.bank.money = 100.0
	main.open_laptop(main.laptop)
	main.laptop.desk.show_app("Circuits")
	await frames(3)
	await desk_click(button(circuits(), "New design"))
	var a := circuits()
	var c := a.pcb
	c.w = 50.0
	c.h = 32.0
	c.touch()
	a.add_part("c3wroom")
	await frames(2)
	check(c.antenna(0).end.y < 1.0 and not c.muffled(0), "its antenna sticks out over the edge")
	check(button(a._about[0], "Add what it needs") != null, a._about[0].get_child(1).text)
	await desk_click(button(a._about[0], "Add what it needs"))
	check(c.parts.size() == 9 and c.lacks(0).is_empty(), "eight parts around it: %s" % [c.parts.slice(1).map(func(d): return Pcb.what_is(d))])
	check(c.nets().has("5V") and c.nets().has("3V3") and c.nets().has("GND"), "%s" % [c.nets()])
	await desk_click(button(a, "Undo"))
	check(c.parts.size() == 1, "Undo takes all of it back")
	await desk_click(button(a, "Redo"))
	light(c, "IO4")
	a._changed()
	a.schematic.arrange()
	a.schematic.show_all()
	await frames(2)
	await shot("bare_schematic")
	await tab("Board")
	await desk_click(button(a, "Fit the board to the parts"))
	await desk_click(button(a, "Route the rest"))
	var s := c.state()
	await shot("bare_module")
	await need(s.open.is_empty() and s.faults.is_empty() and s.notes.is_empty(), "%s on %s by %s mm" % [AppCircuits.verdict(s), Ui.num(c.w), Ui.num(c.h)])
	# Copper under the antenna costs reach.
	c.parts[0].y += 12.7
	c.touch()
	check(c.muffled(0) and c.state().notes.size() == 1, "%s" % [c.state().notes])
	var bad: CircuitBoard = main.add_pcb(JSON.parse_string(JSON.stringify(c.to_save())))
	check(main.network.gain_of(bad, "c3wroom", "U1") < -10.0, "with copper under it: %.0f dB" % main.network.gain_of(bad, "c3wroom", "U1"))
	c.parts[0].y -= 12.7
	c.touch()
	var b := await made_of(c)
	var chip: int = b.chips()[0].id
	var port: int = b.part_at("J1").id
	main.network.tick()
	check(not b.muffled("U1") and main.network.gain_of(b, "c3wroom", "U1") > 0.0, "a good antenna")
	check(b.plug(port, main.laptop), "cable in its USB socket")
	check(await until(func(): return b.looks.has(chip) and b.looks[chip].powered, 3), "it runs: %.2f V" % b.looks[chip].volts)
	main.open_bench(b)
	await frames(3)
	main._editor._select(port)
	await wait(0.3)
	check(main._editor._live.text.contains("Wired to the ESP32-C3 module"), main._editor._live.text.c_escape())
	await shot("bare_module_made")
	var text: String = await upload("blink", port, 300)
	await need(text.contains("Uploaded in"), "%s: %s" % [sketchbook()._ports.get_item_text(sketchbook()._ports.selected), text.get_slice("\n", text.count("\n") - 1)])
	check(await until(func(): return "blink 3" in str(b.logs[port]), 25), "it blinks: %s" % str(b.logs[port]).right(30).c_escape())
	var led: int = b.part_at("D1").id
	check(await until(func(): return b.looks[led].level > 0.1, 3) and await until(func(): return b.looks[led].level < 0.01, 3), "and so does its LED")
	b.logs[port] = ""
	var sw: int = b.parts.filter(func(d): return d.has("ref") and c.parts[c.find(d.ref)].nets.values().has("EN") and d.kind == "button")[0].id
	b.set_input(sw, 1.0)
	await wait(0.5)
	check(not b.looks[chip].powered and b.looks[chip].trouble == "held", "RESET pressed: %s" % main._editor.BARE[b.looks[chip].trouble])
	b.set_input(sw, 0.0)
	check(await until(func(): return "blink 1\r" in str(b.logs[port]), 15), "and let go: it starts again")
	main._editor.close()


func buttons() -> void:
	var ed: BoardEditor
	# The ESP32 module: with BOOT held through a restart, it waits for a sketch.
	var c := Pcb.new()
	c.name = "ESP32"
	c.add("wroom32")
	c.give(0)
	light(c, "IO4")
	var b := quick(c, World.BENCH_AT + Vector3(0.02, World.BENCH_TOP + 0.003, 0.12))
	main.boards[0].put_down(World.BENCH_AT + Vector3(0.3, World.BENCH_TOP + 0.003, -0.1), 0.0)
	var chip: int = b.chips()[0].id
	var first := pad(c, "J1", "1")
	var port := b.add_part(b.plug_at("serial", Vector2i(first, CircuitBoard.CONTACT)))
	check(port > 0 and b.pins_of(b.find(port)).DTR.x == first, "the adapter goes onto the six pins")
	check(b.plug(port, main.laptop), "cable in the adapter")
	check(await until(func(): return b.looks.has(chip) and b.looks[chip].powered, 3), "it runs: %.2f V" % b.looks[chip].volts)
	main.open_bench(b)
	await frames(3)
	ed = main._editor
	await shot("bare_wroom")
	var text: String = await upload("blink", port, 300)
	check(text.contains("the chip doesn't answer") and text.contains("Keep it pressed"), "not waiting for a sketch: %s" % text.right(260).c_escape())
	var boot: int = b.parts.filter(func(d): return d.kind == "button" and c.parts[c.find(d.ref)].nets.values().has("IO0"))[0].id
	var reset: int = b.parts.filter(func(d): return d.kind == "button" and c.parts[c.find(d.ref)].nets.values().has("EN"))[0].id
	var at := func(id: int) -> Vector2: return ed.cam.unproject_position(b.to_global(b.place(c.area_of(c.find(b.find(id).ref)).get_center() / Pcb.P)))
	main.open_bench(b) if main.mode != "bench" else null
	await frames(3)
	await click_at(at.call(boot))
	check(ed.selected == boot and is_instance_valid(ed._kept) and not ed._kept.button_pressed, "clicked the button at IO0")
	await click_at(ed._kept.get_global_rect().get_center())
	check(await until(func(): return b.looks[boot].level > 0.5, 2), "it stays pressed")
	await click_at(at.call(reset))
	check(await until(func(): return b.looks[chip].trouble == "loader", 3), "RESET, and the chip waits for a sketch")
	ed._select(chip)
	await wait(0.3)
	check(ed._live.text.contains("Waits for a sketch"), ed._live.text.c_escape())
	await click_at(at.call(boot))
	check(await until(func(): return b.looks[boot].level < 0.5, 2) and not ed._kept.button_pressed, "one more click lets the button go")
	check(b.looks[chip].trouble == "loader", "it still waits")
	text = await upload("blink", port, 300)
	await need(text.contains("Uploaded in") and text.contains("restart the chip"), "taken: %s" % text.get_slice("\n", text.count("\n") - 1))
	await click_at(at.call(reset))
	check(await until(func(): return "blink 2" in str(b.logs[port]), 20), "after RESET it runs: %s" % str(b.logs[port]).right(30).c_escape())
	var led: int = b.part_at("D1").id
	check(await until(func(): return b.looks[led].level > 0.1, 3) and await until(func(): return b.looks[led].level < 0.01, 3), "the LED blinks")
	ed.close()
	b.unplug(port)
	# The flat ATmega.
	c = Pcb.new()
	c.name = "Flat"
	c.add("atmega_tqfp")
	c.give(0)
	light(c, "D4")
	b = quick(c, World.BENCH_AT + Vector3(0.02, World.BENCH_TOP + 0.003, -0.12))
	port = b.add_part(b.plug_at("serial", Vector2i(pad(c, "J1", "1"), CircuitBoard.CONTACT)))
	check(b.plug(port, main.laptop), "the adapter on the flat ATmega's pins")
	await wait(0.5)
	text = await upload("blink", port, 100)
	check(text.contains("Uploaded in"), "which needs no button: %s" % text.get_slice("\n", text.count("\n") - 1))
	check(await until(func(): return "blink 2" in str(b.logs[port]), 15), "and runs")
	check(b.payload_mass() < 0.03, "%.1f g with the adapter on it" % (b.payload_mass() * 1000.0))
	# It comes back from the save file as it was.
	var copy := CircuitBoard.new(JSON.parse_string(JSON.stringify(b.design)))
	copy.from_save(JSON.parse_string(JSON.stringify(b.to_save())))
	check(copy.parts.size() == b.parts.size() and copy.chips().size() == 1, "saved with everything on it")
	copy.free()


## Reads files with a program that shares nothing with the game, and compares what they join.
func read_back(c: Pcb, zip: String) -> void:
	var made := c.made()
	var all := c.pads()
	var out := {"w": c.w, "h": c.h, "fill": c.ground() if c.fill else "", "tracks": c.tracks, "vias": c.vias, "pads": range(all.size()).map(func(i): return {"x": all[i].x, "y": all[i].y, "w": all[i].w, "h": all[i].h, "hole": all[i].hole, "round": all[i].round, "net": all[i].net, "copper": made[i]})}
	var told := zip.get_basename() + ".json"
	var f := FileAccess.open(told, FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	var says := []
	var code := OS.execute("python3", [ProjectSettings.globalize_path("res://../tools/check_gerber.py"), told, zip, zip.get_basename() + ".png"], says, true)
	check(code == 0, "%s: %s" % [c.name, str(says[0]).strip_edges().right(300)])


func gerber() -> void:
	# With the button first.
	Builds.lay(main.boards[0], "Rocket logger")
	var c := await make_design(main.boards[0], "Gerber logger")
	c.route()
	await tab("Order")
	await shot("bare_order")
	await desk_click(button(circuits()._order, "Save the files for a real factory"))
	var zip := Paths.downloads().path_join("Gerber_logger-gerber.zip")
	await need(FileAccess.file_exists(zip), "saved: %s" % main._toast.text.right(60))
	var r := ZIPReader.new()
	r.open(zip)
	check(r.get_files().size() == 8 and r.get_files().has("Gerber_logger-F_Cu.gtl"), "%s" % [r.get_files()])
	print(r.read_file("Gerber_logger-parts.csv").get_string_from_utf8())
	r.close()
	read_back(c, zip)
	# Every ready-made board, as it is and with small parts, and the bare chips with all around them.
	var n := 0
	for name_ in Builds.LIST:
		var b := ProtoBoard.new("full" if name_ in Builds.LARGE else "half")
		root.add_child(b)
		Builds.lay(b, name_)
		c = Pcb.from_board(b, name_)
		b.free()
		c.route()
		read_back(c, Gerber.save(c))
		c.repack_all()
		c.name += " small"
		c.tracks = []
		c.vias = []
		c.route()
		if c.state().faults.is_empty():  # tracks almost touching are one in the game, but not in the files
			read_back(c, Gerber.save(c))
			n += 1
	check(n >= 24, "%d of them with small parts" % n)
	for k in ["atmega", "atmega_tqfp", "c3wroom", "wroom32"]:
		c = Pcb.new()
		c.name = k
		c.add(k)
		c.give(0)
		c.shrink()
		c.route()
		read_back(c, Gerber.save(c))
	# Mistakes go out as they are: a track missing, and one across two others. No ground on the back.
	c.name = "Mistakes"
	c.tracks = c.tracks.filter(func(t): return t.net != "IO0")
	c.tracks.append({"net": "EN", "layer": 0, "x1": 2.0, "y1": 8.0, "x2": c.w - 2.0, "y2": 8.0, "w": 0.3})
	c.touch()
	check(c.state().faults.size() > 0 and c.state().open.size() > 0, "%d faults, %d open" % [c.state().faults.size(), c.state().open.size()])
	read_back(c, Gerber.save(c))
	c.name = "No ground"
	c.fill = false
	c.touch()
	read_back(c, Gerber.save(c))
