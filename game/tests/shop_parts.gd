extends "res://tests/kit.gd"
## Lays out every ready-made board, flashes its sketch (compiled beforehand by tools/build_examples.sh)
## and uses it: covers the light sensor, turns the knob, types the code. Also looks at every part.

const SKETCH := {
	"Parking sensor": "parking_sensor", "Night light": "night_light", "Burglar alarm": "burglar_alarm", "Weather station": "weather_station",
	"Rainbow strip": "strip_rainbow", "Fan": "fan_speed", "Code lock": "code_lock", "Button and buzzer": "beeper", "Blink": "web_switch",
}

var done_ := {}


func sketches() -> Dictionary:
	return SKETCH


## Parts to look at together: kind, column and row.
func pages() -> Array:
	return [
		[["esp32s3", 2, 3]], [["esp32c6", 2, 3], ["xiao_c3", 21, 4]], [["uno", 4, 6], ["xiao_s3", 21, 6]],
		[["switch", 1, 4], ["npn", 6, 4], ["mosfet", 11, 4], ["tmp36", 16, 4], ["rgbled", 21, 4], ["touch", 26, 7], ["sht31", 1, 13], ["bh1750", 7, 13], ["compass", 14, 13], ["ina219", 22, 13]],
		[["seg7", 1, 6], ["relay", 8, 14], ["joystick", 18, 14], ["encoder", 24, 14]],
		[["ds3231", 3, 14], ["ads1115", 12, 14], ["mlx90614", 24, 14], ["hcsr04", 3, 5], ["pir", 14, 6], ["mq2", 22, 6]],
		[["lcd1602", 8, 14], ["dht22", 25, 14]], [["keypad", 2, 5], ["ws2812", 18, 6]],
	]


func steps() -> void:
	main.player.global_position = Vector3(0, 0.02, 2.0)
	for k in Parts.ORDER:
		check(Parts.INFO.has(k), "%s is in the catalogue" % k) if not Parts.INFO.has(k) else null
	var only := OS.get_environment("HH_ONLY")
	if only == "":
		await gallery()
	var names := sketches().keys().filter(func(n): return only in ["", n])
	var i := 0
	for name_ in names:
		_one(name_, Vector3(-1.5 + (i % 5) * 0.4, World.BENCH_TOP + 0.003, -2.35 - (i / 5) * 0.3))
		i += 1
	await until(func(): return done_.size() == names.size(), 150)
	for name_ in names:
		check(done_.has(name_), "%s ran to the end" % name_) if not done_.has(name_) else null


## Every part on a board, for a picture.
func gallery() -> void:
	var b: ProtoBoard = main.boards[0]
	var pages := pages()
	main.open_bench(b)
	main._editor._dist = 0.2
	main._editor._place_cam()
	for n in pages.size():
		main._editor._clear_board()
		for p in pages[n]:
			check(b.add_part({"kind": p[0], "c": p[1], "y": p[2], "rot": 0}) > 0, p[0] + " fits")
		if n == 3 and pages.size() > 4:
			b.add_part({"kind": "ldr", "c": 1, "y": 7, "c2": 3, "y2": 7})
			b.add_part({"kind": "thermistor", "c": 6, "y": 7, "c2": 8, "y2": 7})
			b.add_part({"kind": "diode", "c": 11, "y": 7, "c2": 15, "y2": 7})
			b.add_part({"kind": "motor", "c": 20, "y": 7, "c2": 21, "y2": 7})
		await wait(0.2)
		await shot("%s_%d" % [get_script().resource_path.get_file().get_basename(), n])
	main._editor._clear_board()
	main._editor.close()


func _one(name_: String, at: Vector3) -> void:
	var b: ProtoBoard = main.add_board("full" if name_ in Builds.LARGE else "half")
	b.put_down(at, 0.0)
	Builds.lay(b, name_)
	var chip: int = b.chips()[0].id
	b.plug(chip, main.laptop)
	b.sim.set_usb(chip, true)
	b.logs[chip] = ""
	await wait(0.5)
	b.sim.flash(chip, ProjectSettings.globalize_path("res://../build/examples/" + sketches()[name_]), sketches()[name_], Paths.boot_app0())
	await b.flashed
	await wait(1.5)
	await call("try_" + sketches()[name_], b, chip)
	done_[name_] = true
	if DisplayServer.get_name() != "headless":
		print("  %s took part" % name_)


func part(b: ProtoBoard, kind: String) -> int:
	return b.parts.filter(func(d): return d.kind == kind)[0].id


func level(b: ProtoBoard, kind: String) -> float:
	return b.looks.get(part(b, kind), {}).get("level", 0.0)


func frame(b: ProtoBoard, kind: String) -> PackedByteArray:
	return b.looks.get(part(b, kind), {}).get("frame", PackedByteArray())


func try_night_light(b: ProtoBoard, chip: int) -> void:
	check(level(b, "led") < 0.05, "night light: off by day: %s" % b.logs[chip].right(20).c_escape())
	b.hand = "ldr"
	check(await until(func(): return level(b, "led") > 0.1, 6), "night light: on when covered: %s" % b.logs[chip].right(20).c_escape())
	b.hand = ""


