extends "res://tests/kit.gd"
## The three vehicles from the shop, used the way a player does. Parts: rc (default) unpacks the RC car and
## drives it with the keys, clash drives it into another one, robot and auto upload their sketches and let them find their way.
var v: Vehicles

func steps() -> void:
	v = Vehicles.of(main)
	main.bank.free_parts = true
	await wait(0.3)
	await call(OS.get_environment("HH_PART") if OS.get_environment("HH_PART") else "rc")


## Puts a sketch from tools/build_examples.sh on the board's chip.
func upload(b: ProtoBoard, sketch: String) -> void:
	var c: int = b.chips()[0].id
	b.sim.set_usb(c, true)
	b.logs[c] = ""
	await wait(0.5)
	b.sim.flash(c, ProjectSettings.globalize_path("res://../build/examples/" + sketch), sketch, Paths.boot_app0())
	await b.flashed
	b.unplug(c)


func rc() -> void:
	main.player.global_position = Vector3(0, 0.02, 7.0)
	main.player.look(PI, 0.0)
	main.deliver({"kit_car": 1})
	await wait(0.3)
	main.player.pick_up(main.parcels[-1])
	await tap(KEY_F)
	var f: Frame = main.player.held as Frame
	if not await need(f != null and f.title == "RC car" and v.senders.size() == 1, "F opens the kit: the car in hand, the transmitter on the floor"):
		return
	var t := v.senders[0]
	await wait(0.5)
	face(Vector3(0, 0, 9.0))
	await wait(0.2)
	await tap(KEY_E)
	await wait(0.8)
	check(main.player.held == null and f.global_position.distance_to(Vector3(0, 0.05, 9.0)) < 0.4 and f.sim.velocity().length() < 0.05, "E puts it on the ground, where it stays: %s" % f.global_position)
	main.player.global_position = t.global_position + Vector3(0.0, 0.0, -0.8)
	await wait(0.2)
	face(t.global_position)
	await wait(0.2)
	await tap(KEY_E)
	check(main.player.held == t, "the transmitter in hand")
	await tap(KEY_F)
	await wait(1.2)
	check(main.mode == "pilot" and t.on, "F switches it on")
	check(DriveParts.words(f.board, f.board.parts[0], f.board.looks[f.board.parts[0].id]) == "Hears the transmitter", "the receiver hears it")
	var from := f.global_transform
	press(KEY_W)
	await wait(1.2)
	var gone := from.affine_inverse() * f.global_position
	print("  after 1.2 s: %s, %.1f km/h" % [gone, f.sim.velocity().length() * 3.6])
	check(gone.z < -0.8 and absf(gone.x) < 0.3, "W drives it ahead, straight")
	press(KEY_D)
	var yaw := f.global_rotation.y
	await wait(0.5)
	check(wrapf(f.global_rotation.y - yaw, -PI, PI) < -0.3, "D steers to the right: %.0f degrees" % rad_to_deg(wrapf(f.global_rotation.y - yaw, -PI, PI)))
	await shot("vehicles_drive")
	press(KEY_D, false)
	press(KEY_W, false)
	await tap(KEY_C)
	press(KEY_S)
	await wait(1.6)
	check((f.global_basis.inverse() * f.sim.velocity()).z > 0.3, "S drives it back: %.1f m/s" % (f.global_basis.inverse() * f.sim.velocity()).z)
	await shot("vehicles_chase")
	press(KEY_S, false)
	press(KEY_W)
	await wait(0.6)
	await tap(KEY_F)
	press(KEY_W, false)
	check(main.mode == "walk" and not t.on, "F switches it off")
	await wait(2.5)
	check(f.sim.velocity().length() < 0.3, "without the transmitter it rolls out: %.2f m/s" % f.sim.velocity().length())
	check(f.groups().size() == 1 and v.frames.size() == 1, "and it is still in one piece")
	var road := await _run(f, t, Vector3(0, 0.06, 15.0))
	t.switch_off()
	var lawn := await _run(f, t, Vector3(-8, 0.06, 24.0))
	t.switch_off()
	print("  2 s ahead: %.1f km/h on the drive, %.1f km/h on the grass" % [road * 3.6, lawn * 3.6])
	check(road > 2.5 and lawn < road - 0.2 and lawn > 1.5, "it is slower on grass")
	check(f.pieces.size() == 13, "and still whole")


