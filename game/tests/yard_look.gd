extends "res://tests/kit.gd"
## Pictures of the furniture, and the frame rate in the yard and the garage.


func steps() -> void:
	main._toast.visible = false
	main.bank.money = 500.0
	var at := {
		"table_picnic": [Vector3(4.6, 0, 9.6), 0.5], "parasol": [Vector3(6.4, 0, 8.3), 0.0], "bench_garden": [Vector3(8.0, 0, 11.0), -0.9],
		"chair_camp": [Vector3(6.3, 0, 12.6), PI - 0.4], "bench_work": [Vector3(-4.4, 0, 9.4), 0.35], "stool": [Vector3(-3.8, 0, 10.4), 0.0],
		"light_work": [Vector3(-6.2, 0, 10.0), 0.8], "table_fold": [Vector3(-5.0, 0, 15.0), 0.0], "shelf_steel": [Vector3(-7.6, 0, 8.2), 0.9],
		"bench_steel": [Vector3(2.2, 0, -0.9), -PI / 2],
	}
	for g in at:
		var f: Furniture = main.add_furniture(g)
		f.put_down(at[g][0], at[g][1])
		if g == "light_work":
			f.shine(true)
	var all: Array = main.furniture.filter(func(f): return f.global_position.distance_to(World.ROUTER_AT) > 0.1)
	var t: Furniture = all[0]
	main.laptop.put_down(t.to_global(Vector3(-0.35, 0.74, 0.1)), t.rotation.y)
	main.boards[0].put_down(t.to_global(Vector3(0.1, 0.743, 0.15)), t.rotation.y)
	main.rocket.put_down(all[4].to_global(Vector3(0.4, 0.93, 0.0)), 0.0)
	await look(Vector3(5.6, 0.02, 14.2), Vector3(5.9, 0.7, 10.0), "yard_a")
	await look(Vector3(-3.0, 0.02, 12.6), Vector3(-5.2, 0.8, 9.4), "yard_b")
	await look(Vector3(-0.4, 0.02, 0.4), Vector3(2.4, 0.9, -1.0), "yard_c")
	await look(Vector3(-4.6, 0.02, 17.0), Vector3(-5.0, 0.7, 15.0), "yard_d")
	main.open_laptop(main.laptop)
	main.laptop.desk.browser.go("http://partsbin/")
	main.laptop.desk.show_app("Browser")
	main.laptop.desk.browser._sites["partsbin"].show_shelf("Furniture")
	await frames(20)
	await shot("yard_e_shop")


func look(from: Vector3, to: Vector3, name_: String) -> void:
	main.player.global_position = from
	face(to)
	await wait(0.6)
	await shot(name_)
	var id := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(id, true)
	await frames(20)
	print("  ", name_, ": gpu %.1f ms, cpu %.1f ms" % [RenderingServer.viewport_get_measured_render_time_gpu(id), RenderingServer.viewport_get_measured_render_time_cpu(id)])
