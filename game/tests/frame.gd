extends "res://tests/kit.gd"
## Builds a robot from nothing in the frame editor, with the mouse and the keys. Then undo, a crash that
## breaks a car, its repair, and all of it in a saved garage.
## Parts: build (default), arm (a drone's, at 45 degrees), crash, save, table.
var v: Vehicles
var ed: FrameEditor

func steps() -> void:
	v = Vehicles.of(main)
	ed = v.editor
	await wait(0.3)
	await call(OS.get_environment("HH_PART") if OS.get_environment("HH_PART") else "build")


func build() -> void:
	for w in ReadyMade.LIST:
		var f := v.make(w)
		var bad := []
		for a in f.pieces:
			for b in f.pieces:
				if a.id < b.id and Framing.clash(a, b):
					bad.append([a.kind, b.kind])
		check(bad.is_empty() and f.groups().size() == 1, "%s: nothing in the way %s, all in one: %s" % [w, bad, f.groups().map(func(g): return g.map(func(i): return f.find(i).kind)) if f.groups().size() > 1 else ""])
		var alone: float = f.pieces.reduce(func(sum, p): return sum + (Framing.mass(p) if p.kind != "board" else 0.0), 0.0)
		check(f.sim.mass() - alone < 0.06, "%s weighs %.0f g, of that its board %.0f g" % [w, f.sim.mass() * 1000, (f.sim.mass() - alone) * 1000])
		check(f.pieces.all(func(p): return not Framing.of(p).get("part", false) or f.board.find(p.part)), w + ": its parts are on the board")
		v.drop_frame(f)

	var bank: Bank = main.bank
	bank.free_parts = false
	bank.stock.clear()
	for k in ["plate_100", "gearmotor", "wheel_65", "standoff_20", "caster", "lipo", "drv8833", "tube_100"]:
		bank.give(k, 2)
	main.player.global_position = Vehicles.CRATE_AT + Vector3(0, 0.02, 1.1)
	await wait(0.2)
	face(Vehicles.CRATE_AT + Vector3(0, 0.15, 0))
	await wait(0.2)
	await tap(KEY_F)
	if not await need(main.mode == "frame" and ed.frame != null, "F at the crate starts a new frame"):
		return
	await wait(0.2)
	await _from_drawer("plate_100")
	await _on(Vector3.ZERO)
	check(ed.frame.pieces.size() == 1 and bank.count("plate_100") == 1, "a plate to start with")
	await _from_drawer("tube_100")
	await _on(Vector3(0, 0.0015, 0))
	check(ed.frame.joints.size() == 9 and bank.count("tube_100") == 1, "a tube on it, held by nine screws: %d" % ed.frame.joints.size())
	check(not ed._hold.is_empty(), "the next one is in hand")
	await shot("frame_tube")
	await tap(KEY_ESCAPE)
	ed.undo()
	check(ed.frame.pieces.size() == 1 and bank.count("tube_100") == 2, "undo puts it back into the drawer")
	await _from_drawer("gearmotor")
	check(ed._hold.is_empty(), "a motor wants a board first")
	await tap(KEY_ESCAPE)
	if not await need(main.mode == "walk" and main.player.held is Frame, "done: it is in the player's hands"):
		return
	var f: Frame = main.player.held
	main.player.put_down(Vector3(0.4, 0.0, 0.2))

	# A board from the pile goes onto it.
	var b: ProtoBoard = main.add_board("half")
	main.player.pick_up(b)
	main.player.global_position = Vector3(0.4, 0.02, 1.2)
	await wait(0.3)
	face(f.global_position)
	await wait(0.2)
	await tap(KEY_F)
	check(main.mode == "frame" and ed._hold.has("board"), "F with a board in hand mounts it")
	await tap(KEY_R)  # lengthwise, so that it leaves room for the wheels
	await _on(Vector3(0, 0.0015, -0.018))
	if not await need(f.board == b and f.pieces.size() == 2, "the board is on the frame"):
		return
	ed._pitch = -0.9
	ed._place_cam()
	for x in [-0.02, 0.02]:
		await _from_drawer("gearmotor")
		await _on(Vector3(x, -0.0015, -0.02))
	check(f.pieces.filter(func(p): return p.kind == "gearmotor" and p.get("part", 0)).size() == 2, "two motors under it")
	check(b.parts.size() == 2 and bank.count("gearmotor") == 0, "their wires are in the board")
	for side in [-1, 1]:
		await _from_drawer("wheel_65")
		ed._yaw = f.global_rotation.y + side * 1.3
		ed._pitch = -0.3
		ed._place_cam()
		var motor: Dictionary = f.pieces.filter(func(p): return p.kind == "gearmotor" and p.at.origin.x * side > 0.0)[0]
		await _on(motor.at * (Vector3(side * 12.0 * signf(motor.at.basis.x.x), 0, -20) * 0.001))
	check(f.joints.filter(func(j): return j.how == "press").size() == 2, "a wheel on each axle")
	await shot("frame_wheels")
	await tap(KEY_ESCAPE)
	ed._yaw = f.global_rotation.y
	ed._pitch = -0.9
	ed._place_cam()
	await _from_drawer("lipo")
	ed._pitch = 0.9
	ed._place_cam()
	await _on(Vector3(0.0, 0.0015, 0.0385))
	check(f.pieces.any(func(p): return p.kind == "lipo") and f.joints.any(func(j): return j.how == "strap"), "the battery is strapped on")
	check(f.groups().size() == 1, "everything hangs together")
	await _on(Vector3(-0.02, -0.02, -0.02))
	await tap(KEY_ESCAPE)
	await tap(KEY_ESCAPE)
	await wait(1.5)
	check(main.mode == "walk" and f.global_position.y < 0.1, "it stands on the floor: %.3f" % f.global_position.y)
	await shot("frame_floor")


