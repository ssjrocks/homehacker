class_name ShapeKit
## The shapes one can start from, each changed with a few numbers, and the holes that real screws and
## connectors fit through. Everything is in millimetres, see Solid.

const OVER := 25.0  ## how far a nose or a bay reaches over the bottle below it, or into the tube
const LOOSE := 0.3  ## the gap that lets one printed part slide over another
const UPWARDS := Vector3(0, 0, 1)
const TO_THE_BACK := Vector3(0, 1, 0)

## What each value is: key, name, unit, lowest, highest, step, and what it starts with; or a list to pick
## from. `role` is what the game can use such a part for.
const STARTS := {
	"fin": {
		"name": "Rocket fin", "role": "fin", "about": "A flat fin. The straight edge on the left goes on the rocket, the nose is up.",
		"values": [
			["body", "Fits on", "body", "bottle_2"],
			["root", "Length at the rocket", "mm", 20, 200, 1, 90],
			["tip", "Length at the tip", "mm", 0, 200, 1, 50],
			["span", "Sticks out", "mm", 10, 160, 1, 80],
			["sweep", "Leans back", "mm", -50, 150, 1, 60],
			["thick", "Thickness", "mm", 0.4, 8, 0.2, 1.6],
			["edge", "Edges", [["Square", "square"], ["Round", "round"], ["Sharp", "sharp"]], "round"],
		],
	},
	"nose": {
		"name": "Nose cone", "role": "nose", "about": "Slides over the top of a bottle, or into a cardboard tube. Hollow, so a board fits in.",
		"values": [
			["body", "Fits on", "body", "bottle_2"],
			["long", "Length", "mm", 20, 260, 1, 170],
			["form", "Shape", [["Arch", "arch"], ["Cone", "cone"], ["Egg", "egg"]], "arch"],
			["wall", "Wall", "mm", 0.4, 4, 0.2, 0.8],
		],
	},
	"bay": {
		"name": "Electronics bay", "role": "bay", "about": "A tube between the bottle and the nose. Your board slides into the two rails.",
		"values": [
			["body", "Fits on", "body", "bottle_2"],
			["long", "Length", "mm", 30, 220, 1, 100],
			["board", "Width of the board", "mm", 0, 120, 0.5, 54],
			["wall", "Wall", "mm", 0.4, 4, 0.2, 0.8],
			["vent", "Hole for the air", [["None", 0], ["3 mm", 3]], 3],
		],
	},
	"box": {
		"name": "Box for a board", "role": "box", "about": "The sizes are those of the room inside. Make the lid as a second design with the same numbers.",
		"values": [
			["piece", "Which part", [["Box", "box"], ["Lid", "lid"]], "box"],
			["long", "Length inside", "mm", 10, 200, 0.5, 88],
			["wide", "Width inside", "mm", 10, 200, 0.5, 56],
			["high", "Height inside", "mm", 5, 120, 0.5, 26],
			["wall", "Wall", "mm", 0.8, 5, 0.2, 1.6],
			["ears", "Ears with holes", [["None", ""], ["M3", "m3"], ["M4", "m4"]], ""],
			["port", "Opening for a plug", [["None", ""], ["USB-C", "usb_c"], ["Micro USB", "usb_micro"]], "usb_c"],
		],
	},
	"wheel": {
		"name": "Wheel", "role": "wheel", "about": "Goes on the axle of a gear motor or of a knuckle. Printed lying down, it needs no supports.",
		"values": [
			["wide", "Diameter", "mm", 20, 200, 0.5, 66],
			["high", "Width", "mm", 3, 80, 0.5, 24],
			["tread", "Tread", [["Smooth", "smooth"], ["Bars", "bars"]], "bars"],
			["deep", "How deep the tread is", "mm", 0.5, 8, 0.5, 2.5],
			["rim", "Rim", "mm", 0.8, 20, 0.2, 3],
			["spokes", "Spokes", [["None, all solid", 0], ["3", 3], ["4", 4], ["5", 5], ["6", 6]], 5],
			["thick", "Thickness of a spoke", "mm", 0.8, 20, 0.2, 3],
			["hole", "Hole", "mm", 2, 30, 0.1, 5.2],
			["off", "Hole off the middle", "mm", 0, 15, 0.5, 0],
		],
	},
	"prop": {
		"name": "Propeller", "role": "prop", "supports": true, "about": "For a drone's motor. A drone needs two that turn left and two that turn right. The pitch is how far it would screw itself ahead in one turn.",
		"values": [
			["wide", "Diameter", "mm", 40, 280, 1, 254],
			["pitch", "Pitch", "mm", 0, 400, 1, 114],
			["blades", "Blades", [["2", 2], ["3", 3], ["4", 4]], 2],
			["hand", "Turns, seen from above", [["To the left", 1], ["To the right", -1]], 1],
			["chord", "Width of a blade", "mm", 4, 60, 0.5, 24],
			["thick", "Thickness near the hub", "mm", 0.8, 10, 0.2, 3.6],
			["hub", "Hub", "mm", 8, 40, 0.5, 14],
			["hole", "Hole", "mm", 2, 20, 0.1, 5.2],
		],
	},
	"mount": {
		"name": "Gear motor mount", "role": "", "about": "Hangs a gear motor below a plate, as far down as you like. Its holes are 20 mm apart, as those of the motor.",
		"values": [
			["high", "Room between the feet", "mm", 5, 100, 1, 20],
			["deep", "Length of the feet", "mm", 10, 60, 1, 16],
			["wide", "Width", "mm", 26, 80, 1, 30],
			["thick", "Thickness", "mm", 1.2, 12, 0.2, 4],
			["fits", "Holes for", [["M3", "m3"], ["M4", "m4"]], "m3"],
		],
	},
	"bracket": {
		"name": "Bracket", "role": "", "about": "Holds one thing at a right angle to another.",
		"values": [
			["wide", "Width", "mm", 8, 120, 1, 30],
			["a", "Lower side", "mm", 12, 120, 1, 40],
			["b", "Upright side", "mm", 12, 120, 1, 40],
			["thick", "Thickness", "mm", 1.2, 12, 0.2, 4],
			["fits", "Holes for", [["M3", "m3"], ["M4", "m4"], ["M5", "m5"]], "m3"],
			["count", "Holes a side", [["1", 1], ["2", 2], ["3", 3]], 2],
			["grid", "Holes stand", [["10 mm apart, as on frames", 1], ["Spread out", 0]], 1],
			["ribs", "Ribs", [["No", 0], ["Yes", 1]], 1],
		],
	},
	"plate": {
		"name": "Plate", "role": "", "about": "Flat, with a hole in each corner if you like.",
		"values": [
			["long", "Length", "mm", 5, 200, 0.5, 60],
			["wide", "Width", "mm", 5, 200, 0.5, 40],
			["thick", "Thickness", "mm", 0.4, 100, 0.2, 3],
			["round", "Round corners", "mm", 0, 50, 0.5, 4],
			["fits", "Holes for", [["None", ""], ["M3", "m3"], ["M4", "m4"], ["M5", "m5"]], "m3"],
		],
	},
	"disc": {
		"name": "Disc or ring", "role": "", "about": "A spacer, a knob, a washer: something round with or without a hole in it.",
		"values": [
			["wide", "Diameter", "mm", 2, 200, 0.5, 30],
			["high", "Height", "mm", 0.4, 200, 0.2, 8],
			["hole", "Hole", "mm", 0, 190, 0.1, 5.5],
		],
	},
	"stl": {
		"name": "STL file", "role": "", "about": "A shape somebody else has made. Cut into it, add to it, or print it as it is.",
		"values": [["size", "Size", "%", 1, 1000, 1, 100]],
	},
	"": {"name": "Nothing", "role": "", "about": "An empty bed. Draw an outline and give it a height.", "values": []},
}

