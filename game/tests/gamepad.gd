extends "res://tests/kit.gd"
## Played with a controller that isn't there: this sends what one would send. HH_PART picks walk, hands, hints, unplugged, settings, shaking or look.

var pad: Gamepad
var p: Player


func steps() -> void:
	p = main.player
	for a in main.addons:
		if a is Gamepad:
			pad = a
	await need(OS.get_environment("HH_PAD") == str(CONTROLLER), "the test's own controller is the only one that counts")
	var part := OS.get_environment("HH_PART")
	for s in parts():
		if part in ["", s]:
			print("  -- " + s)
			await call(s)
			await pad_rest()


func parts() -> Array:
	return ["walk", "hands", "hints", "unplugged", "settings", "shaking", "look"]


func pace() -> float:
	return Vector2(p.velocity.x, p.velocity.z).length()


## What a label shows, which is not always what its text says.
func shown(l: Control) -> String:
	return l.atr(l.text)


func start_at(at: Vector3, yaw := 0.0) -> void:
	p.global_position = at
	p.velocity = Vector3.ZERO
	p.look(yaw, 0.0)
	await frames(5)


# ---- the parts

func walk() -> void:
	await start_at(Vector3(0, 0.02, 6.0), PI)  # out on the drive, looking away from the garage
	pad_left(Vector2(0, -0.12))
	await wait(0.4)
	check(pace() < 0.02, "a stick that is a little off its middle does nothing (%.2f m/s)" % pace())
	pad_left(Vector2(0, -1))
	await wait(0.7)
	var full := pace()
	check(absf(full - Player.WALK) < 0.1, "a stick pushed all the way walks as W does (%.2f m/s)" % full)
	check(p.velocity.z > 2.0, "to where the player looks")
	pad_left(Vector2(0, -0.6))
	await wait(0.7)
	check(pace() > 0.25 * full and pace() < 0.75 * full, "pushed half-way it walks slowly (%.2f m/s)" % pace())
	pad_left(Vector2(0, -1))
	await pad_tap(JOY_BUTTON_LEFT_STICK)
	await wait(0.6)
	check(absf(pace() - Player.RUN) < 0.3, "pressing the stick runs, and goes on without holding it (%.2f m/s)" % pace())
	pad_left(Vector2.ZERO)
	await wait(0.6)
	check(pace() < 0.1 and not Input.is_physical_key_pressed(KEY_SHIFT), "until it is let go")
	await start_at(Vector3(0, 0.02, 6.0), PI)
	pad_left(Vector2(0, -1))
	pad_button(JOY_BUTTON_LEFT_SHOULDER)
	await wait(0.7)
	check(absf(pace() - Player.RUN) < 0.3, "LB runs while it is held")
	pad_button(JOY_BUTTON_LEFT_SHOULDER, false)
	await wait(0.6)
	check(absf(pace() - Player.WALK) < 0.2, "and no longer")
	pad_left(Vector2.ZERO)
	await wait(0.5)
	pad_button(JOY_BUTTON_A)
	var up := await until(func(): return p.global_position.y > 0.2, 1.0)
	pad_button(JOY_BUTTON_A, false)
	check(up, "A jumps")
	await wait(1.0)
	# Looking.
	var yaw := p.rotation.y
	pad_right(Vector2(1, 0))
	await wait(0.4)
	pad_right(Vector2.ZERO)
	await frames(3)
	var fast := absf(wrapf(yaw - p.rotation.y, -PI, PI))
	check(wrapf(yaw - p.rotation.y, -PI, PI) > 0.7, "the right stick turns the head to the right (%.0f degrees in 0.4 s)" % rad_to_deg(fast))
	yaw = p.rotation.y
	pad_right(Vector2(0.5, 0))
	await wait(0.4)
	pad_right(Vector2.ZERO)
	await frames(3)
	var slow := absf(wrapf(yaw - p.rotation.y, -PI, PI))
	check(slow > 0.02 and slow < fast * 0.35, "and much more slowly when it is only half-way (%.0f degrees)" % rad_to_deg(slow))
	var pitch := p._pitch
	pad_right(Vector2(0, -1))
	await wait(0.3)
	pad_right(Vector2.ZERO)
	await frames(3)
	check(p._pitch > pitch + 0.3, "up is up")
	p.look(p.rotation.y, 0.0)
	# A closer look.
	pad_axis(JOY_AXIS_TRIGGER_LEFT, 1.0)
	var close := await until(func(): return p.zoom > 3.9, 2.0)
	check(close and p.zooming, "LT looks closer (%.1f times)" % p.zoom)
	await pad_tap(JOY_BUTTON_DPAD_UP)
	check(await until(func(): return p.zoom > 5.9, 2.0), "D-pad up: closer still (%.1f times)" % p.zoom)
	yaw = p.rotation.y
	pad_right(Vector2(1, 0))
	await wait(0.4)
	pad_right(Vector2.ZERO)
	await frames(3)
	check(absf(wrapf(yaw - p.rotation.y, -PI, PI)) < fast * 0.4, "and the head turns more slowly then")
	pad_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	check(await until(func(): return p.zoom == 1.0, 2.0) and not p.zooming, "until it is let go")


