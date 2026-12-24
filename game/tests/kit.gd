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
	await steps()
	print("DONE, %d failures" % failures)
	main.quit()
	quit(1 if failures else 0)


func steps() -> void:
	pass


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
