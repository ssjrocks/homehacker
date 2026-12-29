extends "res://tests/drone.gd"
## Everything that is steered, with a controller that isn't there. HH_PART picks car, bot, hover, power, scooter or drive_look.

var pad: Gamepad


func steps() -> void:
	v = Vehicles.of(main)
	main.bank.free_parts = true
	for a in main.addons:
		if a is Gamepad:
			pad = a
	await wait(0.3)
	var part := OS.get_environment("HH_PART")
	for s in ["car", "bot", "fly", "power", "ride", "drive_look"]:
		if part in ["", s]:
			print("  -- " + s)
			await call(s)
			await pad_rest()


## Something to drive on the concrete in front of the garage, and the transmitter in hand, switched on with X.
func on_the_drive(what: String) -> Frame:
	var f := v.make(what)
	f.put_down(Vector3(0, 0, 3.4), PI)
	main.player.global_position = Vector3(-1.4, 0.02, 2.5)
	main.player.pick_up(v.add_sender())
	await wait(0.6)
	face(f.global_position)
	await pad_tap(JOY_BUTTON_X)
	await wait(1.0)
	await need(main.mode == "pilot" and v.senders[0].board == f.board, "X switches the transmitter on for the %s" % what)
	return f


func again(f: Frame) -> void:
	await pad_rest()
	f.put_down(Vector3(0, 0, 3.4), PI)
	await wait(1.0)


func kmh(f: Frame) -> float:
	return f.sim.velocity().length() * 3.6


## The width of the pulses that a receiver gives on a channel is what the car gets to know, so that is looked at too.
func car() -> void:
	var f := await on_the_drive("RC car")
	var t := v.senders[0]
	pad_left(Vector2(0, -1))
	await wait(1.6)
	var full := kmh(f)
	check(t.sticks[1] == 1.0 and full > 5.0, "the left stick ahead: full power, %.1f km/h" % full)
	await again(f)
	pad_left(Vector2(0, -0.55))
	await wait(1.6)
	var half := kmh(f)
	check(half > full * 0.3 and half < full * 0.72, "pushed half-way it drives about half as fast: %.1f km/h" % half)
	await again(f)
	pad_left(Vector2(0, -0.3))
	await wait(1.6)
	check(kmh(f) < half * 0.75 and kmh(f) > 0.3, "and a little is slow: %.1f km/h" % kmh(f))
	var bends := []
	for x in [0.5, 1.0]:
		await again(f)
		pad_left(Vector2(0, -0.4))
		pad_right(Vector2(x, 0))
		await wait(0.9)
		var yaw := f.global_rotation.y
		await wait(0.5)
		bends.append(-rad_to_deg(wrapf(f.global_rotation.y - yaw, -PI, PI)))
	check(bends[0] > 5.0 and bends[1] > bends[0] * 1.6, "the right stick steers, further is tighter: %.0f and %.0f degrees in half a second" % bends)
	# As in a racing game.
	await again(f)
	pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.55)
	pad_left(Vector2(-0.8, 0))
	await wait(0.5)
	var was := f.global_rotation.y
	await wait(0.5)
	check(t.sticks[1] > 0.4 and t.sticks[1] < 0.7 and wrapf(f.global_rotation.y - was, -PI, PI) > 0.1, "with RT and the left stick too: power %.2f, %.0f degrees to the left" % [t.sticks[1], rad_to_deg(wrapf(f.global_rotation.y - was, -PI, PI))])
	pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await frames(4)
	check(t.sticks[0] < -0.5 and t.sticks[1] == 0.0, "it still steers when it only rolls along")
	await again(f)
	pad_axis(JOY_AXIS_TRIGGER_LEFT, 0.8)
	await wait(1.6)
	check((f.global_basis.inverse() * f.sim.velocity()).z > 0.3, "LT drives back")
	await again(f)
	var eye: Camera3D = t._eye
	await pad_tap(JOY_BUTTON_BACK)
	check(eye.current, "View looks from behind")
	await pad_tap(JOY_BUTTON_BACK)
	check(not eye.current, "and back")
	# Keys as ever.
	press(KEY_W)
	await wait(1.0)
	check(not Gamepad.on and absf(t.sticks[1] - 0.55) < 0.01, "W drives as it always did")
	press(KEY_W, false)
	await wait(0.6)
	# The controller is gone at full speed.
	pad_left(Vector2(0, -1))
	await wait(0.6)
	check(t.sticks[1] == 1.0, "at full power")
	Input.joy_connection_changed.emit(CONTROLLER, false)
	await wait(0.6)
	check(t.on and t.sticks[1] == 0.0, "its controller loses its battery: the transmitter's sticks go to the middle")
	check(await until(func(): return kmh(f) < 0.5, 6.0), "and the car rolls to a stop")
	# A second one to steer.
	var g := v.make("RC car")
	g.put_down(Vector3(1.0, 0, 3.4), PI)
	await wait(0.5)
	await pad_tap(JOY_BUTTON_Y)
	check(t.board == g.board, "Y goes on to the next receiver")
	await pad_tap(JOY_BUTTON_B)
	check(main.mode == "walk" and not t.on, "B switches it off")


