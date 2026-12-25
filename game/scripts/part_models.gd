class_name PartModels
## Models of the parts that came with the shop. Each is built around its first pin's hole.

const P := Parts.P
const MM := 0.001
const GOLD := Color(0.85, 0.7, 0.35)
const BLACK := Color(0.05, 0.05, 0.06)
const STEEL := Color(0.78, 0.79, 0.81)


static func build(n: Node3D, d: Dictionary) -> void:
	match d.kind:
		"esp32s3": _devkit(n, "esp32s3", 22, 9, Vector2(69, 25.5), "ESP32-S3-WROOM-1", Vector2(25.5, 18), 2)
		"esp32c6": _devkit(n, "esp32c6", 16, 9, Vector2(52, 25.5), "ESP32-C6-WROOM-1", Vector2(18, 18), 2)
		"xiao_c3": _xiao(n, "xiao_c3", "ESP32-C3")
		"xiao_s3": _xiao(n, "xiao_s3", "ESP32-S3")
		"xiao_sense": _xiao_sense(n)
		"uno": _uno_plug(n)
		"switch": _switch(n)
		"npn": _to92(n, "2N2222")
		"tmp36": _to92(n, "TMP36")
		"mosfet": _to220(n, "mosfet", "IRLZ44N")
		"lm7805": _to220(n, "lm7805", "L7805CV")
		"ld1117": _to220(n, "ld1117", "LD1117V33")
		"rgbled": _rgbled(n)
		"seg7": _seg7(n)
		"ws2812": _strip(n)
		"lcd1602": _lcd(n)
		"joystick": _joystick(n)
		"encoder": _encoder(n)
		"keypad", "stepper", "nema17":
			Parts._header(n, Parts.INFO[d.kind].pins.size(), 0)
			for p in Parts.INFO[d.kind].pins:
				MeshKit.label(n, p[0], Vector3(p[1] * P, 2.6 * MM, 0), 1.0, Color.WHITE, Vector3(-90, 90, 0))
		"tft": _tft(n)
		"hc595": _dip(n, "hc595", 8, "74HC595N")
		"atmega": _dip(n, "atmega", 14, "ATMEGA328P")
		"serial":
			var mid := _breakout(n, "serial", Vector2(16, 24), Color(0.55, 0.07, 0.08), "")
			Parts._usb(n, mid + Vector3(0, 2.2, -10.5) * MM, Vector3(7.5, 2.9, 6))
			MeshKit.box(n, Vector3(5, 0.9, 5) * MM, MeshKit.mat(BLACK, 0.4), mid + Vector3(0, 1.1, 1.5) * MM)
			MeshKit.label(n, "CP2102", mid + Vector3(0, 1.6, 1.5) * MM, 1.1, Color(0.8, 0.8, 0.8))
		"a4988": _stepstick(n)
		"ds18b20":
			var mid := _breakout(n, "ds18b20", Vector2(13, 17), Color(0.05, 0.05, 0.06), "")
			var black := MeshKit.mat(BLACK, 0.5)
			MeshKit.cyl(n, 2.3 * MM, 4.6 * MM, black, mid + Vector3(0, 3.0, -4) * MM, Vector3(90, 0, 0))
			MeshKit.box(n, Vector3(4.4, 1.6, 4.6) * MM, black, mid + Vector3(0, 4.4, -4) * MM)
			MeshKit.label(n, "18B20", mid + Vector3(0, 5.25, -4) * MM, 1.2, Color(0.85, 0.85, 0.85))
		"sdcard":
			var mid := _breakout(n, "sdcard", Vector2(24, 30), Color(0.06, 0.2, 0.5), "")
			MeshKit.box(n, Vector3(15, 2, 15) * MM, MeshKit.mat(STEEL, 0.3, 0.9), mid + Vector3(0, 1.6, -5.5) * MM)
			MeshKit.box(n, Vector3(11, 0.8, 13) * MM, MeshKit.mat(Color(0.09, 0.09, 0.1), 0.5), mid + Vector3(0, 1.6, -13) * MM)
			MeshKit.label(n, "SD  16 GB", mid + Vector3(0, 2.05, -16) * MM, 1.7, Color(0.9, 0.9, 0.9))
		"nrf24":
			var mid := _breakout(n, "nrf24", Vector2(22, 36), Color(0.05, 0.05, 0.06), "")
			MeshKit.box(n, Vector3(10.5, 3.4, 4) * MM, MeshKit.mat(STEEL, 0.25, 0.9), mid + Vector3(0, 2.9, 10) * MM)
			MeshKit.box(n, Vector3(15, 2.2, 14) * MM, MeshKit.mat(STEEL, 0.25, 0.9), mid + Vector3(0, 2.3, -1) * MM)
			MeshKit.label(n, "nRF24L01+", mid + Vector3(0, 3.5, -1) * MM, 1.7, Color(0.2, 0.2, 0.22))
			_rod(n, mid + Vector3(0, 1.2, -14) * MM, 52)
		"lora":
			var mid := _breakout(n, "lora", Vector2(24, 29), Color(0.04, 0.22, 0.14), "")
			MeshKit.box(n, Vector3(15, 2.2, 14) * MM, MeshKit.mat(STEEL, 0.25, 0.9), mid + Vector3(0, 2.3, 0) * MM)
			MeshKit.label(n, "LoRa 868", mid + Vector3(0, 3.5, 0) * MM, 1.7, Color(0.2, 0.2, 0.22))
			_rod(n, mid + Vector3(8, 1.2, -11) * MM, 44)
		"hc05":
			var mid := _breakout(n, "hc05", Vector2(16, 37), Color(0.05, 0.16, 0.42), "")
			MeshKit.box(n, Vector3(13, 0.9, 26) * MM, MeshKit.mat(Color(0.04, 0.28, 0.2), 0.5), mid + Vector3(0, 1.7, -4.5) * MM)
			MeshKit.box(n, Vector3(6, 0.9, 6) * MM, MeshKit.mat(BLACK, 0.35), mid + Vector3(-1.5, 2.6, 1) * MM)
			MeshKit.box(n, Vector3(5, 0.9, 4.5) * MM, MeshKit.mat(BLACK, 0.35), mid + Vector3(1.5, 2.6, -5.5) * MM)
			_zigzag(n, mid + Vector3(-5, 2.25, -15.5) * MM, 5, Vector2(2.2, 4))
			Parts._led_smd(n, "led", mid + Vector3(-5, 1.6, 11.5) * MM, Color(1.0, 0.2, 0.1))
		"buck":
			var mid := _breakout(n, "buck", Vector2(22, 28), Color(0.05, 0.16, 0.42), "")
			MeshKit.box(n, Vector3(8, 6, 8) * MM, MeshKit.mat(Color(0.25, 0.25, 0.26), 0.7), mid + Vector3(-4.5, 3.6, -1) * MM)
			MeshKit.box(n, Vector3(9, 6, 4.5) * MM, MeshKit.mat(Color(0.15, 0.3, 0.75), 0.5), mid + Vector3(4.5, 3.6, -9) * MM)
			MeshKit.cyl(n, 1.2 * MM, 1 * MM, MeshKit.mat(Color(0.85, 0.7, 0.3), 0.3, 0.9), mid + Vector3(8, 6.9, -9) * MM).name = "screw"
			for x in [-7, 7]:
				MeshKit.cyl(n, 3.2 * MM, 7 * MM, MeshKit.mat(STEEL, 0.3, 0.8), mid + Vector3(x, 4.1, 6) * MM)
		"ribbon":
			# A shroud with a notch round two rows of pins, and the plug that sits in it.
			var grey := MeshKit.mat(Color(0.13, 0.13, 0.14), 0.55)
			for z in [-3.9, 3.9]:
				MeshKit.box(n, Vector3(8 * 2.54 + 5, 8.5, 1.0) * MM, grey, Vector3(3.5 * P, 4.25 * MM, z * MM))
			for x in [-1, 1]:
				MeshKit.box(n, Vector3(1.0, 8.5, 7.8) * MM, grey, Vector3(3.5 * P + x * 12.2 * MM, 4.25 * MM, 0))
			MeshKit.box(n, Vector3(8 * 2.54 + 3, 1.5, 7) * MM, grey, Vector3(3.5 * P, 0.75 * MM, 0))
			var plug := MeshKit.box(n, Vector3(8 * 2.54 + 1.5, 9, 6) * MM, MeshKit.mat(Color(0.22, 0.22, 0.24), 0.5), Vector3(3.5 * P, 8 * MM, 0))
			plug.name = "plug"
			MeshKit.label(n, "1", Vector3(-3.3 * MM, 0.4 * MM, 0), 2.2, Color(0.9, 0.9, 0.9))
		"touch":
			var mid := _breakout(n, "touch", Vector2(15, 11), Color(0.75, 0.08, 0.07), "")
			MeshKit.cyl(n, 4.2 * MM, 0.15 * MM, MeshKit.mat(Color(0.95, 0.95, 0.93), 0.5), mid + Vector3(0, 1.3, -1.2) * MM)
		"relay": _relay(n)
		"switchbox": _switchbox(n)
		"soil": _soil(n)
		"pir":
			var mid := _breakout(n, "pir", Vector2(12, 14), Color(0.1, 0.4, 0.18), "")
			MeshKit.cyl(n, 4.8 * MM, 3 * MM, MeshKit.mat(Color(0.93, 0.93, 0.9), 0.5), mid + Vector3(0, 2.7, -2) * MM)
			MeshKit.ball(n, 4.7 * MM, MeshKit.mat(Color(0.95, 0.95, 0.93, 0.93), 0.35), mid + Vector3(0, 4.2, -2) * MM)
		"mq2":
			var mid := _breakout(n, "mq2", Vector2(20, 30), Color(0.06, 0.2, 0.5), "MQ-2")
			MeshKit.cyl(n, 8.6 * MM, 5 * MM, MeshKit.mat(Color(0.95, 0.6, 0.12), 0.5), mid + Vector3(0, 3.7, -2) * MM)
			MeshKit.cyl(n, 7.6 * MM, 7 * MM, MeshKit.mat(STEEL, 0.55, 0.8), mid + Vector3(0, 9.5, -2) * MM, Vector3.ZERO, 7.0 * MM)
		"hcsr04": _hcsr04(n)
		"dht22": _dht22(n)
		"sht31": _chip_board(n, "sht31", Vector2(13, 11), Color(0.42, 0.1, 0.45), "SHT31", 2.5)
		"bh1750": _chip_board(n, "bh1750", Vector2(16, 13), Color(0.05, 0.16, 0.42), "BH1750", 3.0)
		"compass": _chip_board(n, "compass", Vector2(17, 14), Color(0.06, 0.2, 0.5), "GY-271", 3.0)
		"ads1115": _chip_board(n, "ads1115", Vector2(28, 17), Color(0.06, 0.2, 0.5), "ADS1115", 3.0)
		"mlx90614":
			var mid := _breakout(n, "mlx90614", Vector2(12, 16), Color(0.35, 0.08, 0.4), "")
			MeshKit.cyl(n, 4.1 * MM, 4.2 * MM, MeshKit.mat(STEEL, 0.25, 0.95), mid + Vector3(0, 3.3, -2.5) * MM)
			MeshKit.cyl(n, 1.7 * MM, 0.2 * MM, MeshKit.mat(Color(0.05, 0.04, 0.05), 0.1), mid + Vector3(0, 5.45, -2.5) * MM)
		"ds3231":
			var mid := _breakout(n, "ds3231", Vector2(38, 22), Color(0.06, 0.2, 0.5), "")
			MeshKit.cyl(n, 8 * MM, 3 * MM, MeshKit.mat(STEEL, 0.25, 0.95), mid + Vector3(-5, 2.8, -1.5) * MM)
			MeshKit.label(n, "+\nCR2032", mid + Vector3(-5, 4.35, -1.5) * MM, 2.0, Color(0.3, 0.3, 0.32))
			MeshKit.box(n, Vector3(10, 2.3, 7.5) * MM, MeshKit.mat(BLACK, 0.4), mid + Vector3(10, 1.8, -2) * MM)
			MeshKit.label(n, "DS3231", mid + Vector3(10, 3.0, -2) * MM, 1.6, Color(0.75, 0.75, 0.75))
		"ina219":
			var mid := _breakout(n, "ina219", Vector2(23, 21), Color(0.35, 0.08, 0.4), "INA219")
			MeshKit.box(n, Vector3(6.3, 0.8, 3.2) * MM, MeshKit.mat(BLACK, 0.4), mid + Vector3(0, 1.6, -1) * MM)
			MeshKit.label(n, "R100", mid + Vector3(0, 2.05, -1) * MM, 1.7, Color(0.9, 0.9, 0.9))


