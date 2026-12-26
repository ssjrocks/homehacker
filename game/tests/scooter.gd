extends "res://tests/kit.gd"
## The scooter: bought, ridden with real keys to a rocket that came down far away, and home again with
## the rocket and the stage it dropped. HH_PART picks trip, bumps, finder, keep or look.

const WINDY := 45530.0  ## a time of day with a fresh wind to the south-east

var bank: Bank
var s: Scooter
var _down := {}  ## keys that are held


func steps() -> void:
	bank = main.bank
	main.boards[0].put_down(Vector3(-1.0, World.BENCH_TOP + 0.003, -2.4), 0.0)
	var part := OS.get_environment("HH_PART")
	for p in ["trip", "bumps", "finder", "keep", "look"]:
		if part in ["", p]:
			print("  -- " + p)
			await call(p)


# ---- hands and feet

func key(k: Key, down: bool) -> void:
	if _down.get(k, false) != down:
		_down[k] = down
		press(k, down)


func let_go() -> void:
	for k in _down:
		key(k, false)


func flat(v: Vector3) -> Vector3:
	return Vector3(v.x, 0, v.z)


## How far something is from the player, along the ground.
func away(at: Vector3) -> float:
	return flat(at - main.player.global_position).length()


func walk_to(at: Vector3, near := 0.9) -> void:
	key(KEY_W, true)
	var ok := await until(func():
		face(Vector3(at.x, main.player.cam.global_position.y, at.z))
		return away(at) < near, 25.0)
	let_go()
	if not ok:
		print("  didn't get to %s, stands at %s" % [at, main.player.global_position])
	await frames(8)


## Free of trees and walls for so many metres?
func clear(way: Vector3, far: float) -> bool:
	for side in [-0.45, 0.45]:
		var from: Vector3 = s.global_position + Vector3(0, 0.5, 0) + way.cross(Vector3.UP) * side
		if s.get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + way * far, 1)):
			return false
	return true


## Rides there with W, A, D and Shift, around whatever is in the way, and stops.
func ride_to(at: Vector3, near := 1.6, fast := true, most := 120.0) -> bool:
	var seen := {"top": 0.0, "lean": 0.0}
	var ok := await until(func():
		var to := flat(at - s.global_position)
		var far := to.length()
		var way := to.normalized()
		for i in 13:
			var turn := deg_to_rad(12.0) * ceilf(i / 2.0) * (1 if i % 2 else -1)
			if clear(way.rotated(Vector3.UP, turn), minf(far - near * 0.5, 4.0 + s.speed * 1.6)):
				way = way.rotated(Vector3.UP, turn)
				break
		var off := (-s.global_basis.z).signed_angle_to(way, Vector3.UP)
		key(KEY_A, off > 0.05)
		key(KEY_D, off < -0.05)
		var room := far - near
		var can: float = maxf(sqrt(2.0 * 5.0 * maxf(room, 0.0)), 1.2)
		if absf(off) > 0.7:
			can = minf(can, 2.0)
		key(KEY_SHIFT, fast)
		key(KEY_W, s.speed < can)
		key(KEY_S, s.speed > can + 0.6)
		seen.top = maxf(seen.top, s.speed)
		seen.lean = maxf(seen.lean, absf(s._lean))
		return far < near, most)
	let_go()
	key(KEY_S, true)
	await until(func(): return s.speed < 0.05, 4.0)
	let_go()
	print("  rode to %s: %s, %.1f m/s at most, leaned %d degrees, battery %d %%, %s" % [at.snappedf(0.1), "there" if ok else "NOT there, at %s" % s.global_position, seen.top, rad_to_deg(seen.lean), roundi(s.percent()), s.dash.said()])
	return ok


## Looks at a point of the scooter.
func face_scooter(local: Vector3) -> void:
	face(s._look.to_global(local))
	await frames(6)


# ---- the parts of the test

