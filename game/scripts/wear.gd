class_name Wear
## What years do to a part, and how to find out with a multimeter. A used part is the same kind of
## part as a new one; it only brings a fault along, or none. The simulator knows the same words:
## "dead" leads nowhere inside, "short" touches inside, "weak" does less than it did, "stuck" is a
## motor that can't turn or a button that stays pressed.

## What can go wrong, each as often as it is listed. Kinds that aren't here can only be dead.
const FAULTS := {
	"motor": ["weak", "weak", "weak", "stuck", "stuck", "dead"],
	"gearmotor": ["weak", "weak", "weak", "stuck", "dead"],
	"led": ["weak", "weak", "dead"],
	"capacitor": ["weak", "weak", "weak", "weak", "short"],
	"resistor": ["weak", "dead"],
	"lipo": ["weak", "weak", "weak", "dead"],
	"batt9v": ["weak", "dead"],
	"button": ["dead", "dead", "stuck"],
	"npn": ["dead", "short"],
	"mosfet": ["dead", "short"],
	"diode": ["dead", "short"],
}
## How much more or less than others a kind suffers from its years.
const PRONE := {"lipo": 2.4, "batt9v": 2.0, "capacitor": 1.6, "motor": 1.3, "gearmotor": 1.3, "button": 1.0, "led": 0.5, "resistor": 0.15, "diode": 0.3}
## Between which pins a loose part gets measured. The others have a VCC and a GND.
const PINS := {
	"resistor": ["1", "2"], "capacitor": ["1", "2"], "led": ["A", "K"], "diode": ["A", "K"], "motor": ["+", "-"], "gearmotor": ["+", "-"], "buzzer": ["+", "-"],
	"lipo": ["+", "-"], "batt9v": ["+", "-"], "button": ["A1", "B1"], "switch": ["C", "3"], "pot": ["1", "3"], "npn": ["B", "E"], "mosfet": ["S", "D"],
	"nema17": ["A+", "A-"], "toy_rx": ["VCC", "GND"], "lm7805": ["IN", "GND"], "ld1117": ["IN", "GND"], "buck": ["IN+", "IN-"], "thermistor": ["1", "2"], "ldr": ["1", "2"],
}


## What `years` have done to a part, as {fault, amount}. `rough` is 1 for a normal life, and more for
## something that stood in the rain.
static func roll(kind: String, years: float, rng: RandomNumberGenerator, rough := 1.0) -> Dictionary:
	var chance := clampf((0.02 + years * 0.011) * PRONE.get(kind, 0.6) * rough, 0.0, 0.85)
	if rng.randf() > chance:
		return {"fault": "", "amount": 0.0}
	var all: Array = FAULTS.get(kind, ["dead"])
	return with(all[rng.randi() % all.size()], rng)


static func with(fault: String, rng: RandomNumberGenerator) -> Dictionary:
	return {"fault": fault, "amount": snappedf(rng.randf_range(0.45, 0.88), 0.01) if fault == "weak" else 1.0}


## A loose part for Trial, with each pin at a hole of its own. Returns its layout and its pins.
static func _loose(item: Dictionary, input: Array, more := []) -> Array:
	var pins := {}
	for p in _all_pins(item.kind):
		pins[p] = BoardSim.COPPER + pins.size()
	var part := {"id": 1, "kind": item.kind, "value": float(item.get("value", 0.0)), "color": item.get("color", ""), "pins": pins, "input": input,
		"worn": {"fault": item.get("fault", ""), "amount": item.get("amount", 0.0)}, "charge": item.get("charge", 1.0)}
	return [JSON.stringify({"parts": [part] + more.map(func(m): return m.call(pins)), "wires": []}), pins]


static func _all_pins(kind: String) -> Array:
	var info: Dictionary = Parts.INFO[kind]
	return info.leads if info.has("leads") else info.pins.map(func(p): return p[0])


static func read(item: Dictionary, dial: String, red: String, black: String, input := [0, 0, 0]) -> float:
	var l := _loose(item, input)
	return Trial.read(l[0], dial, l[1][red], l[1][black])


