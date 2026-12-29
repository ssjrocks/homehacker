extends "res://tests/drone.gd"
## Printed parts on vehicles. Parts of it:
##   HH_PART=kinds   what a printed part is, as worked out from its shape: wheels, propellers, brackets, own ones
##   HH_PART=fit     a wheel out of the Shapes program and the printer, put on a robot's axle with the mouse
##   HH_PART=drive   the RC car on printed wheels: hard ones slide, soft ones hold, an egg hops
##   HH_PART=robot   the robot finds its way on printed wheels with its sketch unchanged
##   HH_PART=hover   the drone from the kit hovers on four printed propellers with its sketch unchanged
##   HH_PART=burst   propellers that are too thin fly apart, and the game says why; the repair wants new ones
##   HH_PART=corner  others meet a printed piece where it is, not in the empty corner of its box
##   HH_PART=snap    a bracket breaks where it is thin
##   HH_PART=own     a wheel drawn by hand, from nothing
##   HH_PART=look    only pictures, for looking at
var printing: Printing
var bank: Bank
var told := []


func steps() -> void:
	v = Vehicles.of(main)
	ed = v.editor
	printing = main.addons.filter(func(a): return a is Printing)[0]
	bank = main.bank
	await wait(0.3)
	var part := OS.get_environment("HH_PART")
	await call({"robot": "by_itself", "": "kinds"}.get(part, part))

var ed: FrameEditor


## Prints something without waiting for the printer, and puts `n` of it into the drawers.
func have(s: Shape, n := 1, how := {}) -> String:
	how = {"stuff": "pla", "infill": 0.4, "down": ShapeKit.lay(s.start, s.values) if s.start else Vector3(0, 0, -1), "color": "ff7a1a"}.merged(how, true)
	var turned := Transform3D(Prints.lay(how.down), Vector3.ZERO) * s.faces()
	var m := Triangles.measure(turned)
	var plan := Slicer.plan(Solid.moved(turned, -Vector3((m.low.x + m.high.x) / 2, (m.low.y + m.high.y) / 2, m.low.z)), {"infill": how.infill, "supports": how.get("supports", false)})
	check(plan.air < 0.0 and plan.hold > m.high.z - m.low.z, "%s prints without a hitch%s" % [s.name, "" if plan.air < 0.0 and plan.hold > m.high.z - m.low.z else ": air %.1f, hold %.1f, foot %d" % [plan.air, plan.hold, plan.foot]])
	var goods := Prints.add({"name": s.name, "mesh": Prints.keep(s.faces()), "role": s.role, "start": s.start, "values": s.values,
		"holes": s.holes().map(func(h): return [h.at.x, h.at.y, h.at.z, h.out.x, h.out.y, h.out.z, h.wide]),
		"down": [how.down.x, how.down.y, how.down.z], "infill": how.infill, "stuff": how.stuff, "bands": [[0.0, how.color]], "grams": snappedf(plan.part / 1000.0 * Prints.STUFF[how.stuff].dense, 0.1)})
	printing.stash(goods, n)
	return goods


func design(start: String, values := {}, name_ := "") -> Shape:
	var s := Shape.new(start)
	s.values = ShapeKit.checked(start, s.values.merged(values, true))
	s.name = name_ if name_ else ShapeKit.start(start).name
	return s


