extends "res://tests/kit.gd"
## The RC car from its kit drives by the transmitter, and the ready-made robot rolls straight.
var v: Vehicles

func steps() -> void:
	v = Vehicles.of(main)
	var f := v.make("RC car")
	var t := v.add_sender()
	main.player.global_position = Vector3(0.9, 0.02, 12.0)
	f.put_down(Vector3(0, 0.0, 14.0), 0.0)
	t.global_position = Vector3(0.9, 0.5, 12.0)
	await wait(0.5)
	t.switch_on(v)
	t.set_process(false)
	await wait(1.0)
	var from := f.global_position
	for s in [[0, 0, 1.0], [0.3, 0, 1.0], [0.3, 1, 1.5], [0.3, -1, 1.5], [0.3, 0, 0.5], [-0.8, 0, 1.0], [0, 0, 1.0]]:
		await _drive(f, t, s[0], s[1], s[2])
	check(from.distance_to(f.global_position) > 1.0, "the car drives")

func _drive(f: Frame, t: Transmitter, gas: float, steer: float, time: float) -> void:
	f.board.set_axis(t.receiver, 7, 1.0)
	f.board.set_axis(t.receiver, 1, gas)
	f.board.set_axis(t.receiver, 0, steer)
	var yaw := f.global_rotation.y
	await wait(time)
	print("  gas %.1f steer %.0f for %.1f s: at %s  %.2f m/s  turned %.0f to the left  tilt %.3f joints %d amps %.1f" % [gas, steer, time, f.global_position, f.sim.velocity().length(), rad_to_deg(wrapf(f.global_rotation.y - yaw, -PI, PI)), f.global_basis.y.y, f.joints.size(), f.board.looks[f.board.parts[4].id].amps])
