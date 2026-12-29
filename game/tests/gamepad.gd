extends "res://tests/kit.gd"
## Played with a controller that isn't there: this sends what one would send. HH_PART picks walk, hands, hints, unplugged or look.

const PAD := 77  ## as HH_PAD in tools/test_game.sh

var pad: Gamepad
var p: Player


func steps() -> void:
	p = main.player
	for a in main.addons:
		if a is Gamepad:
			pad = a
	await need(OS.get_environment("HH_PAD") == str(PAD), "the test's own controller is the only one that counts")
	var part := OS.get_environment("HH_PART")
	for s in ["walk", "hands", "hints", "unplugged", "look"]:
		if part in ["", s]:
			print("  -- " + s)
			await call(s)
			await rest()


# ---- thumbs

func push(a: JoyAxis, v: float, who := PAD) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = who
	e.axis = a
	e.axis_value = v
	Input.parse_input_event(e)


func left(v: Vector2) -> void:
	push(JOY_AXIS_LEFT_X, v.x)
	push(JOY_AXIS_LEFT_Y, v.y)


func right(v: Vector2) -> void:
	push(JOY_AXIS_RIGHT_X, v.x)
	push(JOY_AXIS_RIGHT_Y, v.y)


func but(b: JoyButton, down := true, who := PAD) -> void:
	var e := InputEventJoypadButton.new()
	e.device = who
	e.button_index = b
	e.pressed = down
	e.pressure = 1.0 if down else 0.0
	Input.parse_input_event(e)


func hit(b: JoyButton) -> void:
	but(b)
	await frames(3)
	but(b, false)
	await frames(3)