func kinds() -> void:
	var w := Framing.of({"kind": have(design("wheel"))})
	print("  wheel: %s" % w.about)
	check(w.has("wheel") and near(w.wheel.r, 0.033, 0.0003) and near(w.wheel.w, 0.012, 0.0003), "a wheel is one: r %.4f, half its width %.4f" % [w.wheel.r, w.wheel.w])
	check(w.holes.size() == 2 and w.holes.all(func(h): return h.has("bore") and absf(h.out.x) > 0.99), "an axle fits from both sides: %s" % [w.holes])
	check(near(w.size.x, 0.024, 0.0005) and near(w.size.y, 0.066, 0.001), "it stands on its tread: %s" % w.size)
	var off := Framing.of({"kind": have(design("wheel", {"off": 4}))})
	print("  off its middle: %s" % off.about)
	check(near(off.rolls.off, 0.004, 0.0004) and near(off.rolls.hop, 0.008, 0.0008), "a hole 4 mm off the middle makes it hop by %.1f mm" % (off.rolls.hop * 1000))
	var soft := Framing.of({"kind": have(design("wheel"), 1, {"stuff": "flex"})})
	print("  flexible: %s" % soft.about)
	check(soft.wheel.tyre.grip[0] > w.wheel.tyre.grip[0] * 1.3, "soft filament holds better: %.2f against %.2f" % [soft.wheel.tyre.grip[0], w.wheel.tyre.grip[0]])
	var p := Framing.of({"kind": have(design("prop"), 1, {"supports": true})})
	print("  prop: %s   %s" % [p.about, p.flies.merged({"heavy": 0}, true)])
	check(p.has("prop") and near(p.prop.d, 0.254, 0.002) and near(p.prop.pitch, 0.114, 0.008) and p.prop.hand > 0.0, "a propeller is one, with its pitch read off its blades: %s" % p.prop)
	check(p.holes.size() == 2 and p.holes[0].has("bore") and absf(p.holes[0].out.y) > 0.99, "and goes on a motor's shaft")
	var right := Framing.of({"kind": have(design("prop", {"hand": -1}), 1, {"supports": true})})
	check(right.prop.hand < 0.0 and right.flies.lift > 0.7, "its twin turns the other way: %s" % right.about)
	for n in [3, 4]:
		var many := Framing.of({"kind": have(design("prop", {"blades": n, "wide": 150}), 1, {"supports": true})})
		check(int(many.flies.blades) == n, "%d blades are counted: %s" % [n, many.about])
	var b := Framing.of({"kind": have(design("bracket"))})
	var plain := Framing.of({"kind": have(design("bracket", {"ribs": 0}))})
	check(plain.boxes.size() == 2, "a bracket without a rib is two boxes: %s" % [plain.boxes])
	check(b.boxes.size() < 12 and b.holes.size() == 8 and not b.has("wheel") and not b.has("prop"), "one with a rib has room beside it: %d boxes, %d ends of holes" % [b.boxes.size(), b.holes.size()])
	var gaps: Array = b.holes.filter(func(h): return h.out.y > 0.9).map(func(h): return h.at)
	check(gaps.size() == 2 and near(gaps[0].distance_to(gaps[1]), 0.01, 0.0001), "and its holes fit those of the plates: %s" % [gaps])
	print("  bracket: %s cuts %d, a hole holds %s N" % [b.about, b.cuts.size(), b.holes[0].holds])
	var m := Framing.of({"kind": have(design("mount"))})
	check(m.boxes.size() == 3 and m.holes.size() == 8, "a motor mount: %d boxes, %d ends of holes" % [m.boxes.size(), m.holes.size()])
	for t in [["wheel", {}], ["prop", {}], ["bracket", {}], ["mount", {}], ["box", {}], ["plate", {"hole": 6.0}]]:
		var s := design(t[0], t[1])
		print("  page, %s:%s" % [t[0], FramePrints.promise(s, 12.0, "pla", 0.4, Vector3(0, 0, -1)).replace("\n", " ")])
	var narrow := design("wheel", {"hole": 4.8})
	check(FramePrints.promise(narrow, 20.0, "pla", 0.4, Vector3(0, 0, -1)).contains("too narrow"), "a hole that is too narrow is called that before it is printed")
	var old := ShapeKit.checked("bracket", {"a": 30.0})
	check(old.grid == 0 and ShapeKit.values("bracket").grid == 1, "a bracket from an older save keeps its holes where they were")


func near(a: float, b: float, by := 0.001) -> bool:
	return absf(a - b) <= by


func app() -> AppShapes:
	return main.laptop.desk._apps["Shapes"].get_child(0)


## Clicks a point of the frame in the editor, seen from a side of its own.
func on_frame(local: Vector3, yaw: float, pitch := 0.15) -> void:
	ed._yaw = ed.frame.global_rotation.y + yaw
	ed._pitch = pitch
	ed._dist = 0.4
	ed._place_cam()
	await click_at(ed.cam.unproject_position(ed.frame.global_transform * local))


