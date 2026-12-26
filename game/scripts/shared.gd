class_name Shared
extends RefCounted
## One build in one file, to give to somebody else: a board with its sketches, or a rocket.
##
## What comes in is a stranger's file, so nothing in it is used as it is. read() looks for what it knows, checks
## every number and every name, and puts the build together anew from that. When anything is wrong, `trouble` says
## what, and everything else in here stays empty.

const END := "homehack"  ## behind the dot of the file's name
const VERSION := 1
const LEADS := ["bat", "mot"]  ## what is plugged into a speed controller
const MOST_BYTES := 1_000_000
const MOST_CODE := 100_000  ## characters in one file of a sketch
const MOST_PARTS := 200
const MOST_WIRES := 600
const MOST_TRACKS := 4000
const NOT_ONE := "This isn't a build from Homehacker, or it was damaged on its way here."
const NONSENSE := "Something in this file makes no sense (%s). It was damaged, or somebody has tampered with it."
## The compiler gets these names in its commands. `\z` is the real end: `$` would let a line break through.
const NAME := "^[A-Za-z0-9_][A-Za-z0-9_-]{0,47}\\z"
const FILE := "^[A-Za-z0-9_][A-Za-z0-9_-]{0,47}\\.(ino|h|cpp)\\z"
## What isn't seen on the screen, or turns the order of the letters around.
const UNSEEN := "[\\x{00}-\\x{08}\\x{0b}-\\x{1f}\\x{7f}-\\x{9f}\\x{200b}-\\x{200f}\\x{2028}-\\x{202e}\\x{2066}-\\x{2069}\\x{feff}]"

static var seen := {}  ## builds with a picture, by the name Photo knows them by

var what := ""  ## "board", "pcb" or "rocket"
var name := ""
var note := ""
var size := ""  ## a protoboard's, of ProtoBoard.SIZES
var parts: Array = []  ## as ProtoBoard.add_part takes them; a chip may have "sketch", one of `sketches`
var wires: Array = []  ## of [c, y, c2, y2, color]
var design := {}  ## of a circuit board, as Pcb has it, or of a rocket
var chips := {}  ## on a circuit board: which of the sketches goes into which part, by its ref
var sketches := {}  ## name to {file name: text}
var trouble := ""


# ---- making one

## `runs` has the name of the sketch for each chip that gets one, by the chip's id.
static func from_board(b: ProtoBoard, name_: String, note_: String, runs: Dictionary) -> Shared:
	var s := Shared.new()
	s.name = name_
	s.note = note_
	var called := {}
	for id in runs:
		called[id] = s._take_sketch(runs[id])
	if b is CircuitBoard:
		s.what = "pcb"
		s.design = b.design.duplicate(true)
		for id in called:
			if b.find(id).has("ref"):  # what is only plugged in isn't part of the design
				s.chips[b.find(id).ref] = called[id]
		return s
	s.what = "board"
	s.size = b.which
	for d in b.parts:
		var p := {}
		for k in ["kind", "c", "y", "rot", "c2", "y2", "value", "color", "input", "volts", "amps"]:
			if d.has(k):
				p[k] = d[k]
		if called.has(d.id):
			p.sketch = called[d.id]
		if d.kind in DriveParts.CONTROLLERS:
			p.swap = d.get("swap", false)
			for way in LEADS:  # which part of the list it is, from 1 on: numbers of parts are different on another board
				if d.has(way):  # 0 when the player pulled it out; without one the game plugs in what it finds
					p[way] = b.parts.find_custom(func(o): return o.id == d[way]) + 1
		s.parts.append(p)
	for w in b.wires:
		s.wires.append([w.c, w.y, w.c2, w.y2, w.color])
	return s


static func from_rocket(design_: Dictionary, name_: String, note_: String) -> Shared:
	var s := Shared.new()
	s.what = "rocket"
	s.name = name_
	s.note = note_
	s.design = design_.duplicate(true)
	# What came out of a printer is only there. The usual fins and nose stand in for it.
	s.design.merge({"nose_part": "", "bay_part": ""}, true)
	for t in s.design.stages:
		t.merge({"fin_part": "", "lost": []}, true)
	return s


static func has_prints(design_: Dictionary) -> bool:
	return design_.get("nose_part", "") + design_.get("bay_part", "") != "" or design_.stages.any(func(t): return t.get("fin_part", "") != "")


