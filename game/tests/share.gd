extends "res://tests/kit.gd"
## Builds given away as files, and taken in on another computer. Parts: board, circuit, rocket, vehicle (each made and
## shared in one garage, opened and used in a new one that has nothing of it), bad (files that are broken or mean
## harm: none of them may be opened, or leave anything behind), look (pictures).

const HELLO := "// A lamp from another garage.\nconst int LAMP = 4;\n\nvoid setup() {\n  Serial.begin(115200);\n  pinMode(LAMP, OUTPUT);\n  digitalWrite(LAMP, HIGH);\n}\n\nvoid loop() {\n  Serial.println(\"hello from garage A\");\n  delay(200);\n}\n"

var away := ""  ## a folder that isn't the game's, like the player's desktop


func steps() -> void:
	away = ProjectSettings.globalize_path("res://").path_join("../build/shared_away_%s" % OS.get_environment("HH_PART")).simplify_path()
	DirAccess.make_dir_recursive_absolute(away)
	for f in DirAccess.get_files_at(away):
		DirAccess.remove_absolute(away.path_join(f))
	match OS.get_environment("HH_PART"):
		"board": await board()
		"circuit": await circuit()
		"rocket": await rocket()
		"vehicle": await vehicle()
		"bad": await bad()
		"look": await look()
		_:
			await board()
			await circuit()
			await rocket()
			await vehicle()
			await bad()


func sharing() -> Sharing:
	return Sharing.of(main)


func page() -> SharedPage:
	return main.laptop.desk.data.shared


func texts_of(n: Node) -> String:
	return "\n".join(n.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text))


func write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)


## A click on a button of the garage's own screen.
func press_button(text: String, within: Node = null) -> void:
	var b := button(within if within else sharing()._layer, text)
	if not check_there(b, text):
		return
	await click_at(b.get_global_rect().get_center())


func check_there(b: Button, text: String) -> bool:
	if b == null or b.disabled:
		check(false, "there is a button \"%s\" to press" % text)
		return false
	return true


## The file leaves this computer, and everything else stays behind: from here on it is somebody else's garage.
func other_computer(file: String) -> String:
	var out := away.path_join(file)
	DirAccess.copy_absolute(Paths.downloads().path_join(file), out)
	var old := main
	for sub in ["sketches", "circuits", "downloads", "shapes", "prints"]:
		DirAccess.rename_absolute(OS.get_user_data_dir().path_join(sub), OS.get_user_data_dir().path_join("%s_of_garage_a_%d" % [sub, Time.get_ticks_msec()]))
	DirAccess.remove_absolute(Paths.save_file())
	Prints.made = {}
	Prints._faces.clear()
	Prints._meshes.clear()
	Shape._files.clear()
	Shape.lent.clear()
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(5)
	await gone(old)
	for a in main.addons:
		if a is FirstSteps:
			a.leave()
	await wait(0.5)
	return out


func drop(path: String) -> void:
	root.files_dropped.emit(PackedStringArray([path]))
	await wait(0.4)


## Name and note, typed with real keys, and the file saved. Returns its name.
func give_away(name_: String, note_: String) -> String:
	var s := sharing()
	await click_at(s._name.get_global_rect().get_center())
	s._name.select_all()
	type_text(name_)
	await frames(4)
	await click_at(s._note.get_global_rect().get_center())
	type_text(note_)
	await frames(4)
	check(s._name.text == name_ and s._note.text == note_, "a name and a note can be typed: \"%s\", \"%s\"" % [s._name.text, s._note.text])
	await press_button("Save the file")
	await frames(3)
	var files := Array(DirAccess.get_files_at(Paths.downloads())).filter(func(f): return f.get_extension() == Shared.END)
	return files[0] if files else ""


func as_text(b: ProtoBoard) -> String:
	var out := []
	for d in b.parts:
		out.append("%s %s %s %s" % [d.kind, b.pins_of(d), d.get("value", ""), d.get("color", "")])
	for w in b.wires:
		out.append("wire %s" % [[w.c, w.y, w.c2, w.y2, w.color]])
	return "\n".join(out)


func upload(b: ProtoBoard, sketch: String) -> String:
	var chip: int = b.chips()[0].id
	b.plug(chip, main.laptop)
	b.logs[chip] = ""
	main.open_laptop()
	main.laptop.desk.show_app("Sketchbook")
	var ide: AppIde = main.laptop.desk.ide
	ide.refresh_ports()
	ide.open(sketch)
	await frames(5)
	await desk_click(ide._upload)
	await until(func(): return not ide.busy and ide._out.get_parsed_text() != "", 200)
	return ide._out.get_parsed_text()


# ---- a protoboard and its sketch

