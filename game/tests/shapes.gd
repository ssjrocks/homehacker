extends "res://tests/kit.gd"
## The Shapes program: parts from ready-made shapes, drawn by hand, and from STL files.
##   HH_PART=starts   every shape to start from, in small and large: closed, with the size it says
##   HH_PART=drawing  a plate drawn with the mouse, a hole, a slot, taking back, numbers
##   HH_PART=files    STL out and in, designs that are kept, a broken file, a copy
##   HH_PART=look     only pictures, for looking at


func steps() -> void:
	var part := OS.get_environment("HH_PART")
	for p in ["starts", "drawing", "files", "look"]:
		if part in ["", p]:
			await call(p)


func app() -> AppShapes:
	return main.laptop.desk._apps["Shapes"].get_child(0)


func open_app() -> void:
	main.open_laptop()
	await frames(30)
	await desk_click(main.laptop.desk._buttons["Shapes"])
	await need(app().is_visible_in_tree(), "the laptop has a program called Shapes")


## A point of a control on the laptop's screen, in the game's picture.
func on_screen(c: Control, at: Vector2) -> Vector2:
	var l: Laptop = main.laptop
	var on := (c.get_global_rect().position + at) / Vector2(Laptop.DESK)
	return l.cam.unproject_position(l._glass.to_global(Vector3((on.x - 0.5) * l._screen.x, (0.5 - on.y) * l._screen.y, 0)))


## A point of the flat view, in millimetres.
func on_view(x: float, y: float) -> Vector2:
	return on_screen(app().view, app().view.spot(Vector2(x, y)))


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


func card(name_: String) -> Button:
	return app()._cards.get_node(name_.validate_node_name())


func near(a: float, b: float, by := 0.02) -> bool:
	return absf(a - b) <= maxf(absf(b) * by, 0.02)


func size_of(s: Shape) -> Vector3:
	return s.facts().high - s.facts().low


# ---- the shapes to start from

func starts() -> void:
	for kind in ShapeKit.STARTS:
		if kind in ["", "stl"]:
			continue
		# As it comes, then with every value in turn at its lowest, in the middle and at its highest.
		var tries := [ShapeKit.values(kind)]
		for v in ShapeKit.start(kind).values:
			var some: Array = Rocketry.BODIES.keys() if v[2] is String and v[2] == "body" else v[2].map(func(o): return o[1]) if v[2] is Array else [v[3], (v[3] + v[4]) / 2, v[4]]
			for x in some:
				var t := ShapeKit.values(kind)
				t[v[0]] = x
				tries.append(t)
				if v[0] == "body":
					tries.append(ShapeKit.suit(kind, ShapeKit.values(kind), x))
		var bad := []
		for t in tries:
			var s := Shape.new(kind)
			s.values = t
			var f := s.facts()
			if f.open != 0 or f.volume < 1.0 or s.faces().is_empty():
				bad.append("%s: %d open, %.1f mm3" % [t, f.open, f.volume])
		check(bad.is_empty(), "%s: %d variants are closed and solid%s" % [ShapeKit.start(kind).name, tries.size(), " " + str(bad.slice(0, 3)) if bad else ""])
	var fin := Shape.new("fin")
	fin.values.merge({"root": 100.0, "tip": 50.0, "span": 60.0, "sweep": 20.0, "thick": 2.0, "edge": "square"}, true)
	check(near(fin.facts().volume, 100 * 60 * 2 * 0.75), "a square-edged fin has the volume it should: %.0f mm3" % fin.facts().volume)
	var plate := Shape.new("plate")
	check(plate.holes().size() == 8 and plate.holes().all(func(h): return near(h.wide, 3.4) and absf(h.out.z) == 1.0), "a plate knows its four holes from both sides")
	var bracket := Shape.new("bracket")
	check(bracket.holes().size() == 8 and bracket.holes().filter(func(h): return h.out.y != 0.0).size() == 4, "a bracket has holes in both of its sides")
	var box := Shape.new("box")
	var lid := Shape.new("box")
	lid.values.piece = "lid"
	check(near(size_of(box).x, size_of(lid).x) and near(size_of(box).y, size_of(lid).y), "a lid is as large as its box")
	# Every hole goes through a plate.
	var short := []
	for f in ShapeKit.FITS:
		var p := Shape.new("plate")
		p.values.merge({"fits": "", "thick": 10.0}, true)
		var all: float = p.facts().volume
		var s := Shape.new_step("hole", "top", true)
		s.fits = f
		if ShapeKit.FITS[f].has("deep"):
			s.merge({"through": false, "high": ShapeKit.FITS[f].deep, "from": 10.0 - ShapeKit.FITS[f].deep}, true)
		p.steps.append(s)
		p.changed()
		var area := 0.0
		for l in ShapeKit.fit(f):
			area += Solid.area(l)
		if p.facts().open or not near(all - p.facts().volume, area * ShapeKit.FITS[f].get("deep", 10.0)):
			short.append("%s %.1f" % [f, all - p.facts().volume])
	check(short.is_empty(), "%d kinds of holes cut out what they should %s" % [ShapeKit.FITS.size(), short if short else ""])