## A small bench supply standing on `at`, its display on top where one sees it from above.
static func psu_body(n: Node3D, at: Vector3) -> void:
	var shell := MeshKit.mat(Color(0.2, 0.23, 0.27), 0.5)
	MeshKit.slab(n, Vector3(96, 38, 74) * MM, 5 * MM, shell, at + Vector3(0, 4, 0) * MM)
	for x in [-1, 1]:
		for z in [-1, 1]:
			MeshKit.cyl(n, 5 * MM, 4 * MM, MeshKit.mat(BLACK, 0.8), at + Vector3(x * 38, 2, z * 28) * MM)
	MeshKit.box(n, Vector3(58, 0.6, 40) * MM, MeshKit.mat(Color(0.02, 0.03, 0.04), 0.2), at + Vector3(-14, 42.1, -10) * MM)
	MeshKit.label(n, "-- off --", at + Vector3(-14, 42.6, -20) * MM, 13.0, Color(0.35, 1.0, 0.55)).name = "volts"
	MeshKit.label(n, "", at + Vector3(-14, 42.6, -4) * MM, 13.0, Color(1.0, 0.65, 0.25)).name = "amps"
	var limit := MeshKit.label(n, "LIMIT", at + Vector3(-14, 42.6, 16) * MM, 7.0, Color(1.0, 0.3, 0.2))
	limit.name = "limit"
	limit.visible = false
	for i in 2:
		MeshKit.cyl(n, 8 * MM, 9 * MM, MeshKit.mat(Color(0.75, 0.76, 0.78), 0.35, 0.6), at + Vector3(32, 46, -20 + i * 24) * MM, Vector3.ZERO, 7 * MM, 28)
		MeshKit.label(n, ["V", "A"][i], at + Vector3(32, 42.4, -8 + i * 24) * MM, 5.0, Color(0.8, 0.82, 0.85))
	for i in 2:
		MeshKit.cyl(n, 3.6 * MM, 8 * MM, MeshKit.mat([Color(0.8, 0.1, 0.08), Color(0.06, 0.06, 0.07)][i], 0.4), at + Vector3(-24 + i * 8, 12, 39) * MM, Vector3(90, 0, 0))


