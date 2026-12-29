extends "res://tests/kit.gd"
## Marble runs and catapults, built from pieces and played with: marbles from a jar, over rails, into a tray.
## Parts: run (default), catapult, film, sorter, sorter_many, sorter_few (minutes long), keep, look, sorter_look.
var v: Vehicles
var c: Contraptions
const MM := 0.001


func steps() -> void:
	v = Vehicles.of(main)
	c = Contraptions.of(main)
	await wait(0.3)
	await call(OS.get_environment("HH_PART") if OS.get_environment("HH_PART") else "run")


## A frame from [kind, millimetres, degrees], standing at `at`.
func built(list: Array, at: Vector3) -> Frame:
	var f := v.add_frame()
	for q in list:
		f.add_piece({"kind": q[0], "at": Transform3D(Basis.from_euler(q[2] * PI / 180.0), q[1] * MM)})
	var bad := []
	for a in f.pieces:
		for b in f.pieces:
			if a.id < b.id and Framing.clash(a, b):
				bad.append([a.kind, b.kind])
	check(bad.is_empty(), "nothing is in the way of anything: %s" % [bad])
	check(f.groups().size() == 1, "all of it hangs together: %s" % [f.groups().map(func(g): return g.map(func(i): return f.find(i).kind))])
	f.rebuild()
	if OS.has_environment("HH_DUMP"):  # to try it in the simulator alone
		FileAccess.open(OS.get_environment("HH_DUMP"), FileAccess.WRITE).store_string(JSON.stringify(f.definition()))
	f.put_down(at, 0.0)
	return f


## Round and round, five times over, with posts that carry all of it.
func a_run() -> Array:
	var list := RunPlans.chain(["funnel", "rail_100", "turn_l", "rail_200", "turn_l", "rail_200", "turn_l", "rail_200", "turn_l", "rail_200", "bend_r", "rail_100"], Vector3(0, 200, 0))
	return list + [["board_300", Vector3(-30, -2.5, -125), Vector3(0, 90, 0)], RunPlans.post("post_300", list[0], 1, 1), RunPlans.post("post_200", list[3], 0, 1), RunPlans.post("post_200", list[3], 1, 1), RunPlans.post("post_200", list[1], 1, 1)]


func run() -> void:
	var bank: Bank = main.bank
	bank.free_parts = false
	for k in RunParts.pieces():
		check(Goods.known(k) and Goods.price(k) > 0.0, "%s: %s" % [k, Goods.title(k)])
	var list := a_run()
	var f := built(list, Vector3(0.4, 0.0, 0.6))
	await wait(0.6)
	if not await need(f.global_position.y < 0.02 and f.global_basis.y.y > 0.999, "it stands: %s" % f.global_basis.y):
		return
	var top: Vector3 = f.global_transform * (list[0][1] * MM + Vector3(0, 0.10, 0))
	var all := []
	for i in 12:
		all.append(c.add_marble(["red", "blue", "green"][i % 3], top + Vector3(0.018 * (i % 3) - 0.018, 0.018 * (i / 6), 0.018 * (i / 3 % 2) - 0.009)))
	await wait(0.2)
	check(all.all(func(m): return m.on == f), "the frame has them: %d" % all.filter(func(m): return m.on == f).size())
	await wait(0.6)
	await shot("run_top")
	var end: Vector3 = f.global_transform * ((list[11][1] + Basis(Vector3.UP, deg_to_rad(list[11][2].y)) * Vector3(0, 0, -50)) * MM)
	await until(func(): return all.all(func(m): return m.global_position.y < end.y - 0.02), 20.0)
	check(f.global_basis.y.y > 0.999, "it still stands")
	for m in all:
		if m.global_position.y > end.y - 0.02:
			print("  still at ", f.to_local(m.global_position) / MM, " ", m.on)
	check(all.all(func(m): return m.global_position.y < end.y - 0.02), "all came down: %d" % all.filter(func(m): return m.global_position.y < end.y - 0.02).size())
	var past := all.filter(func(m): return m.global_position.distance_to(end) < 0.6)
	check(past.size() == 12, "%d of 12 went through to the end" % past.size())
	await until(func(): return all.all(func(m): return m.on != null or m.sleeping), 20.0)
	check(all.all(func(m): return m.global_position.y > 0.0), "none fell through the floor")



# ---- the catapult

func arm(f: Frame) -> Array:
	return Array(f.sim.springs())