func bot() -> void:
	var f := await on_the_drive("Battle bot")
	var t := v.senders[0]
	await wait(0.5)
	pad_left(Vector2(0, -0.55))
	await wait(1.0)
	var half := kmh(f)
	pad_left(Vector2(0, -1))
	await wait(1.0)
	check(kmh(f) > half * 1.4 and half > 0.3, "half-way and all the way: %.1f and %.1f km/h" % [half, kmh(f)])
	await again(f)
	pad_right(Vector2(1, 0))
	await wait(0.2)
	check(t.sticks[0] > 0.5 and t.sticks[1] < -0.5, "the right stick turns it on the spot")
	await again(f)
	pad_button(JOY_BUTTON_RIGHT_SHOULDER)
	await wait(0.4)
	check(f.sim.arms()[0] > 0.2, "RB lifts the fork: %.0f degrees" % rad_to_deg(f.sim.arms()[0]))
	pad_button(JOY_BUTTON_RIGHT_SHOULDER, false)
	await wait(0.6)
	check(f.sim.arms()[0] < 0.1, "until it is let go")


func fly() -> void:
	var f := v.make("Drone")
	f.put_down(PAD, PI)
	await wait(0.5)
	await upload(f.board, "drone")
	await take(f)
	var t := v.senders[0]
	await pad_tap(JOY_BUTTON_A)
	await wait(0.6)
	check(t.sticks[4] == 1.0 and height(f) < 0.05, "A starts the motors")
	check("Right stick  lean and fly" in t._keys_are.atr(t._keys_are.text), "its panel has the sticks of a drone: " + t._keys_are.atr(t._keys_are.text))
	pad_left(Vector2(0, -1))
	await wait(3.0)
	await pad_rest()
	await wait(1.5)
	check(height(f) > 1.2 and height(f) < 4.5, "the left stick lets it rise: %.1f m" % height(f))
	var most := []
	for y in [0.5, 1.0]:
		var ahead := -f.global_basis.z
		var from := f.global_position
		pad_right(Vector2(0, -y))
		await wait(1.0)
		most.append(tilt(f))
		if y == 1.0:
			check((f.global_position - from).dot(ahead) > 0.3, "the right stick ahead flies it ahead")
		await pad_rest()
		await wait(2.0)
	check(most[0] > 1.5 and most[1] > most[0] * 1.5, "it leans as far as the stick is pushed: %.1f and %.1f degrees" % most)
	var yaw := f.global_rotation.y
	pad_left(Vector2(0.7, 0))
	await wait(1.0)
	await pad_rest()
	check(wrapf(f.global_rotation.y - yaw, -PI, PI) < -0.15, "the left stick to the side turns it")
	pad.mode = 1
	pad_right(Vector2(0, -1))
	await frames(5)
	check(t.sticks[2] == 1.0 and t.sticks[1] == 0.0, "in mode 1 the right stick has the power")
	pad.mode = 2
	await pad_rest()
	await wait(1.0)
	var up := height(f)
	Input.joy_connection_changed.emit(CONTROLLER, false)
	await wait(2.0)
	check(height(f) > 0.8 and absf(height(f) - up) < 1.0 and tilt(f) < 8.0, "without the controller it hovers where it is: %.1f m" % height(f))


