class_name Street
extends Node3D
## What goes on outside from time to time. On collection day the bins stand at the drive, with old
## things beside them that anybody may take. On other days a flea market comes by.

const BINS_AT := Vector3(-3.25, 0, 5.0)  ## the first one. The others stand further along the drive
const STALL_AT := Vector3(-5.6, 0, 9.6)
## What comes after what, and for how many seconds of play.
const PLAN := [["", 420.0], ["bins", 420.0], ["", 420.0], ["market", 540.0]]
const WIDE := 2.1  ## metres of table
const FINN := {"top": Color(0.24, 0.34, 0.22), "legs": Color(0.25, 0.22, 0.2), "skin": Color(0.8, 0.62, 0.5), "hair": Color(0.42, 0.24, 0.1), "style": "beard"}

var main: Node
var step := 0
var left: float = PLAN[0][1]
var day := 1  ## the seed for what there is today
var gone: Array = []  ## numbers of what has been taken or bought today
var items: Array[StallItem] = []
var lying: Array[Gadget] = []  ## beside the bins, not the player's yet
var _set := Node3D.new()  ## the bins, or the stall
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	add_child(_set)
	set_up()


func now() -> String:
	return PLAN[step][0]


## A line about it for the page with the small ads.
func news() -> String:
	var min_ := Ui.count(ceili(left / 60.0), "minute")
	match now():
		"bins": return "Collection day: the bins are out by the drive for another %s. What stands next to them is free." % min_
		"market": return "Flea market today, on the grass by the drive, for another %s." % min_
	return "%s in %s." % ["The bins go out" if PLAN[(step + 1) % PLAN.size()][0] == "bins" else "A flea market comes by", min_]


func _process(delta: float) -> void:
	left -= delta
	if left < 0.0:
		next()


func next() -> void:
	step = (step + 1) % PLAN.size()
	left = PLAN[step][1]
	day += 1
	gone.clear()
	set_up()
	match now():
		"bins": main.toast("It's collection day. The bins are out by the drive, and what stands next to them is free.", 8.0)
		"market": main.toast("A flea market has set up on the grass by the drive. It stays for a while.", 8.0)


## Puts out what belongs to today.
func set_up() -> void:
	for c in _set.get_children():
		c.queue_free()
	items.clear()
	for g in lying:
		if is_instance_valid(g):
			g.queue_free()
	lying.clear()
	_rng.seed = day * 7919
	match now():
		"bins": _bins()
		"market": _market()


# ---- collection day

func _bins() -> void:
	for i in 3:
		_bin(i, BINS_AT + Vector3(0.05 * (i % 2), 0, i * 0.72), [Color(0.08, 0.09, 0.1), Color(0.1, 0.25, 0.5), Color(0.12, 0.33, 0.16)][i])
	for i in 2 + _rng.randi() % 2:
		var m: String = ["pc", "printer", "laptop", "radio", "buggy", "phone", "crawler"][_rng.randi() % 7]
		var years: Array = Gadgets.MODELS[m].years
		var state := Gadgets.make(m, _rng.randi_range(years[0], years[1]), ["works", "dead", "dead", "wreck"][_rng.randi() % 4], _rng)
		var turn := _rng.randf_range(-0.6, 0.6)
		if i in gone:
			continue
		state.street = i
		var g := Gadget.new(state)
		main.add_child(g)
		g.put_down(BINS_AT + Vector3(1.45 + 0.1 * (i % 2), 0, 0.1 + i * 0.75), PI / 2 + turn)
		lying.append(g)


func _bin(i: int, at: Vector3, color: Color) -> void:
	var u := Usable.make(_set, "bin", "look what is in it", Vector3(0.56, 1.02, 0.66), at, rummage.bind(i))
	u.rotation.y = PI / 2
	var m := MeshKit.mat(color, 0.55)
	var body := Node3D.new()
	u.add_child(body)
	MeshKit.cyl(body, 0.33, 0.86, m, Vector3(0, 0.51, 0), Vector3(0, 45, 0), 0.39, 4)
	MeshKit.slab(body, Vector3(0.6, 0.05, 0.66), 0.03, m, Vector3(0, 0.94, 0.01))
	MeshKit.box(body, Vector3(0.44, 0.035, 0.04), m, Vector3(0, 0.93, -0.35))
	for s in [-1, 1]:
		MeshKit.cyl(body, 0.095, 0.05, MeshKit.mat(Color(0.03, 0.03, 0.03), 0.8), Vector3(s * 0.25, 0.095, -0.24), Vector3(0, 0, 90))
	MeshKit.label(body, "42", Vector3(0, 0.62, 0.285), 120.0, Color(0.9, 0.9, 0.88), Vector3(-6, 0, 0))


