extends "res://tests/kit.gd"
## The 3D printer: from its parcel to finished parts, and everything that can go wrong with a print.
##   HH_PART=first   out of the parcel, levelling the bed, a design from Shapes, the finished part in hands and drawers
##   HH_PART=fails   first layer, thin air, torn off, no more filament
##   HH_PART=keep    saving in the middle of a print, parts, drawers, spools
##   HH_PART=look    only pictures, for looking at

var printing: Printing
var bank: Bank


func steps() -> void:
	printing = main.addons.filter(func(a): return a is Printing)[0]
	bank = main.bank
	bank.free_parts = false
	var part := OS.get_environment("HH_PART")
	for p in ["first", "fails", "keep", "look"]:
		if part in ["", p]:
			await call(p)


func app() -> AppShapes:
	return main.laptop.desk._apps["Shapes"].get_child(0)


## A printer on a table in front of the player, level, with a full spool.
func ready_printer(goods := "pla_orange") -> Printer3D:
	var table: Furniture = main.add_furniture("table_fold")
	table.put_down(Vector3(-1.0, 0, 6.5), 0.0)
	var p := printing.add_printer()
	p.put_down(Vector3(-1.0, 0.74, 6.5), 0.0)
	p.knobs = [0.0, 0.0, 0.0, 0.0]
	p.spool = {"goods": goods, "grams": 400.0}
	p._wind()
	main.player.global_position = Vector3(-1.0, 0.02, 7.6)
	face(p.global_position + Vector3(0, 0.15, 0))
	await frames(3)
	return p


## Sends a shape to the printer the way the Print page does.
func send(p: Printer3D, s: Shape, settings := {}) -> PrintPage:
	s.name = settings.get("name", "Test " + s.start)
	var page := app().printer
	page.open(s)
	for k in settings:
		if k != "name":
			page.set(k, settings[k])
	page.refresh()
	if page.trouble():
		print("  can't print: ", page.trouble())
	page.send()
	await frames(2)
	return page


## Lets time run faster until the printer has nothing more to do. Returns the seconds of the game that took.
func finish(p: Printer3D, most := 40.0) -> float:
	var from := Game.clock
	var spent := [0.0]
	Engine.time_scale = 12.0
	await until(func():
		spent[0] += root.get_process_delta_time()
		return p.job.is_empty() or p.job.done >= 1.0 or p.job.paused, most)
	Engine.time_scale = 1.0
	return spent[0]


func plate(long: float, wide: float, thick: float) -> Shape:
	var s := Shape.new("")
	var b := Shape.new_step("box", "top", false)
	b.merge({"x": 0.0, "y": 0.0, "from": 0.0, "high": thick, "w": long, "h": wide}, true)
	s.steps.append(b)
	s.changed()
	return s


# ---- from the parcel to a part

