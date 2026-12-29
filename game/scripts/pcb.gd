class_name Pcb
extends RefCounted
## The design of a circuit board: its parts and what each pin is joined to, where they sit, and the
## copper between them. Lengths are in millimetres from the board's top left corner. Copper, on the
## native side, works out what touches what; this file knows parts and names.

const P := 2.54
const STEP := 1.27  ## parts move in steps of half a pin's distance
const FINE := 0.635  ## and tracks in half of that
const THIN := 0.3
const WIDE := 0.5
const LEAST := 10.0  ## the smallest board that is made
const MOST := 200.0
const WEIGHT := 1.85e-6  ## kilograms in a cubic millimetre
const QUANTITIES := [3, 5, 10, 20]
const COLORS := {
	"green": Color(0.02, 0.24, 0.12), "blue": Color(0.02, 0.10, 0.36), "red": Color(0.45, 0.03, 0.04), "black": Color(0.03, 0.03, 0.035),
	"white": Color(0.88, 0.88, 0.86), "purple": Color(0.20, 0.04, 0.32), "yellow": Color(0.72, 0.52, 0.03),
}
const THICKS := [1.6, 1.0, 0.8]
## What a part's number begins with. Everything else is a U.
const LETTERS := {
	"resistor": "R", "capacitor": "C", "led": "D", "diode": "D", "rgbled": "D", "npn": "Q", "mosfet": "Q", "button": "SW", "switch": "SW",
	"touch": "SW", "pot": "RV", "lipo": "BT", "batt9v": "BT", "psu": "BT", "motor": "M", "gearmotor": "M", "servo": "M", "stepper": "M", "nema17": "M",
	"buzzer": "BZ", "ribbon": "J", "keypad": "J", "uno": "J", "header3": "J", "header4": "J", "header6": "J", "header8": "J", "jst": "J",
	"screw": "J", "usb": "J", "crystal": "Y",
}
## These lie next to the board: only their pins take up room on it.
const OFF_BOARD := ["lipo", "batt9v", "psu", "motor", "stepper", "nema17", "servo", "uno", "keypad", "gearmotor", "esc_car", "esc", "flow", "esc_bot", "servo_big", "deck", "slot", "tcs34725", "ireye"]
## So flat that a module on its pins fits over them.
const FLAT := ["resistor", "diode"]
## How far apart the legs of a new part are, in pins' distances. Others get what they need at least.
const SPANS := {"resistor": 4, "diode": 4, "capacitor": 2, "crystal": 2}
const STENCIL := 3.0  ## dollars

static var frozen := {}  ## designs as they were ordered, by their goods, for as long as they are in the post
static var _bodies := {}  ## by kind and span

var name := "Circuit"
var w := 50.0
var h := 40.0
var color := "green"
var thick := 1.6
var fill := true  ## ground copper on all that is free on the back
var version := 0  ## how often it was ordered
var parts: Array = []  ## of {ref, kind, pack, value, color, x, y, rot, span, nets: pin to net name}
var tracks: Array = []  ## of {net, layer (0 front, 1 back), x1, y1, x2, y2, w}
var vias: Array = []  ## of {net, x, y}

var _pads: Array = []
var _state := {}


# ---- what it is made of

## Forgets what was worked out, after a change, and rounds off to a thousandth of a millimetre.
func touch() -> void:
	for d in parts + vias:
		d.x = snappedf(d.x, 0.001)
		d.y = snappedf(d.y, 0.001)
	for t in tracks:
		for k in ["x1", "y1", "x2", "y2"]:
			t[k] = snappedf(t[k], 0.001)
	_pads = []
	_state = {}


static func turned(v: Vector2, rot: int) -> Vector2:
	match rot % 4:
		1: return Vector2(-v.y, v.x)
		2: return -v
		3: return Vector2(v.y, -v.x)
	return v


## A part's pads around its first pin or, for one with pads of its own, around its middle. Unturned.
static func footprint(d: Dictionary) -> Array:
	var out := []
	var info := Parts.of(d)
	if info.has("pads"):
		for p in info.pads:
			var hole: float = p[5] if p.size() > 5 else 0.0
			out.append({"pin": p[0], "x": p[1], "y": p[2], "w": p[3], "h": p[4], "round": hole > 0.0 and p[3] == p[4] and not out.is_empty(), "hole": hole})
		return out
	var pins: Array = [[info.leads[0], 0, 0], [info.leads[1], d.get("span", 1), 0]] if info.has("leads") else info.pins
	for p in pins:
		out.append({"pin": p[0], "x": p[1] * P, "y": p[2] * P, "w": 1.7, "h": 1.7, "round": not out.is_empty(), "hole": 1.0})
	return out


## The end of a module that has its antenna, as an area of the board. Empty for everything else.
func antenna(i: int) -> Rect2:
	var d: Dictionary = parts[i]
	var r: Rect2 = Parts.of(d).get("antenna", Rect2())
	return r if r.size == Vector2.ZERO else Rect2(Vector2(d.x, d.y) + turned(r.position, d.rot), turned(r.size, d.rot)).abs()


