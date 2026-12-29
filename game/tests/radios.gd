extends "res://tests/kit.gd"
## Radio without Wi-Fi: a doorbell with nRF24 modules, a rocket that reports over LoRa from beyond
## any Wi-Fi, one that shows its height live on four digits, and the laptop's Bluetooth with an ESP32 and with an HC-05 on a Nano.
## HH_PART picks parts, doorbell, lora, altitude, lamp, module or values.

var _before := ""  ## what the digits showed when last looked at
var _since := 0  ## the time when it changed, in milliseconds


func steps() -> void:
	main.player.global_position = Vector3(0, 0.02, 2.0)
	var part := OS.get_environment("HH_PART")
	for p in ["parts", "doorbell", "lora", "altitude", "lamp", "module", "values"]:
		if part in ["", p]:
			print("  -- " + p)
			await call(p)


## A ready-made board with its sketch in it.
func made(name_: String, sketch: String, at: Vector3, from := "../build/examples/") -> ProtoBoard:
	var b: ProtoBoard = main.add_board("full" if name_ in Builds.LARGE else "half")
	b.put_down(at, 0.0)
	Builds.lay(b, name_)
	for d in b.parts + b.wires:
		b.solder(d.id)
	var chip := chip_of(b)
	b.plug(chip, main.laptop)
	b.sim.set_usb(chip, true)
	b.logs[chip] = ""
	await wait(0.5)
	b.sim.flash(chip, ProjectSettings.globalize_path("res://" + from + ("" if from.ends_with("c3") else sketch)), sketch, Paths.boot_app0())
	await b.flashed
	return b


func chip_of(b: ProtoBoard) -> int:
	return b.chips()[0].id


func said(b: ProtoBoard) -> String:
	return b.logs[chip_of(b)]


func look(b: ProtoBoard, kind: String) -> Dictionary:
	return b.looks.get(b.parts.filter(func(d): return d.kind == kind)[0].id, {})


func hold(b: ProtoBoard, at: Vector3) -> void:
	b.freeze = true
	b.global_position = at


func parts() -> void:
	check(Parts.SHELVES.has("Radio"), "the shop has a shelf of radios")
	for k in ["nrf24", "hc05", "lora"]:
		check(Goods.price(k) > 0.0 and main.bank.has(k) == false, "%s costs %s" % [k, Bank.dollars(Goods.price(k))])
	for f in ["MakerNrf.h", "MakerLora.h", "MakerBluetooth.h"]:
		check(FileAccess.file_exists(Paths.library().path_join("src/" + f)), f + " is at hand")
	var b: ProtoBoard = main.boards[0]
	main.open_bench(b)
	main._editor._dist = 0.2
	main._editor._place_cam()
	for p in [["nrf24", 1], ["hc05", 11], ["lora", 20]]:
		check(b.add_part({"kind": p[0], "c": p[1], "y": 14, "rot": 0}) > 0, p[0] + " fits")
	await wait(0.3)
	await shot("radios_1_parts")
	main._editor._clear_board()
	for n in ["Rocket logger with LoRa", "Ground station with LoRa", "Radio doorbell, button", "Radio doorbell, bell", "Nano with Bluetooth"]:
		main._editor._clear_board()
		Builds.lay(b, n)
		await wait(0.3)
		check(b.looks.values().all(func(l): return not l.broken), n + " is laid out")
		await shot("radios_2_" + n.to_snake_case().replace(",", "").replace(" ", "_"))
	main._editor._clear_board()
	main._editor.close()
	# No ready-made board, old or new, may warn about its own wiring.
	var warned := []
	var i := 0
	for n in Builds.LIST:
		var one: ProtoBoard = main.add_board("full" if n in Builds.LARGE else "half")
		one.put_down(Vector3(-2.0 + (i % 12) * 0.4, World.BENCH_TOP + 0.003, -2.4 + i / 12 * 0.4), 0.0)
		i += 1
		one.event.connect(func(_id, what): warned.append([n, what]))
		Builds.lay(one, n)
	await wait(2.5)
	check(warned.is_empty(), "none of the %d ready-made boards warns about its wiring: %s" % [i, warned])