## A module's board behind its row of pins, with names, a title and a little power lamp. Returns
## the middle of its top side.
static func _breakout(n: Node3D, kind: String, size: Vector2, color: Color, text: String) -> Vector3:
	var pins: Array = Parts.INFO[kind].pins
	Parts._header(n, pins.size(), 0)
	var mid := Vector3((pins.size() - 1) * P / 2, 2.5 * MM, -(size.y / 2 - 1.8) * MM)
	Parts._pcb(n, size, color, mid)
	if text != "":
		MeshKit.label(n, text, mid + Vector3(0, 1.25, -size.y / 2 + 1.6) * MM, 1.8)
	Parts._led_smd(n, "power", mid + Vector3(size.x / 2 - 1.6, 1.4, -size.y / 2 + 1.4) * MM, Color(0.2, 1.0, 0.3))
	for p in pins:
		MeshKit.label(n, p[0], Vector3(p[1] * P, 3.75 * MM, -2.6 * MM), 1.1, Color.WHITE, Vector3(-90, 90, 0))
	return mid


## An antenna that stands up from a golden socket. `long` is in mm.
static func _rod(n: Node3D, at: Vector3, long: float) -> void:
	MeshKit.cyl(n, 2.4 * MM, 5 * MM, MeshKit.mat(Color(0.85, 0.7, 0.3), 0.3, 0.9), at + Vector3(0, 2.2, 0) * MM)
	MeshKit.cyl(n, 2.9 * MM, long * MM, MeshKit.mat(BLACK, 0.6), at + Vector3(0, 4 + long / 2, 0) * MM)


## An antenna printed on a board, as a golden line that goes to and fro.
static func _zigzag(n: Node3D, at: Vector3, count: int, step: Vector2) -> void:
	var gold := MeshKit.mat(Color(0.85, 0.7, 0.3), 0.35, 0.9)
	for i in count + 1:
		MeshKit.box(n, Vector3(0.6, 0.1, step.y) * MM, gold, at + Vector3(i * step.x, 0, step.y / 2) * MM)
		if i < count:
			MeshKit.box(n, Vector3(step.x + 0.6, 0.1, 0.6) * MM, gold, at + Vector3((i + 0.5) * step.x, 0, step.y if i % 2 else 0.0) * MM)


static func _chip_board(n: Node3D, kind: String, size: Vector2, color: Color, text: String, chip: float) -> void:
	var mid := _breakout(n, kind, size, color, text)
	MeshKit.box(n, Vector3(chip, 0.95, chip) * MM, MeshKit.mat(BLACK, 0.35), mid + Vector3(0, 1.7, -0.6) * MM)