## Copper under an antenna swallows most of what it sends.
func muffled(i: int) -> bool:
	var r := antenna(i).grow(-0.5)
	if r.size.x <= 0.0:
		return false
	return fill and ground() != "" and r.intersects(Rect2(0, 0, w, h).grow(-0.3)) or tracks.any(func(t):
		return Geometry2D.segment_intersects_segment(Vector2(t.x1, t.y1), Vector2(t.x2, t.y2), r.position, r.end) != null or r.has_point(Vector2(t.x1, t.y1)))


## The area a part covers around the same point, unturned.
static func body(d: Dictionary) -> Rect2:
	var span: int = d.get("span", 1)
	var key := "%s %d %s" % [Parts.drawer(d), span, Parts.ceramic(d)]
	if not _bodies.has(key):
		var r := Rect2()
		for p in footprint(d):
			var one := Rect2(p.x - p.w / 2, p.y - p.h / 2, p.w, p.h)
			r = one if r.size == Vector2.ZERO else r.merge(one)
		if not d.kind in OFF_BOARD:
			var laid := Parts.made(Parts.drawer(d))
			laid.merge({"c": 0, "y": 0, "c2": span, "y2": 0, "rot": 0})
			laid.value = d.get("value", 0.0)
			var m := Parts.build(laid)
			var b := Photo.bounds(m)
			m.free()
			r = r.merge(Rect2(Vector2(b.position.x, b.position.z) * 1000.0, Vector2(b.size.x, b.size.z) * 1000.0))
		_bodies[key] = r
	return _bodies[key]


## Every pad: part (its place in the list), pin, net, x, y, w, h, round, hole.
func pads() -> Array:
	if _pads.is_empty():
		for i in parts.size():
			var d: Dictionary = parts[i]
			for f in footprint(d):
				var at := Vector2(d.x, d.y) + turned(Vector2(f.x, f.y), d.rot)
				var lies: bool = d.rot % 2 == 1
				_pads.append({"part": i, "pin": f.pin, "net": d.nets.get(f.pin, ""), "x": at.x, "y": at.y, "w": f.h if lies else f.w, "h": f.w if lies else f.h,
					"round": f.round, "hole": f.hole})
	return _pads


func area_of(i: int) -> Rect2:
	var d: Dictionary = parts[i]
	var r := body(d)
	var a := turned(r.position, d.rot)
	var b := turned(r.end, d.rot)
	return Rect2(Vector2(d.x, d.y) + a, b - a).abs()


func find(ref: String) -> int:
	return parts.find_custom(func(d): return d.ref == ref)


## "R1  Resistor 220 ohm"
func title_of(i: int) -> String:
	return "%s  %s" % [parts[i].ref, what_is(parts[i])]


## "Resistor 220 ohm", "red LED"
static func what_is(d: Dictionary) -> String:
	var t: String = Parts.of(d).name
	if d.kind in ["resistor", "capacitor"]:
		t += " " + Parts.value_text(d.kind, d.value)
	elif Parts.INFO[d.kind].has("colors"):
		t = "%s %s" % [d.get("color", "red"), t]
	return t


## The names of all nets that join something.
func nets() -> Array:
	var out := {}
	for p in pads():
		if p.net != "":
			out[p.net] = true
	var all := out.keys()
	all.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) < 0)
	return all


## Every pin on a net, as "U1 SDA".
func on_net(net: String) -> Array:
	return pads().filter(func(p): return p.net == net).map(func(p): return "%s %s" % [parts[p.part].ref, Parts.pin_label(p.pin)])


## Kilograms, without any parts.
func mass() -> float:
	return w * h * thick * WEIGHT


func mass_with_parts() -> float:
	var m := mass()
	for d in parts:
		m += Parts.of(d).mass
	return m


## True when some of its parts have pads that take solder paste.
func has_small() -> bool:
	return parts.any(func(d): return Parts.of(d).get("smd", false))


## Dollars for so many of them: something for setting up the machines, and the rest by size.
func price(count: int, stencil := false) -> float:
	var sum := 2.0 + 0.045 * w * h / 100.0 * count
	sum += 0.0 if color == "green" else 1.0
	sum += 0.0 if thick > 1.5 else 1.5
	sum += STENCIL if stencil else 0.0
	return snappedf(sum, 0.05)


# ---- copper

func ground() -> String:
	var all := nets()
	return "GND" if all.has("GND") else ""


## The layout as the native side wants it. `list` are the nets, whose places in it are their numbers.
func _json(list: Array, tracks_: Array) -> String:
	var number := {"": -1}
	for i in list.size():
		number[list[i]] = i
	var out := {"w": w, "h": h, "pads": [], "tracks": [], "vias": []}
	for p in pads():
		out.pads.append({"net": number[p.net], "x": p.x, "y": p.y, "w": p.w, "h": p.h, "round": p.round, "hole": p.hole})
	for t in tracks_:
		out.tracks.append({"net": number.get(t.net, -1), "layer": t.layer, "x1": t.x1, "y1": t.y1, "x2": t.x2, "y2": t.y2, "w": t.w})
	for v in vias:
		out.vias.append({"net": number.get(v.net, -1), "x": v.x, "y": v.y})
	if fill and ground() != "":
		out.fill = number[ground()]
	return JSON.stringify(out)


