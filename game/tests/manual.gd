extends "res://tests/kit.gd"
## The manual on the laptop. Parts: pages, that every page, link and picture leads somewhere, and that it can be
## searched and read with keys and clicks. code, that the little sketches in it compile. look, only pictures.

var app: AppManual


func steps() -> void:
	app = main.laptop.desk.manual
	var part := OS.get_environment("HH_PART")
	if part in ["", "pages"]:
		texts()
		await reading()
	if part in ["", "code"]:
		await code()
	if part == "look":
		await look()


func texts() -> void:
	var all := Manual.all()
	check(all.filter(func(a): return a.begins_with("page:")).size() >= 28, "%d pages, %d of them written by hand" % [all.size(), all.filter(func(a): return a.begins_with("page:")).size()])
	var kinds: Array = Parts.SHELVES.values().map(func(s): return s.keys()).reduce(func(a, b): return a + b)
	check(kinds.all(func(k): return Manual.has("part:" + k)), "one for each of the %d parts on the shelves" % kinds.size())
	check(Builds.LIST.keys().all(func(b): return Manual.has("board:" + b)), "and for each of the %d ready-made boards" % Builds.LIST.size())
	check(kinds.all(func(k): return Manual.page("part:" + k).text.contains(Parts.look_up(k).about)), "a part's page says what it does")
	var bare: Array = kinds.filter(func(k):
		var t: String = Manual.page("part:" + k).text
		return not (t.contains("## How to") or t.contains("## Good to know") or t.contains("circuit board") or t.contains("## Boards and sketches")))
	check(bare.is_empty(), "how to wire it, or which example has it wired" + (", but not %s" % [bare] if bare else ""))
	var lost := {}
	var pictures := {}
	var links := 0
	for a in all:
		for m in RegEx.create_from_string("\\]\\(([a-z]+:(?:[^()]|\\([^)]*\\))*)\\)").search_all(Manual.page(a).text):
			var to := m.get_string(1)
			links += 1
			if not leads(to):
				lost[to] = a
		for m in RegEx.create_from_string("!\\[[^\\]]*\\]\\(([^\\n]*)\\)").search_all(Manual.page(a).text):
			pictures[m.get_string(1)] = a
	check(lost.is_empty(), "all %d links lead somewhere %s" % [links, lost if lost else ""])
	var empty := []
	for p in pictures:
		var n := Photo.model(p.get_slice(":", 1) if p.begins_with("part:") or p.begins_with("shop:") else p)
		root.add_child(n)
		if Photo.bounds(n).size.length() < 0.001:
			empty.append(p)
		root.remove_child(n)
		n.free()
	check(empty.is_empty(), "all %d pictures show something %s" % [pictures.size(), empty if empty else ""])

	var w := Manual.wiring("Rocket logger", Builds.plan("Rocket logger")[0].filter(func(d): return d.kind == "bmp280")[0])
	check(["SDA", "GPIO 6"] in w and ["SCL", "GPIO 7"] in w and ["VCC", "3V3"] in w, "the wiring of a sensor comes from its board: %s" % [w])
	w = Manual.wiring("Blink", Builds.plan("Blink")[0][2])
	check(w == [["long leg", "resistor, 220 ohm, and from there to GPIO 4"], ["short leg", "GND"]], "and goes through a resistor: %s" % [w])

	for s in [["long leg", "part:led"], ["parachute", "page:flight_logger"], ["wifi password", "page:wifi"], ["bmp280", "part:bmp280"], ["mqtt", "page:server"], ["money", "page:money"], ["smd", "page:small_parts"], ["LED", "part:led"], ["burnt", "page:trouble"], ["battle bot", "page:battle_bots"]]:
		var found := Manual.search(s[0])
		check(s[1] in found.slice(0, 4), "\"%s\" finds %s%s" % [s[0], s[1], "" if s[1] in found.slice(0, 4) else ", but %s" % [found.slice(0, 5)]])
	check(Manual.search("xyzzy").is_empty(), "and nonsense finds nothing")


func leads(to: String) -> bool:
	var what := to.get_slice(":", 1)
	match to.get_slice(":", 0):
		"page", "part", "board": return Manual.has(to)
		"sketch": return FileAccess.file_exists("res://examples/%s/%s.ino" % [what, what])
		"shop": return Goods.known(what)
		"app": return main.laptop.desk._apps.has(what)
		"start": return what.to_int() < Lessons.PARTS.size()
		"strips": return ProtoBoard.SIZES.has(what)
		"rocket": return Rocketry.READY.has(what)
		"pcb": return Builds.LIST.has(what)
	return false


## Where a line of the list is on the screen.
func line(at: String) -> Vector2:
	var r := app._list.get_item_area_rect(app._items[at])
	r.position -= Vector2(0, app._list.get_scroll().y)
	return on_glass(app._list.global_position + r.get_center())


func on_glass(p: Vector2) -> Vector2:
	var l: Laptop = main.laptop
	var on := p / Vector2(Laptop.DESK)
	return l.cam.unproject_position(l._glass.to_global(Vector3((on.x - 0.5) * l._screen.x, (0.5 - on.y) * l._screen.y, 0)))


func texts_of(n: Node) -> String:
	return "\n".join(n.find_children("*", "RichTextLabel", true, false).map(func(t): return t.get_parsed_text()))


