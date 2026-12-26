extends "res://tests/kit.gd"
## Fighting robots. Parts: kits (default), ants, beetles, spinners and mantises build every one there is, weigh it and
## drive it a little, with its weapon on. look and view draw them and the ring. ring carries a robot there, weighs it, fights, wins and gives up; repair puts one
## together again that has lost pieces, and keeps all that in the save file. duel lets two of them
## fight by themselves, cost measures a fight.
var v: Vehicles


func steps() -> void:
	v = Vehicles.of(main)
	main.bank.free_parts = true
	await wait(0.3)
	await call(OS.get_environment("HH_PART") if OS.get_environment("HH_PART") else "kits")


## A transmitter that is switched on for this robot.
func steer(f: Frame) -> Transmitter:
	var t := v.add_sender()
	t.global_position = main.player.global_position
	t.board = f.board
	t.receiver = f.board.parts.filter(func(d): return d.kind == "rc_rx")[0].id
	t.switch_on(v)
	return t


## Pictures of them all, and of the pieces in the shop.
func look() -> void:
	var eye := Camera3D.new()
	main.add_child(eye)
	eye.fov = 40.0
	eye.near = 0.01
	eye.make_current()
	main.player.global_position = Vector3(6, 0.02, 13.5)
	for which in BotPlans.KITS.keys() + Rivals.LIST.keys():
		var f := v.make(which)
		f.put_down(Vector3(0, 0.0, 9), 0.0)
		for side in [["a", Vector3(-0.32, 0.26, -0.42)], ["b", Vector3(0.42, 0.12, 0.22)]]:
			eye.global_position = Vector3(0, 0, 9) + side[1]
			eye.look_at(Vector3(0, 0.02, 8.97))
			await wait(0.3)
			await shot("bot_%s_%s" % [which.to_lower().replace(" ", "_"), side[0]])
		v.drop_frame(f)
		await frames(2)


## Pictures of the ring, from where a player comes and from close by, and of a fight.
func view() -> void:
	var a := arena()
	var eye := Camera3D.new()
	main.add_child(eye)
	eye.fov = 60.0
	eye.near = 0.02
	main.player.global_position = Vector3(-4, 0.02, 13.5)
	var one := a._bring("Woodpecker")
	var two := a._bring("Ceiling Fan")
	a.ring.place(one, 0)
	a.ring.place(two, 1)
	a._driver = Person.new(Rivals.looks("Ceiling Fan"))
	a._driver.position = Vector3(-0.62, 0, 2.0)
	a._driver.rotation.y = PI
	a.ring.add_child(a._driver)
	for p in [["far", Vector3(9, 1.7, -13), Vector3(0, 1.2, 0)], ["front", Vector3(0.6, 1.7, -5.2), Vector3(0, 1.1, 0)], ["stand", Vector3(0, 1.64, -1.85), Vector3(0, 0.5, 0.1)], ["side", Vector3(-3.4, 1.7, 1.2), Vector3(0, 0.6, 0)], ["low", Vector3(0.95, 0.6, -0.6), Vector3(-0.5, 0.5, 0.2)], ["scale", Vector3(1.6, 1.5, -2.4), Vector3(1.75, 0.7, -1.7)], ["notice", Vector3(-1.75, 1.4, -2.8), Vector3(-1.75, 1.15, -1.7)]]:
		eye.global_position = a.ring.to_global(p[1])
		eye.look_at(a.ring.to_global(p[2]))
		eye.make_current()
		await wait(0.5)
		await shot("ring_view_" + p[0])


func arena() -> Arena:
	return main.addons.filter(func(a): return a is Arena)[0]


## Looks from the place of the drivers at a point of the ring.
func at_ring(p: Vector3, from := Vector3(0, 0.05, -1.85)) -> void:
	main.player.global_position = arena().ring.to_global(from)
	await frames(3)
	face(arena().ring.to_global(p))
	await frames(4)


