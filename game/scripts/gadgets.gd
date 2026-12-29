class_name Gadgets
## Old appliances that can be bought, opened, taken apart and mended: what is in them, where it sits,
## and how it is connected. Inside each is a real circuit, which the simulator works through like
## one on a protoboard. So a radio is dead because a part in it is, and the same part is dead on a board.

## Sizes are mm. `size` is width, height and depth of the closed case, `years` how old one can be, and
## `worth` what a working one costs. `flip` ones are opened from below. A bit is:
##  kind, value, color: the part it is, or one of PIECES
##  at, turn, lay: where its middle is, seen from above with the lid off, and which way it lies
##  by: "plug" (pull it), "clip" (lift it out), "solder" (take the iron) or "fixed" (it stays)
##  screws: how many hold it, under: what has to be out of the way first
##  nets: where its pins go. GND is ground, and "SENSE" is what the power button pulls up.
## `latch`: the two nets that are joined once SENSE has been up. `fixed`: resistors that stand for
## the small parts nobody takes off. `signs`: what one sees and hears with the power on, in order;
## those with a "must" have to be right for the thing to be of any use. `culprits`: what kills one.
const MODELS := {
	"radio": {
		"name": "Murmel R5", "what": "pocket radio", "size": Vector3(176, 44, 104), "mass": 0.42, "years": [16, 38], "worth": 24.0, "flip": true,
		"shell": Color(0.62, 0.14, 0.10), "board": [Rect2(-34, -40, 112, 80)], "green": Color(0.45, 0.30, 0.14), "switch": "S1",
		"screws": [Vector2(-80, -44), Vector2(80, -44), Vector2(-80, 44), Vector2(80, 44)],
		"about": "A radio from before phones could do it. Everything in it is large enough to see and to solder.",
		"bits": {
			"B1": {"kind": "batt9v", "value": 500.0, "at": Vector2(-60, 32), "by": "clip", "nets": {"+": "BAT", "-": "GND"}},
			"LS1": {"kind": "buzzer", "at": Vector2(-60, -22), "by": "plug", "look": "speaker", "nets": {"+": "5V", "-": "SPK"}},
			"S1": {"kind": "switch", "at": Vector2(66, -30), "by": "solder", "input": 1.0, "nets": {"C": "BAT", "3": "ON"}},
			"C1": {"kind": "capacitor", "value": 4.7e-4, "at": Vector2(46, -30), "by": "solder", "nets": {"1": "ON", "2": "GND"}},
			"U1": {"kind": "lm7805", "at": Vector2(24, -30), "by": "solder", "nets": {"IN": "ON", "GND": "GND", "OUT": "5V"}},
			"C2": {"kind": "capacitor", "value": 1e-4, "at": Vector2(2, -30), "by": "solder", "nets": {"1": "5V", "2": "GND"}},
			"R1": {"kind": "resistor", "value": 330.0, "at": Vector2(60, -6), "by": "solder", "nets": {"1": "5V", "2": "LAMP"}},
			"D1": {"kind": "led", "color": "red", "at": Vector2(68, 14), "by": "solder", "nets": {"A": "LAMP", "K": "GND"}},
			"R2": {"kind": "resistor", "value": 4700.0, "at": Vector2(36, 4), "by": "solder", "nets": {"1": "VOL", "2": "BASE"}},
			"Q1": {"kind": "npn", "at": Vector2(16, 2), "by": "solder", "nets": {"B": "BASE", "C": "SPK", "E": "GND"}},
			"RV1": {"kind": "pot", "value": 10000.0, "at": Vector2(54, 28), "by": "solder", "input": 0.6, "nets": {"3": "TUNED", "W": "VOL", "1": "GND"}},
			"TU": {"kind": "tuner", "at": Vector2(-8, 14), "by": "fixed", "nets": {}},
		},
		"fixed": [["5V", "TUNED", 2200.0], ["5V", "GND", 390.0]],
		"signs": [
			{"lit": "D1", "yes": "The red light is on.", "no": "The red light stays dark."},
			{"amps": "LS1", "from": 0.001, "must": true, "yes": "Music comes out of it.", "no": "Not a sound."},
			{"farads": "C1", "from": 1.8e-4, "yes": "It sounds clear.", "no": "It hums and crackles."},
		],
		"culprits": [["C1", "short"], ["U1", "dead"], ["S1", "dead"], ["C2", "short"], ["Q1", "dead"], ["LS1", "dead"], ["RV1", "dead"], ["B1", "dead"], ["LS1", "loose"]],
	},
	"buggy": {
		"name": "Dune Hopper", "what": "toy car", "size": Vector3(118, 52, 250), "mass": 0.55, "years": [2, 14], "worth": 26.0, "flip": true,
		"shell": Color(0.95, 0.55, 0.05), "board": [Rect2(-34, -28, 68, 58)], "green": Color(0.05, 0.30, 0.16), "switch": "S1",
		"screws": [Vector2(-30, -109), Vector2(30, -109), Vector2(-30, 109), Vector2(30, 109)],
		"about": "Drives forwards until it meets something. Two motors with their gears and four wheels, for very little money.",
		"bits": {
			"M1": {"kind": "gearmotor", "at": Vector2(12, 69), "turn": 180, "by": "plug", "screws": 1, "nets": {"+": "ON", "-": "DRIVE"}},
			"M2": {"kind": "gearmotor", "at": Vector2(0, -69), "by": "plug", "screws": 1, "nets": {"+": "ON", "-": "DRIVE"}},
			"B1": {"kind": "lipo", "value": 500.0, "at": Vector2(-24, 52), "turn": 90, "by": "plug", "nets": {"+": "BAT", "-": "GND"}},
			"S1": {"kind": "switch", "at": Vector2(24, 22), "turn": 90, "by": "solder", "input": 1.0, "nets": {"C": "BAT", "3": "ON"}},
			"C1": {"kind": "capacitor", "value": 1e-4, "at": Vector2(24, -4), "by": "solder", "nets": {"1": "ON", "2": "GND"}},
			"R1": {"kind": "resistor", "value": 10000.0, "at": Vector2(-2, -4), "by": "solder", "nets": {"1": "ON", "2": "GATE"}},
			"Q1": {"kind": "mosfet", "at": Vector2(-20, -10), "by": "solder", "lay": true, "nets": {"G": "GATE", "D": "DRIVE", "S": "GND"}},
			"D3": {"kind": "diode", "at": Vector2(-22, 12), "by": "solder", "nets": {"A": "DRIVE", "K": "ON"}},
			"R2": {"kind": "resistor", "value": 100.0, "at": Vector2(4, -20), "by": "solder", "nets": {"1": "ON", "2": "LAMP"}},
			"D1": {"kind": "led", "color": "white", "at": Vector2(-26, -40), "by": "solder", "nets": {"A": "LAMP", "K": "GND"}},
			"R3": {"kind": "resistor", "value": 100.0, "at": Vector2(24, -20), "by": "solder", "nets": {"1": "ON", "2": "LAMP2"}},
			"D2": {"kind": "led", "color": "white", "at": Vector2(26, -40), "by": "solder", "nets": {"A": "LAMP2", "K": "GND"}},
			"S2": {"kind": "button", "at": Vector2(-22, 24), "by": "solder", "nets": {"A1": "ON", "B1": "HORN"}},
			"LS1": {"kind": "buzzer", "at": Vector2(8, 8), "by": "solder", "nets": {"+": "HORN", "-": "GND"}},
		},
		"fixed": [["GATE", "GND", 1e6]],
		"signs": [
			{"lit": "D1", "yes": "The headlights are on.", "no": "The headlights stay dark."},
			{"turns": "M1", "must": true, "yes": "The back wheels spin.", "no": "The back wheels don't move."},
			{"turns": "M2", "must": true, "yes": "The front wheels spin.", "no": "The front wheels don't move."},
		],
		"culprits": [["M1", "stuck"], ["B1", "dead"], ["B1", "loose"], ["Q1", "dead"], ["S1", "dead"], ["M2", "dead"], ["C1", "short"], ["M1", "loose"]],
	},
	"crawler": {
		"name": "Mud Weasel", "what": "remote-controlled toy car", "size": Vector3(152, 72, 214), "mass": 0.62, "years": [1, 11], "worth": 38.0, "flip": true,
		"shell": Color(0.16, 0.50, 0.28), "board": [Rect2(-44, -62, 88, 64)], "green": Color(0.52, 0.36, 0.14), "switch": "S1",
		"screws": [Vector2(-40, -97), Vector2(40, -97), Vector2(-40, 97), Vector2(40, 97)],
		"about": "Turns on the spot like a tank. Its remote control travels in its belly, so that nobody loses it, and a receiver board drives a motor on each side. Whatever else you hang on that board, the remote moves it.",
		"bits": {
			"RC": {"kind": "toy_remote", "at": Vector2(0, 51), "up": 28, "by": "clip", "nets": {}},
			"M1": {"kind": "gearmotor", "at": Vector2(-28, 51), "turn": 180, "by": "plug", "screws": 1, "under": ["RC"], "nets": {"+": "LA", "-": "LB"}},
			"M2": {"kind": "gearmotor", "at": Vector2(28, 51), "turn": 180, "by": "plug", "screws": 1, "under": ["RC"], "nets": {"+": "RA", "-": "RB"}},
			"B1": {"kind": "lipo", "value": 900.0, "at": Vector2(0, -84), "by": "plug", "nets": {"+": "BAT", "-": "GND"}},
			"RX": {"kind": "toy_rx", "at": Vector2(-20, -30), "by": "plug", "screws": 2, "nets": {"VCC": "ON", "GND": "GND", "L+": "LA", "L-": "LB", "R+": "RA", "R-": "RB"}},
			"S1": {"kind": "switch", "at": Vector2(32, -48), "by": "solder", "input": 1.0, "nets": {"C": "BAT", "3": "ON"}},
			"C1": {"kind": "capacitor", "value": 1e-4, "at": Vector2(12, -48), "by": "solder", "nets": {"1": "ON", "2": "GND"}},
			"R1": {"kind": "resistor", "value": 100.0, "at": Vector2(14, -22), "by": "solder", "nets": {"1": "ON", "2": "LAMP"}},
			"D1": {"kind": "led", "color": "white", "at": Vector2(34, -20), "by": "solder", "nets": {"A": "LAMP", "K": "GND"}},
		},
		"fixed": [["LAMP", "GND", 1e6]],
		"signs": [
			{"lit": "D1", "yes": "Its headlight is on.", "no": "Its headlight stays dark."},
			{"there": "RC", "must": true, "yes": "You press forwards on its remote control.", "no": "Its remote control is gone, so it stands still."},
			{"turns": "M1", "must": true, "yes": "The wheels on the left turn.", "no": "The wheels on the left don't move."},
			{"turns": "M2", "must": true, "yes": "The wheels on the right turn.", "no": "The wheels on the right don't move."},
		],
		"culprits": [["M1", "stuck"], ["B1", "dead"], ["RX", "loose"], ["S1", "dead"], ["M2", "dead"], ["C1", "short"], ["RX", "dead"], ["M2", "loose"], ["B1", "loose"]],
	},
	"phone": {
		"name": "Pebblo 3", "what": "push-button phone", "size": Vector3(62, 24, 136), "mass": 0.14, "years": [8, 22], "worth": 32.0, "flip": true,
		"shell": Color(0.13, 0.17, 0.30), "board": [Rect2(-27, -62, 54, 74)], "green": Color(0.03, 0.22, 0.30), "button": "S1", "latch": ["BAT", "VCC"],
		"screws": [Vector2(-26, -63), Vector2(26, -63), Vector2(-26, 63), Vector2(26, 63)],
		"about": "The battery used to last a week. The color screen in it is one that your chips can draw on.",
		"bits": {
			"B1": {"kind": "lipo", "value": 900.0, "at": Vector2(0, 38), "by": "clip", "nets": {"+": "BAT", "-": "GND"}},
			"SCR": {"kind": "tft", "at": Vector2(0, -30), "up": 6.5, "by": "plug", "under": ["B1"], "nets": {"VCC": "VCC", "GND": "GND", "BL": "VCC"}},
			"S1": {"kind": "button", "at": Vector2(-18, 6), "by": "solder", "under": ["B1"], "nets": {"A1": "BAT", "B1": "SENSE"}},
			"C1": {"kind": "capacitor", "value": 1e-5, "at": Vector2(-5, 7), "by": "solder", "under": ["B1"], "nets": {"1": "VCC", "2": "GND"}},
			"LS1": {"kind": "buzzer", "at": Vector2(17, 5), "by": "solder", "under": ["B1"], "nets": {"+": "VCC", "-": "TONE"}},
			"R1": {"kind": "resistor", "value": 100.0, "at": Vector2(-14, -2), "by": "solder", "under": ["SCR"], "nets": {"1": "VCC", "2": "LAMP"}},
			"D1": {"kind": "led", "color": "white", "at": Vector2(21, -57), "by": "solder", "nets": {"A": "LAMP", "K": "GND"}},
			"CPU": {"kind": "brain", "at": Vector2(4, -30), "by": "fixed", "nets": {}},
		},
		"fixed": [["SENSE", "GND", 1e5], ["TONE", "GND", 1000.0], ["VCC", "GND", 60.0]],
		"signs": [
			{"lit": "D1", "yes": "Its torch shines.", "no": "Its torch stays dark."},
			{"on": "SCR", "must": true, "yes": "The screen comes on.", "no": "The screen stays black."},
			{"amps": "LS1", "from": 0.0008, "must": true, "yes": "It plays its little tune.", "no": "It makes no sound."},
		],
		"culprits": [["B1", "dead"], ["S1", "dead"], ["SCR", "dead"], ["C1", "short"], ["LS1", "dead"], ["SCR", "loose"]],
	},
	"printer": {
		"name": "Plonk Jet 200", "what": "printer", "size": Vector3(430, 150, 300), "mass": 5.2, "years": [4, 16], "worth": 48.0,
		"shell": Color(0.78, 0.78, 0.75), "board": [Rect2(20, -120, 170, 130)], "green": Color(0.06, 0.34, 0.14), "button": "S1", "latch": ["12V", "MAIN"],
		"screws": [Vector2(-195, -130), Vector2(195, -130), Vector2(-195, 130), Vector2(195, 130), Vector2(0, -130), Vector2(0, 130)],
		"about": "Two strong stepper motors, a text display and a power supply, wrapped in a machine that is always out of cyan.",
		"bits": {
			"PS1": {"kind": "supply", "value": 3.0, "at": Vector2(-140, -85), "by": "plug", "screws": 2, "nets": {"+": "12V", "-": "GND"}},
			"M1": {"kind": "nema17", "at": Vector2(-150, 60), "by": "plug", "screws": 4, "nets": {"A+": "A1", "A-": "A2", "B+": "A1", "B-": "A2"}},
			"M2": {"kind": "nema17", "at": Vector2(-60, 60), "by": "plug", "screws": 4, "nets": {"A+": "B1", "A-": "B2", "B+": "B1", "B-": "B2"}},
			"M3": {"kind": "motor", "at": Vector2(20, 70), "by": "plug", "screws": 2, "look": "motor", "nets": {"+": "5V", "-": "PUMP"}},
			"LCD": {"kind": "lcd1602", "at": Vector2(130, 80), "by": "plug", "screws": 2, "nets": {"VCC": "5V", "GND": "GND"}},
			"S1": {"kind": "button", "at": Vector2(168, -8), "by": "solder", "nets": {"A1": "12V", "B1": "SENSE"}},
			"S2": {"kind": "button", "at": Vector2(140, -8), "by": "solder", "nets": {"A1": "5V", "B1": "KEY2"}},
			"S3": {"kind": "button", "at": Vector2(112, -8), "by": "solder", "nets": {"A1": "5V", "B1": "KEY3"}},
			"C1": {"kind": "capacitor", "value": 1e-3, "at": Vector2(45, -100), "by": "solder", "nets": {"1": "MAIN", "2": "GND"}},
			"U1": {"kind": "buck", "at": Vector2(85, -96), "by": "solder", "input": 5.0, "nets": {"IN+": "MAIN", "IN-": "GND", "OUT+": "5V", "OUT-": "GND"}},
			"C2": {"kind": "capacitor", "value": 4.7e-4, "at": Vector2(125, -100), "by": "solder", "nets": {"1": "5V", "2": "GND"}},
			"R1": {"kind": "resistor", "value": 330.0, "at": Vector2(160, -100), "by": "solder", "nets": {"1": "5V", "2": "LAMP"}},
			"D1": {"kind": "led", "color": "green", "at": Vector2(178, -84), "by": "solder", "nets": {"A": "LAMP", "K": "GND"}},
			"Q1": {"kind": "mosfet", "at": Vector2(40, -60), "by": "solder", "nets": {"G": "RUN", "D": "PUMP", "S": "GND"}},
			"R2": {"kind": "resistor", "value": 10000.0, "at": Vector2(40, -36), "by": "solder", "nets": {"1": "5V", "2": "RUN"}},
			"LS1": {"kind": "buzzer", "at": Vector2(70, -14), "by": "solder", "nets": {"+": "5V", "-": "TONE"}},
			"CPU": {"kind": "brain", "at": Vector2(112, -54), "by": "fixed", "nets": {}},
			"S4": {"kind": "switch", "at": Vector2(165, -45), "by": "solder", "nets": {"C": "5V", "3": "PAPER"}},
		},
		"fixed": [["SENSE", "GND", 1e5], ["5V", "GND", 60.0], ["MAIN", "A1", 22.0], ["A2", "GND", 0.1], ["MAIN", "B1", 22.0], ["B2", "GND", 0.1], ["TONE", "GND", 1000.0], ["KEY2", "GND", 1e4], ["KEY3", "GND", 1e4], ["PAPER", "GND", 1e4], ["RUN", "GND", 1e6]],
		"signs": [
			{"lit": "D1", "yes": "The green light is on.", "no": "The green light stays dark."},
			{"on": "LCD", "must": true, "yes": "The display says READY.", "no": "The display stays dark."},
			{"net": "A1", "from": 0.05, "to": 3.0, "must": true, "yes": "The paper feed moves.", "no": "The paper feed doesn't move."},
			{"net": "B1", "from": 0.05, "to": 3.0, "must": true, "yes": "The carriage runs left and right.", "no": "The carriage stands still."},
			{"turns": "M3", "must": true, "yes": "The ink pump purrs.", "no": "The ink pump is silent, and it stops with an error."},
		],
		"culprits": [["C1", "short"], ["U1", "dead"], ["M3", "stuck"], ["M1", "dead"], ["Q1", "dead"], ["LCD", "dead"], ["PS1", "loose"], ["C2", "short"], ["M2", "loose"], ["S1", "dead"], ["PS1", "dead"]],
	},
	"pc": {
		"name": "Grubb OfficeBox", "what": "desktop computer", "size": Vector3(360, 112, 380), "mass": 7.5, "years": [6, 17], "worth": 85.0,
		"shell": Color(0.22, 0.23, 0.25), "board": [Rect2(-165, -70, 220, 230)], "green": Color(0.05, 0.25, 0.42), "button": "S1", "latch": ["12V", "MAIN"],
		"screws": [Vector2(-165, -178), Vector2(165, -178), Vector2(-165, 170), Vector2(165, 170)],
		"about": "Stood under a desk for years. Fan, supply, memory and a drive, a free place for a graphics card, and a board with parts large enough to solder.",
		"bits": {
			"PS1": {"kind": "supply", "value": 3.0, "at": Vector2(110, -110), "by": "plug", "screws": 4, "nets": {"+": "12V", "-": "GND"}},
			"M1": {"kind": "motor", "at": Vector2(-20, -128), "by": "plug", "screws": 4, "look": "fan", "nets": {"+": "5V", "-": "FAN"}},
			"GPU": {"kind": "gpu", "value": 10.0, "at": Vector2(-35, 88), "by": "clip", "spare": true, "nets": {"12V": "MAIN", "GND": "GND"}},
			"HDD": {"kind": "disk", "at": Vector2(115, 100), "by": "plug", "screws": 4, "nets": {}},
			"RAM": {"kind": "memory", "at": Vector2(12, 20), "turn": 90, "by": "clip", "nets": {}},
			"CPU": {"kind": "cpu", "value": 2.0, "at": Vector2(-65, 20), "by": "clip", "nets": {}},
			"C1": {"kind": "capacitor", "value": 1e-3, "at": Vector2(-145, -50), "by": "solder", "nets": {"1": "MAIN", "2": "GND"}},
			"U1": {"kind": "buck", "at": Vector2(-105, -48), "by": "solder", "input": 5.0, "nets": {"IN+": "MAIN", "IN-": "GND", "OUT+": "5V", "OUT-": "GND"}},
			"C2": {"kind": "capacitor", "value": 1e-3, "at": Vector2(-65, -50), "by": "solder", "nets": {"1": "5V", "2": "GND"}},
			"C3": {"kind": "capacitor", "value": 1e-3, "at": Vector2(-50, -50), "by": "solder", "nets": {"1": "5V", "2": "GND"}},
			"U2": {"kind": "ld1117", "at": Vector2(-25, -50), "by": "solder", "nets": {"IN": "5V", "GND": "GND", "OUT": "3V3"}},
			"C4": {"kind": "capacitor", "value": 4.7e-4, "at": Vector2(5, -50), "by": "solder", "nets": {"1": "3V3", "2": "GND"}},
			"Q1": {"kind": "mosfet", "at": Vector2(35, -50), "by": "solder", "nets": {"G": "RUN", "D": "FAN", "S": "GND"}},
			"R1": {"kind": "resistor", "value": 10000.0, "at": Vector2(38, -28), "by": "solder", "nets": {"1": "5V", "2": "RUN"}},
			"LS1": {"kind": "buzzer", "at": Vector2(-140, 95), "by": "solder", "nets": {"+": "5V", "-": "TONE"}},
			"R2": {"kind": "resistor", "value": 330.0, "at": Vector2(-100, 140), "by": "solder", "nets": {"1": "5V", "2": "LAMP"}},
			"D1": {"kind": "led", "color": "green", "at": Vector2(-75, 145), "by": "solder", "nets": {"A": "LAMP", "K": "GND"}},
			"S1": {"kind": "button", "at": Vector2(-45, 140), "by": "solder", "nets": {"A1": "12V", "B1": "SENSE"}},
			"S2": {"kind": "button", "at": Vector2(-20, 140), "by": "solder", "nets": {"A1": "3V3", "B1": "RESET"}},
		},
		"fixed": [["SENSE", "GND", 1e5], ["3V3", "GND", 47.0], ["TONE", "GND", 1000.0], ["RESET", "GND", 1e4], ["RUN", "GND", 1e6]],
		"signs": [
			{"lit": "D1", "yes": "The power light is on.", "no": "The power light stays dark."},
			{"net": "MAIN", "from": 10.5, "to": 14.0, "must": true, "yes": "", "no": "It starts, and goes off again at once. Something draws more than its supply can give."},
			{"turns": "M1", "must": true, "yes": "The fan turns.", "no": "The fan stands still. It gets hot and switches itself off."},
			{"net": "3V3", "from": 3.0, "to": 3.6, "must": true, "yes": "It beeps once.", "no": "It never gets as far as its beep."},
			{"there": "CPU", "must": true, "yes": "", "no": "Its processor is missing."},
			{"there": "RAM", "must": true, "yes": "", "no": "It beeps three times: no memory."},
			{"there": "HDD", "must": true, "yes": "It starts from its drive.", "no": "It says: no drive found."},
		],
		"culprits": [["C2", "short"], ["U1", "dead"], ["U2", "dead"], ["C4", "short"], ["M1", "stuck"], ["Q1", "dead"], ["PS1", "loose"], ["C1", "short"], ["S1", "dead"], ["PS1", "dead"], ["HDD", "loose"]],
	},
	"laptop": {
		"name": "Norvik Slate 14", "what": "laptop", "size": Vector3(338, 27, 236), "mass": 2.1, "years": [5, 14], "worth": 130.0, "flip": true,
		"shell": Color(0.17, 0.19, 0.22), "board": [Rect2(-160, -108, 250, 104)], "green": Color(0.04, 0.27, 0.20), "button": "S1", "latch": ["BAT", "MAIN"],
		"screws": [Vector2(-160, -109), Vector2(160, -109), Vector2(-160, 109), Vector2(160, 109), Vector2(0, -109), Vector2(0, 109)],
		"about": "Three lithium cells, a fan, a screen and a drive, around a board whose parts can still be soldered. Mended, it is a computer like your own.",
		"bits": {
			"B1": {"kind": "lipo", "value": 2200.0, "at": Vector2(-101, 78), "by": "plug", "screws": 1, "nets": {"+": "CELL1", "-": "GND"}},
			"B2": {"kind": "lipo", "value": 2200.0, "at": Vector2(-37, 78), "by": "plug", "screws": 1, "nets": {"+": "CELL2", "-": "CELL1"}},
			"B3": {"kind": "lipo", "value": 2200.0, "at": Vector2(27, 78), "by": "plug", "screws": 1, "nets": {"+": "BAT", "-": "CELL2"}},
			"HDD": {"kind": "disk", "at": Vector2(118, 62), "turn": 90, "by": "plug", "screws": 2, "nets": {}},
			"M1": {"kind": "motor", "at": Vector2(126, -56), "by": "plug", "screws": 3, "look": "blower", "nets": {"+": "5V", "-": "FAN"}},
			"RAM": {"kind": "memory", "at": Vector2(-20, -28), "by": "clip", "nets": {}},
			"CPU": {"kind": "brain", "at": Vector2(52, -52), "by": "fixed", "nets": {}},
			"SCR": {"kind": "screen", "at": Vector2(-70, 24), "by": "plug", "look": "ribbon", "nets": {"VCC": "5V", "GND": "GND"}},
			"S1": {"kind": "button", "at": Vector2(-148, -92), "by": "solder", "nets": {"A1": "BAT", "B1": "SENSE"}},
			"C1": {"kind": "capacitor", "value": 4.7e-4, "at": Vector2(-125, -84), "by": "solder", "nets": {"1": "MAIN", "2": "GND"}},
			"U1": {"kind": "buck", "at": Vector2(-92, -84), "by": "solder", "input": 5.0, "nets": {"IN+": "MAIN", "IN-": "GND", "OUT+": "5V", "OUT-": "GND"}},
			"C2": {"kind": "capacitor", "value": 4.7e-4, "at": Vector2(-60, -84), "by": "solder", "nets": {"1": "5V", "2": "GND"}},
			"U2": {"kind": "ld1117", "at": Vector2(-36, -80), "by": "solder", "lay": true, "nets": {"IN": "5V", "GND": "GND", "OUT": "3V3"}},
			"C3": {"kind": "capacitor", "value": 1e-4, "at": Vector2(-10, -84), "by": "solder", "nets": {"1": "3V3", "2": "GND"}},
			"Q1": {"kind": "mosfet", "at": Vector2(76, -88), "by": "solder", "lay": true, "nets": {"G": "RUN", "D": "FAN", "S": "GND"}},
			"R1": {"kind": "resistor", "value": 10000.0, "at": Vector2(52, -96), "by": "solder", "nets": {"1": "5V", "2": "RUN"}},
			"R2": {"kind": "resistor", "value": 330.0, "at": Vector2(-140, -50), "by": "solder", "nets": {"1": "5V", "2": "LAMP"}},
			"D1": {"kind": "led", "color": "white", "at": Vector2(-150, -32), "by": "solder", "nets": {"A": "LAMP", "K": "GND"}},
			"LS1": {"kind": "buzzer", "at": Vector2(-116, -36), "by": "solder", "nets": {"+": "5V", "-": "TONE"}},
		},
		"fixed": [["SENSE", "GND", 1e5], ["3V3", "GND", 33.0], ["TONE", "GND", 1000.0], ["RUN", "GND", 1e6]],
		"signs": [
			{"lit": "D1", "yes": "The power light is on.", "no": "The power light stays dark."},
			{"turns": "M1", "must": true, "yes": "The fan blows.", "no": "The fan stands still. It gets hot and switches itself off."},
			{"net": "3V3", "from": 3.0, "to": 3.6, "must": true, "yes": "It plays its start-up sound.", "no": "The processor never starts."},
			{"there": "SCR", "must": true, "yes": "There is a picture.", "no": "The screen stays black."},
			{"there": "RAM", "must": true, "yes": "", "no": "It beeps three times: no memory."},
			{"there": "HDD", "must": true, "yes": "It starts from its drive.", "no": "It says: no drive found."},
		],
		"culprits": [["B2", "dead"], ["C2", "short"], ["U1", "dead"], ["U2", "dead"], ["M1", "stuck"], ["C1", "short"], ["Q1", "dead"], ["S1", "dead"], ["B1", "dead"], ["C3", "short"], ["SCR", "loose"], ["M1", "loose"]],
	},
}