## Espressif's long boards: antenna at the first pins, two USB sockets at the other end.
static func _devkit(n: Node3D, kind: String, count: int, apart: int, size: Vector2, text: String, can: Vector2, sockets: int) -> void:
	var mid := Vector3((count - 1) * P / 2, 0, apart * P / 2)
	for z in [0.0, apart * P]:
		Parts._header(n, count, z)
	Parts._pcb(n, size, Color(0.03, 0.035, 0.04), mid + Vector3(1.5, 2.5, 0) * MM)
	var left := -size.x / 2 + 1.5
	MeshKit.box(n, Vector3(can.x, 0.8, can.y) * MM, MeshKit.mat(Color(0.04, 0.05, 0.05), 0.5), mid + Vector3(left + can.x / 2 - 4, 4.1, 0) * MM)
	MeshKit.box(n, Vector3(can.x - 6, 2.4, can.y - 2) * MM, MeshKit.mat(Color(0.8, 0.8, 0.82), 0.25, 0.9), mid + Vector3(left + can.x / 2 - 1, 5.2, 0) * MM)
	MeshKit.label(n, text, mid + Vector3(left + can.x / 2 - 1, 6.45, 0) * MM, 1.4, Color(0.25, 0.25, 0.27), Vector3(-90, 90, 0))
	for i in sockets:
		var z := (i - (sockets - 1) / 2.0) * 11.5
		var m := MeshKit.slab(n, Vector3(7.3, 3.2, 8.6) * MM, 0.8 * MM, MeshKit.mat(Color(0.75, 0.76, 0.78), 0.25, 0.95), mid + Vector3(size.x / 2 - 1.2, 3.7, z) * MM)
		m.name = "usb" if i == 0 else "usb_second"
		MeshKit.box(n, Vector3(3.0, 1.6, 3.4) * MM, MeshKit.mat(Color(0.82, 0.82, 0.82), 0.4, 0.5), mid + Vector3(size.x / 2 - 11, 4.4, z) * MM)
	MeshKit.box(n, Vector3(4, 1, 4) * MM, MeshKit.mat(Color(0.09, 0.09, 0.1), 0.35), mid + Vector3(size.x / 2 - 17, 4.2, -4) * MM)
	_pixel(n, "rgb", mid + Vector3(size.x / 2 - 17, 4.0, 3.5) * MM)
	Parts._led_smd(n, "power", mid + Vector3(size.x / 2 - 21, 4.0, -7) * MM, Color(1.0, 0.1, 0.05))
	Parts._pin_labels(n, kind, 3.75 * MM, 0.3)


static func _xiao(n: Node3D, kind: String, text: String) -> void:
	var mid := Vector3(3 * P, 0, 3 * P)
	for z in [0.0, 6 * P]:
		Parts._header(n, 7, z)
	Parts._pcb(n, Vector2(21, 17.8), Color(0.04, 0.045, 0.05), mid + Vector3(0, 2.5, 0) * MM)
	Parts._usb(n, mid + Vector3(-7.5, 3.7, 0) * MM, Vector3(7.3, 3.2, 8.6))
	MeshKit.slab(n, Vector3(11.5, 2.0, 9.8) * MM, 1.0 * MM, MeshKit.mat(Color(0.82, 0.82, 0.84), 0.25, 0.9), mid + Vector3(3.8, 3.7, 0) * MM)
	MeshKit.label(n, "XIAO\n" + text, mid + Vector3(3.8, 5.75, 0) * MM, 1.5, Color(0.25, 0.25, 0.27), Vector3(-90, 90, 0))
	Parts._led_smd(n, "led", mid + Vector3(-2.6, 4.0, 6.2) * MM, Color(1.0, 0.55, 0.05))
	Parts._led_smd(n, "power", mid + Vector3(-2.6, 4.0, -6.2) * MM, Color(1.0, 0.1, 0.05))
	Parts._pin_labels(n, kind, 3.75 * MM, 0.05)


## The same with a second board on top, and the camera on its ribbon. The lens looks along its own -z.
static func _xiao_sense(n: Node3D) -> void:
	_xiao(n, "xiao_sense", "")
	var mid := Vector3(3 * P, 0, 3 * P)
	Parts._pcb(n, Vector2(15, 17.8), Color(0.04, 0.045, 0.05), mid + Vector3(3.0, 7.0, 0) * MM)
	MeshKit.box(n, Vector3(5, 1.6, 9) * MM, MeshKit.mat(STEEL, 0.3, 0.9), mid + Vector3(-1.0, 8.2, 2.5) * MM)
	MeshKit.label(n, "SENSE", mid + Vector3(-1.0, 7.7, -5.0) * MM, 1.4, Color(0.8, 0.8, 0.8), Vector3(-90, 90, 0))
	MeshKit.box(n, Vector3(8, 0.3, 5) * MM, MeshKit.mat(Color(0.75, 0.5, 0.12), 0.4), mid + Vector3(7.5, 7.9, 0) * MM)
	var lens := Node3D.new()
	lens.name = "lens"
	lens.position = mid + Vector3(12.5, 9.5, 0) * MM
	lens.rotation.y = -PI / 2
	n.add_child(lens)
	MeshKit.box(lens, Vector3(8.5, 8.5, 3.0) * MM, MeshKit.mat(BLACK, 0.5), Vector3(0, 0, 0.5) * MM)
	MeshKit.cyl(lens, 3.4 * MM, 2.4 * MM, MeshKit.mat(Color(0.08, 0.08, 0.09), 0.3), Vector3(0, 0, -2.0) * MM, Vector3(90, 0, 0))
	MeshKit.cyl(lens, 1.6 * MM, 0.3 * MM, MeshKit.mat(Color(0.1, 0.12, 0.3), 0.05, 0.4), Vector3(0, 0, -3.3) * MM, Vector3(90, 0, 0))


## What sits on the protoboard: two rows of pins on a small adapter. The Uno itself lies behind it.
static func _uno_plug(n: Node3D) -> void:
	for z in [0.0, 6 * P]:
		Parts._header(n, 14, z)
	Parts._pcb(n, Vector2(37, 18.5), Color(0.02, 0.36, 0.42), Vector3(6.5 * P, 2.5 * MM, 3 * P))
	MeshKit.box(n, Vector3(30, 6, 6) * MM, MeshKit.mat(BLACK, 0.6), Vector3(6.5 * P, 6.5 * MM, 3 * P))
	MeshKit.label(n, "to UNO", Vector3(6.5 * P, 9.6 * MM, 3 * P), 2.4)
	Parts._pin_labels(n, "uno", 3.75 * MM, 2.0)


