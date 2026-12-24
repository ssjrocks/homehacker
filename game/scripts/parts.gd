class_name Parts
## Every part that can go on a protoboard: what it is called, where its pins are, and its model.
## Pins are [name, column offset, row offset] in steps of 2.54 mm.

const P := 2.54 * 0.001
const MM := 0.001

## Board rows by letter, as steps from the top edge. The gap in the middle takes a chip.
const ROWS := {
	0: 0, 1: 1, 3: 2, 4: 3, 5: 4, 6: 5, 7: 6, 10: 7, 11: 8, 12: 9, 13: 10, 14: 11, 16: 12, 17: 13,
}
const ROW_NAMES := ["+", "-", "a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "+", "-"]
const COLS := 30

const LED_COLORS := {
	"red": Color(1.0, 0.12, 0.08), "green": Color(0.15, 1.0, 0.25), "blue": Color(0.2, 0.35, 1.0),
	"yellow": Color(1.0, 0.75, 0.05), "white": Color(0.95, 0.97, 1.0),
}

const ORDER := [
	"esp32c3", "esp32", "nano", "resistor", "capacitor", "led", "button", "pot", "buzzer", "servo",
	"bmp280", "mpu6050", "gps", "oled", "lipo", "batt9v",
]

static var INFO := {
	"esp32c3": {
		"name": "ESP32-C3 SuperMini", "wide": true, "size": Vector2(8, 7), "chip": true, "mass": 0.003,
		"about": "Tiny RISC-V board with Wi-Fi. Runs straight off a lithium cell on its 5V pin. The LED is on GPIO 8 and lights when the pin is LOW.",
		"pins": _two_rows(["5V", "GND", "3V3", "4", "3", "2", "1", "0"], ["5", "6", "7", "8", "9", "10", "20", "21"], 6),
		"fqbn": "esp32:esp32:nologo_esp32c3_super_mini", "port": "ttyACM",
	},
	"esp32": {
		"name": "ESP32 DevKit V1", "wide": true, "size": Vector2(20, 10), "chip": true, "mass": 0.009,
		"about": "The classic dual-core ESP32 with Wi-Fi. Needs over 4.4 V on VIN: a single lithium cell isn't enough. LED on GPIO 2.",
		"pins": _two_rows(
			["VIN", "GND", "13", "12", "14", "27", "26", "25", "33", "32", "35", "34", "VN", "VP", "EN"],
			["3V3", "GND2", "15", "2", "4", "RX2", "TX2", "5", "18", "19", "21", "RX0", "TX0", "22", "23"], 9),
		"fqbn": "esp32:esp32:esp32doit-devkit-v1", "port": "ttyUSB",
	},
	"nano": {
		"name": "Arduino Nano", "wide": true, "size": Vector2(17, 7), "chip": true, "mass": 0.007,
		"about": "ATmega328P at 16 MHz, 5 V pins. Simple and tough. No Wi-Fi. LED on D13.",
		"pins": _two_rows(
			["VIN", "GND2", "RST2", "5V", "A7", "A6", "A5", "A4", "A3", "A2", "A1", "A0", "REF", "3V3", "D13"],
			["TX1", "RX0", "RST", "GND", "D2", "D3", "D4", "D5", "D6", "D7", "D8", "D9", "D10", "D11", "D12"], 6),
		"fqbn": "arduino:avr:nano", "port": "ttyUSB",
	},
	"resistor": {
		"name": "Resistor", "leads": ["1", "2"], "min": 2, "mass": 0.0003, "value": 220.0,
		"values": [22.0, 47.0, 100.0, 220.0, 330.0, 470.0, 1000.0, 2200.0, 4700.0, 10000.0, 47000.0, 100000.0, 1000000.0],
		"about": "Limits current. An LED needs one: 220 ohm or more from 3.3 or 5 V.",
	},
	"capacitor": {
		"name": "Capacitor", "leads": ["1", "2"], "min": 1, "mass": 0.001, "value": 1e-5,
		"values": [1e-7, 1e-6, 1e-5, 4.7e-5, 1e-4, 4.7e-4, 1e-3], "about": "Stores a little charge. Smooths supplies and makes RC delays.",
	},
	"led": {
		"name": "LED", "leads": ["A", "K"], "min": 1, "mass": 0.0004, "color": "red", "colors": LED_COLORS.keys(),
		"about": "Long leg (first click) to plus, through a resistor. Too much current burns it out for good.",
	},
	"button": {
		"name": "Push button", "wide": true, "size": Vector2(3, 4), "mass": 0.0004,
		"about": "Joins its left pair to its right pair while pressed. Sits across the middle gap; use INPUT_PULLUP and wire one side to GND.",
		"pins": [["A1", 0, 0], ["A2", 0, 3], ["B1", 2, 0], ["B2", 2, 3]],
	},
	"pot": {
		"name": "Potentiometer 10k", "size": Vector2(3, 1), "mass": 0.003, "value": 10000.0,
		"about": "A knob. Outer pins to 3V3 and GND, middle pin to an analog input.",
		"pins": [["1", 0, 0], ["W", 1, 0], ["3", 2, 0]],
	},
	"buzzer": {
		"name": "Piezo buzzer", "size": Vector2(4, 1), "mass": 0.002, "about": "Plays whatever tone() sends it. You can hear it across the field, so it can lead you to a lost rocket.",
		"pins": [["+", 0, 0], ["-", 3, 0]],
	},
	"servo": {
		"name": "Micro servo", "size": Vector2(3, 1), "mass": 0.009,
		"about": "Turns to an angle by pulse width. Needs around 5 V on its middle wire. In a rocket's nose it releases the parachute past 120 degrees.",
		"pins": [["GND", 0, 0], ["VCC", 1, 0], ["SIG", 2, 0]],
	},
	"bmp280": {
		"name": "BMP280 barometer", "size": Vector2(6, 1), "mass": 0.0013,
		"about": "Air pressure and temperature: good for height. I2C address 0x76. 3.3 V only, 5 V kills it.",
		"pins": [["VCC", 0, 0], ["GND", 1, 0], ["SCL", 2, 0], ["SDA", 3, 0], ["CSB", 4, 0], ["SDO", 5, 0]],
	},
	"mpu6050": {
		"name": "MPU-6050 motion sensor", "size": Vector2(8, 1), "mass": 0.002,
		"about": "Accelerometer to 16 g and gyro. I2C address 0x68. Starts asleep: write 0 to register 0x6B.",
		"pins": [["VCC", 0, 0], ["GND", 1, 0], ["SCL", 2, 0], ["SDA", 3, 0], ["XDA", 4, 0], ["XCL", 5, 0], ["AD0", 6, 0], ["INT", 7, 0]],
	},
	"gps": {
		"name": "NEO-6M GPS", "size": Vector2(4, 1), "mass": 0.012,
		"about": "Sends its position as text at 9600 baud. Needs a view of the sky and a few seconds. TX goes to a chip's RX pin.",
		"pins": [["VCC", 0, 0], ["RX", 1, 0], ["TX", 2, 0], ["GND", 3, 0]],
	},
	"oled": {
		"name": "OLED display 128x64", "size": Vector2(4, 1), "mass": 0.004,
		"about": "Small SSD1306 screen. I2C address 0x3C.",
		"pins": [["GND", 0, 0], ["VCC", 1, 0], ["SCL", 2, 0], ["SDA", 3, 0]],
	},
	"lipo": {
		"name": "LiPo cell 500 mAh", "leads": ["+", "-"], "min": 1, "mass": 0.010, "value": 500.0, "far": true,
		"about": "One lithium cell, 3.0 to 4.2 V, with a switch in its lead. Plus goes to an ESP32-C3's 5V pin, minus to its GND. Click a hole for plus, then one for minus. Charges while any board next to it is on USB.",
	},
	"batt9v": {
		"name": "9 V battery", "leads": ["+", "-"], "min": 1, "mass": 0.045, "value": 500.0, "far": true,
		"about": "Heavy, but enough for a Nano or DevKit on VIN. Never on a 3V3 or 5V pin.",
	},
}


static func _two_rows(top: Array, bottom: Array, apart: int) -> Array:
	var out := []
	for i in top.size():
		out.append([top[i], i, 0])
	for i in bottom.size():
		out.append([bottom[i], i, apart])
	return out


static func hole_id(col: int, y: int) -> int:
	return ROWS[y] * 64 + col


static func hole_ok(col: int, y: int) -> bool:
	return col >= 0 and col < COLS and ROWS.has(y)


static func hole_name(col: int, y: int) -> String:
	return "%s%d" % [ROW_NAMES[ROWS[y]], col + 1]


static func turn(dx: int, dy: int, rot: int) -> Vector2i:
	match rot % 4:
		1: return Vector2i(-dy, dx)
		2: return Vector2i(-dx, -dy)
		3: return Vector2i(dy, -dx)
	return Vector2i(dx, dy)


## Pin name to Vector2i(column, y) for a part as saved.
static func pins_of(d: Dictionary) -> Dictionary:
	var info: Dictionary = INFO[d.kind]
	var out := {}
	if info.has("leads"):
		out[info.leads[0]] = Vector2i(d.c, d.y)
		out[info.leads[1]] = Vector2i(d.c2, d.y2)
	else:
		for p in info.pins:
			out[p[0]] = Vector2i(d.c, d.y) + turn(p[1], p[2], d.get("rot", 0))
	return out


static func value_text(kind: String, v: float) -> String:
	if kind == "capacitor":
		if v >= 1e-3: return "%s mF" % snappedf(v * 1e3, 0.1)
		if v >= 1e-6: return "%s uF" % snappedf(v * 1e6, 0.1)
		return "%s nF" % snappedf(v * 1e9, 0.1)
	if v >= 1e6: return "%s M" % snappedf(v / 1e6, 0.1)
	if v >= 1e3: return "%s k" % snappedf(v / 1e3, 0.1)
	return "%s ohm" % snappedf(v, 0.1)


## Builds the model with its first pin's hole at the origin; +x along the columns, +z down the rows.
static func build(d: Dictionary) -> Node3D:
	var n := Node3D.new()
	var info: Dictionary = INFO[d.kind]
	var legs := MeshKit.mat(Color(0.78, 0.78, 0.8), 0.3, 0.9)
	if info.has("leads"):
		var span := Vector3((d.c2 - d.c) * P, 0, (d.y2 - d.y) * P)
		_leaded(n, d, span, legs)
		return n
	n.rotation.y = -PI / 2 * d.get("rot", 0)
	for p in info.pins:
		MeshKit.box(n, Vector3(0.6, 6, 0.6) * MM, MeshKit.mat(Color(0.85, 0.7, 0.35), 0.3, 0.9), Vector3(p[1] * P, 0.5 * MM, p[2] * P))
	match d.kind:
		"esp32c3": _esp32c3(n)
		"esp32": _esp32(n)
		"nano": _nano(n)
		"button": _button(n)
		"pot": _pot(n)
		"buzzer":
			MeshKit.cyl(n, 6 * MM, 9 * MM, MeshKit.mat(Color(0.05, 0.05, 0.06), 0.5), Vector3(1.5 * P, 5 * MM, 0))
			MeshKit.cyl(n, 1.5 * MM, 0.4 * MM, MeshKit.mat(Color(0.3, 0.3, 0.3)), Vector3(1.5 * P, 9.6 * MM, 0))
		"servo": _servo(n)
		"bmp280": _module(n, 6, Vector2(15, 11.5), Color(0.33, 0.1, 0.42), "BMP280", 2.5)
		"mpu6050": _module(n, 8, Vector2(21, 15.5), Color(0.06, 0.2, 0.5), "GY-521", 4.0)
		"gps": _gps(n)
		"oled": _oled(n)
	return n


static func _header(n: Node3D, count: int, z: float) -> void:
	MeshKit.box(n, Vector3(count * P, 2.5 * MM, 2.5 * MM), MeshKit.mat(Color(0.06, 0.06, 0.06), 0.7), Vector3((count - 1) * P / 2, 1.25 * MM, z))


static func _pcb(n: Node3D, size: Vector2, color: Color, centre: Vector3) -> void:
	MeshKit.slab(n, Vector3(size.x, 1.2, size.y) * MM, 1.0 * MM, MeshKit.mat(color, 0.35), centre)


static func _pin_labels(n: Node3D, kind: String, y: float, inset: float) -> void:
	for p in INFO[kind].pins:
		var z: float = p[2] * P + (inset if p[2] == 0 else -inset) * MM
		var l := MeshKit.label(n, String(p[0]).trim_suffix("2") if String(p[0]) in ["GND2", "RST2"] else p[0], Vector3(p[1] * P, y, z), 1.5, Color(0.95, 0.95, 0.95), Vector3(-90, 90, 0))
		l.name = "pin_%s" % p[0]


static func _led_smd(n: Node3D, name: String, pos: Vector3, color: Color) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.9, 0.9, 0.85)
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = 0.0
	MeshKit.box(n, Vector3(1.6, 0.7, 0.9) * MM, m, pos).name = name