## What comes out of them that no circuit of the player's has a use for, but another appliance has.
const PIECES := {
	"supply": {"name": "Mains power supply, 12 V", "about": "Sealed, and better left so: its large capacitor bites long after it was unplugged. What comes out at the plug is a harmless 12 V. More amps feed a stronger graphics card.", "worth": 9.0, "worths": {3.0: 9.0, 5.0: 18.0, 10.0: 38.0}, "says": "%.0f A"},
	"disk": {"name": "Hard drive", "about": "Spinning rust with somebody's holiday pictures on it.", "worth": 8.0},
	"memory": {"name": "Memory module", "about": "A strip of memory. It either works or it doesn't, and nearly always does.", "worth": 7.0},
	"cpu": {"name": "Processor with cooler", "about": "The heart of a desktop computer, under a lump of aluminium. Four cores compile a sketch a little faster than two, and one with six or more does it while you pause.", "worth": 9.0, "worths": {2.0: 9.0, 4.0: 22.0, 6.0: 40.0, 8.0: 70.0}, "says": "%.0f cores"},
	"gpu": {"name": "Graphics card", "about": "Made for games, and good at mining coins. It is hungry: the strongest ones want a supply of 10 A.", "worth": 25.0, "worths": {10.0: 25.0, 30.0: 70.0, 80.0: 190.0}, "says": "%.0f MH/s"},
	"screen": {"name": "14 inch laptop screen", "about": "A screen without a computer. Another laptop of the same size takes it.", "worth": 22.0},
	"toy_remote": {"name": "Remote control of a toy", "about": "Forwards, back, left and right. It moves the receiver board of a toy like its own, wherever that board sits by then.", "worth": 5.0},
	"tuner": {"name": "Tuner", "about": "A little tin box full of coils that nobody dares to touch."},
	"brain": {"name": "Main chip", "about": "Hundreds of pins, soldered by a machine. That one stays where it is."},
}


