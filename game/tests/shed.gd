extends "res://tests/kit.gd"
## The shed in the yard, as a player uses it.
##   HH_PART=build  buy it, look for a place, put it up, go in through the door, switch the light on, take it down
##   HH_PART=work   machines in it: warmth, noise, the meter, the printer, the network, the scooter's plug
##   HH_PART=fan    a thermostat with a real sketch runs the fan in its wall
##   HH_PART=keep   saving and loading, with the door open, in the hands, and a garage from before there were sheds
##   HH_PART=look   pictures

const SPOT := Vector3(-7.6, 0, -1.0)


func steps() -> void:
	main.bank.money = 2000.0
	await call(OS.get_environment("HH_PART") if OS.get_environment("HH_PART") else "build")


func stand(at: Vector3, look := Vector3.INF) -> void:
	main.player.global_position = Vector3(at.x, 0.02, at.z)
	main.player.velocity = Vector3.ZERO
	if look.is_finite():
		face(look)


## A shed that stands, with its door to the south.
func shed(at := SPOT, yaw := 0.0) -> Shed:
	var s: Shed = main.add_furniture("shed")
	s.put_down(at, yaw)
	return s


func printing() -> Printing:
	return main.addons.filter(func(a): return a is Printing)[0]


## Walks with the keys, not by magic: `seconds` ahead in the direction one looks.
func ahead(seconds: float) -> void:
	press(KEY_W)
	await wait(seconds)
	press(KEY_W, false)
	await wait(0.2)