func _run(f: Frame, t: Transmitter, at: Vector3) -> float:
	f.global_transform = Transform3D(Basis(Vector3.UP, 0), at)
	f._start(Vector3.ZERO)
	t.switch_on(v)
	await wait(1.0)
	press(KEY_W)
	await wait(2.0)
	var fast := f.sim.velocity().length()
	press(KEY_W, false)
	return fast


func robot() -> void:
	await _by_itself("Robot", "robot", Vector3(-1.9, 0, 1.6), 14.0, 0.15)


func auto() -> void:
	await _by_itself("Self-driving car", "self_driving_car", Vector3(0, 0, 7.5), 12.0, 0.5)


## The sketches that come with the vehicles, out of the player's own folder.
func sketches() -> void:
	for e in AppIde.EXAMPLES:
		var dir := Paths.sketches().path_join(e)
		for m in RegEx.create_from_string("#include \"([^\"]+)\"").search_all(FileAccess.get_file_as_string(dir.path_join(e + ".ino"))):
			if not FileAccess.file_exists(dir.path_join(m.get_string(1))):
				check(false, "%s has no %s" % [e, m.get_string(1)])
	var f := v.make("Self-driving car")
	f.put_down(main.laptop.global_position * Vector3(1, 0, 1) + Vector3(0, 0, 1), PI)
	await wait(0.5)
	await from_laptop(f.board, ["plane", "robot", "self_driving_car"])


## Opens sketches on the laptop, and compiles and uploads them with a cable.
func from_laptop(b: ProtoBoard, which: Array) -> void:
	var chip: int = b.parts.filter(func(p): return p.kind == "esp32c3")[0].id
	b.plug(chip, main.laptop)
	main.open_laptop()
	var ide: AppIde = main.laptop.desk.ide
	main.laptop.desk.show_app("Sketchbook")
	for e in which:
		ide.open(e)
		await frames(5)
		ide.compile(true)
		await until(func(): return not ide.busy, 110)
		var said := ide._out.get_parsed_text()
		check(said.contains("Uploaded"), "%s compiles on the laptop and goes onto the board%s" % [e, "" if said.contains("Uploaded") else ": " + said.right(600)])
	main.close_laptop()
	b.unplug(chip)


func _by_itself(which: String, sketch: String, at: Vector3, time: float, fast: float) -> void:
	var f := v.make(which)
	f.put_down(World.BENCH_AT + Vector3(0.0, World.BENCH_TOP, 0.15), 0.0)
	main.player.global_position = Vector3(2.4, 0.02, at.z)
	var pieces := f.pieces.size()
	await wait(0.3)
	f.pick_up()  # so that it doesn't drive off the bench
	await upload(f.board, sketch)
	f.put_down(at, PI / 2 if which == "Robot" else 0.0)
	var way := 0.0
	var last := f.global_position
	var backed := 0
	var top := 0.0
	for i in int(time * 5):
		await wait(0.2)
		way += f.global_position.distance_to(last)
		last = f.global_position
		var ahead := -(f.global_basis.inverse() * f.sim.velocity()).z
		top = maxf(top, ahead)
		backed += int(ahead < -0.05)
		if i % 8 == 0:
			print("  %.1f s at %s  ahead %.2f m/s  yaw %.0f  %s" % [i * 0.2, f.global_position, ahead, rad_to_deg(f.global_rotation.y), f.board.looks[f.board.parts[0].id].get("trouble", "")])
	check(top > fast, "%s drives ahead by its sketch: %.2f m/s" % [which, top])
	check(backed > 0, "it backs off from what is in its way")
	check(way > 1.0, "it gets about: %.1f m" % way)
	check(f.pieces.size() == pieces, "and nothing breaks")


