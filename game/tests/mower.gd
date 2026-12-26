extends "res://tests/kit.gd"
## The robot mower, used the way a player does, with the keys and with the sketch that comes with it. In parts,
## each a run of its own:
##   HH_PART=kit     out of its box, the base station, a small piece of Greta's lawn shown to it, and it mows it
##   HH_PART=whole   the whole of Mo's lawn, around his sunflowers, for his money
##   HH_PART=bump    a shoe, a wall and a pair of hands stop the blades, and without corrections it stands still
##   HH_PART=roses   nobody showed it the bed, and it goes straight through
##   HH_PART=keep    saved in the middle of it, and loaded again
##   HH_PART=look    pictures

var v: Vehicles
var hood: Neighbourhood
var f: Frame
var base: BaseStation
var t: Transmitter
var lawn: Lawn


func steps() -> void:
	v = Vehicles.of(main)
	hood = Neighbourhood.of(main)
	main.bank.free_parts = true
	await wait(0.3)
	await call(OS.get_environment("HH_PART") if OS.get_environment("HH_PART") else "kit")
	Engine.time_scale = 1.0


# ---- hands

func stand(at: Vector3) -> void:
	main.player.global_position = Vector3(at.x, 0.02, at.z)
	main.player.velocity = Vector3.ZERO


## A place on the lawn, by its own axes, in the world.
func on_lawn(p: Vector2) -> Vector3:
	return lawn.global_transform * Vector3(p.x, 0, p.y)


func deck() -> Dictionary:
	return f.board.parts.filter(func(d): return d.kind == "deck")[0]


func look_of(kind: String) -> Dictionary:
	for d in f.board.parts:
		if d.kind == kind:
			return f.board.looks.get(d.id, {"level": 0.0, "powered": false, "amps": 0.0, "volts": 0.0})
	return {}


func says() -> String:
	return f.board.logs.get(f.board.chips()[0].id, "")


## Puts the sketch from tools/build_examples.sh on its chip, as the Sketch program does. The cable goes along, to hear it.
func upload() -> void:
	var c: int = f.board.chips()[0].id
	f.board.sim.set_usb(c, true)
	f.board.logs[c] = ""
	await wait(0.5)
	f.board.sim.flash(c, ProjectSettings.globalize_path("res://../build/examples/mower"), "mower", Paths.boot_app0())
	await f.board.flashed


## Everything in its place on a lawn, without the hands.
func set_up(who: String) -> void:
	lawn = hood.job("mow", who).lawn
	f = v.make("Robot mower")
	f.put_down(on_lawn(Vector2(1.2, 0)), lawn.global_rotation.y)
	base = RobotMowers.of(main).add_base()
	base.put_down(on_lawn(Vector2(lawn.size.x / 2 + 1.5, lawn.size.y / 2)), 0.0)
	base.on = true
	t = v.add_sender()
	t.put_down(on_lawn(Vector2(0, lawn.size.y / 2 + 2.0)), 0.0)
	stand(t.global_position + Vector3(0.5, 0, 0.8))
	await wait(0.3)
	await upload()


func take_transmitter() -> void:
	if t.held:
		return
	stand(t.global_position + lawn.global_basis.z * 0.9)
	await wait(0.3)
	face(t.global_position)
	await wait(0.2)
	await tap(KEY_E)
	await need(main.player.held == t, "the transmitter in hand")


## Steers it with W, A and D to a place on the lawn, as one does who watches it.
func drive(to: Vector2, near := 0.12, most := 25.0) -> bool:
	var goal := on_lawn(to)
	var there := await until(func():
		var way := f.global_basis.inverse() * (goal - f.global_position)
		var off := rad_to_deg(atan2(way.x, -way.z))
		press(KEY_W, absf(off) < 30.0)
		press(KEY_A, off < -5.0)
		press(KEY_D, off > 5.0)
		return Vector2(way.x, way.z).length() < near, most)
	for k in [KEY_W, KEY_A, KEY_D]:
		press(k, false)
	if not there:
		for d in f.board.parts:
			print("  %s: %s" % [d.kind, f.board.looks.get(d.id)])
		await need(false, "driven to %s: it is at %s" % [to, lawn.to_local(f.global_position)])
	return there


## Shows it an edge: Space, once around, Space.
func show_edge(places: Array, word: String) -> void:
	var speed := Engine.time_scale
	Engine.time_scale = 2.0
	await drive(places[0])
	await tap(KEY_SPACE)
	for p in places.slice(1) + [places[0]]:
		await drive(p)
	await tap(KEY_SPACE)
	Engine.time_scale = speed
	var heard := await until(func(): return says().contains(word), 4.0)
	check(heard, "it has learned the edge: %s" % says().strip_edges().get_slice("\n", says().strip_edges().count("\n")))