func from_list(text: String) -> void:
	var b := button(ed, "%s   %d" % [text, bank.count(Prints.made.keys().filter(func(g): return Prints.made[g].name == text)[0])])
	if not await need(b != null, "the list has \"%s\"" % text):
		return
	(b.get_parent().get_parent().get_parent() as ScrollContainer).ensure_control_visible(b)
	await frames(3)
	await click_at(b.get_global_rect().get_center())


# ---- from the program to the axle

func fit() -> void:
	bank.free_parts = false
	bank.stock.clear()
	var table: Furniture = main.add_furniture("table_fold")
	table.put_down(Vector3(-1.0, 0, 6.5), 0.0)
	var p := printing.add_printer()
	p.put_down(Vector3(-1.0, 0.74, 6.5), 0.0)
	p.knobs = [0.0, 0.0, 0.0, 0.0]
	p.spool = {"goods": "pla_orange", "grams": 400.0}
	p._wind()
	main.player.global_position = Vector3(-1.0, 0.02, 7.6)
	await frames(3)
	main.open_laptop()
	await frames(20)
	await desk_click(main.laptop.desk._buttons["Shapes"])
	await frames(3)
	await desk_click(app()._cards.get_node("Wheel"))
	await frames(4)
	if not await need(app().shape != null and app().shape.start == "wheel", "a click on the wheel starts one"):
		return
	var spin: SpinBox = app()._values.get_node("Width").find_children("*", "SpinBox", true, false)[0]
	spin.value = 20.0
	await frames(3)
	await shot("pf_wheel_app")
	await desk_click(app()._prints)
	await frames(5)
	var page := app().printer
	check(page._facts.text.contains("As a wheel: It is round"), "the Print page knows what it will be: %s" % page._facts.text.get_slice("\n", page._facts.text.count("\n")))
	page._copies.value = 2
	await frames(3)
	await shot("pf_wheel_page")
	await desk_click(page._print)
	await frames(3)
	main.close_laptop()
	Engine.time_scale = 12.0
	await until(func(): return p.job.is_empty() or p.job.done >= 1.0 or p.job.paused, 60.0)
	Engine.time_scale = 1.0
	await frames(5)
	check(printing.parts.size() == 2, "two wheels come out of the printer: %d %s" % [printing.parts.size(), p.job.get("fail", "")])
	for w in printing.parts.duplicate():
		main.player.pick_up(w)
		await frames(3)
		await tap(KEY_F)
	var goods: String = Prints.made.keys()[-1]
	if not await need(bank.count(goods) == 2, "F puts them into the drawers"):
		return

	var f := v.make("Robot")
	f.put_down(Vector3(0.4, 0.0, 8.6), 0.0)
	await wait(0.4)
	var before := f.sim.mass()
	ed.open(f)
	await wait(0.2)
	for side in [-1, 1]:
		await on_frame(Vector3(side * 0.047, -0.0155, 0.03), side * PI / 2)
		check(ed.picked > 0 and f.find(ed.picked).kind == "wheel_65", "a click picks the yellow wheel")
		await tap(KEY_DELETE)
		await from_list(Prints.made[goods].name)
		var motor: Dictionary = f.pieces.filter(func(q): return q.kind == "gearmotor" and q.at.origin.x * side > 0.0)[0]
		await on_frame(motor.at * (Vector3(12.0 * side * signf(motor.at.basis.x.x), 0, -20) * 0.001), side * 1.3)
		await tap(KEY_ESCAPE)
		if side == -1:
			await shot("pf_fit")
	var mine: Array = f.pieces.filter(func(q): return q.kind == goods)
	check(mine.size() == 2 and bank.count(goods) == 0 and bank.count("wheel_65") == 2, "the printed ones sit where they were, and the drawers know: %d" % mine.size())
	check(f.joints.filter(func(j): return j.how == "press").size() == 2 and f.groups().size() == 1, "both are pressed onto an axle")
	check(mine.all(func(q): return absf(absf(q.at.basis.x.x) - 1.0) < 0.001), "upright")
	check(absf(f.sim.mass() - before) > 0.0005, "it weighs %.0f g now, not %.0f g" % [f.sim.mass() * 1000, before * 1000])
	ed.undo()
	check(bank.count(goods) == 1, "undo puts one back into the drawers")
	await frames(3)
	await from_list(Prints.made[goods].name)
	var last: Dictionary = f.pieces.filter(func(q): return q.kind == "gearmotor" and q.at.origin.x > 0.0)[0]
	await on_frame(last.at * (Vector3(12.0 * signf(last.at.basis.x.x), 0, -20) * 0.001), 1.3)
	await tap(KEY_ESCAPE)
	await tap(KEY_ESCAPE)
	await wait(1.0)
	check(main.mode == "walk" and f.global_position.y > 0.03 and f.global_basis.y.y > 0.95, "it stands on them: %.3f %s %s" % [f.global_position.y, main.mode, f.global_basis.y])

	# Saved and loaded, and printed parts that nothing uses are forgotten.
	var gone := have(design("wheel", {"wide": 40.0}), 0)
	var d: Dictionary = JSON.parse_string(JSON.stringify({"vehicles": v.to_save(), "printing": printing.to_save(), "board": f.board.to_save()}))
	check(d.printing.made.has(goods) and not d.printing.made.has(gone), "a wheel on a robot is saved, one that is nowhere isn't")
	Prints.made = d.printing.made
	FramePrints._known.clear()
	var b: ProtoBoard = main.add_board("half")
	b.from_save(d.board)
	main.boards.insert(int(d.vehicles.frames[0].board), b)
	v.from_save(d.vehicles)
	var g: Frame = v.frames[-1]
	check(g != f and g.pieces.size() == f.pieces.size() and g.definition().rims.size() == 2, "the robot comes back with its printed wheels")