## Puts a sketch of the player's into the file, and returns its name there.
func _take_sketch(from: String) -> String:
	var to := RegEx.create_from_string("[^A-Za-z0-9_-]").sub(from, "_", true).lstrip("-").left(40)
	var files := {}
	var dir := Paths.sketches().path_join(from)
	for f in DirAccess.get_files_at(dir):
		if f == from + ".ino":
			files[to + ".ino"] = FileAccess.get_file_as_string(dir.path_join(f))
		elif _matches(FILE, f) and f.to_lower() != "build_opt.h":
			files[f] = FileAccess.get_file_as_string(dir.path_join(f))
	sketches[to] = files
	return to


func to_text() -> String:
	var out := {"about": "A build from the game Homehacker. Put this file into the game's downloads folder, or drop it on the game's window.",
		"homehacker": VERSION, "what": what, "name": name, "note": note}
	match what:
		"board": out.merge({"size": size, "parts": parts, "wires": wires})
		"pcb": out.merge({"design": design, "chips": chips})
		"rocket": out.design = design
	if sketches:
		out.sketches = sketches
	return JSON.stringify(out, " ", false, true)


## Writes the file into the downloads. Returns its name, or "" with the reason in `trouble`. Never writes over
## another one.
func save() -> String:
	var text := to_text()
	trouble = read(text).trouble  # what this game wouldn't open, nobody else's would
	if trouble:
		return ""
	# Pressed twice, it is still one file.
	if FileAccess.get_file_as_string(Paths.downloads().path_join(file_name(name) + "." + END)) == text:
		return file_name(name) + "." + END
	var file := unused(file_name(name), func(n): return FileAccess.file_exists(Paths.downloads().path_join(n + "." + END))) + "." + END
	var f := FileAccess.open(Paths.downloads().path_join(file), FileAccess.WRITE)
	if f == null:
		trouble = "The file can't be written: %s." % error_string(FileAccess.get_open_error())
		return ""
	f.store_string(text)
	return file


static func file_name(from: String) -> String:
	var n := from.validate_filename().lstrip(". ").strip_edges()
	return n if n else "Build"


## The name, or with a number behind it when that is taken.
static func unused(name_: String, taken: Callable, gap := " ") -> String:
	var n := 2
	var out := name_
	while taken.call(out):
		out = "%s%s%d" % [name_, gap, n]
		n += 1
	return out


# ---- reading one

static func open(path: String) -> Shared:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null or f.get_length() > MOST_BYTES:
		var s := Shared.new()
		s.trouble = "This file is far too large for a build." if f else "This file can't be read."
		return s
	return read(f.get_buffer(f.get_length()).get_string_from_utf8())


static func read(text: String) -> Shared:
	var s := Shared.new()
	s._read(text)
	if s.trouble:
		var out := Shared.new()
		out.trouble = s.trouble
		return out
	return s


func _read(text: String) -> void:
	var j := JSON.new()
	if text.length() > MOST_BYTES or j.parse(text) != OK or not j.data is Dictionary:
		return _no(NOT_ONE)
	var d: Dictionary = j.data
	var v: Variant = d.get("homehacker")
	if not v is float or not v >= 1.0:
		return _no(NOT_ONE)
	if v > VERSION:
		return _no("This was made with a newer version of the game. Update yours, and it will open.")
	what = _one(d, "what", ["board", "pcb", "rocket"])
	name = _text(d, "name", 40).lstrip(". ")
	if name == "":
		name = "Build"
	note = _text(d, "note", 600, true)
	if trouble:
		return
	_read_sketches(d)
	match what:
		"board": _read_board(d)
		"pcb": _read_circuit(d)
		"rocket": _read_rocket(_dict(d, "design"))