func around(bed: Dictionary, off := 0.24) -> Array:
	return range(12).map(func(i): return bed.at + Vector2(cos(i * TAU / 12), sin(i * TAU / 12)) * (bed.size + Vector2.ONE * off))


# ---- the parts

func kit() -> void:
	lawn = hood.job("mow", "greta").lawn
	stand(on_lawn(Vector2(0.0, 1.5)))
	main.player.look(lawn.global_rotation.y, 0.0)
	main.deliver({"kit_mower": 1})
	await wait(0.3)
	main.player.pick_up(main.parcels[-1])
	await tap(KEY_F)
	f = main.player.held as Frame
	base = RobotMowers.of(main).bases[-1] if RobotMowers.of(main).bases else null
	t = v.senders[-1] if v.senders else null
	if not await need(f != null and f.title == "robot mower" and base != null and t != null, "F opens the kit: the mower in hand, the transmitter and the base station next to you"):
		return
	await wait(0.5)
	check(f.groups().size() == 1, "all of it hangs together: %d groups" % f.groups().size())
	face(on_lawn(Vector2(0.0, 0.0)))
	await wait(0.2)
	await tap(KEY_E)
	await wait(1.0)
	print("  it weighs %.2f kg and stands at %s" % [f.all_mass(), f.global_position])
	check(main.player.held == null and f.global_position.distance_to(on_lawn(Vector2(0, 0))) < 0.6 and f.sim.velocity().length() < 0.05 and f.global_basis.y.y > 0.998, "E puts it on the lawn, where it stands level")
	await shot("mower_1_kit")
	# The base station out of the way, next to the lawn.
	face(base.global_position + Vector3(0, 0.4, 0))
	await wait(0.2)
	await tap(KEY_E)
	await need(main.player.held == base, "E takes the base station")
	stand(on_lawn(Vector2(1.5, lawn.size.y / 2 + 0.2)))
	face(on_lawn(Vector2(1.5, lawn.size.y / 2 + 1.1)))
	await wait(0.2)
	await tap(KEY_E)
	await wait(0.6)
	check(main.player.held == null and absf(base.global_position.y) < 0.03 and base.global_basis.y.y > 0.999, "and puts it down next to the lawn: %s, held %s, upright %.4f" % [lawn.to_local(base.global_position), main.player.held, base.global_basis.y.y])
	face(base.global_position + Vector3(0, 0.4, 0))
	await wait(0.2)
	await tap(KEY_F)
	check(base.on and not base.ready_, "F switches the base station on, and it looks for its place")
	await upload()
	check(await until(func(): return base.ready_, 14.0), "after a while it knows it, and is wrong by %.2f m" % base.off.length())
	check(await until(func(): return look_of("rtk").level == 4.0, 16.0), "the receiver on the mower: " + MowParts.words({"kind": "rtk"}, look_of("rtk")))
	check(await until(func(): return says().contains("Exact"), 3.0), "and the sketch has heard it")
	await take_transmitter()
	await tap(KEY_F)
	await wait(0.8)
	check(main.mode == "pilot" and t.flies() == "mower", "F switches the transmitter on: " + t.state())
	var small := [Vector2(-0.9, -0.8), Vector2(0.9, -0.8), Vector2(0.9, 0.8), Vector2(-0.9, 0.8)]
	await show_edge(small, "A lawn")
	await tap(KEY_G)
	check(await until(func(): return look_of("deck").level >= 1.0, 5.0), "G: its blades turn, " + MowParts.words(deck(), look_of("deck")))
	await shot("mower_2_begins")
	await wait(3.0)
	check(hood.job("mow", "greta").on, "Greta sees it, and it is a job now")
	await tap(KEY_F)
	check(main.mode == "walk", "the transmitter is off")
	stand(on_lawn(Vector2(0, 3.0)))
	Engine.time_scale = 2.0
	check(await until(func(): return says().contains("Done"), 150.0), "it goes on alone until it is done")
	Engine.time_scale = 1.0
	await wait(1.5)
	check(look_of("deck").level < 0.5, "then its blades stand still")
	var short := 0
	var all := 0
	for i in lawn.high.size():
		var p := lawn.place(i)
		if absf(p.x) < 0.9 and absf(p.y) < 0.8 and lawn.most[i] > 0.0:
			all += 1
			short += int(lawn.height(i) <= Lawn.MOWN)
	check(short > all * 0.97, "%d of %d pieces of grass inside that edge are short" % [short, all])
	check(lawn.alive() == 34, "and all 34 roses stand")
	face(f.global_position)
	await shot("mower_3_done")