## What is left to do and what is wrong: "open" has [from, to, net] for each connection that is
## missing, "faults" has {what, at, text}, "notes" what else would be good, as {at, text}.
func state() -> Dictionary:
	if not _state.is_empty():
		return _state
	var list := nets()
	var r := Copper.check(_json(list, tracks))
	var open := []
	for i in range(0, r.open.size(), 2):
		var a: Dictionary = pads()[r.open[i]]
		var b: Dictionary = pads()[r.open[i + 1]]
		open.append([Vector2(a.x, a.y), Vector2(b.x, b.y), a.net])
	var faults := []
	var named := func(n: int) -> String: return list[n] if n >= 0 else "a free pin"
	for f in r.faults:
		var a: String = named.call(f.a)
		var b: String = named.call(f.b)
		faults.append({"what": f.what, "at": f.at, "text": {
			"short": "%s touches %s" % [a, b],
			"close": "%s and %s are closer than 0.2 mm" % [a, b],
			"edge": "%s is too close to the edge" % b,
			"outside": "%s runs off the board" % b,
		}[f.what]})
	for c in in_the_way():
		faults.append({"what": "way", "at": area_of(c[0]).intersection(area_of(c[1])).get_center(),
			"text": "%s and %s are in each other's way: only one will fit" % [parts[c[0]].ref, parts[c[1]].ref]})
	var notes := []  # what the factory doesn't mind, but the player will
	for i in parts.size():
		for n in lacks(i):
			notes.append({"at": area_of(i).get_center(), "text": "%s needs %s" % [parts[i].ref, n[0]]})
		if muffled(i):
			notes.append({"at": antenna(i).get_center(), "text": "Copper under the antenna of %s: let that end stick out over the edge" % parts[i].ref})
	_state = {"open": open, "faults": faults, "notes": notes, "empty": parts.is_empty()}
	return _state


## Pairs of parts that can't both sit where they are.
func in_the_way() -> Array:
	var out := []
	for i in parts.size():
		for j in range(i + 1, parts.size()):
			if clash(i, j):
				out.append([i, j])
	return out


func clash(i: int, j: int) -> bool:
	return not _flat(i) and not _flat(j) and _solid(i).intersects(_solid(j))


func _flat(i: int) -> bool:
	return parts[i].kind in FLAT and not parts[i].has("pack")


## What of a part's area nothing else can share. Large ones may overlap a little.
func _solid(i: int) -> Rect2:
	return area_of(i).grow(-0.1 if Parts.of(parts[i]).has("pads") else -0.6)


## Which copper of the finished board belongs together: a number for each pad and then each track.
## `tracks_` are what is left of the tracks when some were cut.
func made(tracks_ := tracks) -> PackedInt32Array:
	return Copper.made(_json(nets(), tracks_))


## Nets that carry the current for everything. They get wider tracks.
func strong(net: String) -> bool:
	return net in ["3V3", "5V"] or net.rstrip("0123456789") in ["GND", "VIN", "BAT", "VCC"]


## Finds a way for every connection that is still open. Returns how many are left.
func route() -> int:
	var list := nets()
	var wide := {}
	for i in list.size():
		wide[i] = WIDE if strong(list[i]) else THIN
	var r := Copper.route(_json(list, tracks), JSON.stringify(wide))
	for i in range(0, r.tracks.size(), 7):
		var t: PackedFloat64Array = r.tracks.slice(i, i + 7)
		tracks.append({"net": list[int(t[0])], "layer": int(t[1]), "x1": t[2], "y1": t[3], "x2": t[4], "y2": t[5], "w": t[6]})
	for i in range(0, r.vias.size(), 3):
		vias.append({"net": list[int(r.vias[i])], "x": r.vias[i + 1], "y": r.vias[i + 2]})
	touch()
	return r.left


## Takes off the tracks that lead to a part, or to one of its pins, up to the next pad or to where
## they branch.
func loosen(i: int, only := "") -> void:
	var todo := []  # points where a track may go on: [point, how near, layer or -1 for both, net]
	for p in pads():
		if p.part == i and p.net != "" and only in ["", p.pin]:
			todo.append([Vector2(p.x, p.y), maxf(p.w, p.h) / 2, -1 if p.hole > 0.0 else 0, p.net])
	var others := pads().filter(func(p): return p.part != i or only != "" and p.pin != only)
	while todo:
		var at: Array = todo.pop_back()
		var here := func(t: Dictionary) -> bool: return t.net == at[3] and (at[2] < 0 or t.layer == at[2]) and \
			minf(Vector2(t.x1, t.y1).distance_to(at[0]), Vector2(t.x2, t.y2).distance_to(at[0])) <= at[1]
		var on: Array = tracks.filter(here)
		if at.size() > 4 and on.size() > 1:
			continue  # it branches here: the rest still joins something
		for t in on:
			tracks.erase(t)
			var a := Vector2(t.x1, t.y1)
			var far := Vector2(t.x2, t.y2) if a.distance_to(at[0]) <= at[1] else a
			if not others.any(func(p): return p.net == t.net and Vector2(p.x, p.y).distance_to(far) <= maxf(p.w, p.h) / 2):
				todo.append([far, 0.05, t.layer, t.net, "end"])
		for v in vias.duplicate():
			if v.net == at[3] and Vector2(v.x, v.y).distance_to(at[0]) < 0.05:
				vias.erase(v)
				if at.size() > 4:
					todo.append([at[0], 0.05, 1 - at[2], v.net, "end"])
	touch()


