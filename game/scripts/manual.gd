class_name Manual
## The pages of the manual on the laptop. Each is a Markdown file in res://manual, with a head:
##   title: The first LED
##   chapter: First steps      (a new name makes a new chapter)
##   order: 20                 (within its chapter)
##   find: lamp light          (more words to find it by)
## Every part and every ready-made board has a page too, written from what the game knows about it.
## A file manual/parts/<kind>.md adds to the page of a part.
##
## Links and pictures have a kind and a name: page:first_led, part:led, board:Blink, rocket:Classic, and to
## do something: sketch:blink, shop:led, app:Browser, start:0 (the first steps, from that part on).

const HOME := "page:garage"
const CHAPTERS := ["First steps", "Electronics", "Sketches", "Rockets", "Circuit boards", "Networks and radio", "The garage"]
const BOARDS := "Ready-made boards"
const PARTS := "Parts: "  ## and then the shelf

static var _pages := {}  ## address to {at, title, chapter, order, find, text}
static var _order: Array = []  ## addresses, as they stand in the list


static func all() -> Array:
	if _order.is_empty():
		_read()
	return _order


static func has(at: String) -> bool:
	return at in all()


## {at, title, chapter, order, find, text}. The text of parts and boards is put together when it is first wanted.
static func page(at: String) -> Dictionary:
	all()
	var p: Dictionary = _pages[at]
	if not p.has("text"):
		p.text = _part(at.trim_prefix("part:")) if at.begins_with("part:") else _board(at.trim_prefix("board:"))
	return p


## Pages with all of these words, the best first.
static func search(words: String) -> Array:
	var want := words.to_lower().split(" ", false)
	var out := []
	for at in all():
		var p := page(at)
		var title: String = p.title.to_lower()
		var find: String = p.find.to_lower()
		var text: String = p.text.to_lower()
		var score := 0
		for w in want:
			var s := 0
			if (" " + title).contains(" " + w):
				s = 60
			elif title.contains(w):
				s = 30
			elif (" " + find).contains(" " + w):
				s = 25
			elif text.contains(w):
				s = 2 + mini(text.count(w), 8)
			if s == 0:
				score = 0
				break
			score += s + (20 if title == w else 0)
		if score and want.size() > 1 and (title + " " + find + " " + text).contains(" ".join(want)):
			score += 40
		if score:
			out.append([score + (5 if at.begins_with("page:") else 0), at])
	out.sort_custom(func(a, b): return a[0] > b[0] or a[0] == b[0] and _order.find(a[1]) < _order.find(b[1]))
	return out.map(func(o): return o[1])


## A line of a page around the first of these words, without its markup.
static func excerpt(at: String, words: String) -> String:
	var lines := []
	for l in page(at).text.split("\n"):
		l = bare(l)
		if l.length() > 20:
			lines.append(l)
	for w in words.to_lower().split(" ", false):
		for l in lines:
			var i: int = l.to_lower().find(w)
			if i >= 0:
				var from: int = 0 if i < 60 else l.find(" ", i - 60) + 1
				return ("... " if from else "") + l.substr(from, 150) + (" ..." if l.length() > from + 150 else "")
	return lines[0].left(150) + (" ..." if lines[0].length() > 150 else "") if lines else ""


## Markdown without its signs, for reading.
static func bare(line: String) -> String:
	if line.begins_with("![") or line.begins_with("|--"):
		return ""
	line = RegEx.create_from_string("\\[([^\\]]*)\\]\\([^)]*\\)").sub(line, "$1", true)
	return line.replace("**", "").replace("`", "").replace("|", " ").lstrip("#- ").strip_edges()


# ---- the files

static func _read() -> void:
	for f in DirAccess.get_files_at("res://manual"):
		if f.get_extension() == "md":
			var p := parse(FileAccess.get_file_as_string("res://manual".path_join(f)))
			_add("page:" + f.get_basename(), p)
	var n := 0
	for b in Builds.LIST:
		_add("board:" + b, {"title": b, "chapter": BOARDS, "order": n, "find": "example " + Builds.LIST[b]})
		n += 1
	for s in Parts.SHELVES:
		for k in Parts.SHELVES[s]:
			_add("part:" + k, {"title": Parts.INFO[k].name, "chapter": PARTS + s, "order": n, "find": "%s %s part. %s" % [k, s, Parts.look_up(k).about]})
			n += 1
	var chapters := CHAPTERS.duplicate()
	for p in _pages.values():  # those that a feature brought
		if not p.chapter in chapters and p.at.begins_with("page:"):
			chapters.append(p.chapter)
	chapters.append(BOARDS)
	chapters.append_array(Parts.SHELVES.keys().map(func(s): return PARTS + s))
	_order = _pages.keys()
	_order.sort_custom(func(a, b):
		var x: Dictionary = _pages[a]
		var y: Dictionary = _pages[b]
		return chapters.find(x.chapter) < chapters.find(y.chapter) or x.chapter == y.chapter and (x.order < y.order or x.order == y.order and x.title < y.title))


