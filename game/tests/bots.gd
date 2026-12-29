extends "res://tests/kit.gd"
## Fighting robots. Parts: kits (default), ants, beetles, spinners and mantises build every one there is, weigh it and
## drive it a little, with its weapon on. look and view draw them and the ring. ring carries a robot there, weighs it, fights, wins and gives up; repair puts one
## together again that has lost pieces, and keeps all that in the save file. duel lets two of them
## fight by themselves, cost measures a fight. guests are those who only come for tournaments, day is one from the list to the cup.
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
	# Before the two meet: a hit can break the fork off.
	press(KEY_SPACE)
	await wait(0.3)
	check(f.sim.arms()[0] > 0.2, "Space lifts the fork: %.0f degrees" % rad_to_deg(f.sim.arms()[0]))
	press(KEY_SPACE, false)
	press(KEY_W)
	var from := f.global_position
	await wait(0.7)
	check(f.global_position.distance_to(from) > 0.25, "W drives at it: %.2f m" % f.global_position.distance_to(from))
	await wait(0.6)
	await shot("ring_fight")
	press(KEY_W, false)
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
## HH_LIKE='{"Tin Opener": {"way": "wild", "sure": 0.6}}' tries another driver at the same robot.
func duel() -> void:
	var like: Dictionary = JSON.parse_string(OS.get_environment("HH_LIKE")) if OS.get_environment("HH_LIKE") else {}
	var driver := func(n: String) -> Dictionary: return Rivals.LIST[n].merged(like.get(n, {}), true)
	var here := arena()
	var who := OS.get_environment("HH_DUEL").split("|")
	main.player.global_position = here.ring.global_position + Vector3(0, 0.1, -2.2)
	var a := here._bring(who[0])
	var b := here._bring(who[1])
	here.ring.place(a, 0)
	here.ring.place(b, 1)
	var f := Fight.new(here.ring, a, b, driver.call(who[1]))
	var other := BotPilot.new(a, b, driver.call(who[0]))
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
	await built(BotPlans.KITS.keys().filter(func(n): return n != "Battle bot on its own"))  # that one: see alone()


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


## Lets the robot that nobody drives fight a few times against one of the others: HH_PART=solo HH_DUEL=Crumb HH_ROUNDS=3.
func solo() -> void:
	var a := arena()
	main.player.global_position = a.ring.global_position + Vector3(0, 0.1, -2.2)
	var f := v.make("Battle bot on its own")
	f.put_down(a.ring.to_global(Vector3(0.9, 0.03, -2.3)), 0.0)
	await upload(f.board, "battle_bot_alone")
	var who := OS.get_environment("HH_DUEL") if OS.get_environment("HH_DUEL") else "Crumb"
	# With `--fixed-fps 60` the game runs as fast as it can: it waits for the chip, which would skip time.
	var due := [0.0]
	physics_frame.connect(func():
		due[0] += 1000.0 / Engine.physics_ticks_per_second
		var tries := 0
		while f.sim and f.sim.clock() < due[0] - 40.0 and tries < 100:
			OS.delay_usec(500)
			tries += 1
		if f.sim:
			due[0] = minf(due[0], f.sim.clock() + 40.0) if tries == 100 else maxf(due[0], f.sim.clock()))
	for i in maxi(OS.get_environment("HH_ROUNDS").to_int(), 1):
		a.ring.place(f, 0)
		await wait(0.3)
		a.rests.clear()
		a.begin(who)
		if a.fight == null:
			print("  can't: ", a.why_not(a.entered(), who))
			return
		var last := []  # the last two seconds, to see why it ended
		while a.fight.result.is_empty():
			await wait(0.1)
			var it := a.fight.them[1]
			if is_instance_valid(it):
				var to := f.to_local(it.global_position)
				last.append("    %5.2f %5.2f %4.0f deg, up %.2f, sees %3.0f cm, eyes %s, %s at %5.2f %5.2f, %3.0f cm away, %4.0f deg off" % [a.ring.to_local(f.global_position).x, a.ring.to_local(f.global_position).z, f.global_rotation_degrees.y, f.global_basis.y.y, f.board._ahead()[0] * 100, f.board.parts.filter(func(d): return d.kind == "ireye").map(func(d): return int(f.board.looks[d.id].level)), who, a.ring.to_local(it.global_position).x, a.ring.to_local(it.global_position).z, Vector2(to.x, to.z).length() * 100, rad_to_deg(atan2(to.x, -to.z))])
		if OS.get_environment("HH_LOUD"):
			print("\n".join(last if OS.get_environment("HH_LOUD") == "all" else last.slice(-20)))
		var r := a.fight.result
		print("  SOLO %s: %s, %s after %.0f s, %.0f:%.0f, without %s" % [who, ["won", "lost", "draw"][r.won], r.why, r.seconds, a.fight.points[0], a.fight.points[1], v.missing(f).map(func(p): return p.kind)])
		a._gone_in = 0.05
		await wait(0.3)
		if f.whole:
			v.repair(f)
		for d in f.board.parts:
			if d.kind == "lipo3s":
				f.board.sim.set_charge(d.id, 1.0)
		await wait(0.2)