## Everything on the board that takes room: its pads and tracks with a little edge, and its parts.
func used() -> Rect2:
	var r := Rect2()
	for p in pads():
		r = _with(r, Rect2(p.x - p.w / 2, p.y - p.h / 2, p.w, p.h).grow(1.0))
	for t in tracks:
		r = _with(r, Rect2(Vector2(t.x1, t.y1), Vector2.ZERO).expand(Vector2(t.x2, t.y2)).grow(t.w / 2 + 0.5))
	for i in parts.size():
		r = _with(r, area_of(i) if antenna(i).size == Vector2.ZERO else _without_antenna(i))
	return r


## Most of a module: the end with the antenna is better off without a board under it.
func _without_antenna(i: int) -> Rect2:
	var all := area_of(i)
	var off := antenna(i)
	var r := Rect2(all.get_center(), Vector2.ZERO)
	for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
		var cut := all.grow_side(side, -(off.size.x if side in [SIDE_LEFT, SIDE_RIGHT] else off.size.y))
		if cut.size.x > 0.0 and cut.size.y > 0.0 and cut.intersection(off).get_area() < 0.2 * off.get_area() and cut.get_area() > r.get_area():
			r = cut
	return r


static func _with(r: Rect2, one: Rect2) -> Rect2:
	return one if r.size == Vector2.ZERO else r.merge(one)


## Moves everything on the board.
func shift(by: Vector2) -> void:
	for d in parts + vias:
		d.x += by.x
		d.y += by.y
	for t in tracks:
		t.x1 += by.x
		t.y1 += by.y
		t.x2 += by.x
		t.y2 += by.y
	touch()


## Makes the board as small as what is on it allows. It keeps its grid.
func shrink() -> void:
	if parts.is_empty():
		return
	var r := used()
	var by := -(r.position / STEP).floor() * STEP
	shift(by)
	w = clampf(ceilf((r.end.x + by.x) * 2.0) / 2.0, LEAST, MOST)
	h = clampf(ceilf((r.end.y + by.y) * 2.0) / 2.0, LEAST, MOST)
	touch()


# ---- from a protoboard

## A design with the parts and connections of a protoboard, everything where it is there.
static func from_board(b: ProtoBoard, name_: String) -> Pcb:
	var c := Pcb.new()
	c.name = name_
	c.w = ceilf(b.size.x * 2000.0) / 2.0
	c.h = ceilf(b.size.z * 2000.0) / 2.0
	# What the board's strips and the wires join.
	var up := {}
	var root := func(s: int) -> int:
		while up.get(s, s) != s:
			s = up[s]
		return s
	for w_ in b.wires:
		if not w_.loose:
			up[root.call(b.strip(Vector2i(w_.c, w_.y)))] = root.call(b.strip(Vector2i(w_.c2, w_.y2)))
	var groups := {}
	var counts := {}
	for d in b.parts:
		if DriveParts.PLUGS.has(d.kind):
			continue  # it hangs on a speed controller, not on the board
		var letter: String = LETTERS.get(d.kind, "U")
		counts[letter] = counts.get(letter, 0) + 1
		var at := b.hole_pos(d.c, d.y) * 1000.0 + Vector3(c.w, 0, c.h) / 2
		var p := {"ref": letter + str(counts[letter]), "kind": d.kind, "x": snappedf(at.x, STEP), "y": snappedf(at.z, STEP), "rot": d.get("rot", 0), "nets": {}}
		for k in ["value", "color"]:
			if d.has(k):
				p[k] = d[k]
		if d.has("c2"):
			var to := Vector2(d.c2 - d.c, d.y2 - d.y)
			p.rot = (0 if to.x > 0 else 2) if absf(to.x) >= absf(to.y) else 1 if to.y > 0 else 3
			p.span = 1 if Parts.INFO[d.kind].get("far", false) else maxi(roundi(to.length()), 1)
		c.parts.append(p)
		var pins := b.pins_of(d)
		for n in pins:
			var g: int = root.call(b.strip(pins[n]))
			if not groups.has(g):
				groups[g] = []
			groups[g].append([p, n])
	var names := {}
	for g in groups.values():
		if g.size() > 1:
			var n := _unused(_name_for(g), names)
			for e in g:
				e[0].nets[e[1]] = n
	for i in c.parts.size():
		if Parts.INFO[c.parts[i].kind].get("far", false):
			c._settle(i)
	return c


# ---- changing it by hand