func ring() -> void:
	var a := arena()
	var money: float = main.bank.money
	main.player.global_position = Vector3(0, 0.02, 7.0)
	main.deliver({"kit_bot": 1})
	await wait(0.3)
	main.player.pick_up(main.parcels[-1])
	await tap(KEY_F)
	var f: Frame = main.player.held as Frame
	if not await need(f != null and f.title == "battle bot" and v.senders.size() == 1, "F opens the kit"):
		return
	# On the scale.
	await at_ring(RobotRing.SCALE_AT + Vector3(0, 0, 0.02), Vector3(1.4, 0.05, -2.45))
	await tap(KEY_E)
	await wait(1.0)
	check(main.player.held == null and f.global_position.distance_to(a.ring.to_global(RobotRing.SCALE_AT)) < 0.25, "E puts it on the scale: %s" % a.ring.to_local(f.global_position))
	await wait(0.5)
	check(a.ring.weighs == "747 g   Beetle", "which says %s" % a.ring.weighs)
	await shot("ring_scale")
	check(a.entered() == null and a.why_not(null, "Doorstop") != "", "it isn't in the ring yet")
	await tap(KEY_E)
	check(main.player.held == f, "E takes it again")
	await at_ring(Vector3(0.3, RobotRing.HIGH, -0.6))
	await tap(KEY_E)
	await wait(0.8)
	check(a.entered() == f, "over the wall into the ring: %s" % a.ring.to_local(f.global_position))
	check((f.board.parts + f.board.wires).all(func(d): return d.soldered), "a robot out of a kit is soldered: nothing shakes out")
	# The board.
	await at_ring(Vector3(-1.75, 1.1, -1.7), Vector3(-1.4, 0.05, -2.6))
	check(main.player.target is Usable, "the board of the club")
	await tap(KEY_F)
	await frames(5)
	check(main.mode == "arena" and a.panel.visible, "F shows who is here")
	await shot("ring_board")
	var fight := button(a.panel, "Fight for $30")
	check(fight != null and not fight.disabled and button(a.panel, "Fight for $15").disabled, "in its class or above, not below")
	await click_at(fight.get_global_rect().get_center())
	await wait(0.6)
	if not await need(a.fight != null and main.mode == "pilot" and a.sender.on, "a click starts a fight, with a transmitter in hand"):
		return
	var its := a.fight.them[1]
	check(its.club == "Doorstop" and not a.fight.going(), "the other one waits on its square")
	press(KEY_W)
	await wait(1.0)
	check(f.sim.velocity().length() < 0.03, "nobody moves before the start")
	await shot("ring_ready")
	await until(func(): return a.fight.going(), 5.0)
	press(KEY_W)
	var from := f.global_position
	await wait(0.7)
	check(f.global_position.distance_to(from) > 0.25, "W drives at it: %.2f m" % f.global_position.distance_to(from))
	await wait(0.6)
	await shot("ring_fight")
	press(KEY_W, false)
	press(KEY_SPACE)
	await wait(0.3)
	check(f.sim.arms()[0] > 0.2, "Space lifts the fork: %.0f degrees" % rad_to_deg(f.sim.arms()[0]))
	press(KEY_SPACE, false)
	# It falls into the pit, with a little help.
	its.global_position = a.ring.to_global(RobotRing.PIT + Vector3(0, 0.1, 0))
	its._start(Vector3.ZERO)
	await until(func(): return a.fight.result, 4.0)
	check(a.fight.result.get("won", -1) == 0, "in the pit it has lost: %s" % a.fight.result.get("why", "no"))
	check(is_equal_approx(main.bank.money, money + 30.0) and a.won == {"Doorstop": 1}, "a win pays $30")
	await wait(1.0)
	await shot("ring_won")
	await until(func(): return a.fight == null, 9.0)
	check(main.mode == "walk" and v.frames.all(func(x): return x.club == ""), "the other one goes home with all its pieces")
	check(a.why_not(a.entered(), "Doorstop").begins_with("They are still repairing") and a.prize("Doorstop") == 15.0, "it needs time to repair, and pays half next time")
	# Giving up.
	a.ring.place(f, 0)
	await wait(0.5)
	a.begin("Pancake Day")
	await until(func(): return a.fight.going(), 6.0)
	await tap(KEY_F)
	check(main.mode == "walk", "F puts the transmitter down")
	await at_ring(Vector3(-1.75, 1.1, -1.7), Vector3(-1.4, 0.05, -2.6))
	await tap(KEY_F)
	check(a.fight.result.get("won", -1) == 1 and a.lost == {"Pancake Day": 1}, "F at the board gives up: %s" % a.fight.result.get("why", "no"))
	var said: String = a.fight.result.why
	check(is_equal_approx(main.bank.money, money + 35.0), "and pays $5, for the first time: %s" % said)
	a.won.Doorstop = 9
	check(a.prize("Doorstop") == 4.0, "nobody lives off beating the same one: $4 after nine times")
	a._gone_in = 0.01
	await wait(0.6)
	a.rests.clear()
	a.ring.place(f, 0)
	await wait(0.3)
	a.begin("Pancake Day")
	a.give_up()
	await wait(0.2)
	check(is_equal_approx(main.bank.money, money + 35.0) and a.lost == {"Pancake Day": 2}, "nor off giving up again and again")
	await tap(KEY_E)
	check(main.player.held == null, "nobody takes the other one home")