func build() -> void:
	main.bank.put_in_basket("shed")
	check(main.bank.order(), "ordered a shed, %s left" % Bank.dollars(main.bank.money))
	main.bank.orders[0].left = 0.1
	await until(func(): return main.parcels.size() == 1, 3)
	var pack: Parcel = main.parcels[0]
	stand(pack.global_position + Vector3(0.1, 0, 1.7), pack.global_position)
	await frames(6)
	await tap(KEY_F)
	var s: Shed = main.player.held
	await need(s != null, "the flat pack opens, and the shed is in your hands")
	await wait(0.5)
	check(s.trouble.contains("front door"), "at the front door: " + main._prompt.text)
	stand(Vector3(0, 0, 9), Vector3(0, 0, 14))
	await wait(0.4)
	check(s.trouble.contains("drive"), "on the drive: " + s.trouble)
	stand(Vector3(0, 0, 14.5), Vector3(0, 0, 21))
	await wait(0.4)
	check(s.trouble.contains("yard"), "out in the field: " + s.trouble)
	stand(Vector3(-7.6, 0, 6.5), Vector3(-7.6, 0, 1.5))
	await wait(0.6)
	check(s.trouble == "", "in the yard there is room (%s) %s" % [s.trouble, s.goal.origin.snappedf(0.1)])
	check(main._prompt.text.contains("E  put the garden shed here") and main._prompt.text.contains("F  pack it up"), main._prompt.text)
	await shot("shed_1_preview")
	var chair: Furniture = main.add_furniture("chair_camp")
	chair.put_down(s.goal.origin + Vector3(0.6, 0, 0.8), 0.0)
	await wait(0.3)
	check(s.trouble == "The camping chair is in the way.", s.trouble)
	await tap(KEY_E)
	check(main.player.held == s, "E doesn't put it there")
	chair.put_down(Vector3(6, 0, 12), 0.0)
	await wait(0.3)
	var yaw := s.goal.basis.get_euler().y
	await tap(KEY_R)
	await wait(0.2)
	check(absf(absf(wrapf(s.goal.basis.get_euler().y - yaw, -PI, PI)) - PI / 2) < 0.01, "R turns it by a quarter")
	for i in 3:
		await tap(KEY_R)
	await wait(0.4)
	check(absf(wrapf(s.goal.basis.get_euler().y - yaw, -PI, PI)) < 0.01 and s.trouble == "", "four times, and the door is in front again")
	# Packed up and out again.
	await tap(KEY_F)
	await wait(0.2)
	check(main.player.held is Parcel and not main.furniture.any(func(f): return f is Shed), "F packs it up: " + main._toast.text)
	await tap(KEY_F)
	await wait(0.6)
	s = main.player.held
	await need(s != null and s.trouble == "", "and it comes out again")
	await tap(KEY_E)
	await need(main.player.held == null and s.standing, "E puts it up")
	await wait(1.6)
	check(["floor", "walls", "roof", "rest"].all(func(n): return s.find_child(n, true, false).visible), "all of it is there")
	check(s._line != null and Game.rooms.size() == 2 and Network.walls.any(func(w): return w[1] == Shed.WOOD_TAKES), "with a power line, a room and walls")
	await shot("shed_2_stands")

	# In through the door, and only there.
	stand(s.to_global(Vector3(0, 0, 4.0)), s.to_global(Vector3(0, 1.1, 0)))
	await wait(0.2)
	await ahead(1.6)
	check(s.to_local(main.player.global_position).z > Shed.DEEP / 2, "a shut door is solid")
	face(s.to_global(Vector3(-0.2, 1.1, Shed.DEEP / 2)))
	await wait(0.2)
	check(main._prompt.text == "shed door:   F  open it", main._prompt.text)
	await tap(KEY_F)
	await wait(1.0)
	check(s.open, "F opens it")
	await shot("shed_3_door")
	stand(s.to_global(Vector3(0, 0, 4.0)), s.to_global(Vector3(0, 1.1, 0)))
	await ahead(1.7)
	var inside: Vector3 = s.to_local(main.player.global_position)
	check(s.has_point(main.player.global_position + Vector3(0, 1, 0)) and inside.z < 1.0, "one walks in: %s" % inside.snappedf(0.01))
	for way in [Vector3(9, 1.6, 0), Vector3(-9, 1.6, 0.3), Vector3(0, 1.6, -9)]:
		stand(s.global_position)
		face(s.to_global(way))
		await ahead(1.4)
		check(s.has_point(main.player.global_position + Vector3(0, 1, 0)), "walls and window hold: %s" % s.to_local(main.player.global_position).snappedf(0.01))
	# The light.
	stand(s.to_global(Vector3(0.7, 0, 0.8)), s.to_global(Vector3(Shed.DOOR / 2 + 0.2, 1.15, Shed.DEEP / 2 - 0.1)))
	await wait(0.2)
	check(main._prompt.text == "light switch:   F  switch the light on", main._prompt.text)
	var dark := Game.light(s.to_global(Vector3(0, 1, -1.5)))
	await tap(KEY_F)
	await wait(0.2)
	check(s.lit and s._lamp.visible and Game.light(s.to_global(Vector3(0, 1, -1.5))) > dark + 200.0, "the lamp, and what a light sensor makes of it: %.0f to %.0f lux" % [dark, Game.light(s.to_global(Vector3(0, 1, -1.5)))])
	check(not Game.open_sky(s.to_global(Vector3(0, 1, 0))) and Game.open_sky(s.to_global(Vector3(0, 1, 3.5))), "no GPS in there")

	# A table in it, used as in the garage.
	var t: Furniture = main.add_furniture("bench_steel")
	main.player.pick_up(t)
	stand(s.to_global(Vector3(0, 0, 0.9)), s.to_global(Vector3(0, 0.2, -2.0)))
	await wait(0.6)
	check(t.trouble == "", "a workbench fits at the back (%s)" % t.trouble)
	await tap(KEY_E)
	check(main.player.held == null and absf(t.global_position.y) < 0.03, "and stands there: %s" % s.to_local(t.global_position).snappedf(0.01))
	var b: ProtoBoard = main.boards[0]
	main.player.pick_up(b)
	stand(s.to_global(Vector3(0, 0, 0.0)), t.to_global(Vector3(0, 0.92, 0.1)))
	await wait(0.4)
	await tap(KEY_E)
	check(absf(b.global_position.y - 0.92) < 0.02, "a board on the bench")
	await wait(0.2)
	face(b.global_position)
	await wait(0.2)
	await tap(KEY_F)
	check(main.mode == "bench", "F solders there")
	await tap(KEY_ESCAPE)
	await shot("shed_4_inside")

	# Taking it down.
	stand(s.to_global(Vector3(1.3, 0, 3.6)), s.to_global(Vector3(Shed.DOOR / 2 + 0.52, 1.55, Shed.DEEP / 2)))
	await wait(0.2)
	check(main._prompt.text.begins_with("garden shed:   F  take it down"), main._prompt.text)
	await tap(KEY_F)
	check(main.player.held == null and main._toast.text.contains("isn't empty"), main._toast.text)
	b.put_down(Vector3(0, 0.02, 12), 0.0)
	t.put_down(Vector3(5, 0, 14), 0.0)
	await wait(0.2)
	await tap(KEY_F)
	check(main.player.held == s and not s.standing and Game.rooms.size() == 1 and not Network.walls.any(func(w): return w[1] == Shed.WOOD_TAKES), "empty, it comes down, and nothing of it stays")
	stand(Vector3(-7.4, 0, 18.6), Vector3(-7.4, 0, 13.6))
	await wait(0.6)
	check(s.trouble == "", "there is room further out (%s) %s" % [s.trouble, s.goal.origin.snappedf(0.1)])
	await tap(KEY_E)
	check(s.standing and s.open, "and it stands there, with its door as it was")