## Puts in a new part, by the name of its drawer, where there is room. Returns its place in the list.
func add(goods: String) -> int:
	var d := Parts.made(goods)
	d.merge({"ref": _next_ref(d.kind), "x": roundf(w / 2 / STEP) * STEP, "y": roundf(h / 2 / STEP) * STEP, "rot": 0, "nets": {}})
	if not d.has("pack") and Parts.INFO[d.kind].has("leads"):
		d.span = usual_span(d.kind)
	parts.append(d)
	touch()
	# The middle of the part belongs in the middle of the board, not its first pin.
	var off := ((Vector2(w, h) / 2 - area_of(parts.size() - 1).get_center()) / STEP).round() * STEP
	d.x += off.x
	d.y += off.y
	touch()
	var k := parts.size() - 1
	if antenna(k).size.y > 0.0:  # it sticks out over the edge, if there is room
		var top: float = Parts.of(d).pads.reduce(func(a, p): return minf(a, p[2] - p[4] / 2), 0.0)
		var y: float = d.y
		d.y = ceilf((0.5 - top) / STEP) * STEP
		touch()
		if range(k).any(func(j): return _solid(j).intersects(_solid(k))):
			d.y = y
			_settle(k)
		return k
	_settle(k)
	return k


static func usual_span(kind: String) -> int:
	return SPANS.get(kind, 1 if Parts.INFO[kind].get("far", false) else maxi(Parts.INFO[kind].min, 1))


func _next_ref(kind: String) -> String:
	var letter: String = LETTERS.get(kind, "U")
	var n := 1
	while find(letter + str(n)) >= 0:
		n += 1
	return letter + str(n)


func remove(i: int) -> void:
	loosen(i)
	parts.remove_at(i)
	_tidy()


## Joins two pins, and with them everything that each was joined to. Returns the net's name.
func connect_pins(i: int, pin: String, j: int, to: String) -> String:
	var a: String = parts[i].nets.get(pin, "")
	var b: String = parts[j].nets.get(to, "")
	var name_ := a if a != "" else b
	if a == "" and b == "":
		var taken := {}
		for n in nets():
			taken[n] = true
		name_ = _unused(_name_for([[parts[i], pin], [parts[j], to]]), taken)
	elif a != "" and b != "" and a != b:
		# Ground and power keep their names, and a name beats a number.
		var weight := func(n: String) -> int: return 3 if n == "GND" else 2 if strong(n) else 0 if n.trim_prefix("N").is_valid_int() else 1
		name_ = a if weight.call(a) >= weight.call(b) else b
		rename_net(b if name_ == a else a, name_)
	for e in [[i, pin], [j, to]]:
		for p in _twins(parts[e[0]], e[1]):
			parts[e[0]].nets[p] = name_
	touch()
	return name_


## Takes a pin off its net.
func disconnect_pin(i: int, pin: String) -> void:
	for p in _twins(parts[i], pin):
		loosen(i, p)
		parts[i].nets.erase(p)
	_tidy()


## Gives a net another name. If there is one with that name, the two become one.
func rename_net(from: String, to: String) -> void:
	for d in parts:
		for p in d.nets:
			if d.nets[p] == from:
				d.nets[p] = to
	for t in tracks + vias:
		if t.net == from:
			t.net = to
	touch()


## All pads that belong to the same pin of a part, itself first.
static func _twins(d: Dictionary, pin: String) -> Array:
	var twins: Dictionary = Parts.of(d).get("twins", {})
	var main: String = twins.get(pin, pin)
	return [main] + twins.keys().filter(func(k): return twins[k] == main)


## Forgets nets that only one pin is left on, with their tracks.
func _tidy() -> void:
	var ends := {}
	for d in parts:
		for p in d.nets:
			if not Parts.of(d).get("twins", {}).has(p):
				ends[d.nets[p]] = ends.get(d.nets[p], 0) + 1
	for d in parts:
		for p in d.nets.keys():
			if ends.get(d.nets[p], 0) < 2:
				d.nets.erase(p)
	tracks = tracks.filter(func(t): return ends.get(t.net, 0) > 1)
	vias = vias.filter(func(v): return ends.get(v.net, 0) > 1)
	touch()


## Swaps a part for its small version, or with "" for the one with legs. Its middle stays in place.
func repack(i: int, pack: String) -> void:
	var d: Dictionary = parts[i]
	var was := area_of(i).get_center()
	loosen(i)
	for p in Parts.of(d).get("twins", {}):
		d.nets.erase(p)
	d.erase("pack")
	d.erase("span")
	if pack != "":
		d.pack = pack
	elif Parts.INFO[d.kind].has("leads"):
		d.span = usual_span(d.kind)
	for p in d.nets.keys():
		for t in _twins(d, p):
			d.nets[t] = d.nets[p]
	var values: Array = Parts.of(d).get("values", [])
	if values and not values.any(func(v): return is_equal_approx(v, d.value)):
		values = values.duplicate()
		values.sort_custom(func(a, b): return absf(log(a / d.value)) < absf(log(b / d.value)))
		d.value = values[0]
	touch()
	var off := ((was - area_of(i).get_center()) / STEP).round() * STEP
	d.x += off.x
	d.y += off.y
	touch()


## Every part that comes in a small version gets it. Returns how many that were.
func repack_all() -> int:
	var n := 0
	for i in parts.size():
		if not parts[i].has("pack") and Parts.packs(parts[i].kind):
			repack(i, Parts.packs(parts[i].kind)[0])
			n += 1
	return n