## The robot without a transmitter: what its eyes see, the class for sketches only, and the referee's switch.
func alone() -> void:
	var a := arena()
	var at := func(p: Vector3): return a.ring.global_transform * Transform3D(Basis(Vector3.UP, PI), Vector3(0, RobotRing.HIGH + 0.02, 0) + p)
	main.bank.free_parts = false
	main.bank.money = 10.0
	main.player.global_position = a.ring.global_position + Vector3(0, 0.1, -2.2)
	var f := v.make("Battle bot on its own")
	var kg := f.all_mass()
	check(f.groups().size() == 1 and kg <= Arena.ALONE and Arena.alone(f), "the kit holds together and is light enough: %.0f g" % (kg * 1000))
	f.global_transform = at.call(Vector3(0, 0, -0.3))
	f._start(Vector3.ZERO)
	await wait(0.8)
	check(absf(a.ring.to_local(f.global_position).y - RobotRing.HIGH + BotParts.FLOOR * 0.001) < 0.002, "its wheels stand on the floor of the ring, not in it: %.1f mm up" % ((a.ring.to_local(f.global_position).y - RobotRing.HIGH) * 1000))
	check(not f.board.looks.values().any(func(l): return l.powered), "its battery is off when it comes out of the box")
	Arena._power(f, true)
	await wait(0.3)
	var eyes := func(): return f.board.parts.filter(func(d): return d.kind == "ireye").map(func(d): return f.board.looks[d.id].level > 0.5)
	check(eyes.call() == [true, true], "its eyes see the floor")
	# The tip of the wedge is 124 mm in front of its middle, and the pit begins at 0.57.
	f.global_transform = at.call(Vector3(0, 0, 0.57 - 0.17))
	f._start(Vector3.ZERO)
	await wait(0.4)
	check(eyes.call() == [false, false] and f.global_basis.y.y > 0.999, "and that it ends, before the wedge gets there")
	f.global_transform = at.call(Vector3(0.23, 0, 0.57 - 0.17))
	f._start(Vector3.ZERO)
	await wait(0.4)
	check(eyes.call().count(true) == 1, "at the corner of the pit one eye sees the floor: %s" % [eyes.call()])
	a.ring.place(f, 0)
	await wait(0.3)
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.fov = 32
	cam.near = 0.01
	cam.make_current()
	for k in 3:
		cam.look_at_from_position(f.to_global([Vector3(-0.35, 0.32, -0.45), Vector3(-0.6, 0.03, -0.05), Vector3(0.3, 0.3, 0.45)][k]), f.to_global(Vector3(0, 0.02, 0)))
		await shot("alone_%d" % k)
	cam.queue_free()
	main.player.cam.make_current()
	# Who may fight whom.
	var one: String = Rivals.alone()[0]
	check(Rivals.alone(false).size() == 3 and Rivals.alone(false).all(func(n): return a.why_not(f, n) == ""), "it may fight the three others that nobody drives")
	check(a.why_not(f, "Doorstop") == "", "and one that somebody drives, in its own class")
	var driven := v.make("Battle bot")
	driven.put_down(Vector3(3, 0, 13), 0.0)
	check(a.why_not(driven, one).begins_with("Only sketches"), "a robot with a receiver may not")
	v.drop_frame(driven)
	var t := day_of(main)
	t.left = 0.01
	await wait(0.3)
	a.won["Tin Opener"] = 2
	a.lost["Tin Opener"] = 3
	a.rests["Tin Opener"] = 200.0
	a.panel.open()
	await frames(4)
	var high: float = a.panel.get_child(0).get_child(0).size.y
	check(t.phase == "open" and high < 890.0, "the club's list fits on the screen, even when a tournament is announced: %.0f px" % high)
	await shot("alone_panel")
	a.panel.visible = false
	a.rests.clear()
	t.phase = "quiet"
	t.left = 900.0
	# A fight.
	await upload(f.board, "battle_bot_alone")
	main.player.global_position = a.ring.global_position + Vector3(0, 0.1, -2.2)
	var on := func(): return f.board.parts.any(func(d): return d.kind == "lipo3s" and d.get("input", 0.0) > 0.5)
	a.begin(one)
	await wait(0.4)
	var from := f.global_transform
	check(a.fight != null and main.mode != "pilot" and not on.call(), "nobody holds a transmitter, and the referee has switched it off")
	await until(func(): return a.fight.going(), 6.0)
	check(f.global_position.distance_to(from.origin) < 0.03, "it hasn't moved before the bell")
	await wait(0.3)
	check(on.call(), "at the bell it is switched on")
	await until(func(): return f.global_position.distance_to(from.origin) > 0.1 or f.global_basis.z.angle_to(from.basis.z) > 0.6, 5.0)
	check(f.global_position.distance_to(from.origin) > 0.1 or f.global_basis.z.angle_to(from.basis.z) > 0.6, "and its sketch gets going")
	await shot("alone_fight")
	a.fight.them[1].global_position = a.ring.to_global(RobotRing.PIT + Vector3(0, 0.1, 0))
	a.fight.them[1]._start(Vector3.ZERO)
	await until(func(): return a.fight.result, 4.0)
	await wait(0.3)
	check(a.fight.result.get("won", -1) == 0 and not on.call(), "it has won, and is switched off again")
	check(is_equal_approx(main.bank.money, 10.0 + Rivals.LIST[one].pays), "that pays $%.0f" % Rivals.LIST[one].pays)
	await until(func(): return a.fight == null, 9.0)
	await wait(0.2)
	main.player.global_position = a.ring.to_global(Vector3(0.3, 0.05, -1.85))
	await built(Rivals.alone())


