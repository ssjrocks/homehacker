extends "res://tests/vehicles.gd"
## The drone from the shop. Parts: laptop does all of it as a player would; hover (default) uploads the sketch, takes off, holds its height, flies
## with the keys and lands; lost switches the transmitter off in the air; crash flies it into the wall; look takes pictures.
const PAD := Vector3(0, 0, 9.0)

func steps() -> void:
	v = Vehicles.of(main)
	main.bank.free_parts = true
	await wait(0.3)
	await call(OS.get_environment("HH_PART") if OS.get_environment("HH_PART") else "hover")


## The way a player does it: the sketch is opened on the laptop, compiled and uploaded with a cable, and flies.
func laptop() -> void:
	var at: Vector3 = main.laptop.global_position * Vector3(1, 0, 1) + Vector3(0, 0, 1.1)
	var t: Furniture = main.add_furniture("table_fold")
	t.put_down(at, 0.0)
	await wait(0.3)
	var f := v.make("Drone")
	f.put_down(at + Vector3(0, t._foot.end.y, 0), 0.0)
	await wait(0.5)
	await from_laptop(f.board, ["drone"])
	await wait(4.0)
	check(f.global_position.y > 0.6, "it has started on a table, %.2f m up" % f.global_position.y)
	main.player.pick_up(f)
	await wait(1.0)
	main.player.put_down(PAD)
	await wait(0.5)
	await take(f)
	await tap(KEY_SPACE)
	await wait(0.5)
	await hold(KEY_W, 2.0)
	await wait(1.5)
	var from := f.global_position
	var seen: Array = await watch(f, 6.0)
	check(seen[0] > 1.0 and seen[1] - seen[0] < 0.5 and seen[2] < 8.0, "and the drone flies with it: %.2f to %.2f m up, %.1f degrees at most" % seen)
	check(from.distance_to(f.global_position) < 0.8, "and keeps its place: %.2f m off" % from.distance_to(f.global_position))


## A drone on the path outside with the sketch on its chip, and the transmitter in hand, switched on.
func ready_to_fly() -> Frame:
	var f := v.make("Drone")
	f.put_down(PAD, PI)
	await wait(0.5)
	await upload(f.board, "drone")
	await take(f)
	return f


## The transmitter in hand, switched on.
func take(f: Frame) -> void:
	main.player.global_position = Vector3(-1.4, 0.02, 5.5)
	var t := v.add_sender()
	main.player.pick_up(t)
	await wait(5.0)  # it finds out what "at rest" is
	face(f.global_position)
	await tap(KEY_F)
	await wait(0.4)


func height(f: Frame) -> float:
	return f.global_position.y - f.stand


func tilt(f: Frame) -> float:
	return rad_to_deg(f.global_basis.y.angle_to(Vector3.UP))


## Holds a key for so long.
func hold(key: Key, s: float) -> void:
	press(key)
	await wait(s)
	press(key, false)


## Watches it for so many seconds: [lowest, highest, most degrees off level].
func watch(f: Frame, s: float) -> Array:
	var out := [INF, -INF, 0.0]
	var until := Time.get_ticks_msec() + int(s * 1000)
	while Time.get_ticks_msec() < until:
		await wait(0.05)
		out = [minf(out[0], height(f)), maxf(out[1], height(f)), maxf(out[2], tilt(f))]
	return out


func hover() -> void:
	var f: Frame = await ready_to_fly()
	var t := v.senders[0]
	var troubles: Array = f.board.parts.filter(func(d): return d.kind == "esc").map(func(d): return DriveParts.words(f.board, d, f.board.looks[d.id]))
	print("  mass %.0f g, controllers: %s" % [f.sim.mass() * 1000, troubles])
	check(main.mode == "pilot" and t.flies() == "drone", "the transmitter is on, and knows that this one flies")
	check(height(f) < 0.02 and tilt(f) < 1.0, "it stands on the ground: %.3f m, %.1f degrees" % [height(f), tilt(f)])
	await tap(KEY_SPACE)
	await wait(0.6)
	var turning: Array = f.board.parts.filter(func(d): return d.kind == "motor2212").map(func(d): return roundi(f.board.looks[d.id].level))
	check(turning.all(func(s): return absf(s) > 5) and height(f) < 0.05, "Space starts the motors, still on the ground: %s turns a second" % [turning])
	var clock := f.sim.clock()
	var real := Time.get_ticks_msec()
	await hold(KEY_W, 3.0)
	await wait(1.5)
	var up := height(f)
	print("  W for 3 s: %.2f m up, tilt %.1f" % [up, tilt(f)])
	if not await need(up > 1.2 and up < 4.5 and tilt(f) < 5.0, "W lets it rise: %.2f m" % up):
		return
	var from := f.global_position
	var seen: Array = await watch(f, 12.0)
	var pace := (f.sim.clock() - clock) / float(Time.get_ticks_msec() - real)
	print("  12 s without a key: up to %.1f degrees" % seen[2])
	check(seen[1] - seen[0] < 0.5 and seen[2] < 8.0, "it hovers for 12 s between %.2f and %.2f m" % [seen[0], seen[1]])
	check(from.distance_to(f.global_position) < 0.8, "and stays in its place, in a wind of %.1f m/s: %.2f m off" % [Game.wind.length(), from.distance_to(f.global_position)])
	check(pace > 0.9, "in real time: %.2f" % pace)
	from = f.global_position
	var ahead := -f.global_basis.z
	press(KEY_UP)
	await wait(1.2)
	var leans := tilt(f)
	press(KEY_UP, false)
	await wait(2.5)
	var gone := f.global_position - from
	print("  Up for 1.2 s: leans %.1f degrees, went %s, ahead %.2f" % [leans, gone, gone.dot(ahead)])
	check(leans > 5.0 and gone.dot(ahead) > 0.6 and tilt(f) < 6.0 and f.sim.velocity().length() < 0.6, "the arrow key flies it ahead, and it levels out again")
	var yaw := f.global_rotation.y
	await hold(KEY_D, 1.0)
	await wait(0.5)
	var turned := rad_to_deg(wrapf(f.global_rotation.y - yaw, -PI, PI))
	check(turned < -25.0, "D turns it to the right: %.0f degrees" % turned)
	press(KEY_S)
	for i in 100:
		await wait(0.1)
		if height(f) < 0.03:
			break
	await wait(0.5)
	await tap(KEY_SPACE)
	press(KEY_S, false)
	await wait(1.5)
	check(height(f) < 0.05 and tilt(f) < 12.0 and f.whole.is_empty(), "S brings it down in one piece: %.2f m, %.0f degrees" % [height(f), tilt(f)])
	check(absf(f.sim.shafts()[0]) < 30.0, "Space stops the motors")


