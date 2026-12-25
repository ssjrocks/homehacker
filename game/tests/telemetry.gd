extends "res://tests/kit.gd"
## A rocket sends its height down while it flies: to a page on the laptop until it is out of the
## garage router's reach, further with a mast in the field, and by radio to a ground station.

var b: ProtoBoard
var chip := 0


func upload(to: ProtoBoard, c: int, sketch: String) -> void:
	to.plug(c, main.laptop)
	to.sim.set_usb(c, true)
	to.logs[c] = ""
	await wait(0.5)
	to.sim.flash(c, ProjectSettings.globalize_path("res://../build/examples/" + sketch), sketch, Paths.boot_app0())
	await to.flashed
	to.unplug(c)


## Fills the rocket, stands it on the pad and launches it. Gives the way up and a bit of the way down
## in steps: height, what `watch` says, and the signal of the strongest access point.
func fly(what: String, watch: Callable, strokes := 25) -> Array:
	var r: RocketNode = main.rocket
	r.design.chute = "chute_bag"
	r.fill(0.6)
	r.restyle()
	r.put_down(World.PAD_AT, 0.0)
	await need(r.on_pad, "the rocket stands on the pad")
	for i in strokes:
		main.pump()
	await wait(2.0)
	await shot("telemetry_" + what.get_slice(" ", 2))
	main.launch()
	await need(r.flying, "launched")
	var out := []
	var top := 0.0
	while r.flying and r.global_position.y > top - 14.0:
		top = maxf(top, r.global_position.y)
		var way: Array = main.network.hear({"at": b.global_position, "gain": main.network.gain_of(b, "esp32c3")}, chip)
		out.append([r.global_position.y, watch.call(), way.reduce(func(m, h): return maxi(m, h.rssi), -100)])
		await wait(0.1)
	print("  %s: %.0f m; height, seconds without news, dBm: " % [what, top], range(0, out.size(), 6).map(func(i): return "%.0f %.1f %d" % out[i]))
	return out


## Brings the rocket back, from wherever it is.
func fetch(to: Vector3) -> void:
	var r: RocketNode = main.rocket
	r.flying = false
	r.design.pressure = 0.0
	r.restyle()
	r.put_down(to, 0.0)


func highest(trip: Array) -> float:
	return trip.reduce(func(m, o): return maxf(m, o[0]), 0.0)