## Flies the player's eyes to `eye`, looking at `at`.
func stand(eye: Vector3, at: Vector3) -> void:
	main.player.global_position = Vector3(eye.x, 0.02, eye.z)
	main.player.velocity = Vector3.ZERO
	await wait(0.1)
	await face(at)
	await wait(0.1)


## Pulls back, loads and shoots by hand and then by the sketch, with the bands it has.
func catapult() -> void:
	main.bank.free_parts = true
	var f := v.make("Catapult with a servo")
	check(f.groups().size() == 1 and f.board != null, "the ready-made one hangs together: %d" % f.groups().size())
	f.put_down(Vector3(0.0, 0.0, 9.0), 0.0)
	await wait(0.5)
	var cup := func() -> Vector3:  # the middle of the hollow, wherever the arm is
		var p: Dictionary = f.pieces.filter(func(q): return q.kind == "catapult")[0]
		return f.model(p.id).get_child(0).get_node("arm").global_transform * (Vector3(0, RunParts.ARM, -10) * MM)
	await stand(f.to_global(Vector3(-0.06, 0, 0.6)), f.to_global(Vector3(-0.06, 0.05, -0.03)))
	check(main.player.target == f, "looking at it: %s" % main.player.target)
	check("pull the catapult back" in c.prompt(null, f, ""), "it says what F does: %s" % c.prompt(null, f, ""))
	await stand(f.to_global(Vector3(-0.06, 0, 0.6)), f.to_global(Vector3(-0.06, 0.004, 0.06)))
	check(c._catapult_at(f) < 0, "on its floor F opens the frame, as always")
	await stand(f.to_global(Vector3(-0.06, 0, 0.6)), f.to_global(Vector3(-0.06, 0.05, -0.03)))
	await tap(KEY_F)
	await wait(0.6)
	check(arm(f)[1] < 0.5 and arm(f)[0] < 0.2, "without a sketch the servo holds nothing: %s" % [arm(f)])
	await upload(f, "catapult")
	await wait(1.0)
	await tap(KEY_F)
	await wait(0.7)
	if not await need(arm(f)[1] > 0.5 and arm(f)[0] > 0.9, "with it the arm stays back: %s" % [arm(f)]):
		return
	var m := c.add_marble("red", cup.call() + Vector3(0, 0.012, 0))
	await wait(0.6)
	check(m.on == f and m.global_position.distance_to(cup.call()) < 0.012, "a marble lies in its cup, %.1f mm from the middle" % (m.global_position.distance_to(cup.call()) / MM))
	await shot("catapult_loaded")
	await wait(1.5)
	check(m.on == f and arm(f)[1] > 0.5 and not "Shot" in f.board.logs[f.board.chips()[0].id], "it waits for the button")
	var b: Dictionary = f.board.parts.filter(func(d): return d.kind == "button")[0]
	f.board.sim.set_input(b.id, 1.0)
	await wait(0.4)
	f.board.sim.set_input(b.id, 0.0)
	check(await until(func(): return m.on == null, 6.0), "the button counts down and lets go")
	var speed := m.linear_velocity.length()
	check(speed > 2.0 and speed < 9.0, "it flies off at %.1f m/s" % speed)
	await until(func(): return m.global_position.y < 0.02, 4.0)
	var far := f.to_local(m.global_position)
	check(far.z < -0.8 and absf(far.x + 0.06) < 0.3, "and comes down %.2f m ahead" % -far.z)
	check("Shot 1" in f.board.logs[f.board.chips()[0].id], "the sketch counted it: %s" % f.board.logs[f.board.chips()[0].id].right(40))
	# by hand, and with more rubber
	await wait(1.2)
	var fast := {}
	for bands in [1, 4]:
		f.pieces.filter(func(q): return q.kind == "catapult")[0].bands = bands
		f.pieces.filter(func(q): return q.kind == "catapult")[0].erase("link")
		f.rebuild()
		f.put_down(Vector3(0.0, 0.0, 9.0), 0.0)
		await wait(0.4)
		await tap(KEY_F)
		await wait(0.7)
		check(arm(f)[1] > 0.5, "%d bands: pulled back" % bands)
		m = c.add_marble("blue", cup.call() + Vector3(0, 0.012, 0))
		await wait(0.5)
		check("let go" in c.prompt(null, f, ""), "now F lets go: %s" % c.prompt(null, f, ""))
		await tap(KEY_F)
		await until(func(): return m.on == null, 3.0)
		fast[bands] = m.linear_velocity.length()
	check(fast[4] > fast[1] * 1.3, "four bands throw harder than one: %s" % fast)