func _read_board(d: Dictionary) -> void:
	size = _one(d, "size", ProtoBoard.SIZES.keys())
	if trouble:
		return
	var kinds := _kinds(false)
	for p in _list(d, "parts", MOST_PARTS):
		var n := {"kind": _one(p, "kind", kinds), "c": _whole(p, "c", 0, 99), "y": _whole(p, "y", 0, 99)}
		if trouble:
			return
		var info: Dictionary = Parts.INFO[n.kind]
		if info.has("leads"):
			n.c2 = _whole(p, "c2", 0, 99)
			n.y2 = _whole(p, "y2", 0, 99)
			var far := Vector2(n.c2 - n.c, n.y2 - n.y).length()
			if far < info.min or far > 8.5 and not info.get("far", false):
				return _no(NONSENSE % "legs that don't reach")
		else:
			n.rot = _whole(p, "rot", 0, 3, 0)
		_worth(p, n)
		_settings(p, n)
		if p.has("sketch"):
			n.sketch = _one(p, "sketch", sketches.keys())
		parts.append(n)
	var driven := []
	for n in parts:
		for way in LEADS:
			var at: int = n.get(way, 0)
			if at > parts.size() or at > 0 and not parts[at - 1].kind in (DriveParts.PACKS if way == "bat" else ["motor380"]) or at in driven:
				return _no(NONSENSE % "a speed controller")
			if at and way == "mot":
				driven.append(at)
	for w in _list(d, "wires", MOST_WIRES, TYPE_ARRAY):
		if w.size() != 5:
			return _no(NONSENSE % "wires")
		var n := []
		for i in 4:
			n.append(_whole({"wire": w[i]}, "wire", 0, 99))
		n.append(_one({"color": w[4]}, "color", ProtoBoard.WIRE_COLORS.keys()))
		wires.append(n)
	if trouble:
		return
	var b := ProtoBoard.new(size)  # only to see whether all of it has room
	var holes := []
	for p in parts:
		holes.append_array(b.pins_of(p).values())
	for w in wires:
		holes.append_array([Vector2i(w[0], w[1]), Vector2i(w[2], w[3])])
	if not holes.all(func(h): return b.has_hole(h.x, h.y)):
		_no(NONSENSE % "something beside the board")
	elif not lay(b):
		_no(NONSENSE % "two things in the same hole")
	b.free()


## Puts all of it on an empty board of its size. False when something doesn't fit.
func lay(b: ProtoBoard) -> bool:
	var ok := true
	var ids := [0]
	for p in parts:
		var n: Dictionary = p.duplicate()
		n.erase("sketch")  # the chip on the bench is a new one
		for way in LEADS:
			n.erase(way)
		ids.append(b.add_part(n))
		ok = ids[-1] > 0 and ok
	if not ok:
		return false
	for i in parts.size():
		for way in LEADS:
			if parts[i].has(way):
				b.find(ids[i + 1])[way] = ids[parts[i][way]]
	b.rebuild()
	for w in wires:
		ok = b.add_wire(Vector2i(w[0], w[1]), Vector2i(w[2], w[3]), w[4]) > 0 and ok
	return ok


func _read_circuit(all: Dictionary) -> void:
	var d := _dict(all, "design")
	var c := {"name": name, "w": _num(d, "w", Pcb.LEAST, Pcb.MOST), "h": _num(d, "h", Pcb.LEAST, Pcb.MOST), "color": _one(d, "color", Pcb.COLORS.keys(), "green"),
		"thick": _near(d, "thick", Pcb.THICKS, 1.6), "fill": _flag(d, "fill", true), "version": 0, "parts": [], "tracks": [], "vias": []}
	var kinds := _kinds(true)
	var refs := {}
	var nets := {}
	for p in _list(d, "parts", MOST_PARTS):
		var n := {"ref": _text(p, "ref", 8), "kind": _one(p, "kind", kinds), "x": _num(p, "x", -50, Pcb.MOST + 50), "y": _num(p, "y", -50, Pcb.MOST + 50),
			"rot": _whole(p, "rot", 0, 3, 0), "nets": {}}
		if trouble:
			return
		if refs.has(n.ref) or not _matches("^[A-Z]{1,3}[0-9]{1,4}\\z", n.ref):
			return _no(NONSENSE % "names of parts")
		refs[n.ref] = true
		if p.has("pack"):
			n.pack = _one(p, "pack", Parts.packs(n.kind))
			if trouble:
				return
		if p.has("span"):
			n.span = _whole(p, "span", 1, 60)
		_worth(p, n)
		var pins := Pcb.footprint(n).map(func(f): return f.pin)
		var on := _dict(p, "nets", {})
		for pin in on:
			var net := _text(on, pin, 24)
			if not pin in pins or net == "":
				return _no(NONSENSE % "pins")
			n.nets[pin] = net
			nets[net] = true
		c.parts.append(n)
	for t in _list(d, "tracks", MOST_TRACKS):
		var n := {"net": _text(t, "net", 24), "layer": _whole(t, "layer", 0, 1), "w": _num(t, "w", 0.1, 10)}
		for k in ["x1", "y1", "x2", "y2"]:
			n[k] = _num(t, k, -5, Pcb.MOST + 5)
		if nets.has(n.net):
			c.tracks.append(n)
	for v in _list(d, "vias", MOST_TRACKS):
		var n := {"net": _text(v, "net", 24), "x": _num(v, "x", -5, Pcb.MOST + 5), "y": _num(v, "y", -5, Pcb.MOST + 5)}
		if nets.has(n.net):
			c.vias.append(n)
	design = c
	var goes := _dict(all, "chips", {})
	for ref in goes:
		if not refs.has(ref):
			return _no(NONSENSE % "chips")
		chips[ref] = _one(goes, ref, sketches.keys())