func board() -> void:
	var b: ProtoBoard = main.boards[0]
	write(Paths.sketches().path_join("hello_lamp/hello_lamp.ino"), HELLO)
	Builds.lay(b, "Blink")
	b.chips()[0]["sketch"] = "hello_lamp"
	var was := as_text(b)
	main.open_bench(b)
	await wait(0.4)
	await press_button("Share this board", main._editor)
	check(main.mode == "sharing" and sharing()._runs.values()[0].text == "hello_lamp", "the window knows which sketch is in the chip")
	check(texts_of(sharing()._layer).contains("password"), "and says that passwords in it go along")
	var file := await give_away("my lamp", "press nothing, it just glows")
	check(file == "my lamp.homehack", "a file lies in the downloads: " + file)
	check(texts_of(sharing()._layer).contains(file), "and the window says so")
	await press_button("Done")
	check(main.mode == "bench" and main._editor.board == b, "back at the board")

	var path := await other_computer(file)
	check(not DirAccess.dir_exists_absolute(Paths.sketches().path_join("hello_lamp")) and main.bank.count("led") == 10, "a new garage on another computer, without that sketch")
	main.bank.stock.led = 0
	var before := everything()
	await drop(path)
	check(main.mode == "laptop" and page().is_visible_in_tree() and page().build.trouble == "", "dropped on the window, it opens on the laptop")
	var said := texts_of(page())
	check(said.contains("my lamp") and said.contains("press nothing, it just glows") and said.contains("A protoboard with a sketch"), "with its name, its note and what it is")
	check(said.contains("It takes:") and said.contains("You don't have:"), "what it takes, and what is missing")
	check(page().find_children("*", "TextEdit", true, false)[0].text == HELLO.strip_edges(false, false), "and the sketch to read")
	check(everything().filter(func(f): return not f in before).size() == 1, "nothing but the file itself was written until now")
	check(button(page(), "Lay it out").disabled, "it can't be laid out without the parts")
	await desk_click(button(page(), "Put what is missing in the basket"))
	await frames(3)
	check(main.bank.basket == {"led": 1}, "the missing part goes into the basket: %s" % [main.bank.basket])
	main.bank.give("led", 1)
	var had: int = main.bank.count("resistor")
	page()._fill()
	await frames(3)
	await desk_click(button(page(), "Lay it out"))
	await wait(0.4)
	b = main.boards[0]
	check(main.mode == "bench" and as_text(b) == was, "the same board lies on the bench")
	check(main.bank.count("led") == 0 and main.bank.count("resistor") == had - 1 and main.bank.count("esp32c3") == 0, "its parts came out of the drawers")
	check(FileAccess.get_file_as_string(Paths.sketches().path_join("hello_lamp/hello_lamp.ino")) == HELLO, "the sketch is in Sketchbook")
	var out := await upload(b, "hello_lamp")
	check(out.contains("Uploaded"), "it compiles and goes into the chip" + ("" if out.contains("Uploaded") else ": " + out.right(500)))
	var led: Dictionary = b.parts.filter(func(d): return d.kind == "led")[0]
	check(await until(func(): return str(b.logs.get(b.chips()[0].id, "")).contains("hello from garage A"), 15), "the chip says what garage A wrote")
	check(await until(func(): return b.looks.get(led.id, {}).get("level", 0.0) > 0.2, 5), "and the lamp is lit")
	main.close_laptop()

	# Undo takes it all off again, and every part goes back.
	main.open_bench(b)
	await drop(path)
	check(main.mode == "bench" and main._editor.board == b and main._toast.text.contains("is in the downloads now"), "a file dropped while the workbench is open waits in the downloads: " + main._toast.text)
	main._editor.undo()
	check(b.parts.is_empty() and main.bank.count("led") == 1 and main.bank.count("resistor") == had, "undo clears the board, and the parts are back in the drawers")
	main._editor.close()

	# Not dropped on the window this time, but put into the folder while the game is in the background.
	DirAccess.copy_absolute(path, Paths.downloads().path_join("from a friend.homehack"))
	main.open_laptop()
	var data: AppData = main.laptop.desk.data
	main.laptop.desk.show_app("Sketchbook")
	await frames(3)
	await desk_click(main.laptop.desk._buttons["Data"])
	await frames(3)
	var names := range(data._files.item_count).map(func(i): return data._files.get_item_text(i))
	check("from a friend.homehack" in names, "a file that was put into the folder is in the list: %s" % [names])
	var rect := data._files.get_item_rect(names.find("from a friend.homehack"))
	var on: Vector2 = (data._files.global_position + rect.get_center()) / Vector2(Laptop.DESK)
	var l: Laptop = main.laptop
	await click_at(l.cam.unproject_position(l._glass.to_global(Vector3((on.x - 0.5) * l._screen.x, (0.5 - on.y) * l._screen.y, 0))))
	await frames(3)
	check(page().is_visible_in_tree() and texts_of(page()).contains("my lamp"), "and a click opens it")
	main.close_laptop()
	main.bank.stock.led = 0

	# A second time: the same sketch doesn't come twice, another one of that name gets a name of its own.
	var s := Shared.open(path)
	check(s.keep_sketches() == {"hello_lamp": "hello_lamp"}, "the same sketch isn't kept twice")
	write(Paths.sketches().path_join("hello_lamp/hello_lamp.ino"), "// mine\n")
	check(s.keep_sketches() == {"hello_lamp": "hello_lamp_2"} and FileAccess.get_file_as_string(Paths.sketches().path_join("hello_lamp/hello_lamp.ino")) == "// mine\n" \
		and FileAccess.get_file_as_string(Paths.sketches().path_join("hello_lamp_2/hello_lamp_2.ino")) == HELLO, "and never written over one of the player's")
	await drop(path)
	check(button(page(), "Lay it out").disabled and texts_of(page()).contains("You don't have"), "a second one needs its parts again")
	main.bank.free_parts = true
	b.add_part({"kind": "button", "c": 20, "y": 7, "rot": 0})  # there is work on the only board
	page()._fill()
	check(button(page(), "Lay it out").disabled and texts_of(page()).contains("needs an empty protoboard"), "and an empty board")
	main.close_laptop()

	# Parts out of old gadgets have values that the shelves have too, so a board with them can be shared.
	var rare := []
	for g in Gadgets.MODELS.values():
		for p in g.bits.values():
			var values: Array = Parts.INFO.get(p.kind, {}).get("values", [])
			if values and not values.any(func(v): return absf(v - p.value) <= v * 0.001):
				rare.append([p.kind, p.value])
	check(rare.is_empty(), "values of used parts are known %s" % [rare if rare else ""])

	# A speed controller knows its battery and its motor by their numbers, which are others on another board.
	var plan := ReadyMade.plan("RC car")
	var car := ProtoBoard.new(plan.size)
	car.next_id = 40
	for p in plan.parts + [{"kind": "lipo2s", "c": 0, "y": 3, "value": 2200.0}]:
		car.add_part(p.duplicate())
	for w in plan.wires:
		car.add_wire(Vector2i(w[0], w[1]), Vector2i(w[2], w[3]), w[4])
	var esc: Dictionary = car.parts.filter(func(d): return d.kind == "esc_car")[0]
	check(not Shared.from_board(car, "", "", {}).parts[1].has("mot"), "what was never decided stays open")
	esc.bat = car.parts[-1].id
	esc.mot = car.parts.filter(func(d): return d.kind == "motor380")[0].id
	var gone_over := Shared.read(Shared.from_board(car, "RC car", "", {}).to_text())
	var other := ProtoBoard.new(plan.size)
	check(gone_over.trouble == "" and gone_over.lay(other) and as_text(other) == as_text(car), "the board of an RC car comes through " + gone_over.trouble)
	esc = other.parts.filter(func(d): return d.kind == "esc_car")[0]
	check(esc.get("swap") == true and esc.bat == other.parts[-1].id and other.find(esc.mot).get("kind") == "motor380", "with its second battery and its motor on the controller, and the wires swapped")
	car.free()
	other.free()

	# What a player has set on a part goes along as well.
	var turned := ProtoBoard.new("full")
	for p in [{"kind": "xiao_sense", "c": 2, "y": 5, "rot": 0, "input": 0.31}, {"kind": "pot", "c": 20, "y": 4, "rot": 0, "input": 0.8}, {"kind": "buck", "c": 30, "y": 4, "rot": 0, "input": 6.5}]:
		check(turned.add_part(p) > 0, "a %s to set" % p.kind)
	gone_over = Shared.read(Shared.from_board(turned, "set", "", {}).to_text())
	check(gone_over.parts.map(func(p): return snappedf(p.input, 0.01)) == [0.31, 0.8, 6.5], "and what was set on a part stays set: %s%s" % [gone_over.parts.map(func(p): return p.input), gone_over.trouble])
	turned.free()

	# Every ready-made board goes there and back without a change.
	var odd := []
	for n in Builds.LIST:
		var one := ProtoBoard.new("full" if n in Builds.LARGE else "half")
		Builds.lay(one, n)
		var back := Shared.read(Shared.from_board(one, n, "", {}).to_text())
		var two := ProtoBoard.new(one.which)
		if back.trouble or not back.lay(two) or as_text(one) != as_text(two):
			odd.append(n + ": " + back.trouble)
		one.free()
		two.free()
	check(odd.is_empty(), "all %d ready-made boards come through whole %s" % [Builds.LIST.size(), odd if odd else ""])