## Puts a connector where something's wires would be soldered on.
func give_socket(i: int, socket: String) -> void:
	var d: Dictionary = parts[i]
	var info: Dictionary = Parts.INFO[d.kind]
	var from: Array = info.leads if info.has("leads") else info.pins.map(func(p): return p[0])
	var was := area_of(i).get_center()
	loosen(i)
	var nets_ := {}
	for k in from.size():
		if d.nets.has(from[k]):
			nets_[Parts.INFO[socket].pins[k][0]] = d.nets[from[k]]
	parts[i] = {"ref": _next_ref(socket), "kind": socket, "x": d.x, "y": d.y, "rot": d.rot, "nets": nets_}
	touch()
	var off := ((was - area_of(i).get_center()) / STEP).round() * STEP
	parts[i].x += off.x
	parts[i].y += off.y
	_settle(i)


static func _unused(want: String, names: Dictionary) -> String:
	var n := want
	var i := 1 if want == "N" else 2
	while names.has(n) or n == "N":
		n = want + str(i)
		i += 1
	names[n] = true
	return n


## What to call a connection, by what is on it: power first, then what the modules call it, then the
## chip's pin.
static func _name_for(pins: Array) -> String:
	const SIGNALS := ["SDA", "SCL", "SCK", "MOSI", "MISO", "CS", "CSN", "CE", "RST", "TRIG", "ECHO", "DIN", "DATA", "IRQ", "DIO0", "CLK", "DT", "SW", "STEP", "DIR", "SER", "RCLK", "SRCLK"]
	var labels := {}
	var chip := ""
	for e in pins:
		var l := Parts.pin_label(e[1])
		labels[l] = true
		if Parts.INFO[e[0].kind].get("chip", false):
			chip = l if chip == "" else chip
	if labels.has("VBUS"):
		return "5V"
	for l in ["GND", "3V3", "5V", "VIN"]:
		if labels.has(l) and (l == "GND" or chip != "" or l != "VIN"):
			return l
	for e in pins:
		if e[1] == "OUT" and e[0].kind in ["ld1117", "ap2112", "lm7805"]:
			return "5V" if e[0].kind == "lm7805" else "3V3"
	for e in pins:
		if e[0].kind in ["lipo", "batt9v", "psu", "jst"]:
			return "GND" if e[1] == "-" else "BAT"
	for l in SIGNALS:
		if labels.has(l):
			return l
	if chip != "":
		return "IO" + chip if chip.is_valid_int() else chip
	return "N"


## Moves a part to the nearest place where it is on the board and clear of everything else, if there
## is one. Leads that ran far across a protoboard end side by side here, where something else may be.
func _settle(i: int) -> void:
	var d: Dictionary = parts[i]
	touch()
	var board := Rect2(0, 0, w, h).grow(-1.5)
	var mine := area_of(i)
	var solid := _solid(i)
	var pins := pads().filter(func(p): return p.part != i).map(func(p): return Rect2(p.x - p.w / 2, p.y - p.h / 2, p.w, p.h))
	var others := range(parts.size()).filter(func(j): return j != i and not _flat(j)).map(_solid)
	var best := INF
	var by := Vector2.ZERO
	var reach := ceili(maxf(w, h) / STEP)
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var to := Vector2(dx, dy) * STEP
			if to.length() >= best or not board.encloses(Rect2(mine.position + to, mine.size)):
				continue
			var here := Rect2(mine.position + to, mine.size).grow(0.5)
			var hard := Rect2(solid.position + to, solid.size)
			if pins.any(func(r): return here.intersects(r)) or not _flat(i) and others.any(func(r): return hard.intersects(r)):
				continue
			best = to.length()
			by = to
	d.x += by.x
	d.y += by.y
	touch()


# ---- what a bare chip needs around it