func reading() -> void:
	main.open_laptop()
	await wait(0.3)
	check(app.is_visible_in_tree() and app.at == Manual.HOME, "the laptop opens on the manual's first page")
	await click_at(line("page:battery") if app._items["page:battery"].get_parent().collapsed == false else line("page:first_led"))
	check(app.at == "page:first_led", "a click in the list opens a page")
	check(texts_of(app._page).contains("Current only goes in at the long leg"), "and its text")
	await desk_click(app._find)
	type_text("barometer")
	await wait(0.2)
	check(app.at == "" and texts_of(app._page).contains("BMP280 barometer"), "typing searches")
	await tap(KEY_ENTER)
	await wait(0.2)
	check(app.at == "part:bmp280", "Enter opens the best page: " + app.at)
	check(texts_of(app._page).contains("GPIO 6") and texts_of(app._page).contains("rocket_logger"), "with the wiring and the sketches")
	app._scroll.ensure_control_visible(button(app._page, "Show it in the Parts Bin"))
	await frames(3)
	await desk_click(button(app._page, "Show it in the Parts Bin"))
	await wait(0.3)
	var shop: PageShop = main.laptop.desk.browser._sites.get("partsbin")
	check(shop != null and shop.is_visible_in_tree() and shop.shown() == ["bmp280"], "a button leads to it in the shop")
	await desk_click(main.laptop.desk._buttons["Manual"])
	await desk_click(app._back)
	check(app.at == "page:first_led", "Back goes back")
	app.open("sketch:night_light")
	check(main.laptop.desk._apps["Sketchbook"].visible and main.laptop.desk.ide.sketch == "night_light", "the name of a sketch opens it")
	main.laptop.desk.show_app("Manual")
	app.open(Manual.HOME)
	await frames(3)
	await desk_click(button(app._page, "Show me the first steps"))
	var fs: FirstSteps = main.addons.filter(func(a): return a is FirstSteps)[0]
	check(fs.on and main.mode == "walk", "and a button starts the first steps")
	fs.leave()


## All the little sketches at once, each in a namespace of its own.
func code() -> void:
	var includes := {}
	var all := ""
	var n := 0
	for a in Manual.all():
		var pieces: PackedStringArray = Manual.page(a).text.split("```")
		for i in range(1, pieces.size(), 2):
			if pieces[i].contains("void setup") and pieces[i].contains("void loop"):
				n += 1
				var body := PackedStringArray()
				for l in pieces[i].split("\n"):
					if l.begins_with("#include"):
						includes[l] = true
					else:
						body.append(l)
				all += "namespace part_%s {\n%s\n}\n" % [a.get_slice(":", 1), "\n".join(body)]
	var dir: String = Paths.sketches().path_join("manual_code")
	DirAccess.make_dir_recursive_absolute(dir)
	var f := FileAccess.open(dir.path_join("manual_code.ino"), FileAccess.WRITE)
	f.store_string("\n".join(includes.keys()) + "\n" + all + "void setup() {}\nvoid loop() {}\n")
	f.close()
	var b: ProtoBoard = main.boards[0]
	var chip := b.add_part({"kind": "esp32c3", "c": 0, "y": 6, "rot": 0})
	b.plug(chip, main.laptop)
	main.open_laptop()
	var ide: AppIde = main.laptop.desk.ide
	main.laptop.desk.show_app("Sketchbook")
	ide.open("manual_code")
	await frames(5)
	await desk_click(ide._upload)
	await until(func(): return not ide.busy and ide._out.get_parsed_text() != "", 110)
	var said := ide._out.get_parsed_text()
	check(n >= 14 and said.contains("Uploaded"), "the %d little sketches in it compile%s" % [n, "" if said.contains("Uploaded") else ": " + said.right(900)])


func look() -> void:
	main.open_laptop()
	await wait(0.5)
	var some := OS.get_environment("HH_PAGES").split(",", false)  # HH_PAGES=page:scrap,part:soil looks at these
	for a in some if some else PackedStringArray([Manual.HOME, "page:first_led", "page:protoboard", "page:own_rockets", "page:circuit_board", "part:bmp280", "part:led", "board:Weather station", "part:oled"]):
		app.open(a)
		await wait(1.0)
		await shot("manual_" + a.get_slice(":", 1).to_lower().replace(" ", "_"))
	if some:
		return
	# All the pictures of the pages written by hand, and of the ready-made boards, on one sheet.
	var keys := []
	for a in Manual.all():
		if not a.begins_with("part:"):
			for m in RegEx.create_from_string("!\\[[^\\]]*\\]\\(([^\\n]*)\\)").search_all(Manual.page(a).text):
				if ":" in m.get_string(1).trim_prefix("shop:").trim_prefix("part:") and not m.get_string(1) in keys:
					keys.append(m.get_string(1))
	for k in keys:
		Photo.of(k)
	await until(func(): return Photo._it._queue.is_empty() and Photo._it._now == "", 60)
	var sheet := Image.create_empty(6 * 330, ceili(keys.size() / 6.0) * 190, false, Image.FORMAT_RGB8)
	for i in keys.size():
		var one: Image = Photo.of(keys[i]).get_image()
		one.resize(320, 180, Image.INTERPOLATE_LANCZOS)
		sheet.blit_rect(one, Rect2i(0, 0, 320, 180), Vector2i(i % 6 * 330, i / 6 * 190))
	sheet.save_png("res://../build/shots/manual_pictures.png")
	print("  ", keys)
	app._find.text = "battery"
	app._search("battery")
	await wait(0.6)
	await shot("manual_search")