func doorbell() -> void:
	var one := await made("Radio doorbell, button", "doorbell_button", Vector3(-0.6, World.BENCH_TOP + 0.003, -2.4))
	var two := await made("Radio doorbell, bell", "doorbell_bell", Vector3(0.3, World.BENCH_TOP + 0.003, -2.4))
	await need(await until(func(): return said(one).contains("ready") and said(two).contains("ready"), 10), "both radios answer: %s %s" % [said(one).c_escape(), said(two).c_escape()])
	var push := func(on: float): one.set_input(one.parts.filter(func(d): return d.kind == "button")[0].id, on)
	push.call(1.0)
	check(await until(func(): return look(two, "buzzer").level > 600.0, 3), "a press rings the other board")
	push.call(0.0)
	check(await until(func(): return said(one).contains("The bell rings"), 2) and look(two, "nrf24").level < -20.0, "and the button knows: heard at %d dBm" % look(two, "nrf24").level)
	await wait(0.5)
	# The far end of the yard, and beyond.
	hold(two, Vector3(5, 1.0, 45))
	await wait(0.5)
	one.logs[chip_of(one)] = ""
	push.call(1.0)
	check(await until(func(): return said(one).contains("The bell rings") and look(two, "nrf24").level < -50.0, 3), "it reaches the far end of the yard: %d dBm" % look(two, "nrf24").level)
	hold(two, Vector3(5, 1.0, 2500))
	await wait(0.8)
	one.logs[chip_of(one)] = ""
	check(await until(func(): return said(one).contains("Nobody hears it"), 3) and not said(one).contains("rings"), "but not 2.5 km")
	push.call(0.0)


func lora() -> void:
	var up := await made("Rocket logger with LoRa", "rocket_lora", Vector3(-0.6, World.BENCH_TOP + 0.003, -2.4))
	var down := await made("Ground station with LoRa", "ground_lora", Vector3(0.3, World.BENCH_TOP + 0.003, -2.4))
	await need(await until(func(): return said(down).contains("height:"), 20), "the ground station hears the logger: " + said(up).c_escape())
	check(absf(said(down).get_slice("height:", 1).to_float()) < 2.0, "at height " + said(down).get_slice("height:", 1).get_slice("\n", 0).c_escape())
	down.unplug(chip_of(down))
	up.unplug(chip_of(up))
	hold(down, World.PAD_AT + Vector3(6, 0.8, 0))
	var words := look(down, "lcd1602").get("frame", PackedByteArray()) as PackedByteArray
	# A real flight, with the board in the rocket.
	main.player.pick_up(up)
	main.load_board(main.rocket)
	main._panel.close()
	var r: RocketNode = main.rocket
	r.design.chute = "chute_bag"
	r.fill(0.6)
	r.restyle()
	r.put_down(World.PAD_AT, 0.0)
	await need(r.on_pad, "the rocket stands on the pad")
	for i in 25:
		main.pump()
	await wait(1.0)
	main.launch()
	var least := 0.0
	var gap := 0.0
	var before := -1.0
	var quiet := 0.0
	while r.flying:
		var level: float = look(down, "lora").level
		least = minf(least, level)
		quiet = 0.0 if level != before else quiet + 0.1
		gap = maxf(gap, quiet)
		before = level
		await wait(0.1)
	check(least < -25.0 and gap < 1.6, "heard all the way, down to %d dBm, at most %.1f s without news" % [least, gap])
	check(look(down, "lcd1602").frame != words, "and the display shows it")
	r.design.pressure = 0.0
	r.restyle()
	r.put_down(Vector3(-2, 0.05, 12), 0.0)
	# Far beyond Wi-Fi: 3 km up.
	var far: Vector3 = down.global_position + Vector3(400, 3000, 0)
	var way := Network.loss({"at": far, "gain": 1.0}, {"at": down.global_position, "gain": 1.0}, Network.LONG_WAVE)
	var wifi := Network.reach({"at": far, "gain": 0.0}, {"at": down.global_position, "gain": 0.0})
	check(way < 115.0 and wifi < Network.LOST, "3 km up LoRa loses %.0f dB, and Wi-Fi is at %.0f dBm" % [way, wifi])