# ---- driving

## Puts printed parts in the place of others on a frame.
func swap(f: Frame, what: Array, goods: Array) -> void:
	var n := 0
	for p in f.pieces:
		if p.kind in what:
			p.kind = goods[n % goods.size()]
			n += 1
	f.rebuild()


## Drives a car for so long: [fastest, how much its height went up and down in mm, metres in the first second].
func sprint(f: Frame, t: Transmitter, at: Vector3, time := 2.5) -> Array:
	f.global_transform = Transform3D(Basis(), at)
	f._start(Vector3.ZERO)
	t.board = f.board
	t.receiver = f.board.parts.filter(func(d): return d.kind == "rc_rx")[0].id
	t.switch_on(v)
	await wait(1.2)
	var from := f.global_position
	press(KEY_W)
	var ran := 0.0
	var fast := 0.0
	var hops := []
	var first := 0.0
	while ran < time:
		await frames(1)
		ran += root.get_process_delta_time()
		fast = maxf(fast, f.sim.velocity().length())
		if ran < 1.0:
			first = from.distance_to(f.global_position)
		if ran > 0.6:
			hops.append(f.global_position.y * 1000.0)
	press(KEY_W, false)
	t.switch_off()
	return [fast, hops.max() - hops.min(), first]


func drive() -> void:
	var t := v.add_sender()
	main.player.global_position = Vector3(2.0, 0.02, 7.0)
	main.player.pick_up(t)
	var size := {"wide": 65.0, "high": 26.0}
	var tyres := {
		"bought": [],
		"printed": [have(design("wheel", size))],
		"smooth": [have(design("wheel", size.merged({"tread": "smooth"})))],
		"flexible": [have(design("wheel", size), 1, {"stuff": "flex"})],
		"off its middle": [have(design("wheel", size.merged({"off": 4.0})))],
	}
	var ran := {}
	for k in tyres:
		var f := v.make("RC car")
		if tyres[k]:
			swap(f, ["wheel_rc"], tyres[k])
		var road: Array = await sprint(f, t, Vector3(0, 0.06, 13.0))
		var lawn: Array = await sprint(f, t, Vector3(-8, 0.06, 24.0), 1.6)
		ran[k] = [road, lawn]
		print("  %s: road %.1f km/h, %.2f m in the first second, up and down %.1f mm; grass %.1f km/h, %.2f m" % [k, road[0] * 3.6, road[2], road[1], lawn[0] * 3.6, lawn[2]])
		check(f.whole.is_empty() and f.pieces.size() == 13, "%s: still whole" % k)
		if k == "off its middle":
			await shot("pf_hops")
		v.drop_frame(f)
	check(ran.printed[0][2] > 0.4 and ran.printed[0][0] > 1.5, "the car drives on printed wheels")
	check(ran.flexible[0][2] > ran.printed[0][2] * 1.15, "soft ones hold better when it starts: %.2f against %.2f m" % [ran.flexible[0][2], ran.printed[0][2]])
	check(ran["off its middle"][0][1] > ran.printed[0][1] + 2.0, "with the hole off the middle it hops: %.1f mm against %.1f" % [ran["off its middle"][0][1], ran.printed[0][1]])


