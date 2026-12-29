extends "res://tests/kit.gd"
## A robot entirely from scrap: takes an old toy apart with real clicks, saws up its case, builds a frame out of
## the crate of used parts, and drives it with the toy's own remote control. Nothing is bought.

var it: Scrap
var v: Vehicles
var ed: FrameEditor


func steps() -> void:
	it = Scrap.it
	v = Vehicles.of(main)
	ed = v.editor
	match OS.get_environment("HH_PART"):
		"build": await build()
		"keep": await keep()
		"look": await look()
		_:
			await build()
			await keep()


# ---- from the toy to the robot

func build() -> void:
	var bank: Bank = main.bank
	bank.free_parts = false
	var had := [bank.money, bank.stock.duplicate()]
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var toy := Gadgets.make("crawler", 6, "works", rng)
	for ref in toy.bits:
		toy.bits[ref].merge({"fault": "", "amount": 0.0}, true)
	toy.bits.M2.merge({"fault": "weak", "amount": 0.5}, true)
	toy.bits.B1.charge = 0.9
	var g := it.add_gadget(toy)
	g.put_down(Vector3(0.9, 0.0, -1.9), 0.0)
	main.player.global_position = Vector3(0.9, 0.02, -0.9)
	await strip(g)
	check(it.box.items.size() == 9, "all nine parts of the toy lie in the crate: %d" % it.box.items.size())
	var p := it.panel
	check(p._next().contains("sawn up"), "it says: " + p._next())
	await shot("scraprobot_1_empty")
	await click_on(button(p, "Saw up the case"))
	check(main.mode == "walk" and not is_instance_valid(g), "sawn up: " + main._toast.text)
	var count := func(k: String) -> int: return it.box.items.filter(func(i): return i.kind == k).size()
	check(count.call("cut_100") == 1 and count.call("toy_wheel") == 4 and count.call("skid") == 1, "a plate, four wheels and a skid lie in the crate")

	# The floor first, then the board on it.
	main.player.global_position = Vehicles.CRATE_AT + Vector3(0, 0.02, 1.1)
	await wait(0.2)
	face(Vehicles.CRATE_AT + Vector3(0, 0.15, 0))
	await wait(0.2)
	await tap(KEY_F)
	if not await need(main.mode == "frame" and ed.frame != null, "F at the crate of frames starts a new one"):
		return
	await wait(0.2)
	await from_crate("cut_100")
	await on(Vector3.ZERO)
	check(ed.frame.pieces.size() == 1 and count.call("cut_100") == 0, "the plate that was a toy is the floor")
	await from_crate("skid")
	ed._pitch = -0.9
	ed._place_cam()
	await on(Vector3(0, -0.0015, -0.03))
	check(ed.frame.joints.size() == 2, "the skid hangs under it by two screws: %d" % ed.frame.joints.size())
	ed.undo()
	check(ed.frame.pieces.size() == 1 and count.call("skid") == 1, "undo puts it back into the crate")
	await from_crate("skid")
	await on(Vector3(0, -0.0015, -0.03))
	await tap(KEY_ESCAPE)
	await tap(KEY_ESCAPE)
	var f: Frame = main.player.held
	main.player.put_down(Vector3(0.4, 0.0, 0.2))
	var b: ProtoBoard = main.boards[0]
	b.parts.clear()
	b.wires.clear()
	b.rebuild()
	main.player.pick_up(b)
	main.player.global_position = Vector3(0.4, 0.02, 1.2)
	await wait(0.3)
	face(f.global_position)
	await wait(0.2)
	await tap(KEY_F)
	await tap(KEY_R)
	ed._pitch = 0.8
	ed._place_cam()
	await on(Vector3(0, 0.0015, -0.018))
	if not await need(f.board == b, "a board on top"):
		return
	ed._pitch = -0.9
	ed._place_cam()
	for x in [-0.02, 0.02]:  # the good motor on the left, the weak one on the right
		await from_crate("gearmotor", "weak" if x > 0 else "")
		await tap(KEY_R)  # turned round: the axle at the back, or the battery behind it tips the robot over
		await tap(KEY_R)
		await on(Vector3(x, -0.0015, 0.02))
	var motors := f.pieces.filter(func(q): return q.kind == "gearmotor")
	check(motors.size() == 2 and count.call("gearmotor") == 0 and b.parts.size() == 2, "both motors of the toy under it, with their wires in the board")
	check(b.parts.any(func(d): return d.used.fault == "weak"), "the weak one is still weak")
	for side in [-1, 1]:
		await from_crate("toy_wheel")
		ed._yaw = f.global_rotation.y + side * 1.3
		ed._pitch = -0.3
		ed._place_cam()
		var motor: Dictionary = motors.filter(func(q): return q.at.origin.x * side > 0.0)[0]
		await on(motor.at * (Vector3(side * 12.0 * signf(motor.at.basis.x.x), 0, -20) * 0.001))
	check(f.joints.filter(func(j): return j.how == "press").size() == 2 and count.call("toy_wheel") == 2, "a wheel of the toy on each axle")
	await tap(KEY_ESCAPE)
	ed._yaw = f.global_rotation.y
	ed._pitch = 0.9
	ed._place_cam()
	await from_crate("lipo")
	await on(Vector3(0.0, 0.0015, 0.0385))
	check(f.pieces.any(func(q): return q.kind == "lipo") and count.call("lipo") == 0, "its battery is strapped on")
	check(f.groups().size() == 1, "everything hangs together")
	# Off again and on again.
	ed.picked = f.pieces.filter(func(q): return q.kind == "gearmotor" and q.at.origin.x > 0.0)[0].id
	ed._show_inspector()
	await frames(2)
	await shot("scraprobot_2_editor")
	ed.remove_picked()
	var back: Array = it.box.items.filter(func(i): return i.kind == "gearmotor")
	check(back.size() == 1 and back[0].fault == "weak" and back[0].age == 6 and bank.count("gearmotor") == 0, "a motor taken off lies in the crate again, as old and as weak as it was")
	ed.undo()
	check(count.call("gearmotor") == 0 and f.pieces.filter(func(q): return q.kind == "gearmotor").size() == 2 and b.parts.size() == 3, "undo puts it back on")
	await tap(KEY_ESCAPE)
	await wait(1.0)

	wire(f)
	check(bank.money == had[0] and bank.stock == had[1], "nothing was bought, and nothing new came out of the drawers")
	# The remote control is in the crate as well.
	main.player.global_position = it.crate.global_position + Vector3(-1.0, 0.02, 0)
	await wait(0.2)
	face(it.crate.global_position + Vector3(0, 0.12, 0))
	await wait(0.2)
	await tap(KEY_F)
	if not await need(it.sorting.visible, "F looks through the crate"):
		return
	it.sorting.list.pick(it.box.items.filter(func(i): return i.kind == "toy_remote")[0].uid)
	await frames(3)
	await shot("scraprobot_3_crate")
	await click_on(button(it.sorting, "Take it out"))
	var r := main.player.held as ToyRemote
	if not await need(r != null and main.mode == "walk", "the remote control is in the player's hands"):
		return
	await drive(f, r)