## Loses a wheel and the lid, brings both home in the bag, and needs a new wheel.
func repair() -> void:
	var a := arena()
	main.bank.free_parts = false
	main.bank.stock.clear()
	var f := v.make("Battle bot")
	a.ring.place(f, 0)
	await wait(0.4)
	a.begin("Doorstop")
	await until(func(): return a.fight.going(), 6.0)
	var wheel: Dictionary = f.pieces.filter(func(p): return p.kind == "wheel_rc")[0]
	var lid: Dictionary = f.pieces.filter(func(p): return p.kind == "lid_160")[0]
	var cut := func(id: int) -> Array:
		return range(f.joints.size()).filter(func(i): return id in [f.joints[i].a, f.joints[i].b])
	f._break(cut.call(wheel.id), [wheel.id])
	f._break(cut.call(lid.id))
	await wait(0.8)
	check(f.pieces.size() == 15 and v.debris(f).size() == 2, "a wheel and the lid lie in the ring")
	check(a.fight.points[1] >= 6.0, "3 points for each: %.1f" % a.fight.points[1])
	await shot("ring_pieces")
	a.give_up()
	await until(func(): return a.fight == null, 9.0)
	check(v.debris(f).is_empty() and f.bag.size() == 2 and f.bag[wheel.id] and not f.bag[lid.id], "the referee puts them into a bag: %s" % f.bag)
	# Home, and in the save file.
	f.put_down(Vector3(0, 0.0, 9.0), 0.0)
	await wait(0.5)
	main.save()
	var again: Node = await garage()
	var w := Vehicles.of(again)
	var g: Frame = w.frames[0]
	check(w.frames.size() == 1 and g.pieces.size() == 15 and g.bag == f.bag, "the bag is in the save file, and nothing of the other one")
	var b: Arena = again.addons.filter(func(x): return x is Arena)[0]
	check(b.lost == {"Doorstop": 1} and b.rests.get("Doorstop", 0.0) > 200.0, "and so is what happened")
	gone(again)
	await frames(3)
	# On the bench.
	v.editor.open(f)
	await wait(0.3)
	var fix := button(v.editor, "Repair it")
	if not await need(fix != null, "Repair it"):
		return
	fix.pressed.emit()
	await wait(0.3)
	check(f.pieces.size() == 16 and main._toast.text.contains("Car wheel"), "the lid is back, and a new wheel is missing: %s" % main._toast.text)
	main.bank.give("wheel_rc", 2)
	check(v.can_repair(f), "with a new one in the drawers it goes on")
	v.repair(f)
	await wait(0.2)
	check(f.pieces.size() == 17 and f.whole.is_empty() and f.bag.is_empty() and main.bank.count("wheel_rc") == 1, "as good as new, for one wheel")
	v.editor.close()