func buy() -> void:
	bank.money = 500.0
	bank.put_in_basket("scooter")
	check(bank.order(), "ordered a scooter for %s" % Bank.dollars(500.0 - bank.money))
	bank.orders[0].left = 0.1
	await need(await until(func(): return main.parcels.size() == 1, 3), "it is at the front door")
	var box: Parcel = main.parcels[0]
	main.player.global_position = box.global_position + Vector3(-0.2, 0.02, 1.9)
	face(box.global_position + Vector3(0, 0.15, 0))
	await frames(6)
	await shot("scooter_1_parcel")
	await need(main.player.target == box, "looking at the flat box: " + main._prompt.text)
	await tap(KEY_F)
	var a: Scooters = main.addons.filter(func(x): return x is Scooters)[0]
	await need(a.scooters.size() == 1 and main.parcels.is_empty(), "F unpacks it: " + main._toast.text)
	s = a.scooters[0]
	check(away(s.global_position) > 0.7, "it stands %.1f m away, at %s" % [away(s.global_position), s.global_position.snappedf(0.01)])


## Buys nothing, just stands one there.
func stand_one(at: Vector3, yaw := 0.0) -> void:
	var a: Scooters = main.addons.filter(func(x): return x is Scooters)[0]
	s = a.add_scooter(Transform3D(Basis(Vector3.UP, yaw), at))
	await frames(3)


func get_on() -> void:
	main.player.global_position = s.to_global(Vector3(-0.95, 0.02, 0.1))
	await frames(2)
	await face_scooter(Vector3(0, 0.55, -0.5))
	check(main.player.target is Scooter.Grip and main._prompt.text.contains("ride it"), "the prompt says: " + main._prompt.text)
	await tap(KEY_F)
	await need(main.player.ride == s and s.rider == main.player, "F gets on")


func trip() -> void:
	await buy()
	# A rocket goes up, and the wind takes it far away.
	bank.badges = 3
	bank.give("launch_kit")
	Game.clock = WINDY
	Game.blow(Game.clock)
	var r: RocketNode = main.rocket
	r.design = Rocketry.read({"stages": [{"body": "tube_25", "motor": "motor_b6", "fin_size": 1.3, "color": 5}, {"body": "tube_25", "motor": "motor_c6", "delay": 7, "color": 2}], "chute": "chute_35"})
	r.restyle()
	r.put_down(World.PAD_AT, 0.0)
	seed(7)  # the same flight every time
	main.launch()
	await need(await until(func(): return main.spent.size() == 1, 6.0), "the lower stage lets go")
	Engine.time_scale = 6.0
	await until(func(): return not r.flying and main.spent[0].sim == null, 90.0)
	Engine.time_scale = 1.0
	await wait(2.0)
	var stage: SpentStage = main.spent[0]
	var far := flat(r.global_position - World.PAD_AT).length()
	await need(far > 250.0, "the rocket came down %d m from the pad, from %d m up; the stage %d m" % [far, r.last_flight.height, flat(stage.global_position - World.PAD_AT).length()])
	print("  " + main._toast.text)
	# On, and out into the field.
	await get_on()
	await wait(0.5)
	await shot("scooter_2_on")
	var yard := Vector3(5.0, 0, 21.5)
	check(await ride_to(yard, 1.5, false), "out of the yard")
	check(await ride_to(r.global_position, 2.2), "to the rocket")
	check(s.metres > far * 0.9, "%d m on the clock" % s.metres)
	await tap(KEY_F)
	await need(await until(func(): return main.player.ride == null, 3.0), "F gets off")
	check(main.player.cam.position.distance_to(Vector3(0, Player.EYE, 0)) < 0.05 and absf(main.player.cam.rotation.z) < 0.001, "and one stands as before")
	await load_with_keys(r, KEY_F)
	check(s.rack.rocket == r and r.global_position.distance_to(s.global_position) < 1.6, "the rocket is on the rack")
	await wait(0.3)
	await shot("scooter_3_one_loaded")
	await get_on()
	check(await ride_to(stage.global_position, 2.2), "to the stage")
	await tap(KEY_F)
	await until(func(): return main.player.ride == null, 3.0)
	await load_with_keys(stage, KEY_E)
	check(s.rack.stages.has(stage), "E straps the stage beside it")
	main.player.global_position = s.to_global(Vector3(-1.5, 0.02, 1.6))
	await face_scooter(Vector3(0, 0.6, 0.2))
	await shot("scooter_4_loaded")
	await get_on()
	check(await ride_to(Vector3(0, 0, 21.0), 3.5), "back to the pad")
	check(await ride_to(Vector3(0.6, 0, 8.0), 1.2, false), "up the drive")
	check(await ride_to(Vector3(0.9, 0, 0.9), 0.5, false), "and into the garage")
	check(s.charge > 0.0, "on one charge: %d m, and %d %% left" % [s.metres, roundi(s.percent())])
	await tap(KEY_F)
	await until(func(): return main.player.ride == null, 3.0)
	check(r.global_position.distance_to(s.global_position) < 1.6 and stage.global_position.distance_to(s.global_position) < 1.6, "with everything on it")
	await until(func(): return s.plugged, 2.0)
	check(s.plugged and main._toast.text.contains("charger"), "the cable goes in: " + main._toast.text)
	main.player.global_position = Vector3(1.6, 0.02, -1.4)
	face(Vector3(-0.7, 0.5, 2.0))
	await shot("scooter_5_home")
	var had := s.charge
	Engine.time_scale = 10.0
	var full := await until(func(): return s.charge >= Scooter.BATTERY, 30.0)
	Engine.time_scale = 1.0
	check(full and had < Scooter.BATTERY, "and fills it up")
	# Off the rack again.
	main.player.global_position = s.to_global(Vector3(-1.0, 0.02, 0.8))
	await frames(2)
	face(r.to_global(Vector3(0, r.full_length() * 0.6, 0)))
	await frames(6)
	check(main.player.target == r, "pointing at the rocket: " + main._prompt.text)
	await tap(KEY_E)
	await frames(3)
	check(main.player.held == r and s.rack.rocket == null and s.rack.stages.has(stage), "E takes the rocket off, the stage stays")
	main.player.put_down()