static func _usb(n: Node3D, pos: Vector3, size: Vector3) -> void:
	var s := MeshKit.slab(n, Vector3(size.x, size.y, size.z) * MM, 0.8 * MM, MeshKit.mat(Color(0.75, 0.76, 0.78), 0.25, 0.95), pos)
	s.name = "usb"


static func _esp32c3(n: Node3D) -> void:
	var mid := Vector3(3.5 * P, 0, 3 * P)
	for z in [0.0, 6.0 * P]:
		_header(n, 8, z)
	_pcb(n, Vector2(22.5, 18), Color(0.04, 0.05, 0.06), mid + Vector3(0, 2.5 * MM, 0))
	_usb(n, mid + Vector3(-8.5 * MM, 3.7 * MM, 0), Vector3(7.3, 3.2, 8.6))
	MeshKit.box(n, Vector3(5, 0.9, 5) * MM, MeshKit.mat(Color(0.09, 0.09, 0.1), 0.35), mid + Vector3(1.5 * MM, 4.2 * MM, 0), Vector3(0, 45, 0))
	MeshKit.box(n, Vector3(2, 1.2, 7) * MM, MeshKit.mat(Color(0.75, 0.15, 0.12), 0.4), mid + Vector3(9.5 * MM, 4.2 * MM, 0)).name = "antenna"
	for z in [-3.1, 3.1]:
		MeshKit.box(n, Vector3(2.4, 1.0, 1.6) * MM, MeshKit.mat(Color(0.8, 0.8, 0.8), 0.4, 0.6), mid + Vector3(-2.4 * MM, 4.1 * MM, z * MM))
	_led_smd(n, "led", mid + Vector3(6.2 * MM, 4.0 * MM, 2.6 * MM), Color(0.2, 0.4, 1.0))
	_led_smd(n, "power", mid + Vector3(6.2 * MM, 4.0 * MM, -2.6 * MM), Color(1.0, 0.1, 0.05))
	_pin_labels(n, "esp32c3", 3.75 * MM, 0.05)  # clear of the USB socket, or 5V and GND can't be read