## What a design has that was saved before there was a choice.
const BEFORE := {"bracket": {"grid": 0}}

## Holes for real things, with the room that a printed hole needs. `line` gives the outline, `deep` a pocket
## that doesn't go through, `screw` that something can be bolted on there.
const FITS := {
	"m2": {"name": "M2 screw", "wide": 2.4, "screw": true},
	"m25": {"name": "M2.5 screw", "wide": 2.9, "screw": true},
	"m3": {"name": "M3 screw", "wide": 3.4, "screw": true},
	"m4": {"name": "M4 screw", "wide": 4.5, "screw": true},
	"m5": {"name": "M5 screw", "wide": 5.5, "screw": true},
	"axle": {"name": "Axle of a wheel or a motor, 5 mm", "wide": 5.2, "screw": true, "about": "Goes tightly on the axles of motors, knuckles and landing gear."},
	"m3_tap": {"name": "M3 screw, held by the plastic", "wide": 2.7, "deep": 8.0, "about": "A little too narrow, so the screw cuts its own thread."},
	"m3_nut": {"name": "M3 nut, sunk in", "nut": 5.8, "deep": 2.6, "about": "Six-sided, so that the nut can't turn. Put an M3 hole at the same place."},
	"m3_insert": {"name": "M3 brass insert", "wide": 4.1, "deep": 6.0, "about": "Pushed in with a hot soldering iron, for a thread that lasts."},
	"led5": {"name": "LED, 5 mm", "wide": 5.3},
	"led3": {"name": "LED, 3 mm", "wide": 3.3},
	"pot": {"name": "Potentiometer or switch, 7 mm", "wide": 7.3},
	"cable": {"name": "Cable, 5 mm", "wide": 5.4},
	"sma": {"name": "Antenna socket", "wide": 6.6},
	"usb_c": {"name": "USB-C plug", "size": Vector2(12.4, 7.0), "round": 3.4, "about": "Room for the plug with its plastic, not just for the metal."},
	"usb_micro": {"name": "Micro USB plug", "size": Vector2(11.4, 7.4), "round": 1.0},
	"usb_b": {"name": "USB socket of an Uno", "size": Vector2(12.8, 11.6), "round": 0.4},
	"jst": {"name": "JST battery plug", "size": Vector2(7.0, 5.6), "round": 0.4},
	"servo": {"name": "SG90 servo", "size": Vector2(23.4, 12.8), "round": 0.4, "more": [[14.2, 2.0], [-14.2, 2.0]], "about": "With the two small holes for its screws."},
	"oled": {"name": "OLED display, 0.96 inch", "size": Vector2(26.0, 14.5), "round": 0.5},
}


