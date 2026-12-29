extends "res://tests/kit.gd"
## The long bench for electronics and the rack for rockets and boards.
##   HH_PART=use    blank boards from the bench, its lamp, things in and out of the rack, moving and saving both
##   HH_PART=look   pictures


func steps() -> void:
	main.bank.money = 2000.0
	await call(OS.get_environment("HH_PART") if OS.get_environment("HH_PART") else "use")


func stand(at: Vector3, look := Vector3.INF) -> void:
	main.player.global_position = Vector3(at.x, 0.02, at.z)
	main.player.velocity = Vector3.ZERO
	if look.is_finite():
		face(look)
	await wait(0.2)


func use() -> void:
	# The piles in the garage still work.
	var pile := World.BENCH_AT + Vector3(0.52, World.BENCH_TOP + 0.015, 0.12)
	await stand(Vector3(0.3, 0, -1.6), pile)
	check(main._prompt.text == "blank protoboards:   F  take one", "in the garage: " + main._prompt.text)
	await tap(KEY_F)
	check(main.player.held is ProtoBoard and main.boards.size() == 2, "F takes one")
	await tap(KEY_F)
	check(main.player.held == null and main.boards.size() == 1, "and puts it back")

	var b: LongBench = main.add_furniture("bench_long")
	b.put_down(Vector3(6, 0, 12), 0.0)
	pile = b.to_global(LongBench.PILES + Vector3(0.71, 0.015, 0.13))
	await stand(b.to_global(Vector3(0.7, 0, 1.0)), pile)
	check(main._prompt.text == "blank large protoboards:   F  take one", "at the new bench: " + main._prompt.text)
	await tap(KEY_F)
	var board: ProtoBoard = main.player.held
	await need(board != null and board.which == "full", "F takes a large one")
	face(b.to_global(Vector3(0.0, 0.92, 0.2)))
	await wait(0.3)
	await tap(KEY_E)
	check(main.player.held == null and absf(board.global_position.y - 0.92) < 0.02, "E lays it on the mat")
	await stand(b.to_global(Vector3(0.2, 0, 1.1)), b.to_global(Vector3(0.95, 0.5, 0.35)))
	check(main._prompt.text.contains("F  switch the lamp on"), main._prompt.text)
	await tap(KEY_F)
	check(b.lit and b._light.visible, "its lamp")

	var r: Rack = main.add_furniture("rack")
	r.put_down(Vector3(2.8, 0, 12), 0.0)
	var rocket: RocketNode = main.rocket
	main.player.pick_up(rocket)
	await stand(r.to_global(Vector3(-0.4, 0, 1.4)), r.to_global(Vector3(-0.6, 0.9, -0.2)))
	check(main._prompt.text == "E  put the %s in the rack" % rocket.title, main._prompt.text)
	await tap(KEY_E)
	check(main.player.held == null and r.to_local(rocket.global_position).x < 0 and absf(r.to_local(rocket.global_position).y - Rack.FLOOR - rocket.stand) < 0.01, "it stands in the rack: %s" % r.to_local(rocket.global_position).snappedf(0.01))
	for i in 4:
		var more: RocketNode = main.add_rocket()
		main.player.pick_up(more)
		await wait(0.1)
		await tap(KEY_E)
	check(main.rockets.filter(func(x): return not x.held and r.to_local(x.global_position).length() < 1.5).size() == 4 and main.player.held is RocketNode and main._toast.text.contains("no free place"), "four fit, and the fifth stays in your hands")
	main.player.put_down(Vector3(9, 0, 16))
	main.player.pick_up(board)
	await stand(r.to_global(Vector3(0.6, 0, 1.3)), r.to_global(Vector3(0.68, 1.12, 0)))
	await tap(KEY_E)
	var place := r.to_local(board.global_position)
	check(main.player.held == null and absf(place.x - 0.68) < 0.01 and absf(place.y - 1.125) < 0.01, "a board goes where one looks: %s" % place.snappedf(0.01))
	check(board.global_basis.y.dot(r.global_basis.z) > 0.5, "tilted towards you")
	await stand(r.to_global(Vector3(0.6, 0, 1.0)), board.global_position)
	check(main.player.target == board, "it can be looked at")
	await tap(KEY_F)
	check(main.mode == "bench", "F works on it")
	await tap(KEY_ESCAPE)
	await tap(KEY_E)
	check(main.player.held == board, "E takes it out")
	await tap(KEY_E)
	check(main.player.held == null and board.global_position.distance_to(r.to_global(place)) < 0.6, "and in again")
	place = r.to_local(board.global_position)

	# Both are moved with everything on them.
	main.player.pick_up(b)
	check(b._blanks.all(func(u): return u.collision_layer == 0), "the bench in your hands")
	await stand(Vector3(-6, 0, 16.5), Vector3(-6, 0, 13))
	await wait(0.4)
	check(b.trouble == "", "there is room for it (%s)" % b.trouble)
	await tap(KEY_E)
	check(main.player.held == null and b._blanks.all(func(u): return u.collision_layer == 3), "and down again")
	main.player.pick_up(r)
	r.put_down(Vector3(5, 0, 8), PI / 2)
	main.player.held = null
	check(r.to_local(board.global_position).distance_to(place) < 0.01 and r.to_local(rocket.global_position).y > 0.1, "the rack takes along what is in it")
	main.save()
	var again := await garage()
	var r2: Rack = again.furniture.filter(func(f): return f is Rack)[0]
	var b2: LongBench = again.furniture.filter(func(f): return f is LongBench)[0]
	check(b2.lit and again.rockets.filter(func(x): return r2.to_local(x.global_position).length() < 1.6).size() == 4, "all there after loading, and the lamp is on")
	check(again.boards.any(func(x): return x.global_transform.is_equal_approx(board.global_transform)), "the board still leans in the rack")
	await gone(again)


func look() -> void:
	main._toast.visible = false
	var s: Shed = main.add_furniture("shed")
	s.put_down(Vector3(-7.4, 0, 1.0), 0.0)
	s.swing()
	s.shine(true)
	var b: LongBench = main.add_furniture("bench_long")
	b.put_down(s.to_global(Vector3(-0.35, 0, -1.7)), 0.0)
	b.shine(true)
	var r: Rack = main.add_furniture("rack")
	r.put_down(s.to_global(Vector3(1.45, 0, 0.3)), -PI / 2)
	var plans := ["bottle_2", "tube_41", "bottle_15"]
	for i in 3:
		var x: RocketNode = main.add_rocket() if i else main.rocket
		x.put_down(r.places(x)[0].origin - Vector3(0, x.stand, 0), 0.0)
	for k in ["Weather station", "Blink", "Thermostat", "Night light"]:
		if Builds.LIST.has(k):
			var x: ProtoBoard = main.add_board("half")
			x.global_transform = r.places(x)[0]
	await wait(1.8)
	await stand(s.to_global(Vector3(0.4, 0, 1.7)), s.to_global(Vector3(-0.3, 0.9, -1.8)))
	await shot("benches_1")
	await stand(s.to_global(Vector3(-1.1, 0, 0.3)), s.to_global(Vector3(1.6, 1.0, 0.3)))
	await shot("benches_2")