static func _esp32(n: Node3D) -> void:
	var mid := Vector3(7 * P, 0, 4.5 * P)
	for z in [0.0, 9.0 * P]:
		_header(n, 15, z)
	_pcb(n, Vector2(51.5, 28.3), Color(0.04, 0.05, 0.06), mid + Vector3(4 * MM, 2.5 * MM, 0))
	_usb(n, mid + Vector3(-19 * MM, 3.7 * MM, 0), Vector3(5.6, 2.7, 7.6))
	MeshKit.box(n, Vector3(18, 0.8, 18) * MM, MeshKit.mat(Color(0.05, 0.06, 0.07), 0.5), mid + Vector3(18 * MM, 4.1 * MM, 0))
	MeshKit.box(n, Vector3(15.8, 2.4, 16) * MM, MeshKit.mat(Color(0.8, 0.8, 0.82), 0.25, 0.9), mid + Vector3(14 * MM, 5.2 * MM, 0))
	MeshKit.label(n, "ESP32-WROOM", mid + Vector3(14 * MM, 6.45 * MM, 0), 1.8, Color(0.25, 0.25, 0.27), Vector3(-90, 90, 0))
	MeshKit.box(n, Vector3(5, 1, 5) * MM, MeshKit.mat(Color(0.09, 0.09, 0.1), 0.35), mid + Vector3(-9 * MM, 4.2 * MM, 3 * MM))
	for z in [-9.0, 9.0]:
		MeshKit.box(n, Vector3(3.5, 1.8, 3.5) * MM, MeshKit.mat(Color(0.8, 0.8, 0.8), 0.4, 0.6), mid + Vector3(-18 * MM, 4.5 * MM, z * MM))
	_led_smd(n, "led", mid + Vector3(-3 * MM, 4.0 * MM, -7 * MM), Color(0.2, 0.4, 1.0))
	_led_smd(n, "power", mid + Vector3(-3 * MM, 4.0 * MM, 7 * MM), Color(1.0, 0.1, 0.05))
	_pin_labels(n, "esp32", 3.75 * MM, 2.0)