static func start(kind: String) -> Dictionary:
	return STARTS.get(kind, STARTS[""])


## The values a new design of this kind starts with.
static func values(kind: String) -> Dictionary:
	var out := {}
	for v in start(kind).values:
		out[v[0]] = v[-1]
	return out


## Values from a file: unknown ones go, missing ones get what they start with, and all keep to their limits.
static func checked(kind: String, from: Dictionary) -> Dictionary:
	var out := values(kind).merged(BEFORE.get(kind, {}) if from else {}, true)
	for v in start(kind).values:
		var x: Variant = from.get(v[0])
		if x == null:
			continue
		if v[2] is String and v[2] == "body":
			out[v[0]] = x if Rocketry.BODIES.has(x) else v[-1]
		elif v[2] is Array:
			for o in v[2]:
				if typeof(o[1]) == typeof(x) and o[1] == x or not o[1] is String and x is float and is_equal_approx(o[1], x):
					out[v[0]] = o[1]
		elif x is float or x is int:
			out[v[0]] = clampf(x, v[3], v[4])
	return out


## Sizes that suit another bottle or tube.
static func suit(kind: String, now: Dictionary, body: String) -> Dictionary:
	var out := now.duplicate()
	out.body = body
	var b: Dictionary = Rocketry.BODIES[body]
	var first := values(kind)
	match kind:
		"fin":
			for k in ["root", "tip", "span", "sweep"]:
				out[k] = float(roundi(first[k] * b.fin))
		"nose":
			out.long = float(roundi(first.long * b.wide / 0.11))
		"bay":
			out.board = minf(first.board, floorf(b.wide * 1000.0 - 8.0))
	return checked(kind, out)


# ---- holes that fit

## The outlines of such a hole around its middle.
static func fit(kind: String, at := Vector2.ZERO, turned := false) -> Array:
	var f: Dictionary = FITS[kind]
	if f.has("wide"):
		return [Solid.ring(f.wide, at, 40)]
	if f.has("nut"):  # the number is from flat to flat
		return [Solid.ring(f.nut / cos(PI / 6), at, 6)]
	var size: Vector2 = f.size
	var out := [Solid.rect(size.y if turned else size.x, size.x if turned else size.y, f.round, at)]
	for m in f.get("more", []):
		out.append(Solid.ring(m[1], at + (Vector2(0, m[0]) if turned else Vector2(m[0], 0)), 24))
	return out