## Walks to a thing, picks it up, carries it to the scooter and straps it on.
func load_with_keys(c: Carryable, k: Key) -> void:
	await walk_to(c.global_position, 1.3)
	var long: float = c.full_length() if c is RocketNode else Rocketry.BODIES[c.stage.body].length
	await until(func():  # one still sways a little after walking, and a tube is thin
		face(c.to_global(Vector3(0, long * 0.5, 0)))
		return main.player.target == c, 3.0)
	await need(main.player.target == c, "at the %s: %s" % [c.title, main._prompt.text])
	await tap(KEY_E)
	await need(main.player.held == c, "in hand")
	var side := s.to_global(Vector3(-1.1 if s.to_local(main.player.global_position).x < 0 else 1.1, 0, 0.2))
	await walk_to(side, 0.35)
	await face_scooter(Vector3(0, 0.25, 0.3))
	check(main._prompt.text.contains("strap it on the rack"), "the prompt says: " + main._prompt.text)
	await tap(k)
	await frames(3)
	check(main.player.held == null, "hands free")


## Rides straight on for so many seconds, and gives the highest speed.
func full_speed(seconds: float) -> float:
	var top := [0.0]
	key(KEY_SHIFT, true)
	key(KEY_W, true)
	var end := Engine.get_physics_frames() + int(seconds * 120.0)
	await until(func():
		top[0] = maxf(top[0], s.speed)
		return Engine.get_physics_frames() >= end, 60.0)
	let_go()
	return top[0]


## Seconds of the game's own time, however slow the computer is.
func ride_on(seconds: float) -> void:
	var end := Engine.get_physics_frames() + int(seconds * 120.0)
	await until(func(): return Engine.get_physics_frames() >= end, 60.0)


## Puts the scooter with its rider somewhere else.
func beam(at: Vector3, yaw: float) -> void:
	s.speed = 0.0
	s._steer = 0.0
	s._lean = 0.0
	s.put(Transform3D(Basis(Vector3.UP, yaw), at))
	await frames(3)