func hands() -> void:
	var box: Carryable = main.boards[0]
	box.put_down(Vector3(0.6, 0.02, -0.4), 0.0)
	await start_at(Vector3(0.6, 0.02, 0.8))
	face(box.global_position)
	await wait(0.3)
	await need(p.target == box, "looking at the board")
	await pad_tap(JOY_BUTTON_Y)
	check(p.held == box, "Y picks it up")
	await wait(0.3)
	await pad_tap(JOY_BUTTON_Y)
	check(p.held == null and box.global_position.distance_to(Vector3(0.6, 0, -0.4)) < 0.6, "and puts it down")
	await wait(0.4)
	face(box.global_position)
	await wait(0.2)
	await pad_tap(JOY_BUTTON_Y)
	p.look(p.rotation.y, 0.6)
	await wait(0.3)
	var before := box.global_position
	await pad_tap(JOY_BUTTON_B)
	await wait(0.8)
	check(p.held == null and box.global_position.distance_to(before) > 0.4, "B lets go of it in the air, and it falls")
	# Furniture turns with the D-pad and RB.
	var chair: Furniture = main.add_furniture("stool") if Goods.FURNITURE.has("stool") else main.add_furniture(Goods.FURNITURE.keys()[0])
	await start_at(Vector3(0, 0.02, 8.0), PI)
	p.pick_up(chair)
	await wait(0.4)
	var turn := chair.turn
	await pad_tap(JOY_BUTTON_DPAD_RIGHT)
	check(chair.turn > turn + 0.1, "the D-pad turns furniture a little")
	turn = chair.turn
	pad_button(JOY_BUTTON_DPAD_LEFT)
	await wait(1.0)
	pad_button(JOY_BUTTON_DPAD_LEFT, false)
	check(chair.turn < turn - 0.4, "and goes on while it is held (%.0f degrees in a second)" % rad_to_deg(turn - chair.turn))
	turn = chair.turn
	await pad_tap(JOY_BUTTON_RIGHT_SHOULDER)
	check(absf(chair.turn - turn - PI / 4) < 0.01, "RB by an eighth")
	await pad_tap(JOY_BUTTON_Y)
	check(p.held == null, "Y puts it there")
	# Holding X keeps pumping.
	var r: RocketNode = main.rocket
	r.put_down(World.PAD_AT, 0.0)
	await wait(0.3)
	var pump: Usable
	for u in main.world.find_children("*", "StaticBody3D", true, false) + main.find_children("*", "StaticBody3D", true, false):
		if u is Usable and u.title == "pump":
			pump = u
	await start_at(pump.global_position + Vector3(0.0, 0.02, 1.3) - Vector3(0, pump.global_position.y, 0))
	face(pump.global_position + Vector3(0, 0.3, 0))
	await wait(0.3)
	var had := r.gauge()
	pad_button(JOY_BUTTON_X)
	await wait(2.0)
	pad_button(JOY_BUTTON_X, false)
	check(r.gauge() > had + 0.5, "holding X keeps pumping (%.1f bar)" % r.gauge())
	# The menu.
	await start_at(Vector3(0, 0.02, 6.0), PI)
	await pad_tap(JOY_BUTTON_START)
	check(main.mode == "menu", "Menu opens the menu")
	var carry := button(main._menu, "Carry on")
	await point_at(carry)
	await pad_tap(JOY_BUTTON_A)
	check(main.mode == "walk" and not main._menu.visible, "the left stick moves a pointer there, and A clicks")
	await pad_tap(JOY_BUTTON_START)
	await pad_tap(JOY_BUTTON_B)
	check(main.mode == "walk", "B leaves it")
	# The laptop opens and closes.
	main.laptop.put_down(Vector3(-0.72, World.BENCH_TOP, -2.52), 0.0)
	await start_at(Vector3(-0.72, 0.02, -1.3))
	face(main.laptop.global_position + Vector3(0, 0.1, 0))
	await wait(0.3)
	await pad_tap(JOY_BUTTON_X)
	check(main.mode == "laptop", "X opens the laptop")
	await pad_tap(JOY_BUTTON_B)
	check(main.mode == "walk", "B closes it")


