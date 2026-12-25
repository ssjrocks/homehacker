extends "res://tests/kit.gd"
## Second-hand things: buys from the small ads, opens what comes with real clicks, takes it apart,
## measures the parts and builds them into circuits.

var it: Scrap


func steps() -> void:
	it = Scrap.it
	match OS.get_environment("HH_PART"):
		"models": await models()
		"strip": await strip()
		"used": await used()
		"keep": await keep()
		_:
			await models()
			await strip()


# ---- what there is

## Every appliance works when it is whole, and each thing that can be wrong with it stops it.
func models() -> void:
	var rng := RandomNumberGenerator.new()
	for m in Gadgets.MODELS:
		var spec: Dictionary = Gadgets.MODELS[m]
		var works := 0
		var dead := 0
		for i in 12:
			rng.seed = i
			works += int(Gadgets.power(Gadgets.make(m, rng.randi_range(spec.years[0], spec.years[1]), "works", rng)).runs)
			dead += int(not Gadgets.power(Gadgets.make(m, rng.randi_range(spec.years[0], spec.years[1]), "dead", rng)).runs)
		check(works == 12 and dead == 12, "%s: %d of 12 good ones run, %d of 12 dead ones don't" % [spec.name, works, dead])
		var missed := []
		for c in spec.culprits:
			var g := Gadgets.make(m, 9, "works", rng)
			Gadgets.give_fault(g, c[0], c[1])
			if Gadgets.power(g).runs:
				missed.append(c)
		check(missed.is_empty(), "each of its %d faults stops it %s" % [spec.culprits.size(), missed if missed else ""])
		# Everything lies inside the case, nothing in one another.
		var g := Gadget.new(Gadgets.make(m, 9, "works", rng))
		main.add_child(g)
		g.work_on(true)
		g.state.lid = false
		g.rebuild()
		var boxes := {}
		for t in g.things:
			if t.what == "bit":
				boxes[t.ref] = t.box.grow(-0.0006)
		var out := []
		var clash := []
		for a in boxes:
			var b: AABB = boxes[a]
			if absf(b.get_center().x) + b.size.x / 2 > g.size.x / 2 + 0.001 or absf(b.get_center().z) + b.size.z / 2 > g.size.z / 2 + 0.001 or b.end.y > g.size.y + 0.0005:
				out.append("%s %s" % [a, b])
			for o in boxes:
				if o > a and b.grow(-0.0003).intersects(boxes[o].grow(-0.0003)) and not o in spec.bits[a].get("under", []) and not a in spec.bits[o].get("under", []):
					clash.append("%s-%s" % [a, o])
		check(out.is_empty(), "it all fits into the case %s" % [out if out else ""])
		check(clash.is_empty(), "nothing sits in anything else %s" % [clash if clash else ""])
		g.free()
	# The multimeter tells every fault from a good part.
	var blind := []
	for k in Wear.PINS.keys() + ["lcd1602", "tft"]:
		var good := {"kind": k, "value": Parts.INFO[k].get("value", 0.0), "color": "red", "fault": "", "amount": 0.0}
		for f in Wear.FAULTS.get(k, ["dead"]):
			var bad := good.duplicate()
			bad.merge({"fault": f, "amount": 0.6 if f == "weak" else 1.0}, true)
			if Wear.test(bad) == Wear.test(good):
				blind.append("%s %s" % [k, f])
	check(blind.is_empty(), "the multimeter shows every kind of fault %s" % [blind if blind else ""])


# ---- from the ad to the crate

