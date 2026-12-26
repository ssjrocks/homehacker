class_name Rocketry
## What rockets are made of: bottles and tubes, liquids, motors, and the small things around them.
## A design is a dictionary: `stages` from the ground up, `pressure` from the pump, `nose_cone`,
## `chute`, and `clay`, the grams of modelling clay in the nose. A stage has a body, liquid, fill
## (litres) and nozzle, motor and delay, fins, fin_size, color, what is printed (see RocketPrints), and wait: the seconds until it lets go of the
## stage above.

## volume in litres, length and wide in metres, mass in kg, bar is what it holds, fin the size of the
## fins that suit it. tube is the widest motor that fits, in millimetres.
const BODIES := {
	"bottle_2": {
		"name": "2 l soda bottle", "short": "2 l", "volume": 2.0, "length": 0.34, "wide": 0.11, "mass": 0.048, "bar": 9.6, "fin": 1.0, "free": true,
		"about": "The classic. There is always an empty one in the recycling bin, so it costs nothing.",
	},
	"bottle_05": {
		"name": "0.5 l soda bottle", "short": "0.5 l", "volume": 0.5, "length": 0.23, "wide": 0.065, "mass": 0.024, "bar": 12.0, "fin": 0.7, "price": 2.0, "pack": 2,
		"about": "Small, light and strong: narrow bottles hold more pressure. Makes a good top stage.",
	},
	"bottle_1": {
		"name": "1 l water bottle", "short": "1 l", "volume": 1.0, "length": 0.27, "wide": 0.08, "mass": 0.026, "bar": 5.4, "fin": 0.8, "price": 1.5, "pack": 2,
		"about": "Very light, because it never had to hold any fizz. For the same reason it bursts early.",
	},
	"bottle_15": {
		"name": "1.5 l soda bottle", "short": "1.5 l", "volume": 1.5, "length": 0.32, "wide": 0.09, "mass": 0.040, "bar": 10.4, "fin": 0.9, "price": 2.0, "pack": 2,
		"about": "Slimmer than the 2 litre one, and a little stronger.",
	},
	"bottle_3": {
		"name": "3 l party bottle", "short": "3 l", "volume": 3.0, "length": 0.38, "wide": 0.125, "mass": 0.062, "bar": 8.0, "fin": 1.15, "price": 2.5, "pack": 1,
		"about": "Room for a lot of air. Wide bottles burst sooner, so keep an eye on the gauge.",
	},
	"bottle_long": {
		"name": "Two bottles spliced, 3.6 l", "short": "Spliced", "volume": 3.6, "length": 0.60, "wide": 0.11, "mass": 0.115, "bar": 8.4, "fin": 1.2, "price": 9.0, "pack": 1,
		"about": "Two 2 litre bottles glued into one long tank. A strong first stage for something heavy.",
	},
	"bottle_fibre": {
		"name": "2 l bottle in glass fibre", "short": "Glass fibre", "volume": 2.0, "length": 0.34, "wide": 0.113, "mass": 0.165, "bar": 20.0, "fin": 1.0, "price": 24.0, "pack": 1,
		"about": "Wrapped in glass fibre and resin, it holds twice the pressure. Heavy, and worth a lot of pumping.",
	},
	"tube_25": {
		"name": "Cardboard tube, 25 mm", "short": "25 mm", "volume": 0.0, "length": 0.30, "wide": 0.025, "mass": 0.022, "tube": 18, "fin": 0.45, "price": 8.0, "pack": 1, "level": 1,
		"about": "A light hobby rocket with a mount for motors of 18 mm: A8, B6 and C6. Too narrow for electronics.",
	},
	"tube_41": {
		"name": "Cardboard tube, 41 mm", "short": "41 mm", "volume": 0.0, "length": 0.42, "wide": 0.041, "mass": 0.062, "tube": 24, "fin": 0.65, "price": 14.0, "pack": 1, "level": 2,
		"about": "Takes motors of 24 mm, D12 and E12, and the smaller ones with a ring of cardboard.",
	},
	"tube_66": {
		"name": "Cardboard tube, 66 mm", "short": "66 mm", "volume": 0.0, "length": 0.50, "wide": 0.066, "mass": 0.165, "tube": 29, "fin": 0.9, "price": 28.0, "pack": 1, "level": 3,
		"about": "Thick-walled, for motors up to 29 mm, F15 and G80. A protoboard fits into its clear nose.",
	},
}
## density in kg/m3; flow is the share of the ideal speed it leaves with; foam is the share of air in
## the jet; fizz is the gas it gives off in moles a litre, half of it within `half` seconds.
## A pack makes `pack` tenths of a litre.
const LIQUIDS := {
	"water": {
		"name": "Water", "short": "Water", "density": 997.0, "flow": 0.97, "color": Color(0.25, 0.55, 0.85, 0.5), "spray": Color(0.9, 0.96, 1.0, 0.45), "free": true,
		"about": "From the tap.",
	},
	"salt": {
		"name": "Salt, for salt water", "short": "Salt water", "density": 1190.0, "flow": 0.96, "color": Color(0.62, 0.78, 0.84, 0.55), "spray": Color(0.92, 0.97, 1.0, 0.5), "price": 2.0, "pack": 50,
		"about": "A fifth heavier than water. It pushes harder and for longer, so the bottle needs less of it, but the rocket starts heavier.",
	},
	"soap": {
		"name": "Dish soap, for foam", "short": "Foam", "density": 1000.0, "flow": 0.93, "foam": 0.45, "color": Color(0.80, 0.90, 0.95, 0.75), "spray": Color(1, 1, 1, 0.8), "price": 3.0, "pack": 60,
		"about": "Soapy water leaves as foam. The push is a third softer and lasts longer: kind to electronics.",
	},
	"syrup": {
		"name": "Sugar syrup", "short": "Syrup", "density": 1320.0, "flow": 0.80, "color": Color(0.85, 0.55, 0.15, 0.7), "spray": Color(0.95, 0.75, 0.4, 0.6), "price": 4.0, "pack": 30,
		"about": "The heaviest of all, but so thick that it only creeps through the neck. Sticky, too.",
	},
	"oil": {
		"name": "Cooking oil", "short": "Oil", "density": 915.0, "flow": 0.90, "color": Color(0.92, 0.78, 0.18, 0.6), "spray": Color(0.98, 0.9, 0.5, 0.55), "price": 5.0, "pack": 30,
		"about": "Lighter than water, and a little thicker. Is that good or bad? Try it.",
	},
	"cola": {
		"name": "Cola and mints", "short": "Cola + mints", "density": 1040.0, "flow": 0.94, "foam": 0.30, "fizz": 0.12, "half": 6.0, "color": Color(0.20, 0.09, 0.04, 0.88), "spray": Color(0.72, 0.52, 0.34, 0.7), "price": 4.0, "pack": 30,
		"about": "The mints drive the gas out of the cola, which builds up pressure by itself once the rocket stands on the pad. Pump the rest.",
	},
	"vinegar": {
		"name": "Vinegar and baking soda", "short": "Vinegar + soda", "density": 1020.0, "flow": 0.95, "foam": 0.10, "fizz": 0.40, "half": 8.0, "color": Color(0.93, 0.92, 0.82, 0.62), "spray": Color(0.97, 0.97, 0.92, 0.6), "price": 4.0, "pack": 40,
		"about": "They fizz as soon as the rocket stands on the pad: no pump needed. The more you fill in, the more gas and the less room for it, until the bottle bursts.",
	},
}
## What the liquid leaves a bottle through. mm is how wide the hole is, mass in kg. All of them come
## with the bottles: the caps only need a hole.
const NOZZLES := {
	"": {"short": "Open neck", "mm": 21.5, "mass": 0.0, "about": "Everything is out in about a tenth of a second: a hard kick, and a fast start that wind can't turn."},
	"cap_9": {"short": "9 mm", "mm": 9.0, "mass": 0.003, "about": "A bottle cap with a 9 mm hole, as wide as a garden hose fitting. Pushes about six times longer and much softer."},
	"cap_7": {"short": "7 mm", "mm": 7.0, "mass": 0.003, "about": "A bottle cap with a 7 mm hole. Pushes about ten times longer. A heavy rocket may be too slow to fly straight."},
}
## curve is thrust in newtons over seconds, stretched to give `impulse` newton seconds. The letter says
## how much push there is in total, twice as much with each one; the number is the average push.
const MOTORS := {
	"motor_a8": {
		"name": "Rocket motor A8", "short": "A8", "wide": 18, "length": 0.070, "impulse": 2.32, "propellant": 0.0033, "case": 0.0130, "delays": [3, 5], "price": 7.0, "pack": 3, "level": 1,
		"curve": [[0, 0], [0.1, 1.5], [0.2, 8.0], [0.24, 9.7], [0.28, 7], [0.33, 3.2], [0.4, 2.3], [0.65, 2.3], [0.73, 0]], "tint": Color(0.88, 0.75, 0.20),
		"about": "The smallest one here, for a first flight.",
	},
	"motor_b6": {
		"name": "Rocket motor B6", "short": "B6", "wide": 18, "length": 0.070, "impulse": 4.33, "propellant": 0.0056, "case": 0.0124, "delays": [2, 4, 6], "price": 8.0, "pack": 3, "level": 1,
		"curve": [[0, 0], [0.1, 2], [0.2, 9], [0.23, 12.1], [0.28, 9], [0.35, 5.4], [0.5, 4.6], [0.75, 4.6], [0.86, 0]], "tint": Color(0.25, 0.60, 0.30),
		"about": "Twice the push of an A.",
	},
	"motor_c6": {
		"name": "Rocket motor C6", "short": "C6", "wide": 18, "length": 0.070, "impulse": 8.82, "propellant": 0.0108, "case": 0.0132, "delays": [3, 5, 7], "price": 9.0, "pack": 3, "level": 1,
		"curve": [[0, 0], [0.1, 3], [0.2, 13.3], [0.22, 14.1], [0.3, 9], [0.4, 5.5], [0.6, 4.7], [1.6, 4.4], [1.86, 0]], "tint": Color(0.20, 0.40, 0.78),
		"about": "Takes a small rocket so high that you have to look for it.",
	},
	"motor_d12": {
		"name": "Rocket motor D12", "short": "D12", "wide": 24, "length": 0.070, "impulse": 16.84, "propellant": 0.0211, "case": 0.0215, "delays": [3, 5, 7], "price": 12.0, "pack": 2, "level": 2,
		"curve": [[0, 0], [0.1, 5], [0.25, 25], [0.3, 29.7], [0.36, 22], [0.45, 12], [0.6, 10], [1.5, 9], [1.65, 0]], "tint": Color(0.75, 0.25, 0.18),
		"about": "Lifts heavier rockets, or two stages.",
	},
	"motor_e12": {
		"name": "Rocket motor E12", "short": "E12", "wide": 24, "length": 0.095, "impulse": 27.2, "propellant": 0.0359, "case": 0.0230, "delays": [4, 6, 8], "price": 17.0, "pack": 2, "level": 2,
		"curve": [[0, 0], [0.1, 5], [0.25, 27], [0.31, 33], [0.4, 20], [0.5, 12], [0.7, 10.5], [2.3, 10], [2.44, 0]], "tint": Color(0.55, 0.25, 0.60),
		"about": "Two and a half seconds of push.",
	},
	"motor_f15": {
		"name": "Rocket motor F15", "short": "F15", "wide": 29, "length": 0.114, "impulse": 49.6, "propellant": 0.0600, "case": 0.0420, "delays": [4, 6, 8], "price": 14.0, "pack": 1, "level": 3,
		"curve": [[0, 0], [0.15, 8], [0.36, 25.3], [0.6, 20], [1.0, 17], [2, 14.5], [3, 13], [3.45, 0]], "tint": Color(0.90, 0.45, 0.10),
		"about": "Long and steady: made for lifting a rocket with electronics.",
	},
	"motor_g80": {
		"name": "Rocket motor G80", "short": "G80", "wide": 29, "length": 0.128, "impulse": 136.6, "propellant": 0.0625, "case": 0.0655, "delays": [7, 10, 13], "price": 28.0, "pack": 1, "level": 3,
		"curve": [[0, 0], [0.03, 90], [0.2, 105], [0.6, 108], [1.1, 85], [1.5, 45], [1.72, 0]], "tint": Color(0.12, 0.12, 0.13),
		"about": "The largest motor the club allows on this field. Half a kilometre up, and gone from sight.",
	},
}
## size is the diameter in metres. A streamer brakes like a very small parachute.
const CHUTES := {
	"chute_bag": {"name": "Bin bag parachute, 60 cm", "short": "Bin bag, 60 cm", "size": 0.6, "color": Color(0.98, 0.45, 0.08), "free": true, "about": "Cut from an orange bin bag."},
	"streamer": {"name": "Streamer", "short": "Streamer", "size": 0.105, "color": Color(0.95, 0.25, 0.45), "price": 2.0, "pack": 2, "about": "A long ribbon. It brakes just enough for a light rocket, which then comes down quickly and close by."},
	"chute_35": {"name": "Nylon parachute, 35 cm", "short": "35 cm", "size": 0.35, "color": Color(0.15, 0.55, 0.85), "price": 4.0, "pack": 1, "about": "Small: a light rocket comes down faster, and drifts less far."},
	"chute_100": {"name": "Nylon parachute, 1 m", "short": "1 m", "size": 1.0, "color": Color(0.80, 0.12, 0.25), "price": 11.0, "pack": 1, "about": "For heavy rockets. On a windy day you will walk a long way."},
}
const OTHER := {
	"coupler": {"name": "Stage coupler", "price": 6.0, "pack": 1, "about": "Holds one rocket on top of another while the lower one pushes, then lets go and starts the upper one."},
	"launch_kit": {"name": "Launch rail and igniter box", "price": 20.0, "pack": 1, "level": 1, "about": "A guide rail for the launch pad, and the wires that light a motor from a safe distance. You need it once."},
}
const SHELVES := {
	"Rocket parts": ["bench_rocket", "bottle_05", "bottle_1", "bottle_15", "bottle_3", "bottle_long", "bottle_fibre", "coupler", "streamer", "chute_35", "chute_100"],
	"Rocket liquids": ["salt", "soap", "syrup", "oil", "cola", "vinegar"],
	"Rocket motors": ["launch_kit", "tube_25", "tube_41", "tube_66", "motor_a8", "motor_b6", "motor_c6", "motor_d12", "motor_e12", "motor_f15", "motor_g80"],
}
const COLORS := [Color(0.86, 0.22, 0.12), Color(0.10, 0.42, 0.75), Color(0.95, 0.70, 0.08), Color(0.12, 0.55, 0.32), Color(0.92, 0.92, 0.90), Color(0.13, 0.13, 0.15)]
const MOST_STAGES := 3
const NOSE := 0.16
const BOARD := Vector2(0.086, 0.054)  ## the largest board that fits in the nose, in metres
const GAS := 8.314 * 293.0  ## joules a mole, at 20 degrees