func fan() -> void:
	var power := Power.of(main)
	power.told = true
	main.bank.free_parts = true
	var s := shed()
	await wait(0.3)
	stand(s.to_global(Vector3(0.3, 0, 0.4)), s.to_global(Shed.FAN_AT + Vector3(0, -0.2, 0)))
	await wait(0.3)
	check(main._prompt.text == "fan in the wall:   F  how does it run?", main._prompt.text)
	await tap(KEY_F)
	check(main._toast.text.contains("switch box"), "it says what it needs")
	var rigs := [Vector3(0.9, 0.02, -1.4), Vector3(0.9, 0.02, -0.7)].map(func(at):
		var r: Miner = main.add_miner("miner_rig")
		r.put_down(s.to_global(at), 0.0)
		r.mining = true
		return r)
	Engine.time_scale = 8.0
	await until(func(): return main.mint.speed(rigs[0]) < 0.6, 40)
	await wait(8.0)
	Engine.time_scale = 1.0
	var hot := s.warm
	var slow: Vector2 = main.mint.totals()
	check(slow.x < 2 * 195 * 0.7 and not s.fan.on, "two rigs behind a shut door: %.0f degrees, and they do %.0f instead of 390 MH/s" % [hot, slow.x])
	var b: ProtoBoard = main.add_board()
	b.put_down(World.BENCH_AT + Vector3(0, World.BENCH_TOP + 0.003, 0), 0.0)
	Builds.lay(b, "Thermostat")
	var chip: int = b.chips()[0].id
	b.plug(chip, main.laptop)
	b.sim.set_usb(chip, true)
	await wait(0.5)
	b.sim.flash(chip, ProjectSettings.globalize_path("res://../build/examples/thermostat"), "thermostat", Paths.boot_app0())
	await b.flashed
	b.unplug(chip)
	await wait(1.5)
	check(not s.fan.on, "a thermostat in the garage does nothing for the shed")
	b.put_down(s.to_global(Vector3(-0.5, 0.02, -1.5)), 0.0)
	if not await need(await until(func(): return s.fan.on, 15), "in the shed it runs the fan, at %.0f degrees" % s.warm):
		return
	await wait(0.3)
	check(not power.fan.on and power.others >= WallFan.WATTS, "not the one in the garage, and it is on the meter: %.0f W" % power.others)
	s.shine(true)
	await wait(1.0)
	await shot("shed_fan")
	Engine.time_scale = 4.0
	await wait(80.0)
	Engine.time_scale = 1.0
	var fast: Vector2 = main.mint.totals()
	check(s.warm < hot - 8.0 and fast.x > slow.x * 1.3, "now it is %.0f degrees, and they do %.0f MH/s" % [s.warm, fast.x])
	check(is_equal_approx(s.hush(), Shed.HUSH - Shed.HUSH_FAN), "a little more noise gets out")
	stand(s.to_global(Vector3(1.0, 0, -4.6)), s.to_global(Vector3(0.2, 2.0, -2.2)))
	await wait(0.3)
	await shot("shed_flaps")
	main.open_laptop(main.laptop)
	main.laptop.desk.show_app("Miner")
	await wait(0.6)
	var told: String = main.laptop.desk.miner._heat.text
	check("In the shed it is" in told and "with its fan running" in told, told)
	main._set_mode("walk")
	for r in rigs:
		r.mining = false
	Engine.time_scale = 4.0
	check(await until(func(): return not s.fan.on, 90), "with the rigs off it stops again, at %.0f degrees" % s.warm)
	Engine.time_scale = 1.0