## The club's robot with a chip of its own: its sketch is compiled, loaded, and fights. HH_FIGHTS=5 lets it do so more often, HH_LONG=120 for longer.
func glass() -> void:
	var a := arena()
	main.bank.money = 10.0
	main.player.global_position = a.ring.global_position + Vector3(0, 0.1, -2.2)
	var f := v.make("Battle bot on its own")
	await wait(0.3)
	await upload(f.board, "battle_bot_alone")
	a.ring.place(f, 0)
	await wait(0.5)
	const IT := "Glass House"
	check(a.why_not(f, IT).contains("compiled"), "first its sketch is needed: " + a.why_not(f, IT))
	a.panel.open()
	await frames(4)
	print("  " + a.panel._rows[IT][0].text)
	await shot("glass_panel")
	if not await need(await until(func(): return a.why_not(f, IT) == "", 240.0), "the laptop has compiled it: " + a.why_not(f, IT)):
		return
	await frames(2)
	check(not a.panel._rows[IT][0].disabled and a.panel._rows[IT][0].text.begins_with("Fight for"), a.panel._rows[IT][0].text)
	a.close_panel()
	a.club._is.clear()
	a.club.prepare("glass_house")
	check(a.why_not(f, IT) == "", "the next time it is there at once")
	var score := [0, 0, 0]
	for n in maxi(OS.get_environment("HH_FIGHTS").to_int(), 1):
		a.rests.clear()
		a.begin(IT)
		var its: Frame = a.fight.them[1]
		check(Arena.alone(its) and a.fight.waits, "it has a chip and no receiver, and the countdown waits for its sketch")
		if not await need(await until(func(): return a.fight.going(), 25.0), "it is ready"):
			return
		var from := its.global_transform
		await wait(0.3)
		var on := func(g: Frame): return g.board.parts.any(func(d): return d.kind == "lipo3s" and d.get("input", 0.0) > 0.5)
		check(on.call(its) and on.call(f), "at the bell both are switched on")
		check(await until(func(): return its.global_position.distance_to(from.origin) > 0.08 or its.global_basis.z.angle_to(from.basis.z) > 0.5, 6.0), "its sketch gets going")
		var most := 0.0  # how far it gets from where it started
		a.fight.left = OS.get_environment("HH_LONG").to_float() if OS.get_environment("HH_LONG") else 40.0
		if n == 0:
			await wait(1.0)
			await shot("glass_fight")
		while a.fight and a.fight.result.is_empty():
			if is_instance_valid(its):
				most = maxf(most, its.global_position.distance_to(from.origin))
			await process_frame
		check(most > 0.25 or a.fight.result.seconds < 6.0, "it goes looking for the other one, %.2f m from its corner" % most)
		var r: Dictionary = a.fight.result
		score[r.won if r.won >= 0 else 2] += 1
		print("  RESULT %s: %s after %d s, %.1f:%.1f" % [["the kit", IT, "nobody"][r.won], r.why, r.seconds, a.fight.points[0], a.fight.points[1]])
		await until(func(): return a.fight == null, 9.0)
		check(not v.frames.any(func(g): return g.club), "afterwards it is taken away")
		if not is_instance_valid(f) or not f.whole.is_empty():
			break
		a.ring.place(f, 0)
		await wait(0.5)
	print("  SCORE kit %d, %s %d, even %d" % [score[0], IT, score[1], score[2]])


