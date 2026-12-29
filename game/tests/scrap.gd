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
		"radio": await radio()
		"laptop": await laptop()
		"pc": await pc()
		"street": await street()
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
				boxes[t.ref] = t.box.grow(-0.0009).abs()
		var out := []
		var clash := []
		for a in boxes:
			var b: AABB = boxes[a]
			if absf(b.get_center().x) + b.size.x / 2 > g.size.x / 2 + 0.001 or absf(b.get_center().z) + b.size.z / 2 > g.size.z / 2 + 0.001 or b.end.y > g.size.y + 0.0005:
				out.append("%s %s" % [a, b])
			for o in boxes:
				if o > a and b.intersects(boxes[o]) and not o in spec.bits[a].get("under", []) and not a in spec.bits[o].get("under", []):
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
	for m in Gadgets.MODELS.values():
		for b in m.bits.values():
			if b.nets and Repair.expect(b.kind, true) == "":
				blind.append("no hint for " + b.kind)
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
	main.rocket.put_down(Vector3(-2, 0, 1.5), 0.0)
	await shot("scrap_4_closed")
	await desk_free(button(p, "Switch it on"))
	check(p.gadget.now.says == ["Nothing happens at all."], "switched on: %s" % [p.gadget.now.says])
	# The wrong tool first, then the right one.
	await tap(KEY_1)
	await click_at(at(g, g.thing("lid"), Vector3(0.05, 0, 0.02)))
	check(g.state.lid and main._toast.text.contains("6 screws"), "the lid doesn't come off yet: " + main._toast.text)
	await tap(KEY_2)
	for i in 6:
		await hold(g, g.thing("screw", "", i), 0.7)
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
	# What came out of this very laptop, in a circuit: its fan on its dead cell, then on a good one.
	var proto: ProtoBoard = main.boards[0]
	var ed: BoardEditor = main._editor
	var good: Dictionary = it.box.items.filter(func(i): return i.kind == "lipo" and i.fault == "" and i.charge > 0.2)[0]
	var fan: Dictionary = it.box.items.filter(func(i): return i.kind == "motor")[0]
	var works: bool = fan.fault == ""
	main.open_bench(proto)
	await frames(4)
	var speed := []
	await lay(ed, fan, 4)
	var motor: int = proto.parts[-1].id
	for c in [cell, good]:
		await lay(ed, c, 3)
		await wait(1.5)
		speed.append(absf(proto.looks[motor].level))
		ed._take_off(proto.parts[-1].id)
	check(speed[0] < 1.0, "in a circuit, the dead cell of the laptop turns nothing")
	check(works and speed[1] > 100.0, "one of its good cells turns its fan, at %d turns a second" % speed[1])
	await tap(KEY_ESCAPE)


## Puts a used part from the crate onto the board, from strip 2 to strip 4 in a row.
func lay(ed: BoardEditor, item: Dictionary, row: int) -> void:
	ed._pick_part(item.kind)
	ed._used_picks[1].picked.emit(item)
	ed._place(Vector2i(2, row))
	ed._place(Vector2i(4, row))
	await frames(2)
	check(ed.board.parts[-1].kind == item.kind and ed.board.parts[-1].has("used"), "%s goes onto the board" % UsedBox.title(item))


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


# ---- mending

## Takes all screws out and lifts the lid.
func open_up(g: Gadget) -> void:
	await tap(KEY_2)
	for i in g.state.screws.size():
		await hold(g, g.thing("screw", "", i), 0.6)
	await tap(KEY_1)
	await click_at(at(g, g.thing("lid"), Vector3(0.02, 0, 0.02)))
	await need(not g.state.lid, "the lid of the %s is off" % g.title)


## What the multimeter says at a part, as {pin: reading}.
func measure(g: Gadget, ref: String) -> Dictionary:
	await tap(KEY_4)
	await click_at(at(g, g.thing("bit", ref)))
	check(it.panel._measured == ref, "the probes are on %s" % ref)
	var out := {}
	for r in Repair.measure(g.state, ref, g.on):
		out[r[0]] = r[1]
		check(it.panel._info.find_children("*", "Label", true, false).any(func(l): return l.text == r[1]), "it says %s: %s" % [r[0], r[1]])
	return out


