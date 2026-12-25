extends "res://tests/kit.gd"
## Bench to rocket and back: flashes the flight logger, launches it, finds it, reads the recording
## over Wi-Fi and compares it with what the rocket really did.


func steps() -> void:
	var b: ProtoBoard = main.boards[0]
	Builds.lay(b, "Rocket logger, parachute and GPS")
	for d in b.parts + b.wires:
		b.solder(d.id)
	var chip: int = b.chips()[0].id
	var servo: int = b.parts.filter(func(d): return d.kind == "servo")[0].id
	check(b.plug(chip, main.laptop), "USB cable plugged in")
	var ide: AppIde = main.laptop.desk.ide
	ide.refresh_ports()
	ide.open("rocket_logger")
	ide.choose(chip)
	ide.compile(true)
	await until(func(): return not ide.busy, 100)
	print(ide._out.get_parsed_text().right(300))
	await need(ide._out.get_parsed_text().contains("has restarted"), "logger compiled and uploaded")
	await need(await until(func(): return b.logs[chip].contains("in the browser"), 30), "it starts and joins the Wi-Fi")
	print("  log: ", b.logs[chip].left(500).c_escape())
	check(b.logs[chip].contains("barometer ok, motion sensor ok"), "both sensors answer")
	b.unplug(chip)
	await wait(1.0)
	check(b.looks[chip].powered, "it keeps running on the battery at %.2f V" % b.looks[chip].volts)

	# Into the nose, out to the pad.
	main.player.pick_up(b)
	main.load_board(main.rocket)
	main._panel.close()
	main.rocket.design.chute = "chute_bag"
	main.rocket.design.stages[0].fill = 0.6
	main.rocket.restyle()
	var c: Dictionary = main.rocket.check()
	check(c.stability > 1.0, "stable: %.2f, %.0f g" % [c.stability, c.mass * 1000])
	main.player.pick_up(main.rocket)
	main.player.global_position = Vector3(0.0, 0.02, -1.0)
	press(KEY_SHIFT)
	press(KEY_W)
	var felt := 0.0
	for i in 1500:
		face(World.PAD_AT + Vector3(0, 0.3, 0))
		felt = maxf(felt, b._accel.length() / 9.81)
		if Vector2(main.player.global_position.x - World.PAD_AT.x, main.player.global_position.z - World.PAD_AT.z).length() < 1.4:
			break
		await process_frame
	press(KEY_W, false)
	press(KEY_SHIFT, false)
	await wait(0.4)
	face(World.PAD_AT + Vector3(0, 0.1, 0))
	await wait(0.2)
	await tap(KEY_E)
	await wait(1.0)
	check(main.rocket.on_pad, "the rocket stands on the pad")
	check(felt > 0.3 and felt < 1.6, "running there with it shook the board gently: %.1f g" % felt)
	for i in 25:
		main.pump()
	check(absf(main.rocket.design.pressure - 5.0) < 0.01, "pumped to %.1f bar" % main.rocket.design.pressure)
	await wait(4.0)  # settles on the pad, and the GPS finds the sky
	var gps: Dictionary = b.looks[b.parts.filter(func(d): return d.kind == "gps")[0].id]
	main.player.global_position = World.LAUNCHER_AT + Vector3(-0.2, 0.02, -1.2)
	face(World.PAD_AT + Vector3(0, 3, 0))
	await frames(5)
	print("  sent home: servo at %.0f, gps level %.1f" % [b.looks[servo].level, gps.level])
	check(b.looks[servo].level < 40.0, "carrying it here didn't set off the parachute")
	await shot("flight_1_ready")
	# The laptop stands in the grass and films it.
	main.laptop.put_down(World.PAD_AT + Vector3(1.0, 0.02, -7.0), 0.1)
	main.laptop.webcam.start()
	await wait(0.6)
	main.launch()
	await need(main.rocket.flying, "launched")
	await wait(0.07)
	await shot("flight_2_liftoff")
	await wait(0.5)
	main._toggle_chase()
	await wait(0.6)
	await shot("flight_3_chase")
	main._toggle_chase()
	var opened := await until(func(): return main.rocket.sim.chute_open() or not main.rocket.flying, 20)
	check(main.rocket.sim.velocity().y < 0.0, "it was past the top by then: %.1f m/s" % main.rocket.sim.velocity().y)
	check(opened and main.rocket.sim.chute_open(), "the code opened the parachute at %.1f s, %.1f m up" % [main.rocket.sim.flight_time(), main.rocket.global_position.y])
	await wait(1.2)
	main._toggle_chase()
	await wait(0.4)
	await shot("flight_4_parachute")
	main._toggle_chase()
	check(await until(func(): return not main.rocket.flying, 40), "it lands")
	var film: Dictionary = main.laptop.webcam.stop()
	check(film.seen.has("launch"), "the webcam filmed it: \"%s\", %s, worth %s" % [film.title, film.seen.keys(), Bank.dollars(main.bank.worth(film))])
	var f: Dictionary = main.rocket.last_flight
	print("  truth: %s" % [f])
	check(b.loose_count() == 0 and not b.parts.any(func(d): return d.loose), "soldered parts stayed put")
	main.player.global_position = main.rocket.global_position + Vector3(0.9, 0.0, 0.9)
	main.player.global_position.y = 0.02
	face(main.rocket.global_position)
	await wait(0.6)
	await shot("flight_7_found")
	check(main.rocket.global_position.y > -0.1 and main.rocket.global_position.y < 1.0, "it lies on the ground, %.1f m from the pad" % main.rocket.global_position.distance_to(World.PAD_AT))
	# Behind the house the garage's Wi-Fi doesn't reach it, so it is carried back.
	main.rocket.put_down(Vector3(1.5, 0.02, 5.0), 0.0)
	# The logger records for 25 s, then writes its flash.
	var browser: AppBrowser = main.laptop.desk.browser
	main.laptop.desk.show_app("Browser")
	check(await until(func():
		return browser.devices().size() > 0, 25), "the logger is on the Wi-Fi: %s" % [browser.devices()])
	var ip: String = browser.devices().keys()[0]
	var told := false
	for i in 14:
		browser.go("http://%s/" % ip)
		await until(func(): return browser._page.text != "Loading...", 12)
		if browser._page.text.contains("flight saved"):
			told = true
			break
		await wait(2.0)
	if not told:
		print("  page: ", browser._page.get_parsed_text().c_escape(), "  looks: ", b.looks[chip])
	await need(told, "its web page says the flight is saved")
	print("  page: ", browser._page.get_parsed_text().c_escape())
	check(not browser._page.text.contains("no GPS fix"), "and where it is")
	check(browser._page.text.contains("after the top"), "and when the parachute opened")
	check(await until(func(): return b.looks[servo].level < 40.0, 3), "the servo is closed again for the next launch")
	main.open_laptop()
	await wait(0.4)
	await shot("flight_5_page")
	browser.go("http://%s/flight.csv" % ip)
	await until(func(): return browser._page.text.contains("Downloaded"), 15)
	var data: AppData = main.laptop.desk.data
	main.laptop.desk.show_app("Data")
	await need(data._title.text == "flight.csv" and data.columns.size() == 5, "flight.csv is open with %d rows" % (data.columns[0].size() if data.columns else 0))
	await wait(0.3)
	data._point(3.0)
	await shot("flight_6_data")
	var top := -INF
	for v in data.columns[1]:
		top = maxf(top, v)
	check(absf(top - f.height) < 1.5, "recorded height %.1f m, really %.1f m" % [top, f.height])
	var push := -INF
	for v in data.columns[2]:
		push = maxf(push, v)
	check(push > 15.0, "recorded push %.1f g along the nose (the sensor stops at 16), really %.0f g" % [push, f.peak_g])