static func _nano(n: Node3D) -> void:
	var mid := Vector3(7 * P, 0, 3 * P)
	for z in [0.0, 6.0 * P]:
		_header(n, 15, z)
	_pcb(n, Vector2(43.5, 18), Color(0.02, 0.33, 0.42), mid + Vector3(1.5 * MM, 2.5 * MM, 0))
	_usb(n, mid + Vector3(17.5 * MM, 3.7 * MM, 0), Vector3(9, 4, 7.7))
	MeshKit.box(n, Vector3(7, 1, 7) * MM, MeshKit.mat(Color(0.07, 0.07, 0.08), 0.35), mid + Vector3(-3 * MM, 4.2 * MM, 0), Vector3(0, 45, 0))
	MeshKit.box(n, Vector3(3.5, 1.8, 3.5) * MM, MeshKit.mat(Color(0.85, 0.85, 0.85), 0.4, 0.5), mid + Vector3(-11 * MM, 4.4 * MM, 0))
	_led_smd(n, "led", mid + Vector3(-15 * MM, 4.0 * MM, 2 * MM), Color(1.0, 0.45, 0.05))
	_led_smd(n, "power", mid + Vector3(-15 * MM, 4.0 * MM, -2 * MM), Color(0.1, 1.0, 0.2))
	_pin_labels(n, "nano", 3.75 * MM, 2.0)