## The old radio on the television: finds what is wrong, mends it, and sells it. Then a toy car.
func radio() -> void:
	var p := it.panel
	var g: Gadget = it.gadgets[0]
	main.player.global_position = Vector3(g.global_position.x - 1.0, 0.02, g.global_position.z - 0.1)
	face(g.global_position + Vector3(0, 0.02, 0))
	await frames(8)
	await need(main.player.target == g, "the old radio stands on the television: " + main._prompt.text)
	await tap(KEY_F)
	await open_up(g)
	await desk_free(button(p, "Switch it on"))
	check(not g.now.runs and "Not a sound." in g.now.says, "switched on: %s" % [g.now.says])
	await click_at(at(g, g.thing("plug", "LS1")))
	check(g.now.runs and g._sound.playing and g._sound.stream == Tunes.of("radio"), "with the plug of its loudspeaker in, it plays at once: %s" % [g.now.says])
	await shot("mend_1_radio")
	# A shorted capacitor, found by measuring.
	Gadgets.give_fault(g.state, "C1", "short")
	g.rebuild()
	check(not g.now.runs and not g._sound.playing, "a capacitor fails, and it falls silent")
	var on := await measure(g, "C1")
	check(on["+"].ends_with(" V") and float(on["+"]) < 3.0, "switched on, it drags the 9 V battery down to %s" % on["+"])
	await desk_free(button(p, "Switch it off"))
	var off := await measure(g, "C1")
	check(off["+"].ends_with("ohm") and float(off["+"]) < 2.0, "switched off, it is a short to ground")
	await shot("mend_2_meter")
	await tap(KEY_3)
	await hold(g, g.thing("bit", "C1"), 1.2)
	check(not g.state.bits.C1.in and it.box.items.size() == 1, "the iron takes it off")
	await desk_free(button(p, "Switch it on"))
	check(g.now.runs and "It hums and crackles." in g.now.says, "without it, the radio plays, but not well: %s" % [g.now.says])
	var had: int = main.bank.count("capacitor")
	await need(had > 0, "there are capacitors in the drawers")
	await tap(KEY_1)
	await click_at(at(g, g.thing("place", "C1")))
	check(not g.state.bits.C1.in, "a new one doesn't stick by itself: " + main._toast.text)
	await tap(KEY_3)
	await hold(g, g.thing("place", "C1"), 1.2)
	check(g.state.bits.C1.in and main.bank.count("capacitor") == had - 1 and g.state.bits.C1.age == 0, "soldered in, from the drawers: " + main._toast.text)
	check(g.now.runs and "It sounds clear." in g.now.says, "now it sounds clear")
	await desk_free(button(p, "Put the lid back on"))
	check(g.state.lid and g.screws_left() == 4 and g.now.runs, "the lid is on again, and it still plays")
	await tap(KEY_ESCAPE)
	check(main.mode == "walk" and g._sound.playing, "it plays on when you walk away")
	await shot("mend_3_playing")
	# Into the ads.
	main.player.global_position = Vector3(-0.72, 0.02, -1.75)
	face(main.laptop.global_position + Vector3(0, 0.12, -0.05))
	await frames(6)
	await tap(KEY_F)
	var desk: Desk = main.laptop.desk
	await desk_click(desk._buttons["Browser"])
	await desk_click(button(desk.browser, Ads.NAME))
	var page: PageAds = desk.browser._sites["attic"]
	await desk_click(button(page, "Sell"))
	await frames(3)
	await desk_click(button(page, "+"))
	await frames(3)
	await desk_click(button(page, "Put it in the ads"))
	await frames(3)
	check(g.state.get("sale", 0.0) > 20.0, "it is in the ads for %s" % Bank.dollars(g.state.get("sale", 0.0)))
	await shot("mend_4_selling")
	await tap(KEY_ESCAPE)
	var money: float = main.bank.money
	var price: float = g.state.sale
	var wreck := Gadgets.make("radio", 30, "dead", RandomNumberGenerator.new())
	check(Ads.wait_for(price, Repair.worth(g.state)) < 60.0 and is_inf(Ads.wait_for(price, Repair.worth(wreck))), "somebody wants a radio that plays in %.0f s on average, and nobody one that doesn't at that price" % Ads.wait_for(price, Repair.worth(g.state)))
	Engine.time_scale = 12.0
	check(await until(func(): return it.gadgets.is_empty(), 60), "somebody comes for it: " + main._toast.text)
	Engine.time_scale = 1.0
	check(is_equal_approx(main.bank.money, money + price), "and pays")
	# A toy car drives until it meets something.
	var car := it.add_gadget(Gadgets.make("buggy", 6, "works", RandomNumberGenerator.new()))
	car.put_down(Vector3(1.2, 0.0, 0.6), 0.0)
	await frames(3)
	var from := car.global_position
	car.switch(true)
	await wait(1.0)
	check(car.global_position.distance_to(from) > 0.4, "a toy car that runs drives off, %.1f m in a second" % car.global_position.distance_to(from))
	await wait(5.0)
	var then := car.global_position
	await wait(0.5)
	check(then.distance_to(car.global_position) < 0.01 and absf(car.global_position.y) < 0.05, "and stops at the first thing in its way, at %s" % car.global_position)


