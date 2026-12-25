extends "res://tests/kit.gd"
## The rocket workbench: buying and building, liquids, bottles, stages and motors, the club, and the
## flights that come of it. HH_PART picks at_bench, bottles, stages, nozzles, motors or roofs.

var bank: Bank
var bench: RocketBench
var panel: RocketPanel


func steps() -> void:
	bank = main.bank
	panel = main._panel
	bench = main.add_furniture("bench_rocket")
	bench.put_down(Vector3(1.6, 0.0, 7.0), 0.0)
	main.rocket.put_down(Vector3(2.9, 0.02, 7.5), 0.0)
	await frames(4)
	var part := OS.get_environment("HH_PART")
	for p in ["at_bench", "bottles", "stages", "nozzles", "motors", "roofs"]:
		if part in ["", p]:
			print("  -- " + p)
			await call(p)


func stand(at: Vector3) -> void:
	main.player.global_position = at + Vector3(0, 0.02, 1.35)
	face(at + Vector3(0, 0.9, 0))


func at_bench() -> void:
	bank.free_parts = false
	var r: RocketNode = main.rocket
	stand(bench.global_position)
	await frames(4)
	check(main.player.target == bench and main._prompt.text.contains("build a rocket"), "the bench says what it is for: " + main._prompt.text)
	await tap(KEY_F)
	check(main.mode == "rocket" and panel.bench == bench and panel.rocket == r, "F puts the rocket nearby on its peg")
	check(r.global_position.distance_to(bench.peg()) < 0.01, "it stands on the peg")
	await shot("rocketry_1_bench")
	# Only what is in the drawers can be fitted.
	check(button(panel, "0.5 l (0)") != null and button(panel, "0.5 l (0)").disabled, "a bottle that isn't there can't be picked")
	bank.give("bottle_05", 2)
	bank.give("coupler")
	bank.give("soap", 60)
	panel._fill()
	await frames(2)
	button(panel, "0.5 l (2)").pressed.emit()
	check(r.design.stages[0].body == "bottle_05" and bank.count("bottle_05") == 1, "a small bottle goes in and leaves the drawers")
	await frames(2)
	button(panel, "2 l").pressed.emit()
	check(r.design.stages[0].body == "bottle_2" and bank.count("bottle_05") == 2, "and goes back into them")
	await frames(2)
	button(panel, "Add one on top").pressed.emit()
	check(r.design.stages.size() == 2 and bank.count("coupler") == 0 and bank.count("bottle_05") == 1, "a second stage takes a coupler")
	check(absf(r.full_length() - 0.73) < 0.001, "it is %.2f m long" % r.full_length())
	await frames(2)
	panel._name.text = "My first"
	button(panel, "Save this one").pressed.emit()
	await frames(2)
	button(panel, "Remove").pressed.emit()
	check(r.design.stages.size() == 1 and bank.count("coupler") == 1, "taking it off gives the coupler back")
	panel._chosen = "My first"
	panel._fill()
	await frames(2)
	button(panel, "Build it").pressed.emit()
	check(r.design.stages.size() == 2, "the saved design builds it again")
	r.fill(0.7)
	r.fill(0.15, 1)
	panel._fill()
	print("  " + panel._facts.text)
	print("  " + panel._verdict.text)
	print("  " + panel._forecast.text)
	await shot("rocketry_2_two_stages")
	# Something ready-made that needs shopping.
	panel._chosen = "First motor"
	panel._fill()
	await frames(2)
	check(button(panel, "Build it").disabled and button(panel, "Put it in the basket") == null, "motors aren't for sale without a badge")
	var out := panel.missing(Rocketry.ready_made("Soft foam"))
	check(out.is_empty(), "foam needs nothing more")
	bank.take("soap", 60)
	out = panel.missing(Rocketry.ready_made("Soft foam"))
	check(out == {"soap": 5}, "without soap it says so: " + Goods.amounts(out))
	panel._chosen = "Soft foam"
	panel._fill()
	await frames(2)
	button(panel, "Put it in the basket").pressed.emit()
	check(bank.basket == {"soap": 1}, "and one pack goes into the basket")
	bank.basket = {}
	# Every ready-made design is sound.
	for k in Rocketry.READY:
		var d := Rocketry.ready_made(k)
		d.pressure = 5.0 if k != "High pressure" else 15.0
		if k == "No pump needed":
			d.pressure = 0.0
		var f := RocketSim.forecast(Rocketry.flight(d, 0.0))
		var worst: float = Array(f.stability).min()
		var bars := []
		for i in d.stages.size():
			if not Rocketry.is_tube(d.stages[i]):
				bars.append(d.pressure + Rocketry.fizz(d.stages[i], 1e3))
				if bars[-1] > Rocketry.BODIES[d.stages[i].body].bar:
					worst = -9.0
		check(worst > 1.0 and f.height > 20.0 and f.eject < 30.0, "%s: %.0f m, %.0f m/s, %.0f g, stability %.2f, charge at %.0f m/s, leaves the guide at %.0f m/s, lands at %.1f m/s%s" % [
			k, f.height, f.speed, f.peak_g, worst, f.eject, f.exit, f.landing, ", %.1f bar" % bars.max() if bars else ""])
	# A second rocket, saved and loaded with the first.
	button(panel, "Start another rocket").pressed.emit()
	check(main.rockets.size() == 2 and panel.rocket != r and r.global_position.distance_to(bench.peg()) > 0.1, "a second rocket stands on the peg, the first beside it")
	await shot("rocketry_3_two_rockets")
	panel.close()
	await frames(2)
	var b: ProtoBoard = main.boards[0]
	main.player.held = null
	main.player.pick_up(b)
	main.load_board(r)
	check(r.board == b, "the first rocket carries the board")
	panel.close()
	main.spent.append(SpentStage.new(Rocketry.new_stage("bottle_15")))
	main.add_child(main.spent[0])
	main.spent[0].global_position = Vector3(4, 0.1, 9)
	main.save()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file()))
	check(d.more_rockets.size() == 1 and d.spent.size() == 1 and d.bank.designs.has("My first"), "the save has both rockets, the spent stage and the design")
	var again: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await frames(5)
	var both: Array = again.rockets.map(func(o): return o.design.stages.size())
	both.sort()
	check(both == [1, 2] and again.rockets.any(func(o): return o.board != null and o.design.stages.size() == 2), "loaded again: %s stages, with the board in the taller one" % [both])
	check(again.spent.size() == 1 and again.spent[0].stage.body == "bottle_15", "and the spent stage in the grass")
	for o in again.boards:
		o.sim.close()
	again.queue_free()
	await frames(3)
	main.pack_up(main.spent[0])
	check(bank.count("bottle_15") == 1 and bank.count("coupler") == 1, "packing it up gives back the bottle and the coupler: " + main._toast.text)
	r.take_board(main).put_down(Vector3(0.0, 0.93, -2.4), 0.0)
	main.open_workshop(bench)
	main.scrap_rocket(panel.rocket, bench)
	check(main.rockets.size() == 1 and main.rocket == r and main.mode == "walk", "a rocket can be taken apart again")