# ---- drawing with the mouse

func drawing() -> void:
	await open_app()
	check(app()._cards.get_child_count() == ShapeKit.STARTS.size(), "it asks what you would like to make")
	await click_at(on_screen(card("Rocket fin"), Vector2(90, 60)))
	await need(app().shape != null and app().shape.start == "fin", "a click on the fin starts one")
	check(app().shape.name == "Rocket fin" and "Rocket fin" in Shape.files(), "it has a name and a file")
	# The number for how far it sticks out.
	var spin: SpinBox = app()._values.get_node("Sticks out").find_children("*", "SpinBox", true, false)[0]
	var line := spin.get_line_edit()
	await click_at(on_screen(line, line.size / 2))
	line.select_all()
	type_text("120")
	await tap(KEY_ENTER)
	check(near(size_of(app().shape).x, 120), "typing 120 makes it stick out 120 mm: %.1f" % size_of(app().shape).x)
	var body: OptionButton = app()._values.get_node("Fits on").find_children("*", "OptionButton", true, false)[0]
	var k := Rocketry.BODIES.keys().find("tube_25")
	body.select(k)
	body.item_selected.emit(k)
	await frames(3)
	check(size_of(app().shape).x < 40.0, "a fin for a slim tube is small: %.0f mm" % size_of(app().shape).x)
	app().view.grab_focus()
	await undo_keys()
	check(near(size_of(app().shape).x, 120), "Ctrl+Z brings the large one back")
	await undo_keys()
	check(near(size_of(app().shape).x, 80), "and the first one")

	# From nothing.
	app().new_design()
	await frames(3)
	await click_at(on_screen(card("Nothing"), Vector2(90, 60)))
	await need(app().shape != null and app().view.view == "top" and app().view.tool == "outline", "\"Nothing\" opens an empty bed from above, ready to draw")
	for p in [Vector2(-40, -20), Vector2(40, -20), Vector2(40, 10), Vector2(0, 30), Vector2(-40, 10), Vector2(-40, -20)]:
		await click_at(on_view(p.x, p.y))
	var s: Shape = app().shape
	await need(s.steps.size() == 1, "clicking corner after corner makes an outline")
	check(near(s.facts().volume, (80 * 30 + 80 * 20 / 2.0) * 5), "it is 5 mm high: %.0f mm3" % s.facts().volume)
	check(app().view.tool == "", "and can be moved at once")
	await desk_click(app()._tools["round"])
	await desk_click(app()._adds)
	await drag(on_view(0, 0), on_view(10, 0))
	check(s.steps.size() == 2 and near(s.steps[1].wide, 20, 0.06), "dragging from the middle makes a round piece: %s" % s.steps[-1])
	check(near(size_of(s).z, 10), "it stands on top of the plate: %.1f mm high" % size_of(s).z)
	await desk_click(app()._tools["hole"])
	await click_at(on_view(0, 0))
	check(s.steps.size() == 3 and s.steps[2].fits == "m3" and s.holes().size() == 2, "a click makes a hole for an M3 screw")
	check(near(s.holes()[0].at.distance_to(s.holes()[1].at), 10), "right through both: %.1f mm" % s.holes()[0].at.distance_to(s.holes()[1].at))
	await desk_click(app()._tools["box"])
	await desk_click(app()._cuts)
	var before: float = s.facts().volume
	await drag(on_view(-35, -15), on_view(-25, 5))
	check(near(before - s.facts().volume, 10 * 20 * 5), "a cut goes through the plate: %.0f mm3 less" % (before - s.facts().volume))
	# It is still selected: move it, then stretch it by a corner.
	await drag(on_view(-30, -5), on_view(-20, -5))
	check(near(s.steps[3].x, -20), "dragging moves it: to %.1f" % s.steps[3].x)
	await drag(on_view(-15, 5), on_view(-13, 8))
	check(near(s.steps[3].w, 12) and near(s.steps[3].h, 23) and near(s.steps[3].x, -19), "a corner stretches it: %s x %s" % [s.steps[3].w, s.steps[3].h])
	await undo_keys()
	await undo_keys()
	check(near(s.steps[3].x, -30) and near(s.steps[3].w, 10), "both can be taken back")
	# Not all the way through.
	var through: Button = app()._step.find_children("*", "CheckButton", true, false)[0]
	await desk_click(through)
	check(not s.steps[3].through and near(before - s.facts().volume, 0.0, 0.0), "a pocket starts at the highest point, which is above this plate")
	# From the front.
	await desk_click(app()._views["front"])
	await desk_click(app()._tools["box"])
	await desk_click(app()._adds)
	await drag(on_view(20, 0), on_view(30, 25))
	check(s.steps.size() == 5 and s.steps[4].view == "front" and near(size_of(s).z, 25), "a wall drawn from the front: %.0f mm high" % size_of(s).z)
	check(near(s.steps[4].from + s.steps[4].high, -20), "it grows towards the eye from the front of the plate: %s" % s.steps[4])
	await desk_click(app()._views["3d"])
	# In 3D a click on it picks it, and its arrow pulls it.
	var v := app().view
	v.pick(-1)
	await frames(2)
	var on := v.to_screen(Vector3(25, -25, 20))
	await click_at(on_screen(v, on))
	check(v.selected == 4, "a click in 3D picks the wall: %d" % v.selected)
	var hand: Array = v._handles()[0]
	var pull: Vector2 = (hand[1] - hand[2]).normalized() * 40
	await drag(on_screen(v, hand[1]), on_screen(v, hand[1] + pull))
	check(s.steps[4].high > 6.0 and near(s.steps[4].from + s.steps[4].high, -20), "its arrow makes it thicker: %.1f mm" % s.steps[4].high)
	var turn := v._turn
	await drag(on_screen(v, Vector2(30, 30)), on_screen(v, Vector2(130, 60)))
	check(v._turn != turn, "dragging beside it turns the picture")
	await tap(KEY_ESCAPE)