# ---- making one

## A thing that has lived for `age` years. `how` is "works", "dead" (one part has given up) or "wreck"
## (it got wet, and many have).
static func make(model: String, age: int, how: String, rng: RandomNumberGenerator) -> Dictionary:
	var spec: Dictionary = MODELS[model]
	var g := {"model": model, "age": age, "lid": true, "screws": range(spec.screws.size()).map(func(_i): return 1), "bits": {}}
	for ref in spec.bits:
		var b: Dictionary = spec.bits[ref]
		g.bits[ref] = {"in": true, "loose": false, "screws": range(b.get("screws", 0)).map(func(_i): return 1), "age": age}
		g.bits[ref].merge(Wear.roll(b.kind, age, rng, 3.5 if how == "wreck" else 1.0) if b.by != "fixed" and not b.kind in ["memory", "cpu", "toy_remote"] else {"fault": "", "amount": 0.0})
		if b.kind == "lipo":
			g.bits[ref].charge = snappedf(rng.randf_range(0.35, 0.95), 0.01)
		elif b.kind == "batt9v":
			g.bits[ref].charge = snappedf(rng.randf_range(0.5, 0.95), 0.01)
		elif b.kind == "cpu":
			g.bits[ref].value = [2.0, 2.0, 4.0, 4.0, 6.0][rng.randi_range(0, 2) + (0 if age > 11 else 1 if age > 8 else 2)]
		if b.get("spare", false):
			g.bits[ref].in = age < 12 and rng.randf() < 0.3
	# What must not be broken by chance, or a dead one has two riddles in it and a working one doesn't work.
	if how != "wreck":
		for c in spec.culprits:
			if g.bits[c[0]].fault != "weak":
				g.bits[c[0]].merge({"fault": "", "amount": 0.0}, true)
		if not power(g).runs:
			for ref in g.bits:
				g.bits[ref].merge({"fault": "", "amount": 0.0}, true)
	if how != "works":
		for i in 1 if how == "dead" else rng.randi_range(2, 4):
			var c: Array = spec.culprits[rng.randi() % spec.culprits.size()]
			give_fault(g, c[0], c[1])
	return g