# ---- a circuit board

func circuit() -> void:
	write(Paths.sketches().path_join("hello_lamp/hello_lamp.ino"), HELLO)
	var on := ProtoBoard.new("half")
	Builds.lay(on, "Blink")
	var c := Pcb.from_board(on, "Lamp board")
	on.free()
	c.shrink()
	c.route()
	c.color = "purple"
	c.thick = 0.8
	var b: CircuitBoard = main.add_pcb(JSON.parse_string(JSON.stringify(c.to_save())))
	b.put_down(World.BENCH_AT + Vector3(0.3, World.BENCH_TOP + 0.003, 0.1), 0.0)
	for i in c.parts.size():
		b.solder(b.fit_part(i))
	b.chips()[0]["sketch"] = "hello_lamp"
	main.open_bench(b)
	await wait(0.4)
	await press_button("Share this board", main._editor)
	check(sharing()._name.text == "Lamp board" and texts_of(sharing()._layer).contains("the design, as you ordered it"), "a circuit board is shared as its design")
	var file := await give_away("violet lamp", "small")
	await press_button("Done")
	var path := await other_computer(file)
	await drop(path)
	var said := texts_of(page())
	check(said.contains("The design of a circuit board") and said.contains("nothing wrong with it"), "the other garage sees what it is, and that it is in order")
	await desk_click(button(page(), "Keep the design"))
	await wait(0.4)
	var circuits: AppCircuits = main.laptop.desk.circuits
	check(circuits.is_visible_in_tree() and circuits.pcb.name == "violet lamp", "it is one of the player's designs now, and open")
	var got := Pcb.open("violet lamp")
	var want := c.to_save()
	want.name = "violet lamp"
	check(JSON.stringify(got.to_save(), "", true) == JSON.stringify(JSON.parse_string(JSON.stringify(want)), "", true) or same(got.to_save(), want), "the same in every track")
	main.close_laptop()

	b = main.add_pcb(got.to_save())
	b.put_down(World.BENCH_AT + Vector3(0.3, World.BENCH_TOP + 0.003, 0.1), 0.0)
	for i in got.parts.size():
		b.solder(b.fit_part(i))
	var out := await upload(b, "hello_lamp")
	check(out.contains("Uploaded"), "made and soldered, it takes the sketch that came with it")
	var led: Dictionary = b.parts.filter(func(d): return d.kind == "led")[0]
	check(await until(func(): return b.looks.get(led.id, {}).get("level", 0.0) > 0.2, 15), "and the lamp is lit")
	main.close_laptop()
	await drop(path)
	await desk_click(button(page(), "Keep the design"))
	await wait(0.3)
	check(circuits.pcb.name == "violet lamp 2" and Pcb.open("violet lamp") != null, "a second one gets a name of its own")
	main.close_laptop()


## The same up to the last digit that a file keeps.
func same(a: Variant, b: Variant) -> bool:
	if a is Dictionary and b is Dictionary:
		return a.size() == b.size() and a.keys().all(func(k): return b.has(k) and same(a[k], b[k]))
	if a is Array and b is Array:
		return a.size() == b.size() and range(a.size()).all(func(i): return same(a[i], b[i]))
	if (a is float or a is int) and (b is float or b is int):
		return absf(a - b) < 1e-6
	return a == b


# ---- a rocket

func rocket() -> void:
	var made := Rocketry.ready_made("Two stages")
	made.stages[1].color = 3
	made.clay = 50
	var fin := printed_fin()
	main.bank.designs["Skyhook"] = made.duplicate(true)
	made.stages[1].fin_part = fin
	main.bank.designs.Skyhook.stages[1].fin_part = fin
	main.bank.free_parts = true
	main.open_workshop(rocket_bench())
	await wait(0.4)
	await press_button("Skyhook", main._panel)
	await frames(3)
	await press_button("Share", main._panel)
	check(texts_of(sharing()._layer).contains("The designs of what you printed for it go along"), "the design of a printed part goes along, and the window says so")
	check(main.mode == "sharing" and sharing()._name.text == "Skyhook", "a design of one's own can be shared at the rocket workbench")
	var file := await give_away("skyhook", "pump to five")
	var text := FileAccess.get_file_as_string(Paths.downloads().path_join(file))
	check(not text.contains(fin) and text.contains("\"print1\"") and text.length() < 6000, "the file has how it is made, and is still small: %d bytes" % text.length())
	await press_button("Done")
	check(main.mode == "rocket", "back at the rocket")
	var path := await other_computer(file)
	await drop(path)
	var said := texts_of(page())
	check(said.contains("A rocket: ") and said.contains("You don't have:") and said.contains("pump to five"), "the other garage sees what it is, and what is missing")
	await desk_click(button(page(), "Keep the design"))
	await frames(4)
	check(main.bank.designs.has("skyhook") and texts_of(page()).contains("The Parts Bin sells one"), "it is among the player's designs, and the page says where to build it")
	check(texts_of(page()).contains("Print My fin in Shapes") and Shape.files() == ["My fin"], "the fin is one of the player's own shapes now: %s" % [Shape.files()])
	check(same(Rocketry.read(main.bank.designs.skyhook), made), "the same rocket")
	made.stages[1].fin_part = ""
	var parts := Rocketry.parts_of(made)
	parts.merge(Rocketry.liquids_of(made))
	for k in parts:
		main.bank.give(k, parts[k])
	main.close_laptop()
	main.open_workshop(rocket_bench())
	await wait(0.3)
	await press_button("skyhook", main._panel)
	await frames(3)
	check(texts_of(main._panel).contains("Missing: ") and texts_of(main._panel).contains("My fin") and button(main._panel, "Build it").disabled, "without the fins it can't be built")
	var white := printed_fin(Shape.open("My fin"), "ededea")
	main.bank.give(white, 3)
	check(white != fin, "fins of another color are other goods")
	main._panel._fill()
	await frames(3)
	await press_button("Build it", main._panel)
	await frames(3)
	made.stages[1].fin_part = white
	check(same(main.rocket.design, made), "built from the drawers of the new garage")
	main._panel.close()
	await wait(0.2)
	main.rocket.design.pressure = 5.0
	main.rocket.put_down(World.PAD_AT, 0.0)
	await wait(0.3)
	main.launch()
	var top := 0.0
	var end := Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < end and (top < 5.0 or main.rocket.flying):
		top = maxf(top, main.rocket.global_position.y)
		await process_frame
	check(top > 15.0, "and it flies: %.0f m" % top)