## What the four digits show, as a player reads them: "?" for what is no digit.
func digits(b: ProtoBoard) -> String:
	const SHAPES := {"ABCDEF": "0", "BC": "1", "ABDEG": "2", "ABCDG": "3", "BCFG": "4", "ACDFG": "5", "ACDEFG": "6", "ABC": "7", "ABCDEFG": "8", "ABCDFG": "9", "G": "-", "": " "}
	var out := ""
	var all := b.parts.filter(func(d): return d.kind == "seg7")
	all.sort_custom(func(x, y): return x.c < y.c)
	var frames := all.map(func(d): return b.looks.get(d.id, {}).get("frame", PackedByteArray()))
	var most: int = frames.reduce(func(m, f): return maxi(m, Array(f).max() if f else 0), 0)
	for f: PackedByteArray in frames:
		var on := ""
		for i in f.size():
			if f[i] > maxi(24, most / 2):  # what fades away next to brighter ones doesn't count
				on += "ABCDEFG."[i]
		out += SHAPES.get(on.trim_suffix("."), "?") + ("." if on.ends_with(".") else "")
	return out


## The number on them, or NAN. For a moment after a change the eye still sees a bit of the old digit
## in the new one, for up to two pictures. So it only counts when it stays the same for longer. By the clock, because
## a slow computer draws only three pictures of each number.
func number(b: ProtoBoard) -> float:
	var t := digits(b).strip_edges()
	var now := Time.get_ticks_msec()
	if t != _before:
		_before = t
		_since = now
	return t.to_float() if now - _since >= 25 and t.is_valid_float() else NAN