static func give_fault(g: Dictionary, ref: String, fault: String) -> void:
	if fault == "loose":
		g.bits[ref].loose = true
	else:
		g.bits[ref].merge({"fault": fault, "amount": 1.0}, true)


## Reads one from a save file: numbers come back as floats, and a later version may have moved things.
static func read(g: Dictionary) -> Dictionary:
	var spec: Dictionary = MODELS[g.model]
	g.age = int(g.age)
	g.screws = g.screws.map(func(s): return int(s))
	g.screws.resize(spec.screws.size())
	g.screws = g.screws.map(func(s): return s if s != null else 0)
	for ref in g.bits.keys():
		if not spec.bits.has(ref):
			g.bits.erase(ref)
	for ref in spec.bits:
		if g.bits.has(ref) and g.bits[ref].has("new"):
			g.bits[ref].erase("new")
		if not g.bits.has(ref):
			g.bits[ref] = {"in": spec.bits[ref].by == "fixed", "loose": false, "screws": [], "age": g.age, "fault": "", "amount": 0.0}
		g.bits[ref].screws = g.bits[ref].screws.slice(0, spec.bits[ref].get("screws", 0)).map(func(s): return int(s))
	return g


## With a capital letter in front.
static func sentence(t: String) -> String:
	return t.left(1).to_upper() + t.substr(1)