## Drives it on the road in front of the garage.
func drive(f: Frame, r: ToyRemote) -> void:
	f.global_transform = Transform3D(Basis(), Vector3(0, 0.06, 13.0))
	f._start(Vector3.ZERO)
	main.player.global_position = Vector3(1.5, 0.02, 14.5)
	face(f.global_position)
	await wait(1.0)
	check(f.sim.velocity().length() < 0.02, "without its remote it stands still")
	await tap(KEY_F)
	await wait(0.5)
	check(main.mode == "pilot" and r.on, "F switches it on")
	var rx: Dictionary = f.board.parts.filter(func(d): return d.kind == "toy_rx")[0]
	check(DriveParts.words(f.board, rx, f.board.looks[rx.id]).begins_with("Hears"), "the receiver hears it: " + r.state())
	var from := f.global_transform
	press(KEY_W)
	await wait(3.0)
	press(KEY_W, false)
	var gone := from.affine_inverse() * f.global_position
	var turned := rad_to_deg(wrapf(f.global_rotation.y, -PI, PI))
	print("  after 3 s: %s, turned %.0f degrees" % [gone, turned])
	check(gone.length() > 0.4 and gone.z < -0.2, "W drives it ahead")
	check(turned < -8.0 and turned > -150.0, "the weak motor on the right makes it pull to that side")
	await shot("scraprobot_4_drive")
	await wait(0.6)
	var yaw := f.global_rotation.y
	press(KEY_A)
	await wait(0.6)
	press(KEY_A, false)
	turned = rad_to_deg(wrapf(f.global_rotation.y - yaw, -PI, PI))
	check(turned > 15.0, "A turns it to the left on the spot: %.0f degrees" % turned)
	press(KEY_S)
	await wait(1.0)
	check((f.global_basis.inverse() * f.sim.velocity()).z > 0.1, "S drives it back")
	press(KEY_S, false)
	await tap(KEY_F)
	await wait(1.0)
	check(main.mode == "walk" and f.sim.velocity().length() < 0.05 and f.groups().size() == 1, "switched off it stops, in one piece")