# ---- the shapes themselves

## Its pieces, as Solid.combine takes them, and its screw holes: [[a point on the axis, along, mm], ...].
static func build(kind: String, v: Dictionary) -> Dictionary:
	match kind:
		"fin": return {"parts": _fin(v), "holes": []}
		"nose": return {"parts": _nose(v), "holes": []}
		"bay": return {"parts": _bay(v), "holes": []}
		"box": return _box(v)
		"wheel": return _wheel(v)
		"prop": return _prop(v)
		"mount": return _mount(v)
		"bracket": return _bracket(v)
		"plate": return _plate(v)
		"disc":
			var parts := [[Solid.prism(Solid.ring(v.wide), 0, v.high), false]]
			if v.hole > 0.0:
				parts.append([Solid.prism(Solid.ring(minf(v.hole, v.wide - 0.8)), -1, v.high + 1), true])
			return {"parts": parts, "holes": [[Vector3.ZERO, UPWARDS, v.hole]] if v.hole > 0.0 and v.hole < v.wide - 0.8 else []}
	return {"parts": [], "holes": []}


## Which way down it prints best.
static func lay(kind: String, v: Dictionary) -> Vector3:
	match kind:
		"bay": return Vector3(0, 0, 1)
		"mount": return Vector3(-1, 0, 0)
		"bracket": return Vector3(0, 0, -1) if v.ribs else Vector3(-1, 0, 0)
	return Vector3(0, 0, -1)


static func _fin(v: Dictionary) -> Array:
	var t: float = v.thick
	var at := func(cut: float) -> PackedVector2Array: return _fin_outline(v, cut)
	match v.edge:
		"round":
			var c := t * 0.35
			return [[Solid.stack([[at.call(c), 0.0], [at.call(0.0), c], [at.call(0.0), t - c], [at.call(c), t]]), false]]
		"sharp":  # only from above: from below the edges would hang in the air while it prints
			return [[Solid.stack([[at.call(0.0), 0.0], [at.call(0.0), minf(t * 0.4, 0.4)], [at.call(t * 2.0), t]]), false]]
	return [[Solid.prism(at.call(0.0), 0.0, t), false]]


## The outline with its three free edges moved in by `cut`.
static func _fin_outline(v: Dictionary, cut: float) -> PackedVector2Array:
	var line := PackedVector2Array([Vector2(0, 0), Vector2(v.span, v.root - v.sweep - v.tip), Vector2(v.span, v.root - v.sweep), Vector2(0, v.root)])
	if v.tip < 1.0:
		line.remove_at(1)
	# No more than fits.
	cut = minf(cut, minf(v.span, maxf(v.root, v.tip)) * 0.2)
	if v.tip >= 1.0:
		cut = minf(cut, v.tip * 0.35)
	if cut <= 0.0:
		return line
	var n := line.size()
	var edges := []
	for i in n:
		var way := (line[(i + 1) % n] - line[i]).normalized()
		edges.append([line[i] + way.orthogonal() * (0.0 if i == n - 1 else -cut), way])
	var out := PackedVector2Array()
	for i in n:
		var a: Array = edges[(i + n - 1) % n]
		var b: Array = edges[i]
		out.append(Geometry2D.line_intersects_line(a[0], a[1], b[0], b[1]))
	return out


## How far from its axis a nose reaches, for a share of its length; 1 at its foot, 0 at the tip.
static func _arch(form: String, long: float, r: float, u: float) -> float:
	match form:
		"cone":
			return r * (1.0 - u)
		"egg":
			return r * sqrt(maxf(1.0 - u * u, 0.0))
	var bend := (r * r + long * long) / (2.0 * r)
	return sqrt(maxf(bend * bend - (long * u) ** 2, 0.0)) + r - bend