## The people around the ring: who comes, what they make of a blow, and what they cost to draw.
func crowd() -> void:
	var a := arena()
	var c: Spectators = a.ring.get_children().filter(func(n): return n is Spectators)[0]
	main.player.global_position = a.ring.to_global(Vector3(0.3, 0.05, -1.85))
	await wait(0.6)
	check(c._them.is_empty() and not c.visible, "nobody stands around an empty ring")
	var f := v.make("Battle bot")
	a.ring.place(f, 0)
	await wait(0.3)
	a.begin("Doorstop")
	await wait(0.6)
	var who := c._them.map(func(s): return s.name)
	check(who.size() == Spectators.FEW and not "Doorstop" in who, "a fight brings some of the others: %s" % ", ".join(who))
	await until(func(): return Spectators._sounds.has("clap"), 10.0)
	check(["cheer", "groan", "clap"].all(func(k): return Spectators._sounds.has(k)), "their voices are ready")
	for k in Spectators._sounds:
		Spectators._sounds[k].save_to_wav("res://../build/shots/crowd_%s.wav" % k)
	# Everybody looks at the robots.
	var mid := (a.fight.them[0].global_position + a.fight.them[1].global_position) / 2.0
	var off := c._them.map(func(s): return rad_to_deg((s.head.global_basis.z * Vector3(1, 0, 1)).angle_to((mid - s.node.global_position) * Vector3(1, 0, 1))))
	check(off.max() < 12.0, "all heads are turned to the fight: %.0f degrees off at most" % off.max())
	var at := func(p: Vector3, to: Vector3): main.player.cam.look_at_from_position(a.ring.to_global(p), a.ring.to_global(to))
	for i in 5:
		c._them[i].side = [0, 1, 0, -1, 1][i]
	await shot("crowd_calm")
	# A piece comes off the other one.
	await until(func(): return a.fight.going(), 6.0)
	c._quiet = 0.0
	a.fight.points[0] += 3.0
	await wait(0.75)
	var joys := c._them.map(func(s): return signf(s.joy))
	check(joys == [1.0, -1.0, 1.0, 1.0, -1.0], "those who are for you cheer, the others groan: %s" % [joys])
	var arms := c._them.map(func(s): return absf(s.arms[0].rotation.z) > 1.5)
	check(arms == [true, false, true, true, false], "arms go up")
	await shot("crowd_cheers")
	var draws := func(): return RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var time := func():
		var from := Time.get_ticks_usec()
		await frames(60)
		return (Time.get_ticks_usec() - from) / 60000.0
	if OS.get_environment("HH_HEADLESS") == "":
		var eye := Camera3D.new()
		main.add_child(eye)
		eye.fov = 40
		eye.make_current()
		eye.look_at_from_position(a.ring.to_global(Vector3(0.4, 1.5, -0.6)), a.ring.to_global(Vector3(-0.5, 1.25, 2.2)))
		c.feel(0, 1.6)
		await wait(0.8)
		await shot("crowd_near")
		eye.look_at_from_position(a.ring.to_global(Vector3(0.3, 1.7, -2.4)), a.ring.to_global(Vector3(0, 0.9, 0.6)))
		await wait(0.3)
		var many: int = draws.call()
		c.set_process(false)
		c.visible = false
		await frames(5)
		var without: int = draws.call()
		c.visible = true
		c.set_process(true)
		check(many - without <= Spectators.FEW * 8, "they take %d draws of %d" % [many - without, many])
		eye.queue_free()
		main.player.cam.make_current()
	# The fight is over.
	a.fight.them[1].global_position = a.ring.to_global(RobotRing.PIT + Vector3(0, 0.1, 0))
	a.fight.them[1]._start(Vector3.ZERO)
	await until(func(): return a.fight.result, 4.0)
	await wait(0.6)
	check(c._them.all(func(s): return s.joy > 0.8 if s.side <= 0 else s.joy < -0.8), "at the end all have an opinion")
	await until(func(): return a.fight == null, 9.0)
	await wait(0.6)
	check(c._them.is_empty(), "then they go for a coffee")
	# A tournament.
	var t := day_of(main)
	main.bank.free_parts = true
	t.left = 0.01
	await wait(0.3)
	t.enter()
	main.player.global_position = a.ring.to_global(Spectators.PLACES[2] + Vector3(0, 0.05, 0.3))
	t.left = 0.01
	await wait(1.2)
	check(t.phase == "on" and c._them.size() == Spectators.MANY - 1, "nobody comes to where the player stands: %d" % c._them.size())
	main.player.global_position = a.ring.to_global(Vector3(0.3, 0.05, -2.6))
	await wait(0.8)
	who = c._them.map(func(s): return s.name)
	var alike := {}
	for n in who:
		alike[n] = true
	check(t.phase == "on" and who.size() == Spectators.MANY and alike.size() == who.size() and not who.any(func(n): return n in t.names), "on tournament day more of them come, and nobody who fights: %d" % who.size())
	await at_ring(Vector3(0, 0.9, 0.6), Vector3(0.3, 0.05, -2.6))
	await shot("crowd_day")
	var from := Time.get_ticks_usec()
	for i in 200:
		c._process(0.001)
	print("  nine of them think for %.0f us a frame" % ((Time.get_ticks_usec() - from) / 200.0))
	from = Time.get_ticks_usec()
	Spectators._melt(Rivals.looks("Crumb"))
	print("  and it takes %.1f ms to make one" % ((Time.get_ticks_usec() - from) / 1000.0))
	print("  of %d triangles" % (Spectators._melted.values()[0][0].surface_get_array_index_len(0) / 3 + Spectators._melted.values()[0][1].surface_get_array_index_len(0) * 2 / 3 + Spectators._melted.values()[0][2][0].surface_get_array_index_len(0) / 3))
	main.player.global_position = a.ring.to_global(Vector3(0, 0.05, -60))
	await wait(0.5)
	check(not c.visible, "from far away nobody draws them")