## A fin out of the player's own printer.
func printed_fin(s := Shape.new("fin"), color := "ff7a1a") -> String:
	var down := ShapeKit.lay("fin", s.values)
	return printed(s, "My fin", down, "pla", color)


func printed(s: Shape, name_: String, down := Vector3(0, 0, -1), stuff := "pla", color := "ff7a1a") -> String:
	return Prints.add({"name": name_, "mesh": Prints.keep(s.faces()), "role": s.role, "start": s.start, "values": s.values, "file": s.file, "steps": s.steps, "holes": s.holes_to_save(),
		"down": [down.x, down.y, down.z], "infill": 0.4, "stuff": stuff, "bands": [[0.0, color]], "grams": 5.0})


# ---- a robot on printed wheels

## Wheels with a hole cut into them by hand, and a plate from an STL file with a hole for a screw.
func odd_parts() -> Array:
	var wheel := Shape.new("wheel")
	var cut := Shape.new_step("round", "top", true)
	cut.merge({"x": 14.0, "wide": 8.0}, true)
	wheel.steps.append(cut)
	wheel.changed()
	var plate := Shape.new("")
	var slab := Shape.new_step("box", "top", false)
	slab.merge({"w": 40.0, "h": 20.0, "high": 3.0}, true)
	plate.steps.append(slab)
	plate.changed()
	plate.name = "slab"
	var from_file := Shape.new("stl")
	from_file.file = plate.export_stl()
	var hole := Shape.new_step("hole", "top", true)
	hole.x = 10.0
	from_file.steps.append(hole)
	from_file.changed()
	return [wheel, from_file]


func vehicle() -> void:
	var v := Vehicles.of(main)
	var f := v.make("Robot")
	var shapes := odd_parts()
	var wheel := printed(shapes[0], "My wheel", Vector3(0, 0, -1), "flex")
	var plate := printed(shapes[1], "My plate")
	check(Prints.made[plate].holes.size() == 2, "the plate from a file has its hole")
	for p in f.pieces:
		if p.kind == "wheel_65":
			p.kind = wheel
	var on := f.add_piece({"kind": plate, "at": Transform3D(Basis(), Vector3(0, 0.03, 0.03))})
	f.hold(f.pieces.filter(func(p): return p.kind == "plate_100")[0].id, on, "glue", Vector3(0, 0.0285, 0.03), Vector3.UP)
	f.rebuild()
	f.board.chips()[0]["sketch"] = "robot"
	f.put_down(Vector3(1.0, 0.0, 6.4), 0.0)
	await wait(0.5)
	var was: Dictionary = JSON.parse_string(JSON.stringify(Shared.from_frame(f, "x", "", {}).design))
	var wires := as_text(f.board)
	v.editor.open(f)
	await wait(0.3)
	await press_button("Share this vehicle", v.editor)
	check(main.mode == "sharing" and texts_of(sharing()._layer).contains("The designs of what you printed"), "a vehicle can be shared in the frame editor")
	var file := await give_away("rover", "runs on my wheels")
	var text := FileAccess.get_file_as_string(Paths.downloads().path_join(file))
	check(text.contains("\"print2\"") and not text.contains("print:") and text.contains("robot.ino"), "one file with frame, board, sketch and printed parts: %d kB" % (text.length() / 1000))
	await press_button("Done")
	check(main.mode == "frame" and v.editor.frame == f, "back at the frame")
	f.pieces[-1].torn = true
	check(Shared.not_yet(f) != "", "a broken one has to be repaired first")
	f.pieces[-1].erase("torn")
	v.editor.close()

	var path := await other_computer(file)
	v = Vehicles.of(main)
	await drop(path)
	var said := texts_of(page())
	check(said.contains("A vehicle of 11 pieces with a sketch") and said.contains("runs on my wheels") and said.contains("My wheel (Flexible filament, 40 % inside)"), "the other garage sees what it is, and what has to be printed")
	check(said.contains("keep the shapes in Shapes, and print them yourself") and button(page(), "Build it").disabled, "it can't be built without the printed parts")
	check(Shape.files().is_empty() and DirAccess.get_files_at(Paths.prints()).is_empty(), "looking at it has written nothing")
	await desk_click(button(page(), "Keep the shapes"))
	await frames(4)
	check(Shape.files() == ["My plate", "My wheel"], "the shapes are among the player's own: %s" % [Shape.files()])
	await desk_click(button(page(), "Keep the shapes"))
	await frames(4)
	check(Shape.files().size() == 2, "kept twice, they are still two")
	var mine := printed(Shape.open("My wheel"), "My wheel", Vector3(0, 0, -1), "flex", "ededea")
	var flat := printed(Shape.open("My plate"), "My plate", Vector3(0, 0, -1), "petg", "ededea")
	check(mine != wheel and page().build.prints.keys().any(func(g): return Prints.made[g].mesh == Prints.made[mine].mesh), "printed here, a wheel has the same shape")
	main.bank.give(mine, 2)
	main.bank.give(flat, 1)
	for k in page().build.needs():
		if not Prints.is_print(k):
			main.bank.give(k, page().build.needs()[k])
	page()._fill()
	await frames(4)
	var before: int = main.boards.size()
	await desk_click(button(page(), "Build it"))
	await wait(0.5)
	f = main.player.held as Frame
	check(f != null and f.board != null and main.boards.size() == before + 1, "it is built, and in the player's hands")
	if f == null:
		return
	check(main.bank.count(mine) == 0 and main.bank.count(flat) == 0 and main.bank.count("gearmotor") == 0, "out of the drawers, with wheels of another color")
	var now: Dictionary = JSON.parse_string(JSON.stringify(Shared.from_frame(f, "x", "", {}).design).replace(mine, wheel).replace(flat, plate))
	check(same(now, was) and as_text(f.board) == wires, "every piece, joint, part and wire is where it was")
	check(f.groups().size() == 1 and f.sim.snaps().size() > 0, "it holds together, and its printed parts count as such")
	check(AppIde.sketches().has("robot"), "its sketch is in the Sketchbook")
	await tap(KEY_E)
	await wait(1.5)
	check(main.player.held == null and f.global_position.y > 0.01 and f.pieces.size() == 11, "it stands on its wheels")