## The Uno: about 69 by 53 mm. `to` is where its ribbon goes, in the same axes as `at`.
static func uno_body(n: Node3D, at: Vector3, to: Vector3) -> void:
	var b := Node3D.new()
	b.name = "uno"
	b.position = at
	n.add_child(b)
	Parts._pcb(b, Vector2(68.6, 53.4), Color(0.02, 0.36, 0.42), Vector3(0, 3 * MM, 0))
	var black := MeshKit.mat(BLACK, 0.6)
	MeshKit.box(b, Vector3(47, 8.5, 2.5) * MM, black, Vector3(8, 8.4, -24.5) * MM)
	MeshKit.box(b, Vector3(38, 8.5, 2.5) * MM, black, Vector3(12, 8.4, 24.5) * MM)
	Parts._usb(b, Vector3(-28.5, 4.2, -9.5) * MM, Vector3(16, 11, 12))
	MeshKit.box(b, Vector3(14, 11, 9) * MM, black, Vector3(-28.5, 9.7, 18) * MM)
	MeshKit.box(b, Vector3(35.5, 4, 7.5) * MM, MeshKit.mat(Color(0.08, 0.08, 0.09), 0.4), Vector3(10, 6.5, 9) * MM)
	MeshKit.label(b, "ATMEGA328P-PU", Vector3(10, 8.55, 9) * MM, 2.6, Color(0.7, 0.7, 0.7))
	MeshKit.label(b, "UNO", Vector3(14, 4.25, -8) * MM, 7.0)
	Parts._led_smd(b, "led", Vector3(-6, 4.5, -15) * MM, Color(1.0, 0.45, 0.05))
	Parts._led_smd(b, "power", Vector3(28, 4.5, -10) * MM, Color(0.1, 1.0, 0.2))
	for i in 14:
		var side := Vector3((i - 6.5) * 1.27 * MM, 0, 0)
		var a := at + Vector3(12, 12, 24.5) * MM + side
		var e := to + side
		n.add_child(_cord(a, e, 0.03, 0.00055, Color.from_hsv(i / 14.0, 0.75, 0.8)))


static func _cord(a: Vector3, b: Vector3, lift: float, r: float, color: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = MeshKit.tube(MeshKit.arch(a, b, lift, 18), r, 6)
	m.material_override = MeshKit.mat(color, 0.5)
	return m


## One colour LED with a lens that can take any colour.
static func _pixel(n: Node3D, name_: String, at: Vector3, size := 3.4) -> void:
	MeshKit.box(n, Vector3(size, 1.2, size) * MM, MeshKit.mat(Color(0.93, 0.93, 0.92), 0.5), at + Vector3(0, 0.2, 0) * MM)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.75, 0.75, 0.72)
	m.emission_enabled = true
	m.emission = Color.BLACK
	m.emission_energy_multiplier = 4.0
	MeshKit.cyl(n, size * 0.36 * MM, 0.2 * MM, m, at + Vector3(0, 0.85, 0) * MM).name = name_


static func _switch(n: Node3D) -> void:
	MeshKit.box(n, Vector3(8.6, 3.6, 3.7) * MM, MeshKit.mat(STEEL, 0.3, 0.9), Vector3(P, 2.0 * MM, 0))
	MeshKit.box(n, Vector3(1.6, 3.4, 1.4) * MM, MeshKit.mat(BLACK, 0.5), Vector3(P, 5.4 * MM, 0)).name = "slider"


static func _to92(n: Node3D, text: String) -> void:
	var black := MeshKit.mat(BLACK, 0.5)
	MeshKit.cyl(n, 2.3 * MM, 4.6 * MM, black, Vector3(P, 6.5 * MM, -0.6 * MM))
	MeshKit.box(n, Vector3(4.4, 4.6, 1.6) * MM, black, Vector3(P, 6.5 * MM, 0.8 * MM))
	MeshKit.label(n, text, Vector3(P, 6.5 * MM, 1.65 * MM), 1.0, Color(0.85, 0.85, 0.85), Vector3.ZERO)
	MeshKit.label(n, text, Vector3(P, 8.85 * MM, 0), 0.9, Color(0.85, 0.85, 0.85))


static func _to220(n: Node3D, kind: String, text: String) -> void:
	MeshKit.box(n, Vector3(10, 9, 4.4) * MM, MeshKit.mat(BLACK, 0.5), Vector3(P, 9 * MM, 0))
	MeshKit.box(n, Vector3(10, 15.5, 1.2) * MM, MeshKit.mat(STEEL, 0.3, 0.95), Vector3(P, 12.2 * MM, -2.2 * MM))
	MeshKit.label(n, text, Vector3(P, 9 * MM, 2.25 * MM), 1.6, Color(0.85, 0.85, 0.85), Vector3.ZERO)
	for i in 3:
		var pin: String = Parts.INFO[kind].pins[i][0]
		MeshKit.label(n, pin, Vector3(i * P, 0.4 * MM, 3.4 * MM), 1.8 if pin.length() == 1 else 1.1)


static func _rgbled(n: Node3D) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.92, 0.93, 0.95, 0.75)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.15
	m.emission_enabled = true
	m.emission = Color.BLACK
	m.emission_energy_multiplier = 3.0
	MeshKit.cyl(n, 2.5 * MM, 5 * MM, m, Vector3(1.5 * P, 7.5 * MM, 0)).name = "lens"
	MeshKit.ball(n, 2.5 * MM, m, Vector3(1.5 * P, 10 * MM, 0))
	var light := OmniLight3D.new()
	light.name = "light"
	light.omni_range = 0.35
	light.position = Vector3(1.5 * P, 14 * MM, 0)
	light.visible = false
	n.add_child(light)


static func _seg7(n: Node3D) -> void:
	var mid := Vector3(2 * P, 0, 3 * P)
	MeshKit.box(n, Vector3(12.6, 8, 19) * MM, MeshKit.mat(Color(0.12, 0.12, 0.13), 0.5), mid + Vector3(0, 4.6, 0) * MM)
	# A to G, then the point: middle, size.
	var bars := [[0, -6.4, 6, 1.3], [3.6, -3.2, 1.3, 5.2], [3.6, 3.2, 1.3, 5.2], [0, 6.4, 6, 1.3], [-3.6, 3.2, 1.3, 5.2], [-3.6, -3.2, 1.3, 5.2], [0, 0, 6, 1.3], [5.2, 7, 1.4, 1.4]]
	for i in 8:
		var b: Array = bars[i]
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.32, 0.3, 0.3)
		m.emission_enabled = true
		m.emission = Color(1.0, 0.08, 0.04)
		m.emission_energy_multiplier = 0.0
		MeshKit.box(n, Vector3(b[2], 0.2, b[3]) * MM, m, mid + Vector3(b[0] - 0.4, 8.65, b[1]) * MM).name = "seg%d" % i


