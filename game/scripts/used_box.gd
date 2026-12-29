class_name UsedBox
extends RefCounted
## The crate of used parts. The drawers hold new parts and only count them, because one is like the
## other. No two used ones are alike, so here each is kept by itself, with where it comes from, how old
## it is and what the player found out about it. On a board a used part is an ordinary part with a
## "used" that says the same.

signal changed

static var here: UsedBox  ## the one in this garage

const OWN := ["uid", "from", "age", "fault", "amount", "said"]  ## what "used" remembers on a board

var items: Array = []  ## of {uid, kind, from, age, fault, amount, said, and value, color, charge where it has them}
var _next := 1


func _init() -> void:
	here = self


## Puts one in. Newest first.
func add(item: Dictionary) -> Dictionary:
	if not item.has("uid"):
		item.uid = _next
	elif find(item.uid):
		return find(item.uid)  # it lay in here all the time
	_next = maxi(_next, int(item.uid) + 1)
	item.merge({"from": "", "age": 0, "fault": "", "amount": 0.0, "said": ""})
	items.push_front(item)
	changed.emit()
	return item


func find(uid: int) -> Dictionary:
	for i in items:
		if i.uid == uid:
			return i
	return {}


## Takes one out.
func take(uid: int) -> Dictionary:
	var i := find(uid)
	items.erase(i)
	changed.emit()
	return i


## Writes on its label what the player thinks of it: "good", "bad" or nothing.
func mark(uid: int, what: String) -> void:
	var i := find(uid)
	i.said = "" if i.said == what else what
	changed.emit()


## The best one that can stand in for a part: one the player has called good before one nobody has
## tried, and never one that was called bad.
func like(d: Dictionary) -> Dictionary:
	var fits := items.filter(func(i): return i.kind == Parts.drawer(d) and i.said != "bad" and (not Parts.INFO[i.kind].has("values") or is_equal_approx(i.get("value", 0.0), d.get("value", 0.0))) and (not i.has("color") or i.color == d.get("color", i.color)))
	fits.sort_custom(func(a, b): return a.said > b.said)
	return fits[0] if fits else {}


# ---- on a board and off again

## The part for a board that this one is.
static func to_part(item: Dictionary) -> Dictionary:
	var d := {"kind": item.kind, "used": {}}
	for k in ["value", "color", "charge"]:
		if item.has(k):
			d[k] = item[k]
	for k in OWN:
		d.used[k] = item[k]
	return d


static func from_part(d: Dictionary, charge := -1.0) -> Dictionary:
	var item: Dictionary = d.used.duplicate()
	item.kind = d.kind
	for k in ["value", "color"]:
		if d.has(k):
			item[k] = d[k]
	if charge >= 0.0:
		item.charge = charge
	return item


## A part comes off a board: a used one goes back into its crate, a new one into its drawer.
static func put_back(bank: Bank, board: ProtoBoard, d: Dictionary) -> void:
	if d.has("used") and here:
		here.add(from_part(d, board.looks.get(d.id, {}).get("level", 1.0) if d.kind in ["lipo", "batt9v"] else -1.0))
	else:
		bank.give(Parts.drawer(d))


## Whether the used parts that a board had back then are still in the crate.
func can_go_back(board: ProtoBoard, then: Dictionary) -> bool:
	return then.parts.all(func(d): return not d.has("used") or board.find(d.id) or find(d.used.uid))


## Moves the used parts between crate and board for a step of undo.
func go_back(board: ProtoBoard, then: Dictionary) -> void:
	for d in board.parts:
		if d.has("used") and not then.parts.any(func(o): return o.id == d.id) and not board.looks.get(d.id, {}).get("broken", false):
			put_back(null, board, d)
	for d in then.parts:
		if d.has("used") and not board.find(d.id):
			take(d.used.uid)


# ---- in words

static func title(item: Dictionary) -> String:
	if ScrapParts.is_cut(item.kind):
		return Framing.KINDS[item.kind].name
	if not Parts.INFO.has(item.kind):
		var p: Dictionary = Gadgets.PIECES[item.kind]
		return p.name + (", " + p.says % item.value if p.has("says") and item.has("value") else "")
	var name_: String = Parts.INFO[item.kind].name.get_slice(",", 0)
	if item.kind == "motor":
		return "DC motor"
	if item.kind == "lipo":
		return "LiPo cell %d mAh" % item.get("value", 500)
	if Parts.INFO[item.kind].has("values"):
		return "%s %s" % [name_, Parts.value_text(item.kind, item.value)]
	return "%s, %s" % [name_, item.color] if item.has("color") and item.kind == "led" else name_


## "from a Murmel R5, 24 years old"
static func story(item: Dictionary) -> String:
	return ("from a %s, " % item.from if item.from else "") + Ui.count(int(item.age), "year") + " old"


static func verdict(item: Dictionary) -> String:
	return {"good": "you say it's good", "bad": "you say it's bad"}.get(item.said, "")


# ---- saving

func to_save() -> Dictionary:
	return {"items": items, "next": _next}


func from_save(d: Dictionary) -> void:
	items = d.get("items", []).filter(func(i): return Parts.INFO.has(i.kind) or Gadgets.PIECES.has(i.kind) or ScrapParts.is_cut(i.kind))
	for i in items:
		i.uid = int(i.uid)
	_next = int(d.get("next", 1))
	changed.emit()