## A dead laptop with a dead cell: measured, mended with a used one, and then a computer.
func laptop() -> void:
	var p := it.panel
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var ad: Dictionary = it.ads.list.filter(func(a): return a.thing.model == "laptop")[0]
	ad.thing = Gadgets.make("laptop", 9, "works", rng)
	Gadgets.give_fault(ad.thing, "B2", "dead")
	main.bank.money = 300.0
	it.ads.buy(ad.id, main.bank)
	it.ads.orders[0].left = 0.1
	await need(await until(func(): return it.boxes.size() == 1, 3), "a dead laptop from the small ads arrives")
	it.open_box(it.boxes[0])
	var g: Gadget = it.gadgets[-1]
	g.put_down(Vector3(0.9, 0.0, -1.5), 0.0)
	main.rocket.put_down(Vector3(-2, 0, 1.5), 0.0)
	main.player.global_position = Vector3(0.9, 0.02, -0.7)
	face(g.global_position)
	await frames(8)
	await need(main.player.target == g, "a dead laptop lies on the floor")
	await tap(KEY_F)
	await open_up(g)
	await desk_free(button(p, "Switch it on"))
	check(not g.now.runs, "switched on: %s" % [g.now.says])
	var first := await measure(g, "B1")
	check(float(first["+"]) > 3.2, "the first cell gives its volts")
	var second := await measure(g, "B2")
	check(float(second["+"]) < float(second["-"]) + 1.0, "the second adds nothing: %s" % [second])
	await shot("mend_5_cells")
	await tap(KEY_2)
	await hold(g, g.thing("screw", "B2", 0), 0.7)
	await tap(KEY_1)
	await click_at(at(g, g.thing("bit", "B2")))
	check(not g.state.bits.B2.in, "out with it")
	it.box.mark(it.box.items[0].uid, "bad")
	var spare := it.box.add({"kind": "lipo", "value": 2200.0, "from": "Norvik Slate 14", "age": 6, "fault": "", "amount": 0.0, "charge": 0.7})
	await frames(3)
	await desk_free(p.list._rows.get_node("used%d" % spare.uid))
	await click_at(at(g, g.thing("place", "B2")))
	check(g.state.bits.B2.in and it.box.find(spare.uid).is_empty() and it.box.items.size() == 1, "in goes a used one: " + main._toast.text)
	check(g.now.runs, "and the laptop starts: %s" % [g.now.says])
	await shot("mend_6_running")
	await desk_free(button(p, "Put the lid back on"))
	var had: int = main.computers.size()
	await desk_free(button(p, "Use it as a computer"))
	await frames(4)
	await need(main.computers.size() == had + 1 and main.mode == "walk" and it.gadgets.size() == 1, "it is one of your computers now: " + main._toast.text)
	var c: Laptop = main.computers[-1]
	face(c.global_position + Vector3(0, 0.1, -0.05))
	await frames(8)
	check(main.player.target == c, "it stands there: " + main._prompt.text)
	await shot("mend_7_computer")
	await tap(KEY_F)
	await frames(4)
	check(c.in_use and c.desk._buttons.has("Sketchbook"), "F sits you down at it, with all the programs")
	await tap(KEY_ESCAPE)
	main.save()
	await again(JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file())))
	check(main.computers.any(func(o): return o.model == "laptop_slate"), "it is still there after loading")
	await reopened(had)