static func _button(n: Node3D) -> void:
	var mid := Vector3(P, 0, 1.5 * P)
	MeshKit.box(n, Vector3(6, 3.4, 6) * MM, MeshKit.mat(Color(0.08, 0.08, 0.09), 0.5), mid + Vector3(0, 1.9 * MM, 0))
	MeshKit.box(n, Vector3(6, 0.3, 6) * MM, MeshKit.mat(Color(0.8, 0.8, 0.82), 0.3, 0.9), mid + Vector3(0, 3.7 * MM, 0))
	MeshKit.cyl(n, 1.75 * MM, 2.2 * MM, MeshKit.mat(Color(0.75, 0.12, 0.1), 0.5), mid + Vector3(0, 4.7 * MM, 0)).name = "cap"


static func _pot(n: Node3D) -> void:
	var mid := Vector3(P, 0, 0)
	MeshKit.box(n, Vector3(9.5, 5, 9.5) * MM, MeshKit.mat(Color(0.1, 0.25, 0.6), 0.5), mid + Vector3(0, 2.7 * MM, 0))
	var knob := Node3D.new()
	knob.name = "knob"
	knob.position = mid + Vector3(0, 5.2 * MM, 0)
	n.add_child(knob)
	MeshKit.cyl(knob, 3.6 * MM, 7 * MM, MeshKit.mat(Color(0.93, 0.92, 0.88), 0.5), Vector3(0, 3.5 * MM, 0))
	MeshKit.box(knob, Vector3(0.7, 0.3, 3.4) * MM, MeshKit.mat(Color(0.8, 0.15, 0.1)), Vector3(0, 7.1 * MM, -1.7 * MM))