## Each bin holds one surprise a day, or none.
func rummage(i: int) -> void:
	var id := 100 + i
	var at: Vector3 = main.player.global_position
	Sounds.play("rip", at, -14.0, 0.6)
	if id in gone:
		main.toast("You have been through this one.", 3.0)
		return
	gone.append(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = day * 31 + i
	if rng.randf() < 0.4:
		main.toast(["Potato peel, and something that was a sandwich once.", "Newspapers. Somebody has done all the crosswords.", "Empty bottles. Too thin for a rocket."][i % 3], 5.0)
		return
	var m: String = Gadgets.MODELS.keys()[rng.randi() % Gadgets.MODELS.size()]
	var g := Gadgets.make(m, Gadgets.MODELS[m].years[1], "wreck", rng)
	var refs: Array = Gadgets.MODELS[m].bits.keys().filter(func(r): return Gadgets.MODELS[m].bits[r].by != "fixed" and g.bits[r].in)
	var item := UsedBox.here.add(Gadgets.item(g, refs[rng.randi() % refs.size()]))
	main.toast("You find something: %s, %s. It's in your crate." % [UsedBox.title(item), UsedBox.story(item)], 6.0)


## The player takes something that stood next to the bins.
func claim(g: Gadget) -> void:
	gone.append(int(g.state.street))
	g.state.erase("street")
	lying.erase(g)
	Scrap.it.gadgets.append(g)


# ---- the flea market

func _market() -> void:
	var stall := Node3D.new()
	stall.position = STALL_AT
	stall.rotation.y = PI / 2
	_set.add_child(stall)
	var wood := MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.14})
	var cloth := MeshKit.mat(Color(0.2, 0.36, 0.42), 0.95)
	for t in 2:
		var z := t * 0.5
		var top := 0.74 + t * 0.12  # the one behind is a little higher
		MeshKit.box(stall, Vector3(WIDE, 0.03, 0.48), wood, Vector3(0, top - 0.02, -z))
		MeshKit.box(stall, Vector3(WIDE + 0.04, 0.004, 0.5), cloth, Vector3(0, top - 0.002, -z))
		MeshKit.box(stall, Vector3(WIDE + 0.04, 0.12, 0.004), cloth, Vector3(0, top - 0.06, -z + 0.25))
		for x in [-WIDE / 2 + 0.15, WIDE / 2 - 0.15]:
			for s in [-1, 1]:
				MeshKit.box(stall, Vector3(0.04, 0.76, 0.04), wood, Vector3(x, 0.36, -z + s * 0.12), Vector3(s * 11, 0, 0))
	MeshKit.box(stall, Vector3(WIDE + 0.04, 0.34, 0.006), cloth, Vector3(0, 0.57, 0.255))
	MeshKit.label(stall, "FLEA MARKET", Vector3(0, 0.57, 0.26), 170.0, Color(0.95, 0.92, 0.8), Vector3.ZERO)
	MeshKit.solid(stall, Vector3(WIDE, 0.74, 0.5), Vector3(0, 0.37, 0))
	MeshKit.solid(stall, Vector3(WIDE, 0.86, 0.5), Vector3(0, 0.43, -0.5))
	# An awning, against sun and rain.
	for x in [-1.12, 1.12]:
		for z in [0.5, -1.65]:
			MeshKit.cyl(stall, 0.018, 2.2, MeshKit.mat(Color(0.8, 0.8, 0.82), 0.4, 0.6), Vector3(x, 1.1, z))
	for i in 9:
		MeshKit.box(stall, Vector3(0.262, 0.015, 2.4), MeshKit.mat(Color(0.85, 0.3, 0.2) if i % 2 else Color(0.93, 0.9, 0.82), 0.95), Vector3(-1.048 + i * 0.262, 2.22, -0.58), Vector3(5, 0, 0))
	var finn := Person.new(FINN)
	finn.position = Vector3(0.2, 0, -1.2)
	stall.add_child(finn)
	# What there is: large things on the table behind, small ones in front.
	var rows := {"back": [], "front": []}
	var full := {"back": 0.0, "front": 0.0}
	var all := goods_of(_rng)
	for i in all.size():
		var it := StallItem.new(all[i])
		it.number = i
		var size: Vector3 = it.get_child(1).shape.size
		var row: String = "back" if size.z > 0.24 or size.y > 0.2 or size.x > 0.3 else "front"
		if full[row] + size.x + 0.05 > WIDE:
			it.free()
			continue
		full[row] += size.x + 0.05
		rows[row].append(it)
	for row in rows:
		var gap: float = (WIDE - full[row]) / (rows[row].size() + 1)
		var x := -WIDE / 2
		for it: StallItem in rows[row]:
			var wide: float = it.get_child(1).shape.size.x
			x += gap + wide / 2 + 0.025
			if it.number in gone:
				it.free()
			else:
				_set.add_child(it)
				it.global_transform = stall.global_transform * Transform3D(Basis(), Vector3(x, 0.861, -0.52) if row == "back" else Vector3(x, 0.741, -0.04))
				items.append(it)
			x += wide / 2 + 0.025