static func title(g: Dictionary) -> String:
	return MODELS[g.model].name


## The part or piece that a bit is, as the crate of used parts keeps it.
static func item(g: Dictionary, ref: String) -> Dictionary:
	var b: Dictionary = MODELS[g.model].bits[ref]
	var s: Dictionary = g.bits[ref]
	var out := {"kind": b.kind, "from": s.get("from", title(g)), "age": int(s.age), "fault": s.fault, "amount": s.amount, "said": s.get("said", "")}
	for k in ["value", "color"]:
		if b.has(k):
			out[k] = s.get(k, b[k])
	if s.has("charge"):
		out.charge = s.charge
	return out


## What it is called: "C1, capacitor 470 uF".
static func bit_title(g: Dictionary, ref: String) -> String:
	var b: Dictionary = MODELS[g.model].bits[ref]
	var name_: String = {"fan": "Fan", "blower": "Fan", "speaker": "Loudspeaker", "motor": "DC motor"}.get(b.get("look", ""), "")
	return "%s, %s" % [ref, name_ if name_ else UsedBox.title(item(g, ref))]


## What still holds a bit in its place, in the order it has to go: "under", "screws", "plug", "clip",
## "solder", or "" when it stays for good.
static func held_by(g: Dictionary, ref: String) -> String:
	var b: Dictionary = MODELS[g.model].bits[ref]
	if b.by == "fixed":
		return ""
	if on_top(g, ref):
		return "under"
	return "screws" if 1 in g.bits[ref].screws else b.by