func first() -> void:
	bank.money = 200.0
	var table: Furniture = main.add_furniture("table_fold")
	table.put_down(Vector3(-1.0, 0, 6.5), 0.0)
	var box: Parcel = main.add_parcel({"printer": 1, "pla_blue": 1})
	box.put_down(Vector3(-1.0, 0.74, 6.5), 0.0)
	main.player.global_position = Vector3(-1.0, 0.02, 7.5)
	face(box.global_position + Vector3(0, 0.1, 0))
	await frames(4)
	await tap(KEY_F)
	await frames(4)
	await need(printing.printers.size() == 1 and main.player.held == printing.printers[0], "the parcel puts the printer into your hands")
	check(bank.count("pla_blue") == 500, "and 500 g of blue filament into your drawers")
	var p := printing.printers[0]
	face(Vector3(-1.0, 0.74, 6.5))
	await frames(4)
	await tap(KEY_E)
	await frames(4)
	await need(not p.held and absf(p.global_position.y - 0.74) < 0.03, "it stands on the table: %s %s" % [p.global_position, p.trouble])
	check(p.spool.goods == "pla_orange" and p.spool.grams < 200, "with a sample of orange on it")
	check(p.knobs.any(func(k): return absf(k) > Printer3D.SLACK), "a new one is out of level: %s" % [p.knobs])
	face(p.global_position + Vector3(0, 0.12, 0))
	await frames(4)
	check(main.player.target == p, "one can look at it")
	await tap(KEY_F)
	await frames(4)
	await need(main.mode == "printer" and printing.panel.visible, "F opens its panel")
	await shot("printer_panel")

	# The paper says which way each knob has to go.
	for i in 4:
		for k in 30:
			var words := Printer3D.paper(p.knobs[i])
			if words == "is just gripped":
				break
			var corner: Control = printing.panel._all.find_child(PrinterPanel.NAMES[i].validate_node_name(), true, false)
			await click_at(button(corner, "Bed up" if "slides" in words else "Bed down").get_global_rect().get_center())
	check(p.knobs.all(func(k): return absf(k) < 0.03), "following the paper levels it: %s" % [p.knobs])
	await frames(20)
	await shot("printer_level")
	await click_at(button(printing.panel, "PLA, blue, 500 g").get_global_rect().get_center())
	await frames(3)
	check(p.spool.goods == "pla_blue" and p.spool.grams == 500.0 and bank.count("pla_blue") == 0 and bank.count("pla_orange") == 120, "another spool goes on, the old one into the drawers")
	await tap(KEY_ESCAPE)
	check(main.mode == "walk", "Esc goes back")

	# A fin from the laptop.
	main.open_laptop()
	await frames(20)
	await desk_click(main.laptop.desk._buttons["Shapes"])
	app().begin("fin")
	await frames(3)
	await desk_click(button(app(), "Print"))
	await frames(5)
	var page := app().printer
	await need(page.is_visible_in_tree() and not page._print.disabled, "the Print page is there: %s" % page.trouble())
	page._copies.value = 3
	await frames(5)
	await shot("print_page")
	var grams := page.grams()
	check(absf(grams - 3 * app().shape.facts().volume / 1000.0 * 1.24) < 1.0, "three fins need %.1f g" % grams)
	await desk_click(page._print)
	await frames(3)
	await need(not p.job.is_empty(), "Print starts it")
	check("at work" in page.trouble(), "then the page says so: %s" % page.trouble())
	await tap(KEY_ESCAPE)
	check(main.mode == "walk", "Esc leaves the laptop")
	var name_: String = p.job.name
	main.player.global_position = Vector3(-1.0, 0.02, 7.4)
	face(p.global_position + Vector3(0, 0.12, 0))
	var meter: float = Power.of(main).used
	var took := await finish(p)
	await need(p.job.is_empty() and printing.parts.size() == 3, "three fins lie on the bed after %.0f s: %s" % [took, p.job.get("fail")])
	check(absf(500.0 - p.spool.grams - grams) < 0.5, "%.1f g of the spool are gone" % (500.0 - p.spool.grams))
	meter = Power.of(main).used - meter
	check(meter > 0.001 and meter < 2.0, "the power for it is on the meter: %.2f dollars" % meter)
	await frames(5)
	await shot("printer_done")
	check(p.busy() != "", "nothing new before the bed is free: %s" % p.busy())
	var fin := printing.parts[0]
	check(absf(fin.global_position.y - p.global_position.y - 0.079) < 0.004, "they lie on it")
	face(fin.global_position + Vector3(0, 0.002, 0))
	await frames(4)
	await need(main.player.target is PrintedPart, "one can point at a fin: %s" % main.player.target)
	await tap(KEY_E)
	await frames(3)
	check(main.player.held is PrintedPart and name_.to_lower() in main._prompt.text.to_lower(), "E picks one up: %s" % main._prompt.text)
	await shot("printer_hand")
	await tap(KEY_F)
	await frames(3)
	while printing.parts:
		printing.put_away(printing.parts[0])
	var goods: String = printing.in_drawers()[0]
	check(bank.count(goods) == 3 and Goods.title(goods) == name_, "all three are in the drawers: %s" % Goods.amounts({goods: 3}))
	check(p.busy() == "", "and the bed is free again")
	printing.take_out(goods)
	check(main.player.held is PrintedPart and bank.count(goods) == 2, "one can be taken out again")