func work() -> void:
	var power := Power.of(main)
	var mint: Mint = main.mint
	power.told = true
	var s := shed()
	await wait(0.3)
	var rig: Miner = main.add_miner("miner_rig")
	rig.put_down(Vector3(1.9, 0.02, 0.4), 0.0)
	rig.mining = true
	await wait(0.2)
	var here := power.heard("mo")
	rig.put_down(s.to_global(Vector3(0.8, 0.02, -1.4)), 0.0)
	await wait(0.2)
	var shut := power.heard("mo")
	check(rig.mining and power.reaches(rig), "a rig in the shed has a socket")
	s.swing()
	await wait(0.8)
	var ajar := power.heard("mo")
	check(shut < ajar and shut < here, "Mo hears %.0f dB from the garage, %.0f from the shed, %.0f with its door open" % [here, shut, ajar])
	s.swing()
	var used := power.used
	Engine.time_scale = 8.0
	await until(func(): return s.hot > 16.0, 40)
	Engine.time_scale = 1.0
	check(s.hot > 16.0 and Game.garage_heat < 1.0, "it warms the shed by %.0f degrees, and the garage by %.1f" % [s.hot, Game.garage_heat])
	check(power.used > used and power._show.text.begins_with("1"), "all on the garage's meter: " + power._show.text.replace("\n", ", "))
	check(absf(Game.air(rig.global_position) - s.warm) < 0.01 and mint.sweat(rig) > 0.0, "a thermometer in there says %.0f degrees, and the rig sweats" % Game.air(rig.global_position))
	s.swing()
	Engine.time_scale = 8.0
	await until(func(): return s.hot < 10.0, 40)
	Engine.time_scale = 1.0
	check(s.hot < 10.0 and mint.sweat(rig) == 0.0, "with the door open it is %.0f degrees, and the rig at ease" % s.warm)
	rig.mining = false
	# The furthest corner of the yard still has a socket.
	var far: Miner = main.add_miner("miner_stick")
	far.put_down(Vector3(-9.0, 0.02, 17.0), 0.0)
	check(not power.reaches(far), "out there is none")
	var other := shed(Vector3(-8.5, 0, 15.8))
	await wait(0.2)
	check(power.reaches(far), "until a second shed stands around it")
	# The scooter is plugged in.
	var sc: Scooters
	for a in main.addons:
		if a is Scooters:
			sc = a
	var ride := sc.add_scooter(Transform3D(Basis(), s.to_global(Vector3(-0.8, 0, 0.6))))
	ride.charge = Scooter.BATTERY * 0.5
	await wait(0.5)
	check(ride.plugged and ride.charge > Scooter.BATTERY * 0.5, "a scooter parked in the shed charges")
	# The network: near, far, and through a wall.
	var home: NetGear = main.network.find_gear(Network.HOME)
	var from := {"at": home.global_position + Vector3(0, 0.1, 0), "gain": 2.0}
	var near := Network.reach(from, {"at": s.to_global(Vector3(1.0, 1, 0)), "gain": 0.0})
	var out := Network.reach(from, {"at": other.global_position + Vector3(0, 1, 0), "gain": 0.0})
	check(near > out and Network.bars(roundi(near)) >= 2, "the garage's Wi-Fi: %.0f dBm in the near shed, %.0f in the far one" % [near, out])
	var way := Network.way(home.plug_point(), s.to_global(Vector3(1.0, 0.92, -1.5)))
	check(Array(way).any(func(p): return p.distance_to(s.doorway(Network.FLOOR)[0]) < 0.01) and Array(way).any(func(p): return absf(p.z - 3.5) < 0.01), "a network cable goes out through one door and in through the other, %d points" % way.size())
	# The printer works in here like in the garage.
	var p: Printer3D = printing().add_printer()
	p.put_down(s.to_global(Vector3(1.2, 0, 0.6)), 0.0)
	stand(s.to_global(Vector3(0.1, 0, 0.6)), p.global_position + Vector3(0, 0.2, 0))
	await wait(0.3)
	await tap(KEY_F)
	check(main.mode == "printer", "F opens the printer in there")
	await tap(KEY_ESCAPE)
	# What falls on the roof slides off, and a robot doesn't drive through the door.
	var roof: StaticBody3D = s._solids[0]
	check(roof.collision_layer == 1 and roof.physics_material_override.friction == 0.0 and roof.has_meta("moves"), "the roof is slippery")