## Buys a dead laptop in the Browser, fetches it, and takes it apart by hand.
func strip() -> void:
	main.bank.money = 500.0
	it.ads._rng.seed = 3
	it.ads.list.clear()
	it.ads.fill()
	main.player.global_position = Vector3(-0.72, 0.02, -1.75)
	face(main.laptop.global_position + Vector3(0, 0.12, -0.05))
	await frames(6)
	await tap(KEY_F)
	var desk: Desk = main.laptop.desk
	await desk_click(desk._buttons["Browser"])
	await desk_click(button(desk.browser, Ads.NAME))
	var page: PageAds = desk.browser._sites["attic"]
	check(page.is_visible_in_tree() and it.ads.list.size() == Ads.MANY, "the small ads open, %d of them" % it.ads.list.size())
	await wait(1.5 if DisplayServer.get_name() != "headless" else 0.1)
	await shot("scrap_1_ads")
	var ad: Dictionary = it.ads.list.filter(func(a): return a.thing.model == "laptop" and a.seller == 2)[0]
	Gadgets.give_fault(ad.thing, "B2", "dead")
	page.show_ad(ad.id)
	await frames(3)
	await desk_click(button(page, Ads.QUESTIONS.on))
	await frames(3)
	check(ad.said.size() == 1 and ad.said[0][1].begins_with("No"), "asked whether it works, an honest seller says: %s" % ad.said[0][1])
	await desk_click(button(page, "Would you take %s?" % Bank.dollars(it.ads.offer_of(ad))))
	await frames(3)
	check(ad.said.size() == 2, "and about the price: %s" % ad.said[1][1])
	await shot("scrap_2_ad")
	var had: float = main.bank.money
	var price: float = ad.price
	await desk_click(button(page, "Buy it for %s" % Bank.dollars(price)))
	await frames(3)
	check(is_equal_approx(main.bank.money, had - price) and it.ads.orders.size() == 1, "bought for %s" % Bank.dollars(price))
	await tap(KEY_ESCAPE)
	it.ads.orders[0].left = 0.3
	check(await until(func(): return it.boxes.size() == 1, 3), "it arrives at the front door: " + main._toast.text)
	var b: GadgetBox = it.boxes[0]
	main.player.global_position = b.global_position + Vector3(0.2, 0.05, 1.3)
	face(b.global_position + Vector3(0, b.size.y / 2, 0))
	await frames(8)
	await need(main.player.target == b, "the box can be reached")
	check(main._prompt.text.contains("open it"), "the prompt says: " + main._prompt.text)
	await tap(KEY_E)
	main.player.global_position = Vector3(0.9, 0.02, -0.9)
	face(Vector3(0.9, 0.0, -1.9))
	await frames(8)
	await tap(KEY_F)
	await need(it.boxes.is_empty() and it.gadgets.size() == 2, "F opens the box in your hands, and a laptop stands where you look")
	var g: Gadget = it.gadgets[1]
	await frames(4)
	face(g.global_position + Vector3(0, 0.02, 0))
	await frames(8)
	await shot("scrap_3_laptop")
	await need(main.player.target == g, "one can look at it")
	await tap(KEY_F)
	var p := it.panel
	await need(main.mode == "scrap" and p.visible and p.gadget == g, "F opens it up")
	await wait(0.2)
	await shot("scrap_4_closed")
	await desk_free(button(p, "Switch it on"))
	check(p._seen == ["Nothing happens at all."], "switched on: %s" % [p._seen])
	# The wrong tool first, then the right one.
	await tap(KEY_1)
	await click_at(at(g, g.thing("lid"), Vector3(0.05, 0, 0.02)))
	check(g.state.lid and main._toast.text.contains("6 screws"), "the lid doesn't come off yet: " + main._toast.text)
	await tap(KEY_2)
	for i in 6:
		await hold(g, g.thing("screw", "", i), 0.7)
		print("screw ", i, " ", g.screws_left(), " ", p._over.get("what"), " ", at(g, g.thing("lid")), " ", g.global_position, main._toast.text)
	check(g.screws_left() == 0, "six screws come out")
	await tap(KEY_1)
	await click_at(at(g, g.thing("lid"), Vector3(0.05, 0, 0.02)))
	check(not g.state.lid, "and the lid comes off")
	await shot("scrap_5_open")
	# A battery that is screwed down and plugged in.
	await click_at(at(g, g.thing("bit", "B2")))
	check(g.state.bits.B2.in, "the battery is held: " + main._toast.text)
	await tap(KEY_2)
	await hold(g, g.thing("screw", "B2", 0), 0.7)
	await tap(KEY_1)
	await click_at(at(g, g.thing("bit", "B2")))
	check(not g.state.bits.B2.in and it.box.items.size() == 1, "without its screw the battery comes out, into the crate")
	var cell: Dictionary = it.box.items[0]
	check(Wear.test(cell)[0][1] == "0.00 V", "the multimeter says %s: that is why the laptop was dead" % Wear.test(cell)[0][1])
	# Soldered parts want the iron.
	await click_at(at(g, g.thing("bit", "C1")))
	check(g.state.bits.C1.in, "the capacitor stays: " + main._toast.text)
	await tap(KEY_3)
	await hold(g, g.thing("bit", "C1"), 1.2)
	check(not g.state.bits.C1.in, "the soldering iron gets it off")
	await shot("scrap_6_iron")
	var n := 0
	for ref in g.state.bits:
		if g.state.bits[ref].in and Gadgets.held_by(g.state, ref) != "":
			if g.screws_left(ref):
				await tap(KEY_2)
				for i in g.state.bits[ref].screws.size():
					await hold(g, g.thing("screw", ref, i), 0.55)
			await tap(KEY_3 if Gadgets.held_by(g.state, ref) == "solder" else KEY_1)
			await hold(g, g.thing("bit", ref), 1.0 if p.tool == "iron" else 0.05)
			n += int(not g.state.bits[ref].in)
	check(g.left() == 0, "everything else comes out as well, %d things; left: %s" % [n, g.state.bits.keys().filter(func(r): return g.state.bits[r].in)])
	check(it.box.items.size() == n + 2, "all of it is in the crate")
	await shot("scrap_7_empty")
	await desk_free(button(p, "Throw the rest away"))
	check(main.mode == "walk" and it.gadgets.size() == 1, "the shell goes away")