## The mended laptop opens up again, with the used cell still in it, and becomes a computer once more.
func reopened(had: int) -> void:
	var c: Laptop = main.computers[-1]
	c.wifi.from_save(main.laptop.wifi.to_save())
	var wifi := JSON.stringify(c.wifi.to_save())
	main.player.global_position = Vector3(0.9, 0.02, -0.7)
	face(c.global_position + Vector3(0, 0.1, -0.05))
	await frames(8)
	await tap(KEY_E)
	await frames(4)
	await need(main.player.held == c, "E takes the computer into your hands")
	face(Vector3(0.9, 0.0, -1.5))
	await frames(8)
	check(main._prompt.text.contains("F  open it"), "and the hint says how it opens: " + main._prompt.text)
	c.desk.ide.busy = true
	await tap(KEY_F)
	check(main.player.held == c and it.gadgets.size() == 1, "not while it compiles: " + main._toast.text)
	c.desk.ide.busy = false
	await tap(KEY_F)
	await frames(4)
	var g: Gadget = it.gadgets[-1]
	await need(main.mode == "scrap" and g.state.model == "laptop" and main.computers.size() == had and main.player.held == null, "F lays it down and opens it")
	check(g.state.bits.B2.in and int(g.state.bits.B2.value if g.state.bits.B2.has("value") else 2200) == 2200 and g.state.bits.B2.age == 6, "the used cell of six years is still in it: %s" % [g.state.bits.B2])
	await desk_free(button(it.panel, "Switch it on"))
	check(g.now.runs, "and it still runs")
	await desk_free(button(it.panel, "Use it as a computer"))
	await frames(4)
	check(main.computers.size() == had + 1 and JSON.stringify(main.computers[-1].wifi.to_save()) == wifi, "a computer again, which still knows its Wi-Fi")
	# One from an older version, where nobody wrote down what was inside.
	c = main.computers[-1]
	c.inside = {}
	main.player.held = null
	c.global_position = Vector3(3, 0, 0)
	main.player.pick_up(c)
	await frames(4)
	it.open_computer(c)
	await frames(4)
	check(it.gadgets[-1].now.has("runs") or it.gadgets[-1].state.bits.size() > 5, "an older one opens too, with what such a laptop usually has")
	it.panel.close()


# ---- a PC of one's own

## Clicks something on the screen of a computer that isn't the laptop.
func desk_click_on(c: Laptop, what: Control) -> void:
	var p := what.get_global_rect().get_center()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = p
		e.global_position = p
		c._view.push_input(e, true)
		await frames(2)


func piece(kind: String, value := 0.0) -> Dictionary:
	var i := {"kind": kind, "from": "", "age": 3, "fault": "", "amount": 0.0}
	if value:
		i.value = value
	return it.box.add(i)


## Picks a used part in the list on the left and clicks its empty place.
func fit(g: Gadget, ref: String, item: Dictionary) -> void:
	await frames(3)
	await desk_free(it.panel.list._rows.get_node("used%d" % item.uid))
	await click_at(at(g, g.thing("place", ref)))
	check(g.state.bits[ref].in and it.box.find(item.uid).is_empty(), "in goes %s" % Gadgets.bit_title(g.state, ref))