## Lets two of them fight by themselves, to see how it goes: HH_PART=duel HH_DUEL="Doorstop|Tin Opener".
func duel() -> void:
	var here := arena()
	var who := OS.get_environment("HH_DUEL").split("|")
	main.player.global_position = here.ring.global_position + Vector3(0, 0.1, -2.2)
	var a := here._bring(who[0])
	var b := here._bring(who[1])
	here.ring.place(a, 0)
	here.ring.place(b, 1)
	var f := Fight.new(here.ring, a, b, Rivals.LIST[who[1]])
	var other := BotPilot.new(a, b, Rivals.LIST[who[0]])
	other.pit = f.pilot.pit
	other.middle = f.pilot.middle
	here.add_child(f)
	var at := Time.get_ticks_msec()
	var next := 0.0
	var late := 0.0
	var hits := 0
	while f.result.is_empty() and Time.get_ticks_msec() < at + 45000:
		await physics_frame
		other.step(1.0 / 60, f.going())
		if is_instance_valid(a) and is_instance_valid(b):
			for one in [a, b]:
				if one.board:
					late = maxf(late, one.board.sim.backlog_ms())
				if one.bumped > 0.4:
					hits += 1
					one.bumped = 0.0
		var t := (Time.get_ticks_msec() - at) / 1000.0
		if t > next and is_instance_valid(a) and is_instance_valid(b):
			next += 6.0
			print("  %3.0f s  %s %s %d pieces up %.1f | %s %s %d pieces up %.1f | %.1f : %.1f  %s %s  gap %.2f" % [t, who[0], here.ring.to_local(a.global_position).snapped(Vector3.ONE * 0.01), a.pieces.size(), a.global_basis.y.y, who[1], here.ring.to_local(b.global_position).snapped(Vector3.ONE * 0.01), b.pieces.size(), b.global_basis.y.y, f.points[0], f.points[1], other._way, f.pilot._way, a.global_position.distance_to(b.global_position)])
	print("  RESULT %s: %s after %.0f s, %.0f:%.0f, %d frames with hits, at most %.0f ms late" % ["draw" if f.result.get("won", -1) < 0 else who[f.result.won], f.result.get("why", "?"), Fight.LONG - f.left, f.points[0], f.points[1], hits, late])
	for one in [a, b]:
		if is_instance_valid(one) and one.whole:
			print("    %s lost %s" % [one.title, v.missing(one).map(func(p): return p.kind)])
	for l in v.frames.filter(func(x): return x.torn_from):
		for p in l.pieces:
			if p.get("bent", false):
				print("    bent: %s of %s" % [p.kind, l.club])


## What a fight costs with three running chips: one of them helps to fight, two stand on the drive.
func cost() -> void:
	var here := arena()
	for i in 2:
		var other := v.make(["Robot", "Self-driving car"][i])
		other.put_down(Vector3(-0.6 + i * 1.2, 0, 12), PI)
		await upload(other.board, ["robot", "self_driving_car"][i])
	var mine := v.make("Battle bot with a chip")
	mine.put_down(Vector3(0, 0, 14), 0.0)
	await upload(mine.board, "battle_bot")
	here.ring.place(mine, 0)
	await wait(1.0)
	here.begin("Woodpecker")
	var driver := BotPilot.new(mine, here._rival, Rivals.LIST["Doorstop"])
	driver.pit = here.fight.pilot.pit
	driver.middle = here.fight.pilot.middle
	var late := 0.0
	var busy := 0.0
	var n := 0
	var worst := 0.0
	var boards: Array = v.frames.map(func(f): return f.board).filter(func(b): return b != null)
	var clocks: Array = v.frames.filter(func(f): return f.board != null).map(func(f): return [f, f.sim.clock()])
	var at := Time.get_ticks_msec()
	while Time.get_ticks_msec() < at + 25000 and here.fight and here.fight.result.is_empty():
		await physics_frame
		driver.step(1.0 / 60, here.fight.going())
		for b in boards:
			if is_instance_valid(b) and b.sim:
				late = maxf(late, b.sim.backlog_ms())
		var spent := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		busy += spent
		worst = maxf(worst, spent)
		n += 1
	var took := Time.get_ticks_msec() - at
	print("  %.0f s, %d rounds of physics, %.2f ms each and %.2f at most" % [took / 1000.0, n, busy / maxi(n, 1), worst])
	for c in clocks:
		if is_instance_valid(c[0]):
			print("    %s: %.1f %% of real time" % [c[0].title, (c[0].sim.clock() - c[1]) * 100.0 / took])
	check(late < 100.0, "no board is more than %.0f ms late" % late)
	check(busy / maxi(n, 1) < 8.0, "and the game has time left: %.1f ms of 16.7" % (busy / maxi(n, 1)))
	here.give_up()