func altitude() -> void:
	var twice := ["rocket_logger", "flight_computer"].map(func(n): return FileAccess.get_file_as_string("res://examples/%s/rocket_tools.h" % n))
	check(twice[0] == twice[1] and twice[0] != "", "the logger and the flight computer share the same rocket_tools.h")
	var up := await made("Flight computer", "flight_computer", Vector3(-0.6, World.BENCH_TOP + 0.003, -2.4))
	var down := await made("Altitude display", "altitude_display", Vector3(0.1, World.BENCH_TOP + 0.003, -2.4))
	await need(await until(func(): return said(down).contains("Radio ready") and said(up).contains("radio ok"), 15), "both radios answer: %s %s" % [said(up).right(60).c_escape(), said(down).right(60).c_escape()])
	check(said(up).contains("barometer ok, motion sensor ok"), "and the sensors")
	check(await until(func(): return number(down) < 1.0, 15), "on the ground it shows about 0: '%s'" % digits(down))
	check(await until(func(): return look(up, "led").level > 0.2, 1), "the red light says that somebody hears it: %.2f" % look(up, "led").level)
	# It passes on what it hears, on a page of its own.
	var browser: AppBrowser = main.laptop.desk.browser
	var its := func() -> String:
		var where := browser.devices()
		for a in where:
			if where[a].id == chip_of(down):
				return a
		return ""
	await need(await until(func(): return its.call() != "", 20), "the display is on the Wi-Fi")
	main.laptop.desk.show_app("Browser")
	browser.go("http://%s/" % its.call())
	check(await until(func(): return browser._page.text.contains("ready"), 10), "its page: " + browser._page.get_parsed_text().c_escape())
	# A request that gets lost holds the page up for a moment, not for twelve seconds.
	var deaf := TCPServer.new()
	deaf.listen(0, "127.0.0.1")
	await until(func(): return browser._http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED and browser._patience < 4.0, 6)
	var good := browser._good
	browser._next = INF
	browser._http.timeout = browser._patience
	browser._http.request("http://127.0.0.1:%d/" % deaf.get_local_port())
	check(await until(func(): return browser._good > good, 6) and browser._good - good < 5.0, "a lost request is asked again: the page was %.1f s old" % (browser._good - good))
	deaf.stop()
	# The digits take turns, and still no picture may catch one of them dark, or show one's segments on another.
	# While the number changes, one picture may show a bit of both.
	var odd := {}
	var least := 255
	var last := ["", ""]
	for i in 90:
		await process_frame
		var t := digits(down).strip_edges()
		if t == last[0] and last[1] != t and not (last[1].is_valid_float() and last[1].to_float() < 1.0):
			odd[last[1]] = true
		last = [last[1], t]
		least = mini(least, Array(down.looks[down.parts.filter(func(d): return d.kind == "seg7" and d.c == 53)[0].id].frame).max())
	check(odd.is_empty(), "and doesn't flicker: %s in 90 pictures, at least %d of 255 bright" % [odd.keys(), least])
	main.open_bench(down)
	main._editor._dist = 0.24
	main._editor._place_cam()
	await wait(0.3)
	await shot("radios_6_display")
	main._editor.close()
	down.unplug(chip_of(down))
	up.unplug(chip_of(up))
	check(await until(func(): return digits(down).strip_edges() == "", 3), "it has no battery: pulling the cable makes it dark")
	var cell := down.add_part({"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0})
	down.solder(cell)
	check(cell > 0 and await until(func(): return number(down) < 1.0, 10), "with a battery it can be carried around: '%s'" % digits(down))
	var warm := look(down, "lipo")
	down.remove(cell)
	await wait(1.0)
	down.plug(chip_of(down), main.laptop)
	check(await until(func(): return number(down) < 1.0, 10), "and plugged in it shows its height again: '%s', the battery said %s" % [digits(down), warm])
	# A real flight, with the board in the rocket.
	main.player.pick_up(up)
	main.load_board(main.rocket)
	main._panel.close()
	var r: RocketNode = main.rocket
	await need(r.board == up, "the flight computer fits in the nose")
	r.design.chute = "chute_bag"
	r.fill(0.6)
	r.restyle()
	r.put_down(World.PAD_AT, 0.0)
	await need(r.on_pad, "the rocket stands on the pad")
	for i in 30:
		main.pump()
	await wait(2.0)
	check(await until(func(): return number(down) < 2.0, 5), "on the pad it still shows about 0: '%s'" % digits(down))
	main.launch()
	var start: Vector3 = r.global_position
	var top := 0.0
	var shown := []
	var longest := 0  ## milliseconds without a number that one could read
	var worst := 0.0
	var late := []  ## [time, how high it really was]
	var before := func(ms: int, h: float) -> float:  # how far off that is from where it was in the time before
		return late.filter(func(x): return x[0] > late[-1][0] - ms).map(func(x): return absf(x[1] - h)).min()
	var pages := {}
	var page_off := 0.0
	var began := Time.get_ticks_msec()
	var read_at := began
	while r.flying:
		var real: float = r.global_position.y - start.y
		var paper := browser._page.get_parsed_text()
		if paper.contains("Height ") and not pages.has(paper) and Time.get_ticks_msec() - began > 2500:
			var h := paper.get_slice("Height ", 1).to_float()
			page_off = maxf(page_off, before.call(1500, h))
			pages[paper] = h
		top = maxf(top, real)
		late.append([Time.get_ticks_msec(), real])
		var n := number(down)
		longest = maxi(longest, late[-1][0] - read_at)
		if not is_nan(n):
			read_at = late[-1][0]
		if is_nan(n):
			pass
		elif Time.get_ticks_msec() - began > 1500:
			if shown.is_empty() or shown[-1] != n:
				shown.append(n)
			# A little old when it arrives: compare with the last half second.
			worst = maxf(worst, before.call(500, n))
		await process_frame
	print("  it showed ", shown)
	check(shown.size() > 30 and longest < 330, "in flight the number climbs and falls: %d different ones, never more than %d ms without one" % [shown.size(), longest])
	check(worst < 3.0, "never more than %.1f m off" % worst)
	check(absf(shown.max() - top) < 3.0, "up to %.1f, and it really was %.1f m" % [shown.max(), top])
	check(r.last_flight.chute, "the parachute opened")
	print("  the page showed ", pages.values())
	var words := pages.keys().map(func(t): return t.get_slice("says: ", 1).get_slice("\n", 0))
	check(pages.size() > 5 and page_off < 4.0 and words.has("up") and words.has("parachute"), "the page follows the flight too: %d times something new, never more than %.1f m off" % [pages.size(), page_off])
	check(await until(func(): return browser._page.get_parsed_text().contains("landed"), 6), "and tells that it landed: " + browser._page.get_parsed_text().c_escape())
	check(absf(browser._page.get_parsed_text().get_slice("Highest: ", 1).to_float() - top) < 3.0, "with the right top height")
	var seen := {}
	var end := Time.get_ticks_msec() + 8000
	while Time.get_ticks_msec() < end:
		seen[digits(down).strip_edges()] = true
		await process_frame
	check(seen.has("") and seen.keys().any(func(k): return absf(k.to_float() - top) < 3.0), "after landing the top height blinks: %s" % [seen.keys()])
	# When the rocket falls silent, the page says so.
	r.board.sim.set_usb(chip_of(up), false)
	for d in up.parts:
		if d.kind == "nrf24":
			up.remove(d.id)
			break
	check(await until(func(): return browser._page.text.contains("No signal!"), 8), "without the rocket's radio: " + browser._page.get_parsed_text().c_escape())
	down.unplug(chip_of(down))


func app() -> AppBluetooth:
	main.laptop.desk.show_app("Bluetooth")
	return main.laptop.desk.bluetooth


func find_(a: AppBluetooth, name_: String) -> Dictionary:
	for s in a._seen:
		if s.name == name_:
			return s
	return {}


func lamp() -> void:
	var a := app()
	await wait(0.6)
	check(a._seen.is_empty(), "nothing in reach at first")
	var b := await made("Blink on a battery", "bluetooth_lamp", Vector3(-0.3, World.BENCH_TOP + 0.003, -2.3))
	b.unplug(chip_of(b))
	await need(await until(func(): return not find_(a, "Lamp").is_empty(), 20), "the lamp shows itself: " + said(b).right(200).c_escape())
	var s := find_(a, "Lamp")
	check(s.le and s.open and s.rssi > -75, "at %d dBm" % s.rssi)
	# The way a player does it: the button in the list, then typing.
	main.open_laptop(main.laptop)
	await wait(1.2)
	await shot("radios_3_list")
	await need(await _click(a, "Connect"), "there is a button to connect")
	await need(await until(func(): return a.ready_() and a._talk.visible, 10), "connected: " + a._now.text)
	a._line.grab_focus()
	await type_text("on")
	await tap(KEY_ENTER)
	check(await until(func(): return a.text.contains("The lamp is on") and look(b, "led").level > 0.05, 5), "typing on lights it: " + a.text.c_escape())
	a.send("purple")
	check(await until(func(): return a.text.contains("Type on or off"), 5), "it says what it understands")
	await wait(0.3)
	await shot("radios_4_talk")
	a.send("off")
	check(await until(func(): return look(b, "led").level < 0.01, 5), "and off goes out")
	main.close_laptop()
	hold(b, Vector3(0, 1.0, 120))
	check(await until(func(): return not a.ready_(), 6), "out of reach it breaks off: " + a._now.text)
	check(await until(func(): return a._seen.is_empty(), 5), "and is gone from the list")
	hold(b, Vector3(-0.3, World.BENCH_TOP + 0.003, -2.3))
	await need(await until(func(): return not find_(a, "Lamp").is_empty(), 8), "back it is found again")
	a.connect_to(find_(a, "Lamp").addr, true)
	check(await until(func(): return a.ready_(), 10), "and connects again")
	a.disconnect_()
	check(a._state.stage == 0 and a._now.text == "Not connected.", "until the player ends it")


func _click(from: Control, text: String) -> bool:
	for b in from.find_children("*", "Button", true, false):
		if b.text == text and b.is_visible_in_tree():
			await desk_click(b)
			return true
	return false


func module() -> void:
	var a := app()
	var b := await made("Nano with Bluetooth", "bluetooth_module", Vector3(-0.3, World.BENCH_TOP + 0.003, -2.3))
	await need(await until(func(): return not find_(a, "HC-05").is_empty(), 10), "the module shows itself")
	check(look(b, "hc05").level == 1.0 and not look(b, "hc05").broken, "it waits, unharmed by the Nano's 5 V")
	var addr: String = find_(a, "HC-05").addr
	a.connect_to(addr, false, "0000")
	check(await until(func(): return a._state.failed != "", 12) and not a.ready_(), "a wrong PIN is refused: " + a._now.text)
	await wait(0.5)
	a.connect_to(addr, false, "1234")
	await need(await until(func(): return a.ready_(), 12), "the right one is taken: " + a._now.text)
	check(await until(func(): return look(b, "hc05").level == 2.0, 2), "its light shows that")
	a.send("on")
	check(await until(func(): return a.text.contains("The LED is on") and look(b, "nano").level > 0.5, 6), "the Nano hears on: " + a.text.c_escape())
	main.open_laptop(main.laptop)
	await wait(1.0)
	await shot("radios_5_module")
	main.close_laptop()
	# Switched off with its board.
	b.unplug(chip_of(b))
	check(await until(func(): return not a.ready_(), 6), "without power the connection is gone: " + a._now.text)


## A device without a serial port: its values, one by one. The sketch is tests/sketches/ble_both.
func values() -> void:
	var a := app()
	var b := await made("Blink", "ble_both", Vector3(-0.3, World.BENCH_TOP + 0.003, -2.3), "../build/proof/both_c3")
	await need(await until(func(): return not find_(a, "the value").is_empty(), 20), "it shows itself: " + said(b).right(80).c_escape())
	a.connect_to(find_(a, "the value").addr, true)
	await need(await until(func(): return a.ready_(), 15), a._now.text)
	check(a._values.get_parent().visible and not a._talk.visible, "a list of values instead of a terminal")
	main.open_laptop(main.laptop)
	await wait(1.0)
	var row := func() -> Node:
		for r in a._values.get_children():
			for e in a._state.entries:
				if r.get_meta("handle", -1) == e.handle and e.id.begins_with("BEB5483E"):
					return r
		return null
	await need(row.call() != null, "with the sketch's own value in it")
	await need(await _click(row.call(), "Read"), "that has a button to read it")
	check(await until(func(): return row.call().get_meta("value").text == "42", 5), "it is " + row.call().get_meta("value").text)
	b.logs[chip_of(b)] = ""
	var field: LineEdit = row.call().find_children("*", "LineEdit", true, false)[0]
	field.text_submitted.emit("99")
	check(await until(func(): return said(b).contains("written 99"), 5), "the board gets what is written: " + said(b).c_escape())
	await _click(row.call(), "Read")
	check(await until(func(): return row.call().get_meta("value").text == "99", 5), "and it is %s from then on" % row.call().get_meta("value").text)
	await shot("radios_6_values")
	main.close_laptop()
