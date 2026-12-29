class_name Repair
## Mending an old appliance: what fits into an empty place, and what the multimeter says inside.

## How much a part may differ from the one that was there: [least, most] times its value.
const ROOM := {"resistor": [0.7, 1.5], "capacitor": [0.45, 5.0], "pot": [0.3, 3.0], "lipo": [0.1, 1.0]}


## Whether a part or piece can stand in for the one that belongs there.
static func fits(model: String, ref: String, item: Dictionary) -> bool:
	var b: Dictionary = Gadgets.MODELS[model].bits[ref]
	if item.kind != b.kind:
		return false
	if not ROOM.has(b.kind):
		return true
	var part: float = item.get("value", b.value) / b.value
	return part > ROOM[b.kind][0] - 0.01 and part < ROOM[b.kind][1] + 0.01


## The values of a new part from the drawers that go there, the one that fits best first. A part
## without values is [0].
static func new_values(model: String, ref: String) -> Array:
	var b: Dictionary = Gadgets.MODELS[model].bits[ref]
	if Gadgets.PIECES.has(b.kind):
		return []
	if Parts.INFO[b.kind].has("values"):
		var some: Array = Parts.INFO[b.kind].values.filter(func(v): return fits(model, ref, {"kind": b.kind, "value": v}))
		some.sort_custom(func(x, y): return absf(log(x / b.value)) < absf(log(y / b.value)))
		return some
	return [500.0 if b.kind == "lipo" else b.get("value", 0.0)]


## What goes into an empty place: the used part that is picked, or a new one from the drawers, or
## another used one that nobody has called bad. {} when there is nothing.
static func choose(model: String, ref: String, picked: Dictionary, bank: Bank) -> Dictionary:
	if picked and fits(model, ref, picked):
		return picked
	var b: Dictionary = Gadgets.MODELS[model].bits[ref]
	var values := new_values(model, ref)
	if values and bank.has(b.kind):
		var item := {"kind": b.kind, "new": true, "from": "", "age": 0, "fault": "", "amount": 0.0, "said": ""}
		if b.has("value"):
			item.value = values[0]
		if b.has("color"):
			item.color = b.color
		if b.kind in ["lipo", "batt9v"]:
			item.charge = 1.0
		return item
	var all := UsedBox.here.items.filter(func(i): return i.said != "bad" and fits(model, ref, i))
	all.sort_custom(func(x, y): return x.said > y.said)
	return all[0] if all else {}


## Puts a part where a bit was taken out. Its screws come with it.
static func put_in(g: Dictionary, ref: String, item: Dictionary) -> void:
	var b: Dictionary = Gadgets.MODELS[g.model].bits[ref]
	var s := {"in": true, "loose": false, "screws": range(b.get("screws", 0)).map(func(_i): return 1)}
	for k in ["from", "age", "fault", "amount", "said", "value", "color", "charge"]:
		if item.has(k):
			s[k] = item[k]
	g.bits[ref] = s


# ---- the multimeter inside

## What one can expect at a part that is in order, switched on and switched off.
const EXPECT := {
	"lipo": ["A good cell has 3 to 4.2 V more on + than on -.", ""],
	"batt9v": ["A good one has 7 V or more on +.", ""],
	"supply": ["A good one has 12 V on +.", ""],
	"capacitor": ["The + side has the volts of its line. Next to nothing means a short, or that nothing gets here.", "Near 0 ohm on + is a short: this one, or another part on the same line."],
	"resistor": ["Volts on one end only: they stop here, or the rest of the way is broken.", ""],
	"pot": ["The middle has part of what the top has.", ""],
	"switch": ["Closed, it has the same volts on both sides.", ""],
	"button": ["Pressed, it has the same volts on both sides.", ""],
	"lm7805": ["7 V or more go in, and 5 V come out.", "Near 0 ohm on OUT is a short behind it."],
	"ld1117": ["5 V go in, and 3.3 V come out.", "Near 0 ohm on OUT is a short behind it."],
	"buck": ["More than 6 V go in, and 5 V come out.", "Near 0 ohm on OUT+ is a short behind it."],
	"motor": ["With 2 V or more between its pins, a good one turns.", ""],
	"gearmotor": ["With 2 V or more between its pins, a good one turns.", ""],
	"toy_rx": ["It gets the volts of the battery on VCC. With the remote pressed, L+ and R+ have nearly as much.", ""],
	"nema17": ["A little current goes through each coil, so both ends have some volts.", ""],
	"npn": ["With 0.7 V on the base, the collector goes down to almost nothing.", ""],
	"mosfet": ["With a few volts on the gate, the drain goes down to almost nothing.", ""],
	"diode": ["The volts on the ring are never much lower than on the other side.", ""],
	"led": ["Lit, it has about 2 V on its long leg, or 3 V if it is white.", ""],
	"buzzer": ["With volts between its pins, a good one makes a sound.", ""],
	"lcd1602": ["If VCC has 5 V and it stays dark, it is the display.", ""],
	"tft": ["If VCC has more than 3 V and it stays dark, it is the display.", ""],
	"gpu": ["It has 12 V. If that is much lower, the supply is too weak for it.", ""],
	"screen": ["If VCC has 5 V and it stays dark, it is the screen.", ""],
}


static func expect(kind: String, on: bool) -> String:
	return EXPECT.get(kind, ["", ""])[0 if on else 1]


## What it shows on each pin of a bit, with the black probe on ground: [[pin, reading], ...]. With
## the power on it reads volts, without it ohms.
static func measure(g: Dictionary, ref: String, on: bool) -> Array:
	var b: Dictionary = Gadgets.MODELS[g.model].bits[ref]
	var at := Gadgets.nets(g.model)
	var out := []
	if b.nets.is_empty() or not g.bits[ref].in or g.bits[ref].loose:
		return out
	var now := Gadgets.power(g, b.kind == "button") if on else {}
	var bare := JSON.stringify(Gadgets.circuit(g, false, false, false)) if not on else ""
	for p in b.nets:
		var net: String = b.nets[p]
		var v: float = now.volts[net] if on else 0.0 if net == "GND" else Trial.read(bare, "ohms", at[net], at.GND)
		out.append([pin_name(b.kind, p), Wear.say(v, "volts" if on else "ohms"), net])
	return out


static func pin_name(kind: String, pin: String) -> String:
	return {"button:A1": "one side", "button:B1": "other side", "switch:C": "in", "switch:3": "out", "npn:B": "base", "npn:C": "collector", "npn:E": "emitter",
		"mosfet:G": "gate", "mosfet:D": "drain", "mosfet:S": "source", "led:A": "long leg", "led:K": "short leg", "diode:A": "in", "diode:K": "ring", "pot:3": "top", "pot:W": "middle", "pot:1": "bottom",
		"resistor:1": "one end", "resistor:2": "other end"}.get("%s:%s" % [kind, pin], "+" if pin == "1" and kind == "capacitor" else "-" if pin == "2" and kind == "capacitor" else pin)


## What it is worth to somebody who wants to use it, or to somebody who wants its parts.
static func worth(g: Dictionary) -> float:
	var full: float = Gadgets.MODELS[g.model].worth
	if g.lid and Gadgets.power(g).runs:
		return full
	return minf(Gadgets.parts_worth(g) * 0.35, full * 0.36)