## Builds a design on the first rocket and stands it on the pad.
func ready_to_go(design: Dictionary) -> RocketNode:
	var r: RocketNode = main.rocket
	r.freeze = true
	r.design = Rocketry.read(design)
	r.restyle()
	if main.player.held:
		main.player.held = null
	main.player.pick_up(r)
	main.player.put_down(World.PAD_AT)
	await frames(3)
	return r


## Waits for the landing, and tells of the flight.
func fly(most := 60.0) -> Dictionary:
	var r: RocketNode = main.rocket
	var kinds := {}
	await until(func():
		kinds[r.sim.phase()] = true
		return not r.flying or r.sim.phase() == "coast" and r.sim.stage_count() == 1, 20.0)
	Engine.time_scale = 6.0  # coming down takes long
	await until(func():
		if r.flying:
			kinds[r.sim.phase()] = true
		return not r.flying, most)
	Engine.time_scale = 1.0
	var f := r.last_flight.duplicate()
	f.phases = kinds.keys()
	print("  %s: %.1f m after %.1f s, %.0f g, landed at %.1f m/s, chute %s, went through %s; %s" % [
		Rocketry.describe(r.plan), f.get("height", 0.0), f.get("time", 0.0), f.get("peak_g", 0.0), f.get("speed", 0.0), f.get("chute"), f.phases, main._toast.text])
	return f


