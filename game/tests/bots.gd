extends "res://tests/kit.gd"
## Fighting robots. Parts: kits (default), ants, beetles, spinners and mantises build every one there is, weigh it and
## drive it a little, with its weapon on.
var v: Vehicles


func steps() -> void:
	v = Vehicles.of(main)
	main.bank.free_parts = true
	await wait(0.3)
	await call(OS.get_environment("HH_PART") if OS.get_environment("HH_PART") else "kits")


## A transmitter that is switched on for this robot.
func steer(f: Frame) -> Transmitter:
	var t := v.add_sender()
	t.global_position = main.player.global_position
	t.board = f.board
	t.receiver = f.board.parts.filter(func(d): return d.kind == "rc_rx")[0].id
	t.switch_on(v)
	return t


## Pictures of them all, and of the pieces in the shop.
func look() -> void:
	main.hud.visible = false if "hud" in main else true
	var eye := Camera3D.new()
	main.add_child(eye)
	eye.fov = 40.0
	eye.near = 0.01
	eye.make_current()
	main.player.global_position = Vector3(6, 0.02, 13.5)
	for which in BotPlans.KITS.keys() + Rivals.LIST.keys():
		var f := v.make(which)
		f.put_down(Vector3(0, 0.0, 9), 0.0)
		for side in [["a", Vector3(-0.32, 0.26, -0.42)], ["b", Vector3(0.42, 0.12, 0.22)]]:
			eye.global_position = Vector3(0, 0, 9) + side[1]
			eye.look_at(Vector3(0, 0.02, 8.97))
			await wait(0.3)
			await shot("bot_%s_%s" % [which.to_lower().replace(" ", "_"), side[0]])
		v.drop_frame(f)
		await frames(2)


func kits() -> void:
	await built(BotPlans.KITS.keys())


func ants() -> void:
	await built(["Crumb", "Pushpin"])


func beetles() -> void:
	await built(["Doorstop", "Pancake Day"])


func spinners() -> void:
	await built(["Ceiling Fan", "Tin Opener"])


func mantises() -> void:
	await built(["Woodpecker", "Last Orders"])


func built(them: Array) -> void:
	main.player.global_position = Vector3(1.5, 0.02, 13.5)
	var z := 13.0
	for which in them:
		var f := v.make(which)
		var groups := f.groups()
		var kg := f.all_mass()
		var c := BotPlans.class_of(kg)
		check(groups.size() == 1 and c, "%s: %.0f g, a %s, %d pieces in %d group(s)" % [which, kg * 1000, c.get("name", "heavy one"), f.pieces.size(), groups.size()])
		if groups.size() > 1:
			for g in groups:
				print("    ", g.map(func(i): return f.find(i).kind if i is int else i))
		if Rivals.LIST.has(which):
			check(absf(Rivals.weight(which) - kg) < 0.003, "  the list says %.0f g" % (Rivals.weight(which) * 1000))
		f.put_down(Vector3(0, 0.0, z), 0.0)
		await wait(0.5)
		var t := steer(f)
		await wait(0.7)
		var level := f.global_basis.y.y
		check(level > 0.985 and f.sim.velocity().length() < 0.05, "  stands on its wheels: %.1f degrees off level, %.0f mm up" % [rad_to_deg(acos(clampf(level, -1, 1))), f.global_position.y * 1000])
		check(t.flies() == "bot", "  is steered as a robot")
		var from := f.global_transform
		press(KEY_W)
		await wait(0.9)
		var gone := from.affine_inverse() * f.global_position
		var fast := f.sim.velocity().length()
		press(KEY_W, false)
		check(gone.z < -0.35 and absf(gone.x) < 0.12, "  W drives it ahead: %s, %.1f km/h" % [gone, fast * 3.6])
		await wait(0.6)
		var yaw := f.global_rotation.y
		press(KEY_D)
		await wait(0.3)
		press(KEY_D, false)
		await wait(0.4)
		check(wrapf(f.global_rotation.y - yaw, -PI, PI) < -0.25, "  D turns it to the right: %.0f degrees" % rad_to_deg(wrapf(f.global_rotation.y - yaw, -PI, PI)))
		press(KEY_SPACE)
		var most := 0.0
		for i in 40:
			await frames(3)
			for a in f.sim.arms():
				most = maxf(most, absf(rad_to_deg(a)))
			for a in f.sim.blades():
				most = maxf(most, absf(a))
		press(KEY_SPACE, false)
		var turns := 0.0
		for w in f.sim.shafts():
			turns = maxf(turns, absf(w))
		print("  weapon: arms %s, blades %s, shafts %s rad/s, most %.1f, battery %s, lean %.1f" % [f.sim.arms(), f.sim.blades(), Array(f.sim.shafts()).map(func(w): return snappedf(w, 1)), most, f.board.looks[f.board.parts.filter(func(d): return d.kind in DriveParts.PACKS)[0].id], rad_to_deg(acos(clampf(f.global_basis.y.y, -1, 1)))])
		if t.spins():
			await wait(1.5)
			print("    after 1.5 s more: %s" % [Array(f.sim.shafts()).map(func(w): return snappedf(w, 1))])
		print("    joints %.2f, %d of %d pieces, late %.0f ms" % [Array(f.sim.worst()).max(), f.pieces.size(), BotPlans.plan(which).pieces.size() + 1, f.board.sim.backlog_ms()])
		t.switch_off()
		await frames(3)
		v.drop_frame(f)
		v.senders.erase(t)
		t.queue_free()
		await wait(0.2)