static func _nose(v: Dictionary) -> Array:
	var b: Dictionary = Rocketry.BODIES[v.body]
	var r: float = b.wide * 500.0
	var wall: float = v.wall
	var line := PackedVector2Array()
	if b.has("tube"):
		line.append_array([Vector2(r - 1.0, 0), Vector2(r - 1.0, OVER - 1.0), Vector2(r, OVER)])
	else:
		r += LOOSE + wall
		line.append(Vector2(r, 0))
	var outer := PackedVector2Array()
	const MANY := 28
	for i in MANY + 1:
		# Closer together near the tip, where it bends most.
		var u := 1.0 - pow(1.0 - i / float(MANY), 1.6)
		outer.append(Vector2(_arch(v.form, v.long, r, u), OVER + v.long * u))
	line.append_array(outer)
	line[-1].x = 0.0
	# The same line further in, until it meets the axis.
	var inner := PackedVector2Array()
	for i in range(outer.size() - 1, -1, -1):
		var way := (outer[mini(i + 1, MANY)] - outer[maxi(i - 1, 0)]).normalized()
		var p := outer[i] + Vector2(-way.y, way.x) * wall
		if p.x > 0.4 and p.y > OVER + 0.01 and (inner.is_empty() or p.y < inner[-1].y):
			if inner.is_empty():
				inner.append(Vector2(0, p.y + minf(p.x, wall)))
			inner.append(p)
	if inner.is_empty():
		inner.append(Vector2(0, OVER))
	line.append_array(inner)
	line.append(Vector2(r - (1.0 if b.has("tube") else 0.0) - wall, OVER - (2.0 if b.has("tube") else 0.0)))
	line.append(Vector2(line[-1].x, 0))
	return [[Solid.lathe(line), false]]


static func _bay(v: Dictionary) -> Array:
	var b: Dictionary = Rocketry.BODIES[v.body]
	var r: float = b.wide * 500.0
	var wall: float = v.wall
	var top: float = OVER + v.long
	var line := PackedVector2Array()
	var foot := OVER  # where the rails begin
	if b.has("tube"):
		line = PackedVector2Array([Vector2(r - 1.0 - wall, 0), Vector2(r - 1.0, 0), Vector2(r - 1.0, OVER - 1.0), Vector2(r, OVER), Vector2(r, top), Vector2(r - wall, top), Vector2(r - wall, OVER + 1.0), Vector2(r - 1.0 - wall, OVER)])
		foot += 1.0
	else:
		var over := LOOSE + wall
		line = PackedVector2Array([Vector2(r + LOOSE, 0), Vector2(r + over, 0), Vector2(r + over, OVER), Vector2(r, OVER + over), Vector2(r, top), Vector2(r - wall, top), Vector2(r - wall, OVER + 0.5), Vector2(r + LOOSE, OVER - over + 0.5)])
	var parts := [[Solid.lathe(line), false]]
	var half: float = v.board / 2
	var reach := sqrt(maxf((r - wall / 2) ** 2 - 9.0, 0.0))
	if v.board > 0.0 and half + 1.0 < reach:
		for s in [-1, 1]:
			var bar := Solid.rect(reach - half + 2.0, 6.0, 0.0, Vector2(s * (reach + half - 2.0) / 2, 0))
			parts.append([Solid.prism(bar, foot, top), false])
			parts.append([Solid.prism(Solid.rect(4.6, 2.0, 0.0, Vector2(s * (half - 2.0), 0)), foot + 2.0, top + 1), true])
	if v.vent > 0:
		var hole := Solid.prism(Solid.ring(v.vent, Vector2(0, OVER + v.long / 2), 24), -r - 5.0, -r + wall + 5.0)
		parts.append([Solid.seen(hole, "front"), true])
	return parts


static func _box(v: Dictionary) -> Dictionary:
	var w: float = v.wall
	var long: float = v.long + 2 * w
	var wide: float = v.wide + 2 * w
	if v.piece == "lid":
		var parts := [[Solid.prism(Solid.rect(long, wide, 3.0), 0, w), false],
			[Solid.prism(Solid.rect(v.long - 2 * LOOSE, v.wide - 2 * LOOSE, 3.0 - w), w - 0.1, w + 3.0), false],
			[Solid.prism(Solid.rect(v.long - 2 * LOOSE - 2.4, v.wide - 2 * LOOSE - 2.4, 1.0), w, w + 4.0), true]]
		return {"parts": parts, "holes": []}
	var high: float = v.high + w
	var parts := []
	var holes := []
	parts.append([Solid.prism(Solid.rect(long, wide, 3.0), 0, high), false])
	if v.ears != "":
		var d: float = FITS[v.ears].wide
		var ear := d + 7.0
		for s in [-1, 1]:
			var at := Vector2(s * (long / 2 + ear / 2 - 0.5), 0)
			parts.append([Solid.prism(Solid.rect(ear + 1.0, ear + 5.0, 3.0, at - Vector2(s * 0.5, 0)), 0, 3.0), false])
			parts.append([Solid.prism(Solid.ring(d, at, 40), -1, 4), true])
			holes.append([Vector3(at.x, at.y, 0), UPWARDS, d])
	parts.append([Solid.prism(Solid.rect(v.long, v.wide, maxf(3.0 - w, 0.5)), w, high + 1), true])
	if v.port != "":
		var at := Vector2(0, w + minf(9.0, v.high / 2))
		parts.append([Solid.seen(Solid.prism(fit(v.port, at)[0], -wide / 2 - 1, -wide / 2 + w + 0.5), "front"), true])
	return {"parts": parts, "holes": holes}