# ---- the shop's side

## What this file says about something for sale, empty if it doesn't know it.
static func info(goods: String) -> Dictionary:
	return BODIES.get(goods, LIQUIDS.get(goods, MOTORS.get(goods, CHUTES.get(goods, OTHER.get(goods, {})))))


## True for what costs nothing and never runs out.
static func is_free(goods: String) -> bool:
	return info(goods).get("free", false)


# ---- designs

static func new_stage(body := "bottle_2") -> Dictionary:
	return {"body": body, "liquid": "water", "fill": 0.0, "nozzle": "", "motor": "", "delay": 5, "fins": 3, "fin_size": 1.0, "fin_part": "", "lost": [], "wait": 0.0, "color": 0}


static func new_design() -> Dictionary:
	return {"stages": [new_stage()], "pressure": 0.0, "nose_cone": true, "nose_part": "", "bay_part": "", "chute": "", "clay": 0}


## Reads a saved design, also one from before there were stages.
static func read(s: Dictionary) -> Dictionary:
	var d := new_design()
	if s.has("stages"):
		d.merge(s.duplicate(true), true)
		var good := []
		for t in d.stages:
			if BODIES.has(t.get("body", "")):
				good.append(new_stage().merged(t, true))
		d.stages = good if good else [new_stage()]
	else:
		d.stages[0].merge({"fill": s.get("water", 0.0), "fins": s.get("fins", 3)}, true)
		d.nose_cone = s.get("nose_cone", true)
		d.chute = "chute_bag" if s.get("parachute", false) else ""
	for t in d.stages:  # JSON only knows floats
		t.fins = int(t.fins)
		t.delay = int(t.delay)
		t.color = int(t.color)
		if not LIQUIDS.has(t.liquid):
			t.liquid = "water"
		if not NOZZLES.has(t.nozzle):
			t.nozzle = ""
		if not MOTORS.has(t.motor):
			t.motor = ""
	d.clay = int(d.clay)
	if not CHUTES.has(d.chute):
		d.chute = ""
	RocketPrints.settle(d)
	return d