# ---- what else

func keep() -> void:
	var f := robot()
	f.put_down(Vector3(1.0, 0.0, 9.0), 0.5)
	it.add_remote().put_down(Vector3(1.5, 0.02, 9.0), 0.0)
	it.box.add({"kind": "roller", "from": "Plonk Jet 200", "age": 9, "model": "printer"})
	await wait(0.5)
	var n: int = main.boards.size()
	var remotes := it.remotes.size()
	var d: Dictionary = JSON.parse_string(JSON.stringify(v.to_save()))
	var s: Dictionary = JSON.parse_string(JSON.stringify(it.to_save()))
	d.frames = [d.frames[-1]]
	var again: ProtoBoard = main.add_board("half")
	again.from_save(JSON.parse_string(JSON.stringify(f.board.to_save())))
	d.frames[0].board = n
	v.from_save(d)
	var g: Frame = v.frames[-1]
	check(g.pieces.size() == f.pieces.size() and g.joints.size() == f.joints.size(), "a robot of scrap is saved and loaded")
	check(g.pieces.all(func(p): return p.kind == "board" or p.used.age == 6) and ScrapParts.paint(g.pieces[0]) == Gadgets.MODELS.crawler.shell, "with its story and its colors")
	it.from_save(s)
	check(it.remotes.size() == remotes * 2 and it.box.items.any(func(i): return i.kind == "roller"), "so are the remote control and what lies in the crate")
	check(Shared.not_yet(g).contains("something old"), "it can't be shared: " + Shared.not_yet(g))

	# A wheel is gone after a crash: the crate has another.
	g.whole = {"pieces": g.pieces.duplicate(true), "joints": g.joints.duplicate(true)}
	g.remove_piece(g.pieces.filter(func(p): return p.kind == "toy_wheel")[0].id)
	g.rebuild()
	check(not v.can_repair(g), "a lost wheel can't be bought")
	it.box.add({"kind": "toy_wheel", "from": "Dune Hopper", "age": 3, "model": "buggy"})
	check(v.can_repair(g) and v.repair(g) == 1 and g.pieces.any(func(p): return p.kind == "toy_wheel" and p.used.model == "buggy"), "one out of the crate takes its place")
	check(not it.box.items.any(func(i): return i.kind == "toy_wheel"), "and isn't in there any more")

	# All of it goes back to where it came from.
	var before := it.box.items.size()
	var new: Dictionary = main.bank.stock.duplicate()
	ed.open(g)
	await frames(3)
	ed.take_apart()
	await frames(3)
	check(it.box.items.size() == before + 4 and main.bank.stock == new, "taken apart, plate, skid and wheels lie in the crate: %d" % (it.box.items.size() - before))
	check(it.box.items.all(func(i): return it.box.items.filter(func(o): return o.uid == i.uid).size() == 1), "each of them once")

	# A garage from before there were gear motors in toys.
	var old := {"model": "buggy", "age": 4.0, "lid": true, "screws": [1.0, 1.0, 1.0, 1.0], "bits": {"M1": {"in": true, "loose": false, "screws": [1.0, 1.0], "age": 4.0, "fault": "weak", "amount": 0.5}}}
	var toy := Gadgets.read(old)
	check(toy.bits.M1.screws == [1] and Gadgets.item(toy, "M1").kind == "gearmotor", "a toy car out of an old garage has gear motors now")