## Paper cups: they stand by themselves, a marble from a catapult knocks some over, and the pack counts and stacks them again.
func cups() -> void:
	main.bank.free_parts = true
	var f := v.make("Catapult with a servo")
	f.put_down(Vector3(0.0, 0.0, 9.0), 0.0)
	var p: Dictionary = f.pieces.filter(func(q): return q.kind == "catapult")[0]
	p.bands = 3
	p.erase("link")
	f.rebuild()
	var pack: PaperCups = c.unpack("paper_cups")
	main.player.pick_up(pack)
	var before := f.to_global(Vector3(-0.06, 0, -0.9))
	await stand(f.to_global(Vector3(-0.06, 0, 0.6)), before)
	check("stack them up here" in main._prompt.text, "the hint: %s" % main._prompt.text)
	await tap(KEY_F)
	await wait(2.0)
	if not await need(pack.cups.size() == 10 and pack.down() == 0, "F stacks ten cups, and they stand: %d down" % pack.down()):
		return
	check(pack.cups[9].global_position.y > 0.24, "the last one on top, %.2f m up" % pack.cups[9].global_position.y)
	await tap(KEY_E)
	await frames(6)
	check(main.player.held == null and not "stack" in main._prompt.text, "put down, the pack offers no F: %s" % main._prompt.text)
	await shot("cups_stand")
	# Where a marble lands without them, and then they stand a little closer.
	var hit := false
	for n in 6:
		await stand(f.to_global(Vector3(-0.06, 0, 0.6)), f.to_global(Vector3(-0.06, 0.05, -0.03)))
		await tap(KEY_F)
		await wait(0.7)
		var m := c.add_marble("red", f.model(p.id).get_child(0).get_node("arm").global_transform * (Vector3(0, RunParts.ARM, -10) * MM) + Vector3(0, 0.012, 0))
		await wait(0.5)
		await tap(KEY_F)
		await until(func(): return m.on == null, 3.0)
		var top := 0.0
		while m.global_position.y > 0.012 and m.linear_velocity.length() > 0.3:
			await physics_frame
			top = maxf(top, m.global_position.y)
		await wait(1.5)
		hit = pack.down() > 0
		print("  shot %d: %.2f m high, came down at %.2f m, %d down" % [n + 1, top, -f.to_local(m.global_position).z, pack.down()])
		if hit:
			break
		pack.stack(f.to_global(Vector3(-0.06, 0, f.to_local(m.global_position).z * 0.5)), f.rotation.y)
		await wait(0.5)
	check(hit, "a marble knocks some over: %d" % pack.down())
	check(await until(func(): return " down" in main._toast.text or "All ten" in main._toast.text, 4.0), "and it says so: %s" % main._toast.text)
	await shot("cups_fallen")
	var fallen := pack.down()
	main.save()
	for b in main.boards:
		b.sim.close()
	main.queue_free()
	await frames(3)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(5)
	c = Contraptions.of(main)
	pack = c.packs[0]
	await wait(1.0)
	check(c.packs.size() == 1 and pack.cups.size() == 10 and pack.down() == fallen, "after loading they lie as they lay: %d down" % pack.down())
	main.player.pick_up(pack)
	await stand(Vector3(0, 0, 11.0), Vector3(0, 0, 10.2))
	await tap(KEY_F)
	await wait(1.0)
	check(pack.cups.size() == 10 and pack.down() == 0, "F stacks them all up again")