## The whole of a lawn, for its owner's money. HH_WHO=greta does the larger one with three beds.
func whole() -> void:
	var who := OS.get_environment("HH_WHO") if OS.get_environment("HH_WHO") else "mo"
	await set_up(who)
	var j := hood.job("mow", who)
	await need(await until(func(): return look_of("rtk").level == 4.0 and says().contains("Exact"), 30.0), "it knows its place to a centimetre")
	await take_transmitter()
	await tap(KEY_F)
	await wait(0.8)
	var e: Vector2 = lawn.size / 2 - Vector2(0.13, 0.13)
	await show_edge([Vector2(e.x, 0), Vector2(e.x, -e.y), Vector2(-e.x, -e.y), Vector2(-e.x, e.y), Vector2(e.x, e.y)], "A lawn")
	for bed in lawn.beds:
		await show_edge(around(bed), "A bed")
	check(not j.on and lawn.mown() < 0.01, "so far nothing is mown, and nobody has said yes")
	await tap(KEY_G)
	await tap(KEY_F)
	await wait(0.5)
	check(main.mode == "walk", "G, and the transmitter is off")
	stand(Arena.AT + Vector3(0, 0, 4))  # off to the robot fights: it earns its money alone
	await wait(0.2)
	check(main.player.global_position.distance_to(lawn.global_position) > 20.0, "and off to the robot ring, %d m away" % main.player.global_position.distance_to(lawn.global_position))
	Engine.time_scale = 3.0
	var began := Time.get_ticks_msec()
	var slow := [0]
	var done := await until(func():
		slow[0] += int(look_of("deck").trouble == "blades_slow")
		return says().contains("Done"), 540.0)
	Engine.time_scale = 1.0
	var took := (Time.get_ticks_msec() - began) * 3 / 1000.0
	check(done, "done after about %d minutes, with %d %% left in the battery" % [roundi(took / 60.0), roundi(look_of("lipo2s").level * 100)])
	print("  %d bumps, %d times too slow, and it says: %s" % [says().count("Bump!"), slow[0], ", ".join(says().strip_edges().split("\n", false)).right(150)])
	if OS.has_environment("SAYS"):
		print(says())
	if lawn.mown() < j.GOOD:
		print_map()
	check(lawn.mown() > j.GOOD, "%.1f %% of the lawn is mown" % (lawn.mown() * 100))
	check(lawn.alive() == lawn.blooms.size(), "and all %d flowers stand" % lawn.alive())
	check(j.on, "its owner knew")
	await shot("mower_4_whole")
	var before: float = main.bank.money
	var price := hood.price(j)
	main.player.put_down()
	await wait(0.3)
	var door := Neighbourhood.house(who) * Neighbourhood.DOOR
	stand(door + Neighbourhood.house(who).basis.z * 1.5)
	await wait(0.2)
	face(door + Vector3(0, 1.5, 0))
	await wait(0.15)
	await tap(KEY_F)
	check(is_equal_approx(main.bank.money - before, price), "and pays %s: %s" % [Bank.dollars(main.bank.money - before), main._toast.text])


## The lawn from above: # is high, . is mown.
func print_map() -> void:
	for y in range(0, lawn.high.size() / lawn.cols, 2):
		print("  m " + "".join(range(lawn.cols).map(func(x):
			var i: int = y * lawn.cols + x
			return " " if lawn.most[i] <= 0.0 else "." if lawn.height(i) <= Lawn.MOWN else "#")))