## One arm of a drone, out of the drawers: the tube goes out from a corner, and what sits on it lies along it.
## Then the whole drone by the menu.
func arm() -> void:
	var bank: Bank = main.bank
	bank.free_parts = false
	bank.stock.clear()
	for k in ["plate_drone", "tube_200", "standoff_40", "motor2212", "prop_10r", "esc", "lipo3s"]:
		bank.give(k, 1)
	var f := v.add_frame()
	ed.open(f)
	await wait(0.3)
	await _from_drawer("plate_drone")
	await _on(Vector3.ZERO)
	var b: ProtoBoard = main.add_board("half")
	f.mount(b, Transform3D(Basis(), Vector3(0, 0.0115, 0.0)), f.pieces[0].id)
	f.rebuild()
	var way := Vector3(1, 0, 1).normalized()
	ed._pitch = 0.9
	ed._dist = 0.95
	ed._place_cam()
	await _from_drawer("tube_200")
	await _on(way * 0.05 + Vector3(0, 0.0015, 0))
	var tube: Dictionary = f.pieces[-1]
	if not await need(tube.kind == "tube_200", "a tube on the plate's corner"):
		return
	var along: Vector3 = tube.at.basis.z
	check(absf(along.dot(way)) > 0.999, "it lies at 45 degrees: %s" % along)
	await tap(KEY_ESCAPE)
	var tip: Vector3 = tube.at * Vector3(0, 0.005, 0.08 * signf(along.dot(way)))
	await _from_drawer("motor2212")
	await _on(tip)
	var motor: Dictionary = f.pieces[-1]
	var screws := f.joints.filter(func(j): return motor.id in [j.a, j.b])
	check(motor.kind == "motor2212" and screws.size() == 2, "the motor sits on it with two screws: %d" % screws.size())
	await _from_drawer("prop_10r")
	await _on(motor.at * Vector3(0, 0.034, 0))
	check(f.pieces[-1].kind == "prop_10r" and f.joints[-1].how == "press", "a propeller on its shaft")
	await _from_drawer("esc")
	await _on(way * 0.075 + Vector3(0, 0.0115, 0))
	var esc: Dictionary = f.pieces[-1]
	check(esc.kind == "esc" and absf(esc.at.basis.z.dot(way)) > 0.999 or absf(esc.at.basis.x.dot(way)) > 0.999, "the controller lies along the tube")
	check(b.find(esc.part).get("mot", 0) == motor.part, "and drives that motor")
	check(f.sim.build(JSON.stringify(f.definition())) == "" and f.definition().props.size() == 1, "the simulation knows its propeller")
	await shot("frame_arm")
	for k in ReadyMade.bill("Drone"):
		bank.give(k, 4)
	f.board.parts = []
	ed.close()
	v.drop_frame(main.player.held if main.player.held is Frame else f)
	main.player.held = null
	var g := v.add_frame()
	ed.open(g)
	await wait(0.2)
	ed.build_ready("Drone")
	await wait(0.3)
	check(g.pieces.size() == 24 and g.definition().props.size() == 4, "the menu builds a whole one from the drawers: %d pieces" % g.pieces.size())