func try_parking_sensor(b: ProtoBoard, chip: int) -> void:
	check(not await until(func(): return level(b, "buzzer") > 0.0, 1.5), "parking sensor: silent with nothing near: %s" % b.logs[chip].right(20).c_escape())
	b.hand = "hcsr04"
	check(await until(func(): return level(b, "buzzer") > 1500.0, 6), "parking sensor: beeps at a hand: %s" % b.logs[chip].right(20).c_escape())
	check(await until(func(): return level(b, "buzzer") == 0.0, 0.5), "parking sensor: and the beep is short")
	b.hand = ""
	# And by walking up to it.
	await wait(1.0)
	main.player.global_position = b.global_position + b.global_basis.z * 0.75 - Vector3(0, World.BENCH_TOP, 0)
	check(await until(func(): return level(b, "buzzer") > 1500.0, 6), "parking sensor: beeps at the player: %s" % b.logs[chip].right(20).c_escape())
	main.player.global_position = Vector3(0, 0.02, 2.0)


func try_burglar_alarm(b: ProtoBoard, _chip: int) -> void:
	await wait(3.0)
	b.hand = "pir"
	check(await until(func(): return level(b, "buzzer") > 1000.0 and level(b, "led") > 0.05, 8), "burglar alarm: siren and light")
	b.hand = ""
	check(await until(func(): return level(b, "pir") < 0.5, 20), "burglar alarm: calms down")


func try_weather_station(b: ProtoBoard, chip: int) -> void:
	check(await until(func(): return b.logs[chip].contains("temperature:19"), 15), "weather station: %s" % b.logs[chip].right(60).c_escape())
	var before := frame(b, "lcd1602")
	check(before.size() == 5184, "weather station: the LCD shows a picture")
	b.hand = "dht22"
	check(await until(func(): return b.logs[chip].contains("humidity:88"), 12), "weather station: feels a breath: %s" % b.logs[chip].right(60).c_escape())
	check(await until(func(): return frame(b, "lcd1602") != before, 6), "weather station: and the LCD changes")
	b.hand = ""


func try_strip_rainbow(b: ProtoBoard, _chip: int) -> void:
	var before := frame(b, "ws2812")
	check(before.size() == 24 and before[0] > 50 and before[1] < 20, "rainbow: starts at red: %s" % [before.slice(0, 6)])
	for i in 5:
		b.set_axis(part(b, "encoder"), 0, i + 1.0)
		await wait(0.3)
	var after := frame(b, "ws2812")
	check(after != before and after[1] > 50, "rainbow: the knob moves it on: %s" % [after.slice(0, 6)])


func try_fan_speed(b: ProtoBoard, _chip: int) -> void:
	b.set_input(part(b, "pot"), 1.0)
	await wait(2.0)
	var fast := absf(level(b, "motor"))
	b.set_input(part(b, "pot"), 0.45)
	await wait(2.0)
	var slow := absf(level(b, "motor"))
	b.set_input(part(b, "pot"), 0.0)
	var stops := await until(func(): return absf(level(b, "motor")) < 2.0, 20)
	check(fast > 20.0 and slow > 3.0 and slow < fast * 0.9 and stops, "fan: %.0f, %.0f and %.0f turns a second" % [fast, slow, absf(level(b, "motor"))])


func try_code_lock(b: ProtoBoard, chip: int) -> void:
	var pad := part(b, "keypad")
	check(level(b, "servo") < 10.0, "code lock: locked at %.0f degrees" % level(b, "servo"))
	for key in [1, 2, 3, 5]:  # places on the pad: 1 2 3 and, on the second row, 4
		b.set_input(pad, key)
		await wait(0.35)
		b.set_input(pad, 0)
		await wait(0.35)
	check(await until(func(): return level(b, "servo") > 80.0, 4), "code lock: opens at %.0f degrees: %s" % [level(b, "servo"), b.logs[chip].right(80).c_escape()])
	check(await until(func(): return level(b, "servo") < 10.0, 9), "code lock: and locks again")


func try_beeper(b: ProtoBoard, _chip: int) -> void:
	b.set_input(part(b, "button"), 1.0)
	check(await until(func(): return level(b, "buzzer") > 300.0, 4), "button and buzzer: beeps")
	b.set_input(part(b, "button"), 0.0)


func try_web_switch(b: ProtoBoard, chip: int) -> void:
	check(await until(func(): return b.logs[chip].contains("http://"), 25), "web switch: joins the Wi-Fi")
	var browser: AppBrowser = main.laptop.desk.browser
	var ip: String = b.logs[chip].get_slice("http://", 1).strip_edges()
	browser.go("http://%s/" % ip)
	check(await until(func(): return browser._page.text.contains("It is off"), 12), "web switch: its page")
	browser.go("http://%s/on" % ip)
	check(await until(func(): return level(b, "led") > 0.05, 12), "web switch: a click lights the LED")