func _read_rocket(d: Dictionary) -> void:
	var usual := Rocketry.new_stage()
	var stages := []
	for t in _list(d, "stages", Rocketry.MOST_STAGES):
		var n := {"body": _one(t, "body", Rocketry.BODIES.keys())}
		if trouble:
			return
		var tube := Rocketry.is_tube(n)
		n.liquid = _one(t, "liquid", Rocketry.LIQUIDS.keys(), usual.liquid)
		n.fill = 0.0 if tube else _num(t, "fill", 0.0, Rocketry.BODIES[n.body].volume, 0.0)
		n.nozzle = _one(t, "nozzle", [""] + Rocketry.NOZZLES.keys(), "")
		n.motor = _one(t, "motor", [""] + Rocketry.motors_for(n.body), "")
		n.delay = _whole(t, "delay", 0, 60, usual.delay)
		n.fins = _whole(t, "fins", 0, 4, usual.fins)
		n.fin_size = _num(t, "fin_size", 0.5, 1.5, usual.fin_size)
		n.fin_part = _one(t, "fin_part", [""], "")
		n.lost = []
		n.wait = _num(t, "wait", 0.0, 5.0, 0.0)
		n.color = _whole(t, "color", 0, Rocketry.COLORS.size() - 1, 0)
		if n.motor and not trouble and not n.delay in Rocketry.MOTORS[n.motor].delays:
			_no(NONSENSE % "delay")
		stages.append(n)
	if stages.is_empty():
		return _no(NONSENSE % "a rocket without a body")
	design = {"stages": stages, "pressure": 0.0, "nose_cone": _flag(d, "nose_cone", true),
		"nose_part": _one(d, "nose_part", [""], ""), "bay_part": _one(d, "bay_part", [""], ""), "chute": _one(d, "chute", [""] + Rocketry.CHUTES.keys(), ""), "clay": _whole(d, "clay", 0, 100, 0)}


# ---- sketches

func _read_sketches(d: Dictionary) -> void:
	var all := _dict(d, "sketches", {})
	if all.size() > 8:
		return _no(NONSENSE % "far too many sketches")
	for n in all:
		if not _matches(NAME, n):
			return _no("A sketch in this file has a name that no sketch can have. It wasn't opened.")
		var files := _dict(all, n)
		if trouble or files.size() > 12 or not files.has(n + ".ino"):
			return _no(NONSENSE % "a sketch that isn't there")
		sketches[n] = {}
		for f in files:
			# build_opt.h isn't code: the compiler would take what is in it as orders of its own.
			if not _matches(FILE, f) or f.to_lower() == "build_opt.h":
				return _no("This file brings \"%s\" along, which has no business in a shared sketch. It wasn't opened." % _plain(f).left(40))
			if not files[f] is String or files[f].length() > MOST_CODE:
				return _no(NONSENSE % "a sketch")
			var code := _plain(files[f].replace("\r\n", "\n").replace("\r", "\n"))
			if not _harmless(code):
				return _no("The sketch \"%s\" does what a shared one may not: it asks for other files of the computer, or speaks assembler. It wasn't opened." % n)
			sketches[n][f] = code