static func _strip(n: Node3D) -> void:
	Parts._header(n, 3, 0)
	var mid := Vector3(P, 2.5 * MM, -4 * MM)
	Parts._pcb(n, Vector2(51, 10.5), Color(0.03, 0.035, 0.04), mid)
	for i in 8:
		_pixel(n, "px%d" % i, mid + Vector3((i - 3.5) * 6.2, 1.4, -1.2) * MM, 4.6)
	for p in Parts.INFO.ws2812.pins:
		MeshKit.label(n, p[0], Vector3(p[1] * P, 3.75 * MM, -0.1 * MM), 1.0, Color.WHITE)


static func _lcd(n: Node3D) -> void:
	Parts._header(n, 4, 0)
	var mid := Vector3(1.5 * P + 18 * MM, 6 * MM, -16 * MM)
	Parts._pcb(n, Vector2(80, 36), Color(0.03, 0.3, 0.14), mid)
	MeshKit.box(n, Vector3(71, 7, 24) * MM, MeshKit.mat(Color(0.06, 0.06, 0.07), 0.5), mid + Vector3(0, 4.6, 0) * MM)
	var q := PlaneMesh.new()
	q.size = Vector2(62, 15) * MM
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.03, 0.05, 0.14)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.texture_repeat = false
	MeshKit.add(n, q, m, mid + Vector3(0, 8.15, 0) * MM).name = "screen"
	for p in Parts.INFO.lcd1602.pins:
		MeshKit.label(n, p[0], Vector3(p[1] * P, 2.7 * MM, 0), 1.1, Color.WHITE, Vector3(-90, 90, 0))


static func _tft(n: Node3D) -> void:
	# Its pins are along the top, so it hangs over the front edge of the board and leaves the holes free.
	var mid := Vector3(3.5 * P, 2.5 * MM, 26.2 * MM)
	Parts._header(n, 8, 0)
	Parts._pcb(n, Vector2(35, 56), Color(0.06, 0.2, 0.5), mid)
	Parts._led_smd(n, "power", mid + Vector3(15.9, 1.4, -26.6) * MM, Color(0.2, 1.0, 0.3))
	for p in Parts.INFO.tft.pins:
		MeshKit.label(n, p[0], Vector3(p[1] * P, 3.75 * MM, 2.4 * MM), 1.1, Color.WHITE, Vector3(-90, 90, 0))
	MeshKit.box(n, Vector3(34, 2.6, 46) * MM, MeshKit.mat(Color(0.9, 0.9, 0.88), 0.4), mid + Vector3(0, 1.9, 3.5) * MM)
	MeshKit.box(n, Vector3(31.5, 0.2, 42) * MM, MeshKit.mat(Color(0.03, 0.03, 0.035), 0.12), mid + Vector3(0, 3.2, 3.5) * MM)
	var q := PlaneMesh.new()
	q.size = Vector2(28, 35) * MM
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.02, 0.02, 0.025)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.texture_repeat = false
	MeshKit.add(n, q, m, mid + Vector3(0, 3.35, 3.5) * MM).name = "screen"


## A chip in a black case with two rows of legs, pin 1 at the notch.
static func _dip(n: Node3D, kind: String, count: int, text: String) -> void:
	var mid := Vector3((count - 1) * P / 2, 0, 1.5 * P)
	MeshKit.box(n, Vector3(count * 2.54 - 0.8, 3.4, 6.4) * MM, MeshKit.mat(BLACK, 0.45), mid + Vector3(0, 2.6, 0) * MM)
	MeshKit.cyl(n, 0.9 * MM, 0.1 * MM, MeshKit.mat(Color(0.2, 0.2, 0.21), 0.8), mid + Vector3(-(count * 1.27 - 1.2), 4.32, 0) * MM)
	MeshKit.label(n, text, mid + Vector3(0, 4.35, 0) * MM, 1.5, Color(0.8, 0.8, 0.8))
	for p in Parts.INFO[kind].pins:
		var back: bool = p[2] == 0
		MeshKit.box(n, Vector3(1.2, 0.3, 1.6) * MM, MeshKit.mat(STEEL, 0.3, 0.9), Vector3(p[1] * P, 2.2 * MM, p[2] * P + (0.6 if back else -0.6) * MM))
		MeshKit.label(n, Parts.pin_label(p[0]), Vector3(p[1] * P, 4.35 * MM, p[2] * P + (2.0 if back else -2.0) * MM), 0.85, Color(0.95, 0.85, 0.5), Vector3(-90, 90, 0))


static func _stepstick(n: Node3D) -> void:
	var mid := Vector3(3.5 * P, 0, 2.5 * P)
	for z in [0.0, 5 * P]:
		Parts._header(n, 8, z)
	Parts._pcb(n, Vector2(20.4, 15.4), Color(0.55, 0.06, 0.07), mid + Vector3(0, 2.5, 0) * MM)
	MeshKit.box(n, Vector3(5, 0.9, 5) * MM, MeshKit.mat(BLACK, 0.4), mid + Vector3(1.5, 4.1, 0) * MM)
	# Its little heatsink.
	for i in 5:
		MeshKit.box(n, Vector3(0.9, 5, 6.5) * MM, MeshKit.mat(Color(0.7, 0.72, 0.75), 0.35, 0.8), mid + Vector3(1.5 + (i - 2) * 1.6, 7.2, 0) * MM)
	MeshKit.cyl(n, 1.5 * MM, 1 * MM, MeshKit.mat(STEEL, 0.3, 0.9), mid + Vector3(-7, 4.1, 0) * MM)
	Parts._pin_labels(n, "a4988", 3.75 * MM, 1.9)