## What stops the blades. Without a lawn that it knows, G only turns them on.
func bump() -> void:
	await set_up("greta")
	await need(await until(func(): return says().contains("Exact"), 30.0), "it knows its place to a centimetre")
	await take_transmitter()
	await tap(KEY_F)
	await wait(0.8)
	await tap(KEY_G)
	var turns := func(): return look_of("deck").level >= 1.0
	var stands := func(): return look_of("deck").level < 0.1
	check(await until(turns, 5.0), "without a lawn G starts the blades")
	check(lawn.mown() < 0.02 and not hood.job("mow", "greta").on, "on the spot they cut next to nothing: %.2f %%" % (lawn.mown() * 100))
	await tap(KEY_F)
	await wait(0.3)
	check(turns.call(), "the transmitter is off, and they go on turning")
	stand(f.global_position + lawn.global_basis.x * 0.40)
	check(await until(stands, 4.0) and look_of("deck").trouble == "pushed", "a shoe at its bumper, and they stand still: " + MowParts.words(deck(), look_of("deck")).get_slice("\n", 1))
	stand(f.global_position + lawn.global_basis.x * 1.2)
	check(await until(turns, 5.0), "one step back, and they turn again")
	main.player.put_down()
	await wait(0.2)
	face(f.global_position)
	await wait(0.2)
	await tap(KEY_E)
	check(main.player.held == f and await until(stands, 4.0), "picked up, they stand still")
	await tap(KEY_E)
	await wait(0.3)
	stand(f.global_position + lawn.global_basis.x * 1.5)
	check(await until(turns, 6.0), "put down, they turn")

	# The same wherever it goes by itself. A chair stands in its lane.
	stand(t.global_position + lawn.global_basis.z * 0.9)
	await take_transmitter()
	await tap(KEY_F)
	await wait(0.6)
	check(t.sticks[5] > 0.0, "the switch for mowing is where it was left")
	await tap(KEY_G)
	await until(stands, 4.0)
	await show_edge([Vector2(2.2, 1.7), Vector2(2.2, -1.5), Vector2(0.8, -1.5), Vector2(0.8, 1.7)], "A lawn")
	var box := MeshKit.solid(main.world, Vector3(0.2, 0.4, 0.2), on_lawn(Vector2(1.5, 0.3)) + Vector3(0, 0.2, 0))
	await tap(KEY_G)
	await tap(KEY_F)
	Engine.time_scale = 2.0
	check(await until(func(): return says().contains("Bump!"), 60.0), "it runs into a box on the lawn")
	await until(turns, 6.0)
	base.on = false
	check(await until(func(): return look_of("rtk").level == 1.0, 40.0), "the base station is off: " + MowParts.words({"kind": "rtk"}, look_of("rtk")))
	await wait(1.5)
	var at := f.global_position
	await wait(4.0)
	check(f.global_position.distance_to(at) < 0.02 and not says().contains("Done"), "a metre is not good enough, so it waits")
	base.on = true
	check(await until(func(): return f.global_position.distance_to(at) > 0.2, 40.0), "the base station is on, and it drives on")
	check(await until(func(): return says().contains("Done"), 120.0), "and gets done, around the box, after %d bumps" % says().count("Bump!"))
	Engine.time_scale = 1.0
	var short := 0
	var all := 0
	for i in lawn.high.size():
		var p := lawn.place(i)
		if p.x > 0.8 and p.x < 2.2 and p.y > -1.5 and p.y < 1.7 and lawn.most[i] > 0.0 and p.distance_to(Vector2(1.5, 0.3)) > 0.5:
			all += 1
			short += int(lawn.height(i) <= Lawn.MOWN)
	check(short > all * 0.85, "%d of %d pieces of grass that aren't close to the box are short" % [short, all])
	box.queue_free()


## A lawn that was shown to it with a bed in it, and not a word about the bed.
func roses() -> void:
	await set_up("greta")
	await need(await until(func(): return says().contains("Exact"), 30.0), "it knows its place to a centimetre")
	await take_transmitter()
	await tap(KEY_F)
	await wait(0.8)
	var bed: Dictionary = lawn.beds[1]
	var e := Vector2(bed.size.x + 0.25, 0.45)
	await show_edge([bed.at + Vector2(-e.x, e.y), bed.at + Vector2(-e.x, -e.y), bed.at + Vector2(e.x, -e.y), bed.at + e], "A lawn")
	check(lawn.alive() == 34, "around it with the blades off, all roses stand")
	await tap(KEY_G)
	await tap(KEY_F)
	Engine.time_scale = 2.0
	check(await until(func(): return lawn.alive() < 34, 60.0), "nobody told it about the bed, and there go the roses: " + main._toast.text)
	await until(func(): return says().contains("Done"), 60.0)
	Engine.time_scale = 1.0
	var j := hood.job("mow", "greta")
	check(lawn.alive() < 31 and j.on and j.judge().has("bad"), "%d are gone, and Greta won't forget: %s" % [34 - lawn.alive(), j.judge().get("says", "")])