static func _servo(n: Node3D) -> void:
	_header(n, 3, 0)
	var body := Node3D.new()
	body.name = "body"
	body.position = Vector3(P, 0, 0)
	n.add_child(body)
	var blue := MeshKit.mat(Color(0.08, 0.25, 0.75, 0.96), 0.3)
	MeshKit.box(body, Vector3(23, 23, 12) * MM, blue, Vector3(0, 11.5, 0) * MM)
	MeshKit.box(body, Vector3(32, 2.4, 12) * MM, blue, Vector3(0, 17, 0) * MM)
	MeshKit.cyl(body, 5.8 * MM, 5 * MM, blue, Vector3(5.5, 25, 0) * MM)
	var horn := Node3D.new()
	horn.name = "horn"
	horn.position = Vector3(5.5, 29, 0) * MM
	body.add_child(horn)
	MeshKit.cyl(horn, 3.4 * MM, 3 * MM, MeshKit.mat(Color(0.95, 0.95, 0.95), 0.5))
	MeshKit.box(horn, Vector3(4, 1.6, 17) * MM, MeshKit.mat(Color(0.95, 0.95, 0.95), 0.5), Vector3(0, 0.8, -7) * MM)


static func _module(n: Node3D, pins: int, size: Vector2, color: Color, text: String, chip: float) -> void:
	_header(n, pins, 0)
	var mid := Vector3((pins - 1) * P / 2, 2.5 * MM, -(size.y / 2 - 1.8) * MM)
	_pcb(n, size, color, mid)
	MeshKit.box(n, Vector3(chip, 0.95, chip) * MM, MeshKit.mat(Color(0.75, 0.75, 0.77) if text == "BMP280" else Color(0.08, 0.08, 0.09), 0.3, 0.7 if text == "BMP280" else 0.0), mid + Vector3(0, 1.7, -0.5) * MM)
	MeshKit.label(n, text, mid + Vector3(0, 1.25, -size.y / 2 + 1.6) * MM, 1.8)
	_led_smd(n, "power", mid + Vector3(size.x / 2 - 2, 1.4, -size.y / 2 + 2) * MM, Color(0.2, 1.0, 0.3))
	for p in INFO["bmp280" if text == "BMP280" else "mpu6050"].pins:
		MeshKit.label(n, p[0], Vector3(p[1] * P, 3.75 * MM, -2.6 * MM), 1.1, Color.WHITE, Vector3(-90, 90, 0))


static func _gps(n: Node3D) -> void:
	_header(n, 4, 0)
	var mid := Vector3(1.5 * P, 2.5 * MM, -11.5 * MM)
	_pcb(n, Vector2(25, 26), Color(0.08, 0.22, 0.55), mid)
	MeshKit.box(n, Vector3(20, 4, 20) * MM, MeshKit.mat(Color(0.85, 0.82, 0.72), 0.7), mid + Vector3(0, 3.2, -1.5) * MM)
	MeshKit.box(n, Vector3(14, 0.2, 14) * MM, MeshKit.mat(Color(0.8, 0.8, 0.82), 0.25, 0.9), mid + Vector3(0, 5.3, -1.5) * MM)
	_led_smd(n, "power", mid + Vector3(-10, 1.4, 11) * MM, Color(1.0, 0.1, 0.05))


static func _oled(n: Node3D) -> void:
	_header(n, 4, 0)
	var mid := Vector3(1.5 * P, 2.5 * MM, 12 * MM)
	_pcb(n, Vector2(27, 27), Color(0.05, 0.12, 0.4), mid)
	MeshKit.box(n, Vector3(26.5, 1.5, 17) * MM, MeshKit.mat(Color(0.02, 0.02, 0.025), 0.12), mid + Vector3(0, 1.9, 0) * MM)
	var q := PlaneMesh.new()
	q.size = Vector2(21.7, 10.9) * MM
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color.BLACK
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	m.texture_repeat = false
	MeshKit.add(n, q, m, mid + Vector3(0, 2.7, 0) * MM).name = "screen"