func rest() -> void:
	left(Vector2.ZERO)
	right(Vector2.ZERO)
	push(JOY_AXIS_TRIGGER_LEFT, 0.0)
	push(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await frames(3)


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
	left(Vector2(0, -0.12))
	await wait(0.4)
	check(pace() < 0.02, "a stick that is a little off its middle does nothing (%.2f m/s)" % pace())
	left(Vector2(0, -1))
	await wait(0.7)
	var full := pace()
	check(absf(full - Player.WALK) < 0.1, "a stick pushed all the way walks as W does (%.2f m/s)" % full)
	check(p.velocity.z > 2.0, "to where the player looks")
	left(Vector2(0, -0.6))
	await wait(0.7)
	check(pace() > 0.25 * full and pace() < 0.75 * full, "pushed half-way it walks slowly (%.2f m/s)" % pace())
	left(Vector2(0, -1))
	await hit(JOY_BUTTON_LEFT_STICK)
	await wait(0.6)
	check(absf(pace() - Player.RUN) < 0.3, "pressing the stick runs, and goes on without holding it (%.2f m/s)" % pace())
	left(Vector2.ZERO)
	await wait(0.6)
	check(pace() < 0.1 and not Input.is_physical_key_pressed(KEY_SHIFT), "until it is let go")
	await start_at(Vector3(0, 0.02, 6.0), PI)
	left(Vector2(0, -1))
	but(JOY_BUTTON_LEFT_SHOULDER)
	await wait(0.7)
	check(absf(pace() - Player.RUN) < 0.3, "LB runs while it is held")
	but(JOY_BUTTON_LEFT_SHOULDER, false)
	await wait(0.6)
	check(absf(pace() - Player.WALK) < 0.2, "and no longer")
	left(Vector2.ZERO)
	await wait(0.5)
	but(JOY_BUTTON_A)
	var up := await until(func(): return p.global_position.y > 0.2, 1.0)
	but(JOY_BUTTON_A, false)
	check(up, "A jumps")
	await wait(1.0)
	# Looking.
	var yaw := p.rotation.y
	right(Vector2(1, 0))
	await wait(0.4)
	right(Vector2.ZERO)
	await frames(3)
	var fast := absf(wrapf(yaw - p.rotation.y, -PI, PI))
	check(wrapf(yaw - p.rotation.y, -PI, PI) > 0.7, "the right stick turns the head to the right (%.0f degrees in 0.4 s)" % rad_to_deg(fast))
	yaw = p.rotation.y
	right(Vector2(0.5, 0))
	await wait(0.4)
	right(Vector2.ZERO)
	await frames(3)
	var slow := absf(wrapf(yaw - p.rotation.y, -PI, PI))
	check(slow > 0.02 and slow < fast * 0.35, "and much more slowly when it is only half-way (%.0f degrees)" % rad_to_deg(slow))
	var pitch := p._pitch
	right(Vector2(0, -1))
	await wait(0.3)
	right(Vector2.ZERO)
	await frames(3)
	check(p._pitch > pitch + 0.3, "up is up")
	p.look(p.rotation.y, 0.0)
	# A closer look.
	push(JOY_AXIS_TRIGGER_LEFT, 1.0)
	var close := await until(func(): return p.zoom > 3.9, 2.0)
	check(close and p.zooming, "LT looks closer (%.1f times)" % p.zoom)
	await hit(JOY_BUTTON_DPAD_UP)
	check(await until(func(): return p.zoom > 5.9, 2.0), "D-pad up: closer still (%.1f times)" % p.zoom)
	yaw = p.rotation.y
	right(Vector2(1, 0))
	await wait(0.4)
	right(Vector2.ZERO)
	await frames(3)
	check(absf(wrapf(yaw - p.rotation.y, -PI, PI)) < fast * 0.4, "and the head turns more slowly then")
	push(JOY_AXIS_TRIGGER_LEFT, 0.0)
	check(await until(func(): return p.zoom == 1.0, 2.0) and not p.zooming, "until it is let go")


func hands() -> void:
	var box: Carryable = main.boards[0]
	box.put_down(Vector3(0.6, 0.02, -0.4), 0.0)
	await start_at(Vector3(0.6, 0.02, 0.8))
	face(box.global_position)
	await wait(0.3)
	await need(p.target == box, "looking at the board")
	await hit(JOY_BUTTON_Y)
	check(p.held == box, "Y picks it up")
	await wait(0.3)
	await hit(JOY_BUTTON_Y)
	check(p.held == null and box.global_position.distance_to(Vector3(0.6, 0, -0.4)) < 0.6, "and puts it down")
	await wait(0.4)
	face(box.global_position)
	await wait(0.2)
	await hit(JOY_BUTTON_Y)
	p.look(p.rotation.y, 0.6)
	await wait(0.3)
	var before := box.global_position
	await hit(JOY_BUTTON_B)
	await wait(0.8)
	check(p.held == null and box.global_position.distance_to(before) > 0.4, "B lets go of it in the air, and it falls")
	# Furniture turns with the D-pad and RB.
	var chair: Furniture = main.add_furniture("stool") if Goods.FURNITURE.has("stool") else main.add_furniture(Goods.FURNITURE.keys()[0])
	await start_at(Vector3(0, 0.02, 8.0), PI)
	p.pick_up(chair)
	await wait(0.4)
	var turn := chair.turn
	await hit(JOY_BUTTON_DPAD_RIGHT)
	check(chair.turn > turn + 0.1, "the D-pad turns furniture a little")
	turn = chair.turn
	but(JOY_BUTTON_DPAD_LEFT)
	await wait(1.0)
	but(JOY_BUTTON_DPAD_LEFT, false)
	check(chair.turn < turn - 0.4, "and goes on while it is held (%.0f degrees in a second)" % rad_to_deg(turn - chair.turn))
	turn = chair.turn
	await hit(JOY_BUTTON_RIGHT_SHOULDER)
	check(absf(chair.turn - turn - PI / 4) < 0.01, "RB by an eighth")
	await hit(JOY_BUTTON_Y)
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
	but(JOY_BUTTON_X)
	await wait(2.0)
	but(JOY_BUTTON_X, false)
	check(r.gauge() > had + 0.5, "holding X keeps pumping (%.1f bar)" % r.gauge())
	# The menu.
	await start_at(Vector3(0, 0.02, 6.0), PI)
	await hit(JOY_BUTTON_START)
	check(main.mode == "menu", "Menu opens the menu")
	var carry := button(main._menu, "Carry on")
	await point_at(carry)
	await hit(JOY_BUTTON_A)
	check(main.mode == "walk" and not main._menu.visible, "the left stick moves a pointer there, and A clicks")
	await hit(JOY_BUTTON_START)
	await hit(JOY_BUTTON_B)
	check(main.mode == "walk", "B leaves it")
	# The laptop opens and closes.
	main.laptop.put_down(Vector3(-0.72, World.BENCH_TOP, -2.52), 0.0)
	await start_at(Vector3(-0.72, 0.02, -1.3))
	face(main.laptop.global_position + Vector3(0, 0.1, 0))
	await wait(0.3)
	await hit(JOY_BUTTON_X)
	check(main.mode == "laptop", "X opens the laptop")
	await hit(JOY_BUTTON_B)
	check(main.mode == "walk", "B closes it")


## Steers the pointer onto a control with the stick alone, as a thumb would.
func point_at(c: Control, most := 6.0) -> bool:
	var ok := await until(func():
		var to: Vector2 = c.get_global_rect().get_center() - pad.pointer.at
		var far := to.length()
		left(Vector2.ZERO if far < 6.0 else to.normalized() * clampf(far / 200.0, 0.32, 1.0))
		return far < 6.0, most)
	await rest()
	if not ok:
		print("  the pointer didn't get to %s, it is at %s" % [c.get_global_rect(), pad.pointer.at])
	return ok


func hints() -> void:
	var box: Carryable = main.boards[0]
	box.put_down(Vector3(0.6, 0.02, -0.4), 0.0)
	await start_at(Vector3(0.6, 0.02, 0.8))
	face(box.global_position)
	await tap(KEY_1)
	await wait(0.2)
	var l: Label = main._prompt
	check("E  pick up" in shown(l) and "F  " in shown(l), "with the keyboard: " + shown(l))
	left(Vector2(0.0, -0.5))
	await frames(2)
	left(Vector2.ZERO)
	await frames(3)
	face(box.global_position)
	await frames(8)
	check("Y  pick up" in shown(l) and "X  " in shown(l), "with the controller: " + shown(l))
	check("E  pick up" in l.text, "the text underneath stays as it was")
	await tap(KEY_1)
	check("E  pick up" in shown(l) and not Gamepad.on, "back at once with a key: " + shown(l))
	left(Vector2(0.1, 0.05))
	await frames(4)
	check(not Gamepad.on, "a stick that isn't quite at rest doesn't take over")
	but(JOY_BUTTON_DPAD_UP)
	but(JOY_BUTTON_DPAD_UP, false)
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
	but(JOY_BUTTON_DPAD_UP)
	but(JOY_BUTTON_DPAD_UP, false)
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
	var began := Time.get_ticks_usec()
	w.say_anew()
	print("  changing all texts takes %.1f ms" % ((Time.get_ticks_usec() - began) / 1000.0))


func unplugged() -> void:
	await start_at(Vector3(0, 0.02, 6.0), PI)
	left(Vector2(0, -1))
	but(JOY_BUTTON_LEFT_SHOULDER)
	await wait(0.6)
	check(pace() > 5.0, "running")
	Input.joy_connection_changed.emit(PAD, false)
	await wait(0.6)
	check(pace() < 0.1, "the controller's battery dies: the player stands still")
	check(not Input.is_physical_key_pressed(KEY_SHIFT) and not Gamepad.on, "no key stays down, and the hints name keys again")
	check(main._toast.visible and "controller is gone" in main._toast.text, main._toast.text)
	await tap(KEY_ESCAPE)
	check(main.mode == "menu", "the keyboard works")
	await tap(KEY_ESCAPE)
	Input.joy_connection_changed.emit(PAD, true)
	await frames(3)
	await start_at(Vector3(0, 0.02, 6.0), PI)
	left(Vector2(0, -1))
	await wait(0.6)
	check(absf(pace() - Player.WALK) < 0.2, "it comes back, and walks at once")
	# Whoever plays another game with the same controller shouldn't walk about in here.
	pad.notification(NOTIFICATION_APPLICATION_FOCUS_OUT)
	await wait(0.6)
	check(pace() < 0.1, "with another window in front it stands still")
	left(Vector2(0, -0.9))
	await wait(0.4)
	check(pace() < 0.1, "and takes nothing from the controller")
	pad.notification(NOTIFICATION_APPLICATION_FOCUS_IN)
	left(Vector2(0, -1))
	await wait(0.6)
	check(pace() > 2.0, "until the game is in front again")
	left(Vector2.ZERO)
	await wait(0.4)
	# A real one that is plugged in while tests run.
	push(JOY_AXIS_LEFT_Y, -1.0, 0)
	but(JOY_BUTTON_START, true, 0)
	await wait(0.4)
	check(pace() < 0.1 and main.mode == "walk", "another controller doesn't disturb a test")
	push(JOY_AXIS_LEFT_Y, 0.0, 0)
	but(JOY_BUTTON_START, false, 0)


func look() -> void:
	var box: Carryable = main.boards[0]
	box.put_down(Vector3(0.6, 0.02, -0.4), 0.0)
	await start_at(Vector3(0.6, 0.02, 0.8))
	but(JOY_BUTTON_DPAD_UP)
	but(JOY_BUTTON_DPAD_UP, false)
	face(box.global_position)
	await wait(0.5)
	await shot("gamepad_prompt")
	await hit(JOY_BUTTON_START)
	await point_at(button(main._menu, "Carry on"))
	await shot("gamepad_menu")
	await hit(JOY_BUTTON_B)