## The bits that lie over this one.
static func on_top(g: Dictionary, ref: String) -> Array:
	return MODELS[g.model].bits[ref].get("under", []).filter(func(r): return g.bits[r].in)


# ---- the circuit in it

## The nets of a model, each with the number of its hole for Trial. GND comes first.
static func nets(model: String) -> Dictionary:
	var spec: Dictionary = MODELS[model]
	var out := {"GND": BoardSim.COPPER}
	var all := []
	for ref in spec.bits:
		all.append_array(spec.bits[ref].nets.values())
	for f in spec.fixed:
		all.append_array(f.slice(0, 2))
	for n in all + spec.get("latch", []):
		if not out.has(n):
			out[n] = BoardSim.COPPER + out.size()
	return out


## Its circuit as Trial takes it. `on`: its switch is on, and the power button held. `latched`: it has
## noticed the button. `fed`: its batteries and its supply give power.
static func circuit(g: Dictionary, on: bool, latched: bool, fed := true) -> Dictionary:
	var spec: Dictionary = MODELS[g.model]
	var at := nets(g.model)
	var parts := []
	for ref in spec.bits:
		var b: Dictionary = spec.bits[ref]
		var s: Dictionary = g.bits[ref]
		if not s.in or b.nets.is_empty():
			continue
		var pins := {}
		for p in b.nets:
			if not s.loose:
				pins[p] = at[b.nets[p]]
		var input: float = b.get("input", 0.0)
		if spec.get("switch", "") == ref or spec.get("button", "") == ref:
			input = 1.0 if on else 0.0
		var part := {"id": number(g.model, ref), "kind": b.kind, "value": s.get("value", b.get("value", 0.0)), "color": s.get("color", b.get("color", "")), "pins": pins, "input": [input, 0, 0],
			"worn": {"fault": s.fault, "amount": s.amount}}
		match b.kind:
			"supply":
				part.merge({"kind": "psu", "input": [1.0 if fed else 0.0, 12.0, part.value]}, true)
			"gpu":
				part.merge({"kind": "resistor", "value": 12.0 / card_amps(part.value), "pins": {"1": pins["12V"], "2": pins.GND} if pins else {}}, true)
			"screen":
				part.merge({"kind": "resistor", "value": 60.0, "pins": {"1": pins.VCC, "2": pins.GND} if pins else {}}, true)
			"toy_rx":  # somebody presses forwards on its remote, if that is still there
				part.input = [0, 1.0 if on else 0.0, 1.0 if on and g.bits.get("RC", {}).get("in", false) else 0.0]
			"lipo", "batt9v":
				part.merge({"input": [1.0 if fed else 0.0, 0, 0], "charge": s.get("charge", 1.0)}, true)
		parts.append(part)
	for i in spec.fixed.size():
		var f: Array = spec.fixed[i]
		parts.append({"id": 500 + i, "kind": "resistor", "value": f[2], "pins": {"1": at[f[0]], "2": at[f[1]]}})
	if latched and spec.has("latch"):
		parts.append({"id": 499, "kind": "resistor", "value": 0.05, "pins": {"1": at[spec.latch[0]], "2": at[spec.latch[1]]}})
	return {"parts": parts, "wires": []}