func bottles() -> void:
	bank.free_parts = true
	# Vinegar and soda pump by themselves.
	var r := await ready_to_go({"stages": [{"body": "bottle_2", "liquid": "vinegar", "fill": 0.8}]})
	main.launch()
	check(not r.flying and main._toast.text.contains("fizz"), "too early: " + main._toast.text)
	var was := r.gauge()
	check(await until(func(): return r.gauge() > 4.0, 40.0), "it makes its own pressure: %.1f, then %.1f bar" % [was, r.gauge()])
	await frames(2)
	check(main._gauge.text == "%.1f bar" % r.gauge(), "the gauge shows it: " + main._gauge.text)
	await shot("rocketry_4_fizz")
	main.launch()
	check(r.flying, "and flies on that")
	await wait(0.05)
	await shot("rocketry_5_launch")
	var f := await fly()
	check(f.height > 25.0 and f.stages == 1, "it went up")
	# Too much of it bursts the bottle; a thin one bursts early at the pump.
	r = await ready_to_go({"stages": [{"body": "bottle_1", "liquid": "vinegar", "fill": 0.7}]})
	bank.free_parts = false
	check(await until(func(): return r.design.stages[0].body == "bottle_2", 40.0), "too much fizz: " + main._toast.text)
	bank.give("bottle_1", 1)
	r = await ready_to_go({"stages": [{"body": "bottle_1", "fill": 0.3}]})
	for i in 40:
		main.pump()
		if main._toast.text.contains("burst"):
			break
	check(r.design.pressure == 0.0 and r.design.stages[0].body == "bottle_1" and bank.count("bottle_1") == 0 and main._toast.text.contains("5.4 bar"), "the pump bursts a thin bottle, and the spare goes on: " + main._toast.text)
	# Liquids are used up.
	bank.give("syrup", 30)
	r = await ready_to_go({"stages": [{"body": "bottle_2", "liquid": "syrup", "fill": 0.6}], "nose_cone": false})
	for i in 20:
		main.pump()
	main.launch()
	check(bank.count("syrup") == 24, "the syrup is used up: %.1f l left" % (bank.count("syrup") / 10.0))
	await fly()


func stages() -> void:
	bank.free_parts = false
	bank.badges = 0
	bank.flights = []
	bank.stock.coupler = 0
	bank.stock.erase("bottle_05")
	var was := bank.money
	var r := await ready_to_go({"stages": [{"body": "bottle_2", "fill": 0.7, "fin_size": 1.3}, {"body": "bottle_05", "fill": 0.15, "color": 1}], "chute": "chute_bag"})
	for i in 35:
		main.pump()
	check(absf(r.pressure_in(0) - 7.0) < 0.01 and absf(r.pressure_in(1) - 7.0) < 0.01, "the pump fills both bottles: %.1f bar" % r.gauge())
	main.player.global_position = World.PAD_AT + Vector3(1.7, 0.02, 1.7)
	face(World.PAD_AT + Vector3(0, 0.6, 0))
	await shot("rocketry_6_stack")
	face(World.PAD_AT + Vector3(0, 6.0, 0))
	main.launch()
	check(await until(func(): return main.spent.size() == 1, 5.0), "the lower stage lets go")
	var old: SpentStage = main.spent[0]
	check(r.design.stages.size() == 1 and r.design.stages[0].body == "bottle_05", "the small bottle flies on")
	await shot("rocketry_7_apart")
	await until(func(): return r.sim.velocity().y < 0.0 or not r.flying, 20.0)
	r.sim.deploy()
	var f := await fly()
	check(f.height > 60.0 and f.stages == 2, "two stages reach %.0f m" % f.height)
	check(await until(func(): return old.sim == null, 30.0), "the lower stage came down too, %.0f m from the pad" % old.global_position.distance_to(World.PAD_AT))
	check(bank.badges == 1 and bank.money > was + 24.9 and main._toast.text.contains("Bottle badge"), "the club hands out its first badge: " + main._toast.text)
	check(r.plan.stages.size() == 2, "the bench remembers the whole rocket")
	var at := old.global_position
	while true:  # until it has rolled out
		await wait(0.4)
		if old.global_position.distance_to(at) < 0.002:
			break
		at = old.global_position
	main.player.global_position = at + Vector3(0.0, 0.0, 1.1)
	await wait(0.3)
	face(old.to_global(Vector3(0, Rocketry.BODIES[old.stage.body].length / 2, 0)))  # it lies on its side
	await frames(3)
	var seen: Object = main.player._ray(3).get("collider")
	check(main._prompt.text.contains("pack it up"), "it can be packed up: %s" % (main._prompt.text if main._prompt.text else "%s at %s, from %s, sees %s" % [old.global_position, old.global_rotation_degrees, main.player.global_position, seen.get_parent().name + "/" + seen.name if seen else "nothing"]))
	await tap(KEY_F)
	check(main.spent.is_empty() and bank.count("coupler") == 1, "its coupler is back: " + main._toast.text)