## Steers the pointer to a point of the screen with the stick alone, as a thumb would.
func point_to(at: Vector2, near := 5.0, most := 8.0) -> bool:
	var ok := await until(func():
		var to: Vector2 = at - pad.pointer.at
		var far := to.length()
		pad_left(Vector2.ZERO if far < near else to.normalized() * clampf(far / 200.0, 0.32, 1.0))
		return far < near, most)
	await pad_rest()
	if not ok:
		print("  the pointer didn't get to %s, it is at %s" % [at, pad.pointer.at])
	return ok


func point_at(c: Control) -> bool:
	return await point_to(c.get_global_rect().get_center())


func hints() -> void:
	var box: Carryable = main.boards[0]
	box.put_down(Vector3(0.6, 0.02, -0.4), 0.0)
	await start_at(Vector3(0.6, 0.02, 0.8))
	face(box.global_position)
	await tap(KEY_1)
	await wait(0.2)
	var l: Label = main._prompt
	check("E  pick up" in shown(l) and "F  " in shown(l), "with the keyboard: " + shown(l))
	pad_left(Vector2(0.0, -0.5))
	await frames(2)
	pad_left(Vector2.ZERO)
	await frames(3)
	face(box.global_position)
	await frames(8)
	check("Y  pick up" in shown(l) and "X  " in shown(l), "with the controller: " + shown(l))
	check("E  pick up" in l.text, "the text underneath stays as it was")
	await tap(KEY_1)
	check("E  pick up" in shown(l) and not Gamepad.on, "back at once with a key: " + shown(l))
	pad_left(Vector2(0.1, 0.05))
	await frames(4)
	check(not Gamepad.on, "a stick that isn't quite at rest doesn't take over")
	pad_button(JOY_BUTTON_DPAD_UP)
	pad_button(JOY_BUTTON_DPAD_UP, false)
	await frames(3)
	check(Gamepad.on, "a button does")
	var e := InputEventMouseMotion.new()
	e.relative = Vector2(3, 0)
	e.screen_relative = e.relative
	Input.parse_input_event(e)
	await frames(3)
	check(Gamepad.on, "a mouse that somebody bumped into doesn't")
	for i in 5:
		e = e.duplicate()
		e.relative = Vector2(9, 0)
		e.screen_relative = e.relative
		Input.parse_input_event(e)
		await frames(1)
	check(not Gamepad.on, "a mouse that is moved does")
	pad_button(JOY_BUTTON_DPAD_UP)
	pad_button(JOY_BUTTON_DPAD_UP, false)
	await frames(3)
	pad.letters = "playstation"
	Gamepad.words.say_anew()
	check("Triangle  pick up" in shown(l) and "Square  " in shown(l), "on a PlayStation controller: " + shown(l))
	pad.letters = "nintendo"
	Gamepad.words.say_anew()
	check("X  pick up" in shown(l) and "Y  " in shown(l), "on a Nintendo one, by what is printed on it: " + shown(l))
	pad.letters = "auto"
	Gamepad.words.say_anew()
	var w := Gamepad.words
	for t in [["Press C to fly along.", "Press View to fly along."], ["RC car: E puts it on the floor. Then take the transmitter next to you and press F.", "RC car: Y puts it on the floor. Then take the transmitter next to you and press X."],
			["Camera (on):   E  take it off      F  switch it off      R  turn it      mouse wheel  tilt it", "Camera (on):   Y  take it off      X  switch it off      RB  turn it      D-pad  tilt it"],
			["Walk with [b]W A S D[/b] and look around with the mouse. Put it on and press [b]F[/b].", "Walk with [b]the left stick[/b] and look around with the right one. Put it on and press [b]X[/b]."],
			["Ohms, C to E", "Ohms, C to E"], ["A wire is missing: the transistor's E has to go to minus.", "A wire is missing: the transistor's E has to go to minus."],
			["9.0 V   1.2 A   62 F  each", "9.0 V   1.2 A   62 F  each"], ["Keep F pressed until it says 5.", "Keep X pressed until it says 5."],
			["Pick it up with E, look at the ring, and press E when it turns green.", "Pick it up with Y, look at the ring, and press Y when it turns green."]]:
		check(w.put(t[0]) == t[1], w.put(t[0]))
	w.where = "pilot"
	for k in Transmitter.KEYS:
		var says := w.put(Transmitter.KEYS[k])
		check("stick" in says and "View  camera" in says and not says.contains("Shift") and not says.contains("Tab") and not says.contains("W S") and not says.contains("Arrows"), says)
	var toy := w.put(ToyRemote.HELP)
	check(toy.begins_with("Left stick  drive") and not toy.contains("W S") and not toy.contains("A D"), toy)
	w.where = "walk"
	var began := Time.get_ticks_usec()
	w.say_anew()
	print("  changing all texts takes %.1f ms" % ((Time.get_ticks_usec() - began) / 1000.0))


