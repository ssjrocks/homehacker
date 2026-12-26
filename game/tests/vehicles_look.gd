extends "res://tests/kit.gd"
## Pictures of the vehicles, the editor and the transmitter.
func steps() -> void:
	var v := Vehicles.of(main)
	var i := 0
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.fov = 40
	var all := []
	for w in ReadyMade.LIST.keys().filter(func(k): return ReadyMade.plan(k).size and not k in ["Drone", "Plane", "Plane with an autopilot"]):  # see drone.gd and plane.gd
		var f := v.make(w)
		f.put_down(Vector3(-0.35 + i * 0.35, 0, 9.0), PI + 0.5)
		all.append(f)
		i += 1
	await wait(1.0)
	cam.global_position = Vector3(0.1, 0.45, 10.0)
	cam.look_at(Vector3(0, 0.04, 9.0))
	cam.make_current()
	await shot("v_three")
	cam.global_position = Vector3(-0.35, 0.22, 9.42)
	cam.look_at(Vector3(-0.35, 0.03, 9.0))
	await shot("v_car")
	cam.global_position = Vector3(0.0, 0.2, 9.34)
	cam.look_at(Vector3(0, 0.03, 9.0))
	await shot("v_robot")
	cam.global_position = Vector3(-0.1, 0.02, 9.34)
	await shot("v_robot_low")
	main.player.global_position = Vector3(-0.3, 0.02, 10.4)
	main.player.cam.make_current()
	var ed := v.editor
	ed.open(all[0])
	await wait(0.4)
	ed._mouse = ed.cam.unproject_position(all[0].global_transform * all[0].pieces[3].at.origin)
	await shot("v_editor")
	ed.picked = 5
	ed._mark()
	ed._show_inspector()
	ed._pitch = -0.5
	ed._yaw += PI
	ed._place_cam()
	await shot("v_editor_below")
	ed._drop_hold()
	ed.close()
	await wait(1.0)
	var t := v.add_sender()
	main.player.pick_up(t)
	await wait(0.3)
	t.switch_on(v)
	await wait(1.0)
	await shot("v_pilot")
	t.switch_off()
	main.player.put_down()
	main.player.global_position = Vehicles.CRATE_AT + Vector3(-0.2, 0.02, 2.2)
	face(Vehicles.CRATE_AT + Vector3(-0.2, 0.5, 0))
	await wait(0.5)
	await shot("v_crate")
	await shop()


## The shelves of the Parts Bin with things for frames.
func shop() -> void:
	main.player.global_position = Vector3(-0.72, 0.02, -1.75)
	face(main.laptop.global_position + Vector3(0, 0.12, -0.05))
	await wait(0.3)
	await tap(KEY_F)
	await wait(1.0)
	var desk: Desk = main.laptop.desk
	desk.show_app("Browser")
	await wait(0.5)
	await desk_click(button(desk.browser, "Parts Bin"))
	await wait(0.5)
	var page: PageShop = desk.browser._sites["partsbin"]
	for n in [Vehicles.SHELF, Framing.SHELF, "Motors and remote control"]:
		page.show_shelf(n)
		await wait(2.5)
		await shot("v_shop_" + n.split(" ")[0].to_lower())
	page.show_shelf(Framing.SHELF)
	var bars := page.find_children("*", "ScrollContainer", true, false).filter(func(c): return c.is_visible_in_tree() and c.get_v_scroll_bar().max_value > 2000)
	for c in bars:
		c.scroll_vertical = 100000
	await wait(3.0)
	await shot("v_shop_wings")
	desk.show_app("Manual")
	await wait(0.3)
	for a in ["page:cars", "page:drones", "page:planes", "page:frames", "part:esc", "part:motor2212", "part:rc_ibus", "part:flow"]:
		desk.manual.open(a)
		await wait(2.0)
		await shot("v_manual_" + a.get_slice(":", 1))
	main.close_laptop()