## The little geared motor and its driver board, both lying in `size` around the point `at`.
static func stepper_body(n: Node3D, at: Vector3) -> void:
	var b := Node3D.new()
	b.position = at
	n.add_child(b)
	Parts._pcb(b, Vector2(31, 35), Color(0.03, 0.3, 0.14), Vector3(-17, 2, 0) * MM)
	MeshKit.box(b, Vector3(20, 4, 7) * MM, MeshKit.mat(BLACK, 0.5), Vector3(-17, 4.6, 2) * MM)
	MeshKit.label(b, "ULN2003", Vector3(-17, 6.7, 2) * MM, 2.6, Color(0.8, 0.8, 0.8))
	for i in 4:
		Parts._led_smd(b, "coil%d" % i, Vector3(-23 + i * 4, 3.0, -7) * MM, Color(1.0, 0.15, 0.05))
	MeshKit.cyl(b, 14 * MM, 19 * MM, MeshKit.mat(STEEL, 0.35, 0.85), Vector3(17, 9.5, 0) * MM)
	MeshKit.box(b, Vector3(15, 17, 6) * MM, MeshKit.mat(Color(0.15, 0.35, 0.8), 0.5), Vector3(17, 9, 15) * MM)
	_rotor(b, Vector3(17, 19, -7) * MM, 4.5, 9)


static func nema_body(n: Node3D, at: Vector3) -> void:
	var b := Node3D.new()
	b.position = at
	n.add_child(b)
	var steel := MeshKit.mat(STEEL, 0.35, 0.85)
	for y in [4, 34]:
		MeshKit.slab(b, Vector3(42.3, 8, 42.3) * MM, 4 * MM, steel, Vector3(0, y - 4, 0) * MM)
	MeshKit.slab(b, Vector3(42, 22, 42) * MM, 5 * MM, MeshKit.mat(BLACK, 0.45), Vector3(0, 8, 0) * MM)
	MeshKit.cyl(b, 11 * MM, 2 * MM, steel, Vector3(0, 39, 0) * MM)
	for x in [-1, 1]:
		for z in [-1, 1]:
			MeshKit.cyl(b, 1.6 * MM, 0.3 * MM, MeshKit.mat(BLACK, 0.8), Vector3(x * 15.5, 38.2, z * 15.5) * MM)
	_rotor(b, Vector3(0, 40, 0) * MM, 8.0, 16)


## A shaft with a disc on it, and a mark on the disc to see it turn.
static func _rotor(n: Node3D, at: Vector3, r: float, h: float) -> void:
	var t := Node3D.new()
	t.name = "rotor"
	t.position = at
	n.add_child(t)
	MeshKit.cyl(t, 2.5 * MM, h * MM, MeshKit.mat(STEEL, 0.25, 0.95), Vector3(0, h / 2, 0) * MM)
	MeshKit.cyl(t, r * 1.5 * MM, 2.5 * MM, MeshKit.mat(Color(0.93, 0.93, 0.9), 0.5), Vector3(0, h - 1.5, 0) * MM)
	MeshKit.box(t, Vector3(1.6, 0.5, r * 1.3) * MM, MeshKit.mat(Color(0.85, 0.1, 0.06), 0.5), Vector3(0, h - 0.1, -r * 0.75) * MM)


static func _joystick(n: Node3D) -> void:
	var mid := _breakout(n, "joystick", Vector2(26, 34), Color(0.05, 0.05, 0.06), "")
	MeshKit.box(n, Vector3(17, 9, 17) * MM, MeshKit.mat(Color(0.1, 0.1, 0.11), 0.5), mid + Vector3(0, 5.7, -3) * MM)
	var stick := Node3D.new()
	stick.name = "stick"
	stick.position = mid + Vector3(0, 9, -3) * MM
	n.add_child(stick)
	MeshKit.ball(stick, 8.5 * MM, MeshKit.mat(Color(0.13, 0.13, 0.14), 0.4), Vector3(0, 1.5, 0) * MM)
	MeshKit.cyl(stick, 3 * MM, 10 * MM, MeshKit.mat(BLACK, 0.5), Vector3(0, 9, 0) * MM)
	MeshKit.cyl(stick, 9.5 * MM, 4 * MM, MeshKit.mat(Color(0.07, 0.07, 0.08), 0.7), Vector3(0, 15, 0) * MM)


static func _encoder(n: Node3D) -> void:
	var mid := _breakout(n, "encoder", Vector2(19, 26), Color(0.05, 0.05, 0.06), "")
	MeshKit.box(n, Vector3(12, 6.5, 12) * MM, MeshKit.mat(STEEL, 0.35, 0.8), mid + Vector3(0, 4.4, -2.5) * MM)
	var knob := Node3D.new()
	knob.name = "knob"
	knob.position = mid + Vector3(0, 8, -2.5) * MM
	n.add_child(knob)
	MeshKit.cyl(knob, 7.5 * MM, 13 * MM, MeshKit.mat(Color(0.11, 0.11, 0.12), 0.4), Vector3(0, 7, 0) * MM, Vector3.ZERO, 7.0 * MM, 20)
	MeshKit.box(knob, Vector3(1, 0.3, 5) * MM, MeshKit.mat(Color(0.95, 0.95, 0.95)), Vector3(0, 13.6, -3.6) * MM)


static func _relay(n: Node3D) -> void:
	var mid := _breakout(n, "relay", Vector2(18, 34), Color(0.05, 0.16, 0.42), "")
	MeshKit.box(n, Vector3(15.5, 15.5, 19) * MM, MeshKit.mat(Color(0.08, 0.3, 0.75), 0.35), mid + Vector3(0, 9, -4) * MM)
	MeshKit.label(n, "5V  RELAY\n10A 250V", mid + Vector3(0, 16.85, -4) * MM, 1.8, Color(0.9, 0.92, 0.95))
	Parts._led_smd(n, "on", mid + Vector3(-6, 1.4, 9) * MM, Color(1.0, 0.15, 0.05))


