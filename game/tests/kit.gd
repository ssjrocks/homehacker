extends SceneTree
## Shared by the scripted runs: starts the real game and drives it.

var main: Node
var failures := 0


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	_go.call_deferred()


func _go() -> void:
	await frames(5)
	if OS.get_environment("HH_SOFTWARE") == "1":  # drawing on the processor: leave out what costs most
		root.msaa_3d = Viewport.MSAA_DISABLED
		root.scaling_3d_scale = 0.6
		main.world.env.ssao_enabled = false
		main.world.env.glow_enabled = false
	if not newcomer():
		for a in main.addons:
			if a is FirstSteps:
				a.leave()
	await steps()
	print("DONE, %d failures" % failures)
	main.quit()
	quit(1 if failures else 0)


func steps() -> void:
	pass


## True for a test that wants the first steps, with the question a new garage starts with.
func newcomer() -> bool:
	return false


## The garage as it was saved, a second time, next to the one there is. Afterwards: gone(it).
func garage() -> Node:
	var m: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(m)
	await frames(5)
	return m


func gone(m: Node) -> void:
	for b in m.boards:
		b.sim.close()
	m.queue_free()
	await frames(10)
	for c in main.get_children():  # there is one of each, and the other garage had taken over
		if c is Sounds:
			Sounds._it = c
		elif c is Photo:
			Photo._it = c


func frames(n: int) -> void:
	for i in n:
		await process_frame


func wait(seconds: float) -> void:
	await create_timer(seconds).timeout


## Waits until `test` is true; false when it took longer than `most` seconds.
func until(test: Callable, most: float) -> bool:
	var end := Time.get_ticks_msec() + most * 1000.0
	while Time.get_ticks_msec() < end:
		if test.call():
			return true
		await process_frame
	return false


func check(ok: bool, what: String) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		failures += 1


## A check nothing after it makes sense without: ends the run at once when it fails.
func need(ok: bool, what: String) -> bool:
	check(ok, what)
	if not ok:
		print("STOPPED, %d failures" % failures)
		main.quit()
		quit(1)
		await create_timer(1e6).timeout
	return ok


func shot(name_: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await frames(6)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://../build/shots/%s.png" % name_)


func press(key: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = key
	e.keycode = key
	e.pressed = down
	Input.parse_input_event(e)


func tap(key: Key) -> void:
	press(key)
	await frames(2)
	press(key, false)
	await frames(2)


## Turns the player's head to a point.
func face(at: Vector3) -> void:
	var d: Vector3 = at - main.player.cam.global_position
	main.player.look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))


## A point in the game's picture as a point in the window. They differ without graphics, where the
## window is tiny.
func window(p: Vector2) -> Vector2:
	return root.get_final_transform() * p


func mouse(p: Vector2, button := MOUSE_BUTTON_LEFT, down := true) -> void:
	p = window(p)
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	Input.parse_input_event(e)


func move(p: Vector2, held := false) -> void:
	p = window(p)
	var e := InputEventMouseMotion.new()
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	Input.parse_input_event(e)


func click_at(p: Vector2) -> void:
	move(p)
	await frames(2)
	mouse(p)
	await frames(2)
	mouse(p, MOUSE_BUTTON_LEFT, false)
	await frames(2)


## Clicks a control on a computer's desktop, through the 3D screen.
func desk_click(c: Control, l: Laptop = main.laptop) -> void:
	var on := c.get_global_rect().get_center() / Vector2(Laptop.DESK)
	await click_at(l.cam.unproject_position(l._glass.to_global(Vector3((on.x - 0.5) * l._screen.x, (0.5 - on.y) * l._screen.y, 0))))


func type_text(t: String) -> void:
	for ch in t:
		for down in [true, false]:
			var e := InputEventKey.new()
			e.unicode = ch.unicode_at(0)
			e.keycode = OS.find_keycode_from_string(ch.to_upper()) if ch != " " else KEY_SPACE
			e.pressed = down
			Input.parse_input_event(e)


## The button with this text, somewhere under `n`.
func button(n: Node, text: String) -> Button:
	for b in n.find_children("*", "Button", true, false):
		if b.text == text and b.is_visible_in_tree():
			return b
	return null


# ---- a controller that isn't there: what one would send

const CONTROLLER := 77  ## as HH_PAD in tools/test_game.sh


func pad_axis(a: JoyAxis, v: float, who := CONTROLLER) -> void:
	var e := InputEventJoypadMotion.new()
	e.device = who
	e.axis = a
	e.axis_value = v
	Input.parse_input_event(e)


func pad_left(v: Vector2) -> void:
	pad_axis(JOY_AXIS_LEFT_X, v.x)
	pad_axis(JOY_AXIS_LEFT_Y, v.y)


func pad_right(v: Vector2) -> void:
	pad_axis(JOY_AXIS_RIGHT_X, v.x)
	pad_axis(JOY_AXIS_RIGHT_Y, v.y)


func pad_button(b: JoyButton, down := true, who := CONTROLLER) -> void:
	var e := InputEventJoypadButton.new()
	e.device = who
	e.button_index = b
	e.pressed = down
	e.pressure = 1.0 if down else 0.0
	Input.parse_input_event(e)


func pad_tap(b: JoyButton) -> void:
	pad_button(b)
	await frames(3)
	pad_button(b, false)
	await frames(3)


func pad_rest() -> void:
	pad_left(Vector2.ZERO)
	pad_right(Vector2.ZERO)
	pad_axis(JOY_AXIS_TRIGGER_LEFT, 0.0)
	pad_axis(JOY_AXIS_TRIGGER_RIGHT, 0.0)
	await frames(3)