## A loop: every marble gets round, one at a time and one behind the other, and one that starts too low doesn't.
func loop() -> void:
	var place := Vector3(0, LoopParts.LEGS, 0)
	var above: Vector3 = place + LoopParts.START - RunPlans.WAYS.funnel[1]
	var turn: Vector3 = place + LoopParts.END - RunPlans.WAYS.turn_r[0]
	var f := built([["board_300", Vector3(40, -2.5, 105), Vector3(0, 90, 0)], ["loop", place, Vector3.ZERO], ["funnel", above, Vector3.ZERO],
		["turn_r", turn, Vector3.ZERO], ["tray", Vector3(LoopParts.ASIDE + 60, 1.5, -5), Vector3.ZERO]], Vector3(0, 0, 9))
	var fps := Engine.max_fps
	Engine.max_fps = 120  # they are fast
	Engine.physics_ticks_per_second = 240
	await wait(0.5)
	var piece: Dictionary = f.pieces.filter(func(p): return p.kind == "loop")[0]
	var ride := func(m: Marble, secs: float) -> Array:  # how many degrees it goes round the middle of the ring, and how far
		var most := 0.0
		var all := 0.0
		var last := 0.0
		var far := 999.0
		var end := Time.get_ticks_msec() + secs * 1000
		while Time.get_ticks_msec() < end:
			await physics_frame
			var at: Vector3 = (f.global_transform * piece.at).affine_inverse() * m.global_position / MM
			var spoke := Vector2(at.y - RunParts.UP - LoopParts.RING, at.z)
			if spoke.length() < LoopParts.RING:
				var now := atan2(-spoke.y, -spoke.x)  # 0 at the bottom, and on from there the way they go
				all += wrapf(now - last, -PI, PI)
				last = now
				most = maxf(most, all)
			far = minf(far, at.z)
		return [rad_to_deg(most), far]
	await near("loop_far", f.to_global(Vector3(0.42, 0.28, 0.12)), f.to_global(Vector3(0.0, 0.09, 0.05)))
	var start: Vector3 = f.global_transform * piece.at * ((LoopParts.START + Vector3(0, RunParts.UP + 9, -5)) * MM)
	for n in 4:
		var m := c.add_marble(["red", "blue", "green", "yellow"][n], start)
		var got: Array = await ride.call(m, 2.5)
		check(got[0] > 300.0 and got[1] < -60.0, "marble %d goes all the way round, %.0f degrees, and leaves: %.0f" % [n + 1, got[0], got[1]])
	var low := c.add_marble("red", f.global_transform * piece.at * (Vector3(0, 90, 90) * MM))
	var short: Array = await ride.call(low, 3.0)
	check(short[0] < 180.0, "one that starts half way up doesn't: %.0f degrees" % short[0])
	print("  it ends at ", f.to_local(low.global_position) / MM)
	c.remove(low)
	for n in 6:  # out of the funnel, with a gap: marbles that touch slow each other down
		c.add_marble(["red", "blue", "green", "yellow"][n % 4], f.global_transform * ((above + Vector3(8, 105, 0)) * MM))
		await wait(1.2)
	await wait(2.0)
	var tray: Transform3D = f.global_transform * f.pieces.filter(func(p): return p.kind == "tray")[0].at
	var there := c.marbles.filter(func(m): var at: Vector3 = tray.affine_inverse() * m.global_position; return absf(at.x) < 0.05 and absf(at.z) < 0.05 and at.y < 0.04).size()
	if there < 10:
		print("  they lie at ", c.marbles.map(func(m): return (tray.affine_inverse() * m.global_position * 1000).round()))
	check(there >= 7, "they end up in the tray, all but the odd one that is too fast for the U-turn: %d of 10" % there)
	Engine.max_fps = fps
	Engine.physics_ticks_per_second = 60