## Holds the multimeter to a loose part. Returns what it shows, as [what was done, what it shows, what
## a good one shows], in the order anyone would try it.
static func test(item: Dictionary) -> Array:
	var kind: String = item.kind
	if not Parts.INFO.has(kind):
		return []
	var at: Array = PINS.get(kind, ["VCC", "GND"])
	var ohms := func(input := [0, 0, 0]) -> String: return say(read(item, "ohms", at[0], at[1], input), "ohms")
	match kind:
		"resistor":
			return [["Ohms, end to end", ohms.call(), "close to %s" % Parts.value_text(kind, item.value)]]
		"thermistor":
			return [["Ohms, at room temperature", ohms.call(), "about 12 k"]]
		"ldr":
			return [["Ohms, in this light", ohms.call(), "a few k"]]
		"capacitor":
			return [["Ohms, end to end", ohms.call(), "OL, an open line"], ["Its size", say(read(item, "farads", "1", "2"), "farads"), "close to %s" % Parts.value_text(kind, item.value)]]
		"led":
			var v := read(item, "diode", "A", "K")
			var glow := "" if is_inf(v) else ", it glows faintly" if item.get("fault", "") == "weak" else ", it lights up"
			return [["Diode test, long leg on red", say(v, "diode") + glow, "about %s V, and it lights up" % ("3.0" if item.get("color", "") in ["white", "blue"] else "1.8")]]
		"diode":
			return [["Diode test, forwards", say(read(item, "diode", "A", "K"), "diode"), "about 0.6 V"], ["Backwards", say(read(item, "diode", "K", "A"), "diode"), "OL, nothing gets through"]]
		"npn":
			return [["Diode test, B to E", say(read(item, "diode", "B", "E"), "diode"), "about 0.7 V"], ["Ohms, C to E", say(read(item, "ohms", "C", "E"), "ohms"), "OL, it is switched off"]]
		"mosfet":
			return [["Diode test, S to D", say(read(item, "diode", "S", "D"), "diode"), "about 0.6 V"], ["Ohms, D to S", say(read(item, "ohms", "D", "S"), "ohms"), "OL, it is switched off"]]
		"motor":
			return [["Ohms, lead to lead", ohms.call(), "3 to 6 ohm"], ["Turned by hand", "won't budge" if item.get("fault", "") == "stuck" else "rough, it scrapes" if item.get("fault", "") == "weak" else "turns freely", "turns freely"]]
		"gearmotor":
			return [["Ohms, lead to lead", ohms.call(), "about 6 ohm"], ["Turned by its axle", "won't budge" if item.get("fault", "") == "stuck" else "stiff, and it scrapes" if item.get("fault", "") == "weak" else "turns with a soft whirr", "turns with a soft whirr"]]
		"nema17":
			return [["Ohms, one coil", ohms.call(), "1 to 3 ohm"], ["Ohms, other coil", say(read(item, "ohms", "B+", "B-"), "ohms"), "the same"]]
		"button":
			return [["Ohms, let go", ohms.call(), "OL, an open line"], ["Ohms, pressed", ohms.call([1, 0, 0]), "nearly 0 ohm"]]
		"switch":
			return [["Ohms, C to 3, slid left", ohms.call(), "OL, an open line"], ["Ohms, slid right", ohms.call([1, 0, 0]), "nearly 0 ohm"]]
		"pot":
			return [["Ohms, outer pins", ohms.call([0.5, 0, 0]), "close to %s" % Parts.value_text(kind, item.value)], ["Ohms, to the middle one", say(read(item, "ohms", "1", "W", [0.5, 0, 0]), "ohms"), "half of that, and it follows the knob"]]
		"lipo", "batt9v":
			return [["Volts, on its own", say(read(item, "volts", "+", "-", [1, 0, 0]), "volts"), "3.6 to 4.2 V" if kind == "lipo" else "8 to 9.2 V"],
				["Volts, with a 10 ohm resistor across it", say(_under_load(item), "volts"), "hardly less"]]
		"buzzer":
			return [["Ohms, + to -", ohms.call(), "1 to 2 k"]]
		"lm7805", "ld1117", "buck":
			return [["9 V in, volts out", say(_regulated(item), "volts"), "5.0 V" if kind != "ld1117" else "3.3 V"]]
		"lcd1602", "tft", "oled":
			return [["Ohms, VCC to GND", ohms.call(), "a few hundred ohm"]]
	return [["Ohms, %s to %s" % at, ohms.call(), "a number, not OL"]]


static func _under_load(item: Dictionary) -> float:
	var l := _loose(item, [1, 0, 0], [func(pins): return {"id": 2, "kind": "resistor", "value": 10.0, "pins": {"1": pins["+"], "2": pins["-"]}}])
	return Trial.read(l[0], "volts", l[1]["+"], l[1]["-"])


## What a regulator makes of 9 V.
static func _regulated(item: Dictionary) -> float:
	var pins: Array = ["IN+", "IN-", "OUT+", "OUT-"] if item.kind == "buck" else ["IN", "GND", "OUT", "GND"]
	var l := _loose(item, [5, 0, 0], [func(at): return {"id": 2, "kind": "psu", "pins": {"+": at[pins[0]], "-": at[pins[1]]}, "input": [1, 9, 0.5]}])
	return Trial.read(l[0], "volts", l[1][pins[2]], l[1][pins[3]])


## A reading as the meter's screen has it.
static func say(v: float, dial: String) -> String:
	if is_inf(v) or is_nan(v):
		return "OL"
	match dial:
		"volts", "diode":
			return "%.2f V" % (0.0 if absf(v) < 0.005 else v)
		"farads":
			return "%.0f pF" % (v * 1e12) if v < 0.9e-9 else "%.0f nF" % (v * 1e9) if v < 0.9e-6 else "%s uF" % String.num(v * 1e6, 1 if v < 1e-5 else 0)
	return "%.1f ohm" % v if v < 100.0 else "%.0f ohm" % v if v < 1000.0 else "%.2f k" % (v / 1e3) if v < 1e6 else "%.2f M" % (v / 1e6)