func rocket_bench() -> RocketBench:
	var f: RocketBench = main.add_furniture("bench_rocket")
	f.put_down(Vector3(1.6, 0.0, 7.0), 0.0)
	main.rocket.put_down(Vector3(2.9, 0.02, 7.5), 0.0)
	return f


# ---- broken files, and files that mean harm

## Every file and folder the game has, with its size.
func everything(dir := OS.get_user_data_dir()) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if not dir.contains("logs") and not dir.contains("cache"):
			out.append("%s %d" % [dir.path_join(f), FileAccess.get_file_as_bytes(dir.path_join(f)).size()])
	for d in DirAccess.get_directories_at(dir):
		out.append(dir.path_join(d))
		if not DirAccess.open(dir).is_link(d):
			out.append_array(everything(dir.path_join(d)))
	return out


func good_board() -> Dictionary:
	var b := ProtoBoard.new("half")
	Builds.lay(b, "Blink")
	var s := Shared.from_board(b, "good", "", {})
	b.free()
	s.sketches = {"lamp": {"lamp.ino": HELLO}}
	s.parts[0].sketch = "lamp"
	return JSON.parse_string(s.to_text())


func good_circuit() -> Dictionary:
	var b := ProtoBoard.new("half")
	Builds.lay(b, "Blink")
	var c := Pcb.from_board(b, "good")
	b.free()
	c.route()
	var s := Shared.new()
	s.what = "pcb"
	s.name = "good"
	s.design = c.to_save()
	s.sketches = {"lamp": {"lamp.ino": HELLO}}
	s.chips = {c.parts[0].ref: "lamp"}
	return JSON.parse_string(s.to_text())


func good_rocket() -> Dictionary:
	return JSON.parse_string(Shared.from_rocket(Rocketry.ready_made("Bottle under motor"), "good", "").to_text())


func good_vehicle() -> Dictionary:
	var f := Vehicles.of(main).make("Robot")
	var goods := printed(odd_parts()[0], "Good wheel")
	for p in f.pieces:
		if p.kind == "wheel_65":
			p.kind = goods
	f.rebuild()
	var s := Shared.from_frame(f, "good", "", {})
	Vehicles.of(main).drop_frame(f)
	return JSON.parse_string(s.to_text())


## A few bytes that become hundreds of megabytes.
func bomb() -> String:
	var nothing := PackedByteArray()
	nothing.resize(200_000_000)
	return Marshalls.raw_to_base64(nothing.compress(FileAccess.COMPRESSION_DEFLATE))


## A good file with one thing changed. `at` is the way to it: ["parts", 0, "kind"].
func but(good: Dictionary, at: Array, to: Variant) -> String:
	var d: Dictionary = good.duplicate(true)
	var on: Variant = d
	for k in at.slice(0, -1):
		on = on[k]
	on[at[-1]] = to
	return JSON.stringify(d)