func by_itself() -> void:
	var w := have(design("wheel", {"wide": 65.0, "high": 26.0}), 2, {"stuff": "flex"})
	var made := v.make("Robot")
	swap(made, ["wheel_65"], [w])
	made.put_down(World.BENCH_AT + Vector3(0.0, World.BENCH_TOP, 0.15), 0.0)
	await wait(0.3)
	await upload(made.board, "robot")
	made.put_down(Vector3(-1.9, 0, 1.6), 0.0)
	var from := made.global_position
	var far := 0.0
	var way := 0.0
	var last := from
	var until_ := Time.get_ticks_msec() + 14000
	while Time.get_ticks_msec() < until_:
		await wait(0.1)
		way += last.distance_to(made.global_position)
		last = made.global_position
		far = maxf(far, from.distance_to(last))
	check(way > 1.0 and made.whole.is_empty(), "the robot runs about on printed wheels by its own sketch: %.1f m, %.1f m away" % [way, far])


# ---- flying

func props(values := {}, how := {}) -> Array:
	var out := []
	for hand in [-1, 1]:
		out.append(have(design("prop", values.merged({"hand": hand}, true), "Propeller " + ("right" if hand < 0 else "left")), 2, {"supports": true, "infill": 1.0}.merged(how, true)))
	return out


func print_props(f: Frame, goods: Array) -> void:
	swap(f, ["prop_10r"], [goods[0]])
	swap(f, ["prop_10l"], [goods[1]])
	print("  %s\n  %s" % [Framing.of({"kind": goods[0]}).about, Framing.of({"kind": goods[1]}).about])


func hover() -> void:
	var f := v.make("Drone")
	print_props(f, props())
	f.told.connect(func(x): told.append(x))
	f.put_down(PAD, PI)
	await wait(0.5)
	await upload(f.board, "drone")
	await take(f)
	await tap(KEY_SPACE)
	await wait(0.6)
	await hold(KEY_W, 3.0)
	await wait(1.5)
	if not await need(height(f) > 1.0 and tilt(f) < 6.0, "it takes off on four printed propellers: %.2f m up" % height(f)):
		print("  ", told, f.sim.shafts())
		return
	var from := f.global_position
	var seen: Array = await watch(f, 10.0)
	print("  10 s: %.2f to %.2f m, %.1f degrees, %.2f m off, shafts %s" % (seen + [from.distance_to(f.global_position), f.sim.shafts()]))
	check(seen[1] - seen[0] < 0.6 and seen[2] < 8.0 and from.distance_to(f.global_position) < 1.0, "and hovers by its sketch, unchanged, for 10 s")
	await shot("pf_hover")
	press(KEY_S)
	await until(func(): return height(f) < 0.03, 10.0)
	await wait(0.4)
	await tap(KEY_SPACE)
	press(KEY_S, false)
	await wait(1.0)
	check(f.whole.is_empty() and told.is_empty() and height(f) < 0.05, "and lands whole: %s" % [told])