func keep() -> void:
	var s := shed()
	await wait(1.8)
	s.swing()
	s.shine(true)
	var bench: Furniture = main.add_furniture("bench_work")
	bench.put_down(s.to_global(Vector3(0, 0, -1.6)), 0.0)
	main.save()
	var again := await garage()
	var t: Shed = again.furniture.filter(func(f): return f is Shed)[0]
	await wait(1.0)
	check(t.global_position.distance_to(SPOT) < 0.01 and t.standing and t.open and t.lit and t._swing == 1.0, "saved and loaded: it stands, with the door open and the light on")
	check(t.collision_layer == 3 and t._doors.all(func(d): return d.collision_layer == 3) and t.has_point(SPOT + Vector3(0, 1, 0)), "and is solid")
	await gone(again)
	# In the hands.
	bench.put_down(Vector3(6, 0, 12), 0.0)
	stand(Vector3(-7.6, 0, 5.5), Vector3(-7.6, 0, 0.5))
	await wait(0.2)
	main.player.pick_up(s)
	await wait(0.3)
	main.save()
	again = await garage()
	t = again.player.held
	check(t != null and not t.standing and again.furniture.has(t), "saved while it was carried, it is in the hands again")
	await gone(again)
	# As if there had never been one.
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file()))
	d.addons.erase("sheds")
	d.furniture = d.furniture.filter(func(f): return f.model != "shed")
	d.held = ""
	var f := FileAccess.open(Paths.save_file(), FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	again = await garage()
	check(again.furniture.size() >= 2 and not again.furniture.any(func(x): return x is Shed), "a garage from before there were sheds")
	await gone(again)
	check(Shed.all.is_empty() and Game.rooms.size() == 1, "and nothing is left over: %d, %d" % [Shed.all.size(), Game.rooms.size()])


func look() -> void:
	main._toast.visible = false
	var s := shed(Vector3(-7.4, 0, 1.0))
	await wait(1.8)
	stand(Vector3(-2.6, 0, 9.2), s.global_position + Vector3(0, 1.3, 0))
	await wait(0.4)
	await shot("shed_look_1")
	s.swing()
	s.shine(true)
	var bench: Furniture = main.add_furniture("bench_steel")
	bench.put_down(s.to_global(Vector3(0, 0, -1.7)), 0.0)
	var p: Printer3D = printing().add_printer()
	p.put_down(s.to_global(Vector3(0.5, 0.92, -1.7)), 0.0)
	main.add_miner("miner_rig").put_down(s.to_global(Vector3(1.2, 0.02, -0.3)), -PI / 2)
	main.laptop.put_down(s.to_global(Vector3(-0.4, 0.92, -1.6)), 0.0)
	await wait(1.0)
	stand(s.to_global(Vector3(0.3, 0, 4.6)), s.to_global(Vector3(0, 1.2, 0)))
	await wait(0.4)
	await shot("shed_look_2")
	stand(s.to_global(Vector3(0.6, 0, 1.6)), s.to_global(Vector3(-0.3, 1.0, -1.8)))
	await wait(0.6)
	await shot("shed_look_3")
	stand(s.to_global(Vector3(0.9, 0, -0.9)), s.to_global(Vector3(-0.7, 1.4, 2.0)))
	await wait(0.4)
	await shot("shed_look_4")
	stand(Vector3(-10.4, 0, 5.5), s.to_global(Vector3(-1.2, 1.4, 0)))
	await wait(0.4)
	await shot("shed_look_5")
	s.swing()
	s.shine(false)
	await wait(1.0)
	stand(s.to_global(Vector3(0.9, 0, 1.4)), s.to_global(Vector3(-0.7, 1.2, -1.0)))
	await wait(0.4)
	await shot("shed_look_6")
	print("draws %d, %.1f ms" % [RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), 1000.0 / Engine.get_frames_per_second()])