## The transmitter goes off while it is up: it has to come down by itself.
func lost() -> void:
	var f: Frame = await ready_to_fly()
	await tap(KEY_SPACE)
	await wait(0.5)
	await hold(KEY_W, 2.5)
	await wait(0.5)
	var up := height(f)
	await tap(KEY_F)
	check(main.mode == "walk" and up > 1.2, "F switches the transmitter off, %.1f m up" % up)
	var fastest := 0.0
	var until := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < until and absf(f.sim.shafts()[0]) > 20.0 or Time.get_ticks_msec() < until - 19000:
		await wait(0.05)
		fastest = maxf(fastest, -f.sim.velocity().y)
	check(height(f) < 0.1 and fastest < 1.8 and f.whole.is_empty(), "it sinks slowly, %.1f m/s at most, and lands whole" % fastest)
	check(absf(f.sim.shafts()[0]) < 30.0, "and its motors stop by themselves")


## Into the garage's wall with full speed: propellers come off, and the repair puts them back.
func crash() -> void:
	var f: Frame = await ready_to_fly()
	await tap(KEY_SPACE)
	await wait(0.5)
	await hold(KEY_W, 1.6)
	await wait(1.0)
	f._start(Vector3.ZERO)
	press(KEY_SHIFT)
	press(KEY_DOWN)
	for i in 160:
		await wait(0.05)
		if f.whole:
			break
	press(KEY_DOWN, false)
	press(KEY_SHIFT, false)
	await tap(KEY_SPACE)
	await wait(4.0)
	await tap(KEY_F)
	check(not f.whole.is_empty() and v.frames.size() > 1, "the wall breaks something off: %d frames lie about" % v.frames.size())
	var lost_: Array = v.frames.filter(func(o): return o != f).map(func(o): return o.pieces.map(func(p): return p.kind))
	print("  came off: %s" % [lost_])
	check(v.frames.all(func(o): return o.global_position.y > -0.05), "nothing falls through the ground")
	var all: int = f.whole.pieces.size() if f.whole else 0
	v.repair(f)
	check(f.pieces.size() == all, "the repair puts everything back: %d of %d" % [f.pieces.size(), all])


func look() -> void:
	var f: Frame = await ready_to_fly()
	v.senders[0].switch_off()
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.fov = 40
	cam.make_current()
	for p in [["above", Vector3(0.35, 0.45, 0.6)], ["side", Vector3(-0.55, 0.1, 0.35)], ["board", Vector3(0.0, 0.32, 0.12)], ["below", Vector3(0.25, -0.25, 0.3)]]:
		if p[0] == "below":
			f._start(Vector3.ZERO)
			f.held = true
			f.global_position.y += 0.5
		cam.global_position = f.global_position + p[1]
		cam.look_at(f.global_position + Vector3(0, 0.01, 0))
		await wait(0.2)
		await shot("d_" + p[0])
	f.held = false
	f.put_down(PAD, PI)
	main.player.cam.make_current()
	var ed := v.editor
	ed.open(f)
	await wait(0.5)
	await shot("d_editor")
	ed.close()
	await wait(5.0)
	face(f.global_position)
	await tap(KEY_F)
	await tap(KEY_SPACE)
	await wait(0.5)
	await hold(KEY_W, 1.8)
	await wait(1.0)
	await shot("d_pilot")
	await tap(KEY_C)
	press(KEY_UP)
	await wait(0.9)
	await shot("d_chase")
	press(KEY_UP, false)
	cam.make_current()
	cam.global_position = f.global_position + Vector3(0.5, 0.25, 0.7)
	cam.look_at(f.global_position)
	await shot("d_flying")