## What a bare chip is still missing to run and to take a sketch, as [what, how to add it].
func lacks(i: int) -> Array:
	var d: Dictionary = parts[i]
	if not Parts.INFO[d.kind].get("bare", false):
		return []
	var avr: bool = d.kind == "atmega"
	var plus := Parts.power_pin(d.kind)
	var reset := "RESET" if avr else "EN"
	var boot: String = {"atmega": "", "c3wroom": "IO9", "wroom32": "IO0"}[d.kind]
	var out := []
	if avr:
		for two in [["AVCC", plus], ["GND2", "GND"]]:
			if not _same(i, two[0], i, two[1]):
				out.append(["%s joined to %s" % [two[0] if two[0] != "GND2" else "its other GND", two[1]], func(): connect_pins(i, two[1], i, two[0])])
	if not _between(i, plus, reset, "resistor").any(func(v): return v >= 1e3 and v <= 1e5):
		out.append(["10 k from %s to %s, or it stays off" % [reset, plus], _put.bind(i, "resistor", 1e4, plus, reset)])
	if not avr and _between(i, reset, "GND", "capacitor").is_empty():
		out.append(["1 uF from EN to GND, to start only when its supply is steady", _put.bind(i, "capacitor", 1e-6, reset, "GND")])
	var store: float = _between(i, plus, "GND", "capacitor").reduce(func(a, v): return a + v, 0.0)
	if store < (4e-8 if avr else 4e-6):
		out.append([("100 nF from %s to GND, close to it" if avr else "10 uF from %s to GND, close to it") % plus, _put.bind(i, "capacitor", 1e-7 if avr else 1e-5, plus, "GND")])
	if avr:
		if _between(i, "XTAL1", "XTAL2", "crystal").is_empty():
			out.append(["a crystal between XTAL1 and XTAL2", _put.bind(i, "crystal", 0.0, "XTAL1", "XTAL2")])
		for x in ["XTAL1", "XTAL2"]:
			if not _between(i, x, "GND", "capacitor").any(func(v): return v < 1e-10):
				out.append(["22 pF from %s to GND" % x, _put.bind(i, "capacitor", 2.2e-11, x, "GND")])
	else:
		if _between(i, boot, "GND", "button").is_empty():
			out.append(["a button from %s to GND, to hold when a sketch is due" % boot, _put.bind(i, "button", 0.0, boot, "GND")])
	if _between(i, reset, "GND", "button").is_empty():
		out.append(["a button from %s to GND, to restart it" % reset, _put.bind(i, "button", 0.0, reset, "GND")])
	var ways: Array = [["TX1", "RX0"]] if avr else [["TXD", "RXD"]] if d.kind == "wroom32" else [["TXD", "RXD"], ["IO18", "IO19"]]
	var into := func(o: Dictionary) -> bool: return o.kind in ["serial", "usb"] or o.kind.begins_with("header")
	if not ways.any(func(two): return two.all(func(p): return _on_net_of(i, p).any(func(e): return into.call(parts[e[0]])))):
		out.append(["a way in for sketches: %s" % ("a USB socket on IO18 and IO19" if d.kind == "c3wroom" else "6 pins for a serial adapter"), _give_way_in.bind(i)])
	if not _on_net_of(i, plus).any(func(e): return _feeds(parts[e[0]], e[1])):
		out.append(["something that feeds %s" % plus, _give_supply.bind(i)])
	return out


## Adds everything that `lacks` names. Returns how many parts that were.
func give(i: int) -> int:
	var before := parts.size()
	for k in 20:
		var all := lacks(i)
		if all.is_empty():
			break
		all[0][1].call()
	for k in range(before, parts.size()):
		if parts[k].kind == "usb":
			_to_the_edge(k)
	return parts.size() - before


## Moves a USB socket down until its mouth is level with the lowest thing on the board, where the board
## will end and the cable gets to it.
func _to_the_edge(k: int) -> void:
	var was := Vector2(parts[k].x, parts[k].y)
	var lowest := used().end.y
	parts[k].y += lowest - area_of(k).end.y
	for i in 60:  # to one side and the other, further and further
		parts[k].x = was.x + (i + 1) / 2 * STEP * (1 if i % 2 else -1)
		touch()
		if not _crowded(k):
			return
	parts[k].x = was.x
	parts[k].y = was.y
	touch()


## Every other pin on the net of a pin: [part, pin].
func _on_net_of(i: int, pin: String) -> Array:
	var net: String = parts[i].nets.get(pin, "")
	var out := []
	for k in parts.size() if net != "" else 0:
		for p in parts[k].nets:
			if parts[k].nets[p] == net and (k != i or p != pin):
				out.append([k, p])
	return out


func _same(i: int, pin: String, j: int, to: String) -> bool:
	return parts[i].nets.get(pin, "") != "" and parts[i].nets.get(pin) == parts[j].nets.get(to)


## The values of the parts of a kind from one pin of a chip to another.
func _between(i: int, pin: String, to: String, kind: String) -> Array:
	var a: String = parts[i].nets.get(pin, "")
	var b: String = parts[i].nets.get(to, "")
	if a == "" or b == "":
		return []
	return parts.filter(func(d):
		return d.kind == kind and d.nets.values().has(a) and d.nets.values().has(b)).map(func(d): return d.get("value", 0.0))


## Whether a part may bring plus to a net through this pin. For pins and terminals nobody knows.
static func _feeds(d: Dictionary, pin: String) -> bool:
	return pin in ["+", "OUT", "VBUS"] and d.kind != "buzzer" or d.kind.begins_with("header") or d.kind == "screw" or pin in ["5V", "3V3"] and not Parts.INFO[d.kind].get("bare", false)


## Puts a part with two ends between two pins of a chip, near the first one.
func _put(i: int, kind: String, value: float, pin: String, to: String) -> int:
	var k := _add_near(i, kind, pin)
	if value > 0.0:
		parts[k].value = value
	var ends: Array = ["A1", "B1"] if kind == "button" else Parts.INFO[kind].leads
	connect_pins(i, pin, k, ends[0])
	connect_pins(i, to, k, ends[1])
	return k


## Puts a part next to a pin of a chip, or of something else, as a small one if the chip is small. The
## board grows when it is full.
func _add_near(i: int, kind: String, pin: String, by := -1) -> int:
	var small := Parts.packs(kind)
	var k := add(small[0] if small and Parts.of(parts[i]).get("smd", false) else kind)
	var at := pads().find_custom(func(p): return p.part == (i if by < 0 else by) and p.pin == pin)
	var off := ((Vector2(pads()[at].x, pads()[at].y) - area_of(k).get_center()) / STEP).round() * STEP
	parts[k].x += off.x
	parts[k].y += off.y
	_settle(k)
	while _crowded(k) and w < MOST:
		w = minf(w + 5.0, MOST)
		h = minf(h + 5.0, MOST)
		_settle(k)
	return k