func power() -> void:
	var f := v.make("Plane")
	f.put_down(Vector3(0, 0, 6.0), PI)
	main.player.global_position = Vector3(-1.4, 0.02, 4.0)
	main.player.pick_up(v.add_sender())
	await wait(0.5)
	await pad_tap(JOY_BUTTON_X)
	var t := v.senders[0]
	await wait(1.3)
	check(t.flies() == "plane" and t.sticks[2] == -1.0, "a plane's power is off at first")
	pad_left(Vector2(0, -0.8))
	await wait(0.5)
	await pad_rest()
	var was: float = t.sticks[2]
	await wait(0.4)
	check(was > -0.8 and was < 0.5 and t.sticks[2] == was, "the left stick changes it, and it stays: %.2f" % was)
	pad_right(Vector2(0, 0.6))
	await frames(4)
	check(t.sticks[1] < -0.3 and t.sticks[1] > -0.8, "pulled back the nose goes up: %.2f" % t.sticks[1])


func ride() -> void:
	var a: Scooters = main.addons.filter(func(x): return x is Scooters)[0]
	var s := a.add_scooter(Transform3D(Basis(Vector3.UP, PI), Vector3(0, 0.0, 5.0)))
	main.player.global_position = Vector3(-1.2, 0.02, 5.0)
	await wait(0.3)
	face(s.global_position + Vector3(0, 0.9, 0))
	await wait(0.3)
	face(s._look.to_global(Vector3(0, 0.55, -0.5)))
	await wait(0.2)
	await pad_tap(JOY_BUTTON_X)
	await wait(0.6)
	await need(main.player.ride == s, "X gets on the scooter")
	check("RT  ride" in main._toast.text, "it says how: " + main._toast.text)
	pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.4)
	await wait(4.0)
	var slow := s.speed
	pad_axis(JOY_AXIS_TRIGGER_RIGHT, 1.0)
	await wait(4.0)
	check(slow > 3.0 and slow < 6.0 and s.speed > 9.0, "RT rides, as fast as it is pulled: %.1f and %.1f m/s" % [slow, s.speed])
	var yaw := s.rotation.y
	pad_left(Vector2(0.8, 0))
	await wait(0.5)
	pad_left(Vector2.ZERO)
	check(wrapf(s.rotation.y - yaw, -PI, PI) < -0.03, "the left stick steers to the right")
	var before := main.player.rotation.y - s.rotation.y as float
	pad_right(Vector2(-0.8, 0))
	await wait(0.4)
	pad_right(Vector2.ZERO)
	check(wrapf(main.player.rotation.y - s.rotation.y - before, -PI, PI) > 0.1, "the right one looks around")
	pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	var v0 := s.speed
	pad_axis(JOY_AXIS_TRIGGER_LEFT, 0.5)
	await wait(0.4)
	var soft := v0 - s.speed
	v0 = s.speed
	pad_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	await wait(0.4)
	check(soft > 0.5 and v0 - s.speed > soft * 1.4, "LT brakes, gently or hard: %.1f and %.1f m/s in the same time" % [soft, v0 - s.speed])
	await wait(2.5)
	check(s.speed < -0.5, "and then goes back")
	pad_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	await wait(1.0)
	await pad_tap(JOY_BUTTON_B)
	check(await until(func(): return main.player.ride == null, 3.0), "B gets off")


func drive_look() -> void:
	for what in ["RC car", "Drone"]:
		var f := v.make(what)
		f.put_down(Vector3(0, 0, 3.4), PI)
		main.player.global_position = Vector3(-1.0, 0.02, 1.8)
		main.player.pick_up(v.add_sender())
		await wait(0.6)
		await pad_tap(JOY_BUTTON_X)
		pad_left(Vector2(0, -0.2))
		await wait(1.0)
		await shot("gamepad_" + what.to_lower().replace(" ", "_"))
		await pad_rest()
		await pad_tap(JOY_BUTTON_B)
		main.player.put_down(Vector3(-2.0, 0.02, 1.8))
		v.drop_frame(f)
		await frames(5)
