extends "res://tests/kit.gd"
## Radio without Wi-Fi: a doorbell with nRF24 modules, a rocket that reports over LoRa from beyond
## any Wi-Fi, and the laptop's Bluetooth with an ESP32 and with an HC-05 on a Nano.
## HH_PART picks parts, doorbell, lora, lamp, module or values.


func steps() -> void:
	main.player.global_position = Vector3(0, 0.02, 2.0)
	var part := OS.get_environment("HH_PART")
	for p in ["parts", "doorbell", "lora", "lamp", "module", "values"]:
		if part in ["", p]:
			print("  -- " + p)
			await call(p)


## A ready-made board with its sketch in it.
func made(name_: String, sketch: String, at: Vector3, from := "../build/examples/") -> ProtoBoard:
	var b: ProtoBoard = main.add_board("half")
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
