extends "res://tests/kit.gd"
## Measures what the player hears of a piezo lying in the field, per ear and by distance.

var _cap := AudioEffectCapture.new()
var _board: ProtoBoard
var _piezo := Node3D.new()


func steps() -> void:
	_cap.buffer_length = 1.0
	AudioServer.add_bus_effect(0, _cap)
	main.set_process(false)
	_board = main.add_board()
	_board.put_down(Vector3(0, 0, 30), 0.0)
	_board.set_process(false)
	_board.add_child(_piezo)
	main.player.set_process(false)
	main.player.set_physics_process(false)
	var levels := []
	for metres in [1.0, 4.0, 10.0, 25.0, 60.0]:
		levels.append((await hear(metres, 0.0)).x)
	print("  at 1, 4, 10, 25 and 60 m: ", levels.map(func(v): return "%.0f dB" % v))
	check(levels[3] > -40.0 and levels[4] > -50.0, "heard across the field")
	check(range(4).all(func(i): return levels[i] > levels[i + 1] + 1.0), "louder with every step closer")
	check(levels[0] < -10.0, "not painful up close")
	# One's own steps and pumping, as loud as they get while they last.
	for s in [["step", -30.0, 0.1], ["pump", -22.0, 0.3], ["pop", 0.0, 0.1]]:
		main.player.global_position = Vector3(0, 0, 90)
		await wait(0.3)
		_cap.clear_buffer()
		Sounds.play(s[0], main.player.global_position, s[1])
		await wait(0.5)
		var f := _cap.get_buffer(_cap.get_frames_available())
		var sum := 0.0
		for v in f:
			sum += v.x * v.x
		var loud := linear_to_db(sqrt(sum / (s[2] * AudioServer.get_mix_rate())) + 1e-6)
		if s[0] != "pop":
			check(loud < -28.0 and loud > -55.0, "a %s is quiet, %.0f dB" % [s[0], loud])
	var left := await hear(25.0, 90.0)
	var right := await hear(25.0, -90.0)
	check(left.y > left.x + 8.0 and right.x > right.y + 8.0 and left.x > -70.0, "the ears tell the direction: %.0f/%.0f dB looking left of it, %.0f/%.0f looking right" % [left.x, left.y, right.x, right.y])


## Loudness in the left and right ear, in decibels, that far away and turned that much to the left.
func hear(metres: float, turned: float) -> Vector2:
	main.player.global_position = Vector3(0, 0, 30.0 + metres)
	main.player.look(deg_to_rad(turned), 0.0)
	_cap.clear_buffer()
	var end := Time.get_ticks_msec() + 350
	while Time.get_ticks_msec() < end:
		_board._buzz(999, _piezo, 2800.0)
		await process_frame
	var f := _cap.get_buffer(_cap.get_frames_available())
	f = f.slice(f.size() / 2)
	var sum := Vector2.ZERO
	for v in f:
		sum += v * v
	sum /= maxf(1.0, f.size())
	return Vector2(linear_to_db(sqrt(sum.x) + 1e-6), linear_to_db(sqrt(sum.y) + 1e-6))
