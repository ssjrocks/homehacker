extends "res://tests/vehicles.gd"
## The gravel track in the field: drives the RC car on the drive, the lawn and the gravel, with the smooth wheels and
## with the off-road ones, and takes pictures.
const PLACES := {"drive": Vector3(0, 0.06, 14.6), "grass": Vector3(-14, 0.06, 30.0), "gravel": Vector3(-6, 0.06, 40.0)}


func steps() -> void:
	v = Vehicles.of(main)
	main.bank.free_parts = true
	main.player.global_position = Vector3(4.2, 0.02, 34.0)
	check(Track.on(Vector3(0, 0, 40)) and Track.on(Vector3(30, 0, 48)) and Track.on(Vector3(-28, 0, 53)) and not Track.on(Vector3(0, 0, 48)) and not Track.on(Vector3(0, 0, 36)), "the gravel is where it is said to be")
	main.player.look(PI + 0.35, -0.12)
	await wait(0.6)
	await shot("track_sign")
	main.player.global_position = Vector3(-9, 0.02, 37.2)
	main.player.look(PI + 0.9, -0.35)
	await wait(0.4)
	await shot("track_near")
	var t := v.add_sender()
	var got := {}
	for wheel in ["wheel_rc", "wheel_off"]:
		var f := v.make("RC car")
		for p in f.pieces:
			if p.kind == "wheel_rc":
				p.kind = wheel
		f.rebuild()
		for where in PLACES:
			got[wheel + where] = await _try(f, t, PLACES[where])
			print("  %s on the %s: %.1f km/h after 1.5 s, turns %.0f degrees in 0.8 s" % [wheel, where, got[wheel + where].x * 3.6, got[wheel + where].y])
			check(f.whole.is_empty() and f.groups().size() == 1, "still in one piece")
			if where == "gravel" and wheel == "wheel_off":
				main.player.global_position = f.global_position + Vector3(-0.9, 0.02, -1.1)
				face(f.global_position)
				await wait(0.3)
				await shot("track_car")
		f.put_down(Vector3(60, 0, 10), 0.0)
	check(got.wheel_rcdrive.x > got.wheel_offdrive.x * 0.97 and got.wheel_rcdrive.y > got.wheel_offdrive.y * 1.1, "the smooth wheels turn better on the drive")
	for where in ["grass", "gravel"]:
		check(got["wheel_off" + where].x > got["wheel_rc" + where].x * 1.03 and got["wheel_off" + where].y > got["wheel_rc" + where].y * 1.3, "the off-road wheels are better on the %s" % where)
	check(got.wheel_rcgravel.x < got.wheel_rcdrive.x * 0.95 and got.wheel_rcgravel.y < got.wheel_rcdrive.y * 0.8, "the smooth ones slide on gravel")


## Metres a second after 1.5 s of full power, and then how far it turns.
func _try(f: Frame, t: Transmitter, at: Vector3) -> Vector2:
	f.global_transform = Transform3D(Basis(Vector3.UP, 0), at)
	f._start(Vector3.ZERO)
	t.switch_on(v)
	if t.board != f.board:
		await tap(KEY_TAB)
		check(t.board == f.board, "Tab goes on to the next receiver")
	await wait(0.8)
	press(KEY_SHIFT)
	press(KEY_W)
	await wait(1.5)
	var fast := f.sim.velocity().length()
	press(KEY_SHIFT, false)
	var yaw := f.global_rotation.y
	press(KEY_D)
	await wait(0.8)
	var turned := rad_to_deg(wrapf(yaw - f.global_rotation.y, -PI, PI))
	press(KEY_W, false)
	press(KEY_D, false)
	t.switch_off()
	return Vector2(fast, turned)
