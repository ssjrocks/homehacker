class_name Builds
## Finished boards that can be laid out in one go, to learn from or take apart.

const LARGE := ["Running lights", "Altitude display"]  ## these need the large protoboard
const LIST := {
	"Blink": "An LED on GPIO 4 through a resistor. Sketches: blink, web_switch, bluetooth_lamp.",
	"Blink on a battery": "The same, running without the laptop from a LiPo cell: plus on 5V, minus on GND. Sketch: blink.",
	"Blink on 9 volts": "The same on a 9 V battery: a 7805 regulator makes 5 V of it. Sketch: blink.",
	"Bare chip": "An ATmega328P without a board, and all it needs: a crystal with two capacitors, one more at its supply, a resistor at RESET, and a serial adapter that brings the sketch. Put the cable into the adapter. Sketch: blink.",
	"Button and buzzer": "A button that beeps, and a knob for the pitch. Sketch: beeper.",
	"Night light": "A light resistor that switches an LED on in the dark. Sketch: night_light.",
	"Parking sensor": "Beeps faster when something comes closer. Sketch: parking_sensor.",
	"Burglar alarm": "A motion sensor, a siren and a light. Sketch: burglar_alarm.",
	"Weather station": "Temperature and humidity on an LCD. Sketches: weather_station, mqtt_weather.",
	"Greenhouse keeper": "Climate sensor, soil sensor and a switch box for a fan, a heater and a pump, on a battery. Sketch: greenhouse.",
	"Cat watcher": "A motion sensor and a battery, for a message over Wi-Fi when something moves. Sketch: cat_watch.",
	"Thermostat": "Climate sensor and a switch box, on a battery. In the garage it runs the fan in the wall. Sketch: thermostat.",
	"Smart garage": "A home box on a battery: it runs the light, the door and the blind of the garage, and hears the bell at the front door. Sketches: bell_light, smart_garage, mqtt_garage.",
	"Rainbow strip": "Eight color LEDs and a knob. Sketch: strip_rainbow.",
	"Fan": "A knob that sets the speed of a motor, through a MOSFET. Sketch: fan_speed.",
	"Code lock": "A keypad and a servo that opens the lock. Sketch: code_lock.",
	"Color thermometer": "The temperature in big numbers on a color display, with its last two minutes as a curve. Sketch: color_thermometer.",
	"Data logger": "Writes the temperature on an SD card, for days if you like. Sketch: data_logger.",
	"Running lights": "Eight LEDs from three pins, through a shift register. For the large protoboard. Sketch: running_lights.",
	"Second hand": "A small stepper motor that turns like the hand of a clock. Sketch: second_hand.",
	"Strong motor": "A NEMA 17 on its driver and a 12 V supply, with a knob for its speed. Sketch: strong_motor.",
	"Rocket logger": "Barometer, motion sensor and a battery. Records the flight. Sketches: rocket_logger, rocket_live, rocket_radio.",
	"Rocket logger, parachute and GPS": "The same, plus a servo that lets the parachute out at the top, and a GPS and a buzzer to find it by. Sketches: rocket_logger, rocket_live, rocket_radio.",
	"Rocket logger with LoRa": "The logger with a parachute servo, and a LoRa radio that reaches for kilometres. Sketches: rocket_lora, rocket_logger.",
	"Ground station with LoRa": "An LCD, a battery and a LoRa radio, to hear the rocket with. Sketch: ground_lora.",
	"Radio doorbell, button": "A button with an nRF24 radio and a battery. Sketch: doorbell_button.",
	"Radio doorbell, bell": "The buzzer that belongs to it, with an nRF24 radio. Sketch: doorbell_bell.",
	"Nano with Bluetooth": "An Arduino Nano that talks to the laptop through an HC-05 module. Sketch: bluetooth_module.",
	"Flight computer": "The logger with parachute, GPS and buzzer, and an nRF24 radio that sends its height down live. The red light says that somebody hears it. Sketch: flight_computer.",
	"Altitude display": "Four digits that show live how high the rocket with the flight computer is, and a web page with the same. Needs the large protoboard and two shift registers. It runs on the USB cable, or on a battery between 5V and GND. Sketch: altitude_display.",
	"Ground station": "An LCD and a battery. Shows the height that a rocket with rocket_radio sends straight down, without any Wi-Fi network. Sketch: ground_station.",
	"Live camera": "A board with a camera, on a battery. A web page shows what it sees, wherever you put it. Sketches: live_camera, cat_camera.",
}