## Fills an empty case with parts until it runs, and works at it.
func pc() -> void:
	var p := it.panel
	var rng := RandomNumberGenerator.new()
	rng.seed = 2
	var g := it.add_gadget(Street.goods_of(rng)[0].gadget)
	g.put_down(Vector3(0.7, 0.0, -1.3), 0.0)
	var c: Laptop = main.add_computer("monitor")
	c.put_down(Vector3(1.4, 0.0, -1.3), 0.0)
	main.rocket.put_down(Vector3(-2, 0, 1.5), 0.0)
	await wait(0.5)
	check(not c.lit and not c.desk.visible and it.pcs._covers[c].visible, "a screen without a PC says: %s" % it.pcs._covers[c].get_child(0).text.get_slice("\n", 0))
	main.player.global_position = Vector3(0.7, 0.02, -0.3)
	face(g.global_position + Vector3(0, 0.05, 0))
	await frames(8)
	await need(main.player.target == g, "an empty case from the flea market")
	await tap(KEY_F)
	await open_up(g)
	var ram := piece("memory")
	var disk := piece("disk")
	var cpu := piece("cpu", 8.0)
	var card := piece("gpu", 80.0)
	var weak := piece("supply", 3.0)
	var strong := piece("supply", 10.0)
	var motors: int = main.bank.count("motor")
	if motors == 0:
		main.bank.give("motor")
	await desk_free(button(p, "Switch it on"))
	check(g.now.says == ["Nothing happens at all."], "without anything in it: %s" % [g.now.says])
	await fit(g, "PS1", weak)
	await click_at(at(g, g.thing("place", "M1")))
	check(g.state.bits.M1.in, "a motor from the drawers makes the fan: " + main._toast.text)
	await fit(g, "CPU", cpu)
	check(not g.now.runs and "It beeps three times: no memory." in g.now.says, "it says what is missing: %s" % [g.now.says])
	await fit(g, "RAM", ram)
	await fit(g, "HDD", disk)
	check(g.now.runs, "now it runs: %s" % [g.now.says])
	check(await until(func(): return c.lit and c.desk.visible, 3), "and the screen next to it plugs itself in")
	await fit(g, "GPU", card)
	check(not g.now.runs and g.now.volts.MAIN < 10.0, "a strong graphics card is too much for a supply of 3 A, which drops to %.1f V: %s" % [g.now.volts.MAIN, g.now.says])
	await tap(KEY_2)
	for i in 4:
		await hold(g, g.thing("screw", "PS1", i), 0.6)
	await tap(KEY_1)
	await click_at(at(g, g.thing("bit", "PS1")))
	await fit(g, "PS1", strong)
	check(g.now.runs, "one of 10 A feeds it")
	await shot("pc_1_open")
	await desk_free(button(p, "Put the lid back on"))
	await frames(3)
	check(p._info.find_children("*", "Label", true, false).any(func(l): return l.text.begins_with("8 cores: compiles while")), "the panel says: " + OwnPcs.sentence(g.state))
	await tap(KEY_ESCAPE)
	check(await until(func(): return c.lit, 3), "the screen has its picture back")
	face(c.global_position + Vector3(0, 0.2, 0))
	await frames(8)
	await shot("pc_2_screen")
	await tap(KEY_F)
	await frames(4)
	check(c.in_use and it.pcs.ahead(c) and not it.pcs.ahead(main.laptop), "F sits you down at it")
	# Compiles while the player pauses.
	await desk_click_on(c, c.desk._buttons["Sketchbook"])
	var ide: AppIde = c.desk.find_children("*", "AppIde", true, false)[0]
	ide.open("blink")
	ide._code.text += "\n// typed just now\n"
	var ahead := ide._ahead
	check(await until(func(): return ahead._pid > 0, 5), "after a pause it compiles by itself")
	check(await until(func(): return not ahead._running(), 90) and ahead._code == 0, "and is done before anybody asks")
	check(not FileAccess.get_file_as_string(ide._path("blink")).contains("typed just now"), "without saving the sketch")
	ide.compile(false)
	await frames(3)
	check(not ide.busy and ide._out.get_parsed_text().contains("while you paused"), "Verify is done at once: " + ide._out.get_parsed_text().strip_edges().get_slice("\n", ide._out.get_parsed_text().strip_edges().count("\n")))
	check(FileAccess.get_file_as_string(ide._path("blink")).contains("typed just now"), "and has saved it, as ever")
	# Typing on while it compiles.
	ide._code.text += "// and more\n"
	check(await until(func(): return ahead._pid > 0 and OS.execute("pgrep", ["-s", str(ahead._pid), "cc1plus"]) == 0, 40), "it compiles again after the next change")
	var before: int = ahead._pid
	ide._code.text += "// and still more\n"
	check(await until(func(): return ahead._pid != before, 3) and OS.execute("pgrep", ["-s", str(before)]) == 1, "whoever types on stops it, and every compiler it started")
	check(await until(func(): return not ahead._running() and ahead._code == 0, 90) and FileAccess.get_file_as_string(ahead._build().path_join("sketch/blink.ino.cpp")).contains("and still more"), "and then it builds the newest text")
	ide.save()
	await tap(KEY_ESCAPE)
	# A second screen on the same PC, and mining.
	var c2: Laptop = main.add_computer("monitor")
	c2.put_down(Vector3(2.1, 0.0, -1.3), 0.0)
	check(await until(func(): return it.pcs._cables.size() == 2, 3) and c2.lit and c2.desk.visible, "a second screen works on the same PC")
	main.mint.toggle(c)
	main.mint.toggle(c2)
	check(is_equal_approx(main.mint.totals().x, 84.0 * main.mint.speed(c)), "it mines with %.0f MH/s, however many screens it has" % main.mint.totals().x)
	main.save()
	await again(JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file())))
	check(await until(func(): return it.pcs.hosts.size() == 2, 3), "after loading it runs, with both screens")
	await wait(0.7)
	check(is_equal_approx(main.mint.totals().x, 84.0 * main.mint.speed(main.computers.filter(func(o): return o.mining and o.lit)[0])), "and mines on")
	var again_: Gadget = it.gadgets.filter(func(o): return o.state.model == "pc")[0]
	again_.switch(false)
	check(await until(func(): return it.pcs.hosts.is_empty() and it.pcs._cables.is_empty(), 3) and main.computers.filter(func(o): return o.lit).size() == 1, "switched off, its screens go dark")


