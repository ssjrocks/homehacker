extends "res://tests/kit.gd"
## Printed parts at work: fins, noses and bays on rockets, and boards in printed cases.
##   HH_PART=bench    fitting them at the workbench, what doesn't fit, a board in a bay, saving
##   HH_PART=contest  the same bottle, water and pressure: stock against printed, and a fin that is too thin
##   HH_PART=cases    a board in a printed box, carried around in it
##   HH_PART=own      a plate drawn in Shapes becomes a fin: used as, printed, fitted
##   HH_PART=look     only pictures, for looking at

var printing: Printing
var bank: Bank
var bench: RocketBench
var panel: RocketPanel


func steps() -> void:
	printing = main.addons.filter(func(a): return a is Printing)[0]
	bank = main.bank
	bank.free_parts = false
	panel = main._panel
	var part := OS.get_environment("HH_PART")
	for p in ["bench", "contest", "cases", "own", "look"]:
		if part == p or part == "" and p != "look":
			await call({"bench": "at_bench"}.get(p, p))


## Prints something without waiting for the printer, and puts `n` of it into the drawers.
func have(start: String, values := {}, n := 1, stuff := "pla", color := "ff7a1a") -> String:
	var s := Shape.new(start)
	s.values = ShapeKit.checked(start, s.values.merged(values, true))
	var down := ShapeKit.lay(start, s.values)
	var turned := Transform3D(Prints.lay(down), Vector3.ZERO) * s.faces()
	var m := Triangles.measure(turned)
	var plan := Slicer.plan(Solid.moved(turned, -Vector3((m.low.x + m.high.x) / 2, (m.low.y + m.high.y) / 2, m.low.z)), {"infill": 0.15})
	check(plan.air < 0.0 and plan.hold > m.high.z - m.low.z, "%s prints without a hitch" % start)
	var goods := Prints.add({"name": "%s %s" % [ShapeKit.start(start).name, values.get("thick", values.get("body", ""))], "mesh": Prints.keep(s.faces()), "role": s.role, "start": start, "values": s.values,
		"holes": [], "down": [down.x, down.y, down.z], "infill": 0.15, "stuff": stuff, "bands": [[0.0, color]], "grams": snappedf(plan.part / 1000.0 * Prints.STUFF[stuff].dense, 0.1)})
	printing.stash(goods, n)
	return goods


func stand_bench() -> void:
	bench = main.add_furniture("bench_rocket")
	bench.put_down(Vector3(1.6, 0.0, 7.0), 0.0)
	main.rocket.put_down(Vector3(2.9, 0.02, 7.5), 0.0)
	main.player.global_position = Vector3(1.6, 0.02, 8.35)
	face(Vector3(1.6, 0.9, 7.0))
	await frames(5)
	await tap(KEY_F)
	await need(main.mode == "rocket" and panel.bench == bench, "the rocket stands at its workbench")


func press_on(text: String) -> void:
	var b := button(panel, text)
	if b == null or b.disabled:
		check(false, "there is a button \"%s\"%s" % [text, " that works: " + b.tooltip_text if b else ""])
		return
	b.pressed.emit()
	await frames(3)