## Frames run into each other: a car into another one that stands across the drive, and into a loose piece.
func clash() -> void:
	main.player.global_position = Vector3(1.4, 0.02, 13.0)
	var hit := v.make("RC car")
	var car := v.make("RC car")
	hit.put_down(Vector3(0, 0.0, 9.0), PI / 2)
	car.put_down(Vector3(0, 0.0, 12.0), 0.0)
	await wait(1.0)
	check(hit.sim.company() == 1 and car.sim.company() == 1, "far apart each moves by itself")
	var t := v.add_sender()
	t.board = car.board
	t.receiver = car.board.parts.filter(func(d): return d.kind == "rc_rx")[0].id
	t.switch_on(v)
	await wait(1.0)
	var stood := hit.global_position
	var fast := 0.0
	var sum := 0.0
	press(KEY_W)
	for i in 200:
		await frames(1)
		var speeds := [car.sim.velocity().length(), hit.sim.velocity().length()]
		if speeds[1] > 0.3:
			sum = car.sim.mass() * speeds[0] + hit.sim.mass() * speeds[1]
			break
		fast = speeds[0]
	press(KEY_W, false)
	check(car.sim.company() == 2, "close to each other they move together")
	check(fast > 1.5 and sum < car.sim.mass() * fast * 1.15, "it hits the other one with %.1f m/s: %.2f Ns before, at most %.2f after" % [fast, car.sim.mass() * fast, sum])
	await wait(1.2)
	print("  %d and %d of 13 pieces hold, joints loaded to %.2f and %.2f" % [car.pieces.size(), hit.pieces.size(), Array(car.sim.worst()).max(), Array(hit.sim.worst()).max()])
	var gap := (car.global_position - hit.global_position)
	print("  %s from %s, boxes %s" % [gap, hit.global_basis.x, car.bounds()])
	check(hit.global_position.distance_to(stood) > 0.06, "which is pushed %.2f m" % hit.global_position.distance_to(stood))
	check(hit.global_position.distance_to(car.global_position) > 0.12, "and they don't stand in each other: %.2f m" % hit.global_position.distance_to(car.global_position))
	check(car.board.sim.backlog_ms() < 60 and hit.board.sim.backlog_ms() < 60, "in real time")
	t.switch_off()

	# Taken away, the other one goes on at once.
	for f in v.frames.duplicate():  # a wheel that the crash has torn off may lie next to the car, and moves with it
		if f != hit and f != car:
			v.drop_frame(f)
	await wait(0.2)
	main.player.pick_up(hit)
	await frames(2)
	check(hit.sim.company() == 1 and car.sim.company() == 1, "picked up, it is out of it")
	var clock := car.sim.clock()
	await wait(0.5)
	check(car.sim.clock() - clock > 400, "and the car goes on: %d ms" % (car.sim.clock() - clock))
	main.player.put_down(Vector3(3.0, 0.02, 12.0))

	# Something without a board.
	var bit := v.add_frame()
	bit.add_piece({"kind": "plate_200", "at": Transform3D()})
	bit.rebuild()
	car.global_transform = Transform3D(Basis(), Vector3(0, 0.06, 12.0))
	car._start(Vector3.ZERO)
	bit.global_transform = Transform3D(Basis(Vector3.UP, PI / 2) * Basis(Vector3.RIGHT, PI / 2), Vector3(0.0, 0.05, 11.2))
	bit._start(Vector3.ZERO)
	await wait(0.6)
	var lay := bit.global_position
	t.switch_on(v)
	await wait(0.8)
	press(KEY_W)
	await wait(0.8)
	press(KEY_W, false)
	await wait(1.0)
	t.switch_off()
	check(bit.global_position.distance_to(lay) > 0.05 and bit.global_position.y > -0.01, "a loose plate goes flying as well: %.2f m" % bit.global_position.distance_to(lay))
	# One that falls on top stays there.
	car.global_transform = Transform3D(Basis(), Vector3(0, 0.06, 14.0))
	car._start(Vector3.ZERO)
	bit.global_transform = Transform3D(Basis(), Vector3(0, 0.45, 14.0))
	bit._start(Vector3.ZERO)
	await wait(2.0)
	check(bit.global_position.y > 0.04 and Vector2(bit.global_position.x, bit.global_position.z - 14.0).length() < 0.15, "and it can lie on top of a car: %s" % bit.global_position)