func unplugged() -> void:
	await start_at(Vector3(0, 0.02, 6.0), PI)
	pad_left(Vector2(0, -1))
	pad_button(JOY_BUTTON_LEFT_SHOULDER)
	await wait(0.6)
	check(pace() > 5.0, "running")
	Input.joy_connection_changed.emit(CONTROLLER, false)
	await wait(0.6)
	check(pace() < 0.1, "the controller's battery dies: the player stands still")
	check(not Input.is_physical_key_pressed(KEY_SHIFT) and not Gamepad.on, "no key stays down, and the hints name keys again")
	check(main._toast.visible and "controller is gone" in main._toast.text, main._toast.text)
	await tap(KEY_ESCAPE)
	check(main.mode == "menu", "the keyboard works")
	await tap(KEY_ESCAPE)
	Input.joy_connection_changed.emit(CONTROLLER, true)
	await frames(3)
	await start_at(Vector3(0, 0.02, 6.0), PI)
	pad_left(Vector2(0, -1))
	await wait(0.6)
	check(absf(pace() - Player.WALK) < 0.2, "it comes back, and walks at once")
	# Whoever plays another game with the same controller shouldn't walk about in here.
	pad.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await wait(0.6)
	check(pace() < 0.1, "with another window in front it stands still")
	pad_left(Vector2(0, -0.9))
	await wait(0.4)
	check(pace() < 0.1, "and takes nothing from the controller")
	pad.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	pad_left(Vector2(0, -1))
	await wait(0.6)
	check(pace() > 2.0, "until the game is in front again")
	pad_left(Vector2.ZERO)
	await wait(0.4)
	# A real one that is plugged in while tests run.
	pad_axis(JOY_AXIS_LEFT_Y, -1.0, 0)
	pad_button(JOY_BUTTON_START, true, 0)
	await wait(0.4)
	check(pace() < 0.1 and main.mode == "walk", "another controller doesn't disturb a test")
	pad_axis(JOY_AXIS_LEFT_Y, 0.0, 0)
	pad_button(JOY_BUTTON_START, false, 0)