## Clicks a control of the game's own panels.
func desk_free(c: Control) -> void:
	await click_at(c.get_global_rect().get_center())


## Where a thing in an open appliance is on the screen.
func at(g: Gadget, t: Dictionary, off := Vector3.ZERO) -> Vector2:
	return it.panel.cam.unproject_position(g.point_of(t) + g.global_basis * off)


func hold(g: Gadget, t: Dictionary, seconds: float) -> void:
	var p := at(g, t)
	move(p)
	await frames(2)
	mouse(p)
	await wait(seconds)
	mouse(p, MOUSE_BUTTON_LEFT, false)
	await frames(2)


# ---- used parts at the workbench

func used() -> void:
	var b: ProtoBoard = main.boards[0]
	var ed: BoardEditor = main._editor
	var box := it.box
	var motor := box.add({"kind": "motor", "from": "Dune Hopper", "age": 8, "fault": "", "amount": 0.0})
	var tired := box.add({"kind": "motor", "from": "Dune Hopper", "age": 8, "fault": "weak", "amount": 0.7})
	var stuck := box.add({"kind": "motor", "from": "Dune Hopper", "age": 8, "fault": "stuck", "amount": 1.0})
	var cell := box.add({"kind": "lipo", "value": 2200.0, "from": "Norvik Slate 14", "age": 6, "fault": "", "amount": 0.0, "charge": 0.8})
	box.add({"kind": "disk", "from": "Norvik Slate 14", "age": 6})
	var drawers: int = main.bank.count("motor")
	main.open_bench(b)
	await frames(4)
	var pick: UsedPick = ed._used_picks[1]
	check(pick.visible and pick._head.text.ends_with("4"), "the workbench offers what fits a board: %s" % pick._head.text)
	await desk_free(pick._head)
	await frames(3)
	await shot("scrap_8_bench")
	await desk_free(pick._rows.get_node("used%d" % cell.uid))
	check(ed.kind == "lipo" and ed._used == cell, "a click on it takes it in hand")
	ed._place(Vector2i(2, 3))
	ed._place(Vector2i(4, 3))
	check(b.parts.size() == 1 and box.find(cell.uid).is_empty() and b.parts[0].used.from == "Norvik Slate 14", "the laptop's battery is on the board")
	var speed := {}
	for m in [motor, tired, stuck]:
		ed._pick_part("motor")
		pick.picked.emit(m)
		ed._place(Vector2i(2, 4))
		ed._place(Vector2i(4, 4))
		var id: int = b.parts[-1].id
		await wait(1.5)
		speed[m.fault] = absf(b.looks[id].level)
		ed._select(id)
		await frames(3)
		if m == tired:
			await shot("scrap_9_motor")
		ed._take_off(id)
	check(speed[""] > 100.0, "a used motor turns in a circuit, at %d turns a second" % speed[""])
	check(speed.weak < speed[""] * 0.9 and speed.weak > 0.0, "a worn one is slower: %d" % speed.weak)
	check(speed.stuck < 1.0, "a seized one stands still")
	check(box.items.filter(func(i): return i.kind == "motor").size() == 3 and main.bank.count("motor") == drawers, "off the board they are used parts again, and the drawers count only new ones")
	# Undo and redo move them between crate and board.
	ed._take_off(b.parts[0].id)
	check(b.parts.is_empty() and box.find(cell.uid) != {}, "the battery is back in the crate, with its charge: %d %%" % roundi(box.find(cell.uid).get("charge", 0.0) * 100))
	ed.undo()
	check(b.parts.size() == 1 and box.find(cell.uid).is_empty(), "undo puts it back on the board")
	ed.undo(false)
	check(b.parts.is_empty() and box.find(cell.uid) != {}, "redo takes it off again")
	ed.undo()
	box.items = box.items.filter(func(i): return i.kind != "motor")
	ed._clear_board()
	check(box.items.filter(func(i): return i.uid == cell.uid).size() == 1, "clearing the board puts it into the crate, once")
	await tap(KEY_ESCAPE)
	check(main.mode == "walk", "Esc leaves the bench")
	# The crate itself, on foot.
	main.player.global_position = it.crate.global_position + Vector3(-1.1, 0.02, 0.1)
	face(it.crate.global_position + Vector3(0, 0.15, 0))
	await frames(8)
	check(main.player.target == it.crate, "the crate stands in the garage: " + main._prompt.text)
	await shot("scrap_10_crate")
	await tap(KEY_F)
	await frames(3)
	check(it.sorting.visible, "F looks through it")
	var row := it.sorting.list
	await desk_free(row._rows.get_node("used%d" % cell.uid))
	await frames(3)
	await desk_free(button(row, "It's good"))
	check(box.find(cell.uid).said == "good", "a part can be marked as good")
	await shot("scrap_11_sorting")
	await desk_free(button(row, "Throw it away"))
	check(box.find(cell.uid).is_empty(), "or thrown away")
	await tap(KEY_ESCAPE)
	check(main.mode == "walk" and not it.sorting.visible, "Esc closes the crate")