# ---- outside

## Collection day and the flea market.
func street() -> void:
	var s := it.street
	check(s.now() == "" and "bins" in s.news(), "the page with the ads says: " + s.news())
	s.left = 0.01
	await frames(4)
	check(s.now() == "bins" and s.lying.size() >= 2, "collection day: " + main._toast.text)
	var had := it.gadgets.size()
	var g: Gadget = s.lying[0]
	main.player.global_position = g.global_position + Vector3(1.1, 0.05, 0.1)
	face(g.global_position + Vector3(0, g.size.y / 2, 0))
	await frames(8)
	check(main.player.target == g and "free to take" in main._prompt.text, "beside the bins: " + main._prompt.text)
	await shot("street_1_bins")
	await tap(KEY_E)
	check(main.player.held == g and it.gadgets.size() == had + 1 and not g.state.has("street"), "E takes it, and it is yours")
	var bin: Usable = s._set.get_children().filter(func(n): return n is Usable and not n.is_queued_for_deletion())[2]
	main.player.global_position = bin.global_position + Vector3(1.2, 0.05, 0)
	face(bin.global_position + Vector3(0, 0.8, 0))
	await frames(8)
	check("throw it away" in main._prompt.text, "at a bin: " + main._prompt.text)
	await tap(KEY_F)
	await frames(3)
	check(main.player.held == null and it.gadgets.size() == had, "F throws it away: " + main._toast.text)
	await tap(KEY_F)
	check(s.gone.size() == 2, "and looks into the bin: " + main._toast.text)
	await tap(KEY_F)
	check(s.gone.size() == 2, "but only once: " + main._toast.text)
	var there := s.lying.size()
	main.save()
	await again(JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file())))
	s = it.street
	check(s.now() == "bins" and s.lying.size() == there and it.gadgets.size() == had, "after loading the same things are still there")
	s.next()
	await frames(3)
	check(s.lying.is_empty() and it.gadgets.size() == had, "then the bins are gone, with what nobody took")
	# The flea market.
	s.next()
	await frames(4)
	check(s.now() == "market" and s.items.size() >= 6, "the flea market: %s" % ", ".join(s.items.map(func(i): return "%s $%d" % [i.title, i.price])))
	main.bank.money = 40.0
	var screen: StallItem = s.items.filter(func(i): return i.thing.has("goods"))[0]
	main.player.global_position = Street.STALL_AT + Vector3(0.95, 0.05, 0.0)
	face(screen.global_position + Vector3(0, 0.2, 0))
	await frames(8)
	check(main.player.target == screen, "one can see the price: " + main._prompt.text)
	await wait(0.5)
	await shot("street_2_market")
	var price := screen.price
	await tap(KEY_E)
	check(screen.firm and screen.price <= price, "E haggles: " + main._toast.text)
	price = screen.price
	await tap(KEY_E)
	check(screen.price == price, "but only once: " + main._toast.text)
	await tap(KEY_F)
	await frames(3)
	check(is_equal_approx(main.bank.money, 40.0 - price) and main.player.held is Laptop and main.player.held.model == "monitor", "F buys it, and you carry it away")
	var piece_: StallItem = s.items.filter(func(i): return i.thing.has("item") and i.price > 40.0)[0] if s.items.any(func(i): return i.thing.has("item") and i.price > 40.0) else null
	if piece_:
		s.buy(piece_)
		check(piece_ in s.items, "what costs more than you have stays there: " + main._toast.text)
	main.bank.money = 500.0
	piece_ = s.items.filter(func(i): return i.thing.has("item"))[0]
	s.buy(piece_)
	check(it.box.items.size() == 1 + int(it.box.items.size() > 1) and it.box.items[0].kind == piece_.thing.item.kind, "a small piece goes into the crate: " + main._toast.text)
	there = s.items.size()
	main.save()
	await again(JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file())))
	check(it.street.items.size() == there, "after loading, what was sold is still sold")
	it.street.next()
	await frames(3)
	check(it.street.items.is_empty() and it.street.step == 0, "and the market moves on")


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
	it.open_box(it.boxes[0])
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