## A sketch runs on a chip that doesn't exist, but the compiler that reads it is real. So it may only ask for
## libraries and for its own files, and has to do so in plain sight. This is a hurdle, not a wall: somebody who
## knows the compiler well will find another way to read a file into a sketch. It ends there, because the chip
## has no way out of the game (native/hh-sim/src/sandbox.rs).
static func _harmless(code: String) -> bool:
	code = RegEx.create_from_string("\\\\[ \\t]*\\n").sub(code, "", true)  # lines that go on in the next one
	if RegEx.create_from_string("(?:#|%:|\\?\\?=)[ \\t]*/\\*|\\?\\?/|\\b(?:asm|__asm|__asm__|_Pragma|_SECTION\\w*)\\b|incbin|%:%:|\\b_*gnu_*\\b(?!\\.org)").search(code):
		return false
	# Words glued together from pieces, and pragmas that open files.
	if RegEx.create_from_string("(?:#|%:|\\?\\?=)\\s*define\\b").search(code) and RegEx.create_from_string("(?<![#\"])##(?![#\"])").search(code):
		return false
	if RegEx.create_from_string("\\bpragma\\b[^\\n]{0,40}\\b(?:dependency|pch_preprocess)\\b").search(code):
		return false
	# The name of a section goes to the assembler as it is. Of all attributes only the everyday ones are left.
	const PLAIN := "_*(?:packed|unused|used|always_inline|noinline|noreturn|weak|aligned)_*"
	if RegEx.create_from_string("\\bdefine[ \\t]*(?:/|%s\\b)" % PLAIN).search(code):
		return false
	var plain := RegEx.create_from_string("\\G\\s*\\(\\(\\s*%s\\s*(?:\\(\\s*[0-9]+\\s*\\)\\s*)?\\)\\)" % PLAIN)
	for m in RegEx.create_from_string("\\b_*attribute_*\\b").search_all(code):
		if m.get_string().begins_with("_") and plain.search(code, m.get_end()) == null:
			return false
	for m in RegEx.create_from_string("(?:#|%:|\\?\\?=)\\s*(?:include_next|include|import|embed)\\b[ \\t]*([^\\n]*)").search_all(code):
		var of := RegEx.create_from_string("^(?:<([A-Za-z0-9_./+-]+)>|\"([A-Za-z0-9_./+-]+)\")").search(m.get_string(1))
		if of == null or (of.get_string(1) + of.get_string(2)).begins_with("/") or (of.get_string(1) + of.get_string(2)).contains(".."):
			return false
	return true


## Puts the sketches into the player's sketchbook, each in a new folder of its own, and returns what they are
## called there. One that is there already, the same to the letter, stays the only one.
func keep_sketches() -> Dictionary:
	var out := {}
	for n in sketches:
		if _have(n):
			out[n] = n
			continue
		var to := unused(n, func(t): return DirAccess.dir_exists_absolute(Paths.sketches().path_join(t)) or FileAccess.file_exists(Paths.sketches().path_join(t)), "_")
		var dir := Paths.sketches().path_join(to)
		DirAccess.make_dir_absolute(dir)
		for f in sketches[n]:
			var w := FileAccess.open(dir.path_join(to + ".ino" if f == n + ".ino" else f), FileAccess.WRITE)
			if w:
				w.store_string(sketches[n][f])
		out[n] = to
	return out


func _have(n: String) -> bool:
	var dir := Paths.sketches().path_join(n)
	return sketches[n].keys().all(func(f): return FileAccess.file_exists(dir.path_join(f)) and FileAccess.get_file_as_string(dir.path_join(f)) == sketches[n][f])


## The chip that a sketch is for, as a title.
func chip_of(sketch: String) -> String:
	for p in parts:
		if p.get("sketch", "") == sketch:
			return Parts.INFO[p.kind].name
	for p in design.get("parts", []):
		if chips.get(p.ref, "") == sketch:
			return Parts.of(p).name
	return ""


# ---- what it takes

## What it takes to build it, as goods to number.
func needs() -> Dictionary:
	var out := {}
	if what == "rocket":
		out = Rocketry.parts_of(design)
		out.merge(Rocketry.liquids_of(design))
		return out
	for p in parts if what == "board" else design.parts:
		out[Parts.drawer(p)] = out.get(Parts.drawer(p), 0) + 1
	return out


## The build itself, for a picture.
func model(n: Node3D) -> void:
	match what:
		"rocket":
			Photo.lying_rocket(n, design)
		"pcb":
			n.add_child(Photo.soldered(Pcb.from_save(design)))
		_:
			var b := ProtoBoard.new(size)
			lay(b)
			n.add_child(b)


## What Photo.of() takes for a picture of it.
func picture() -> String:
	var key := to_text().md5_text()
	seen[key] = self
	return "shared:" + key


# ---- checking what a stranger wrote