# ---- saving

func keep() -> void:
	var radio: Gadget = it.gadgets[0]
	check(radio.state.bits.LS1.loose, "a new garage has an old radio with a loose plug")
	main.save()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file()))
	# One from before there were second-hand things.
	d.addons.erase("scrap")
	await again(d)
	check(it.gadgets.size() == 1 and it.ads.list.size() == Ads.MANY and it.box.items.is_empty(), "an old garage gets the radio, the crate and the small ads")
	# A device that is half taken apart, a box at the door, one in hand, used parts here and on a board.
	var g: Gadget = it.gadgets[0]
	g.state.lid = false
	it.box.add(g.take_out("C1"))
	it.box.add(g.take_out("U1"))
	var b: ProtoBoard = main.boards[0]
	main.open_bench(b)
	main._editor._used_picks[1].picked.emit(it.box.items[1])
	main._editor._place(Vector2i(10, 3))
	main._editor._place(Vector2i(12, 3))
	main._editor.close()
	it.deliver(Gadgets.make("phone", 12, "dead", RandomNumberGenerator.new()))
	main.player.pick_up(it.boxes[0])
	it.box.mark(it.box.items[0].uid, "good")
	it.ads.list[0].left = 900.0
	var ad: Dictionary = it.ads.list[0].duplicate(true)
	main.save()
	await again(JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file())))
	check(it.gadgets.size() == 1 and not it.gadgets[0].state.lid and not it.gadgets[0].state.bits.C1.in and it.gadgets[0].state.bits.C2.in, "after loading the radio is as far apart as before")
	check(it.boxes.size() == 1 and main.player.held == it.boxes[0] and it.boxes[0].thing.model == "phone", "the box is still in your hands")
	check(it.box.items.size() == 1 and it.box.items[0].kind == "lm7805" and it.box.items[0].said == "good", "the crate kept its part, and what you wrote on it")
	var on: Dictionary = main.boards[0].parts[0]
	check(on.kind == "capacitor" and on.used.from == "Murmel R5", "the used part on the board still knows where it is from")
	check(it.ads.list[0].id == ad.id and it.ads.list[0].price == ad.price and Gadgets.power(it.ads.list[0].thing).says == Gadgets.power(ad.thing).says, "and the ads are the same")
	it.unpack(it.boxes[0])
	check(it.gadgets.size() == 2, "the box can still be opened")
	it.open_gadget(it.gadgets[1])
	await frames(3)
	check(it.panel.visible, "and what is in it as well")
	it.panel.close()


## Starts the garage again from a save.
func again(d: Dictionary) -> void:
	for c in main.boards:
		c.sim.close()
	main.queue_free()
	await frames(3)
	var f := FileAccess.open(Paths.save_file(), FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(5)
	it = Scrap.it