func guests() -> void:
	await built(Rivals.LIST.keys().filter(func(n): return Rivals.LIST[n].has("guest")))


func day_of(m: Node) -> Tournament:
	return m.addons.filter(func(a): return a is Tournament)[0]


func to_board() -> void:
	await at_ring(Vector3(-1.75, 1.1, -1.7), Vector3(-1.4, 0.05, -2.6))
	await tap(KEY_F)
	await frames(5)


## The other one falls into the pit, with a little help.
func win(a: Arena) -> void:
	await until(func(): return a.fight.going(), 6.0)
	a.fight.them[1].global_position = a.ring.to_global(RobotRing.PIT + Vector3(0, 0.1, 0))
	a.fight.them[1]._start(Vector3.ZERO)
	await until(func(): return a.fight.result, 4.0)


## A tournament from the list to the cup, with a garage that is left and loaded in the middle of it.
func day() -> void:
	var a := arena()
	var t := day_of(main)
	check(t.phase == "quiet" and t.left > 800.0 and not a.tournament.next(true), "a new garage waits for the first one")
	main.bank.free_parts = false
	main.bank.money = 100.0
	main.player.global_position = Vector3(0, 0.02, 7.0)
	t.left = 0.01
	await wait(0.2)
	check(t.phase == "open" and t.fields.map(func(f): return f.size()) == [3, 3, 3, 3], "the list is open: %s" % [t.fields])
	check(not main._toast.visible or not main._toast.text.contains("Tournament"), "whoever has nothing to do with robots isn't told")
	t.left = 0.01
	await wait(0.2)
	check(t.phase == "quiet" and t.winners.all(func(n): return Rivals.LIST.has(n)) and t.names.is_empty(), "without the player it is over at once: %s" % [t.winners])
	var f := v.make("Battle bot")
	f.put_down(a.ring.to_global(Vector3(0.9, 0.03, -2.3)), 0.0)
	t.left = 0.01
	await wait(0.2)
	check(main._toast.visible and main._toast.text.contains("Tournament day"), "with a robot one hears of it: %s" % main._toast.text)
	await to_board()
	var enter := button(a.panel, "Enter")
	if not await need(enter != null and not enter.disabled, "F at the board, and the robot beside the ring can enter"):
		return
	await shot("cup_open")
	await click_at(enter.get_global_rect().get_center())
	await wait(0.2)
	check(t.uid == f.uid and t.which == 1 and is_equal_approx(main.bank.money, 80.0) and t.left <= Tournament.SOON, "a click enters it for $20, and it starts soon")
	check(button(a.panel, "Enter") == null and t.why_not_enter(f) != "", "but only once")
	t.left = 0.01
	await wait(0.3)
	check(t.phase == "on" and t.fights.size() == 6 and t.names.size() == 4 and button(a.panel, "Fight for $30") == null, "it begins: %s" % [t.names])
	check(a.why_not(a.entered(), "Doorstop").contains("tournament"), "and the ring is for nothing else")
	await shot("cup_begins")
	a.close_panel()
	# The others go first.
	a.ring.place(f, 0)
	t.left = Tournament.BREAK - 7.0
	await wait(0.3)
	if not await need(a.fight != null and a.fight.first != null and a.fight.names == [t.names[2], t.names[3]], "two of the others fight while the player watches"):
		return
	check(f.global_position.y < 0.2 and not a.ring.holds(f), "after the referee has put the player's robot beside the ring")
	var still := t.left
	var from: Vector3 = a.fight.them[0].global_position
	await until(func(): return a.fight.going(), 6.0)
	await until(func(): return a.fight.them[0].global_position.distance_to(from) > 0.1, 5.0)
	check(a.fight.them[0].global_position.distance_to(from) > 0.1 and t.left == still, "both are driven, and the break waits: %.2f m" % a.fight.them[0].global_position.distance_to(from))
	await shot("cup_others")
	await to_board()
	check(a.fight == null and t.fights[1].won >= 0 and t.next(false).is_empty(), "F at the board skips to the end: %s" % t.fights[1].why)
	# The first fight, from beside the ring.
	await to_board()
	var go := button(a.panel, "Fight %s" % t.names[1])
	if not await need(go != null and not go.disabled, "the next one is the player's"):
		return
	await click_at(go.get_global_rect().get_center())
	await wait(0.3)
	check(a.fight != null and a.ring.holds(f) and a.sender.on, "which starts with the robot in the ring")
	await win(a)
	check(t.round_ == 1 and t.fights[0].won == 0 and t.table()[0].score == 3 and t.table().filter(func(r): return r.who == 0)[0].score == 3, "a win counts 3: %s" % [t.table()])
	check(is_equal_approx(main.bank.money, 80.0) and a.won.is_empty(), "and pays nothing by itself")
	await until(func(): return a.fight == null, 9.0)
	# Leaving in the middle of the second.
	main.player.global_position = a.ring.to_global(Vector3(0, 0.05, -18.0))
	t.left = Tournament.BREAK - 8.0
	await wait(0.4)
	check(a.fight == null and t.next(false), "with nobody there the others don't fight in the ring")
	t.fight()
	await wait(0.3)
	main.save()
	var again: Node = await garage()
	var t2 := day_of(again)
	var a2: Arena = again.addons.filter(func(x): return x is Arena)[0]
	check(t2.phase == "on" and t2.round_ == 1 and t2.names == t.names and t2.table()[0] == t.table()[0] and t2.next(true).b == 2, "loaded in the middle of a fight, it can start anew: %s" % [t2.next(true)])
	if a2.fight:  # whoever comes back to the ring sees the others first
		t2.skip()
	check(t2.mine() != null and t2.why_not_fight(t2.mine()) == "", "with the same robot")
	gone(again)
	await frames(3)
	a.give_up()
	await wait(0.2)
	check(t.round_ == 2 and t.fights[2].won == 2 and t.fights[3].won != -2, "giving up loses it, and the others have fought too")
	await until(func(): return a.fight == null, 9.0)
	# The third, too late.
	main.player.global_position = Vector3(0, 0.02, 7.0)
	f.put_down(Vector3(0, 0, 9), 0.0)
	await wait(0.2)
	check(t.why_not_fight(t.mine()) != "", "the robot has to be there: %s" % t.why_not_fight(t.mine()))
	t.left = 0.01
	await wait(0.4)
	check(t.phase == "quiet" and t.fights.all(func(x): return x.won != -2) and t.fights[4].won == 3 and t.trophies.is_empty() == (t.place() > 2), "whoever isn't there loses, and that was the last one: %d" % t.place())
	# Once more, and all three are won.
	for old in t.trophies:
		old.queue_free()
	t.trophies.clear()
	if main.player.held:
		main.player.held = null
	f.put_down(a.ring.to_global(Vector3(0.9, 0.03, -2.3)), 0.0)
	main.player.global_position = a.ring.to_global(Vector3(-1.0, 0.05, -2.6))
	t.left = 0.01
	await wait(0.2)
	t.enter()
	t.left = 0.01
	await wait(0.2)
	var money: float = main.bank.money
	for i in 3:
		t.fight()
		await win(a)
		a._gone_in = 0.3
		await wait(0.6)
	check(t.phase == "quiet" and t.place() == 1 and t.winners[1] == f.title, "three wins are the first place: %s" % [t.table()[0]])
	check(is_equal_approx(main.bank.money, money + 130.0) and main.player.held is Trophy and main.player.held.title == "gold cup", "which pays $130 and puts a gold cup into the player's hands")
	await wait(0.4)
	await shot("cup_won")
	await tap(KEY_F)
	check(main._toast.text.contains("first place"), "F reads what is on it: %s" % main._toast.text)
	main.save()
	again = await garage()
	check(again.player.held is Trophy and day_of(again).trophies.size() == 1 and day_of(again).winners == t.winners, "it is in the save file, in the player's hands")
	gone(again)
	await frames(3)
	main.player.put_down(Vector3(0, 0.0, 9.0))
	check(main.player.held == null and t.trophies[0].global_position.y < 0.02, "and stands where one puts it")