func bad() -> void:
	var b := good_board()
	var c := good_circuit()
	var r := good_rocket()
	var v := good_vehicle()
	var hub := func(at: Array, to: Variant) -> String: return but(v, ["prints", "print1"] + at, to)
	var wheel_at: int = v.design.pieces.find_custom(func(p): return p.kind == "print1")
	var motor_at: int = v.design.pieces.find_custom(func(p): return p.has("part"))
	for g in [b, c, r, v]:
		check(Shared.read(JSON.stringify(g)).trouble == "", "a good %s is opened" % g.what)
	var sketch := func(code: String) -> String: return but(b, ["sketches", "lamp", "lamp.ino"], code)
	var files := {
		"nothing at all": "", "no JSON": "hello", "half a file": JSON.stringify(b).left(300), "a list": "[1, 2]", "another program's file": "{\"version\": 1}",
		"a very deep one": "[".repeat(200000), "a huge one": JSON.stringify(b) + " ".repeat(1_100_000), "a newer game's": but(b, ["homehacker"], 2), "version text": but(b, ["homehacker"], "1"), "version zero": but(b, ["homehacker"], 0),
		"unknown kind of build": but(b, ["what"], "scooter"), "kind as a list": but(b, ["what"], ["board"]), "a name that is a number": but(b, ["name"], 5),
		"parts as text": but(b, ["parts"], "all"), "a part that is a number": but(b, ["parts", 0], 7), "an unknown part": but(b, ["parts", 0, "kind"], "flux_capacitor"),
		"a part without a place": but(b, ["parts", 0], {"kind": "esp32c3"}), "a hole that isn't there": but(b, ["parts", 0, "c"], 29), "half a hole": but(b, ["parts", 0, "c"], 1.5), "a hole below zero": but(b, ["parts", 0, "c"], -3),
		"an endless number": JSON.stringify(b).replace("\"c\":3.0", "\"c\":1e999").replace("\"c\":3,", "\"c\":1e999,"), "two parts in one place": but(b, ["parts", 1], b.parts[0]), "legs too short": but(b, ["parts", 1, "c2"], 3.0),
		"a value that isn't sold": but(b, ["parts", 1, "value"], 0.001), "a color that isn't sold": but(b, ["parts", 2, "color"], "plaid"), "a controller on a battery as a motor": JSON.stringify(b).replace("\"kind\":\"resistor\"", "\"kind\":\"esc_car\",\"mot\":1"), "a board size": but(b, ["size"], "huge"),
		"a wire to nowhere": but(b, ["wires", 0, 2], 80), "a wire with four ends": but(b, ["wires", 0], [1, 4, 11, 4, "black", 3]), "a wire of no color": but(b, ["wires", 0, 4], "../x"), "ten thousand parts": but(b, ["parts"], range(10000).map(func(_i): return b.parts[0])),
		"a sketch it doesn't have": but(b, ["parts", 0, "sketch"], "other"),
		# Names that lead out of the sketches' folder, or into the shell that compiles them.
		"a sketch above the folder": but(b, ["sketches"], {"../../evil": {"../../evil.ino": "x"}}), "an absolute sketch": but(b, ["sketches"], {"/tmp/evil": {"/tmp/evil.ino": "x"}}), "two dots": but(b, ["sketches"], {"..": {"...ino": "x"}}),
		"a hidden sketch": but(b, ["sketches"], {".evil": {".evil.ino": "x"}}), "a name with a command": but(b, ["sketches"], {"$(touch evil)": {"$(touch evil).ino": "x"}}), "a name like an option": but(b, ["sketches"], {"--fqbn": {"--fqbn.ino": "x"}}),
		"a name with a line break": but(b, ["sketches"], {"lamp\n": {"lamp\n.ino": "x"}}), "a name with a quote": but(b, ["sketches"], {"a\"; b": {"a\"; b.ino": "x"}}), "an endless name": but(b, ["sketches"], {"a".repeat(300): {"a".repeat(300) + ".ino": "x"}}),
		"a file above its sketch": but(b, ["sketches", "lamp", "../other/other.ino"], "x"), "orders for the compiler": but(b, ["sketches", "lamp", "build_opt.h"], "-wrapper /bin/sh,-c,evil"), "the same in capitals": but(b, ["sketches", "lamp", "Build_Opt.H"], "-wrapper evil"), "in other capitals": but(b, ["sketches", "lamp", "BUILD_OPT.h"], "-wrapper evil"),
		"settings for the compiler": but(b, ["sketches", "lamp", "sketch.yaml"], "profiles:"), "a table of partitions": but(b, ["sketches", "lamp", "partitions.csv"], "x"), "a program": but(b, ["sketches", "lamp", "run.sh"], "x"), "a file with a line break": but(b, ["sketches", "lamp", "a.h\n"], "x"), "assembler": but(b, ["sketches", "lamp", "a.S"], ".incbin \"/etc/passwd\""),
		"a sketch that is a number": but(b, ["sketches", "lamp", "lamp.ino"], 5), "a sketch without its main file": but(b, ["sketches"], {"lamp": {"other.ino": "x"}}), "an endless sketch": sketch.call("x".repeat(100_001)), "a hundred sketches": but(b, ["sketches"], many()),
		# Sketches that read the files of the computer that compiles them.
		"reads a file": sketch.call("#include \"/etc/passwd\"\n"), "reads one above": sketch.call("#include \"../../../secret.h\"\n"), "reads one in brackets": sketch.call("  #  include </dev/zero>\n"), "hides it in a macro": sketch.call("#define X \"/etc/passwd\"\n#include X\n"),
		"hides it over two lines": sketch.call("#inc\\\nlude \"/etc/passwd\"\n"), "with a space behind the backslash": sketch.call("#inc\\ \nlude \"/etc/passwd\"\n"), "hides it behind a remark": sketch.call("#/**/include \"/etc/passwd\"\n"), "behind a false string": sketch.call("\"/*\"\n#/**/include X\n\"*/\"\n"), "writes it another way": sketch.call("%:include \"/etc/passwd\"\n"),
		"embeds it": sketch.call("const char x[] = {\n#embed \"/etc/passwd\"\n};\n"), "takes it with assembler": sketch.call("__asm__(\".inc\" \"bin \\\"/etc/passwd\\\"\");\n"), "glues asm together": sketch.call("#define P(a,b) a##b\nP(as,m)(\".x\");\n"), "glues it another way": sketch.call("%:define P(a,b) a%:%:b\n"), "glues it with remarks": sketch.call("#define P(a,b) a/*\"*/##/*\"*/b\n"),
		"a section that isn't one": sketch.call("int x __attribute__((section(\".foo\\n.x \\\"/etc/passwd\\\"\"))) = 1;\n"), "one with another name for it": sketch.call("#define A __attribute__\nint x A((packed));\n"), "a harmless word that isn't": sketch.call("#define packed section(\"x\")\nint x __attribute__((packed));\n"),
		"a section of the new kind": sketch.call("[[gnu::section(\".foo\")]] int x;\n"), "one from the chip maker": sketch.call("_SECTION_ATTR_IMPL(\"x\", 1) int x;\n"), "a chip maker's assembler": sketch.call("int x = RV_READ_CSR(mstatus; .incbin \"/etc/passwd\");\n"), "a pragma that opens files": sketch.call("#pragma GCC dependency \"/etc/passwd\"\n"),
		"old lines of a Mac": sketch.call("int a;\r#include \"/etc/passwd\"\r"),
		# Circuit boards and rockets.
		"no design": but(c, ["design"], null), "a board of a kilometre": but(c, ["design", "w"], 1e6), "a board of nothing": but(c, ["design", "h"], 0), "an unknown small part": but(c, ["design", "parts", 0, "pack"], "../x"), "a part turned too far": but(c, ["design", "parts", 0, "rot"], 9),
		"a pin that isn't there": but(c, ["design", "parts", 0, "nets"], {"NOPE": "GND"}), "two parts of one name": but(c, ["design", "parts", 1, "ref"], c.design.parts[0].ref), "a track on layer seven": but(c, ["design", "tracks", 0, "layer"], 7), "a track to nowhere": but(c, ["design", "tracks", 0, "x1"], 1e30), "a track as text": but(c, ["design", "tracks", 0], "x"),
		"a part far away": but(c, ["design", "parts", 0, "x"], 1e9), "a sketch for a part it doesn't have": but(c, ["chips"], {"U99": "lamp"}), "legs of a kilometre": but(c, ["design", "parts", 1, "span"], 100000),
		"a rocket of nothing": but(r, ["design", "stages"], []), "a rocket of a hundred stages": but(r, ["design", "stages"], range(100).map(func(_i): return r.design.stages[0])), "an unknown bottle": but(r, ["design", "stages", 0, "body"], "bottle_99"), "a bottle too full": but(r, ["design", "stages", 0, "fill"], 50), "less than nothing in it": but(r, ["design", "stages", 0, "fill"], -1),
		"a color that isn't there": but(r, ["design", "stages", 0, "color"], 99), "a color below zero": but(r, ["design", "stages", 0, "color"], -1), "a thousand fins": but(r, ["design", "stages", 0, "fins"], 1000), "fins of a kilometre": but(r, ["design", "stages", 0, "fin_size"], 1e5), "a motor in a bottle": but(r, ["design", "stages", 0, "motor"], "motor_c6"), "a delay nobody sells": but(r, ["design", "stages", 1, "delay"], 1),
		"a ton of clay": but(r, ["design", "clay"], 1000), "a printed fin": but(r, ["design", "stages", 0, "fin_part"], "print_1"), "a printed nose": but(r, ["design", "nose_part"], "../x"), "a printed bay": but(r, ["design", "bay_part"], 7), "a parachute of another kind": but(r, ["design", "chute"], "umbrella"), "a nose cone called no": but(r, ["design", "nose_cone"], "no"),
		# Vehicles and what is printed.
		"a wheel for a fin": JSON.stringify(r.merged({"prints": v.prints})).replace("\"fin_part\":\"\"", "\"fin_part\":\"print1\""), "a printed part that isn't there": but(v, ["design", "pieces", wheel_at, "kind"], "print9"), "one by its goods": but(v, ["design", "pieces", wheel_at, "kind"], "print:0123456789ab"),
		"a hundred printed parts": but(v, ["prints"], range(100).reduce(func(all, i): return all.merged({"print%d" % i: v.prints.print1}), {})), "one with a path for a name": but(v, ["prints"], {"../x": v.prints.print1}), "a printed part as text": but(v, ["prints", "print1"], "x"),
		"an unknown shape": hub.call(["start"], "../x"), "an unknown plastic": hub.call(["stuff"], "steel"), "filled with nothing": hub.call(["infill"], 0.0), "a wheel of a ton": hub.call(["grams"], 1e6), "standing on nothing": hub.call(["down"], [0, 0, 0]), "standing on text": hub.call(["down"], ["a", 0, 1]),
		"a color with a tail": hub.call(["bands"], [[0.0, "ffffff[/color]"]]), "a step of a kilometre": hub.call(["steps", 0, "x"], 1e6), "an unknown step": hub.call(["steps", 0, "kind"], "melt"), "far too many steps": hub.call(["steps"], range(101).map(func(_i): return v.prints.print1.steps[0])),
		"a shape cut to nothing": hub.call(["steps", 0, "wide"], 1900.0), "an outline of text": hub.call(["steps", 0], {"kind": "outline", "view": "top", "cut": true, "points": [["a", "b"]]}), "a file that isn't one": hub.call(["start"], "stl"),
		"an STL file of noise": JSON.stringify(v).replace("\"start\":\"wheel\"", "\"start\":\"stl\",\"stl\":\"QUJDRA==\""), "one that unpacks for ever": JSON.stringify(v).replace("\"start\":\"wheel\"", "\"start\":\"stl\",\"stl\":\"%s\"" % bomb()),
		"no pieces": but(v, ["design", "pieces"], []), "a piece nobody knows": but(v, ["design", "pieces", 0, "kind"], "warp_drive"), "a piece without a place": but(v, ["design", "pieces", 0, "at"], []), "a piece a kilometre away": but(v, ["design", "pieces", 0, "at", 0], 1000.0), "one that is turned by nothing": but(v, ["design", "pieces", 0, "at"], [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]),
		"a loose piece": but(v, ["design", "pieces", wheel_at, "at", 1], 0.9), "a motor that isn't wired": but(v, ["design", "pieces", motor_at, "part"], 77), "a motor that is the chip": but(v, ["design", "pieces", motor_at, "part"], 1), "a motor used twice": but(v, ["design", "pieces", motor_at], v.design.pieces[motor_at + 1]),
		"a frame of two boards": but(v, ["design", "pieces", 0, "kind"], "board"), "a frame without its board": but(v, ["design", "pieces", v.design.pieces.find_custom(func(p): return p.kind == "board"), "kind"], "plate_60"), "glued to nothing": but(v, ["design", "joints", 0, "b"], 99), "glued to itself": but(v, ["design", "joints", 0], {"a": 1, "b": 1, "how": "glue", "at": [0.0, 0.0, 0.0], "out": [0.0, 1.0, 0.0]}), "held by magic": but(v, ["design", "joints", 0, "how"], "magic"),
	}
	var before := everything()
	var opened := []
	var reasons := {}
	for n in files:
		var path := away.path_join("evil.homehack")
		write(path, files[n])
		var s := Shared.open(path)
		if s.trouble == "" or s.parts or s.sketches or s.design or s.name:
			opened.append(n)
		reasons[s.trouble] = reasons.get(s.trouble, []) + [n]
	for why in reasons:
		print("  %s\n        %s" % [why, ", ".join(reasons[why])])
	check(opened.is_empty(), "%d broken and malicious files, none of them opened%s" % [files.size(), "" if opened.is_empty() else ", but: %s" % [opened]])
	# The check itself can't be kept busy.
	var slowest := 0
	for piece in ["#", "# ", "\\ ", "pragma ", "#define ", "__attribute__((packed)) ", "_", "[[", "\"##", "#include <a.h> ", "/*", "\n"]:
		var began := Time.get_ticks_msec()
		Shared.read(sketch.call(piece.repeat(int(99000.0 / piece.length()))))
		slowest = maxi(slowest, Time.get_ticks_msec() - began)
	check(slowest < 1500, "the longest look at a sketch full of oddities takes %d ms" % slowest)
	write(away.path_join("evil.homehack"), files["orders for the compiler"])
	await drop(away.path_join("evil.homehack"))
	check(main.mode == "walk" and main._toast.visible and main._toast.text.contains("build_opt.h"), "dropped on the window, such a file is refused in plain words: " + main._toast.text)
	await drop(away.path_join("nothing_there.homehack"))
	await drop("/etc/passwd")
	check(everything() == before and not FileAccess.file_exists("/tmp/evil.ino"), "and not a single file was written")

	# One that lies in the downloads folder already.
	DirAccess.copy_absolute(away.path_join("evil.homehack"), Paths.downloads().path_join("evil.homehack"))
	main.open_laptop()
	main.laptop.desk.show_app("Data")
	await frames(4)
	main.laptop.desk.data.open("evil.homehack")
	await frames(4)
	check(texts_of(page()).contains("This file can't be used") and page().find_children("*", "Button", true, false).is_empty(), "in the downloads folder it says why, and has no buttons")
	main.close_laptop()
	DirAccess.remove_absolute(Paths.downloads().path_join("evil.homehack"))

	# What is only text stays text, and names of files stay in their folder.
	var s := Shared.read(but(b, ["name"], "../../../[b]x[/b]\n\u202egnp"))
	check(s.trouble == "" and not s.name.contains("\n") and not s.name.contains("\u202e") and not s.name.begins_with("."), "a tricky name loses its tricks: " + s.name)
	var file := s.save()
	check(file != "" and not file.contains("/") and FileAccess.file_exists(Paths.downloads().path_join(file)), "and becomes a file in the downloads: " + file)
	DirAccess.remove_absolute(Paths.downloads().path_join(file))
	s = Shared.read(but(b, ["sketches", "lamp", "lamp.ino"], "#include <Wire.h>\n  # include \"MakerParts.h\"\n//#include <Servo.h>\nint a; \u202e\n"))
	check(s.trouble == "" and not s.sketches.lamp["lamp.ino"].contains("\u202e"), "libraries are fine, and letters that turn the text around are taken out")
	var usual := "#pragma once\n#include <SPI.h>\n// http://www.gnu.org/licenses, GNU, an attribute\n#define LED 4\nstruct __attribute__((packed)) Packet { int a; } __attribute__((aligned(4)));\nvoid setup() { Serial.println(\"## Data ##\"); }\n"
	check(Shared.read(but(b, ["sketches", "lamp", "lamp.ino"], usual)).trouble == "", "and so is what sketches off the internet usually have")
	var examples := Array(DirAccess.get_directories_at("res://examples"))
	var refused := examples.filter(func(e): return Shared.read(but(b, ["sketches", "lamp", "lamp.ino"], FileAccess.get_file_as_string("res://examples/%s/%s.ino" % [e, e]))).trouble != "")
	check(refused.is_empty(), "all %d of the game's own sketches could be shared %s" % [examples.size(), refused if refused else ""])
	await scrambled([b, c, r, v])


