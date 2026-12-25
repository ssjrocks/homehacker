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
	"touch": "SW", "pot": "RV", "lipo": "BT", "batt9v": "BT", "psu": "BT", "motor": "M", "servo": "M", "stepper": "M", "nema17": "M",
	"buzzer": "BZ", "ribbon": "J", "keypad": "J", "uno": "J",
}
## These lie next to the board: only their pins take up room on it.
const OFF_BOARD := ["lipo", "batt9v", "psu", "motor", "stepper", "nema17", "servo", "uno", "keypad"]
## So flat that a module on its pins fits over them.
const FLAT := ["resistor", "diode"]

static var frozen := {}  ## designs as they were ordered, by their goods, for as long as they are in the post
static var _bodies := {}  ## by kind and span

var name := "Circuit"
var w := 50.0
var h := 40.0
var color := "green"
var thick := 1.6
var fill := true  ## ground copper on all that is free on the back
var version := 0  ## how often it was ordered
var parts: Array = []  ## of {ref, kind, value, color, x, y, rot, span, nets: pin to net name}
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


## A part's pads around its first pin, unturned.
static func footprint(kind: String, span := 1) -> Array:
	var out := []
	var info: Dictionary = Parts.INFO[kind]
	var pins: Array = [[info.leads[0], 0, 0], [info.leads[1], span, 0]] if info.has("leads") else info.pins
	for p in pins:
		out.append({"pin": p[0], "x": p[1] * P, "y": p[2] * P, "w": 1.7, "h": 1.7, "round": not out.is_empty(), "hole": 1.0})
	return out


## The area a part covers around its first pin, unturned.
static func body(kind: String, span := 1) -> Rect2:
	var key := "%s %d" % [kind, span]
	if not _bodies.has(key):
		var r := Rect2()
		for p in footprint(kind, span):
			var one := Rect2(p.x - p.w / 2, p.y - p.h / 2, p.w, p.h)
			r = one if r.size == Vector2.ZERO else r.merge(one)
		if not kind in OFF_BOARD:
			var m := Parts.build({"kind": kind, "c": 0, "y": 0, "c2": span, "y2": 0, "rot": 0, "value": Parts.INFO[kind].get("value", 0.0)})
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
			for f in footprint(d.kind, d.get("span", 1)):
				var at := Vector2(d.x, d.y) + turned(Vector2(f.x, f.y), d.rot)
				var lies: bool = d.rot % 2 == 1
				_pads.append({"part": i, "pin": f.pin, "net": d.nets.get(f.pin, ""), "x": at.x, "y": at.y, "w": f.h if lies else f.w, "h": f.w if lies else f.h,
					"round": f.round, "hole": f.hole})
	return _pads


func area_of(i: int) -> Rect2:
	var d: Dictionary = parts[i]
	var r := body(d.kind, d.get("span", 1))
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
	var t: String = Parts.INFO[d.kind].name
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
		m += Parts.INFO[d.kind].mass
	return m


## Dollars for so many of them: something for setting up the machines, and the rest by size.
func price(count: int) -> float:
	var sum := 2.0 + 0.045 * w * h / 100.0 * count
	sum += 0.0 if color == "green" else 1.0
	sum += 0.0 if thick > 1.5 else 1.5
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
## missing, "faults" has {what, at, text}.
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
	_state = {"open": open, "faults": faults}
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
	if parts[i].kind in FLAT or parts[j].kind in FLAT:
		return false
	return area_of(i).grow(-0.6).intersects(area_of(j).grow(-0.6))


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


## Takes off the tracks that lead to a part, up to the next pad or to where they branch.
func loosen(i: int) -> void:
	var todo := []  # points where a track may go on: [point, how near, layer or -1 for both, net]
	for p in pads():
		if p.part == i and p.net != "":
			todo.append([Vector2(p.x, p.y), maxf(p.w, p.h) / 2, -1 if p.hole > 0.0 else 0, p.net])
	var others := pads().filter(func(p): return p.part != i)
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
		r = _with(r, area_of(i))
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
	c._unstack()
	return c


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
	for l in ["GND", "3V3", "5V", "VIN"]:
		if labels.has(l) and (l == "GND" or chip != "" or l != "VIN"):
			return l
	for e in pins:
		if e[0].kind in ["lipo", "batt9v", "psu"]:
			return "GND" if e[1] == "-" else "BAT"
	for l in SIGNALS:
		if labels.has(l):
			return l
	if chip != "":
		return "IO" + chip if chip.is_valid_int() else chip
	return "N"


## Leads that ran far across the protoboard now end side by side, where something else may be: such
## a part moves to the nearest free place.
func _unstack() -> void:
	for i in parts.size():
		var d: Dictionary = parts[i]
		if not Parts.INFO[d.kind].get("far", false):
			continue
		var at := Vector2(d.x, d.y)
		var best := INF
		for dy in range(-20, 21):
			for dx in range(-30, 31):
				var to := at + Vector2(dx, dy) * STEP
				if to.distance_to(at) < best:
					d.x = to.x
					d.y = to.y
					touch()
					if _free(i):
						best = to.distance_to(at)
						d.fits = to
		var to: Vector2 = d.get("fits", at)
		d.erase("fits")
		d.x = to.x
		d.y = to.y
		touch()


## True when a part's pads are on the board and clear of all others.
func _free(i: int) -> bool:
	var board := Rect2(0, 0, w, h).grow(-1.5)
	var mine := area_of(i)
	if not board.encloses(mine):
		return false
	for p in pads():
		if p.part != i and mine.grow(0.8).has_point(Vector2(p.x, p.y)):
			return false
	return range(parts.size()).all(func(j): return j == i or not clash(i, j))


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
	c.parts = s.get("parts", []).filter(func(d): return Parts.INFO.has(d.kind)).duplicate(true)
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