## The conveyor belt takes along what stands on it, a cup and a marble, and its sketch stops it when something arrives.
func conveyor() -> void:
	main.bank.free_parts = true
	var f := v.make("Conveyor belt")
	f.put_down(Vector3(0.0, 0.0, 9.0), 0.0)
	await wait(0.6)
	if f.groups().size() > 1:
		print("  groups ", f.groups().map(func(g): return g.map(func(i): return f.find(i).kind)), " joints ", f.joints.map(func(j): return [f.find(j.a).kind, f.find(j.b).kind, j.how]))
	check(f.groups().size() == 1 and f._belts.size() == 1, "one piece of work, and its motor is on the belt: %d, %s" % [f.groups().size(), f._belts])
	var kind := func(k: String) -> int: return f.board.parts.filter(func(d): return d.kind == k)[0].id
	var on := func(z: float, y := 0.0) -> Vector3: return f.to_global(Vector3(0, Conveyor.TOP + 1.5 + y, z) * MM)
	var speed := func() -> float: return f.sim.shafts()[f._belts.values()[0][0]] * f._belts.values()[0][1] * LiftParts.ROLLER * MM
	var chip: int = f.board.chips()[0].id
	var cups: Array[RigidBody3D] = []
	for k in 2:
		cups.append(PaperCups.body())
		main.add_child(cups[k])
		cups[k].global_position = on.call([20.0, 130.0][k])
	await wait(1.0)
	check(cups.all(func(b): return absf(f.to_local(b.global_position).y - Conveyor.TOP * MM) < 0.003), "cups stand on it: %s mm up" % [cups.map(func(b): return snappedf(f.to_local(b.global_position).y * 1000, 0.1))])
	check(f.board.sim.look(kind.call("ireye")).get("level", 0.0) < 0.5 if f.board.sim.has_method("look") else true, "the eye at its end sees nothing yet")
	await shot("conveyor_far")
	await near("conveyor_near", f.to_global(Vector3(-0.34, 0.30, -0.34)), f.to_global(Vector3(-0.04, 0.03, 0)))
	main.player.cam.make_current()
	await upload(f, "conveyor")
	check(await until(func(): return speed.call() > 0.05, 6.0), "the sketch starts it, frontwards: %.3f m/s" % speed.call())
	await wait(0.4)
	var z0 := f.to_local(cups[0].global_position).z
	var t0 := Time.get_ticks_msec()
	await wait(0.4)
	var went := (z0 - f.to_local(cups[0].global_position).z) * 1000.0 / (Time.get_ticks_msec() - t0)
	check(absf(went - speed.call()) < 0.25 * speed.call(), "the cups go with it, %.3f m/s, and the belt %.3f" % [went, speed.call()])
	var log_ := func() -> String: return f.board.logs.get(chip, "")
	check(await until(func(): return "Arrived: 1" in log_.call(), 8.0), "the first one arrives")
	await wait(0.5)
	check(absf(speed.call()) < 0.005 and cups.all(func(b): return b.linear_velocity.length() < 0.01), "and everything waits, the second one %.0f mm behind" % ((cups[1].global_position - cups[0].global_position).length() * 1000))
	check(cups.all(func(b): return b.global_basis.y.y > 0.98), "both still stand")
	await near("conveyor_waits", f.to_global(Vector3(0.30, 0.24, -0.36)), f.to_global(Vector3(0, 0.05, -0.05)))
	main.player.cam.make_current()
	await wait(2.0)
	check(not "Arrived: 2" in log_.call(), "it waits as long as nobody takes it")
	cups[0].global_position = f.to_global(Vector3(0.4, 0.05, 0))
	check(await until(func(): return "Arrived: 2" in log_.call(), 8.0), "taken away, it brings the second one")
	cups[1].queue_free()
	await wait(1.2)
	var m := c.add_marble("red", on.call(120.0, 8.0))
	var from := m.global_position
	check(await until(func(): return f.to_local(m.global_position).z < 0.0, 5.0), "a marble rides along too: %.0f mm" % ((from - m.global_position).length() * 1000))
	check(await until(func(): return "Arrived: 3" in log_.call(), 5.0), "and the eye sees it")


## Puts the sketch from tools/build_examples.sh on its chip, as the Sketch program does.
func upload(f: Frame, sketch: String) -> void:
	var chip: int = f.board.chips()[0].id
	f.board.sim.set_usb(chip, true)
	f.board.logs[chip] = ""
	await wait(0.5)
	f.board.sim.flash(chip, ProjectSettings.globalize_path("res://../build/examples/" + sketch), sketch, Paths.boot_app0())
	await f.board.flashed


# ---- a run that a board runs

## A lift, a gate, a colour sensor and points: red into the tray, all others round and round.
func sorter() -> void:
	await sort(["red", "blue", "green", "red", "yellow", "blue", "red", "green"], 30.0)
	main.save()
	var first := main
	main = await garage()
	v = Vehicles.of(main)
	c = Contraptions.of(main)
	first.queue_free()
	await wait(1.0)
	var g: Frame = v.frames[0] if v.frames else null
	if not await need(g != null and g.pieces.size() == 19 and g.board != null, "it is there again after loading"):
		return
	g.board.sim.set_usb(g.board.chips()[0].id, true)  # to read along
	await wait(15.0)
	check(c.marbles.size() == 8 and c.marbles.all(func(m): return m.on == g), "with its marbles: %d" % c.marbles.size())
	check("Marble " in g.board.logs.get(g.board.chips()[0].id, ""), "and goes on sorting: %s" % str(g.board.logs.get(g.board.chips()[0].id, "")).right(60))


## The same for minutes, with more marbles and with few.
func sorter_many() -> void:
	await sort(range(24).map(func(i): return ["blue", "red", "green", "yellow"][i % 4]), 270.0)


func sorter_more() -> void:
	await sort(range(20).map(func(i): return ["yellow", "green", "blue"][i % 3]), 270.0)


func sorter_few() -> void:
	await sort(["yellow", "green"], 270.0)