# ---- what can go wrong

func fails() -> void:
	bank.money = 200.0
	var p: Printer3D = await ready_printer()
	var good := plate(40, 30, 3)

	p.knobs = [0.0, 0.0, 0.25, 0.25]  # too high at the back
	await send(p, good)
	await finish(p)
	check(p.job.get("fail", {}).get("why") == "high", "too high above the bed: %s" % p.job.get("fail"))
	check(printing.parts.is_empty(), "nothing usable comes out")
	check(p.busy() != "", "and it wants to be cleared: %s" % p.busy())
	p.clear_bed()
	p.knobs = [-0.25, -0.25, -0.25, -0.25]
	await send(p, good)
	await finish(p)
	check(p.job.get("fail", {}).get("why") == "low", "too low: %s" % p.job.get("fail"))
	p.clear_bed()
	p.knobs = [0.05, 0.0, -0.05, 0.1]
	await send(p, good)
	await finish(p)
	check(p.job.is_empty() and printing.parts.size() == 1, "nearly level is good enough: %s" % p.job.get("fail"))
	printing.put_away(printing.parts[0])
	p.knobs = [0.0, 0.0, 0.0, 0.0]

	# A bay the wrong way up: its floor would hang in the air.
	var bay := Shape.new("bay")
	var page := await send(p, bay, {"down": Vector3(0, 0, -1)})
	check(page.plan.hanging.size() > 20, "the page shows %d red spots" % page.plan.hanging.size())
	await finish(p)
	check(p.job.get("fail", {}).get("why") == "air", "printed into thin air: %s" % p.job.get("fail"))
	p.clear_bed()
	page = await send(p, bay, {"name": "Bay two"})
	check(page.plan.hanging.is_empty(), "as the page lays it there is no red")
	p.clear_bed()
	page = await send(p, bay, {"down": Vector3(0, 0, -1), "supports": true})
	var with_ := page.grams()
	await finish(p)
	check(p.job.is_empty() and printing.parts.size() == 1, "with supports it works out: %s" % p.job.get("fail"))
	check(with_ > printing.parts[0].about.grams + 1.0, "which takes %.1f g more than the part has" % (with_ - printing.parts[0].about.grams))
	printing.put_away(printing.parts[0])

	# A fin standing on its thin end.
	p.spool.grams = 400.0
	var fin := Shape.new("fin")
	page = await send(p, fin, {"down": Vector3(-1, 0, 0)})
	await finish(p)
	check(p.job.get("fail", {}).get("why") == "loose", "a fin on its edge comes off: %s, it stands on %d mm2" % [p.job.get("fail"), page.plan.foot])
	p.clear_bed()
	await send(p, fin, {"down": Vector3(-1, 0, 0), "brim": 8.0})
	await finish(p)
	check(p.job.is_empty(), "with a rim it holds: %s" % p.job.get("fail"))
	while printing.parts:
		printing.put_away(printing.parts[0])

	# The spool runs out in the middle.
	p.spool.grams = 5.0
	await send(p, plate(60, 60, 6), {"infill": 1.0})
	await finish(p)
	check(p.job.get("paused", false) and p.spool.is_empty() and not p.job.has("fail"), "without filament it waits, at %.0f %%" % (p.job.get("done", 0.0) * 100))
	bank.give("pla_blue", 500)
	bank.give("petg_grey", 500)
	printing.open_panel(p)
	await frames(3)
	check(button(printing.panel, "PLA, blue, 500 g") != null and button(printing.panel, "PETG, grey, 500 g") == null, "only the same plastic can go on in the middle")
	await click_at(button(printing.panel, "PLA, blue, 500 g").get_global_rect().get_center())
	await tap(KEY_ESCAPE)
	await finish(p)
	check(p.job.is_empty() and printing.parts.size() == 1 and printing.parts[0].about.bands.size() == 2, "a new spool lets it go on, in two colours")