## A white box with three lights, and three cords that leave it at the back.
static func _switchbox(n: Node3D) -> void:
	var mid := _breakout(n, "switchbox", Vector2(30, 40), Color(0.1, 0.1, 0.11), "")
	MeshKit.box(n, Vector3(29, 14, 31) * MM, MeshKit.mat(Color(0.9, 0.9, 0.88), 0.4), mid + Vector3(0, 8, -4) * MM)
	for i in 3:
		var x := (i - 1) * 8.5
		Parts._led_smd(n, ["fan", "heat", "pump"][i], mid + Vector3(x, 15.2, 6) * MM, Color(0.2, 1.0, 0.3))
		MeshKit.label(n, ["FAN", "HEAT", "PUMP"][i], mid + Vector3(x, 15.15, 9) * MM, 2.0, Color(0.15, 0.15, 0.16))
		MeshKit.cyl(n, 2.6 * MM, 7 * MM, MeshKit.mat(BLACK, 0.6), mid + Vector3(x, 7, -22) * MM, Vector3(90, 0, 0))
	MeshKit.label(n, "230 V", mid + Vector3(0, 15.15, -8) * MM, 3.2, Color(0.75, 0.12, 0.08))


## A small board with a plug, and its probe on a cable.
static func _soil(n: Node3D) -> void:
	var mid := _breakout(n, "soil", Vector2(14, 19), Color(0.08, 0.08, 0.09), "SOIL")
	MeshKit.box(n, Vector3(8, 6, 6) * MM, MeshKit.mat(Color(0.93, 0.93, 0.9), 0.5), mid + Vector3(0, 3.6, -3) * MM)


static func _hcsr04(n: Node3D) -> void:
	# Stands upright and looks to the front.
	Parts._header(n, 4, 0)
	var mid := Vector3(1.5 * P, 12.5 * MM, -1.6 * MM)
	MeshKit.box(n, Vector3(45, 20, 1.4) * MM, MeshKit.mat(Color(0.05, 0.25, 0.55), 0.4), mid)
	for s in [-1, 1]:
		MeshKit.cyl(n, 8 * MM, 12 * MM, MeshKit.mat(STEEL, 0.3, 0.9), mid + Vector3(s * 13, 0, 6.6) * MM, Vector3(90, 0, 0))
		MeshKit.cyl(n, 6.8 * MM, 0.3 * MM, MeshKit.mat(Color(0.18, 0.18, 0.18), 0.9), mid + Vector3(s * 13, 0, 12.6) * MM, Vector3(90, 0, 0))
	MeshKit.label(n, "HC-SR04", mid + Vector3(0, 7.5, 0.8) * MM, 2.0, Color.WHITE, Vector3.ZERO)
	for p in Parts.INFO.hcsr04.pins:
		MeshKit.label(n, p[0], Vector3(p[1] * P, 2.55 * MM, 0.2 * MM), 0.95, Color.WHITE)


static func _dht22(n: Node3D) -> void:
	Parts._header(n, 3, 0)
	var white := MeshKit.mat(Color(0.93, 0.93, 0.91), 0.5)
	var mid := Vector3(P, 5.5 * MM, -13 * MM)
	Parts._pcb(n, Vector2(17, 28), Color(0.04, 0.04, 0.05), Vector3(P, 2.5 * MM, -12 * MM))
	MeshKit.box(n, Vector3(15, 6, 20) * MM, white, mid + Vector3(0, 0.9, 0) * MM)
	for i in 5:
		for k in 6:
			MeshKit.box(n, Vector3(1.3, 0.2, 2.0) * MM, MeshKit.mat(Color(0.2, 0.2, 0.2), 0.9), mid + Vector3((i - 2) * 2.4, 3.95, (k - 2.5) * 3.0) * MM)
	for p in Parts.INFO.dht22.pins:
		MeshKit.label(n, p[0], Vector3(p[1] * P, 3.75 * MM, -1.2 * MM), 0.9)


## A small motor with a propeller, lying beside the board.
static func motor_body(n: Node3D, at: Vector3) -> void:
	var b := Node3D.new()
	b.name = "motor"
	b.position = at
	n.add_child(b)
	MeshKit.cyl(b, 10 * MM, 25 * MM, MeshKit.mat(STEEL, 0.28, 0.95), Vector3(0, 13, 0) * MM)
	MeshKit.cyl(b, 10.1 * MM, 4 * MM, MeshKit.mat(Color(0.9, 0.9, 0.88), 0.5), Vector3(0, 2, 0) * MM)
	MeshKit.cyl(b, 1 * MM, 9 * MM, MeshKit.mat(STEEL, 0.3, 0.9), Vector3(0, 29, 0) * MM)
	var prop := Node3D.new()
	prop.name = "prop"
	prop.position = Vector3(0, 31, 0) * MM
	b.add_child(prop)
	var red := MeshKit.mat(Color(0.85, 0.12, 0.08), 0.35)
	MeshKit.cyl(prop, 3 * MM, 5 * MM, red)
	for i in 3:
		var arm := Node3D.new()
		arm.rotation.y = TAU * i / 3
		prop.add_child(arm)
		MeshKit.box(arm, Vector3(17, 0.8, 5.5) * MM, red, Vector3(10, 0, 0) * MM, Vector3(24, 0, 0))


## The 4x4 keypad beside the board, on its flat cable.
static func keypad_body(n: Node3D, at: Vector3) -> void:
	var b := Node3D.new()
	b.name = "pad"
	b.position = at
	n.add_child(b)
	MeshKit.slab(b, Vector3(46, 2.5, 50) * MM, 2 * MM, MeshKit.mat(Color(0.1, 0.12, 0.16), 0.5))
	var keys := "123A456B789C*0#D"
	for i in 16:
		var p := Vector3((i % 4 - 1.5) * 11, 2.5, (i / 4 - 1.5) * 12) * MM
		var red := i % 4 == 3 or i in [12, 14]
		MeshKit.slab(b, Vector3(9, 1.6, 9.6) * MM, 1.5 * MM, MeshKit.mat(Color(0.75, 0.12, 0.1) if red else Color(0.12, 0.35, 0.75), 0.45), p).name = "key%d" % (i + 1)
		MeshKit.label(b, keys[i], p + Vector3(0, 1.7, 0) * MM, 6.0).name = "letter%d" % (i + 1)