func burst() -> void:
	var f := v.make("Drone")
	print_props(f, props({"thick": 1.4}))
	f.told.connect(func(x): told.append(x))
	f.put_down(PAD, PI)
	await wait(0.5)
	await upload(f.board, "drone")
	await take(f)
	await tap(KEY_SPACE)
	await wait(0.6)
	press(KEY_W)
	await until(func(): return not told.is_empty(), 6.0)
	press(KEY_W, false)
	check(told.size() > 0 and told[0].contains("flown apart") and told[0].contains("mm thick near the hub"), "a propeller that is too thin flies apart, and the game says why: %s" % [told])
	await tap(KEY_SPACE)
	await wait(3.0)
	check(not f.whole.is_empty() and v.frames.size() > 1, "a blade lies about: %d frames" % v.frames.size())
	var halves: Array = v.frames.reduce(func(all, o): return all + o.pieces, []).filter(func(p): return p.get("cut"))
	check(halves.size() >= 2, "the propeller is in pieces: %d" % halves.size())
	for h in halves:
		check(Framing.of(h).mass < 0.012 and Framing.of(h).mass > 0.0005, "one of %.1f g" % (Framing.of(h).mass * 1000))
	await tap(KEY_F)
	await shot("pf_burst")
	# The repair needs a new one.
	bank.free_parts = false
	var broken: Dictionary = FramePrints.broken(f, v.debris(f))
	check(not broken.is_empty(), "it knows what broke in two: %s" % broken)
	var had := {}
	for g in broken:
		had[g] = bank.count(g)
		bank.take(g, had[g])
	check(v.lacks(f) == broken, "without a new one there is no repair: %s" % v.lacks(f))
	var white := {}
	for g in broken:  # printed again in another color
		white[g] = Prints.add(Prints.made[g].merged({"bands": [[0.0, "ededea"]]}, true))
		printing.stash(white[g], broken[g])
	check(v.lacks(f).is_empty(), "with new ones there is, in any color")
	var all: int = f.whole.pieces.size()
	v.repair(f)
	check(f.pieces.size() == all and not f.pieces.any(func(p): return p.get("cut")) and broken.keys().all(func(g): return bank.count(g) == 0 and bank.count(white[g]) == 0 and f.pieces.any(func(p): return p.kind == white[g])), "they come out of the drawers, and all is whole again: %d of %d" % [f.pieces.size(), all])


# ---- breaking

func snap() -> void:
	var out := {}
	for thick in [1.2, 5.0]:
		told = []
		var goods := have(design("bracket", {"thick": thick, "ribs": 0, "a": 40, "b": 40}), 1, {"infill": 1.0})
		var f := v.add_frame()
		f.told.connect(func(x): told.append(x))
		var plate := f.add_piece({"kind": "plate_100", "at": Transform3D()})
		var on := Framing.holes({"kind": goods, "at": Transform3D()})
		# Its lower side goes flat on the plate, with a heavy battery at the end of its upright one.
		var down := on.filter(func(h): return h.out.y < -0.9)
		var spot: Dictionary = f.holes().filter(func(h): return h.out.y > 0.9 and h.at.length() < 0.012)[0]
		var id := f.add_piece({"kind": goods, "at": Framing.meet({"kind": goods, "at": Transform3D()}, on.find(down[0]), spot, 0, Basis())})
		var b := f.find(id)
		check(f.joints.size() >= 1, "%.1f mm: held by %d screws" % [thick, f.joints.size()])
		var top: Vector3 = b.at * (Framing.middle(b) + Vector3(0, Framing.of(b).size.y / 2, 0))
		var load := f.add_piece({"kind": "lipo3s", "at": Transform3D(Basis(), top + Vector3(0, 0.02, 0)), "torn": true})
		f.hold(id, load, "glue", top, Vector3.UP)
		f.rebuild()
		f.put_down(Vector3(0, 0, 9.0), 0.0)
		await wait(0.6)
		check(f.whole.is_empty(), "%.1f mm: it holds the battery while it stands" % thick)
		f.global_position = Vector3(0, 0.5, 9.0)
		f._start(Vector3(0, 0, 0), Vector3(0, 0, 0))
		await wait(1.5)
		out[thick] = told.duplicate()
		print("  %.1f mm: %s, %d frames, %s" % [thick, told, v.frames.size(), f.pieces.map(func(p): return [p.kind.left(9), p.get("cut", [])])])
		for o in v.frames.duplicate():
			v.drop_frame(o)
	check(out[1.2].size() > 0 and out[1.2][0].contains("snapped") and RegEx.create_from_string("1.[12] mm thick").search(out[1.2][0]), "dropped from half a metre a thin one snaps, and the game says why: %s" % [out[1.2]])
	check(out[5.0].is_empty(), "a thick one holds")