static func _add(at: String, p: Dictionary) -> void:
	p.at = at
	_pages[at] = p


## The head and the text of a file.
static func parse(file: String) -> Dictionary:
	var p := {"title": "Untitled", "chapter": "The garage", "order": 100, "find": "", "text": file}
	if file.begins_with("---\n"):
		var end := file.find("\n---\n", 4)
		for l in file.substr(4, end - 4).split("\n"):
			var k: String = l.get_slice(":", 0).strip_edges()
			if p.has(k):
				var v: String = l.substr(l.find(":") + 1).strip_edges()
				p[k] = v.to_int() if k == "order" else v
		p.text = file.substr(end + 5).strip_edges()
	p.text = p.text.replace("{WIFI}", Game.WIFI_SSID).replace("{PASSWORD}", Game.WIFI_PASSWORD)
	return p


# ---- pages that write themselves

## The sketches a ready-made board is for.
static func sketches(build: String) -> Array:
	var text: String = Builds.LIST[build]
	var i := maxi(text.find("Sketch: "), text.find("Sketches: "))
	return Array(text.substr(text.find(": ", i) + 2).trim_suffix(".").split(", ")) if i >= 0 else []


## What a board is, without the names of its sketches.
static func about(build: String) -> String:
	var text: String = Builds.LIST[build]
	var i := maxi(text.find("Sketch: "), text.find("Sketches: "))
	return text.left(i).strip_edges() if i >= 0 else text


## The ready-made boards with this kind of part on them.
static func builds_with(kind: String) -> Array:
	return Builds.LIST.keys().filter(func(b): return Builds.plan(b)[0].any(func(d): return d.kind == kind))


static func _board(which: String) -> String:
	var out := "![](board:%s)\n\n%s\n\nAt the workbench it lies under **Ready-made boards** at the bottom left: pick it, and the parts come out of your drawers." % [which, about(which)]
	if which in Builds.LARGE:
		out += " It needs the large protoboard."
	out += "\n\n## The sketch\n"
	for s in sketches(which):
		out += "\n- [%s](sketch:%s): %s" % [s, s, _first_line(s)]
	out += "\n\n## What is on it\n"
	var plan := Builds.plan(which)
	var count := {}
	for d in plan[0]:
		var name_ := _name(d)
		if not count.has(name_):
			count[name_] = [0, d.kind]
		count[name_][0] += 1
	for n in count:
		out += "\n- %s[%s](part:%s)" % ["%d x " % count[n][0] if count[n][0] > 1 else "", n, count[n][1]]
	out += "\n\n## How it is wired\n"
	for d in plan[0]:
		if Parts.INFO[d.kind].get("chip", false) or d.kind in ["resistor", "capacitor"]:
			continue
		out += "\n**%s**\n\n%s\n" % [_name(d), _table(wiring(which, d))]
	return out


static func _part(kind: String) -> String:
	var info := Parts.look_up(kind)
	var file := "res://manual/parts/%s.md" % kind
	var more := FileAccess.get_file_as_string(file).strip_edges() if FileAccess.file_exists(file) else ""
	var out := "![](part:%s)\n\n%s\n" % [kind, info.about]
	if Parts.INFO[kind].has("like"):
		var big: String = Parts.INFO[kind].like
		out += "\nIt does the same as the large one, [%s](part:%s). You find it in the [Circuits](app:Circuits) program: click the large part there and pick the small one. See [Smaller still](page:small_parts).\n" % [Parts.INFO[big].name, big]
	elif info.get("smd", false) or kind in Parts.SHELVES.get("For circuit boards", {}):
		out += "\nIt goes on a circuit board, not on a protoboard. Add it in the [Circuits](app:Circuits) program. See [A circuit board of your own](page:circuit_board).\n"
	var with := builds_with(kind)
	if with and not info.get("chip", false):
		out += "\n## How to wire it\n\nAs on the board [%s](board:%s):\n\n%s\n" % [with[0], with[0], _table(wiring(with[0], Builds.plan(with[0])[0].filter(func(d): return d.kind == kind)[0]))]
	if more:
		out += "\n" + more + "\n"
	if with:
		out += "\n## Boards and sketches that use it\n"
		for b in with.slice(0, 8):
			out += "\n- [%s](board:%s): %s" % [b, b, ", ".join(sketches(b).map(func(s): return "[%s](sketch:%s)" % [s, s]))]
		if with.size() > 8:
			out += "\n- and %d more" % (with.size() - 8)
		out += "\n"
	var small := Parts.packs(kind)
	if small:
		out += "\n## Small versions for circuit boards\n\n" + ", ".join(small.map(func(k): return "[%s](part:%s)" % [Parts.INFO[k].name, k])) + "\n"
	out += "\n## In the shop\n\n%s%s, on the shelf %s.\n\n[Show it in the Parts Bin](shop:%s)" % [Bank.dollars(Goods.price(kind)), Goods.pack_text(kind), _shelf(kind), kind]
	return out