## The parts and wires of one of them: [parts, wires].
static func plan(which: String) -> Array:
	var parts := []
	var wires := []
	match which:
		"Blink", "Blink on a battery", "Blink on 9 volts":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "resistor", "c": 3, "y": 4, "c2": 10, "y2": 4, "value": 220.0},
				{"kind": "led", "c": 10, "y": 5, "c2": 11, "y2": 5, "color": "green"},
			]
			wires = [[1, 4, 11, 4, "black"]]
			if which.ends_with("battery"):
				parts.append({"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0})
			elif which.ends_with("volts"):
				parts.append_array([
					{"kind": "lm7805", "c": 15, "y": 5, "rot": 0},
					{"kind": "batt9v", "c": 15, "y": 6, "c2": 16, "y2": 6, "value": 500.0},
				])
				wires.append_array([[17, 4, 0, 4, "red"], [16, 4, 1, 3, "black"]])
		"Bare chip":
			parts = [
				{"kind": "atmega", "c": 8, "y": 7, "rot": 0},
				{"kind": "serial", "c": 0, "y": 3, "rot": 0},
				{"kind": "resistor", "c": 8, "y": 11, "c2": 14, "y2": 11, "value": 10000.0},
				{"kind": "capacitor", "c": 14, "y": 14, "c2": 15, "y2": 14, "value": 1e-7},
				{"kind": "crystal", "c": 16, "y": 12, "c2": 17, "y2": 12},
				{"kind": "capacitor", "c": 16, "y": 14, "c2": 16, "y2": 17, "value": 2.2e-11},
				{"kind": "capacitor", "c": 17, "y": 14, "c2": 17, "y2": 17, "value": 2.2e-11},
				{"kind": "capacitor", "c": 5, "y": 12, "c2": 8, "y2": 12, "value": 1e-7},
				{"kind": "resistor", "c": 23, "y": 13, "c2": 26, "y2": 13, "value": 220.0},
				{"kind": "led", "c": 26, "y": 12, "c2": 27, "y2": 12, "color": "green"},
			]
			wires = [
				[0, 4, 5, 13, "white"], [1, 4, 10, 14, "yellow"], [2, 4, 9, 14, "green"], [3, 4, 7, 0, "red"], [4, 4, 7, 1, "black"],
				[3, 6, 3, 16, "red"], [4, 6, 4, 17, "black"], [14, 12, 14, 16, "red"], [15, 12, 15, 17, "black"],
				[16, 4, 16, 0, "red"], [14, 4, 14, 1, "black"], [13, 14, 23, 14, "yellow"], [27, 14, 27, 17, "black"],
			]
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
		"Night light":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "resistor", "c": 3, "y": 4, "c2": 10, "y2": 4, "value": 220.0},
				{"kind": "led", "c": 10, "y": 5, "c2": 11, "y2": 5, "color": "white"},
				{"kind": "ldr", "c": 15, "y": 4, "c2": 17, "y2": 4},
				{"kind": "resistor", "c": 17, "y": 5, "c2": 21, "y2": 5, "value": 10000.0},
			]
			wires = [
				[1, 4, 1, 1, "black"], [2, 4, 2, 0, "red"], [11, 4, 11, 1, "black"],
				[15, 3, 15, 0, "red"], [21, 4, 21, 1, "black"], [6, 4, 17, 3, "green"],
			]
		"Parking sensor":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "hcsr04", "c": 14, "y": 14, "rot": 0},
				{"kind": "buzzer", "c": 20, "y": 5, "rot": 0},
			]
			wires = [
				[1, 4, 1, 1, "black"], [2, 4, 14, 13, "red"], [1, 3, 17, 13, "black"],
				[0, 13, 15, 12, "yellow"], [1, 13, 16, 12, "blue"], [4, 4, 20, 4, "green"], [23, 4, 23, 1, "black"],
			]
		"Burglar alarm":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "resistor", "c": 3, "y": 4, "c2": 10, "y2": 4, "value": 220.0},
				{"kind": "led", "c": 10, "y": 5, "c2": 11, "y2": 5, "color": "red"},
				{"kind": "pir", "c": 15, "y": 7, "rot": 0},
				{"kind": "buzzer", "c": 21, "y": 5, "rot": 0},
			]
			wires = [
				[1, 4, 1, 1, "black"], [2, 4, 2, 0, "red"], [11, 4, 11, 1, "black"],
				[15, 3, 15, 0, "red"], [16, 3, 6, 4, "yellow"], [17, 3, 17, 1, "black"], [21, 4, 4, 3, "blue"], [24, 4, 24, 1, "black"],
			]
		"Live camera":
			parts = [
				{"kind": "xiao_sense", "c": 0, "y": 6, "rot": 0},
				{"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
			]
		"Ground station":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "lcd1602", "c": 10, "y": 3, "rot": 0},
				{"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
			]
			wires = [[1, 4, 10, 4, "black"], [2, 4, 11, 4, "red"], [1, 13, 12, 4, "blue"], [2, 13, 13, 4, "yellow"]]
		"Weather station":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "lcd1602", "c": 10, "y": 3, "rot": 0},
				{"kind": "dht22", "c": 21, "y": 14, "rot": 2},
			]
			wires = [
				[1, 4, 10, 4, "black"], [2, 4, 11, 4, "red"], [1, 13, 12, 4, "blue"], [2, 13, 13, 4, "yellow"],
				[2, 5, 21, 12, "red"], [5, 13, 20, 12, "green"], [1, 5, 19, 12, "black"],
			]
		"Greenhouse keeper":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
				{"kind": "soil", "c": 14, "y": 14, "rot": 2},
				{"kind": "switchbox", "c": 12, "y": 3, "rot": 0},
				{"kind": "dht22", "c": 28, "y": 14, "rot": 2},
			]
			wires = [
				[1, 4, 1, 1, "black"], [0, 4, 12, 4, "red"], [13, 4, 13, 1, "black"],
				[0, 13, 14, 4, "blue"], [1, 13, 15, 4, "orange"], [2, 13, 16, 4, "purple"],
				[2, 4, 13, 12, "red"], [14, 12, 13, 5, "black"], [6, 4, 12, 12, "green"],
				[2, 5, 28, 12, "red"], [5, 13, 27, 12, "yellow"], [26, 12, 26, 1, "black"],
			]
		"Cat watcher":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
				{"kind": "pir", "c": 15, "y": 7, "rot": 0},
			]
			wires = [[1, 4, 1, 1, "black"], [2, 4, 15, 3, "red"], [16, 3, 6, 4, "yellow"], [17, 3, 17, 1, "black"]]
		"Thermostat":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
				{"kind": "switchbox", "c": 12, "y": 3, "rot": 0},
				{"kind": "dht22", "c": 28, "y": 14, "rot": 2},
			]
			wires = [
				[1, 4, 1, 1, "black"], [0, 4, 12, 4, "red"], [13, 4, 13, 1, "black"], [0, 13, 14, 4, "blue"],
				[2, 5, 28, 12, "red"], [5, 13, 27, 12, "yellow"], [26, 12, 26, 1, "black"],
			]
		"Smart garage":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
				{"kind": "homebox", "c": 13, "y": 3, "rot": 0},
			]
			wires = [
				[1, 4, 1, 1, "black"], [2, 4, 13, 4, "red"], [14, 4, 14, 1, "black"],
				[3, 4, 15, 4, "yellow"], [4, 4, 16, 4, "blue"], [6, 4, 17, 4, "green"], [7, 5, 18, 5, "white"],
			]
		"Rainbow strip":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "ws2812", "c": 13, "y": 3, "rot": 0},
				{"kind": "encoder", "c": 20, "y": 14, "rot": 2},
			]
			wires = [
				[1, 4, 13, 4, "black"], [3, 4, 14, 4, "green"], [2, 4, 15, 4, "red"],
				[1, 13, 20, 12, "yellow"], [2, 13, 19, 12, "blue"], [2, 5, 17, 12, "red"], [1, 5, 16, 12, "black"],
			]
		"Fan":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "mosfet", "c": 11, "y": 5, "rot": 0},
				{"kind": "diode", "c": 12, "y": 7, "c2": 16, "y2": 7},
				{"kind": "motor", "c": 16, "y": 6, "c2": 12, "y2": 6},
				{"kind": "pot", "c": 21, "y": 5, "rot": 0, "value": 10000.0},
			]
			wires = [
				[1, 4, 1, 1, "black"], [2, 4, 2, 0, "red"], [3, 4, 11, 4, "yellow"], [13, 4, 13, 1, "black"], [0, 4, 16, 4, "orange"],
				[21, 4, 21, 1, "black"], [22, 4, 6, 4, "green"], [23, 4, 23, 0, "red"],
			]
		"Code lock":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "keypad", "c": 10, "y": 5, "rot": 0},
				{"kind": "servo", "c": 26, "y": 6, "rot": 0},
			]
			wires = [
				[7, 4, 10, 4, "white"], [6, 4, 11, 4, "white"], [5, 4, 12, 4, "white"], [4, 4, 13, 4, "white"],
				[0, 13, 14, 4, "purple"], [1, 13, 15, 4, "purple"], [2, 13, 16, 4, "purple"], [5, 13, 17, 4, "purple"],
				[1, 4, 1, 1, "black"], [26, 5, 26, 1, "black"], [27, 5, 0, 4, "red"], [28, 5, 3, 4, "orange"],
			]
		"Color thermometer":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "ds18b20", "c": 10, "y": 3, "rot": 0},
				{"kind": "tft", "c": 17, "y": 14, "rot": 0},
			]
			wires = [
				[1, 4, 10, 4, "black"], [4, 4, 11, 4, "green"], [2, 4, 12, 4, "red"],
				[10, 6, 17, 12, "black"], [12, 6, 18, 12, "red"], [18, 11, 24, 12, "red"],
				[0, 13, 19, 12, "yellow"], [1, 13, 20, 12, "blue"], [2, 13, 21, 12, "white"], [5, 13, 22, 12, "orange"], [3, 4, 23, 12, "purple"],
			]
		"Data logger":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "sdcard", "c": 17, "y": 14, "rot": 2},
				{"kind": "ds18b20", "c": 25, "y": 14, "rot": 2},
			]
			wires = [
				[1, 5, 17, 12, "black"], [2, 5, 16, 12, "red"], [17, 11, 25, 12, "black"], [16, 11, 23, 12, "red"],
				[3, 4, 13, 12, "yellow"], [0, 13, 15, 12, "white"], [1, 13, 14, 12, "blue"], [2, 13, 12, 12, "purple"], [5, 13, 24, 12, "green"],
			]
		"Running lights":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "hc595", "c": 12, "y": 7, "rot": 0},
			]
			wires = [
				[1, 4, 1, 1, "black"], [2, 4, 2, 0, "red"], [12, 5, 12, 0, "red"], [18, 5, 18, 0, "red"], [15, 5, 15, 1, "black"],
				[3, 4, 14, 4, "yellow"], [4, 4, 17, 4, "blue"], [5, 4, 16, 4, "orange"], [19, 13, 19, 17, "black"], [1, 3, 4, 17, "black"],
			]
			var colors := ["red", "yellow", "green", "blue", "blue", "green", "yellow", "red"]
			for i in 8:
				var c := 26 + i * 4
				parts.append({"kind": "resistor", "c": c, "y": 7, "c2": c, "y2": 10, "value": 220.0})
				parts.append({"kind": "led", "c": c, "y": 13, "c2": c + 1, "y2": 13, "color": colors[i]})
				wires.append([13, 4, c, 4, "white"] if i == 0 else [11 + i, 12, c, 4, "white"])
				wires.append([c + 1, 14, c + 1, 17, "black"])
		"Second hand":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "stepper", "c": 12, "y": 14, "rot": 0},
			]
			wires = [
				[0, 13, 12, 12, "orange"], [1, 13, 13, 12, "yellow"], [2, 13, 14, 12, "green"], [5, 13, 15, 12, "blue"],
				[0, 4, 16, 12, "red"], [1, 4, 17, 12, "black"],
			]
		"Strong motor":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "a4988", "c": 11, "y": 6, "rot": 0},
				{"kind": "nema17", "c": 13, "y": 3, "rot": 0},
				{"kind": "psu", "c": 11, "y": 3, "c2": 12, "y2": 3, "volts": 12.0, "amps": 1.5},
				{"kind": "pot", "c": 23, "y": 5, "rot": 0, "value": 10000.0},
			]
			wires = [
				[1, 4, 1, 1, "black"], [2, 4, 2, 0, "red"], [12, 4, 12, 1, "black"], [17, 4, 17, 0, "red"], [18, 4, 18, 1, "black"],
				[15, 13, 16, 13, "white"], [1, 13, 17, 13, "yellow"], [2, 13, 18, 13, "blue"],
				[23, 4, 23, 1, "black"], [24, 4, 6, 4, "green"], [25, 4, 25, 0, "red"],
			]
		"Ground station with LoRa":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "lcd1602", "c": 10, "y": 3, "rot": 0},
				{"kind": "lora", "c": 25, "y": 14, "rot": 2},
				{"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
			]
			wires = [
				[1, 4, 10, 4, "black"], [2, 4, 11, 4, "red"], [1, 13, 12, 4, "blue"], [2, 13, 13, 4, "yellow"],
				[2, 5, 25, 12, "red"], [1, 5, 24, 12, "black"], [6, 4, 23, 12, "yellow"], [7, 4, 22, 12, "green"],
				[4, 4, 21, 12, "blue"], [0, 13, 20, 12, "white"], [5, 13, 19, 12, "purple"],
			]
		"Radio doorbell, button", "Radio doorbell, bell":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "nrf24", "c": 25, "y": 14, "rot": 2},
				{"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
			]
			wires = [
				[1, 4, 1, 1, "black"], [2, 5, 25, 12, "red"], [1, 5, 24, 12, "black"], [5, 13, 23, 12, "purple"], [0, 13, 22, 12, "white"],
				[6, 4, 21, 12, "yellow"], [4, 4, 20, 12, "blue"], [7, 4, 19, 12, "green"],
			]
			if which.ends_with("button"):
				parts.append({"kind": "button", "c": 11, "y": 7, "rot": 0})
				wires.append_array([[3, 4, 11, 4, "orange"], [13, 6, 13, 1, "black"]])
			else:
				parts.append({"kind": "buzzer", "c": 14, "y": 5, "rot": 0})
				wires.append_array([[3, 4, 14, 4, "orange"], [17, 4, 17, 1, "black"]])
		"Nano with Bluetooth":
			parts = [
				{"kind": "nano", "c": 0, "y": 5, "rot": 0},
				{"kind": "hc05", "c": 17, "y": 3, "rot": 0},
				{"kind": "resistor", "c": 18, "y": 5, "c2": 25, "y2": 5, "value": 1000.0},
				{"kind": "resistor", "c": 18, "y": 6, "c2": 23, "y2": 6, "value": 2200.0},
			]
			wires = [
				[3, 4, 21, 4, "red"], [3, 14, 20, 4, "black"], [23, 4, 20, 5, "black"],
				[6, 14, 19, 4, "green"], [7, 14, 25, 4, "blue"],
			]
		"Rocket logger", "Rocket logger, parachute and GPS", "Rocket logger with LoRa":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "bmp280", "c": 10, "y": 10, "rot": 0},
				{"kind": "mpu6050", "c": 18, "y": 10, "rot": 0},
				{"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
			]
			wires = [
				[2, 3, 12, 16, "red"], [1, 4, 12, 17, "black"],
				[10, 13, 10, 16, "red"], [11, 13, 11, 17, "black"], [14, 13, 14, 16, "red"], [15, 13, 15, 17, "black"],
				[2, 13, 12, 12, "yellow"], [1, 13, 13, 12, "blue"],
				[18, 13, 18, 16, "red"], [19, 13, 19, 17, "black"], [20, 12, 12, 14, "yellow"], [21, 12, 13, 14, "blue"], [24, 13, 24, 17, "black"],
			]
			if which.ends_with("GPS"):
				parts.append({"kind": "servo", "c": 26, "y": 6, "rot": 0})
				parts.append({"kind": "gps", "c": 14, "y": 3, "rot": 0})
				parts.append({"kind": "buzzer", "c": 7, "y": 14, "rot": 1})
				wires.append_array([
					[2, 4, 2, 0, "red"], [1, 5, 1, 1, "black"],
					[26, 5, 26, 1, "black"], [27, 5, 0, 4, "red"], [28, 5, 3, 4, "orange"],
					[14, 5, 13, 0, "red"], [17, 5, 18, 1, "black"], [16, 5, 4, 4, "green"],
				])
			elif which.ends_with("LoRa"):
				parts.append({"kind": "servo", "c": 26, "y": 6, "rot": 0})
				parts.append({"kind": "lora", "c": 17, "y": 3, "rot": 0})
				wires.append_array([
					[2, 4, 2, 0, "red"], [1, 5, 1, 1, "black"],
					[26, 5, 26, 1, "black"], [27, 5, 0, 4, "red"], [28, 5, 3, 4, "orange"],
					[17, 4, 17, 0, "red"], [18, 4, 18, 1, "black"], [19, 4, 6, 4, "yellow"], [20, 4, 7, 4, "green"],
					[21, 4, 4, 4, "blue"], [22, 4, 0, 13, "white"], [23, 4, 5, 13, "purple"],
				])
		"Flight computer":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "bmp280", "c": 10, "y": 10, "rot": 0},
				{"kind": "mpu6050", "c": 18, "y": 10, "rot": 0},
				{"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
				{"kind": "nrf24", "c": 8, "y": 3, "rot": 0},
				{"kind": "gps", "c": 20, "y": 3, "rot": 0},
				{"kind": "servo", "c": 26, "y": 6, "rot": 0},
				{"kind": "buzzer", "c": 7, "y": 14, "rot": 1},
				{"kind": "resistor", "c": 26, "y": 12, "c2": 28, "y2": 12, "value": 220.0},
				{"kind": "led", "c": 28, "y": 13, "c2": 28, "y2": 17, "color": "red"},
			]
			wires = [
				[2, 3, 12, 16, "red"], [1, 4, 12, 17, "black"], [2, 4, 2, 0, "red"], [1, 5, 1, 1, "black"],
				[10, 13, 10, 16, "red"], [11, 13, 11, 17, "black"], [14, 13, 14, 16, "red"], [15, 13, 15, 17, "black"],
				[2, 13, 12, 12, "yellow"], [1, 13, 13, 12, "blue"],
				[18, 13, 18, 16, "red"], [19, 13, 19, 17, "black"], [20, 12, 12, 14, "yellow"], [21, 12, 13, 14, "blue"], [24, 13, 24, 17, "black"],
				[8, 4, 8, 0, "red"], [9, 4, 9, 1, "black"], [5, 13, 10, 5, "purple"], [0, 13, 11, 5, "white"],
				[6, 4, 12, 4, "yellow"], [4, 4, 13, 4, "blue"], [7, 4, 14, 4, "green"],
				[20, 5, 20, 0, "red"], [23, 5, 23, 1, "black"], [5, 5, 22, 5, "green"],
				[26, 5, 26, 1, "black"], [27, 5, 0, 5, "red"], [28, 5, 3, 5, "orange"], [6, 14, 26, 13, "white"],
			]
		"Altitude display":
			parts = [
				{"kind": "esp32c3", "c": 0, "y": 6, "rot": 0},
				{"kind": "nrf24", "c": 35, "y": 3, "rot": 0},
			]
			wires = [
				[1, 4, 1, 1, "black"], [2, 4, 2, 0, "red"], [35, 4, 33, 0, "red"], [36, 4, 32, 1, "black"], [5, 13, 37, 4, "purple"], [0, 13, 38, 4, "white"],
				[6, 5, 39, 4, "yellow"], [4, 5, 40, 4, "blue"], [7, 5, 41, 4, "green"],
			]
			_digits(parts, wires)
	return [parts, wires]