# ---- from nothing

## A cube falls into the corner of a bracket that stands on the drive, and another one onto its wall.
func corner() -> void:
	main.player.global_position = Vector3(0.0, 0.02, 10.2)
	var alone := func(goods: String, at: Vector3) -> Frame:
		var f := v.add_frame()
		f.add_piece({"kind": goods, "at": Transform3D()})
		f.rebuild()
		f.global_position = at
		f._start(Vector3.ZERO)
		return f
	var angle := have(design("bracket", {"a": 80, "b": 80, "wide": 80, "ribs": 0}), 1, {"infill": 1.0})
	var cube := have(design("plate", {"long": 16, "wide": 16, "thick": 16, "round": 0, "fits": ""}), 2, {"infill": 1.0})
	var boxes := Framing.boxes({"kind": angle})
	var low: AABB = boxes.filter(func(b): return b.size.y < 0.01)[0]
	var wall: AABB = boxes.filter(func(b): return b.size.y > 0.03)[0]
	var way := Vector3(low.get_center().x - wall.get_center().x, 0, low.get_center().z - wall.get_center().z).normalized()
	var at := Vector3(0, 0.005 - low.position.y, 9.0)
	var f: Frame = alone.call(angle, at)
	await wait(0.8)
	var floor_ := f.to_global(low.get_center()).y + low.size.y / 2.0
	var inside: Frame = alone.call(cube, f.to_global(low.get_center() + way * 0.012 + Vector3(0, 0.055, 0)))
	await wait(1.0)
	check(f.sim.company() == 2, "the two are close")
	var up := inside.global_position.y - floor_
	check(up > 0.004 and up < 0.02, "a cube falls into the bracket's corner and lies on its lower side: %.1f mm above it" % (up * 1000.0))
	face(f.global_position)
	await shot("printed_corner")
	inside.global_position = f.to_global(low.get_center() - way * 0.1 + Vector3(0, 0.01, 0))
	inside._start(way * 1.5)
	await wait(0.6)
	var past := (inside.global_position - f.to_global(wall.get_center())).dot(way)
	check(past < 0.0, "from behind its wall stops it: %.0f mm" % (past * 1000.0))


func own() -> void:
	var s := Shape.new("")
	s.name = "Cog"
	var disc := Shape.new_step("round", "top", false)
	disc.merge({"x": 0.0, "y": 0.0, "from": 0.0, "high": 12.0, "wide": 60.0}, true)
	s.steps.append(disc)
	for i in 8:
		var tooth := Shape.new_step("box", "top", false)
		var at := Vector2.from_angle(TAU * i / 8) * 30.0
		tooth.merge({"x": at.x, "y": at.y, "from": 0.0, "high": 12.0, "w": 8.0, "h": 8.0, "turn": rad_to_deg(at.angle())}, true)
		s.steps.append(tooth)
	var hole := Shape.new_step("hole", "top", true)
	hole.merge({"fits": "axle", "x": 0.0, "y": 0.0}, true)
	s.steps.append(hole)
	s.changed()
	var i := Framing.of({"kind": have(s)})
	check(i.has("wheel") and near(i.wheel.r, 0.034, 0.0006), "a cog drawn from nothing is a wheel, for it has a hole for an axle: %s" % i.about)
	check(i.rolls.tread > 0.001, "and its teeth are its tread: %.1f mm" % (i.rolls.tread * 1000))
	var bar := Shape.new("")
	bar.name = "Bar"
	var body := Shape.new_step("box", "top", false)
	body.merge({"x": 0.0, "y": 0.0, "from": 0.0, "high": 4.0, "w": 90.0, "h": 12.0}, true)
	bar.steps.append(body)
	for x in [-40.0, 40.0]:
		var h := Shape.new_step("hole", "top", true)
		h.merge({"fits": "m3", "x": x, "y": 0.0}, true)
		bar.steps.append(h)
	bar.changed()
	var k := Framing.of({"kind": have(bar)})
	var m5 := Framing.of({"kind": have(design("bracket", {"fits": "m5"}))})
	check(not m5.has("wheel") and m5.holes.is_empty() and m5.about.contains("too wide for the M3 screws"), "holes for M5 screws make no wheel of a bracket: %s" % m5.about)
	check(k.holes.size() == 4 and not k.has("wheel") and k.boxes.size() == 1, "a bar with two holes is a bar: %s" % k.about)