func steps() -> void:
	var l: Laptop = main.laptop
	var browser: AppBrowser = l.desk.browser
	var net: Network = main.network
	b = main.boards[0]
	Builds.lay(b, "Rocket logger, parachute and GPS")
	for d in b.parts + b.wires:
		b.solder(d.id)
	chip = b.chips()[0].id
	await upload(b, chip, "rocket_live")
	main.player.pick_up(b)
	main.load_board(main.rocket)
	main._panel.close()
	await need(await until(func(): return browser.devices().size() == 1, 20), "the rocket's board is on the Wi-Fi")
	l.desk.show_app("Browser")
	browser.go("http://%s/" % browser.devices().keys()[0])
	await need(await until(func(): return browser._page.text.contains("Height"), 10), "its page is up")
	var age := func(): return AppBrowser._now() - browser._good

	var trip := await fly("with the router", age, 33)
	var top := highest(trip)
	var lost := trip.filter(func(o): return o[1] > 2.2)
	check(trip.any(func(o): return o[0] > 15.0 and o[1] < 1.3), "the page follows it up")
	check(lost.size() > 0, "until it is out of reach: nothing new for %.1f s" % trip.reduce(func(m, o): return maxf(m, o[1]), 0.0))
	fetch(Vector3(-2, 0.05, 12))
	check(await until(func(): return age.call() < 1.0 and browser._page.text.contains("Highest"), 15), "back on the ground: " + browser._page.get_parsed_text().c_escape())
	var told: float = browser._page.get_parsed_text().get_slice("Highest: ", 1).to_float()
	check(absf(told - top) < 3.0, "it knows that it was %.1f m up, really %.1f" % [told, top])

	# The same flight with a mast in the field, a good way off so that the rocket isn't right above it.
	var mast: NetGear = main.add_furniture("ap_mast")
	mast.put_down(World.PAD_AT + Vector3(-25, 0, 18), 0.0)
	main.bank.give("cable_60")
	net.plug(mast, net.find_gear(Network.HOME), "cable_60")
	net.find_gear(Network.HOME).on = false
	await until(func(): return chip_on() == mast.uid, 15)
	await until(func(): return age.call() < 1.0, 15)  # until then it may still pick the strongest one anew
	net.find_gear(Network.HOME).on = true
	check(chip_on() == mast.uid, "the rocket is on the mast's signal now")
	await until(func(): return age.call() < 1.0, 10)
	main.player.global_position = mast.global_position + Vector3(-2.4, 0.02, 2.6)
	face(mast.global_position.lerp(World.PAD_AT, 0.1) + Vector3(0, 1.35, 0))
	trip = await fly("with a mast", age)
	check(trip.all(func(o): return o[1] < 2.2), "the page stays up to date all the way: at most %.1f s old" % trip.reduce(func(m, o): return maxf(m, o[1]), 0.0))
	fetch(Vector3(0.5, World.BENCH_TOP, -2.3))

	# The rocket logger's page as well, although the sketch is busy recording.
	# A board keeps the access point it joined first, here the router next to the bench. So that one is
	# off until the board is on the mast's signal and answers.
	await upload(b, chip, "rocket_logger")
	net.find_gear(Network.HOME).on = false
	await need(await until(func(): return chip_on() == mast.uid, 30), "the logger is on the mast's signal")
	for i in 10:
		if browser.devices():
			browser.go("http://%s/" % browser.devices().keys()[0])
			if await until(func(): return browser._page.text.contains("Height now"), 2):
				break
		await wait(0.5)
	await need(browser._page.text.contains("Height now"), "the logger's page is up: " + browser._page.get_parsed_text().c_escape())
	net.find_gear(Network.HOME).on = true
	await wait(2.0)
	await need(chip_on() == mast.uid, "and it stays there when the router is back")
	var heights := {}
	trip = await fly("with the logger", func():
		if browser._page.text.contains("flying"):
			heights[browser._page.get_parsed_text().get_slice("Height now: ", 1).to_float()] = true
		return age.call())
	check(chip_on() == mast.uid, "and was on it all the way")
	check(trip.all(func(o): return o[1] < 2.2) and heights.size() > 2, "its page is live in flight: heights %s" % [heights.keys()])
	check(await until(func(): return browser._page.text.contains("flight saved"), 40), "and tells of the flight afterwards: " + browser._page.get_parsed_text().c_escape())
	var file := HTTPRequest.new()
	root.add_child(file)
	file.timeout = 15.0
	file.request("http://127.0.0.1:%d/flight.csv" % BoardSim.radio_open(Network.LAPTOP, browser.devices().keys()[0], 80))
	var got: Array = await file.request_completed
	var rows: PackedStringArray = (got[3] as PackedByteArray).get_string_from_utf8().split("\n", false)
	var best := 0.0
	var gap := 0.0
	for i in range(2, rows.size()):
		best = maxf(best, rows[i].get_slice(",", 1).to_float())
		gap = maxf(gap, rows[i].get_slice(",", 0).to_float() - rows[i - 1].get_slice(",", 0).to_float())
	check(rows.size() > 300 and absf(best - highest(trip)) < 3.0 and gap < 0.08, "the recording has %d rows up to %.1f m (really %.1f), at most %.0f ms apart" % [rows.size() - 1, best, highest(trip), gap * 1000.0])
	fetch(Vector3(0.5, World.BENCH_TOP, -2.3))

	# Without any network: straight to a board at the pad.
	mast.on = false
	net.find_gear(Network.HOME).on = false
	l.put_down(World.PAD_AT + Vector3(3.0, 0.02, -2.0), 0.0)
	var g: ProtoBoard = main.add_board()
	g.put_down(World.PAD_AT + Vector3(2.4, 0.02, -2.0), 0.0)
	Builds.lay(g, "Ground station")
	var c: int = g.chips()[0].id
	upload(b, chip, "rocket_radio")
	await upload(g, c, "ground_station")
	g.plug(c, l)
	await need(await until(func(): return g.logs[c].contains("height:"), 20), "the ground station hears the rocket")
	var lcd: int = g.parts.filter(func(d): return d.kind == "lcd1602")[0].id
	check(g.looks[lcd].powered or g.looks[lcd].level > 0.3, "and its display is lit")
	main.player.global_position = g.global_position + Vector3(0, 0, 0.6)
	face(g.global_position)
	await wait(0.3)
	await shot("telemetry_ground_station")
	g.logs[c] = ""
	var seen := {"size": 0, "at": Time.get_ticks_msec()}
	trip = await fly("by radio", func():
		if g.logs[c].length() != seen.size:
			seen.size = g.logs[c].length()
			seen.at = Time.get_ticks_msec()
		return (Time.get_ticks_msec() - seen.at) / 1000.0)
	var said := 0.0
	var signals := []
	for line in g.logs[c].split("\n"):
		if line.begins_with("height:"):
			said = maxf(said, line.get_slice(":", 1).to_float())
			signals.append(line.get_slice("signal:", 1).to_int())
	check(absf(said - highest(trip)) < 4.0, "the ground station heard of %.1f m, really %.1f, at %s to %s dBm" % [said, highest(trip), signals.min(), signals.max()])


## The number of the access point the rocket's board is on.
func chip_on() -> int:
	var c: Dictionary = main.network.chips.get(chip, {})
	return c.bssid[5] if c.has("bssid") else -1
