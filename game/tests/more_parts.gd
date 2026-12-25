extends "res://tests/shop_parts.gd"
## The same for the parts that came later: thermometer on one wire, color display, SD card, shift
## register, stepper motors and voltage regulators.


func sketches() -> Dictionary:
	return {
		"Color thermometer": "color_thermometer", "Data logger": "data_logger", "Running lights": "running_lights",
		"Second hand": "second_hand", "Strong motor": "strong_motor", "Blink on 9 volts": "blink",
	}


func pages() -> Array:
	return [
		[["hc595", 1, 7], ["a4988", 11, 6], ["lm7805", 21, 4], ["ld1117", 26, 4], ["ds18b20", 1, 14], ["sdcard", 7, 14], ["buck", 22, 14]],
		[["tft", 17, 14]], [["stepper", 12, 14], ["nema17", 3, 4]],
	]


func steps() -> void:
	await super()
	for b in main.boards.slice(1):
		main.open_bench(b)
		await wait(0.4)
		await shot("more_" + str(main.boards.find(b)))
		main._editor.close()


func try_color_thermometer(b: ProtoBoard, chip: int) -> void:
	check(await until(func(): return b.logs[chip].contains("temperature:19"), 15), "color thermometer: %s" % b.logs[chip].right(60).c_escape())
	var before := frame(b, "tft")
	check(before.size() == 61440 and level(b, "tft") > 0.9, "color thermometer: the display shows a picture, lit at %.2f" % level(b, "tft"))
	var blue := func() -> int:
		# The first digits of the number, by the color of their dots.
		var f := frame(b, "tft")
		var n := 0
		for i in range(128 * 24 * 3, 128 * 52 * 3, 3):
			n += int(f[i + 2] > f[i] and f[i + 2] > 60) - int(f[i] > f[i + 2] and f[i] > 60)
		return n
	check(await until(func(): return blue.call() > 200, 5), "color thermometer: blue in the cold: %d" % blue.call())
	b.hand = "ds18b20"
	check(await until(func(): return b.logs[chip].contains("temperature:30"), 25), "color thermometer: feels a finger: %s" % b.logs[chip].right(40).c_escape())
	check(await until(func(): return blue.call() < -200, 5), "color thermometer: red when warm: %d" % blue.call())
	b.hand = ""


func try_data_logger(b: ProtoBoard, chip: int) -> void:
	check(await until(func(): return b.logs[chip].contains("Writing to /log1.csv"), 15), "data logger: finds its card: %s" % b.logs[chip].right(80).c_escape())
	await wait(7.0)
	var card := Paths.chips().path_join("card-%d.img" % part(b, "sdcard"))
	var files := BoardSim.card_files(card)
	check(files.size() == 1 and files[0].path == "log1.csv", "data logger: one file on the card: %s" % [files])
	main._editor.board = b
	main._editor._copy_card(card)
	main._editor.board = null
	var rows := FileAccess.get_file_as_string(Paths.downloads().path_join("log1.csv")).split("\r\n", false)
	check(rows.size() >= 3 and rows[0] == "seconds,temperature" and rows[1].get_slice(",", 1).begins_with("19"), "data logger: copied to the computer: %s" % [rows])
	check(main.laptop.desk.data.names == PackedStringArray(["seconds", "temperature"]), "data logger: open in the Data program: %s" % [main.laptop.desk.data.names])
	b.sim.reset_chip(chip)
	check(await until(func(): return b.logs[chip].contains("Writing to /log2.csv"), 15), "data logger: a new file after a reset")


func try_running_lights(b: ProtoBoard, _chip: int) -> void:
	var leds := b.parts.filter(func(d): return d.kind == "led")
	var seen := {}
	var before := []
	var most := 0
	var t := 0.0
	while t < 6.0 and (seen.size() < 8 or most < 4):
		var lit := leds.filter(func(d): return b.looks.get(d.id, {}).get("level", 0.0) > 0.1)
		if lit == before:  # and not the moment in which one pattern follows another
			most = maxi(most, lit.size())
		before = lit
		for d in lit:
			seen[d.id] = true
		await wait(0.05)
		t += 0.05
	check(seen.size() == 8 and most == 4, "running lights: %d of 8 light up, at most %d at once" % [seen.size(), most])


func try_second_hand(b: ProtoBoard, chip: int) -> void:
	await until(func(): return b.logs[chip].contains("second:"), 10)
	var from := level(b, "stepper")
	var second: int = b.logs[chip].strip_edges().get_slice(":", b.logs[chip].count(":")).to_int()
	await until(func(): return b.logs[chip].contains("second:%d" % (second + 9)), 20)
	await wait(0.3)
	var by := absf(level(b, "stepper") - from) * 60.0
	check(by > 8.0 and by < 10.5, "second hand: %.2f sixtieths of a turn in 9 seconds" % by)


func try_strong_motor(b: ProtoBoard, _chip: int) -> void:
	var knob := part(b, "pot")
	var driver := b.find(part(b, "a4988"))
	main._editor.board = b
	var why: String = main._editor._why_idle(driver, b.looks[driver.id])
	main._editor.board = null
	check(level(b, "a4988") < 0.5 and why.contains("8 V"), "strong motor: off without its supply: %s" % why)
	b.set_input(part(b, "psu"), 1.0)
	await wait(1.0)
	check(level(b, "a4988") > 0.5, "strong motor: the driver wakes up")
	var from := level(b, "nema17")
	await wait(1.0)
	check(absf(level(b, "nema17") - from) < 0.02, "strong motor: still in the middle")
	b.set_input(knob, 1.0)
	await wait(2.0)
	var right := level(b, "nema17") - from
	b.set_input(knob, 0.2)
	await wait(0.3)
	from = level(b, "nema17")
	await wait(2.0)
	var left := level(b, "nema17") - from
	check(absf(right) > 4.0 and absf(left) > 0.3 and signf(left) != signf(right) and absf(left) < absf(right), "strong motor: %.2f turns right, %.2f left" % [right, left])


func try_blink(b: ProtoBoard, chip: int) -> void:
	b.sim.set_usb(chip, false)
	b.unplug(chip)
	await wait(1.0)
	var l: Dictionary = b.looks[part(b, "lm7805")]
	check(l.powered and absf(l.volts - 5.0) < 0.15, "9 volts: the regulator gives %.2f V" % l.volts)
	check(await until(func(): return level(b, "led") > 0.05, 5), "9 volts: the LED lights up")
	check(await until(func(): return level(b, "led") < 0.01, 5), "9 volts: and goes out")