func bumps() -> void:
	await stand_one(Vector3(3.0, 0, 26.0), PI)
	# What belongs on the rack, and what doesn't.
	var b: ProtoBoard = main.boards[0]
	main.player.pick_up(b)
	main.player.global_position = s.to_global(Vector3(-0.95, 0.02, 0.1))
	await face_scooter(Vector3(0, 0.55, -0.5))
	await tap(KEY_F)
	check(main.player.held == b and main._toast.text.contains("made for a rocket"), "F with a board in hand: " + main._toast.text)
	b.put_down(Vector3(-1.0, World.BENCH_TOP + 0.003, -2.4), 0.0)
	main.player.held = null
	for i in 3:
		var one := SpentStage.new()
		main.add_child(one)
		main.spent.append(one)
		main.player.pick_up(one)
		await face_scooter(Vector3(0, 0.55, -0.5))
		await tap(KEY_E)
		if i == 2:
			check(main.player.held == one and main._toast.text.contains("either side"), "a third stage finds no room: " + main._toast.text)
			main.pack_up(one)
	await get_on()
	await tap(KEY_E)
	check(main.player.ride == s and s.rack.all().size() == 2, "E does nothing while riding")
	# Speed, brakes, reverse, turning.
	await beam(Vector3(0, 0, 30), PI)
	var easy := 0.0
	key(KEY_W, true)
	await ride_on(4.0)
	easy = s.speed
	let_go()
	check(absf(easy - Scooter.EASY) < 0.3, "W alone: %.1f m/s, %s" % [easy, s.dash.said()])
	var top := await full_speed(6.0)
	check(top > 12.0 and top <= Scooter.FAST + 0.01, "with Shift: %.1f m/s" % top)
	check(s.global_position.y < 0.05 and absf(s.global_position.x) < 0.3, "straight ahead, on the ground: %s" % s.global_position.snappedf(0.01))
	var z := s.global_position.z
	key(KEY_S, true)
	await until(func(): return s.speed <= 0.0, 5.0)
	check(s.global_position.z - z < 14.0, "it stops within %.1f m" % (s.global_position.z - z))
	await ride_on(1.5)
	let_go()
	check(s.speed < -1.0, "holding S goes backwards: %.1f m/s" % s.speed)
	await ride_on(1.5)
	await beam(Vector3(0, 0, 30), PI)
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await ride_on(5.0)
	var yaw := s.rotation.y
	key(KEY_D, true)
	await ride_on(1.0)
	check(s._lean < -0.3 and s.heading() != 0.0 and wrapf(s.rotation.y - yaw, -PI, PI) < -0.25, "D turns right and leans to the right: %d degrees, %d around" % [rad_to_deg(s._lean), rad_to_deg(wrapf(s.rotation.y - yaw, -PI, PI))])
	check(main.player.cam.global_rotation.z < -0.08, "and the view leans a little with it")
	await shot("scooter_6_bend")
	let_go()
	# The mouse looks around without steering.
	yaw = s.rotation.y
	face(main.player.cam.global_position + Vector3(10, 0, 0))
	main.player.look(s.rotation.y + 1.2, -0.1)
	await ride_on(0.5)
	check(absf(wrapf(main.player.rotation.y - s.rotation.y - 1.2, -PI, PI)) < 0.05 and absf(wrapf(s.rotation.y - yaw, -PI, PI)) < 0.35, "looking aside doesn't steer")
	# What stands in the way.
	var tree := Vector3.INF
	var nearest := INF
	for x in main.world.find_children("*", "StaticBody3D", true, false):
		var at: Vector3 = x.get_child(0).global_position if x.get_child_count() else Vector3.ZERO
		if at.length() > 60.0 and at.length() < nearest and absf(at.y - 2.0) < 0.1:
			nearest = at.length()
			tree = flat(at)
	await need(tree != Vector3.INF, "a tree %d m away" % tree.length())
	await beam(tree + Vector3(0, 0, 22), 0.0)
	await full_speed(4.0)
	check(s.global_position.z > tree.z + 0.4 and s.speed < 1.0, "a tree stops it, %.2f m before its middle" % (s.global_position.z - tree.z))
	await ride_on(0.2)
	await beam(Vector3(5, 0, 12), -PI / 2)
	await full_speed(3.0)
	check(s.global_position.x < 11.0, "the fence stops it at x = %.2f" % s.global_position.x)
	await beam(Vector3(7, 0, 14), 0.0)
	await full_speed(4.0)
	check(s.global_position.z > 2.7, "so does the house, at z = %.2f" % s.global_position.z)
	await beam(Vector3(8, 0, 12), -PI / 2 + 1.1)
	key(KEY_W, true)
	await ride_on(2.5)
	let_go()
	check(s.speed > 3.0 and s.global_position.x < 11.0, "along the fence it slides on at %.1f m/s, turned to %d degrees" % [s.speed, rad_to_deg(s.rotation.y)])
	await beam(Vector3(0, 0, 505), PI)
	await full_speed(10.0)
	check(s.global_position.z < 557.0 and s.global_position.z > 540.0 and main._toast.text.contains("too steep"), "the hills stop it %d m out: %s" % [s.global_position.z, main._toast.text])
	# Over the edge of the launch pad's slab and out of the garage.
	await beam(World.PAD_AT + Vector3(0.4, 0, 6), 0.0)
	var high := [0.0]
	key(KEY_W, true)
	await until(func():
		high[0] = maxf(high[0], s.global_position.y)
		return s.global_position.z < World.PAD_AT.z - 4.0, 6.0)
	let_go()
	check(high[0] > 0.02 and s.global_position.z < World.PAD_AT.z - 3.9, "it rolls over the launch pad's slab, %.0f mm up" % (high[0] * 1000.0))
	# An empty battery.
	await beam(Vector3(0, 0, 40), PI)
	s.charge = 0.05
	main._toast.visible = false
	key(KEY_W, true)
	await ride_on(6.0)
	let_go()
	check(s.charge == 0.0 and absf(s.speed - Scooter.KICK) < 0.8 and main._toast.text.contains("empty"), "with an empty battery one kicks: %.1f m/s, %s" % [s.speed, main._toast.text])
	# F at speed brakes first. The menu does too.
	s.charge = Scooter.BATTERY
	await full_speed(4.0)
	await tap(KEY_F)
	check(main.player.ride == s, "F at full speed brakes first")
	check(await until(func(): return main.player.ride == null, 4.0), "and then gets off")
	check(main.player.global_position.y < 0.1 and away(s.global_position) < 1.0, "beside it")