static func _wheel(v: Dictionary) -> Dictionary:
	var r: float = v.wide / 2
	var line := Solid.ring(v.wide, Vector2.ZERO, 128)
	if v.tread == "bars":
		line.clear()
		var many := maxi(roundi(PI * v.wide / 14.0), 6)
		var low := maxf(r - v.deep, r * 0.5)
		for i in many:
			for k in [[0.0, r], [0.25, r], [0.5, r], [0.56, low], [0.75, low], [0.94, low]]:
				line.append(Vector2.from_angle(TAU * (i + k[0]) / many) * k[1])
		r = low
	var parts := [[Solid.prism(line, 0, v.high), false]]
	var hub: float = v.hole / 2 + 3.4 + v.off
	var inner: float = r - v.rim
	if v.spokes and inner > hub + 1.0:
		parts.append([Solid.prism(Solid.ring(inner * 2, Vector2.ZERO, 96), -1, v.high + 1), true])
		parts.append([Solid.prism(Solid.ring(hub * 2), 0, v.high), false])
		for i in int(v.spokes):
			var bar := Solid.rect(inner - hub + 2.0, v.thick, 0.0, Vector2((inner + hub) / 2, 0))
			parts.append([Transform3D(Basis(UPWARDS, TAU * i / v.spokes + 0.013), Vector3.ZERO) * Solid.prism(bar, 0, v.high), false])
	var at := Vector2(v.off, 0)
	parts.append([Solid.prism(Solid.ring(v.hole, at, 40), -1, v.high + 1), true])
	return {"parts": parts, "holes": [[Vector3(at.x, at.y, 0), UPWARDS, v.hole]]}


## How wide a blade is, as a share of its greatest width, and how thick, as a share of its thickness at the
## root, so far out.
static func _blade(x: float) -> Vector2:
	var wide := 1.0 - 1.16 * (x - 0.4) ** 2
	wide *= lerpf(0.55, 1.0, smoothstep(0.05, 0.35, x))  # narrow where it is steepest
	if x > 0.93:
		wide *= sqrt(maxf(1.0 - ((x - 0.93) / 0.075) ** 2, 0.0))
	return Vector2(wide, 1.0 - 0.75 * x)


static func _prop(v: Dictionary) -> Dictionary:
	const MANY := 18
	const ROUND := 20
	var tip: float = v.wide / 2
	var from: float = minf(v.hub / 2 - 1.5, tip * 0.5)
	var layers := []
	var low := 0.0
	for i in MANY + 1:
		var r := lerpf(from, tip, 1.0 - (1.0 - i / float(MANY)) ** 1.4)
		var size := _blade(r / tip) * Vector2(v.chord, v.thick)
		var steep := atan(v.pitch / (TAU * r))
		var line := PackedVector2Array()
		for k in ROUND:
			var a := TAU * k / ROUND
			var share := (1.0 - cos(a)) / 2  # from its back edge to its front one
			var p := Vector2((share - 0.5) * size.x, size.y / 2 * -sin(a) + 0.16 * size.x * share * (1.0 - share))
			p = p.rotated(steep)
			line.append(Vector2(p.x * v.hand, p.y))
			low = minf(low, p.y)
		if v.hand < 0:
			line.reverse()
		layers.append([line, r])
	var blade := Solid.seen(Solid.stack(layers), "side")
	var up := maxf(-low, v.hub / 4 + 1.0)
	var half: float = v.hub / 4 + 1.0
	var parts := [[Solid.prism(Solid.ring(v.hub), 0, up + half), false]]  # down to the bed, to stand on
	for i in int(v.blades):  # the first one goes to a corner of the bed, where there is the most room
		parts.append([Transform3D(Basis(UPWARDS, PI / 4 + TAU * i / v.blades), Vector3(0, 0, up)) * blade, false])
	parts.append([Solid.prism(Solid.ring(v.hole, Vector2.ZERO, 40), -1, up * 2 + v.hub), true])
	return {"parts": parts, "holes": [[Vector3.ZERO, UPWARDS, v.hole]]}