static func is_tube(stage: Dictionary) -> bool:
	return BODIES[stage.body].has("tube")


## From the top of the last stage to the tip.
static func nose_length(design: Dictionary) -> float:
	return RocketPrints.length(design) if RocketPrints.has_front(design) else stock_nose(design)


## The same for the nose cone that every rocket comes with.
static func stock_nose(design: Dictionary) -> float:
	if not design.nose_cone:
		return 0.0
	var wide: float = BODIES[design.stages[-1].body].wide
	return NOSE if wide > 0.06 else wide * 2.6


## True when a protoboard fits into the nose.
static func has_bay(design: Dictionary) -> bool:
	if RocketPrints.has_front(design):
		return RocketPrints.room(design).y > 0.0
	return design.nose_cone and BODIES[design.stages[-1].body].wide > 0.06


static func length(design: Dictionary) -> float:
	var sum := nose_length(design)
	for s in design.stages:
		sum += BODIES[s.body].length
	return sum


## What a stage's own liquid adds to the pressure, in bar, after some seconds on the pad.
static func fizz(stage: Dictionary, seconds: float) -> float:
	var l: Dictionary = LIQUIDS[stage.liquid]
	var room: float = BODIES[stage.body].volume - stage.fill
	if not l.has("fizz") or room <= 0.0 or stage.fill <= 0.0:
		return 0.0
	# Litres on both sides of the division, so they cancel.
	return l.fizz * stage.fill * GAS / (room * 1e-3) / 1e5 * (1.0 - pow(0.5, seconds / l.half))