## Today's things, each with its price.
static func goods_of(rng: RandomNumberGenerator) -> Array:
	var out := []
	var bare := Gadgets.make("pc", rng.randi_range(6, 12), "works", rng)
	for ref in ["PS1", "M1", "HDD", "RAM", "CPU", "GPU"]:
		bare.bits[ref].in = false
	out.append({"gadget": bare, "name": "Grubb OfficeBox, an empty case with its board", "price": 14.0})
	out.append({"goods": "monitor", "name": "Flat screen with keyboard", "price": float(rng.randi_range(18, 32))})
	for m in ["radio", "buggy", "phone", "crawler"]:
		if rng.randf() < 0.55:
			var g := Gadgets.make(m, rng.randi_range(Gadgets.MODELS[m].years[0], Gadgets.MODELS[m].years[1]), "works" if rng.randf() < 0.4 else "dead", rng)
			out.append({"gadget": g, "name": "%s, untested" % Gadgets.title(g), "price": maxf(3.0, roundf(Gadgets.MODELS[m].worth * rng.randf_range(0.25, 0.5)))})
	for k in ["cpu", "gpu", "supply", "cpu", "gpu", "supply", "memory", "disk", "memory", "screen"]:
		if out.size() > 6 and rng.randf() < 0.35:
			continue
		var worths: Dictionary = Gadgets.PIECES[k].get("worths", {})
		var item := {"kind": k, "from": "", "age": rng.randi_range(2, 9), "fault": "dead" if rng.randf() < 0.1 else "", "amount": 1.0, "said": ""}
		if worths:
			item.value = worths.keys()[mini(rng.randi() % 4, worths.size() - 1)]
		out.append({"item": item, "name": UsedBox.title(item), "price": maxf(2.0, roundf(Gadgets.piece_worth(item) * rng.randf_range(0.55, 0.95)))})
	return out


func buy(it: StallItem) -> void:
	if not main.bank.spend(it.price, "Flea market"):
		main.toast("You have only %s with you." % Bank.dollars(main.bank.money), 4.0)
		return
	gone.append(it.number)
	items.erase(it)
	Sounds.play("coin", it.global_position)
	var xf := it.global_transform
	it.queue_free()
	if it.thing.has("item"):
		UsedBox.here.add(it.thing.item.duplicate())
		main.toast("%s is yours. It goes into your crate of used parts." % Gadgets.sentence(it.title), 5.0)
		return
	var own: Carryable = Scrap.it.add_gadget(it.thing.gadget) if it.thing.has("gadget") else main.add_computer(it.thing.goods)
	own.global_transform = xf
	if main.player.held == null:
		main.player.pick_up(own)
	main.toast("%s is yours. Carry it home." % Gadgets.sentence(it.title.get_slice(",", 0)), 5.0)


# ---- saving

func to_save() -> Dictionary:
	return {"step": step, "left": left, "day": day, "gone": gone}


func from_save(d: Dictionary) -> void:
	step = int(d.get("step", 0)) % PLAN.size()
	left = d.get("left", PLAN[step][1])
	day = int(d.get("day", 1))
	gone = d.get("gone", []).map(func(i): return int(i))
	set_up()