func at_bench() -> void:
	await stand_bench()
	var r: RocketNode = main.rocket
	check(button(panel, "Foam board") == null, "without printed parts there is nothing new in the panel")
	var fin := have("fin", {}, 4)
	var nose := have("nose")
	var bay := have("bay")
	var slim := have("nose", {"body": "tube_25", "long": 75.0})
	panel._fill()
	await frames(2)
	var was := r.check(5.0)
	await press_on(Prints.made[fin].name + " (4)")
	check(r.design.stages[0].fin_part == fin and bank.count(fin) == 1, "three fins go on and leave the drawers: %d left" % bank.count(fin))
	await press_on(Prints.made[nose].name + " (1)")
	await press_on(Prints.made[bay].name + " (1)")
	check(r.design.nose_part == nose and r.design.bay_part == bay and bank.count(bay) == 0, "nose and bay as well")
	var other := button(panel, Prints.made[slim].name + " (1)")
	check(other != null and other.disabled, "one for a slim tube doesn't fit: %s" % (other.tooltip_text if other else ""))
	check(absf(r.full_length() - (0.34 + 0.1 + 0.17)) < 0.002, "it is %.3f m long now" % r.full_length())
	var now := r.check(5.0)
	print("  before %.0f g, stability %.2f, %.1f m; now %.0f g, %.2f, %.1f m" % [was.mass * 1000, was.stability, was.height, now.mass * 1000, now.stability, now.height])
	await shot("printed_bench")
	# A slim tube takes one of its own, with a small board in its bay.
	var thin := have("bay", {"body": "tube_25", "board": 0.0, "long": 60.0})
	check(RocketPrints.misfit(slim, "tube_25") == "" and RocketPrints.misfit(thin, "tube_25") == "" and RocketPrints.misfit(bay, "tube_25") != "", "they do fit into the tube they were made for")
	var tube := Rocketry.read({"stages": [{"body": "tube_25", "motor": "motor_a8"}], "nose_part": slim, "bay_part": thin})
	check(tube.bay_part == thin and Rocketry.has_bay(tube) and RocketPrints.room(tube).x > 15.0, "and that makes room for a board of %s mm" % RocketPrints.room(tube))
	check(Rocketry.read({"stages": [{"body": "tube_25"}], "nose_part": nose}).nose_part == "", "one for a bottle doesn't stay on a tube")
	# What can't stay on goes back.
	panel._change(func(x): x.nose_cone = false)
	check(r.design.nose_part == "" and r.design.bay_part == "" and bank.count(bay) == 1 and bank.count(nose) == 1, "without a nose cone the bay comes off as well, into the drawers")
	panel._change(func(x): x.nose_cone = true)
	panel._change(func(x):
		x.nose_part = nose
		x.bay_part = bay)
	panel._change(func(x): panel._set_body(x, "bottle_05") if bank.has("bottle_05") else null)
	await tap(KEY_ESCAPE)
	# A board rides in the bay.
	var b: ProtoBoard = main.boards.filter(func(x): return x.which == "half" and x.get_parent() == main)[0]
	main.player.pick_up(b)
	main.load_board(r)
	await need(r.board == b, "a protoboard fits into the printed bay: %s" % main._toast.text)
	main._panel.close()
	var up := r.to_local(b.global_position).y
	check(up > 0.36 and up < 0.44, "it sits in the bay, %.0f mm up" % (up * 1000))
	check(not panel.refit(r.design.merged({"nose_cone": false}, true)), "with the board in it the nose stays on: %s" % main._toast.text)
	r.put_down(Vector3(2.9, 0.02, 7.5), 0.0)
	main.save()
	var again: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await frames(8)
	check(again.rocket.design.stages[0].fin_part == fin, "after loading the fins are still on")
	check(again.rocket.design.nose_part == nose and again.rocket.design.bay_part == bay and absf(again.rocket.full_length() - r.full_length()) < 0.001, "and so are nose and bay")
	check(Prints.made.has(fin) and again.bank.count(fin) == 1, "one fin is in the drawers")
	for x in again.boards:
		x.sim.close()
	again.queue_free()
	await frames(5)


# ---- in the air

func ready(design: Dictionary, board: ProtoBoard) -> RocketNode:
	var r: RocketNode = main.rocket
	r.freeze = true
	r.design = Rocketry.read(design)
	r.restyle()
	if board and r.board == null:
		main.player.pick_up(board)
		main.load_board(r)
		main._panel.close()
	if r.board == null and board:
		check(false, "the board goes in: %s" % main._toast.text)
	main.player.held = null
	main.player.pick_up(r)
	main.player.put_down(World.PAD_AT)
	await frames(3)
	return r


## Pumps to a pressure, launches, and tells how it went.
func fly(r: RocketNode, bar: float) -> Dictionary:
	Game.wind = Vector3(0.5, 0, 0)
	r.design.pressure = bar
	main.launch()
	check(r.flying, "it takes off")
	await until(func(): return not r.flying or r.sim.velocity().y < -1.0, 20.0)
	if r.flying and r.design.chute:
		r.sim.deploy()
	Engine.time_scale = 6.0
	await until(func(): return not r.flying, 40.0)
	Engine.time_scale = 1.0
	var f := r.last_flight.duplicate()
	print("  %.1f m, %.1f s, %.0f g; %s" % [f.height, f.time, f.peak_g, main._toast.text])
	return f