## The design as the flight model wants it. `seconds` is how long it has stood on the pad.
static func flight(design: Dictionary, payload: float, seconds := 1e3) -> Dictionary:
	var out := {"stages": [], "nose": nose_length(design), "payload": payload + design.clay / 1000.0, "chute": CHUTES[design.chute].size if design.chute else 0.0}
	for i in design.stages.size():
		var s: Dictionary = design.stages[i]
		var b: Dictionary = BODIES[s.body]
		var t := {"length": b.length, "diameter": b.wide, "shell": b.mass, "volume": b.volume, "fins": RocketPrints.standing(s).size(), "fin_scale": b.fin * s.fin_size, "wait": s.wait}
		if s.fin_part:
			t.fin = RocketPrints.fin(s.fin_part).merged({"foot": RocketPrints.foot(s.body)})
		if is_tube(s):
			if s.motor:
				var m: Dictionary = MOTORS[s.motor]
				var top: bool = i == design.stages.size() - 1
				t.merge({"curve": thrust(s.motor), "propellant": m.propellant, "case": m.case, "motor_length": m.length, "delay": s.delay if top else 0.0})
		else:
			var l: Dictionary = LIQUIDS[s.liquid]
			t.shell += NOZZLES[s.nozzle].mass
			t.merge({"nozzle": NOZZLES[s.nozzle].mm, "density": l.density, "flow": l.flow, "foam": l.get("foam", 0.0), "fill": s.fill, "pressure": design.pressure + fizz(s, seconds)})
		out.stages.append(t)
	if RocketPrints.has_front(design):
		out.front = RocketPrints.front(design)
	return out