func nozzles() -> void:
	bank.free_parts = false
	bank.give("bottle_15", 2)
	bank.give("coupler", 2)
	var r: RocketNode = main.rocket
	stand(bench.global_position)
	await frames(4)
	await tap(KEY_F)
	for i in 2:
		button(panel, "Add one on top").pressed.emit()
		await frames(2)
		button(panel, "1.5 l (%d)" % (2 - i)).pressed.emit()
		await frames(2)
	var fills := [0.8, 0.5, 0.4]
	var longest := {}
	for hole in ["Open neck", "9 mm", "7 mm"]:
		for i in 3:
			r.design.stages[i].fill = fills[i]
			panel._at = i
			panel._fill()
			await frames(1)
			button(panel, hole).pressed.emit()
			await frames(1)
		panel._bar = 9.0
		panel._at = 0
		panel._fill()
		longest[hole] = r.check(9.0).pushes[0]
		print("  %s: %s %s" % [hole, panel._push.text, panel._forecast.text])
		check(panel._push.visible and panel._push.text.begins_with("Pushes for %.2f s at 9.0 bar" % longest[hole]), "the bench says how long it pushes")
	check(r.design.stages.all(func(s): return s.nozzle == "cap_7") and longest["9 mm"] > longest["Open neck"] * 4.5 and longest["7 mm"] > longest["9 mm"] * 1.4, "a cap with a hole goes on every bottle, for nothing")
	await frames(2)
	await shot("rocketry_c_nozzles")
	main.save()
	var kept: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file()))
	check(Rocketry.read(kept.rocket).stages.all(func(s): return s.nozzle == "cap_7"), "the save keeps them")
	check(Rocketry.read({"stages": [{"body": "bottle_2", "fill": 0.6}]}).stages[0].nozzle == "" and Rocketry.read({"stages": [{"body": "bottle_2", "nozzle": "cap_99"}]}).stages[0].nozzle == "", "a bottle from an older save has an open neck")
	panel.close()
	await frames(2)
	# Flown: spray and noise last as long as the push, stage by stage.
	r = await ready_to_go({"stages": [{"body": "bottle_2", "fill": 0.8, "nozzle": "cap_9", "fin_size": 1.3}, {"body": "bottle_15", "fill": 0.5, "nozzle": "cap_9", "fins": 4, "color": 1}, {"body": "bottle_15", "fill": 0.4, "nozzle": "cap_9", "color": 2}], "chute": "chute_100"})
	for i in 45:
		main.pump()
	main.player.global_position = World.PAD_AT + Vector3(2.2, 0.02, 2.2)
	face(World.PAD_AT + Vector3(0, 0.45, 0))
	await shot("rocketry_c_caps")
	main.player.global_position = World.PAD_AT + Vector3(5.0, 0.02, 9.0)
	face(World.PAD_AT + Vector3(0, 4.0, 0))
	var says: Array = r.check().pushes
	main.launch()
	var seen := [0.0, 0.0, 0.0]
	var heard := [0.0, 0.0, 0.0]
	var levels := []
	var tick := 1.0 / Engine.physics_ticks_per_second
	var watch := func():  # every step, also while a picture is taken
		var i := 3 - r.sim.stage_count()
		if r.flying and r.sim.phase() in ["water", "air"]:
			seen[i] += tick
			if r._spray.emitting and r._roar and r._roar.playing:
				heard[i] += tick
				if i == 0:
					levels.append(r._roar.volume_db)
	physics_frame.connect(watch)
	var shots := 0
	while r.flying and not (r.sim.phase() == "coast" and r.sim.stage_count() == 1):
		await physics_frame
		if shots < 4 and r.sim.flight_time() > [0.15, 0.45, 0.9, 1.35][shots]:
			shots += 1
			face(r.global_position)
			await shot("rocketry_c_push_%d" % shots)
	physics_frame.disconnect(watch)
	for i in 3:
		check(absf(seen[i] - says[i]) < 0.06 and heard[i] > seen[i] - 0.04, "stage %d pushes for %.2f s, as the bench says (%.2f), and is heard and seen for %.2f" % [i + 1, seen[i], says[i], heard[i]])
	check(levels[0] > levels[-1] + 10.0 and levels[0] <= RocketNode.JET + 0.1, "the hiss dies down with the pressure, from %.0f to %.0f dB" % [levels[0], levels[-1]])
	await physics_frame
	check(r._roar == null and not r._spray.emitting, "then it is quiet")
	var f := await fly()
	check(f.height > 80.0 and f.stages == 3 and f.peak_g < 60.0, "three stages reach %.0f m with %.0f g" % [f.height, f.peak_g])
	check(bank.flights[-1].name.contains("9 mm nozzle"), "the club's log tells it from an open neck: " + bank.flights[-1].name)