## The robot without the clicking: the same pieces in the same places.
func robot() -> Frame:
	var story := {"from": "Mud Weasel", "age": 6, "fault": "", "amount": 0.0, "said": "", "model": "crawler"}
	var uid := 900
	var f := v.add_frame()
	var b: ProtoBoard = main.add_board("half")
	var mm := 0.001
	f.add_piece({"kind": "cut_100", "at": Transform3D(), "used": story.merged({"uid": uid})})
	f.mount(b, Transform3D(Basis(Vector3.UP, PI / 2), Vector3(0, 1.6, -18) * mm), f.pieces[0].id)
	for p in [["skid", Vector3(0, -22.5, -30), 0.0], ["gearmotor", Vector3(-20, -15.5, 20), PI], ["gearmotor", Vector3(20, -15.5, 20), PI], ["toy_wheel", Vector3(-45, -15.5, 40), PI], ["toy_wheel", Vector3(45, -15.5, 40), 0.0]]:
		uid += 1
		var piece := {"kind": p[0], "at": Transform3D(Basis(Vector3.UP, p[2]), p[1] * mm), "used": story.merged({"uid": uid})}
		if p[0] == "gearmotor":
			piece.part = DriveParts.wire_in(b, "gearmotor", {"used": piece.used.duplicate()})
		f.add_piece(piece)
	uid += 1
	var cell := {"kind": "lipo", "at": Transform3D(Basis(), Vector3(0, 4.6, 38.5) * mm), "used": story.merged({"uid": uid})}
	cell.part = DriveParts.wire_in(b, "lipo", {"value": 900.0, "used": cell.used.duplicate()})
	f.hold(f.pieces[0].id, f.add_piece(cell), "strap", Vector3(0, 1.5, 38.5) * mm, Vector3.UP)
	it.box.add({"kind": "toy_rx", "from": "Mud Weasel", "age": 6})
	wire(f)
	f.rebuild()
	return f


## The receiver of the toy goes onto the board, and seven wires.
func wire(f: Frame) -> void:
	var b := f.board
	var item: Dictionary = it.box.items.filter(func(i): return i.kind == "toy_rx")[0]
	var rx := b.add_part(UsedBox.to_part(it.box.take(item.uid)).merged({"c": 8, "y": 6, "rot": 0}))
	var pins := func(id: int, pin: String) -> Vector2i: return b.pins_of(b.find(id))[pin]
	var side := func(x: float) -> int: return f.pieces.filter(func(p): return p.kind == "gearmotor" and p.at.origin.x * x > 0.0)[0].part
	var cell: int = b.parts.filter(func(d): return d.kind == "lipo")[0].id
	var spare := {}
	var join := func(a: Vector2i, to: Vector2i, color: String) -> void:
		var ends := [a, to].map(func(h):  # another hole of the same strip
			for y in ([3, 4, 5, 6, 7] if h.y < 9 else [12, 13, 14, 15, 16]):
				var o := Vector2i(h.x, y)
				if b.strip(o) == b.strip(h) and not b.taken().has(o) and not spare.has(o):
					spare[o] = true
					return o
			return h)
		check(b.add_wire(ends[0], ends[1], color) > 0, "a wire from %s to %s" % ends)
	join.call(pins.call(cell, "+"), pins.call(rx, "VCC"), "red")
	join.call(pins.call(cell, "-"), pins.call(rx, "GND"), "black")
	for s in [["L", -1.0], ["R", 1.0]]:
		join.call(pins.call(rx, s[0] + "+"), pins.call(side.call(s[1]), "+"), "yellow")
		join.call(pins.call(rx, s[0] + "-"), pins.call(side.call(s[1]), "-"), "blue")
	b.set_input(cell, 1.0)


# ---- by hand