func _crowded(k: int) -> bool:
	var mine := area_of(k)
	return not Rect2(0, 0, w, h).encloses(mine) or range(parts.size()).any(func(j): return j != k and _solid(j).intersects(mine))


## A USB socket for the chip that has USB itself, and pins for a serial adapter for the others.
func _give_way_in(i: int) -> void:
	if parts[i].kind == "c3wroom":
		var s := _add_near(i, "usb", "IO19")
		for p in [["IO18", "D-"], ["IO19", "D+"], ["GND", "GND"]]:
			connect_pins(i, p[0], s, p[1])
		return
	var avr: bool = parts[i].kind == "atmega"
	var j := _add_near(i, "header6", "TX1" if avr else "TXD")
	for p in ([["TX1", "2"], ["RX0", "3"], ["VCC", "4"], ["GND", "5"]] if avr else [["TXD", "2"], ["RXD", "3"], ["GND", "5"]]):
		connect_pins(i, p[0], j, p[1])
	if avr:  # the adapter restarts the chip through this one, and no button has to be pressed
		var c := _add_near(i, "capacitor", "1", j)
		parts[c].value = 1e-7
		connect_pins(j, "1", c, "1")
		rename_net(parts[j].nets["1"], "DTR")
		connect_pins(i, "RESET", c, "2")


## A regulator from whatever 5 V there are to the 3.3 V of a module.
func _give_supply(i: int) -> void:
	if parts[i].kind == "atmega":
		var j := _add_near(i, "header3", "VCC")
		connect_pins(i, "VCC", j, "1")
		connect_pins(i, "GND", j, "2")
		return
	var r := _add_near(i, "ap2112", "3V3")
	connect_pins(i, "3V3", r, "OUT")
	connect_pins(i, "GND", r, "GND")
	connect_pins(r, "IN", r, "EN")
	for k in parts.size():
		var pin := "VBUS" if parts[k].kind == "usb" else "4" if parts[k].kind == "header6" and _same(i, "TXD", k, "2") else ""
		if pin != "" and (pin == "VBUS" or not parts[k].nets.has(pin)):
			connect_pins(k, pin, r, "IN")
			rename_net(parts[k].nets[pin], "5V")
	var c := _add_near(i, "capacitor", "IN", r)
	parts[c].value = 1e-6
	connect_pins(r, "IN", c, "1")
	connect_pins(r, "GND", c, "2")


# ---- saving

func to_save() -> Dictionary:
	return {"name": name, "w": w, "h": h, "color": color, "thick": thick, "fill": fill, "version": version,
		"parts": parts.duplicate(true), "tracks": tracks.duplicate(true), "vias": vias.duplicate(true)}


static func from_save(s: Dictionary) -> Pcb:
	var c := Pcb.new()
	c.name = str(s.get("name", "Circuit"))
	c.w = clampf(s.get("w", 50.0), LEAST, MOST)
	c.h = clampf(s.get("h", 40.0), LEAST, MOST)
	c.color = s.get("color", "green") if COLORS.has(s.get("color")) else "green"
	c.thick = s.get("thick", 1.6)
	c.fill = s.get("fill", true)
	c.version = int(s.get("version", 0))
	# A later version of the game may have parts this one doesn't know.
	c.parts = s.get("parts", []).filter(func(d): return Parts.INFO.has(d.kind) and Parts.INFO.has(d.get("pack", d.kind))).duplicate(true)
	for d in c.parts:
		d.rot = int(d.rot)
		if d.has("span"):
			d.span = int(d.span)
	c.tracks = s.get("tracks", []).duplicate(true)
	for t in c.tracks:
		t.layer = int(t.layer)
	c.vias = s.get("vias", []).duplicate(true)
	return c


## The same for boards that are the same, whenever they were ordered.
static func key(design: Dictionary) -> String:
	return JSON.stringify(design, "", true).md5_text().left(12)


## Keeps a design as it is, and returns what the post calls boards made of it.
static func freeze(design: Dictionary) -> String:
	var goods := "pcb:" + key(design)
	frozen[goods] = design
	return goods


# ---- the folder with the player's designs

static func files() -> Array:
	var out := Array(DirAccess.get_files_at(Paths.circuits())).filter(func(f): return f.get_extension() == "json").map(func(f): return f.get_basename())
	out.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) < 0)
	return out


static func file_of(name_: String) -> String:
	return Paths.circuits().path_join(name_.validate_filename() + ".json")


## Null when there is none, or it can't be read.
static func open(name_: String) -> Pcb:
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(file_of(name_))) if FileAccess.file_exists(file_of(name_)) else null
	if not d is Dictionary or not d.has("parts"):
		return null
	var c := from_save(d)
	c.name = name_
	return c


func store() -> void:
	var f := FileAccess.open(file_of(name), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(to_save(), " "))


## A name no design has yet: "Circuit 1", "Circuit 2".
static func new_name() -> String:
	var all := files()
	var i := 1
	while all.has("Circuit %d" % i):
		i += 1
	return "Circuit %d" % i