## Whatever comes down on a house slides off to where somebody can fetch it.
func roofs() -> void:
	bank.free_parts = true
	Game.wind = Vector3.ZERO
	var r := await ready_to_go({"stages": [{"body": "bottle_05", "liquid": "water", "fill": 0.1}]})
	r.design.pressure = 0.6
	var places := {
		"the garage's left": Vector3(-1.5, 6, 0), "the garage's right": Vector3(1.8, 6, -1.0), "the gutter's far end": Vector3(2.8, 6.5, -3.2),
		"the house's front": Vector3(7.4, 9, 0.7), "the house's back": Vector3(6.0, 9, -2.6), "the house's ridge": Vector3(9.0, 10, -0.98),
		"a neighbour": Vector3(-26, 11, -12), "another neighbour": Vector3(28, 11, -16),
	}
	# Stages first, all at once, and then a rocket.
	var fallen := {}
	for p in places:
		var s := SpentStage.new(r.design.stages[0])
		main.add_child(s)
		main._dropped(s)
		var sim := RocketSim.new()
		sim.setup(r.flight_design(), places[p], Quaternion.from_euler(Vector3(0.01, 0, 0.01)), Vector3.ZERO, 7)
		sim.launch()
		s.fly(sim)
		fallen[p] = s
	var touched := {}  # where each of them came down
	await until(func():
		for p in fallen:
			if fallen[p].sim == null and not touched.has(p):
				touched[p] = fallen[p].global_position
		return touched.size() == fallen.size(), 20.0)
	main.player.global_position = Vector3(3.0, 0.0, 15.0)
	face(Vector3(4.5, 4.0, 0.0))
	await shot("rocketry_roofs")
	await until(func(): return fallen.values().all(func(s): return s.global_position.y < 0.4), 25.0)
	await wait(1.0)
	for p in fallen:
		var at: Vector3 = fallen[p].global_position
		check(touched.has(p) and touched[p].y > 2.8 and at.y < 0.4 and not World.HOUSE.has_point(at), "%s: from the roof at %s down to %s" % [p, touched.get(p, Vector3.ZERO).snappedf(0.1), at.snappedf(0.1)])
	r.global_position = Vector3(7.4, 9.0, 0.7)
	r.on_pad = true
	r.launch()
	check(await until(func(): return not r.flying, 20.0) and r.global_position.y > 4.5, "a rocket comes down on the house, at %s" % r.global_position.snappedf(0.1))
	await wait(6.0)
	check(r.global_position.y < 0.4 and not World.HOUSE.has_point(r.global_position), "and lies at %s" % r.global_position.snappedf(0.1))
	# What fell through the roof with an older version.
	check(main._in_reach(Transform3D(Basis(), Vector3(7.4, 0, 0.7))).origin.distance_to(World.DOOR_AT) < 2.0, "what lay in the house turns up at the door")