static func _shelf(kind: String) -> String:
	for s in Parts.SHELVES:
		if Parts.SHELVES[s].has(kind):
			return s
	return ""


## The first sentence in the comment that an example starts with.
static func _first_line(sketch: String) -> String:
	var said := ""
	for l in FileAccess.get_file_as_string("res://examples/%s/%s.ino" % [sketch, sketch]).split("\n"):
		if not l.begins_with("//"):
			break
		l = l.trim_prefix("//").strip_edges()
		if l == "" and said:
			break
		if l != l.to_upper():  # or it is a headline
			said += (" " if said else "") + l
	var end := said.find(". ")
	return said.left(end + 1) if end >= 0 else said


static func _name(d: Dictionary) -> String:
	var n: String = Parts.of(d).name
	return "%s, %s" % [n, Parts.value_text(d.kind, d.value)] if d.kind in ["resistor", "capacitor"] else n


static func _table(rows: Array) -> String:
	return "\n".join(rows.map(func(r): return "| %s | %s |" % [r[0], r[1]]))


# ---- who is joined to whom

## Where each pin of a part of a ready-made board goes: [[pin, where], ...].
static func wiring(build: String, part: Dictionary) -> Array:
	var plan := Builds.plan(build)
	var board := ProtoBoard.new("full")
	var up := {}
	var root := func(s: int) -> int:
		while up.get(s, s) != s:
			s = up[s]
		return s
	for w in plan[1]:
		up[root.call(board.strip(Vector2i(w[0], w[1])))] = root.call(board.strip(Vector2i(w[2], w[3])))
	var nets := {}  # of [part, pin]
	for d in plan[0]:
		var pins := board.pins_of(d)
		for pin in pins:
			var s: int = root.call(board.strip(pins[pin]))
			if not nets.has(s):
				nets[s] = []
			nets[s].append([d, pin])
	var out := []
	var mine := {}
	for d in plan[0]:
		if d.kind == part.kind and d.c == part.c and d.y == part.y:
			mine = board.pins_of(d)
			part = d
	for pin in mine:
		var where := _where(nets, nets[root.call(board.strip(mine[pin]))], part, true)
		if where:
			out.append([_leg(part.kind, pin), where])
	board.free()
	return out


static func _leg(kind: String, pin: String) -> String:
	match [kind, pin]:
		["led", "A"]: return "long leg"
		["led", "K"]: return "short leg"
		["lipo", "+"], ["batt9v", "+"], ["psu", "+"]: return "plus"
		["lipo", "-"], ["batt9v", "-"], ["psu", "-"]: return "minus"
	return "leg " + pin if Parts.INFO[kind].has("leads") and pin in ["1", "2"] else Parts.pin_label(pin)


static func _where(nets: Dictionary, net: Array, me: Dictionary, on: bool) -> String:
	var others := net.filter(func(n): return not is_same(n[0], me))
	var chips := others.filter(func(n): return Parts.INFO[n[0].kind].get("chip", false))
	for n in chips:  # the supply says more than a pin that happens to be joined to it
		var p := Parts.pin_label(n[1])
		if p in ["GND", "3V3", "5V", "VIN", "VCC"]:
			return p + _too(others, chips)
	if chips:
		var p := Parts.pin_label(chips[0][1])
		return ("GPIO " + p if p.is_valid_int() else p) + _too(others, chips)
	var out := []
	for n in others:
		if on and n[0].kind in ["resistor", "capacitor"]:
			var end: String = "2" if n[1] == "1" else "1"
			for far in nets.values():
				if far.any(func(f): return is_same(f[0], n[0]) and f[1] == end):
					var to := _where(nets, far, n[0], false)
					out.append("%s, and from there to %s" % [_name(n[0]).to_lower(), to] if to else _name(n[0]).to_lower())
		else:
			out.append("%s, %s" % [Parts.INFO[n[0].kind].name, _leg(n[0].kind, n[1])])
	return "; ".join(out.slice(0, 3))


## Resistors that also sit there, as they do at a sensor that needs one.
static func _too(others: Array, chips: Array) -> String:
	var r := others.filter(func(n): return n[0].kind == "resistor")
	return ", with a %s there too" % _name(r[0][0]).to_lower() if chips and r and not Parts.pin_label(chips[0][1]) in ["GND", "3V3", "5V", "VIN", "VCC"] else ""