func sort(colors: Array, secs: float) -> void:
	main.bank.free_parts = true
	for k in ["lift", "gate", "points", "slot", "tcs34725"]:
		check(Goods.known(k) and Goods.price(k) > 0.0, "%s: %s" % [k, Goods.title(k)])
	var f := v.make("Marble sorter")
	var bad := []
	for a in f.pieces:
		for b in f.pieces:
			if a.id < b.id and Framing.clash(a, b):
				bad.append([a.kind, b.kind])
	check(bad.is_empty(), "nothing is in the way of anything: %s" % [bad])
	if not await need(f.groups().size() == 1 and f.board != null, "all of it hangs together: %s" % [f.groups().map(func(g): return g.map(func(i): return f.find(i).kind))]):
		return
	if OS.has_environment("HH_DUMP"):
		FileAccess.open(OS.get_environment("HH_DUMP"), FileAccess.WRITE).store_string(JSON.stringify(f.definition()))
	f.put_down(Vector3(0.0, 0.0, 9.0), 0.0)
	await wait(1.0)
	check(f.global_basis.y.y > 0.999, "it stands")
	await upload(f, "marble_sorter")
	var chip: int = f.board.chips()[0].id
	await wait(1.5)
	var from: Vector3 = f.global_transform * (f.pieces.filter(func(p): return p.kind == "funnel")[0].at * (Vector3(0, 100, 0) * MM))
	var all := []
	for color in colors:
		all.append(c.add_marble(color, from + Vector3(0.004 * (all.size() % 3 - 1), 0, 0)))
		await wait(0.35)
	await wait(3.0)  # some that hop out are still on their way down
	var spilled := all.filter(func(m): return m.on == null)  # while they were poured in, on top of others
	check(spilled.size() <= ceili(colors.size() / 8.0), "%d of %d are in" % [all.size() - spilled.size(), all.size()])
	all = all.filter(func(m): return m.on != null)
	var tray: Dictionary = f.pieces.filter(func(p): return p.kind == "tray")[0]
	var kept := func() -> Array: return all.filter(func(m): return absf((tray.at.affine_inverse() * f.to_local(m.global_position)).x) < 0.05 and absf((tray.at.affine_inverse() * f.to_local(m.global_position)).z) < 0.05 and (tray.at.affine_inverse() * f.to_local(m.global_position)).y < 0.03)
	var told := func() -> int: return f.board.logs[chip].count("Marble ")
	var last := 0
	var path := {}
	for k in ceili(secs / 10.0):
		for i in 200:
			await wait(0.05)
			for m in all:
				if not path.has(m):
					path[m] = []
				if m.on and path[m] is Array:
					path[m] = path[m].slice(-40) + [(f.to_local(m.global_position) / MM).round()]
				elif not m.on and path[m] is Array:
					print("  LOST after %.1f s: %s, by way of %s" % [k * 10 + i * 0.05, m.color, path[m]])
					path[m] = null
		print("  after %d s: %d came by the gate, %d in the tray, %s" % [k * 10 + 10, told.call(), kept.call().size(), all.map(func(m): return "%s%s" % [m.color[0], (f.to_local(m.global_position) / MM).round()])])
		if not await need(told.call() > last, "it goes on"):
			return
		last = told.call()
	var reds := all.filter(func(m): return m.color == "red").size()
	check(told.call() >= secs * minf((colors.size() - reds) * 0.07, 0.4), "%d marbles came by the gate" % told.call())
	check(kept.call().size() == reds and kept.call().all(func(m): return m.color == "red"), "in the tray: %s" % [kept.call().map(func(m): return m.color)])
	check(all.all(func(m): return m.on == f and f.to_local(m.global_position).y > 0.004), "none fell off")
	if OS.has_environment("HH_DUMP"):
		FileAccess.open(OS.get_environment("HH_DUMP") + ".log", FileAccess.WRITE).store_string(f.board.logs[chip])


# ---- a jar, and saving