func motors() -> void:
	bank.free_parts = false
	bank.badges = 1
	bank.flights = []
	bank.stock.erase("launch_kit")
	var r := await ready_to_go({"stages": [{"body": "tube_25", "fins": 3}], "chute": "chute_35"})
	main.launch()
	check(not r.flying and main._toast.text.contains("no motor"), main._toast.text)
	r = await ready_to_go({"stages": [{"body": "tube_25", "fins": 3, "motor": "motor_c6", "delay": 5}], "chute": "streamer"})
	main.launch()
	check(not r.flying and main._toast.text.contains("launch rail"), main._toast.text)
	main.pump()
	check(main._toast.text.contains("needs no air"), main._toast.text)
	bank.give("launch_kit")
	await frames(2)
	check(main.world._rail.visible and not main.world._tube.visible, "the rail stands on the pad")
	main.player.global_position = World.PAD_AT + Vector3(1.6, 0.02, 1.6)
	face(World.PAD_AT + Vector3(0, 0.6, 0))
	await shot("rocketry_8_rail")
	main.player.global_position = World.PAD_AT + Vector3(3.5, 0.02, 6.0)
	face(World.PAD_AT + Vector3(0, 5.0, 0))
	main.launch()
	await until(func(): return r.sim.flight_time() > 0.3, 5.0)
	check(r._flame.visible and r._smoke.mesh != null, "fire and smoke")
	await shot("rocketry_9_motor")
	var f := await fly()
	check(f.height > 200.0 and f.chute and f.speed < 9.0, "a C6 takes it to %.0f m, and its charge opens the parachute" % f.height)
	check(bank.badges == 2, "the motor badge: " + main._toast.text)
	check(r.design.stages[0].motor == "" and bank.flights.size() == 1, "the motor is spent, and the flight is in the log")
	# One motor lights another. The stage below is found again.
	r = await ready_to_go(Rocketry.READY["Motor on motor"].design)
	main.launch()
	await until(func(): return main.spent.size() == 1, 5.0)
	await shot("rocketry_9_second")
	f = await fly()
	check(f.height > 300.0 and f.motors.size() == 2 and f.stages == 2, "two motors reach %.0f m" % f.height)
	check(bank.badges == 3, "the last badge: " + main._toast.text)
	# Far too heavy.
	r = await ready_to_go({"stages": [{"body": "bottle_long", "motor": "", "fill": 3.0}]})
	for i in 5:
		main.pump()
	main.launch()
	f = await fly(20.0)
	check(not r.flying and main._toast.text.contains("didn't lift") or f.height < 3.0, "a bottle full to the brim hardly moves: " + main._toast.text)
	# The club's page and the shop's shelf.
	main.open_laptop(main.laptop)
	main.laptop.desk.show_app("Browser")
	main.laptop.desk.browser.go("http://rocketclub/")
	await frames(6)
	await shot("rocketry_a_club")
	main.laptop.desk.browser.go("http://partsbin/")
	for s in ["Rocket parts", "Rocket liquids", "Rocket motors"]:
		main.laptop.desk.browser._sites["partsbin"].show_shelf(s)
		await wait(2.5 if DisplayServer.get_name() != "headless" else 0.1)
		await shot("rocketry_b_" + s.validate_node_name().replace(" ", "_"))
	main.close_laptop()
