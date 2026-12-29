extends "res://tests/kit.gd"
## Furnishes the yard: buys a table, carries it out on foot, turns it, puts things on it, moves it
## with everything on it, and sits down.


func steps() -> void:
	var bank: Bank = main.bank
	bank.money = 1000.0
	for g in Goods.FURNITURE:
		if g == "shed":
			continue  # it has a test of its own
		var f: Furniture = main.add_furniture(g)
		f.put_down(Vector3(-9, 0, 5), 0.0)
		var size: AABB = Photo.bounds(f)
		check(size.position.y > -0.03 and absf(size.end.y - f._foot.end.y) < 0.75, "%s stands on the ground: %s" % [f.title, size.size.snappedf(0.01)])
		main.furniture.erase(f)
		f.queue_free()
	await frames(2)

	# From the shop to the yard.
	bank.put_in_basket("table_picnic")
	bank.put_in_basket("stool", 2)
	check(bank.order(), "ordered a picnic table and two stools for %s" % Bank.dollars(1000.0 - bank.money))
	bank.orders[0].left = 0.1
	await until(func(): return main.parcels.size() == 3, 3)
	check(main.parcels.size() == 3, "three flat packs at the door")
	var pack: Parcel = main.parcels.filter(func(p): return p.goods.has("table_picnic"))[0]
	main.player.global_position = pack.global_position + Vector3(0.2, 0, 1.5)
	face(pack.global_position)
	await frames(6)
	await shot("yard_1_packs")
	await need(main.player.target == pack, "looking at the flat pack")
	await tap(KEY_F)
	var t: Furniture = main.player.held
	await need(t != null and t.model == "table_picnic", "F unpacks it into your hands")
	await wait(0.4)
	check(main._prompt.text.contains("turn it"), "the prompt says: " + main._prompt.text)
	# Too close to the house.
	face(World.DOOR_AT + Vector3(0, 1.0, 0))
	await wait(0.5)
	check(t.trouble != "", "against the door: " + t.trouble)
	await tap(KEY_E)
	check(main.player.held == t, "and E keeps it in your hands")
	await shot("yard_2_no_room")
	# Out on the grass.
	await walk_to(Vector3(6.0, 0, 9.0))
	face(Vector3(7.0, 0.0, 12.0))
	await wait(0.5)
	check(t.trouble == "", "on the lawn there is room (%s)" % t.trouble)
	var before := t.goal.basis.get_euler().y
	await tap(KEY_R)
	await wait(0.3)
	check(absf(wrapf(t.goal.basis.get_euler().y - before, -PI, PI) - PI / 4) < 0.01, "R turns it")
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	Input.parse_input_event(wheel)
	await wait(0.3)
	check(absf(wrapf(t.goal.basis.get_euler().y - before, -PI, PI) - PI / 4 + deg_to_rad(7.5)) < 0.01, "so does the wheel, a little at a time")
	await shot("yard_3_carry")
	await tap(KEY_E)
	check(main.player.held == null and absf(t.global_position.y) < 0.02 and t.global_basis.y.y > 0.999, "E puts it down, upright: %s" % t.global_position.snappedf(0.01))
	check(t.global_position.distance_to(Vector3(7.0, 0, 12.0)) < 1.0, "where you looked")

	# Things on it.
	var l: Laptop = main.laptop
	main.player.pick_up(l)
	main.player.global_position = t.to_global(Vector3(-0.3, 0.02, 1.45))
	face(t.to_global(Vector3(-0.3, 0.74, 0.1)))
	await wait(0.4)
	await tap(KEY_E)
	check(absf(l.global_position.y - 0.74) < 0.01, "the laptop stands on the table (%.2f m up)" % l.global_position.y)
	var b: ProtoBoard = main.boards[0]
	b.put_down(t.to_global(Vector3(0.3, 0.743, 0.0)), 0.3)
	var rel := t.global_transform.affine_inverse() * l.global_transform
	var rel_b := t.global_transform.affine_inverse() * b.global_transform
	main.player.global_position = t.to_global(Vector3(0, 0.02, 1.9))
	face(t.to_global(Vector3(0.7, 0.72, 0.3)))
	await frames(6)
	check(main.player.target == t, "looking at the table")
	await tap(KEY_E)
	check(main.player.held == t, "E picks it up again")
	await walk_to(t.global_position + Vector3(-3.0, 0, 3.0))
	face(Vector3(-4.0, 0.0, 11.0))
	await wait(0.7)
	await shot("yard_4_moving")
	await tap(KEY_E)
	await need(main.player.held == null, "and down somewhere else (%s)" % t.trouble)
	check((t.global_transform.affine_inverse() * l.global_transform).is_equal_approx(rel), "the laptop came along")
	check((t.global_transform.affine_inverse() * b.global_transform).is_equal_approx(rel_b), "and so did the board")
	check(l.collision_layer == 3 and b.collision_layer == 3, "both can be picked up again")

	# Sit down and use the laptop.
	main.player.global_position = t.to_global(Vector3(-0.5, 0.02, 1.7))
	face(t.to_global(Vector3(-0.45, 0.45, 0.70)))
	await frames(6)
	await tap(KEY_F)
	check(main.player.chair == t, "F sits down")
	await wait(0.3)
	var eye: Vector3 = main.player.cam.global_position
	check(absf(eye.y - 1.23) < 0.03, "eyes at %.2f m" % eye.y)
	face(l.global_position + Vector3(0, 0.12, 0))
	await wait(0.3)
	await shot("yard_5_sitting")
	check(main.player.target == l, "the laptop is within reach")
	await tap(KEY_F)
	check(main.mode == "laptop" and main._using == l, "and can be used sitting down")
	await tap(KEY_ESCAPE)
	main.save()
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file()))
	check(saved.player[1] > -0.1, "saved sitting down, you are above the ground next time (%.2f)" % saved.player[1])
	press(KEY_S)
	await wait(0.4)
	press(KEY_S, false)
	check(main.player.chair == null and main.player.global_position.y > -0.05, "walking gets you up again: %s" % main.player.global_position.snappedf(0.01))

	# The pad stays free, and a light can be switched on.
	var w: Furniture = main.add_furniture("light_work")
	main.player.pick_up(w)
	main.player.global_position = World.PAD_AT + Vector3(0, 0.02, 2.4)
	face(World.PAD_AT)
	await wait(0.4)
	check(w.trouble.contains("pad"), "not on the launch pad: " + w.trouble)
	face(World.PAD_AT + Vector3(5, 0, 4))
	await wait(0.4)
	await tap(KEY_E)
	main.player.global_position = w.to_global(Vector3(0.2, 0.02, 1.4))
	face(w.global_position + Vector3(0, 1.45, 0))
	await frames(6)
	await tap(KEY_F)
	check(w.lit and Game.light(w.to_global(Vector3(0, 0.8, 1.5))) > 30500.0, "the work light shines: %.0f lux in front of it" % Game.light(w.to_global(Vector3(0, 0.8, 1.5))))

	# Save, and read it back.
	main.save()
	var again: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await frames(4)
	check(again.furniture.size() == 3 and again.furniture.any(func(f): return f.model == t.model and f.global_position.distance_to(t.global_position) < 0.01), "the furniture comes back where it stood")
	check(again.furniture.any(func(f): return f.lit), "with the light still on")
	for x in again.boards:
		x.sim.close()
	again.queue_free()
	await frames(10)


func walk_to(at: Vector3) -> void:
	var p: Player = main.player
	press(KEY_W)
	await until(func():
		face(Vector3(at.x, p.cam.global_position.y - 0.6, at.z))
		return Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length() < 0.3, 10)
	press(KEY_W, false)
	await wait(0.3)