func keep() -> void:
	main.bank.free_parts = true
	var f := built(a_run().map(func(q): return q), Vector3(0.4, 0.0, 9.0))
	var k := v.make("Catapult with a servo")
	k.pieces.filter(func(q): return q.kind == "catapult")[0].bands = 3
	k.rebuild()
	k.put_down(Vector3(1.4, 0, 9.0), 0.3)
	var j: MarbleJar = c.unpack("marbles")
	check(j.left.size() == 20, "twenty in the jar")
	await stand(Vector3(-0.8, 0, 9.0), Vector3(-1.6, 0.0, 9.0))
	main.player.pick_up(j)
	await wait(0.2)
	await tap(KEY_F)
	await wait(0.3)
	check(j.left.size() == 19 and c.marbles.size() == 1, "F lets one roll out: %d left" % j.left.size())
	press(KEY_F)
	await wait(1.2)
	press(KEY_F, false)
	await wait(0.3)
	var out := 20 - j.left.size()
	check(out >= 4 and out <= 9, "and more as long as it is held: %d are out" % out)
	await until(func(): return c.marbles.all(func(m): return m.global_position.y < 0.012), 3.0)
	check(c.marbles.all(func(m): return m.global_position.y > 0.0 and m.global_position.y < 0.03), "they lie on the floor, in no tower: %s" % [c.marbles.map(func(m): return snappedf(m.global_position.y, 0.001))])
	await until(func(): return c._next < -1.1, 4.0)  # right after pouring F would let out one more
	await face(c.marbles[0].global_position)
	await wait(0.1)
	check(main.player.target is Marble, "looking at one: %s" % main.player.target)
	await tap(KEY_F)
	await wait(0.2)
	check(j.left.size() + c.marbles.size() == 20 and j.left.size() > 15, "F gathers them: %d are in, %d lie further off" % [j.left.size(), c.marbles.size()])
	for m in c.marbles.duplicate():
		c.remove(m)
	j.fill(j.left.slice(0, 10))
	main.player.put_down(Vector3(-0.8, 0, 8.6))
	await wait(0.3)
	# two on the run, held up by nothing: they lie in the tray at its end; one on the floor
	var t := built([["tray", Vector3.ZERO, Vector3.ZERO]], Vector3(-0.6, 0, 9.6))
	await wait(0.3)
	for x in [-0.02, 0.02]:
		c.add_marble("green", t.to_global(Vector3(x, 0.02, 0)))
	c.add_marble("yellow", Vector3(-1.2, 0.03, 9.6))
	await wait(1.5)
	check(c.marbles.filter(func(m): return m.on == t).size() == 2, "two lie in the tray")
	main.save()
	var first := main
	main = await garage()
	v = Vehicles.of(main)
	c = Contraptions.of(main)
	first.queue_free()
	await wait(1.0)
	check(c.jars.size() == 1 and c.jars[0].left.size() == 10, "the jar is back with its ten")
	check(c.marbles.size() == 3 and c.marbles.filter(func(m): return m.on != null).size() == 2, "three marbles, two of them in the tray")
	check(c.marbles.all(func(m): return m.global_position.y > 0.0 and m.global_position.y < 0.05), "none fell: %s" % [c.marbles.map(func(m): return m.global_position)])
	var kept := v.frames.filter(func(g): return g.pieces.any(func(p): return p.kind == "catapult"))
	check(kept.size() == 1 and kept[0].pieces.filter(func(p): return p.kind == "catapult")[0].bands == 3, "the catapult has its three bands")
	check(v.frames.size() == 3, "and the run stands: %d frames" % v.frames.size())
	# taken along in the tray
	t = c.marbles.filter(func(m): return m.on != null)[0].on
	main.player.pick_up(t)
	await wait(0.5)
	check(c.marbles.filter(func(m): return m.on == t and t.to_local(m.global_position).length() < 0.08).size() == 2, "a tray that is carried keeps its marbles")
	t.put_down(Vector3(-0.6, 0, 9.0), 0.0)
	main.player.held = null
	await wait(0.6)
	check(c.marbles.filter(func(m): return m.on == t).size() == 2, "and has them when it stands again")


# ---- pictures

func look() -> void:
	main.bank.free_parts = true
	var f := built(a_run(), Vector3(0.4, 0.0, 9.0))
	var k := v.make("Catapult with a servo")
	k.put_down(Vector3(0.95, 0, 9.05), 0.0)
	var j: MarbleJar = c.unpack("marbles")
	j.put_down(Vector3(0.65, 0, 9.25), 0.0)
	await wait(0.5)
	var top: Vector3 = f.global_transform * (Vector3(0, 295, -50) * MM)
	for i in 12:
		c.add_marble(["red", "blue", "green", "yellow"][i % 4], top + Vector3(0.018 * (i % 3) - 0.018, 0.018 * (i / 6), 0.018 * (i / 3 % 2) - 0.009))
	await wait(1.0)
	await near("run_near", Vector3(0.05, 0.42, 9.35), Vector3(0.38, 0.17, 8.93))
	await near("run_funnel", f.global_position + Vector3(0.10, 0.42, 0.06), f.global_transform * (Vector3(0, 0.24, -0.05)))
	await near("catapult_near", k.global_position + Vector3(0.22, 0.24, 0.26), k.global_position + Vector3(0, 0.03, 0))
	await near("jar", j.global_position + Vector3(0.1, 0.14, 0.2), j.global_position + Vector3(0, 0.05, 0))
	main.player.cam.make_current()
	v.editor.open(k)
	await wait(0.5)
	await shot("catapult_editor")
	v.editor.close()