## Four digits on two shift registers. The first one makes the segments, which all digits share. The
## second one picks the digit: it holds one COM at a time low.
static func _digits(parts: Array, wires: Array) -> void:
	for c in [10, 19]:
		parts.append({"kind": "hc595", "c": c, "y": 7, "rot": 0})
		wires.append_array([[c, 3, c, 0, "red"], [c + 3, 3, c + 3, 1, "black"], [c + 6, 3, c + 6, 0, "red"], [c + 7, 14, c + 7, 17, "black"]])
	wires.append_array([
		[8, 1, 8, 17, "black"],
		[3, 4, 12, 4, "yellow"], [1, 13, 15, 4, "blue"], [5, 4, 14, 4, "orange"],
		[17, 4, 21, 4, "yellow"], [15, 5, 24, 5, "blue"], [14, 5, 23, 5, "orange"],
		[20, 4, 45, 3, "black"], [19, 13, 50, 14, "black"], [20, 13, 55, 14, "black"], [21, 13, 60, 14, "black"],
	])
	# For each segment: where the chip has it, its resistor, and its hole at a digit.
	for s in [
		[11, 4, 27, 5, 3, 3, "red"], [10, 13, 28, 7, 4, 3, "orange"], [11, 13, 27, 10, 3, 14, "yellow"], [12, 13, 28, 12, 1, 14, "green"],
		[13, 13, 31, 10, 0, 14, "blue"], [14, 13, 31, 5, 1, 3, "purple"], [15, 13, 32, 7, 0, 3, "white"], [16, 13, 32, 12, 4, 14, "white"],
	]:
		var top: bool = s[5] == 3
		parts.append({"kind": "resistor", "c": s[2], "y": s[3], "c2": s[2] + 2, "y2": s[3], "value": 330.0})
		wires.append([s[0], s[1], s[2], 4 if top else 13, s[6]])
		var from := [s[2] + 2, s[5]]
		for d in 4:  # and on from digit to digit
			wires.append(from + [43 + d * 5 + s[4], s[5], s[6]])
			from = [43 + d * 5 + s[4], 4 if top else 13]
	for d in 4:
		parts.append({"kind": "seg7", "c": 43 + d * 5, "y": 6, "rot": 0})


static func lay(board: ProtoBoard, which: String) -> void:
	var p := plan(which)
	board.parts = []
	board.wires = []
	for d in p[0]:
		var id := board.add_part(d)
		assert(id > 0, "%s doesn't fit" % d.kind)
	for w in p[1]:
		var id := board.add_wire(Vector2i(w[0], w[1]), Vector2i(w[2], w[3]), w[4])
		assert(id > 0, "wire %s doesn't fit" % [w])
	board.rebuild()