func finder() -> void:
	await stand_one(Vector3(2.0, 0, 26.0), PI)
	s.told.connect(func(t): print("  " + t))
	check(not s.dash._arrow.visible and s.dash.said().ends_with("S"), "without a rocket on the air it is a compass: " + s.dash.said())
	# The ready-made flight computer with its real firmware.
	var up: ProtoBoard = main.add_board("half")
	up.put_down(Vector3(-0.6, World.BENCH_TOP + 0.003, -2.4), 0.0)
	Builds.lay(up, "Flight computer")
	for d in up.parts + up.wires:
		up.solder(d.id)
	var chip: int = up.chips()[0].id
	up.plug(chip, main.laptop)
	up.sim.set_usb(chip, true)
	up.logs[chip] = ""
	await wait(0.5)
	up.sim.flash(chip, ProjectSettings.globalize_path("res://../build/examples/flight_computer"), "flight_computer", Paths.boot_app0())
	await up.flashed
	await need(await until(func(): return up.logs[chip].contains("radio ok"), 15), "the flight computer runs")
	check(await until(func(): return s.heard.has("signal"), 5), "the scooter hears it: %s" % s.heard)
	await frames(3)
	check(s.dash.said().contains("signal") and not s.dash._arrow.visible, "it says how loud: " + s.dash.said())
	up.unplug(chip)
	main.player.pick_up(up)
	main.load_board(main.rocket)
	main._panel.close()
	var r: RocketNode = main.rocket
	r.design = Rocketry.read({"stages": [{"body": "bottle_2", "fill": 0.6}], "chute": "chute_bag"})
	r.restyle()
	r.put_down(World.PAD_AT, 0.0)
	for i in 30:
		main.pump()
	check(await until(func(): return s.heard.get("ago", 9.0) < 0.5 and s.heard.news == "ready", 10), "on the pad it is ready: %s" % s.heard)
	await wait(12.0)  # until the GPS knows where it is
	check(not s.dash._arrow.visible, "no arrow to a rocket on the pad")
	await get_on()
	Game.clock = WINDY
	Game.blow(Game.clock)
	main.launch()
	var arrow := await until(func(): return s.dash._arrow.visible, 12.0)
	check(arrow, "in the air it sends where it is: %s" % s.heard)
	await until(func(): return not r.flying, 60.0)
	check(await until(func(): return s.heard.news == "landed", 8.0), "it says that it landed: %s" % s.heard)
	await wait(2.0)
	var off := flat(s.heard.at - r.global_position).length()
	check(off < 8.0, "the arrow points to within %.1f m of it, %s" % [off, s.dash.said()])
	var way := flat(r.global_position - s.global_position)
	var shown: float = s.heading() - s.dash._arrow.rotation.z
	check(absf(wrapf(shown - atan2(way.x, -way.z), -PI, PI)) < 0.25, "in the right direction")
	await shot("scooter_7_arrow")
	check(await ride_to(s.heard.at, 3.0, false), "following it")
	await shot("scooter_8_there")
	check(flat(r.global_position - s.global_position).length() < 11.0, "leads to the rocket")
	# Silence: the last place stays, but looks old.
	up.sim.set_usb(chip, false)
	for d in up.parts:
		if d.kind == "nrf24":
			up.remove(d.id)
			break
	await wait(4.0)
	check(s.heard.ago > 3.0 and s.dash._arrow.visible, "when it falls silent the last place stays: %s" % s.dash.said())