func kits() -> void:
	await built(BotPlans.KITS.keys())


func upload(b: ProtoBoard, sketch: String) -> void:
	var c: int = b.chips()[0].id
	b.sim.set_usb(c, true)
	await wait(0.5)
	b.sim.flash(c, ProjectSettings.globalize_path("res://../build/examples/" + sketch), sketch, Paths.boot_app0())
	await b.flashed
	b.unplug(c)
	await wait(1.0)


## The sketch lifts the fork by itself when another robot is in front of it, and lets it down again.
func chip() -> void:
	main.player.global_position = Vector3(1.5, 0.02, 13.5)
	var f := v.make("Battle bot with a chip")
	f.put_down(Vector3(0, 0, 13), 0.0)
	await wait(0.4)
	var t := steer(f)
	await upload(f.board, "battle_bot")
	var up := func(seconds: float) -> float:
		var most := 0.0
		for i in int(seconds * 20):
			await wait(0.05)
			most = maxf(most, absf(rad_to_deg(f.sim.arms()[0])))
		return most
	var alone: float = await up.call(1.5)
	check(alone < 4.0, "with nothing in front the fork stays down: %.0f degrees" % alone)
	var other := v.make("Doorstop")
	other.put_down(Vector3(0, 0, 12.3), 0.0)  # its back to us
	await wait(0.6)
	check((await up.call(1.0)) < 4.0, "also with another robot 50 cm ahead")
	press(KEY_W)
	var lifts := 0.0
	var up_by := 0.0
	var stood := other.global_position.y
	for i in 30:
		await wait(0.04)
		lifts = maxf(lifts, absf(rad_to_deg(f.sim.arms()[0])))
		up_by = maxf(up_by, other.global_position.y - stood)
	press(KEY_W, false)
	check(lifts > 45.0, "it drives under it, and the sketch lifts the fork: %.0f degrees" % lifts)
	check(up_by > 0.015, "which lifts a robot of 822 g by %.0f mm" % (up_by * 1000))
	await shot("bot_chip_lifts")
	press(KEY_S)
	await wait(1.2)
	press(KEY_S, false)
	await wait(1.4)
	check((await up.call(0.5)) < 6.0, "back off, and it lies on the floor again")
	press(KEY_SPACE)
	var by_hand: float = await up.call(0.6)
	press(KEY_SPACE, false)
	check(by_hand > 45.0, "Space lifts it too: %.0f degrees" % by_hand)
	t.switch_off()


## A camera next to the ring makes a film of a fight, which is something new for the channel.
func film() -> void:
	var a := arena()
	var f := v.make("Battle bot")
	a.ring.place(f, 0)
	var cam: FilmCam = main.addons.filter(func(x): return x is Cameras)[0].add_cam("cam_action")
	cam.freeze = true
	cam.global_position = a.ring.to_global(Vector3(-1.0, 0.95, -1.0))
	cam.look_at(a.ring.to_global(Vector3(0, 0.55, 0)))
	cam.record()
	await wait(1.0)
	a.begin("Doorstop")
	await wait(1.0)
	check(not cam.eye.film.spans.has("fight"), "before the start there is nothing to see yet")
	await wait(4.0)
	cam.stop()
	var made := Film.find(cam.films[0])
	check(made.spans.has("fight"), "the film shows a fight: %s" % made.spans)
	var bank: Bank = main.bank
	var video := Channel.add_video(bank, made, 1.6)
	check(video.subject == "fight" and video.title == "Robots that fight", "and is called %s" % video.title)
	check(bank.worth(video) > 6.0, "it earns %s: %s" % [Bank.dollars(bank.worth(video)), Channel.appraise(bank, video)])
	a.give_up()