func many() -> Dictionary:
	var out := {}
	for i in 100:
		out["lamp%d" % i] = {"lamp%d.ino" % i: "x"}
	return out


## Good files with one thing after the other replaced by something odd. Each is either refused or can be built.
func scrambled(good: Array) -> void:
	seed(4)
	var odd := [null, true, false, -1, 0, 1, 2.5, 99, 1e30, -1e30, "", "x", "../..", "GND", [], {}, [[]], {"kind": "led"}, "\u0000", "led", "esp32c3", "A1"]
	var refused := 0
	var built := 0
	for i in 1500:
		var d: Dictionary = good[i % good.size()].duplicate(true)
		var on: Variant = d
		var k: Variant = null
		while true:
			var keys: Array = on.keys() if on is Dictionary else range(on.size())
			k = keys.pick_random()
			if (on[k] is Dictionary or on[k] is Array) and not on[k].is_empty() and randf() < 0.9:
				on = on[k]
			else:
				break
		on[k] = odd.pick_random()
		var s := Shared.read(JSON.stringify(d))
		if s.trouble:
			refused += 1
			continue
		built += 1
		if built % 8 == 0:
			var n := Node3D.new()
			root.add_child(n)
			s.model(n)
			s.needs()
			n.free()
		if i % 200 == 0:
			await process_frame
	check(refused > 700 and built > 50, "of 1500 scrambled files %d were refused, and %d were harmless and could be built" % [refused, built])


