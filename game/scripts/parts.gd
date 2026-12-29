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

const LED_COLORS := {
	"red": Color(1.0, 0.12, 0.08), "green": Color(0.15, 1.0, 0.25), "blue": Color(0.2, 0.35, 1.0),
	"yellow": Color(1.0, 0.75, 0.05), "white": Color(0.95, 0.97, 1.0),
}

## The drawers of the parts cabinet, which are also the shelves of the shop: kind, then what a pack
## costs in dollars and how many are in it.
const SHELVES := {
	"Dev boards": {
		"esp32c3": [4.5, 1], "xiao_c3": [6.0, 1], "esp32": [7.0, 1], "esp32c6": [9.0, 1], "esp32s3": [11.0, 1], "xiao_s3": [9.5, 1], "xiao_sense": [14.0, 1],
		"nano": [5.0, 1], "uno": [14.0, 1],
	},
	"Bare chips": {
		"atmega": [3.2, 1], "crystal": [0.6, 2], "serial": [2.8, 1],
	},
	"Basics": {
		"resistor": [1.0, 10], "capacitor": [1.0, 5], "diode": [0.8, 10], "npn": [0.9, 5], "mosfet": [1.5, 1], "ribbon": [1.2, 2], "hc595": [1.0, 1],
	},
	"Buttons and knobs": {
		"button": [1.0, 5], "switch": [1.2, 3], "pot": [0.8, 1], "touch": [0.9, 1], "encoder": [1.8, 1], "joystick": [2.0, 1], "keypad": [2.5, 1],
	},
	"Lights and displays": {
		"led": [0.75, 5], "rgbled": [1.2, 3], "seg7": [1.0, 1], "ws2812": [3.0, 1], "oled": [4.5, 1], "lcd1602": [5.0, 1], "tft": [5.5, 1],
	},
	"Sound and motion": {
		"buzzer": [1.0, 1], "servo": [3.5, 1], "motor": [2.0, 1], "relay": [2.0, 1], "switchbox": [6.0, 1], "stepper": [3.5, 1], "nema17": [12.0, 1], "a4988": [2.5, 1],
	},
	"Motors and remote control": {
		"gearmotor": [2.5, 1], "drv8833": [2.5, 1], "motor380": [16.0, 1], "esc_car": [13.0, 1], "lipo2s": [15.0, 1], "rc_rx": [9.0, 1],
		"motor2212": [9.0, 1], "esc": [8.0, 1], "lipo3s": [19.0, 1], "rc_ibus": [8.0, 1], "flow": [11.0, 1], "deck": [29.0, 1], "slot": [2.0, 1], "ireye": [2.0, 1], "tcs34725": [6.0, 1], "homebox": [9.0, 1],
		"botmotor": [9.0, 1], "esc_bot": [6.0, 1], "motor2826": [14.0, 1], "servo_big": [15.0, 1],
	},
	"Sensors": {
		"ldr": [0.9, 3], "thermistor": [0.9, 3], "tmp36": [1.5, 1], "ds18b20": [2.0, 1], "dht22": [5.0, 1], "sht31": [5.5, 1], "bmp280": [2.5, 1], "bh1750": [2.5, 1],
		"hcsr04": [2.5, 1], "pir": [2.0, 1], "mq2": [2.5, 1], "soil": [2.0, 1], "mpu6050": [3.0, 1], "compass": [4.0, 1], "gps": [11.0, 1], "rtk": [39.0, 1], "mlx90614": [9.0, 1],
	},
	"Radio": {
		"nrf24": [2.5, 1], "hc05": [4.5, 1], "lora": [8.0, 1],
	},
	"Clocks, meters, memory": {
		"sdcard": [3.0, 1], "ds3231": [3.5, 1], "ads1115": [4.0, 1], "ina219": [3.0, 1],
	},
	"Power": {
		"lipo": [6.0, 1], "batt9v": [3.0, 1], "psu": [32.0, 1],
		"lm7805": [0.8, 1], "ld1117": [0.8, 1], "buck": [2.2, 1],
	},
	BOARD_SHELF: {
		"c3wroom": [2.6, 1], "wroom32": [3.4, 1], "atmega_tqfp": [2.9, 1], "ap2112": [0.9, 3],
		"r0805": [0.8, 20], "c0805": [1.0, 10], "led0805": [0.8, 10], "diode_sod": [0.8, 10], "npn_sot": [0.8, 10], "mosfet_sot": [1.0, 5],
		"reg_sot": [0.9, 2], "bmp280_lga": [1.6, 1], "hc595_so": [0.8, 2],
		"header3": [0.6, 5], "header4": [0.6, 5], "header6": [0.8, 5], "header8": [1.0, 5], "jst": [0.8, 5], "screw": [1.0, 3], "usb": [0.8, 2],
	},
}
## The shelf with what only fits on a circuit board: small parts and connectors.
const BOARD_SHELF := "For circuit boards"

static var ORDER := _order()