## In the middle of it the game is closed, and opened again.
func keep() -> void:
	await set_up("greta")
	await need(await until(func(): return says().contains("Exact"), 30.0), "it knows its place to a centimetre")
	await take_transmitter()
	await tap(KEY_F)
	await wait(0.8)
	await show_edge([Vector2(2.2, 1.0), Vector2(2.2, -0.6), Vector2(0.8, -0.6), Vector2(0.8, 1.0)], "A lawn")
	await tap(KEY_G)
	await tap(KEY_F)
	await until(func(): return lawn.mown() > 0.012, 30.0)
	await tap(KEY_E)
	await wait(0.5)
	var was := {"at": f.global_position, "mown": lawn.mown(), "off": base.off, "base": base.global_position, "pieces": f.pieces.size()}
	main.save()
	for b in main.boards:
		b.sim.close()
	main.queue_free()
	await frames(10)
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await frames(5)
	v = Vehicles.of(main)
	hood = Neighbourhood.of(main)
	lawn = hood.job("mow", "greta").lawn
	f = v.frames[-1]
	t = v.senders[-1]
	await need(RobotMowers.of(main).bases.size() == 1, "the base station is there")
	base = RobotMowers.of(main).bases[0]
	check(f.global_position.distance_to(was.at) < 0.05 and f.pieces.size() == was.pieces and look_of("deck").has("level"), "the mower stands where it was, in one piece")
	check(absf(lawn.mown() - was.mown) < 0.003, "the grass that it cut is short: %.2f %%" % (lawn.mown() * 100))
	check(base.on and base.off.is_equal_approx(was.off) and base.global_position.distance_to(was.base) < 0.005, "the base station stands in its place, and is wrong by the same")
	f.board.sim.set_usb(f.board.chips()[0].id, true)
	check(await until(func(): return base.ready_, 5.0), "and knows it at once")
	await need(await until(func(): return look_of("rtk").level == 4.0, 30.0), "the receiver knows its place again")
	await take_transmitter()
	await tap(KEY_F)
	await wait(0.8)
	await tap(KEY_G)
	await tap(KEY_F)
	Engine.time_scale = 2.0
	check(await until(func(): return says().contains("Done"), 90.0), "it still knows its lawn, and mows it: " + ", ".join(says().strip_edges().split("\n", false)).right(80))
	Engine.time_scale = 1.0
	var short := 0
	var all := 0
	for i in lawn.high.size():
		var p := lawn.place(i)
		if p.x > 0.8 and p.x < 2.2 and p.y > -0.6 and p.y < 1.0 and lawn.most[i] > 0.0:
			all += 1
			short += int(lawn.height(i) <= Lawn.MOWN)
	check(short > all * 0.95, "%d of %d pieces of grass are short" % [short, all])


func look() -> void:
	await set_up("greta")
	f.put_down(on_lawn(Vector2(0.1, 1.5)), lawn.global_rotation.y)  # on the path, where the grass hides nothing
	await wait(6.0)
	await from("mower_look_kit", f, Vector3(-0.42, 0.42, -0.62), Vector3(0, 0.0, 0))
	await from("mower_look_side", f, Vector3(0.75, 0.05, 0.1), Vector3(0, -0.02, 0))
	await from("mower_look_board", f, Vector3(0.02, 0.24, 0.10), Vector3(0.0, 0.0, 0.0))
	await from("mower_look_rtk", f, Vector3(0.10, 0.09, 0.02), Vector3(0.02, 0.02, -0.01))
	var alone := Node3D.new()
	main.add_child(alone)
	alone.global_position = on_lawn(Vector2(0, 5.2)) + Vector3(0, 1.4, 0)
	alone.rotation = Vector3(2.2, 0.3, 0)
	MowParts.body(alone)
	await from("mower_look_below", alone, Vector3(0.1, -0.62, 0.2), Vector3.ZERO)
	alone.queue_free()
	await until(func(): return base.ready_, 20.0)
	await from("mower_look_base", base, Vector3(0.35, 0.65, 0.95), Vector3(0, 0.32, 0))
	print("  " + MowParts.words({"kind": "rtk"}, look_of("rtk")))
	check(await until(func(): return look_of("rtk").level == 4.0, 30.0), "it knows its place")
	f.put_down(on_lawn(Vector2(1.6, 2.0)), lawn.global_rotation.y)
	await wait(1.0)
	await take_transmitter()
	await tap(KEY_F)
	await wait(0.6)
	await tap(KEY_G)
	await wait(1.0)
	press(KEY_W)
	await wait(4.0)
	await shot("mower_look_mows")
	press(KEY_W, false)
	await from("mower_look_grass", f, Vector3(-0.8, 0.8, 0.9), Vector3(0, 0, 0.1))
	main.player.put_down()


## A picture of a thing, from a place next to it.
func from(name_: String, what: Node3D, at: Vector3, to: Vector3) -> void:
	var cam := Camera3D.new()
	cam.near = 0.01
	cam.fov = 45
	main.add_child(cam)
	cam.look_at_from_position(what.global_transform * at, what.global_transform * to, Vector3.UP)
	cam.make_current()
	await wait(0.5)
	await shot(name_)
	cam.queue_free()
	main.player.cam.make_current()