func crash() -> void:
	var f := v.make("RC car")
	f.put_down(Vector3(0, 0.0, 9.0), 0.0)
	var pieces := f.pieces.size()
	await wait(0.4)
	f.global_position = Vector3(0, 3.5, 9.0)
	f._start(Vector3(0, 0, -5), Vector3(6, 0, 3))
	await wait(2.5)
	check(v.frames.size() > 1, "a fall from the roof breaks it: %d parts lie about" % v.frames.size())
	check(f.pieces.size() < pieces, "%d of %d pieces are left on it" % [f.pieces.size(), pieces])
	await shot("frame_broken")
	check(v.frames.all(func(o): return o.global_position.y > -0.05 and o.global_position.y < 0.4), "nothing falls through the ground")
	ed.open(f)
	await wait(0.2)
	v.repair(f)
	ed.close()
	check(v.frames.size() == 1 and f.pieces.size() == pieces and f.groups().size() == 1, "the repair puts everything back")
	check(not f.board.parts.any(func(d): return d.loose and not d.kind in ["servo", "rc_rx", "esc_car"]), "its motor and battery are plugged in again")
	await wait(1.0)


func save() -> void:
	var f := v.make("Robot")
	f.put_down(Vector3(1.0, 0.0, 9.0), 0.5)
	v.add_sender().put_down(Vector3(1.5, 0.02, 9.0), 0.0)
	f.title = "Rover"
	await wait(0.6)
	var d: Dictionary = JSON.parse_string(JSON.stringify(v.to_save()))
	var boards: Array = main.boards.map(func(b): return JSON.parse_string(JSON.stringify(b.to_save())))
	check(d.frames.size() == 1 and d.frames[0].board == main.boards.size() - 1, "saved")
	var n: ProtoBoard = main.add_board("half")
	n.from_save(boards[-1])
	main.boards.insert(int(d.frames[0].board), n)
	v.from_save(d)
	var g: Frame = v.frames[-1]
	check(g.title == "Rover" and g.pieces.size() == f.pieces.size() and g.joints.size() == f.joints.size() and g.board == n, "and loaded again")
	check(g.global_position.distance_to(f.global_position) < 0.01, "where it stood")
	check(v.senders.size() == 2, "the transmitter too")
	var p := v.make("Plane")
	p.put_down(Vector3(3.0, 0.0, 14.0), 0.0)
	await wait(0.3)
	d = JSON.parse_string(JSON.stringify(v.to_save()))
	d.frames = d.frames.filter(func(o): return o.title == "plane")
	var with: ProtoBoard = main.add_board("half")
	with.from_save(JSON.parse_string(JSON.stringify(p.board.to_save())))
	main.boards.insert(int(d.frames[0].board), with)
	v.from_save(d)
	var q: Frame = v.frames[-1]
	check(q.pieces.size() == p.pieces.size() and q.joints.size() == p.joints.size() and absf(q.balance()) < 5.0, "a plane, too")
	var flaps := func(o: Frame): return o.definition().wings.map(func(w): return [w.get("flap", -1), w.get("way", 0)])
	check(flaps.call(q) == flaps.call(p) and flaps.call(q).filter(func(w): return w[0] >= 0).size() == 4, "with its four flaps on their servos")


## Clicks a piece in the list on the left.
func _from_drawer(kind: String) -> void:
	var b: Button = ed._buttons[kind]
	(b.get_parent().get_parent() as ScrollContainer).ensure_control_visible(b)
	await frames(3)
	await click_at(b.get_global_rect().get_center())


## Clicks a point of the frame.
func _on(local: Vector3) -> void:
	await click_at(ed.cam.unproject_position(ed.frame.global_transform * local))


## On a table that is moved.
func table() -> void:
	var t: Furniture = main.add_furniture("table_fold")
	t.put_down(Vector3(0, 0, 9.0), 0.0)
	await wait(0.3)
	var f := v.make("Robot")
	f.put_down(Vector3(0.1, t._foot.end.y, 9.0), 0.4)
	await wait(1.0)
	var high := f.global_position.y
	check(high > 0.6, "the robot stands on the table: %.2f m" % high)
	main.player.global_position = Vector3(0, 0.02, 10.6)
	main.player.look(0.0, -0.2)
	await wait(0.2)
	main.player.pick_up(t)
	main.player.look(-0.9, -0.2)
	await wait(1.0)
	main.player.put_down()
	await wait(1.0)
	var on := t.to_local(f.global_position)
	check(t.global_position.distance_to(Vector3(0, 0, 9.0)) > 0.5, "the table has moved")
	check(absf(on.x - 0.1) < 0.03 and absf(on.z) < 0.03 and absf(on.y - high) < 0.02, "and the robot with it: %s" % on)