# ---- saving

func keep() -> void:
	bank.money = 200.0
	var p: Printer3D = await ready_printer("pla_green")
	await send(p, plate(20, 20, 2), {"name": "Little plate"})
	await finish(p)
	await need(printing.parts.size() == 1, "a plate is printed")
	var small := printing.parts[0]
	small.put_down(Vector3(-1.4, 0.74, 6.6), 0.3)
	printing.take_out.call_deferred(small.goods)
	await frames(3)
	printing.stash(small.goods, 4)
	await send(p, Shape.new("bracket"))
	Engine.time_scale = 6.0
	await until(func(): return p.job.done > 0.4, 20.0)
	Engine.time_scale = 1.0
	p.set_process(false)
	main.save()
	var again: Node = await load_again()
	var q: Printing = again.addons.filter(func(a): return a is Printing)[0]
	await need(q.printers.size() == 1 and q.parts.size() == 2, "printer and parts come back: %d, %d" % [q.printers.size(), q.parts.size()])
	var r := q.printers[0]
	check(absf(r.job.done - p.job.done) < 0.05 and absf(r.spool.grams - p.spool.grams) < 2.0 and r.spool.goods == "pla_green", "it goes on printing where it was: %.2f, %.0f g" % [r.job.done, r.spool.grams])
	check(r.knobs == p.knobs, "level as before")
	check(q.parts[0].title == "Little plate" and q.parts[0].global_transform.is_equal_approx(small.global_transform), "the plate lies where it lay")
	check(again.player.held is PrintedPart, "the other one is in your hands")
	check(again.bank.count(small.goods) == 4, "four are in the drawers")
	check(q.parts[0]._body.mesh.get_surface_count() > 0, "with their shape")
	r.job.clear()
	await gone(again)
	p.set_process(true)
	await finish(p)
	# Kinds nobody has any more are forgotten, and their files go.
	var mesh: String = small.about.mesh
	var goods := small.goods
	for part in printing.parts.duplicate():
		if part.goods == goods:
			printing.put_away(part)
	bank.stock.erase(goods)
	main.save()
	again = await load_again()
	await frames(4)
	check(not Prints.made.has(goods) and not FileAccess.file_exists(Paths.prints().path_join(mesh + ".stl")), "what nobody has is forgotten")
	await gone(again)


func load_again() -> Node:
	var again: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await frames(6)
	return again


func gone(m: Node) -> void:
	for b in m.boards:
		b.sim.close()
	m.queue_free()
	await frames(10)


# ---- pictures

func look() -> void:
	bank.money = 200.0
	Game.clock = 11.0 * 3600.0 if Game.clock > 1000.0 else 11.0
	var p: Printer3D = await ready_printer()
	main.player.global_position = Vector3(-0.75, 0.02, 7.25)
	face(p.global_position + Vector3(0, 0.2, 0))
	await wait(0.5)
	await shot("printer_idle")
	await send(p, Shape.new("nose"))
	p.job.done = 0.45
	await wait(1.5)
	await shot("printer_nose")
	p.clear_bed()
	await send(p, Shape.new("bay"), {"down": Vector3(0, 0, -1)})
	p.job.done = p._times[p._times.bsearch(0.15)]
	Engine.time_scale = 6.0
	await until(func(): return p.job.get("done", 1.0) > 0.8, 60.0)
	Engine.time_scale = 1.0
	await wait(0.5)
	await shot("printer_air")
	printing.open_panel(p)
	await wait(0.3)
	await shot("printer_why")
	printing.close_panel()
	p.clear_bed()
	await send(p, Shape.new("bay"), {"supports": true, "down": Vector3(0, 0, -1)})
	p.job.done = 0.3
	await wait(1.0)
	await shot("printer_props")
	p.job.done = 0.999
	await until(func(): return p.job.is_empty(), 10.0)
	await frames(5)
	face(p.global_position + Vector3(0, 0.12, 0))
	await shot("printer_bay")