## Newtons over seconds.
static func thrust(motor: String) -> PackedVector2Array:
	var m: Dictionary = MOTORS[motor]
	var sum := 0.0
	for i in m.curve.size() - 1:
		sum += (m.curve[i + 1][0] - m.curve[i][0]) * (m.curve[i][1] + m.curve[i + 1][1]) / 2.0
	return PackedVector2Array(m.curve.map(func(p): return Vector2(p[0], p[1] * m.impulse / sum)))


## Seconds a motor burns.
static func burn(motor: String) -> float:
	return MOTORS[motor].curve[-1][0]


## Motors that fit into a body.
static func motors_for(body: String) -> Array:
	return MOTORS.keys().filter(func(m): return MOTORS[m].wide <= BODIES[body].get("tube", 0))


## The parts in a design that come out of the drawers, as kind to number. Liquids aren't among them:
## they are only used up at the launch.
static func parts_of(design: Dictionary) -> Dictionary:
	var out := {}
	for s in design.stages:
		for kind in [s.body, s.motor]:
			if kind and not is_free(kind):
				out[kind] = out.get(kind, 0) + 1
	if design.stages.size() > 1:
		out.coupler = design.stages.size() - 1
	if design.chute and not is_free(design.chute):
		out[design.chute] = 1
	RocketPrints.count(design, out)
	return out