func look() -> void:
	var b: ProtoBoard = main.boards[0]
	Builds.lay(b, "Night light")
	b.chips()[0]["sketch"] = "night_light"
	main.open_bench(b)
	await wait(0.6)
	await shot("share_1_bench")
	await press_button("Share this board", main._editor)
	await wait(0.4)
	await shot("share_2_window")
	var file := Shared.from_board(b, "Night light", "Gets brighter as it gets darker. Turn the number THRESHOLD down for a bright room.", {b.chips()[0].id: "night_light"}).save()
	sharing()._saved(file)
	await wait(0.3)
	await shot("share_3_saved")
	sharing()._done()
	main._editor.close()
	main.open_laptop()
	main.laptop.desk.show_app("Data")
	main.laptop.desk.data.open(file)
	await wait(1.5)
	await shot("share_4_board")
	main.bank.free_parts = true
	var logger := ProtoBoard.new("half")
	Builds.lay(logger, "Rocket logger")
	var c := Pcb.from_board(logger, "Rocket logger")
	logger.free()
	c.shrink()
	c.route()
	var s := Shared.new()
	s.what = "pcb"
	s.name = "Rocket logger"
	s.design = c.to_save()
	main.laptop.desk.data.open(s.save())
	await wait(1.5)
	await shot("share_5_circuit")
	main.bank.free_parts = false
	main.laptop.desk.data.open(Shared.from_rocket(Rocketry.ready_made("Two stages"), "Skyhook", "Pump to 5 bar.").save())
	await wait(1.5)
	await shot("share_6_rocket")
	var f := Vehicles.of(main).make("Robot")
	var wheel := printed(odd_parts()[0], "Wheel with a hole", Vector3(0, 0, -1), "flex")
	for p in f.pieces:
		if p.kind == "wheel_65":
			p.kind = wheel
	f.rebuild()
	var robot := Shared.from_frame(f, "Rover", "Runs on wheels of my own. Print them in flexible filament.", {f.board.chips()[0].id: "robot"})
	main.laptop.desk.data.open(robot.save())
	await wait(1.5)
	await shot("share_9_vehicle")
	Vehicles.of(main).drop_frame(f)
	write(Paths.downloads().path_join("bad.homehack"), "{}")
	main.laptop.desk.data.open("bad.homehack")
	await wait(0.4)
	await shot("share_7_bad")
	main.close_laptop()
	main.bank.designs["Skyhook"] = Rocketry.ready_made("Two stages")
	main.open_workshop(rocket_bench())
	await wait(0.4)
	await click_at(button(main._panel, "Skyhook").get_global_rect().get_center())
	await wait(0.4)
	await shot("share_8_rockets")