func settings() -> void:
	await start_at(Vector3(0, 0.02, 6.0), PI)
	await pad_tap(JOY_BUTTON_START)
	await point_at(button(main._menu, "Controller"))
	await pad_tap(JOY_BUTTON_A)
	check(pad.page._back.visible, "the menu has a page for the controller")
	var made: Dictionary = pad.page._made
	await point_at(made.inverted)
	await pad_tap(JOY_BUTTON_A)
	check(pad.inverted, "a click turns up and down round")
	await point_at(made.mode)
	await pad_tap(JOY_BUTTON_A)
	await pad_tap(JOY_BUTTON_DPAD_DOWN)
	await pad_tap(JOY_BUTTON_DPAD_DOWN)
	await pad_tap(JOY_BUTTON_A)
	check(pad.mode == 1, "a list drops down, and the D-pad and A choose mode 1")
	# A slider, dragged.
	var knob: HSlider = made.speed
	var r := knob.get_global_rect()
	await point_to(Vector2(r.position.x + 8 + (r.size.x - 16) * knob.get_as_ratio(), r.get_center().y), 3.0)
	pad_button(JOY_BUTTON_A)
	await frames(3)
	await point_to(Vector2(r.end.x - 4, r.get_center().y))
	pad_button(JOY_BUTTON_A, false)
	await frames(3)
	check(pad.speed > 2.0, "a slider is dragged with A held: %.2f" % pad.speed)
	await pad_tap(JOY_BUTTON_B)
	check(not pad.page._back.visible and main.mode == "menu", "B goes back to the menu")
	await pad_tap(JOY_BUTTON_B)
	check(main.mode == "walk", "and once more to the garage")
	p.look(p.rotation.y, 0.0)
	pad_right(Vector2(0, -1))
	await wait(0.2)
	await pad_rest()
	check(p._pitch < -0.2, "up is down now")
	pad.swapped = true
	pad_right(Vector2(0, -1))
	await wait(0.6)
	check(pace() > 2.0, "with the sticks swapped the right one walks")
	pad.dead = 0.4
	pad_right(Vector2(0, -0.35))
	await wait(0.6)
	check(pace() < 0.05, "a larger dead zone takes more")
	await pad_rest()
	# It is there again after loading, and an old garage without it loads as well.
	main.save()
	var again := await garage()
	var it: Gamepad = again.addons.filter(func(a): return a is Gamepad)[0]
	check(it.inverted and it.swapped and it.mode == 1 and it.dead == 0.4 and it.speed > 2.0, "all of it is saved")
	it.from_save({})
	check(not it.inverted and not it.swapped and it.mode == 2 and it.shakes, "a garage that doesn't know it gets what is usual")
	await gone(again)
	pad.from_save({})
	pad_left(Vector2(0, -1))
	await wait(0.6)
	check(pace() > 2.0, "and the first garage still listens")


func shaking() -> void:
	await start_at(Vector3(0, 0.02, 6.0), PI)
	pad_left(Vector2(0, -1))
	await wait(0.5)
	await pad_rest()
	pad_button(JOY_BUTTON_A)
	await wait(0.1)
	pad_button(JOY_BUTTON_A, false)
	await wait(1.2)
	check(pad.shook == 0.0, "walking and hopping don't shake it")
	p.global_position.y = 2.6
	await until(func(): return pad.shook > 0.0, 2.0)
	check(pad.shook > 0.2 and Input.get_joy_vibration_strength(CONTROLLER).y > 0.0, "jumping down from 2.6 m does: %.2f" % pad.shook)
	await wait(0.6)
	pad.shook = 0.0
	var v := Vehicles.of(main)
	var f := v.make("RC car")
	f.put_down(Vector3(0, 0, 6.0), 0.0)
	p.global_position = Vector3(-1.4, 0.02, 7.0)
	p.velocity = Vector3.ZERO
	p.pick_up(v.add_sender())
	await wait(0.8)
	await pad_tap(JOY_BUTTON_X)
	pad_left(Vector2(0, -0.5))
	await wait(0.7)
	check(pad.shook == 0.0, "driving off doesn't")
	await pad_rest()
	await wait(2.5)
	pad.shook = 0.0
	f.global_position.y += 1.2
	f._start(Vector3.ZERO)
	await until(func(): return pad.shook > 0.0, 2.0)
	check(pad.shook > 0.2, "a car that comes down hard does: %.2f" % pad.shook)
	pad.shakes = false
	Input.stop_joy_vibration(CONTROLLER)
	pad.shake(1.0)
	check(Input.get_joy_vibration_strength(CONTROLLER) == Vector2.ZERO, "and not when it is switched off")
	pad.shakes = true


func look() -> void:
	var box: Carryable = main.boards[0]
	box.put_down(Vector3(0.6, 0.02, -0.4), 0.0)
	await start_at(Vector3(0.6, 0.02, 0.8))
	pad_button(JOY_BUTTON_DPAD_UP)
	pad_button(JOY_BUTTON_DPAD_UP, false)
	face(box.global_position)
	await wait(0.5)
	await shot("gamepad_prompt")
	await pad_tap(JOY_BUTTON_START)
	await point_at(button(main._menu, "Carry on"))
	await shot("gamepad_menu")
	await pad_tap(JOY_BUTTON_B)