static var INFO := {
	"esp32c3": {
		"name": "ESP32-C3 SuperMini", "wide": true, "size": Vector2(8, 7), "chip": true, "mass": 0.003, "power": "5V",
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
	# Chips without a board around them. They run only with the parts that such a board has on it, and take
	# their sketch from a serial adapter or, where the chip has USB, from a socket on the player's board.
	"atmega": {
		"name": "ATmega328P", "wide": true, "size": Vector2(14, 4), "chip": true, "bare": true, "mass": 0.0021, "power": "VCC",
		"about": "The chip of the Nano and the Uno, without a board. It needs plus on VCC and AVCC, 100 nF next to them, 10 k from RESET to plus, and a 16 MHz crystal with 22 pF from each leg to GND. A serial adapter brings the sketch.",
		"pins": _two_rows(["A5", "A4", "A3", "A2", "A1", "A0", "GND2", "AREF", "AVCC", "D13", "D12", "D11", "D10", "D9"],
			["RESET", "RX0", "TX1", "D2", "D3", "D4", "VCC", "GND", "XTAL1", "XTAL2", "D5", "D6", "D7", "D8"], 3),
		"fqbn": "arduino:avr:uno",
	},
	"c3wroom": {
		"name": "ESP32-C3 module", "chip": true, "bare": true, "smd": true, "mass": 0.0012, "power": "3V3", "antenna": Rect2(-9, -13.1, 18, 6.25),
		"about": "What is on an ESP32-C3 board: chip, memory and antenna under one lid. 3.3 V only. It needs 10 k from EN to 3V3 and 1 uF from EN to GND, 10 uF at its supply, and a button from IO9 to GND. With D- on IO18 and D+ on IO19 a USB socket is all it takes for sketches.",
		"pads": _two_edges(["3V3", "EN", "IO4", "IO5", "IO6", "IO7", "IO8", "IO9", "GND"], ["IO0", "IO1", "IO2", "IO3", "IO19", "IO18", "TXD", "RXD", "IO10"], 1.5, 17.5, Vector2(1.5, 0.9)),
		"pins": _two_rows(["3V3", "EN", "IO4", "IO5", "IO6", "IO7", "IO8", "IO9", "GND"], ["IO0", "IO1", "IO2", "IO3", "IO19", "IO18", "TXD", "RXD", "IO10"], 6),
		"fqbn": "esp32:esp32:esp32c3:CDCOnBoot=cdc",
	},
	"wroom32": {
		"name": "ESP32 module", "chip": true, "bare": true, "smd": true, "mass": 0.0016, "power": "3V3", "antenna": Rect2(-9, -15.75, 18, 5.95),
		"about": "The ESP32-WROOM-32 from the middle of the DevKit. 3.3 V only. It needs 10 k from EN to 3V3 and 1 uF from EN to GND, 10 uF at its supply, and a button from IO0 to GND: hold it while the chip restarts and it waits for a sketch. That comes from a serial adapter, on TXD and RXD.",
		"twins": {"GND2": "GND", "GND3": "GND"},
		"pads": _wroom32(),
		"pins": _two_rows(["3V3", "EN", "VP", "VN", "IO34", "IO35", "IO32", "IO33", "IO25", "IO26", "IO27", "IO14", "IO12", "GND"],
			["IO23", "IO22", "TXD", "RXD", "IO21", "IO19", "IO18", "IO5", "IO17", "IO16", "IO4", "IO0", "IO2", "IO15", "IO13"], 6),
		"fqbn": "esp32:esp32:esp32doit-devkit-v1",  # has the same module on it, and a LED_BUILTIN for sketches that want one
	},
	"serial": {
		"name": "USB serial adapter", "size": Vector2(6, 1), "mass": 0.004, "port": "ttyUSB",
		"about": "A CP2102 that brings sketches to a bare chip and shows what it prints. Its TXD goes to the chip's RXD and the other way round, and GND to GND. DTR can restart the chip, through 100 nF. It also gives 5 V, and a little 3.3 V.",
		"pins": [["DTR", 0, 0], ["RXD", 1, 0], ["TXD", 2, 0], ["5V", 3, 0], ["GND", 4, 0], ["3V3", 5, 0]],
	},
	"crystal": {
		"name": "Crystal 16 MHz", "leads": ["1", "2"], "min": 1, "mass": 0.0005,
		"about": "Swings 16 million times a second, which sets the pace of a bare ATmega. It goes between XTAL1 and XTAL2, with 22 pF from each of them to GND.",
	},
	"ap2112": {
		"name": "3.3 V regulator SOT-23", "smd": true, "mass": 0.00001,
		"pads": [["IN", -0.95, 1.1, 0.6, 1.2], ["GND", 0.0, 1.1, 0.6, 1.2], ["EN", 0.95, 1.1, 0.6, 1.2], ["OUT", -0.95, -1.1, 0.6, 1.2]],
		"pins": [["IN", 0, 0], ["GND", 1, 0], ["EN", 2, 0], ["OUT", 0, 3]],
		"about": "An AP2112: 3.3 V from as little as 3.6, so it runs off a LiPo cell or USB. 0.6 A, and never more than 6.5 V in. Join EN to IN to switch it on.",
	},
	"resistor": {
		"name": "Resistor", "leads": ["1", "2"], "min": 2, "mass": 0.0003, "value": 220.0,
		"values": [22.0, 47.0, 100.0, 220.0, 330.0, 470.0, 1000.0, 2200.0, 4700.0, 10000.0, 47000.0, 100000.0, 1000000.0],
		"about": "Limits current. An LED needs one: 220 ohm or more from 3.3 or 5 V.",
	},
	"capacitor": {
		"name": "Capacitor", "leads": ["1", "2"], "min": 1, "mass": 0.001, "value": 1e-5,
		"values": [2.2e-11, 1e-7, 1e-6, 1e-5, 4.7e-5, 1e-4, 4.7e-4, 1e-3], "about": "Stores a little charge. Smooths supplies and makes RC delays. A crystal wants two of 22 pF.",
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
	"esp32s3": {
		"name": "ESP32-S3 DevKitC-1", "wide": true, "size": Vector2(26, 10), "chip": true, "mass": 0.012, "power": "5V",
		"about": "Fast dual-core chip with Wi-Fi and lots of pins. The LED on the board can take any color: rgbLedWrite(RGB_BUILTIN, red, green, blue).",
		"pins": _two_rows(
			["GND2", "TX", "RX", "1", "2", "42", "41", "40", "39", "38", "37", "36", "35", "0", "45", "48", "47", "21", "20", "19", "GND3", "GND4"],
			["3V3", "3V32", "RST", "4", "5", "6", "7", "15", "16", "17", "18", "8", "3", "46", "9", "10", "11", "12", "13", "14", "5V", "GND"], 9),
		"fqbn": "esp32:esp32:esp32s3", "port": "ttyUSB",
	},
	"esp32c6": {
		"name": "ESP32-C6 DevKitC-1", "wide": true, "size": Vector2(20, 10), "chip": true, "mass": 0.010, "power": "5V",
		"about": "Newest of the small ESP32s, with Wi-Fi 6. The LED on the board can take any color: rgbLedWrite(RGB_BUILTIN, red, green, blue).",
		"pins": _two_rows(
			["GND2", "TX", "RX", "15", "23", "22", "21", "20", "19", "18", "9", "GND3", "13", "12", "GND4", "NC2"],
			["3V3", "RST", "4", "5", "6", "7", "0", "1", "8", "10", "11", "2", "3", "5V", "GND", "NC"], 9),
		"fqbn": "esp32:esp32:esp32c6:CDCOnBoot=cdc", "port": "ttyACM",
	},
	"xiao_c3": {
		"name": "XIAO ESP32-C3", "wide": true, "size": Vector2(7, 7), "chip": true, "mass": 0.003, "power": "5V",
		"about": "The size of a thumbnail, with Wi-Fi. Use its pins by their names in your sketch: D0, D1 and so on. It has no LED of its own.",
		"pins": _two_rows(["5V", "GND", "3V3", "D10", "D9", "D8", "D7"], ["D0", "D1", "D2", "D3", "D4", "D5", "D6"], 6),
		"fqbn": "esp32:esp32:XIAO_ESP32C3", "port": "ttyACM",
	},
	"xiao_s3": {
		"name": "XIAO ESP32-S3", "wide": true, "size": Vector2(7, 7), "chip": true, "mass": 0.003, "power": "5V",
		"about": "Thumbnail size, but with the fast dual-core chip. Use its pins by their names: D0, D1 and so on. LED_BUILTIN lights when it is LOW.",
		"pins": _two_rows(["5V", "GND", "3V3", "D10", "D9", "D8", "D7"], ["D0", "D1", "D2", "D3", "D4", "D5", "D6"], 6),
		"fqbn": "esp32:esp32:XIAO_ESP32S3:USBMode=hwcdc", "port": "ttyACM",
	},
	"xiao_sense": {
		"name": "XIAO ESP32-S3 Sense", "wide": true, "size": Vector2(7, 7), "chip": true, "mass": 0.006, "power": "5V", "cover": [0, 0, 3, 0],
		"about": "The XIAO with a camera on its end. The example live_camera shows what it sees on a web page, also from a flying rocket. The slider tilts it.",
		"pins": _two_rows(["5V", "GND", "3V3", "D10", "D9", "D8", "D7"], ["D0", "D1", "D2", "D3", "D4", "D5", "D6"], 6),
		"fqbn": "esp32:esp32:XIAO_ESP32S3:USBMode=hwcdc,PSRAM=opi", "port": "ttyACM",
	},
	"uno": {
		"name": "Arduino Uno", "wide": true, "size": Vector2(14, 7), "chip": true, "mass": 0.030, "beside": true,
		"about": "The board most people learn on: 5 V pins, very hard to break. It lies behind the protoboard, on a ribbon cable. LED on D13. No Wi-Fi.",
		"pins": _two_rows(
			["D0", "D1", "D2", "D3", "D4", "D5", "D6", "D7", "D8", "D9", "D10", "D11", "D12", "D13"],
			["VIN", "GND2", "GND", "5V", "3V3", "RST", "REF", "NC", "A0", "A1", "A2", "A3", "A4", "A5"], 6),
		"fqbn": "arduino:avr:uno", "port": "ttyACM",
	},
	"diode": {
		"name": "Diode", "leads": ["A", "K"], "min": 3, "mass": 0.0004,
		"about": "Lets current through one way only, from its first leg to the one by the white ring. It takes 0.7 V for that.",
	},
	"npn": {
		"name": "Transistor 2N2222", "size": Vector2(3, 1), "mass": 0.0004,
		"about": "A switch without moving parts: a little current into B lets a lot flow from C to E. Put 1 k between a chip's pin and B.",
		"pins": [["E", 0, 0], ["B", 1, 0], ["C", 2, 0]],
	},
	"mosfet": {
		"name": "MOSFET IRLZ44N", "size": Vector2(3, 1), "mass": 0.002,
		"about": "A strong switch for motors and strips. A chip's pin goes to G, the motor's minus to D, and S to GND.",
		"pins": [["G", 0, 0], ["D", 1, 0], ["S", 2, 0]],
	},
	"switch": {
		"name": "Slide switch", "size": Vector2(3, 1), "mass": 0.001,
		"about": "Joins its middle pin to one side or the other, and stays there. Click it to move it.",
		"pins": [["1", 0, 0], ["C", 1, 0], ["3", 2, 0]],
	},
	"ribbon": {
		"name": "Ribbon cable socket", "wide": true, "size": Vector2(8, 1), "mass": 0.002,
		"about": "Joins two boards. Put one on each, then click one with the Cables tool: its eight pins are wired to the same pins of the other. Pin 1 is the red strand.",
		"pins": range(8).map(func(i): return [str(i + 1), i, 0]),
	},
	"touch": {
		"name": "Touch button", "size": Vector2(3, 1), "mass": 0.001, "cover": [2, 3, 2, 0],
		"about": "SIG goes HIGH while a finger is on it. Click and hold it.",
		"pins": [["GND", 0, 0], ["VCC", 1, 0], ["SIG", 2, 0]],
	},
	"encoder": {
		"name": "Rotary encoder", "size": Vector2(5, 1), "mass": 0.008, "cover": [2, 9, 2, 0],
		"about": "A knob that turns for ever and clicks. CLK and DT tell which way it turns, SW is its push button.",
		"pins": [["CLK", 0, 0], ["DT", 1, 0], ["SW", 2, 0], ["VCC", 3, 0], ["GND", 4, 0]],
	},
	"joystick": {
		"name": "Joystick", "size": Vector2(5, 1), "mass": 0.012, "cover": [3, 12, 3, 0],
		"about": "Two knobs in one: VRX and VRY go to analog inputs, and sit at half the voltage when you let go. Press it for SW.",
		"pins": [["GND", 0, 0], ["VCC", 1, 0], ["VRX", 2, 0], ["VRY", 3, 0], ["SW", 4, 0]],
	},
	"keypad": {
		"name": "Keypad 4x4", "size": Vector2(8, 1), "mass": 0.015, "beside": true,
		"about": "16 keys on 8 pins: each key joins its row to its column. Lies next to the board on a flat cable.",
		"pins": [["R1", 0, 0], ["R2", 1, 0], ["R3", 2, 0], ["R4", 3, 0], ["C1", 4, 0], ["C2", 5, 0], ["C3", 6, 0], ["C4", 7, 0]],
	},
	"rgbled": {
		"name": "RGB LED", "size": Vector2(4, 1), "mass": 0.0005,
		"about": "Red, green and blue in one. K goes to GND, and each color needs its own resistor.",
		"pins": [["R", 0, 0], ["K", 1, 0], ["G", 2, 0], ["B", 3, 0]],
	},
	"seg7": {
		"name": "7-segment digit", "wide": true, "size": Vector2(5, 7), "mass": 0.003,
		"about": "Seven LEDs in the shape of an 8, and a point. COM goes to GND, and each segment needs a resistor.",
		"pins": _two_rows(["G", "F", "COM2", "A", "B"], ["E", "D", "COM", "C", "DP"], 6),
	},
	"ws2812": {
		"name": "Color LED strip, 8", "size": Vector2(3, 1), "mass": 0.004, "cover": [9, 4, 9, 0],
		"about": "Eight LEDs of any color on one pin. The sketch strip_rainbow shows how.",
		"pins": [["GND", 0, 0], ["DIN", 1, 0], ["VCC", 2, 0]],
	},
	"lcd1602": {
		"name": "Text LCD 16x2", "size": Vector2(4, 1), "mass": 0.035, "cover": [7, 14, 22, 0],
		"about": "Shows two lines of text. I2C address 0x27. The sketch weather_station writes on it.",
		"pins": [["GND", 0, 0], ["VCC", 1, 0], ["SDA", 2, 0], ["SCL", 3, 0]],
	},
	"motor": {
		"name": "Motor with propeller", "leads": ["+", "-"], "min": 1, "mass": 0.020, "far": true,
		"about": "Wants ten times more current than a pin can give: switch it with a transistor or MOSFET. Swap its wires and it turns the other way.",
	},
	"relay": {
		"name": "Relay module", "size": Vector2(6, 1), "mass": 0.015, "cover": [1, 12, 1, 0],
		"about": "A real switch, moved by a magnet. IN HIGH joins COM to NO, LOW joins it to NC. Needs around 5 V.",
		"pins": [["VCC", 0, 0], ["GND", 1, 0], ["IN", 2, 0], ["NC", 3, 0], ["COM", 4, 0], ["NO", 5, 0]],
	},
	"switchbox": {
		"name": "Switch box", "size": Vector2(5, 1), "mass": 0.06, "cover": [6, 17, 6, 0],
		"about": "Switches a fan, a heater and a pump that run on mains current, safely behind plastic. FAN, HEAT or PUMP HIGH turns one on. Stand the board near such machines, and its cords go into their sockets.",
		"pins": [["VCC", 0, 0], ["GND", 1, 0], ["FAN", 2, 0], ["HEAT", 3, 0], ["PUMP", 4, 0]],
	},
	"soil": {
		"name": "Soil moisture sensor", "size": Vector2(3, 1), "mass": 0.012, "cover": [3, 8, 3, 0],
		"about": "Feels how wet earth is. AO is a voltage that falls when it gets wetter: 2.5 V when dry, 1 V in water. In a greenhouse it goes into the nearest pot.",
		"pins": [["GND", 0, 0], ["VCC", 1, 0], ["AO", 2, 0]],
	},
	"ldr": {
		"name": "Light resistor", "leads": ["1", "2"], "min": 1, "mass": 0.0003,
		"about": "Its resistance falls when light falls on it. Put it between 3V3 and an analog input, and 10 k from that input to GND.",
	},
	"thermistor": {
		"name": "Thermistor 10k", "leads": ["1", "2"], "min": 1, "mass": 0.0003,
		"about": "Its resistance falls when it gets warmer: 10 k at 25 degrees. Wire it like a light resistor.",
	},
	"tmp36": {
		"name": "TMP36 thermometer", "size": Vector2(3, 1), "mass": 0.0003,
		"about": "The simplest thermometer. Temperature = (volts at OUT - 0.5) x 100.",
		"pins": [["VCC", 0, 0], ["OUT", 1, 0], ["GND", 2, 0]],
	},
	"dht22": {
		"name": "DHT22 climate sensor", "size": Vector2(3, 1), "mass": 0.004, "cover": [2, 10, 2, 0],
		"about": "Temperature and humidity on one wire. readDHT22 in the MakerParts library asks it.",
		"pins": [["VCC", 0, 0], ["DATA", 1, 0], ["GND", 2, 0]],
	},
	"sht31": {
		"name": "SHT31 climate sensor", "size": Vector2(4, 1), "mass": 0.001, "cover": [1, 3, 1, 0],
		"about": "Temperature and humidity, more exact than a DHT22. I2C address 0x44.",
		"pins": [["VCC", 0, 0], ["GND", 1, 0], ["SCL", 2, 0], ["SDA", 3, 0]],
	},
	"bh1750": {
		"name": "BH1750 light meter", "size": Vector2(5, 1), "mass": 0.001, "cover": [1, 4, 1, 0],
		"about": "Measures light in lux. I2C address 0x23.",
		"pins": [["VCC", 0, 0], ["GND", 1, 0], ["SCL", 2, 0], ["SDA", 3, 0], ["ADDR", 4, 0]],
	},
	"hcsr04": {
		"name": "HC-SR04 distance sensor", "size": Vector2(4, 1), "mass": 0.009, "cover": [7, 1, 7, 5],
		"about": "Measures up to 4 m with sound you can't hear. It looks away from the board's front edge: R turns it. distanceCm in the MakerParts library asks it.",
		"pins": [["VCC", 0, 0], ["TRIG", 1, 0], ["ECHO", 2, 0], ["GND", 3, 0]],
	},
	"pir": {
		"name": "PIR motion sensor", "size": Vector2(3, 1), "mass": 0.002, "cover": [1, 5, 1, 0],
		"about": "OUT goes HIGH for a few seconds when somebody moves within 6 m.",
		"pins": [["VCC", 0, 0], ["OUT", 1, 0], ["GND", 2, 0]],
	},
	"mq2": {
		"name": "MQ-2 smoke sensor", "size": Vector2(4, 1), "mass": 0.007, "cover": [2, 11, 2, 0],
		"about": "Smells smoke. AO is a voltage that rises with it, DO goes LOW when there is a lot. Needs 5 V, and quite some current for its heater.",
		"pins": [["VCC", 0, 0], ["GND", 1, 0], ["DO", 2, 0], ["AO", 3, 0]],
	},
	"compass": {
		"name": "HMC5883L compass", "size": Vector2(5, 1), "mass": 0.001, "cover": [1, 5, 1, 0],
		"about": "Feels the Earth's magnetic field. I2C address 0x1E. Its x points along the board's long side.",
		"pins": [["VCC", 0, 0], ["GND", 1, 0], ["SCL", 2, 0], ["SDA", 3, 0], ["DRDY", 4, 0]],
	},
	"mlx90614": {
		"name": "MLX90614 heat eye", "size": Vector2(4, 1), "mass": 0.002, "cover": [1, 5, 1, 0],
		"about": "Tells how warm something is without touching it. It looks the way a distance sensor would. I2C address 0x5A.",
		"pins": [["VCC", 0, 0], ["GND", 1, 0], ["SCL", 2, 0], ["SDA", 3, 0]],
	},
	"ds3231": {
		"name": "DS3231 clock", "size": Vector2(6, 1), "mass": 0.008, "cover": [5, 8, 5, 0],
		"about": "Knows the date and time, and keeps them when the power is off. I2C address 0x68, the same as an MPU-6050: use one or the other.",
		"pins": [["32K", 0, 0], ["SQW", 1, 0], ["SCL", 2, 0], ["SDA", 3, 0], ["VCC", 4, 0], ["GND", 5, 0]],
	},
	"ads1115": {
		"name": "ADS1115 analog inputs", "size": Vector2(10, 1), "mass": 0.002, "cover": [1, 6, 1, 0],
		"about": "Four more analog inputs, sixteen times finer than a chip's own. I2C address 0x48.",
		"pins": [["VCC", 0, 0], ["GND", 1, 0], ["SCL", 2, 0], ["SDA", 3, 0], ["ADDR", 4, 0], ["ALRT", 5, 0], ["A0", 6, 0], ["A1", 7, 0], ["A2", 8, 0], ["A3", 9, 0]],
	},
	"ina219": {
		"name": "INA219 current meter", "size": Vector2(6, 1), "mass": 0.002, "cover": [2, 7, 2, 0],
		"about": "Measures how much current something draws. Lead its plus wire through VIN+ and VIN-. I2C address 0x40.",
		"pins": [["VCC", 0, 0], ["GND", 1, 0], ["SCL", 2, 0], ["SDA", 3, 0], ["VIN-", 4, 0], ["VIN+", 5, 0]],
	},
	"ds18b20": {
		"name": "DS18B20 thermometer", "size": Vector2(3, 1), "mass": 0.001, "cover": [2, 5, 2, 0],
		"about": "An exact thermometer that needs only one wire. The resistor that wire wants is already on it. readDS18B20 in the MakerParts library asks it.",
		"pins": [["GND", 0, 0], ["DATA", 1, 0], ["VCC", 2, 0]],
	},
	"sdcard": {
		"name": "SD card module", "size": Vector2(6, 1), "mass": 0.005, "cover": [2, 10, 2, 0],
		"about": "Keeps files, with or without power: a day of measurements is nothing for it. The sketch data_logger writes on it. Click it to copy its files to the computer.",
		"pins": [["GND", 0, 0], ["VCC", 1, 0], ["MISO", 2, 0], ["MOSI", 3, 0], ["SCK", 4, 0], ["CS", 5, 0]],
	},
	"nrf24": {
		"name": "nRF24L01 radio", "size": Vector2(8, 1), "mass": 0.004, "cover": [1, 13, 1, 0],
		"about": "Short messages from board to board, some 500 metres in the open, without any network. It works on every board, and says whether a message arrived. The sketches doorbell_button and doorbell_bell use a pair of them, with MakerNrf.h.",
		"pins": [["VCC", 0, 0], ["GND", 1, 0], ["CE", 2, 0], ["CSN", 3, 0], ["SCK", 4, 0], ["MOSI", 5, 0], ["MISO", 6, 0], ["IRQ", 7, 0]],
	},
	"lora": {
		"name": "LoRa radio, 868 MHz", "size": Vector2(8, 1), "mass": 0.008, "cover": [1, 10, 1, 0],
		"about": "Reaches kilometres, but slowly: a few short messages a second. Made for rockets that fly out of any Wi-Fi. The sketches rocket_lora and ground_lora use a pair of them, with MakerLora.h.",
		"pins": [["VCC", 0, 0], ["GND", 1, 0], ["SCK", 2, 0], ["MISO", 3, 0], ["MOSI", 4, 0], ["CS", 5, 0], ["RST", 6, 0], ["DIO0", 7, 0]],
	},
	"hc05": {
		"name": "HC-05 Bluetooth module", "size": Vector2(6, 1), "mass": 0.004, "cover": [1, 14, 1, 0],
		"about": "A serial cable without the cable, for boards that have no Bluetooth themselves, like a Nano. What a sketch prints to it shows up in the laptop's Bluetooth program. The PIN is 1234. RXD takes 3.3 V: from a 5 V board, go through two resistors. Sketch: bluetooth_module.",
		"pins": [["STATE", 0, 0], ["RXD", 1, 0], ["TXD", 2, 0], ["GND", 3, 0], ["VCC", 4, 0], ["EN", 5, 0]],
	},
	"tft": {
		"name": "Color display 128x160", "size": Vector2(8, 1), "mass": 0.010, "cover": [3, 0, 3, 20],
		"about": "An ST7735 screen that shows any color, dot by dot. BL is the light behind it: join it to 3V3, or nothing is to be seen. The sketch color_thermometer draws on it.",
		"pins": [["GND", 0, 0], ["VCC", 1, 0], ["SCK", 2, 0], ["SDA", 3, 0], ["RES", 4, 0], ["DC", 5, 0], ["CS", 6, 0], ["BL", 7, 0]],
	},
	"hc595": {
		"name": "74HC595 shift register", "wide": true, "size": Vector2(8, 4), "mass": 0.001,
		"about": "Makes eight outputs out of three pins: shiftOut sends the bits to SER and SRCLK, and a pulse on RCLK shows them. OE goes to GND and CLR to plus. NEXT feeds the SER of another one.",
		"pins": _two_rows(["VCC", "QA", "SER", "OE", "RCLK", "SRCLK", "CLR", "NEXT"], ["QB", "QC", "QD", "QE", "QF", "QG", "QH", "GND"], 3),
	},
	"stepper": {
		"name": "Small stepper motor", "size": Vector2(6, 1), "mass": 0.045, "beside": true,
		"about": "A 28BYJ-48 with its driver board. It turns in exact little steps, 2048 for a full turn, slowly but surely. Needs 5 V. turnStepper in the MakerParts library moves it.",
		"pins": [["IN1", 0, 0], ["IN2", 1, 0], ["IN3", 2, 0], ["IN4", 3, 0], ["VCC", 4, 0], ["GND", 5, 0]],
	},
	"nema17": {
		"name": "NEMA 17 stepper motor", "size": Vector2(4, 1), "mass": 0.28, "beside": true,
		"about": "The strong motor of 3D printers: 200 steps for a turn. It needs an A4988 driver. Its four pins fit the driver's 2B, 2A, 1A and 1B, in that order.",
		"pins": [["B-", 0, 0], ["B+", 1, 0], ["A+", 2, 0], ["A-", 3, 0]],
	},
	"a4988": {
		"name": "A4988 stepper driver", "wide": true, "size": Vector2(8, 6), "mass": 0.002,
		"about": "Each pulse on STEP moves a NEMA 17 one step, and DIR says which way. The motor's own supply goes to VMOT: 8 to 35 V. VCC takes 3.3 or 5 V. Join RESET to SLEEP, or it sleeps.",
		"pins": _two_rows(["VMOT", "GND2", "2B", "2A", "1A", "1B", "VCC", "GND"], ["ENABLE", "MS1", "MS2", "MS3", "RESET", "SLEEP", "STEP", "DIR"], 5),
	},
	"lm7805": {
		"name": "7805 regulator, 5 V", "size": Vector2(3, 1), "mass": 0.002,
		"about": "Makes a steady 5 V out of 7 to 35 V. Every volt that is left over becomes heat, so give it little more than it needs.",
		"pins": [["IN", 0, 0], ["GND", 1, 0], ["OUT", 2, 0]],
	},
	"ld1117": {
		"name": "LD1117 regulator, 3.3 V", "size": Vector2(3, 1), "mass": 0.002,
		"about": "Makes 3.3 V out of 4.5 to 15 V, for a chip's 3V3 pin or sensors. Mind its legs: they come in another order than those of a 7805.",
		"pins": [["GND", 0, 0], ["OUT", 1, 0], ["IN", 2, 0]],
	},
	"buck": {
		"name": "Buck converter", "size": Vector2(6, 1), "mass": 0.011, "cover": [2, 9, 2, 0],
		"about": "Turns a high voltage into a lower one and wastes hardly anything: it draws less current than it gives. Click it and set the voltage before you connect anything to OUT+.",
		"pins": [["IN+", 0, 0], ["IN-", 1, 0], ["OUT-", 4, 0], ["OUT+", 5, 0]],
	},
	"lipo": {
		"name": "LiPo cell 500 mAh", "leads": ["+", "-"], "min": 1, "mass": 0.010, "value": 500.0, "far": true,
		"about": "One lithium cell, 3.0 to 4.2 V, with a switch in its lead. Plus goes to an ESP32-C3's 5V pin, minus to its GND. Click a hole for plus, then one for minus. Charges while any board next to it is on USB.",
	},
	"batt9v": {
		"name": "9 V battery", "leads": ["+", "-"], "min": 1, "mass": 0.045, "value": 500.0, "far": true,
		"about": "Heavy, but enough for a Nano or DevKit on VIN. Never on a 3V3 or 5V pin.",
	},
	"psu": {
		"name": "Bench power supply", "leads": ["+", "-"], "min": 1, "mass": 1.1, "far": true,
		"about": "Gives any voltage from 0 to 30 V, and never more current than you allow: set the limit low and a mistake burns nothing. Click a hole for plus, then one for minus, then click the supply to set it.",
	},

	# Small versions of other parts. They do the same as what they are `like`, and lie flat on a circuit
	# board. `pads` are [pin, x, y, width, height, hole] in millimetres around the middle of the part,
	# without a hole for those on the surface. `twins` are pads that share a pin.
	"r0805": {
		"name": "Resistor 0805", "like": "resistor", "smd": true, "mass": 0.000005, "pads": [["1", -0.95, 0.0, 1.0, 1.3], ["2", 0.95, 0.0, 1.0, 1.3]],
		"about": "A resistor of 2 by 1.25 mm. Put paste on its two pads, set it down, and blow hot air on it. A steady hand with an iron does it too.",
	},
	"c0805": {
		"name": "Capacitor 0805", "like": "capacitor", "smd": true, "mass": 0.000006, "pads": [["1", -0.95, 0.0, 1.0, 1.3], ["2", 0.95, 0.0, 1.0, 1.3]],
		"value": 1e-7, "values": [2.2e-11, 1e-7, 1e-6, 1e-5, 2.2e-5],
		"about": "Ceramic, 2 by 1.25 mm, and either way round will do. 100 nF next to the power pin of every chip is a good habit.",
	},
	"led0805": {
		"name": "LED 0805", "like": "led", "smd": true, "mass": 0.000004, "pads": [["A", -0.95, 0.0, 1.0, 1.3], ["K", 0.95, 0.0, 1.0, 1.3]],
		"about": "A tiny LED. It needs a resistor as much as a large one does. The green mark is on the K side.",
	},
	"diode_sod": {
		"name": "Diode SOD-123", "like": "diode", "smd": true, "mass": 0.00001, "pads": [["A", -1.65, 0.0, 1.0, 1.3], ["K", 1.65, 0.0, 1.0, 1.3]],
		"about": "Lets current through one way only. The stripe is on the K side, where it comes out.",
	},
	"npn_sot": {
		"name": "NPN transistor SOT-23", "like": "npn", "smd": true, "mass": 0.00001,
		"pads": [["B", -0.95, 1.0, 0.7, 1.2], ["E", 0.95, 1.0, 0.7, 1.2], ["C", 0.0, -1.0, 0.7, 1.2]],
		"about": "An MMBT2222: what the large one does, in 3 mm. B and E are on one side, C on the other.",
	},
	"mosfet_sot": {
		"name": "MOSFET SOT-23", "like": "mosfet", "smd": true, "mass": 0.00001,
		"pads": [["G", -0.95, 1.0, 0.7, 1.2], ["S", 0.95, 1.0, 0.7, 1.2], ["D", 0.0, -1.0, 0.7, 1.2]],
		"about": "An AO3400: switches a motor or a strip of LEDs from a pin of a chip, and is hardly larger than a grain of rice.",
	},
	"reg_sot": {
		"name": "3.3 V regulator SOT-223", "like": "ld1117", "smd": true, "mass": 0.00012, "twins": {"TAB": "OUT"},
		"pads": [["GND", -2.3, 3.15, 1.5, 2.0], ["OUT", 0.0, 3.15, 1.5, 2.0], ["IN", 2.3, 3.15, 1.5, 2.0], ["TAB", 0.0, -3.15, 3.8, 2.0]],
		"about": "The LD1117 in its flat form. Its tab is the output too. Makes 3.3 V out of 4.5 to 15 V.",
	},
	"bmp280_lga": {
		"name": "BMP280 bare chip", "like": "bmp280", "smd": true, "under": true, "mass": 0.00001, "twins": {"VDDIO": "VCC", "GND2": "GND"},
		"pads": [["GND", -0.975, 1.03, 0.35, 0.5], ["CSB", -0.325, 1.03, 0.35, 0.5], ["SDA", 0.325, 1.03, 0.35, 0.5], ["SCL", 0.975, 1.03, 0.35, 0.5],
			["SDO", 0.975, -1.03, 0.35, 0.5], ["VDDIO", 0.325, -1.03, 0.35, 0.5], ["GND2", -0.325, -1.03, 0.35, 0.5], ["VCC", -0.975, -1.03, 0.35, 0.5]],
		"about": "The barometer without its little board: 2.5 by 2 mm, 3.3 V only. Its eight pads are underneath, where no iron gets. It takes paste and hot air.",
	},
	"hc595_so": {
		"name": "Shift register SO-16", "like": "hc595", "smd": true, "mass": 0.00015,
		"pads": _two_sides(["VCC", "QA", "SER", "OE", "RCLK", "SRCLK", "CLR", "NEXT"], ["QB", "QC", "QD", "QE", "QF", "QG", "QH", "GND"], 1.27, 5.4, Vector2(0.6, 1.5)),
		"about": "The 74HC595 with flat legs, a quarter of the size.",
	},
	"atmega_tqfp": {
		"name": "ATmega328P TQFP", "like": "atmega", "smd": true, "mass": 0.0001, "twins": {"VCC2": "VCC", "GND3": "GND"}, "unused": ["A6", "A7"],
		"pads": _four_sides([["D3", "D4", "GND", "VCC", "GND3", "VCC2", "XTAL1", "XTAL2"], ["D5", "D6", "D7", "D8", "D9", "D10", "D11", "D12"],
			["D13", "AVCC", "A6", "AREF", "GND2", "A7", "A0", "A1"], ["A2", "A3", "A4", "A5", "RESET", "RX0", "TX1", "D2"]], 0.8, 8.325, Vector2(1.475, 0.55)),
		"about": "The same chip, 7 by 7 mm with legs on all four sides, as it is on the Nano. Its pads A6 and A7 aren't used here.",
	},

	# Connectors for the player's own circuit boards. What `takes` them is plugged in, not soldered.
	"header3": {
		"name": "Pin header, 3 pins", "size": Vector2(3, 1), "mass": 0.0005, "contact": Vector3(0, 2.6, 0), "takes": ["servo"],
		"about": "For a servo: its plug goes right on, and comes off again. Wires go on the pins as well.",
		"pins": [["1", 0, 0], ["2", 1, 0], ["3", 2, 0]],
	},
	"header4": {
		"name": "Pin header, 4 pins", "size": Vector2(4, 1), "mass": 0.0006, "contact": Vector3(0, 2.6, 0), "takes": ["servo", "nema17"],
		"about": "A servo or a NEMA 17 motor plugs on and comes off again. Wires go on the pins as well.",
		"pins": [["1", 0, 0], ["2", 1, 0], ["3", 2, 0], ["4", 3, 0]],
	},
	"header6": {
		"name": "Pin header, 6 pins", "size": Vector2(6, 1), "mass": 0.0009, "contact": Vector3(0, 2.6, 0), "takes": ["servo", "nema17", "stepper", "serial"],
		"about": "A serial adapter or the small stepper motor plugs right on. Wires go on the pins as well, and come off again.",
		"pins": [["1", 0, 0], ["2", 1, 0], ["3", 2, 0], ["4", 3, 0], ["5", 4, 0], ["6", 5, 0]],
	},
	"header8": {
		"name": "Pin header, 8 pins", "size": Vector2(8, 1), "mass": 0.0012, "contact": Vector3(0, 2.6, 0), "takes": ["servo", "nema17", "stepper", "serial"],
		"about": "Wires go on its pins and come off again.",
		"pins": [["1", 0, 0], ["2", 1, 0], ["3", 2, 0], ["4", 3, 0], ["5", 4, 0], ["6", 5, 0], ["7", 6, 0], ["8", 7, 0]],
	},
	"jst": {
		"name": "JST battery socket", "mass": 0.0004, "contact": Vector3(0, 3.2, 4.0), "takes": ["lipo"], "keyed": true,
		"pads": [["+", -1.0, 0.0, 1.3, 1.7, 0.8], ["-", 1.0, 0.0, 1.3, 1.7, 0.8]], "pins": [["+", 0, 0], ["-", 1, 0]],
		"about": "A LiPo cell plugs in, and only the right way round. Take the cell out to charge it, or use it on another board.",
	},
	"screw": {
		"name": "Screw terminal, 2 way", "mass": 0.0025, "contact": Vector3(0, 4.0, 4.2), "takes": ["lipo", "batt9v", "psu", "motor"],
		"pads": [["1", -2.54, 0.0, 2.6, 2.6, 1.3], ["2", 2.54, 0.0, 2.6, 2.6, 1.3]], "pins": [["1", 0, 0], ["2", 1, 0]],
		"about": "Holds the bare ends of two wires, of a battery, a power supply or a motor. Nothing keeps you from mixing them up.",
	},
	"usb": {
		"name": "Micro USB socket", "smd": true, "mass": 0.0009, "twins": {"SH1": "GND", "SH2": "GND"},
		"pads": [["VBUS", -1.3, -1.6, 0.4, 1.4], ["D-", -0.65, -1.6, 0.4, 1.4], ["D+", 0.0, -1.6, 0.4, 1.4], ["ID", 0.65, -1.6, 0.4, 1.4], ["GND", 1.3, -1.6, 0.4, 1.4],
			["SH1", -3.5, 1.0, 1.6, 1.9], ["SH2", 3.5, 1.0, 1.6, 1.9]],
		"pins": [["VBUS", 0, 0], ["D-", 1, 0], ["D+", 2, 0], ["ID", 3, 0], ["GND", 4, 0]],
		"about": "Feeds your board with 5 V from a computer: VBUS is plus. D- and D+ bring sketches to an ESP32-C3 module. Its two large pads hold it in place and belong to GND.",
	},
}

static var _driving := _with(DriveParts.info())  ## what makes things drive and fly
static var _whole := {}  ## what `look_up` put together, by kind


static func _with(more: Dictionary) -> bool:
	INFO.merge(more)
	return true


## What there is to know about a part of a board or a design. A small one has the pins, values and
## colours of what it is like.
static func of(d: Dictionary) -> Dictionary:
	return look_up(drawer(d))


static func look_up(k: String) -> Dictionary:
	if not INFO[k].has("like"):
		return INFO[k]
	if not _whole.has(k):
		var out: Dictionary = INFO[k].duplicate()
		for what in ["pins", "leads", "value", "values", "color", "colors"]:
			if INFO[out.like].has(what) and not out.has(what):
				out[what] = INFO[out.like][what]
		_whole[k] = out
	return _whole[k]


## A new part by the name of what is in the drawer: {kind, pack, value, color}, as far as it has them.
static func made(goods: String) -> Dictionary:
	var i := look_up(goods)
	var d := {"kind": i.get("like", goods)}
	if i.has("like"):
		d.pack = goods
	if i.has("value"):
		d.value = i.value
	if i.has("colors"):
		d.color = "red"
	return d


## Small capacitors are a flat drop on two legs, large ones a can.
static func ceramic(d: Dictionary) -> bool:
	return d.kind == "capacitor" and d.get("value", 1.0) < 0.9e-6


## The drawer that a part comes from, which is also what the shop calls it.
static func drawer(d: Dictionary) -> String:
	return d.get("pack", d.kind)


## The small versions there are of a kind of part.
static func packs(kind: String) -> Array:
	return INFO.keys().filter(func(k): return INFO[k].get("like", "") == kind)


## What can take the place of something that would be soldered on by its wires.
static func sockets_for(kind: String) -> Array:
	return INFO.keys().filter(func(k): return kind in INFO[k].get("takes", []) and (INFO[kind].has("leads") or INFO[k].pins.size() == INFO[kind].pins.size()))


## Pads along both sides of a chip, the first row above. `apart` is from row to row.
static func _two_sides(top: Array, bottom: Array, pitch: float, apart: float, size: Vector2) -> Array:
	var out := []
	for row in [[top, -apart / 2], [bottom, apart / 2]]:
		for i in row[0].size():
			out.append([row[0][i], (i - (row[0].size() - 1) / 2.0) * pitch, row[1], size.x, size.y])
	return out


## The same with the rows at the left and right edges, which face outwards.
static func _two_edges(left: Array, right: Array, pitch: float, apart: float, size: Vector2) -> Array:
	return _two_sides(left, right, pitch, apart, Vector2(size.y, size.x)).map(func(p): return [p[0], p[2], p[1], p[4], p[3]])


## Pads all around a chip, counted as its legs are: down the left side, then on along the others.
static func _four_sides(sides: Array, pitch: float, apart: float, size: Vector2) -> Array:
	var out := []
	for s in 4:
		for i in sides[s].size():
			var at := Vector2(-apart / 2, (i - (sides[s].size() - 1) / 2.0) * pitch).rotated(-s * PI / 2).snappedf(0.0001)
			out.append([sides[s][i], at.x, at.y, size.x if s % 2 == 0 else size.y, size.y if s % 2 == 0 else size.x])
	return out


## The pads of an ESP32-WROOM-32, without those that lead nowhere and the one under its middle.
static func _wroom32() -> Array:
	var out := []
	var left := ["GND", "3V3", "EN", "VP", "VN", "IO34", "IO35", "IO32", "IO33", "IO25", "IO26", "IO27", "IO14", "IO12"]
	var right := ["GND3", "IO23", "IO22", "TXD", "RXD", "IO21", "", "IO19", "IO18", "IO5", "IO17", "IO16", "IO4", "IO0"]
	var under := ["GND2", "IO13", "", "", "", "", "", "", "IO15", "IO2"]
	for i in 14:
		out.append([left[i], -8.75, -8.255 + i * 1.27, 1.5, 0.9])
		out.append([right[i], 8.75, -8.255 + i * 1.27, 1.5, 0.9])
	for i in 10:
		out.append([under[i], -5.715 + i * 1.27, 9.51, 0.9, 1.5])
	return out.filter(func(p): return p[0] != "")


static func _order() -> Array:
	var out := []
	for s in SHELVES.values():
		out.append_array(s.keys())
	return out


## What a pack costs, and how many are in it.
static func pack(kind: String) -> Array:
	for s in SHELVES.values():
		if s.has(kind):
			return s[kind]
	return [0.0, 1]


## A pin's name as printed on the board, where several pins can have the same one.
static func pin_label(pin: String) -> String:
	return pin.left(-1) if pin in ["VCC2", "GND2", "GND3", "GND4", "RST2", "3V32", "NC2", "COM2"] else pin


## Whether a USB cable goes into it.
static func has_usb(kind: String) -> bool:
	return INFO[kind].get("chip", false) and not INFO[kind].get("bare", false) or kind in ["usb", "serial"]


## The pin that takes a battery's plus.
static func power_pin(kind: String) -> String:
	return INFO[kind].get("power", "VIN")


static func _two_rows(top: Array, bottom: Array, apart: int) -> Array:
	var out := []
	for i in top.size():
		out.append([top[i], i, 0])
	for i in bottom.size():
		out.append([bottom[i], i, apart])
	return out


static func hole_id(col: int, y: int) -> int:
	return ROWS[y] * 64 + col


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
		if v >= 0.99e-3: return "%s mF" % Ui.num(v * 1e3)
		if v >= 0.99e-6: return "%s uF" % Ui.num(v * 1e6)
		return "%s nF" % Ui.num(v * 1e9) if v >= 0.99e-9 else "%s pF" % Ui.num(v * 1e12)
	if v >= 1e6: return "%s M" % Ui.num(v / 1e6)
	if v >= 1e3: return "%s k" % Ui.num(v / 1e3)
	return "%s ohm" % Ui.num(v)


## Builds the model with its first pin's hole at the origin; +x along the columns, +z down the rows.
## Parts with `pads` have their middle there instead.
static func build(d: Dictionary) -> Node3D:
	var n := Node3D.new()
	var info := of(d)
	if info.has("like") or info.has("contact") or info.has("smd"):
		n.rotation.y = -PI / 2 * d.get("rot", 0)
		SmallModels.build(n, drawer(d), d)
		return n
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
		"drv8833", "esc_car", "rc_rx", "motor380", "lipo2s", "motor2212", "esc", "lipo3s", "rc_ibus", "flow", "botmotor", "esc_bot", "motor2826", "servo_big", "deck", "rtk", "toy_rx", "slot", "tcs34725", "ireye", "homebox": DriveParts.build(n, d.kind)
		"oled": _oled(n)
		_: PartModels.build(n, d)
	return n


static func _header(n: Node3D, count: int, z: float) -> void:
	MeshKit.box(n, Vector3(count * P, 2.5 * MM, 2.5 * MM), MeshKit.mat(Color(0.06, 0.06, 0.06), 0.7), Vector3((count - 1) * P / 2, 1.25 * MM, z))


static func _pcb(n: Node3D, size: Vector2, color: Color, centre: Vector3) -> void:
	MeshKit.slab(n, Vector3(size.x, 1.2, size.y) * MM, 1.0 * MM, MeshKit.mat(color, 0.35), centre)


static func _pin_labels(n: Node3D, kind: String, y: float, inset: float) -> void:
	for p in INFO[kind].pins:
		var z: float = p[2] * P + (inset if p[2] == 0 else -inset) * MM
		var l := MeshKit.label(n, pin_label(p[0]), Vector3(p[1] * P, y, z), 1.5, Color(0.95, 0.95, 0.95), Vector3(-90, 90, 0))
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
			if ceramic(d):
				MeshKit.slab(holder, Vector3(4.2, 3.8, 2.2) * MM, 1.0 * MM, MeshKit.mat(Color(0.80, 0.52, 0.16), 0.5), Vector3(0, 4.0 * MM, 0))
				MeshKit.label(holder, "104" if d.value > 1e-9 else "22", Vector3(0, 4.2, 1.12) * MM, 1.4, Color(0.2, 0.12, 0.05), Vector3.ZERO)
				return
			MeshKit.cyl(holder, 2.5 * MM, 9 * MM, MeshKit.mat(Color(0.1, 0.12, 0.3), 0.35), Vector3(0, 7 * MM, 0))
			MeshKit.cyl(holder, 2.2 * MM, 0.2 * MM, MeshKit.mat(Color(0.8, 0.8, 0.82), 0.3, 0.9), Vector3(0, 11.6 * MM, 0))
		"crystal":
			for s in [-1, 1]:
				MeshKit.cyl(holder, 0.25 * MM, 4 * MM, legs, Vector3(s * half, 0, 0), Vector3.ZERO, -1, 6)
			MeshKit.slab(holder, Vector3(10.6, 3.6, 4.5) * MM, 2.1 * MM, MeshKit.mat(Color(0.8, 0.8, 0.82), 0.25, 0.95), Vector3(0, 3.0 * MM, 0))
			MeshKit.label(holder, "16.000", Vector3(0, 4.85 * MM, 0), 1.6, Color(0.25, 0.25, 0.27))
		"diode":
			for s in [-1, 1]:
				MeshKit.cyl(holder, 0.35 * MM, 4.5 * MM, legs, Vector3(s * half, -0.5 * MM, 0), Vector3.ZERO, -1, 6)
			MeshKit.cyl(holder, 0.35 * MM, half * 2, legs, Vector3(0, 1.7 * MM, 0), Vector3(0, 0, 90), -1, 6)
			MeshKit.cyl(holder, 1.35 * MM, 5 * MM, MeshKit.mat(Color(0.06, 0.06, 0.07), 0.4), Vector3(0, 1.7 * MM, 0), Vector3(0, 0, 90), -1, 14)
			MeshKit.cyl(holder, 1.38 * MM, 0.8 * MM, MeshKit.mat(Color(0.85, 0.85, 0.85), 0.4), Vector3(1.6 * MM, 1.7 * MM, 0), Vector3(0, 0, 90), -1, 14)
		"ldr", "thermistor":
			for s in [-1, 1]:
				MeshKit.cyl(holder, 0.3 * MM, 8 * MM, legs, Vector3(s * half, 1 * MM, 0), Vector3.ZERO, -1, 6)
			if d.kind == "ldr":
				MeshKit.cyl(holder, 2.6 * MM, 1.9 * MM, MeshKit.mat(Color(0.93, 0.9, 0.8), 0.6), Vector3(0, 6 * MM, 0))
				for i in 5:
					MeshKit.box(holder, Vector3(3.4, 0.1, 0.35) * MM, MeshKit.mat(Color(0.7, 0.28, 0.1), 0.5), Vector3(0.25 * (1 if i % 2 else -1), 7.0, (i - 2) * 0.75) * MM)
			else:
				MeshKit.ball(holder, 2.4 * MM, MeshKit.mat(Color(0.06, 0.06, 0.07), 0.35), Vector3(0, 6.5 * MM, 0))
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