## The liquids in it, as kind to tenths of a litre.
static func liquids_of(design: Dictionary) -> Dictionary:
	var out := {}
	for s in design.stages:
		if not is_tube(s) and s.fill > 0.0 and not is_free(s.liquid):
			out[s.liquid] = out.get(s.liquid, 0) + ceili(s.fill * 10.0 - 0.01)
	return out


## "2 l water under 0.5 l water, 9 mm nozzle" or "25 mm C6"
static func describe(design: Dictionary) -> String:
	var words := []
	for s in design.stages:
		words.append("%s %s%s" % [BODIES[s.body].short, MOTORS[s.motor].short if s.motor else "" if is_tube(s) else LIQUIDS[s.liquid].short.to_lower(),
			", %s nozzle" % NOZZLES[s.nozzle].short if s.nozzle and not is_tube(s) else ""])
	return " under ".join(words.map(func(w): return w.strip_edges()))


# ---- ready-made designs

const READY := {
	"Classic": {"about": "One bottle, a third full. Pump to 5 bar.", "design": {"stages": [{"body": "bottle_2", "fill": 0.6, "fin_size": 1.3}], "chute": "chute_bag", "clay": 30}},
	"No pump needed": {"about": "Vinegar and baking soda make the pressure. Clamp it on and stand back.", "design": {"stages": [{"body": "bottle_2", "liquid": "vinegar", "fill": 0.8, "fin_size": 1.3, "color": 3}], "chute": "chute_bag", "clay": 30}},
	"Soft foam": {"about": "Foam pushes gently and for longer. Kind to a board in the nose.", "design": {"stages": [{"body": "bottle_2", "liquid": "soap", "fill": 0.5, "fin_size": 1.3, "color": 4}], "chute": "chute_bag", "clay": 30}},
	"Two stages": {"about": "A 2 litre bottle carries a small one, which starts when the big one is empty.", "design": {"stages": [{"body": "bottle_2", "fill": 0.7, "fin_size": 1.3}, {"body": "bottle_05", "fill": 0.15, "color": 1}], "chute": "streamer", "clay": 15}},
	"High pressure": {"about": "Glass fibre holds up to 20 bar. Take your time at the pump.", "design": {"stages": [{"body": "bottle_fibre", "fill": 0.7, "fins": 4, "fin_size": 1.3, "color": 2}], "chute": "chute_bag", "clay": 100}},
	"First motor": {"about": "A small cardboard rocket. Its own charge opens the parachute.", "design": {"stages": [{"body": "tube_25", "motor": "motor_a8", "delay": 3, "color": 0}], "chute": "streamer"}},
	"Motor on motor": {"about": "The first motor lights the second.", "design": {"stages": [{"body": "tube_25", "motor": "motor_b6", "fin_size": 1.3, "color": 5}, {"body": "tube_25", "motor": "motor_c6", "delay": 7, "color": 2}], "chute": "streamer"}},
	"Bottle under motor": {"about": "Water gives the first push, a motor the second.", "design": {"stages": [{"body": "bottle_2", "fill": 0.6, "fin_size": 1.3, "color": 1}, {"body": "tube_25", "motor": "motor_c6", "delay": 7, "color": 4}], "chute": "streamer", "clay": 15}},
	"Data carrier": {"about": "A wide tube with room for a board, on a long steady motor.", "design": {"stages": [{"body": "tube_66", "motor": "motor_f15", "delay": 6, "color": 1}], "chute": "chute_bag"}},
}


static func ready_made(name_: String) -> Dictionary:
	return read(READY[name_].design)
