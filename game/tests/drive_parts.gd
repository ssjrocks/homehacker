extends "res://tests/kit.gd"
func steps() -> void:
	var b: ProtoBoard = main.boards[0]
	var ids := {}
	for d in [{"kind": "rc_rx", "c": 0, "y": 3, "rot": 0}, {"kind": "esc_car", "c": 12, "y": 3, "rot": 0}, {"kind": "lipo2s", "c": 0, "y": 0}, {"kind": "motor380", "c": 0, "y": 0}, {"kind": "drv8833", "c": 20, "y": 6, "rot": 0}, {"kind": "gearmotor", "c": 20, "y": 13, "c2": 21, "y2": 13}]:
		ids[d.kind] = b.add_part(d)
		check(ids[d.kind] > 0, d.kind + " goes on the board")
	for w in [[0, 4, 12, 4], [1, 4, 13, 4], [3, 4, 14, 4]]:
		check(b.add_wire(Vector2i(w[0], w[1]), Vector2i(w[2], w[3]), "red") > 0, "wire")
	b.set_axis(ids.rc_rx, 7, 1.0)
	await wait(1.5)
	b.set_axis(ids.rc_rx, 1, 1.0)
	await wait(2.0)
	print("  esc ", DriveParts.words(b, b.find(ids.esc_car), b.looks[ids.esc_car]))
	check(absf(b.looks[ids.motor380].level) > 20.0, "the motor turns: " + DriveParts.words(b, b.find(ids.motor380), b.looks[ids.motor380]))
	for k in Framing.KINDS:
		Framing.holes({"kind": k})
	var plate := {"id": 1, "kind": "plate_100", "at": Transform3D()}
	var tube := {"id": 2, "kind": "tube_100"}
	tube.at = Framing.meet(tube, 1, Framing.holes(plate)[0], 0.0)
	check(Framing.joints_of(tube, [plate]).size() == 9, "a tube on a plate takes nine screws: %d" % Framing.joints_of(tube, [plate]).size())