static func number(model: String, ref: String) -> int:
	return MODELS[model].bits.keys().find(ref) + 1


## Switches it on and looks what happens. Returns "runs", "says" (what one sees and hears, in words),
## "volts" of every net, "looks" of every part by its name, and "on": whether it noticed its button.
## `pressed`: the button is still held down.
static func power(g: Dictionary, pressed := false) -> Dictionary:
	var spec: Dictionary = MODELS[g.model]
	var at := nets(g.model)
	var holes := PackedInt32Array(at.values())
	var latched := false
	if spec.has("latch"):
		var first := Trial.run(JSON.stringify(circuit(g, true, false)), 80, holes)
		latched = first.volts[at.keys().find("SENSE")] > 2.0
	var got := Trial.run(JSON.stringify(circuit(g, pressed or not spec.has("latch"), latched)), 900, holes)
	var out := {"volts": {}, "looks": {}, "says": [], "runs": true, "on": latched or not spec.has("latch")}
	for i in at.size():
		out.volts[at.keys()[i]] = got.volts[i]
	for ref in spec.bits:
		if got.parts.has(number(g.model, ref)):
			out.looks[ref] = got.parts[number(g.model, ref)]
	var good := false
	for s in spec.signs:
		var ok := _holds(g, out, s)
		good = good or ok
		out.says.append(s.yes if ok else s.no)
		if not ok and s.get("must", false):
			out.runs = false
			break  # it doesn't get any further
	out.says = out.says.filter(func(t): return t != "") if good else ["Nothing happens at all."]
	return out