static func _mount(v: Dictionary) -> Dictionary:
	var t: float = v.thick
	var top: float = v.high + 2 * t
	var side := PackedVector2Array([Vector2(0, 0), Vector2(v.deep, 0), Vector2(v.deep, t), Vector2(t, t), Vector2(t, top - t), Vector2(v.deep, top - t), Vector2(v.deep, top), Vector2(0, top)])
	var parts := [[Solid.seen(Solid.prism(side, 0, v.wide), "side"), false]]
	var holes := []
	var d: float = FITS[v.fits].wide
	var y: float = maxf((v.deep + t) / 2, t + d / 2 + 0.5)
	for x in [-10, 10]:
		var at := Vector2(v.wide / 2 + x, y)
		parts.append([Solid.prism(Solid.ring(d, at, 40), -1, top + 1), true])
		for z in [0.0, top - t]:  # one in each foot
			holes.append([Vector3(at.x, at.y, z + t / 2), UPWARDS, d, t])
	return {"parts": parts, "holes": holes}


static func _bracket(v: Dictionary) -> Dictionary:
	var t: float = v.thick
	var side := PackedVector2Array([Vector2(0, 0), Vector2(v.a, 0), Vector2(v.a, t), Vector2(t, t), Vector2(t, v.b), Vector2(0, v.b)])
	var parts := [[Solid.seen(Solid.prism(side, 0, v.wide), "side"), false]]
	var holes := []
	var d: float = FITS[v.fits].wide
	if v.ribs and v.wide >= 12:
		var m := minf(v.a, v.b) - t
		var rib := PackedVector2Array([Vector2(t - 0.5, t - 0.5), Vector2(t + m * 0.75, t - 0.5), Vector2(t + m * 0.75, t), Vector2(t, t + m * 0.75), Vector2(t - 0.5, t + m * 0.75)])
		for x in [0.0, v.wide - 2.0]:
			parts.append([Solid.seen(Solid.prism(rib, x, x + 2.0), "side"), false])
	for i in int(v.count):
		var share: float = (i + 0.5) / v.count
		var y: float = t + (v.a - t) * share
		var z: float = t + (v.b - t) * share
		if v.grid:
			y = (t + v.a) / 2 + (i - (v.count - 1) / 2.0) * 10.0
			z = (t + v.b) / 2 + (i - (v.count - 1) / 2.0) * 10.0
		parts.append([Solid.prism(Solid.ring(d, Vector2(v.wide / 2, y), 40), -1, t + 1), true])
		parts.append([Solid.seen(Solid.prism(Solid.ring(d, Vector2(v.wide / 2, z), 40), -1, t + 1), "front"), true])
		holes.append([Vector3(v.wide / 2, y, 0), UPWARDS, d])
		holes.append([Vector3(v.wide / 2, 0, z), TO_THE_BACK, d])
	return {"parts": parts, "holes": holes}


static func _plate(v: Dictionary) -> Dictionary:
	var parts := [[Solid.prism(Solid.rect(v.long, v.wide, v.round), 0, v.thick), false]]
	var holes := []
	if v.fits != "":
		var d: float = FITS[v.fits].wide
		var edge := maxf(d / 2 + 2.5, v.round)
		for x in [-1, 1]:
			for y in [-1, 1]:
				var at := Vector2(x * (v.long / 2 - edge), y * (v.wide / 2 - edge))
				if absf(at.x) * 2 > d + 1 and absf(at.y) * 2 > d + 1:
					parts.append([Solid.prism(Solid.ring(d, at, 40), -1, v.thick + 1), true])
					holes.append([Vector3(at.x, at.y, 0), UPWARDS, d])
	return {"parts": parts, "holes": holes}
