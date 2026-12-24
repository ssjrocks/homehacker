class_name Builds
## Finished boards that can be laid out in one go, to learn from or take apart.

const LIST := {
	"Blink": "An LED on GPIO 4 through a resistor. Sketch: blink.",
	"Blink on a battery": "The same, running without the laptop from a LiPo cell: plus on 5V, minus on GND. Sketch: blink.",
	"Button and buzzer": "A button that beeps, and a knob for the pitch. Sketch: beeper.",
	"Rocket logger": "Barometer, motion sensor and a battery. Records the flight. Sketch: rocket_logger.",
	"Rocket logger, parachute and GPS": "The same, plus a servo that lets the parachute out at the top and a GPS to find it by. Sketch: rocket_logger.",
}


static func lay(board: ProtoBoard, which: String) -> void:
	var parts := []
	var wires := []
	match which:
		"Blink", "Blink on a battery":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "resistor", "c": 3, "y": 4, "c2": 10, "y2": 4, "value": 220.0},
				{"kind": "led", "c": 10, "y": 5, "c2": 11, "y2": 5, "color": "green"},
			]
			wires = [[1, 4, 11, 4, "black"]]
			if which.ends_with("battery"):
				parts.append({"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0})
		"Button and buzzer":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "button", "c": 11, "y": 7, "rot": 0},
				{"kind": "pot", "c": 17, "y": 5, "rot": 0, "value": 10000.0},
				{"kind": "buzzer", "c": 22, "y": 5, "rot": 0},
			]
			wires = [
				[1, 4, 1, 1, "black"], [2, 4, 2, 0, "red"], [3, 4, 11, 4, "yellow"], [13, 6, 13, 1, "black"],
				[17, 4, 17, 1, "black"], [18, 4, 6, 4, "green"], [19, 4, 19, 0, "red"], [22, 4, 4, 3, "blue"], [25, 4, 25, 1, "black"],
			]
		"Rocket logger", "Rocket logger, parachute and GPS":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "bmp280", "c": 10, "y": 10, "rot": 0},
				{"kind": "mpu6050", "c": 18, "y": 10, "rot": 0},
				{"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
			]
			wires = [
				[2, 3, 8, 16, "red"], [1, 4, 8, 17, "black"],
				[10, 13, 10, 16, "red"], [11, 13, 11, 17, "black"], [14, 13, 14, 16, "red"], [15, 13, 15, 17, "black"],
				[2, 13, 12, 12, "yellow"], [1, 13, 13, 12, "blue"],
				[18, 13, 18, 16, "red"], [19, 13, 19, 17, "black"], [20, 12, 12, 14, "yellow"], [21, 12, 13, 14, "blue"], [24, 13, 24, 17, "black"],
			]
			if which.ends_with("GPS"):
				parts.append({"kind": "servo", "c": 26, "y": 6, "rot": 0})
				parts.append({"kind": "gps", "c": 14, "y": 3, "rot": 0})
				wires.append_array([
					[2, 4, 2, 0, "red"], [1, 5, 1, 1, "black"],
					[26, 5, 26, 1, "black"], [27, 5, 0, 4, "red"], [28, 5, 3, 4, "orange"],
					[14, 5, 13, 0, "red"], [17, 5, 18, 1, "black"], [16, 5, 4, 4, "green"],
				])
	board.parts = []
	board.wires = []
	for d in parts:
		var id := board.add_part(d)
		assert(id > 0, "%s doesn't fit" % d.kind)
	for w in wires:
		var id := board.add_wire(Vector2i(w[0], w[1]), Vector2i(w[2], w[3]), w[4])
		assert(id > 0, "wire %s doesn't fit" % [w])
	board.rebuild()