static func _holds(g: Dictionary, now: Dictionary, s: Dictionary) -> bool:
	var look := func(ref: String) -> Dictionary: return now.looks.get(ref, {"level": 0.0, "amps": 0.0, "powered": false})
	if s.has("lit"):
		return look.call(s.lit).level > 0.12
	if s.has("turns"):
		return absf(look.call(s.turns).level) > (0.7 if MODELS[g.model].bits[s.turns].kind == "gearmotor" else 30.0)
	if s.has("on"):
		return look.call(s.on).powered
	if s.has("amps"):
		return absf(look.call(s.amps).amps) > s.from
	if s.has("net"):
		return now.volts[s.net] >= s.from and now.volts[s.net] <= s.to
	if s.has("farads"):
		var b: Dictionary = g.bits[s.farads]
		var size: float = b.get("value", MODELS[g.model].bits[s.farads].value)
		return b.in and not b.loose and b.fault in ["", "weak"] and size * (1.0 - b.amount) >= s.from
	var there: Dictionary = g.bits[s.there]
	if not there.in or there.loose or there.fault != "":
		return false
	return not MODELS[g.model].bits[s.there].nets.has("VCC") or now.volts[MODELS[g.model].bits[s.there].nets.VCC] > 4.0


## What a graphics card draws at 12 V, by its megahashes a second.
static func card_amps(hash: float) -> float:
	return 0.0 if hash <= 0.0 else 0.8 + hash * 0.09


## What a used piece goes for.
static func piece_worth(i: Dictionary) -> float:
	var p: Dictionary = PIECES[i.kind]
	return p.get("worths", {}).get(i.get("value", 0.0), p.get("worth", 0.0))


## What the parts and pieces still in it would cost new, for the price of a wreck.
static func parts_worth(g: Dictionary) -> float:
	var sum := 0.0
	for ref in g.bits:
		var kind: String = MODELS[g.model].bits[ref].kind
		if g.bits[ref].in and g.bits[ref].fault == "":
			sum += piece_worth(item(g, ref)) if PIECES.has(kind) else Goods.price(kind) / Goods.pack(kind)
	return sum