## The marble sorter at work.
func sorter_look() -> void:
	main.bank.free_parts = true
	var f := v.make("Marble sorter")
	f.put_down(Vector3(0.0, 0.0, 9.0), 0.4)
	await wait(0.5)
	await upload(f, "marble_sorter")
	await wait(1.0)
	for i in 8:
		c.add_marble(["red", "blue", "green", "yellow"][i % 4], f.to_global(Vector3(0.004 * (i % 3 - 1), 0.125, 0.21)))
		await wait(0.4)
	await wait(5.0)
	await near("sorter_right", f.to_global(Vector3(0.42, 0.42, 0.42)), f.to_global(Vector3(-0.03, 0.10, 0.03)))
	await near("sorter_gate", f.to_global(Vector3(-0.02, 0.25, -0.17)), f.to_global(Vector3(-0.06, 0.18, -0.06)))
	await near("sorter_points", f.to_global(Vector3(-0.17, 0.30, 0.12)), f.to_global(Vector3(-0.06, 0.15, 0.02)))
	main.player.cam.make_current()
	v.editor.open(f)
	await wait(0.5)
	await shot("sorter_editor")
	v.editor.close()


## A picture from close by, with a camera of its own.
func near(name_: String, from: Vector3, at: Vector3) -> void:
	var eye := Camera3D.new()
	main.add_child(eye)
	eye.fov = 45
	eye.near = 0.01
	eye.look_at_from_position(from, at)
	eye.make_current()
	await wait(0.2)
	await shot(name_)
	eye.queue_free()


# ---- on film

## A camera beside it for some seconds, and the video that comes of it.
func filmed(from: Vector3, at: Vector3, secs: float, meanwhile := Callable()) -> Dictionary:
	var cam: FilmCam = main.addons.filter(func(x): return x is Cameras)[0].add_cam("cam_action")
	cam.freeze = true
	cam.global_position = from
	cam.look_at(at)
	cam.record()
	await wait(1.0)
	if meanwhile:
		meanwhile.call()
	await wait(secs)
	cam.stop()
	return Channel.add_video(main.bank, Film.find(cam.films[0]), 1.0)


func film() -> void:
	main.bank.free_parts = true
	var f := v.make("Marble sorter")
	f.put_down(Vector3(0.0, 0.0, 9.0), 0.0)
	await wait(1.0)
	var from := f.to_global(Vector3(0.7, 0.5, 0.5))
	var at := f.to_global(Vector3(0, 0.12, 0))
	var still := await filmed(from, at, 3.0)
	check(not still.seen.has("marbles") and not still.seen.has("machine"), "one that stands still is nothing to see: %s" % still.seen)
	await upload(f, "marble_sorter")
	await wait(1.5)
	var top: Vector3 = f.global_transform * (f.pieces.filter(func(p): return p.kind == "funnel")[0].at * (Vector3(0, 100, 0) * MM))
	for color in ["red", "blue", "green", "yellow", "blue", "green"]:
		c.add_marble(color, top)
		await wait(0.35)
	var runs := await filmed(from, at, 6.0)
	check(runs.subject == "machine" and runs.seen.has("marbles"), "one that runs is: %s, %s" % [runs.title, runs.seen])
	check(main.bank.worth(runs) > main.bank.worth(still) + 4.0, "it earns %s instead of %s" % [Bank.dollars(main.bank.worth(runs)), Bank.dollars(main.bank.worth(still))])
	var away := await filmed(from, from + (from - at), 3.0)
	check(not away.seen.has("machine"), "but not when the camera looks the other way: %s" % away.seen)
	var k := v.make("Catapult with a servo")
	k.pieces.filter(func(q): return q.kind == "catapult")[0].erase("link")
	k.rebuild()
	k.put_down(Vector3(2.0, 0.0, 9.0), 0.0)
	await wait(0.5)
	await stand(k.to_global(Vector3(-0.06, 0, 0.6)), k.to_global(Vector3(-0.06, 0.05, -0.03)))
	await tap(KEY_F)
	await wait(0.7)
	# from this side the sorter, which still runs, is behind the camera
	var shot_ := await filmed(k.to_global(Vector3(-0.6, 0.4, 0.3)), k.to_global(Vector3(0, 0.05, 0)), 2.0, func(): tap(KEY_F))
	check(shot_.subject == "shot", "a catapult that shoots: %s, %s" % [shot_.title, shot_.seen])