## Pictures of the cups and of the boards at the ring.
func cup_look() -> void:
	var a := arena()
	var t := day_of(main)
	var eye := Camera3D.new()
	main.add_child(eye)
	eye.near = 0.02
	eye.fov = 40.0
	for i in 2:
		t.add_trophy({"class": "Beetle", "place": i + 1, "robot": "battle bot", "number": 3 + i}).put_down(Vector3(-0.1 + i * 0.2, 0.0, 9), 0.0)
	eye.global_position = Vector3(0.05, 0.25, 9.55)
	eye.look_at(Vector3(0, 0.12, 9))
	eye.make_current()
	await wait(0.5)
	await shot("cup_trophies")
	eye.fov = 60.0
	main.player.global_position = Vector3(-4, 0.02, 13.5)
	for k in 3:
		if k == 1:
			var f := v.make("Battle bot")
			f.put_down(a.ring.to_global(Vector3(0.9, 0.03, -2.3)), 0.0)
			t.left = 0.0
			await wait(0.2)
			t.enter()
		elif k == 2:
			t.left = 0.0
			await wait(0.2)
			t.fights[0].merge({"won": 0, "points": [7.0, 2.0]}, true)
			t._next_round()
		eye.global_position = a.ring.to_global(Vector3(-2.6, 1.5, -3.6))
		eye.look_at(a.ring.to_global(Vector3(-2.6, 1.15, -1.6)))
		await wait(1.3)
		await shot("cup_board_%d" % k)
	eye.global_position = a.ring.to_global(Vector3(-0.5, 1.7, -6.5))
	eye.look_at(a.ring.to_global(Vector3(-0.8, 1.1, 0)))
	await wait(0.3)
	await shot("cup_ring")
	a.panel.open()
	await wait(0.3)
	await shot("cup_panel")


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
		if Rivals.LIST.has(which) and Rivals.LIST[which].has("sketch"):  # nobody steers this one, see glass()
			check(Arena.alone(f) and f.global_basis.y.y > 0.985, "  stands on its wheels, and has a chip instead of a receiver")
			v.drop_frame(f)
			await wait(0.2)
			continue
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
		check(gone.z < -0.35 and absf(gone.x) < (0.15 if which == "Second Opinion" else 0.12), "  W drives it ahead: %s, %.1f km/h" % [gone, fast * 3.6])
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