func look() -> void:
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.fov = 40
	var soft := {"stuff": "flex", "color": "202024"}
	var car := v.make("RC car")
	var w := [have(design("wheel", {"wide": 65.0, "high": 26.0})), have(design("wheel", {"wide": 65.0, "high": 26.0, "tread": "smooth", "spokes": 6}), 1, soft), have(design("wheel", {"wide": 65.0, "high": 26.0, "spokes": 0, "deep": 5.0}), 1, {"color": "2255dd"}), have(design("wheel", {"wide": 65.0, "high": 26.0, "off": 6.0, "spokes": 3}), 1, {"color": "f2f2f2"})]
	swap(car, ["wheel_rc"], w)
	car.put_down(Vector3(0, 0, 9.0), 0.4)
	var drone := v.make("Drone")
	print_props(drone, props())
	drone.put_down(Vector3(1.0, 0, 9.0), 0.3)
	var row := [design("bracket"), design("mount"), design("prop", {"blades": 3, "wide": 130, "pitch": 90}), design("wheel", {"wide": 90.0})]
	for i in row.size():
		var g := have(row[i], 1, {"supports": true, "color": ["ff7a1a", "2255dd", "f2f2f2", "33aa44"][i]})
		printing.add_part(g).put_down(Vector3(-0.9 + i * 0.16, 0.0, 9.0), 0.5)
	await wait(1.0)
	cam.make_current()
	for p in [["car", car.global_position, Vector3(0.28, 0.2, 0.32)], ["drone", drone.global_position, Vector3(0.3, 0.3, 0.42)], ["prop", drone.pieces.filter(func(q): return Framing.of(q).has("prop")).map(func(q): return drone.global_transform * (q.at as Transform3D).origin)[0], Vector3(0.1, 0.09, 0.14)], ["parts", Vector3(-0.66, 0.03, 9.0), Vector3(0.0, 0.3, 0.45)]]:
		cam.global_position = p[1] + p[2]
		cam.look_at(p[1])
		await wait(0.2)
		await shot("pf_" + p[0])
	main.player.cam.make_current()
	ed.open(car)
	await wait(0.4)
	await from_list("Wheel")
	await frames(3)
	await shot("pf_editor")
	ed.close()
	# How it looks when a propeller has flown apart.
	var had := drone.pieces.size()
	FramePrints.burst(drone, drone.pieces.filter(func(q): return Framing.of(q).has("prop"))[0].id, 600.0)
	await wait(0.2)
	cam.make_current()
	cam.global_position = drone.global_position + Vector3(0.3, 0.35, 0.5)
	cam.look_at(drone.global_position)
	await wait(1.0)
	await shot("pf_broken")
	check(drone.pieces.size() == had and not drone.board.parts.any(func(d): return d.loose), "a propeller that flies apart leaves the drone whole, and nothing on its board is shaken loose: %d of %d pieces" % [drone.pieces.size(), had])
	main.player.cam.make_current()
	main.open_laptop()
	await frames(20)
	await desk_click(main.laptop.desk._buttons["Shapes"])
	await frames(3)
	await shot("pf_cards")
	for k in ["wheel", "prop", "mount"]:
		app().begin(k)
		await frames(6)
		await shot("pf_app_" + k)
		app().show_printer(true)
		await frames(6)
		await shot("pf_page_" + k)
		app().show_printer(false)