func keep() -> void:
	await stand_one(Vector3(14.0, 0, 60.0), 1.0)
	var r: RocketNode = main.rocket
	var two: RocketNode = main.add_rocket()
	two.put_down(Vector3(-1, 0, 6), 0.0)
	main.player.pick_up(two)
	main.player.held = null
	s.rack.load_up(two)
	main.player.pick_up(r)  # so that the one on the rack isn't the current one
	main.player.held = null
	r.put_down(Vector3(-1, 0, 7), 0.0)
	var stage := SpentStage.new()
	main.add_child(stage)
	main.spent.append(stage)
	s.rack.load_up(stage)
	# A camera on the side of the rack.
	var cam: FilmCam = main.addons.filter(func(x): return x.key() == "cameras")[0].add_cam("cam_action")
	main.player.pick_up(cam)
	main.player.global_position = s.to_global(Vector3(-0.95, 0.02, 0.0))
	await face_scooter(Vector3(0, 0.3, 0.5))
	check(main._prompt.text.contains("strap it to the scooter"), "the prompt says: " + main._prompt.text)
	await tap(KEY_E)
	check(main.player.held == null and cam.host == s.grip, "E straps a camera to it")
	s.charge = 40.0
	s.heard = {"signal": -80.0, "ago": 1.0, "news": "landed", "at": Vector3(100, 0, 200)}
	await get_on()
	main.save()
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file()))
	print("  ", JSON.stringify(saved.addons))
	check(saved.addons.scooters.scooters.size() == 1 and saved.addons.scooters.ridden == 0.0, "the save knows it")
	var again := func() -> Scooters:
		root.remove_child(main)
		main.free()
		main = load("res://scenes/main.tscn").instantiate()
		root.add_child(main)
		return main.addons.filter(func(x): return x is Scooters)[0]
	var a: Scooters = again.call()
	await frames(6)
	await need(a.scooters.size() == 1, "it is there again")
	s = a.scooters[0]
	check(flat(s.global_position - Vector3(14, 0, 60)).length() < 0.1 and absf(s.rotation.y - 1.0) < 0.01, "where it stood")
	check(absf(s.charge - 40.0) < 0.2 and s.rider == main.player, "with its battery at %d %%, and still ridden" % roundi(s.percent()))
	check(s.rack.rocket != null and s.rack.rocket != main.rocket and s.rack.stages[0] == main.spent[0], "the second rocket and the stage are on the rack")
	check(s.heard.get("at", Vector3.ZERO) == Vector3(100, 0, 200) and s.dash._arrow.visible, "and it knows where the rocket was: " + s.dash.said())
	await wait(0.6)
	cam = main.addons.filter(func(x): return x.key() == "cameras")[0].cams[0]
	key(KEY_W, true)
	await wait(1.5)
	check(s.metres > 1.0 and cam.host == s.grip and cam.global_position.distance_to(s.global_position + Vector3(0, 0.3, 0)) < 0.9, "it rides on, and the camera with it")
	let_go()
	# A garage from before there were scooters.
	saved.erase("addons")
	var f := FileAccess.open(Paths.save_file(), FileAccess.WRITE)
	f.store_string(JSON.stringify(saved))
	f.close()
	a = again.call()
	await frames(6)
	check(a.scooters.is_empty() and main.rockets.size() == 2 and main.spent.size() == 1 and main.player.ride == null, "a garage from before loads as well")
	key(KEY_W, true)
	var from: Vector3 = main.player.global_position
	await wait(0.6)
	let_go()
	check(away(from) > 0.5, "and one walks as always")