func undo_keys() -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = KEY_Z
		e.physical_keycode = KEY_Z
		e.ctrl_pressed = true
		e.pressed = down
		Input.parse_input_event(e)
	await frames(3)


# ---- files

func files() -> void:
	await open_app()
	app().begin("bracket")
	var first := app().shape
	app()._export()
	check(FileAccess.file_exists(Paths.stl().path_join("Bracket.stl")), "a design is saved as an STL file")
	# A file that another program wrote as text, and one that isn't closed.
	var f := FileAccess.open(Paths.stl().path_join("broken.stl"), FileAccess.WRITE)
	f.store_buffer(Triangles.write_stl(first.faces().slice(0, -3)))
	f.close()
	app().new_design()
	await frames(4)
	check(card("broken_stl") != null and card("broken_stl").disabled, "a file with a hole in its skin can't be used, and says so")
	app().begin("stl", "Bracket.stl")
	var s := app().shape
	check(s.name == "Bracket 2" and near(s.facts().volume, first.facts().volume, 0.001), "the STL file comes back in with the same volume")
	check(near(s.facts().low.x, -s.facts().high.x) and near(s.facts().low.z, 0), "on the middle of the bed")
	app()._change("", func(): s.values.size = 200.0)
	check(near(s.facts().volume, first.facts().volume * 8, 0.001), "at 200 % it is eight times as much")
	app().view.add(Shape.new_step("hole", "top", true).merged({"x": 0.0, "y": 10.0}))
	check(s.steps.size() == 1 and s.facts().volume < first.facts().volume * 8, "and it can be cut into")
	# Kept.
	app().store()
	app().open("Bracket")
	check(app().shape.start == "bracket", "another design opens")
	app().open("Bracket 2")
	check(app().shape.steps.size() == 1 and app().shape.values.size == 200.0 and app().shape.file == "Bracket.stl", "the first one is as it was left")
	app()._copy()
	check(app().shape.name == "Bracket 3" and Shape.files().size() == 3, "a copy has a name of its own")
	app()._title.text = "Holder"
	app()._rename()
	check("Holder" in Shape.files() and "Bracket 3" not in Shape.files(), "a design can be renamed")
	# A file from a player who wrote nonsense into it.
	var bad := FileAccess.open(Shape.file_of("odd"), FileAccess.WRITE)
	bad.store_string('{"shape": 1, "start": "plate", "values": {"long": 1e9, "fits": 7}, "steps": [{"kind": "hole", "fits": "x"}, 5, {"kind": "round", "wide": 4}]}')
	bad.close()
	app().open("odd")
	check(app().shape.name == "odd" and app().shape.values.long == 200.0 and app().shape.steps.size() == 1, "a file with nonsense in it opens with what makes sense")
	await tap(KEY_ESCAPE)


# ---- pictures

func look() -> void:
	if DisplayServer.get_name() == "headless":
		return
	await open_app()
	await shot("shapes_begin")
	app().begin("fin")
	await shot("shapes_fin")
	app().begin("bay")
	app().view.add(Shape.new_step("hole", "front", true).merged({"x": 0.0, "y": 60.0, "fits": "usb_c"}, true))
	await shot("shapes_bay")
	app().begin("plate")
	var s := app().shape
	for t in [["box", "top", false, {"x": 10.0, "y": 0.0, "w": 20.0, "h": 14.0}], ["hole", "top", true, {"x": -15.0, "y": 0.0, "fits": "servo", "turned": true}],
			["outline", "front", false, {"x": 0.0, "y": 12.0, "points": [[-20, -10], [20, -10], [10, 10], [-10, 10]]}]]:
		app().view.add(Shape.new_step(t[0], t[1], t[2]).merged(t[3], true))
	await shot("shapes_3d")
	app().look("top")
	app().view.pick(0)
	await shot("shapes_top")
	app().look("front")
	app().view.pick(s.steps.size() - 1)
	await shot("shapes_front")