func _no(why: String) -> void:
	if trouble == "":
		trouble = why


static func _matches(pattern: String, text: String) -> bool:
	return RegEx.create_from_string(pattern).search(text) != null


static func _plain(text: String) -> String:
	return RegEx.create_from_string(UNSEEN).sub(text, "", true)


## Every kind of part that can lie on a protoboard, or be on a circuit board.
static func _kinds(on_circuit: bool) -> Array:
	var out := []
	for shelf in Parts.SHELVES:
		if on_circuit or shelf != Parts.BOARD_SHELF:
			out.append_array(Parts.SHELVES[shelf].keys())
	return out.filter(func(k): return not Parts.INFO[k].has("like"))


func _num(d: Dictionary, key: String, from: float, to: float, usual: Variant = null) -> float:
	var v: Variant = d.get(key, usual)
	if (v is float or v is int) and is_finite(v) and v >= from and v <= to:
		return v
	_no(NONSENSE % key)
	return from


func _whole(d: Dictionary, key: String, from: int, to: int, usual: Variant = null) -> int:
	var v := _num(d, key, from, to, usual)
	if v != floorf(v):
		_no(NONSENSE % key)
	return int(v)


func _text(d: Dictionary, key: String, most: int, lines := false) -> String:
	var v: Variant = d.get(key, "")
	if not v is String:
		_no(NONSENSE % _plain(key).left(20))
		return ""
	var out := _plain(v.left(most * 4))
	return (out if lines else out.replace("\n", " ").replace("\t", " ")).strip_edges().left(most)


func _flag(d: Dictionary, key: String, usual: bool) -> bool:
	var v: Variant = d.get(key, usual)
	if not v is bool:
		_no(NONSENSE % key)
		return usual
	return v


func _one(d: Dictionary, key: String, of: Array, usual: Variant = null) -> String:
	var v: Variant = d.get(key, usual)
	if v is String and v in of:
		return v
	_no("There is something in it that this version of the game doesn't know: \"%s\"." % _plain(v).left(40) if v is String and _matches("^[a-z0-9_]+\\z", v) else NONSENSE % _plain(key).left(20))
	return ""


## The one of these numbers that is meant: files don't carry all their digits.
func _near(d: Dictionary, key: String, of: Array, usual: float) -> float:
	var v := _num(d, key, 0.0, 1e12, usual)
	for n in of:
		if absf(n - v) <= absf(n) * 0.001:
			return n
	_no(NONSENSE % key)
	return usual


func _dict(d: Dictionary, key: String, usual: Variant = null) -> Dictionary:
	var v: Variant = d.get(key, usual)
	if v is Dictionary:
		return v
	_no(NONSENSE % _plain(key).left(20))
	return {}


func _list(d: Dictionary, key: String, most: int, of := TYPE_DICTIONARY) -> Array:
	var v: Variant = d.get(key, [])
	if v is Array and v.size() <= most and v.all(func(e): return typeof(e) == of):
		return v
	_no(NONSENSE % key)
	return []


## A part's value and color, of those that the shop has.
func _worth(p: Dictionary, n: Dictionary) -> void:
	var info := Parts.of(n)
	if info.has("values"):
		n.value = _near(p, "value", info.values + Parts.INFO[n.kind].get("values", []), info.value)
	elif info.has("value"):
		n.value = info.value
	if info.has("colors"):
		n.color = _one(p, "color", info.colors, info.get("color", "red"))


## What was set on it by hand and matters to the circuit.
func _settings(p: Dictionary, n: Dictionary) -> void:
	match n.kind:
		"esc_car":
			n.swap = _flag(p, "swap", false)
			for way in LEADS:
				if p.has(way):
					n[way] = _whole(p, way, 0, MOST_PARTS)
		"deck":
			if p.has("bat"):
				n.bat = _whole(p, "bat", 0, MOST_PARTS)
		"psu":
			n.volts = _num(p, "volts", 0.0, 30.0, 5.0)
			n.amps = _num(p, "amps", 0.0, 3.0, 0.5)
		"xiao_sense":
			n.input = _num(p, "input", 0.0, BoardCams.MOST, BoardCams.TILT)
		"buck":
			n.input = _num(p, "input", 1.25, 30.0, 5.0)
		"pot":
			n.input = _num(p, "input", 0.0, 1.0, 0.5)
		"switch":
			n.input = _num(p, "input", 0.0, 1.0, 0.0)