static func _leaded(n: Node3D, d: Dictionary, span: Vector3, legs: Material) -> void:
	var mid := span / 2
	var dir := span.normalized() if span.length() > 0 else Vector3.RIGHT
	var yaw := rad_to_deg(atan2(-dir.z, dir.x))
	var holder := Node3D.new()
	holder.position = mid
	holder.rotation_degrees.y = yaw
	n.add_child(holder)
	var half := span.length() / 2
	match d.kind:
		"resistor":
			var body_y := 1.6 * MM
			var stand := half < 3.6 * MM
			for s in [-1, 1]:
				MeshKit.cyl(holder, 0.3 * MM, body_y + 3 * MM, legs, Vector3(s * half, body_y - (body_y + 3 * MM) / 2, 0), Vector3.ZERO, -1, 6)
			MeshKit.cyl(holder, 0.3 * MM, half * 2, legs, Vector3(0, body_y, 0), Vector3(0, 0, 90), -1, 6)
			var scale_len := 0.55 if stand else 1.0
			MeshKit.cyl(holder, 1.15 * MM, 6.0 * MM * scale_len, MeshKit.mat(Color(0.85, 0.74, 0.55), 0.6), Vector3(0, body_y, 0), Vector3(0, 0, 90), -1, 12)
			var bands := _bands(d.get("value", 220.0))
			for i in 4:
				MeshKit.cyl(holder, 1.2 * MM, 0.6 * MM * scale_len, MeshKit.mat(bands[i], 0.5), Vector3((-2.1 + i * 1.25 + (0.35 if i == 3 else 0.0)) * MM * scale_len, body_y, 0), Vector3(0, 0, 90), -1, 12)
		"capacitor":
			for s in [-1, 1]:
				MeshKit.cyl(holder, 0.3 * MM, 5 * MM, legs, Vector3(s * half, 0, 0), Vector3.ZERO, -1, 6)
			MeshKit.cyl(holder, 2.5 * MM, 9 * MM, MeshKit.mat(Color(0.1, 0.12, 0.3), 0.35), Vector3(0, 7 * MM, 0))
			MeshKit.cyl(holder, 2.2 * MM, 0.2 * MM, MeshKit.mat(Color(0.8, 0.8, 0.82), 0.3, 0.9), Vector3(0, 11.6 * MM, 0))
		"led":
			for s in [-1, 1]:
				MeshKit.cyl(holder, 0.3 * MM, 9 * MM, legs, Vector3(s * half, 1.5 * MM, 0), Vector3.ZERO, -1, 6)
			var c: Color = LED_COLORS[d.get("color", "red")]
			var m := StandardMaterial3D.new()
			m.albedo_color = Color(c.r * 0.6 + 0.2, c.g * 0.6 + 0.2, c.b * 0.6 + 0.2, 0.82)
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			m.roughness = 0.15
			m.emission_enabled = true
			m.emission = c
			m.emission_energy_multiplier = 0.0
			MeshKit.cyl(holder, 2.5 * MM, 5 * MM, m, Vector3(0, 7.5 * MM, 0)).name = "lens"
			MeshKit.ball(holder, 2.5 * MM, m, Vector3(0, 10 * MM, 0)).name = "dome"
			MeshKit.cyl(holder, 2.9 * MM, 1 * MM, m, Vector3(0, 5.2 * MM, 0))
			var light := OmniLight3D.new()
			light.name = "light"
			light.light_color = c
			light.light_energy = 0.0
			light.omni_range = 0.35
			light.position = Vector3(0, 14 * MM, 0)
			light.visible = false
			holder.add_child(light)


static func _bands(ohms: float) -> Array:
	const C := [
		Color(0.05, 0.05, 0.05), Color(0.36, 0.2, 0.08), Color(0.8, 0.1, 0.08), Color(0.95, 0.45, 0.05), Color(0.95, 0.85, 0.1),
		Color(0.1, 0.55, 0.15), Color(0.1, 0.25, 0.8), Color(0.5, 0.15, 0.6), Color(0.5, 0.5, 0.5), Color(0.95, 0.95, 0.95),
	]
	var e := int(floor(log(ohms) / log(10.0) + 1e-9)) - 1
	var two := int(round(ohms / pow(10.0, e)))
	return [C[clampi(two / 10, 0, 9)], C[two % 10], C[clampi(e, 0, 9)], Color(0.8, 0.62, 0.2)]
