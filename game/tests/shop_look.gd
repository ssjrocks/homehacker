extends "res://tests/kit.gd"
## Pictures of the shop, the parcels, the machines and the videos. HH_PART picks door, pages or bench.


func steps() -> void:
	main._toast.visible = false
	var part := OS.get_environment("HH_PART")
	for p in ["door", "pages", "bench"]:
		if part in ["", p]:
			await call(p)


func door() -> void:
	for g in ["laptop_silver", "workstation", "miner_box", "miner_rig"]:
		main.deliver({g: 1})
	main.deliver({"led": 1})
	main.player.global_position = World.DOOR_AT + Vector3(-1.9, 0.02, 4.3)
	face(World.DOOR_AT + Vector3(0.2, 0.7, 0.8))
	await shot("new_1_door")
	for p in main.parcels.duplicate():
		main.open_parcel(p)
	main._toast.visible = false
	var at := [Vector3(1.6, 0.02, 0.4), Vector3(2.4, 0.02, 1.2), Vector3(0.2, 0.02, 0.3), Vector3(0.9, 0.02, 0.6)]
	main.computers[1].put_down(at[2], 0.2)
	main.computers[2].put_down(Vector3(0.35, World.BENCH_TOP, -2.6), -0.15)
	main.miners[0].put_down(at[3], -0.2)
	main.miners[1].put_down(at[0], -0.4)
	main.add_miner("miner_stick").put_down(Vector3(-0.35, World.BENCH_TOP, -2.75), 0.0)
	for m in main.miners:
		m.mining = true
	main.player.global_position = Vector3(0.6, 0.02, 2.3)
	face(Vector3(0.8, 0.35, 0.3))
	await shot("new_2_machines")
	main.player.global_position = Vector3(0.1, 0.02, -1.2)
	face(Vector3(0.1, 1.1, -2.6))
	await shot("new_3_bench")


func pages() -> void:
	var l: Laptop = main.laptop
	var b: ProtoBoard = main.boards[0]
	Builds.lay(b, "Rainbow strip")
	b.put_down(l.to_global(Vector3(0.02, 0.003, 0.32)), l.rotation.y)
	main.player.global_position = l.to_global(Vector3(0.0, 0, 1.0)) * Vector3(1, 0, 1) + Vector3(0, 0.02, 0)
	face(l.global_position + Vector3(0, 0.2, 0))
	main.open_laptop(l)
	l.desk.show_app("Camera")
	l.webcam.start()
	await wait(Webcam.LEAST + 0.5)  # anything shorter is not kept
	await shot("new_4_camera")
	l.webcam.stop()
	main.bank.waiting().map(main.bank.publish)
	main.bank.videos.append(main.bank.videos[0].merged({"title": "Water rocket launch", "earned": 0.0, "seconds": 41.0}, true))
	l.desk.browser.go("http://tinkertube/")
	l.desk.show_app("Browser")
	await frames(4)
	await shot("new_5_tube")
	l.desk.browser.go("http://partsbin/")
	l.desk.browser._sites["partsbin"].show_shelf("Mining")
	await frames(14)
	await shot("new_6_mining_shelf")


func bench() -> void:
	main.add_miner("miner_rig").put_down(Vector3(2.0, 0.02, 0.5), -0.6)
	main.miners[0].mining = true
	main.bank.coins = 3.2171
	main.open_laptop(main.laptop)
	main.laptop.desk.show_app("Miner")
	await frames(6)
	await shot("new_7_miner")
	main.close_laptop()
	main._money_moved(4.56, "TinkerTube")
	main.open_bench(main.boards[0])
	var ed: BoardEditor = main._editor
	ed._need = main.bank.missing(Builds.plan("Code lock")[0])
	ed._show_inspector()
	await shot("new_8_missing")
	Builds.lay(main.boards[0], "Code lock")
	ed.close()
	main.open_bench(main.boards[0])
	await shot("new_9_keypad")