## Takes everything out of an old thing: screws first, then what they held, then the iron.
func strip(g: Gadget) -> void:
	await wait(0.3)
	face(g.global_position + Vector3(0, 0.03, 0))
	await wait(0.2)
	await tap(KEY_F)
	if not await need(it.panel.visible and it.panel.gadget == g, "F opens the toy up"):
		return
	await wait(0.2)
	await tap(KEY_2)
	for i in g.state.screws.size():
		await hold(g, g.thing("screw", "", i), 0.6)
	await tap(KEY_1)
	await click_at(at(g, g.thing("lid"), Vector3(0.02, 0, 0.03)))
	check(not g.state.lid, "the lid is off")
	await shot("scraprobot_0_open")
	await click_on(button(it.panel, "Saw up the case"))
	check(it.gadgets.has(g), "it can't be sawn up yet: " + main._toast.text)
	for ref in g.state.bits:
		var by: String = Gadgets.MODELS[g.state.model].bits[ref].by
		if by == "fixed":
			continue
		if g.screws_left(ref):
			await tap(KEY_2)
			for i in g.state.bits[ref].screws.size():
				await hold(g, g.thing("screw", ref, i), 0.6)
		await tap(KEY_3 if by == "solder" else KEY_1)
		if by == "solder":
			await hold(g, g.thing("bit", ref), 1.15)
		else:
			await click_at(at(g, g.thing("bit", ref)))
		check(not g.state.bits[ref].in, "%s comes out" % Gadgets.bit_title(g.state, ref))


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


func click_on(c: Control) -> void:
	await click_at(c.get_global_rect().get_center())


## Clicks a used part in the frame editor's list.
func from_crate(kind: String, fault := "") -> void:
	var i: Dictionary = it.box.items.filter(func(o): return o.kind == kind and (kind != "gearmotor" or o.fault == fault))[0]
	await frames(2)
	var all := ed._used.get_children().filter(func(c): return c is Button and not c.is_queued_for_deletion() and c.text.begins_with(UsedBox.title(i)))
	if kind == "gearmotor":
		all = all.filter(func(c): return c.name == "used%d" % i.uid)
	(ed._used.get_parent().get_parent() as ScrollContainer).ensure_control_visible(all[0])
	await frames(3)
	await click_on(all[0])


func on(local: Vector3) -> void:
	await click_at(ed.cam.unproject_position(ed.frame.global_transform * local))


# ---- pictures

func look() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var x := -0.35
	for m in ["crawler", "buggy"]:
		it.add_gadget(Gadgets.make(m, 6, "works", rng)).put_down(Vector3(x, 0.0, 9.0), 0.5)
		x += 0.4
	it.add_remote().put_down(Vector3(0.4, 0.02, 9.05), 0.2)
	main.player.global_position = Vector3(0.05, 0.02, 9.95)
	await wait(0.6)
	face(Vector3(0.05, 0.0, 9.05))
	await wait(0.3)
	await shot("scraprobot_5_toys")
	await near(Vector3(0.05, 0.03, 9.05), 0.75, "scraprobot_5_near")
	# Every kind of cut piece, out of every kind of case.
	x = 0.0
	for m in ScrapParts.CASES:
		var z := 11.0
		for k in ScrapParts.CASES[m]:
			var f := v.add_frame()
			f.add_piece({"kind": k, "at": Transform3D(), "used": {"uid": 1, "from": "", "age": 5, "fault": "", "amount": 0.0, "said": "", "model": m}})
			f.rebuild()
			f.put_down(Vector3(x - 0.7, 0.0, z), 0.0)
			z += 0.13
		x += 0.23
	main.player.global_position = Vector3(0.0, 0.02, 12.2)
	await wait(1.0)
	face(Vector3(0.0, 0.0, 11.2))
	await wait(0.3)
	await shot("scraprobot_6_pieces")
	await near(Vector3(0.0, 0.0, 11.2), 1.1, "scraprobot_6_near")
	var r := robot()
	r.put_down(Vector3(0, 0.0, 13.6), 0.6)
	main.player.global_position = Vector3(0.15, 0.02, 14.2)
	await wait(0.8)
	face(r.global_position + Vector3(0, 0.02, 0))
	await wait(0.3)
	await shot("scraprobot_7_robot")
	await near(r.global_position, 0.3, "scraprobot_7_near")


## The same from close by, as if on one's knees.
func near(to: Vector3, away: float, name_: String) -> void:
	var c := Camera3D.new()
	c.near = 0.01
	c.fov = 50
	main.add_child(c)
	c.look_at_from_position(to + Vector3(0.25, 0.65, 0.75).normalized() * away, to)
	var was := root.get_camera_3d()
	c.current = true
	await shot(name_)
	was.current = true
	c.queue_free()