## Pictures of it from all sides.
func look() -> void:
	await stand_one(Vector3(1.2, 0, 10.0), PI * 0.5)
	var r: RocketNode = main.rocket
	r.design = Rocketry.read({"stages": [{"body": "bottle_2", "color": 1}, {"body": "bottle_05", "color": 2}], "chute": "chute_bag"})
	r.restyle()
	main.player.held = null
	var views := [["side", Vector3(-1.9, 1.1, 0.0), Vector3(0, 0.45, 0)], ["front", Vector3(-1.2, 1.3, -1.7), Vector3(0, 0.5, 0)], ["back", Vector3(1.2, 1.3, 1.8), Vector3(0, 0.45, 0)], ["rider", Vector3(0, 1.62, 0.17), Vector3(0, 1.1, -0.6)]]
	for loaded in 2:
		if loaded:
			s.rack.load_up(r)
			for i in 2:
				var one := SpentStage.new(Rocketry.read({"stages": [{"body": ["bottle_15", "tube_66"][i], "color": 3 + i}]}).stages[0])
				main.add_child(one)
				main.spent.append(one)
				s.rack.load_up(one)
		for v in views:
			main.player.global_position = s.to_global(v[1]) - Vector3(0, Player.EYE, 0)
			main.player.set_physics_process(false)
			await frames(2)
			face(s._look.to_global(v[2]))
			await shot("scooter_look_%s%s" % [v[0], "_loaded" if loaded else ""])
	main.player.set_physics_process(true)
	check(s.rack.all().size() == 3, "a rocket and two stages on the rack")
	# On the charger.
	s.charge = 60.0
	s.put(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-1.9, 0, 1.9)))
	main.player.global_position = Vector3(-0.6, 0.02, -0.6)
	await wait(0.5)
	face(Vector3(-2.2, 0.7, 2.6))
	await shot("scooter_look_charger")
	check(s.plugged, "on its charger")
	# In the shop.
	main.open_laptop(main.laptop)
	main.laptop.desk.show_app("Browser")
	main.laptop.desk.browser.go("http://partsbin/")
	main.laptop.desk.browser._sites["partsbin"].show_shelf("Vehicles")
	await wait(3.0 if DisplayServer.get_name() != "headless" else 0.1)
	await shot("scooter_look_shop")
	main.close_laptop()