func contest() -> void:
	var b: ProtoBoard = main.boards.filter(func(x): return x.which == "half" and x.get_parent() == main)[0]
	var plain := {"stages": [{"body": "bottle_2", "fill": 0.6, "fin_size": 1.3}], "chute": "chute_bag", "clay": 30}
	var fin := have("fin", {"thick": 1.2, "span": 110.0}, 3)
	var nose := have("nose")
	var bay := have("bay")
	var own := {"stages": [{"body": "bottle_2", "fill": 0.6, "fin_part": fin}], "chute": "chute_bag", "clay": 0, "nose_part": nose, "bay_part": bay}
	var r: RocketNode = await ready(plain, b)
	var said := r.check(6.0)
	print("  stock: %.0f g, stability %.2f, forecast %.1f m" % [said.mass * 1000, said.stability, said.height])
	check(said.stability > 0.9, "the stock rocket is a good one")
	var a := []
	for i in 3:
		r = await ready(plain, b)
		a.append((await fly(r, 6.0)).height)
	r = await ready(own, b)
	said = r.check(6.0)
	print("  printed: %.0f g, stability %.2f, forecast %.1f m, %.0f m/s; flutter from %.0f m/s" % [said.mass * 1000, said.stability, said.height, said.speed, RocketPrints.fin(fin).flutter])
	check(said.stability > 0.9, "the printed one is stable, too")
	var c := []
	for i in 3:
		r = await ready(own, b)
		c.append((await fly(r, 6.0)).height)
		check(r.design.stages[0].lost.is_empty(), "all its fins stay on")
	check(c.min() > a.max(), "printed fins and a printed bay beat the stock rocket: %s against %s m" % [c, a])

	# The same fins, but half as thick.
	var thin := have("fin", {"thick": 0.6, "span": 110.0}, 3)
	r = await ready({"stages": [{"body": "bottle_2", "fill": 0.6, "fin_part": thin}], "chute": "chute_bag", "clay": 0, "nose_part": nose, "bay_part": bay}, b)
	said = r.check(6.0)
	check(RocketPrints.warning(r.design, said.speed) != "", "the bench warns: %s" % RocketPrints.warning(r.design, said.speed))
	var words := []
	r.message.connect(func(t): words.append(t))
	var f := await fly(r, 6.0)
	check(r.design.stages[0].lost.size() > 0, "a fin of 0.6 mm snaps off: %s" % [r.design.stages[0].lost])
	check(words.any(func(t): return "torn off" in t), "and the game says why: %s" % [words])
	check(f.height < c.min() * 0.85, "that costs height: %.1f m" % f.height)
	var torn := main.get_children().filter(func(n): return n.is_in_group("torn_fins"))
	check(torn.size() == r.design.stages[0].lost.size(), "the piece lies in the field")
	await until(func(): return torn[0].linear_velocity.length() < 0.05, 15)
	main.player.global_position = torn[0].global_position * Vector3(1, 0, 1) + Vector3(0, 0.02, 0.8)
	main.player.velocity = Vector3.ZERO
	await wait(0.2)
	face(torn[0].global_position)
	await wait(0.2)
	await tap(KEY_E)
	check(main.player.held == torn[0] and torn[0].goods == thin, "E picks it up")
	var left: int = main.bank.count(thin)
	printing.put_away(torn[0])
	check(main.bank.count(thin) == left + 1, "and in the drawers it is one more fin to fit")


func cases() -> void:
	var box := have("box")
	printing.take_out(box)
	var p: PrintedPart = main.player.held
	var lid := have("box", {"piece": "lid"})
	main.player.global_position = Vector3(0.4, 0.02, 7.6)
	face(Vector3(0.4, 0.0, 6.9))
	await frames(3)
	await tap(KEY_E)
	check(main.player.held == null and p.hollow() and absf(p.hollow().long - 0.088) < 0.0003 and absf(p.hollow().wide - 0.056) < 0.0003, "a printed box stands in the grass, %s" % [p.hollow()])
	check(PrintedPart.new(lid).hollow().is_empty(), "its lid is no box")
	var b: ProtoBoard = main.boards.filter(func(x): return x.which == "half" and x.get_parent() == main)[0]
	main.player.pick_up(b)
	face(p.global_position + Vector3(0.03, 0.01, 0.02))
	await frames(4)
	check(main.player.target == p and main._prompt.text.contains("put it into the"), "looking at it with a board in hand: " + main._prompt.text)
	await tap(KEY_E)
	await frames(3)
	check(main.player.held == null and p.boards() == [b], "E puts the board in")
	var inside := p.to_local(b.global_position)
	check(inside.y > 0.001 and inside.y < 0.01, "it lies on the floor of the box, %.1f mm up" % (inside.y * 1000))
	face(b.global_position + Vector3(0, b.size.y, 0))
	await frames(4)
	check(main.player.target == b, "one can still get at the board: %s" % main._prompt.text)
	await tap(KEY_F)
	await wait(0.8)
	check(main.mode == "bench", "and work on it")
	await shot("printed_box")
	await tap(KEY_ESCAPE)
	await frames(4)
	face(p.global_position + p.global_basis * Vector3(0, 0.02, 0.0296))
	await frames(4)
	await tap(KEY_F)
	check(is_instance_valid(p) and main._toast.text.contains("board out"), "with a board in it it doesn't go into a drawer: " + main._toast.text)
	await tap(KEY_E)
	await need(main.player.held == p, "the box can be carried")
	main.player.global_position = Vector3(1.4, 0.02, 7.6)
	face(Vector3(1.4, 0.3, 6.9))
	await frames(6)
	check(p.to_local(b.global_position).distance_to(inside) < 0.002, "and the board comes along")
	main.player.put_down(null)
	check(await until(func(): return p.freeze, 8.0), "it can be dropped")
	await frames(3)
	check(p.boards() == [b] and b.collision_layer == 3, "the board stays in it")
	p.put_down(Vector3(1.4, 0.0, 6.9), 0.4)
	await frames(2)
	# One that is too large for it.
	var big := main.add_board("full") as ProtoBoard
	main.player.pick_up(b)
	main.player.put_down(Vector3(0.4, 0.0, 6.6))
	main.player.pick_up(big)
	check(printing.grab(big, p) and main.player.held == big and main._toast.text.contains("too large"), "a large protoboard doesn't fit: " + main._toast.text)
	main.player.put_down(Vector3(0.0, 0.0, 6.6))


