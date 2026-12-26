extends "res://tests/vehicles.gd"
## The plane from the shop, on the gravel strip in the field. Parts: fly (default) takes off, flies a turn by hand,
## and lands; auto does it with the autopilot's sketch; look takes pictures.
const STRIP := Vector3(-18, 0, 40)

func steps() -> void:
	v = Vehicles.of(main)
	main.bank.free_parts = true
	await wait(0.3)
	await call(OS.get_environment("HH_PART") if OS.get_environment("HH_PART") else "fly")


func hold(keys: Array, s: float) -> void:
	for k in keys:
		press(k)
	await wait(s)
	for k in keys:
		press(k, false)


func at_strip(which: String) -> Frame:
	var f := v.make(which)
	f.put_down(STRIP, -PI / 2)
	main.player.global_position = STRIP + Vector3(2, 0.02, 4)
	await wait(1.0)
	var t := v.add_sender()
	main.player.pick_up(t)
	return f


## Degrees: leaning to the right, nose up.
func leans(f: Frame) -> Vector2:
	return Vector2(-rad_to_deg(asin(f.global_basis.x.y)), rad_to_deg(asin(-f.global_basis.z.y)))


func say(f: Frame, what: String) -> void:
	var a := leans(f)
	print("  %s: at %.0f %.1f %.0f, %.1f m/s, sinks %.1f, leans %.0f, nose %.0f, heads %.0f" % [what, f.global_position.x, f.global_position.y - f.stand, f.global_position.z, f.sim.velocity().length(), -f.sim.velocity().y, a.x, a.y, rad_to_deg(atan2(-f.global_basis.z.x, f.global_basis.z.z))])


## Flies with the arrow keys for `s` seconds, as somebody would who wants it to lean and climb like that.
func pilot(f: Frame, lean: float, climb: float, s: float, until := Callable()) -> void:
	var end := Time.get_ticks_msec() + int(s * 1000)
	while Time.get_ticks_msec() < end and not (until.is_valid() and until.call()):
		var a := leans(f)
		var spin: Vector3 = f.global_basis.inverse() * f.sim.spin()
		var roll := lean - a.x + rad_to_deg(spin.z) * 0.35
		var pull := (climb - f.sim.velocity().y) * 5.0 - rad_to_deg(spin.x) * 0.4
		press(KEY_LEFT, roll < -7.0)
		press(KEY_RIGHT, roll > 7.0)
		press(KEY_DOWN, pull > 5.0)
		press(KEY_UP, pull < -5.0)
		await wait(0.04)
		if trace:
			_n += 1
			if _n % 25 == 0:
				say(f, "")
	for k in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		press(k, false)

var trace := OS.has_environment("HH_TRACE")
var _n := 0


func fly() -> void:
	var f: Frame = await at_strip("Plane")
	if trace:
		FileAccess.open("res://../build/plane.json", FileAccess.WRITE).store_string(JSON.stringify(f.definition()))
	check(absf(leans(f).x) < 1.0 and f.sim.velocity().length() < 0.05, "it stands on its three wheels")
	await tap(KEY_F)
	check(main.mode == "pilot" and v.senders[0].flies() == "plane" and v.senders[0].sticks[2] == -1.0, "the transmitter is on, and the power is off")
	press(KEY_W)
	await wait(3.0)
	press(KEY_W, false)
	var from := f.global_position
	await pilot(f, 0.0, 2.0, 6.0, func(): return height(f) > 1.0)
	var run := f.global_position - STRIP
	check(height(f) > 1.0 and absf(run.z) < 8.0, "it takes off after %.0f m" % Vector2(run.x, run.z).length())
	await pilot(f, 0.0, 2.0, 5.0)
	check(height(f) > 6.0 and absf(leans(f).x) < 25.0, "it climbs: %.0f m up at %.1f m/s, leans %.0f degrees" % [height(f), f.sim.velocity().length(), leans(f).x])
	var before := heading(f)
	await pilot(f, 35.0, 0.0, 5.0)
	var turned := rad_to_deg(angle_difference(before, heading(f)))
	check(f.whole.is_empty() and leans(f).x > 15.0, "Right turns it: by %.0f degrees in 5 s" % turned)
	await pilot(f, 0.0, 0.0, 2.0)
	await hold([KEY_S], 1.6)
	check(v.senders[0].sticks[2] == -1.0, "S takes the power away")
	await pilot(f, 0.0, -1.2, 25.0, func(): return height(f) < 0.7)
	await pilot(f, 0.0, -0.4, 4.0, func(): return f.sim.velocity().length() < 3.0)
	for i in 60:
		if f.sim.velocity().length() < 0.2:
			break
		await wait(0.2)
	check(f.whole.is_empty() and f.sim.velocity().length() < 0.3, "it lands in one piece, %.0f m away" % f.global_position.distance_to(STRIP))
	say(f, "at the end")


func height(f: Frame) -> float:
	return f.global_position.y - f.stand


func heading(f: Frame) -> float:
	return atan2(-f.global_basis.z.x, f.global_basis.z.z)