func ants() -> void:
	await built(["Crumb", "Pushpin"])


func beetles() -> void:
	await built(["Doorstop", "Pancake Day"])


func spinners() -> void:
	await built(["Ceiling Fan", "Tin Opener"])


func mantises() -> void:
	await built(["Woodpecker", "Last Orders"])


func built(them: Array) -> void:
	main.player.global_position = Vector3(1.5, 0.02, 13.5)
	var z := 13.0
	for which in them:
		var f := v.make(which)
		var groups := f.groups()
		var kg := f.all_mass()
		var c := BotPlans.class_of(kg)
		check(groups.size() == 1 and c, "%s: %.0f g, a %s, %d pieces in %d group(s)" % [which, kg * 1000, c.get("name", "heavy one"), f.pieces.size(), groups.size()])
		if groups.size() > 1:
			for g in groups:
				print("    ", g.map(func(i): return f.find(i).kind if i is int else i))
		if Rivals.LIST.has(which):
			check(absf(Rivals.weight(which) - kg) < 0.003, "  the list says %.0f g" % (Rivals.weight(which) * 1000))
		f.put_down(Vector3(0, 0.0, z), 0.0)
		await wait(0.5)
		var t := steer(f)
		await wait(0.7)
		if which == "Battle bot with a chip":
			await upload(f.board, "battle_bot")
		var level := f.global_basis.y.y
		check(level > 0.985 and f.sim.velocity().length() < 0.05, "  stands on its wheels: %.1f degrees off level, %.0f mm up" % [rad_to_deg(acos(clampf(level, -1, 1))), f.global_position.y * 1000])
		check(t.flies() == "bot", "  is steered as a robot")
		var from := f.global_transform
		press(KEY_W)
		await wait(0.9)
		var gone := from.affine_inverse() * f.global_position
		var fast := f.sim.velocity().length()
		press(KEY_W, false)
		check(gone.z < -0.35 and absf(gone.x) < 0.12, "  W drives it ahead: %s, %.1f km/h" % [gone, fast * 3.6])
		await wait(0.6)
		var yaw := f.global_rotation.y
		press(KEY_D)
		await wait(0.3)
		press(KEY_D, false)
		await wait(0.4)
		check(wrapf(f.global_rotation.y - yaw, -PI, PI) < -0.25, "  D turns it to the right: %.0f degrees" % rad_to_deg(wrapf(f.global_rotation.y - yaw, -PI, PI)))
		press(KEY_SPACE)
		var most := 0.0
		for i in 40:
			await frames(3)
			for a in f.sim.arms():
				most = maxf(most, absf(rad_to_deg(a)))
			for a in f.sim.blades():
				most = maxf(most, absf(a))
		press(KEY_SPACE, false)
		var turns := 0.0
		for w in f.sim.shafts():
			turns = maxf(turns, absf(w))
		print("  weapon: arms %s, blades %s, shafts %s rad/s, most %.1f, battery %s, lean %.1f" % [f.sim.arms(), f.sim.blades(), Array(f.sim.shafts()).map(func(w): return snappedf(w, 1)), most, f.board.looks[f.board.parts.filter(func(d): return d.kind in DriveParts.PACKS)[0].id], rad_to_deg(acos(clampf(f.global_basis.y.y, -1, 1)))])
		if t.spins():
			await wait(1.5)
			print("    after 1.5 s more: %s" % [Array(f.sim.shafts()).map(func(w): return snappedf(w, 1))])
		print("    joints %.2f, %d of %d pieces, late %.0f ms" % [Array(f.sim.worst()).max(), f.pieces.size(), BotPlans.plan(which).pieces.size() + 1, f.board.sim.backlog_ms()])
		t.switch_off()
		await frames(3)
		v.drop_frame(f)
		v.senders.erase(t)
		t.queue_free()
		await wait(0.2)