func own() -> void:
	main.add_furniture("printer").put_down(Vector3(-1.0, 0.0, 6.5), 0.0)
	main.open_laptop()
	await frames(30)
	await desk_click(main.laptop.desk._buttons["Shapes"])
	var app: AppShapes = main.laptop.desk._apps["Shapes"].get_child(0)
	(app._cards.get_node("Plate") as Button).pressed.emit()
	await frames(4)
	var pick: OptionButton = app._values.get_node("Use it as").find_children("*", "OptionButton", true, false)[0]
	pick.select(1)
	pick.item_selected.emit(1)
	await frames(4)
	check(app.shape.role == "fin", "a plate can be used as a fin")
	await shot("printed_own")
	app.show_printer(true)
	await frames(4)
	check(app.printer._facts.text.contains("As a rocket fin it is steady"), "the Print page says how fast it may go: " + app.printer._facts.text.get_slice("\n", app.printer._facts.text.count("\n")))
	await shot("printed_promise")
	check(await until(func(): return Shape.open(app.shape.name) != null and Shape.open(app.shape.name).role == "fin", 4.0), "and that is kept with the design")
	var plan := Slicer.plan(app.shape.faces(), {"infill": 0.15})
	var goods := Prints.add({"name": app.shape.name, "mesh": Prints.keep(app.shape.faces()), "role": "fin", "start": "plate", "values": app.shape.values, "holes": [], "down": [0.0, 0.0, -1.0], "infill": 0.15, "stuff": "pla", "bands": [[0.0, "2255dd"]], "grams": plan.part / 1000.0 * 1.24})
	printing.stash(goods, 3)
	main.rocket.design = Rocketry.read({"stages": [{"body": "bottle_2", "fill": 0.6, "fin_part": goods}], "clay": 60})
	main.rocket.restyle()
	var c: Dictionary = main.rocket.check(5.0)
	check(c.height > 20.0, "a rocket on three plates: stability %.2f, %.0f m, %s" % [c.stability, c.height, RocketPrints.warning(main.rocket.design, c.speed)])


func look() -> void:
	bank.money = 200.0
	Game.clock = 11.0 * 3600.0
	var b: ProtoBoard = main.boards.filter(func(x): return x.which == "half" and x.get_parent() == main)[0]
	var parts := {"fin_part": have("fin", {"thick": 1.2, "span": 110.0}, 3), "nose_part": have("nose", {}, 1, "pla", "f2f2f2"), "bay_part": have("bay", {}, 1, "pla", "2255dd")}
	var own := {"stages": [{"body": "bottle_2", "fill": 0.6, "fin_part": parts.fin_part}], "chute": "chute_bag", "nose_part": parts.nose_part, "bay_part": parts.bay_part}
	var r: RocketNode = await ready(own, b)
	main.player.global_position = World.PAD_AT + Vector3(0.9, 0.02, 1.0)
	face(World.PAD_AT + Vector3(0, 0.5, 0))
	await wait(0.4)
	await shot("printed_rocket")
	main.player.global_position = World.PAD_AT + Vector3(0.5, -0.5, 0.5)
	face(World.PAD_AT + Vector3(0, 0.42, 0))
	await frames(3)
	await shot("printed_near")
	r.design = Rocketry.read(own.merged({"stages": [{"body": "bottle_2", "fill": 0.6, "fin_part": have("fin", {"thick": 0.6, "span": 110.0}, 3)}]}, true))
	r.restyle()
	main.player.global_position = World.PAD_AT + Vector3(2.0, 0.02, 3.0)
	face(World.PAD_AT + Vector3(0, 5.0, 0))
	r.design.pressure = 6.0
	await frames(3)
	main.launch()
	await until(func(): return not r.design.stages[0].lost.is_empty(), 5.0)
	Engine.time_scale = 0.05
	for i in 12:
		face(r.global_position)
		await frames(1)
	await shot("printed_torn")
	Engine.time_scale = 1.0
	await until(func(): return not r.flying, 40.0)
	main.player.held = null
	await stand_bench()
	await wait(0.3)
	await shot("printed_panel")
	main._panel.close()
	main.add_board("half").put_down(Vector3(-2.0, 0.0, 7.5), 0.0)
	await frames(4)
	await cases()
