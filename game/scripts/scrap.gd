class_name Scrap
extends Addon
## Second-hand things: the small ads and what comes from there, appliances to open up, and the crate
## for the used parts that come out of them.

static var it: Scrap

const USES := {"laptop": "laptop_slate"}  ## what becomes a computer of the player's, and which
const CRATE_AT := Vector3(3.0, 0.0, 0.72)
const RADIO_AT := Vector3(2.9, 0.5, 1.5)  ## on the old television

var ads := Ads.new()
var box := UsedBox.new()
var gadgets: Array[Gadget] = []
var boxes: Array[GadgetBox] = []
var crate := UsedCrate.new()
var panel := GadgetPanel.new()
var sorting := UsedPanel.new()
var pcs := OwnPcs.new()
var street := Street.new()
var remotes: Array[ToyRemote] = []  ## of toy cars, taken out of the crate


func key() -> String:
	return "scrap"


func _init() -> void:
	it = self


## A garage that has never seen this gets the crate, and an old radio to begin with: its loudspeaker
## has come unplugged, which one can see.
func start() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	panel.main = main
	for p in [panel, sorting]:
		layer.add_child(p)
		p.done.connect(main._set_mode.bind("walk"))
	main.add_child(crate)
	crate.put_down(CRATE_AT, -PI / 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var radio := Gadgets.make("radio", 31, "works", rng)
	Gadgets.give_fault(radio, "LS1", "loose")
	add_gadget(radio).put_down(RADIO_AT, deg_to_rad(-62))
	for n in [pcs, street]:
		n.main = main
		main.add_child(n)
	ads.fill()


func sites() -> Dictionary:
	return {"attic": [Ads.NAME, "Small ads: old laptops, radios, printers", PageAds]}


func things() -> Array:
	return [crate] + gadgets + boxes + remotes


## What stands beside the bins belongs to whoever takes it, and on the flea market E asks for less.
func grab(held: Carryable, at: Node3D) -> bool:
	if held:
		return false
	if at is Gadget and at.state.has("street"):
		street.claim(at)
	elif at is StallItem:
		main.toast(at.haggle(ads._rng), 4.0)
		return true
	return false


func interact(held: Carryable, at: Node3D) -> bool:
	if at is StallItem:
		street.buy(at)
		return true
	if held is Gadget and at is Usable and at.title == "bin":
		main.toast("The %s goes into the bin." % held.title, 3.0)
		Sounds.play("thud", at.global_position, -8.0, 0.8)
		remove(held)
		return true
	if opens(held) and not (at and at.has_method("use")):
		open_computer(held)
		return true
	return false


func prompt(held: Carryable, at: Node3D, text: String) -> String:
	if at is StallItem:
		return at.words()
	if held is Gadget and at is Usable and at.title == "bin":
		return "E  put down the %s      F  throw it away" % held.title
	if opens(held) and not (at and at.has_method("use")):
		return "E  put down the %s      F  open it" % held.title
	if held == null and at is Gadget and at.state.has("street"):
		return "%s, free to take:   E  pick up      F  %s" % [at.title, at.use_hint()]
	return text


func _process(delta: float) -> void:
	ads.pass_time(delta)
	for g in gadgets.duplicate():
		if g.state.has("sale") and not g.held and not g.opened and ads.somebody_wants(g.state, delta):
			sold(g)
	for o in ads.arrivals(delta):
		deliver(o.thing)


# ---- things

func add_remote() -> ToyRemote:
	var r := ToyRemote.new()
	main.add_child(r)
	remotes.append(r)
	return r


## The remote control of a toy comes out of the crate, into the player's hands.
func hand_out(uid: int) -> void:
	if box.take(uid).is_empty():
		return
	for p in [panel, sorting]:
		if p.visible:
			p.close()
	var r := add_remote()
	r.global_position = main.player.global_position + main.player.global_basis * Vector3(0, 0.9, -0.5)
	if main.player.held == null:
		main.player.pick_up(r)
		main.toast("Remote control: F switches it on, E puts it down.", 6.0)
	else:
		r.let_go(Vector3.ZERO)

func add_gadget(state: Dictionary) -> Gadget:
	var g := Gadget.new(state)
	main.add_child(g)
	gadgets.append(g)
	return g


func remove(g: Gadget) -> void:
	gadgets.erase(g)
	if main.player.held == g:
		main.player.held = null
	g.queue_free()


func add_box(thing: Dictionary, fresh := true) -> GadgetBox:
	var b := GadgetBox.new(thing)
	b.fresh = fresh
	main.add_child(b)
	boxes.append(b)
	return b


func deliver(thing: Dictionary) -> void:
	var b := add_box(thing)
	b.put_down(main._free_spot(b.size), 0.0)
	Sounds.tell("bell", -10.0)
	main.toast("Ding dong! The %s from the small ads is at the front door of the house." % Gadgets.title(thing), 9.0)


## Takes a thing out of its box: it stands where the box stood, or where you look with it in hand.
func open_box(b: GadgetBox) -> void:
	var in_hand: bool = main.player.held == b
	var at: Variant = main.player.spot() if in_hand else b.global_position
	if in_hand:
		main.player.held = null
	var g := add_gadget(b.thing)
	g.global_transform = b.global_transform
	if at == null:
		g.let_go(Vector3.ZERO)
	else:
		g.put_down(at, main.player.rotation.y if in_hand else b.global_rotation.y)
	boxes.erase(b)
	b.queue_free()
	Sounds.play("rip", g.global_position)
	main.toast("%s, %s old. Look at it with F, or carry it to a place with more light first." % [g.title, Ui.count(g.state.age, "year")], 7.0)


## A mended laptop takes its place among the player's computers.
func make_computer(g: Gadget) -> void:
	var c: Laptop = main.add_computer(USES[g.state.model])
	c.inside = g.state
	c.wifi.from_save(g.state.get("wifi", {}))
	c.put_down(g.global_position, g.global_rotation.y)
	remove(g)
	main.refresh_ports()
	Sounds.play("coin", c.global_position)
	main.toast("Yours, and it runs. F sits you down at it, and it has the same programs as your old one. To open it again, pick it up and press F.", 9.0)


## With a mended computer in hand: it lies down where you look, with what was in it still in it.
func open_computer(c: Laptop) -> void:
	var at: Variant = main.player.spot()
	var why := _still_at_work(c)
	if why == "" and at == null:
		why = "Look at a place where it can lie, then press F."
	if why != "":
		main.toast(why, 4.0)
		return
	c.desk.ide.save()
	# Until 0.6.1 the game forgot what was inside. Those get what such a laptop usually has.
	var state: Dictionary = c.inside if c.inside else Gadgets.make("laptop", 9, "works", ads._rng)
	state.wifi = c.wifi.to_save()
	main.player.held = null
	main.computers.erase(c)
	c.queue_free()
	var g := add_gadget(state)
	g.put_down(at, main.player.rotation.y)
	main.refresh_ports()
	open_gadget(g)


## Why a computer can't be opened now, or nothing.
func _still_at_work(c: Laptop) -> String:
	if c.desk.ide.busy:
		return "It is still compiling a sketch."
	if c.webcam.recording:
		return "Its webcam is still recording."
	for a in main.addons:
		if a is Cameras and a.uploads.pc == c and not a.uploads.now().is_empty():
			return "It is still sending a video."
	return ""


static func opens(held: Carryable) -> bool:
	return held is Laptop and USES.values().has(held.model)


## Somebody has bought something of the player's and comes to fetch it.
func sold(g: Gadget) -> void:
	var price: float = g.state.sale
	remove(g)
	ads.changed.emit()
	main.bank.earn(price, Ads.NAME)
	Sounds.tell("bell", -10.0)
	main.toast("Ding dong! Somebody came for your %s and paid %s." % [g.title, Bank.dollars(price)], 8.0)


func open_gadget(g: Gadget) -> void:
	if g.state.has("street"):
		street.claim(g)
	main._set_mode("scrap")
	panel.open(g)


func open_crate() -> void:
	main._set_mode("scrap")
	sorting.open()


# ---- saving

func to_save() -> Variant:
	return {"ads": ads.to_save(), "street": street.to_save(), "box": box.to_save(), "crate": main._xf(crate), "remotes": remotes.map(func(r): return main._xf(r)),
		"gadgets": gadgets.map(func(g): return {"thing": g.state, "at": main._xf(g), "on": g.on}),
		"boxes": boxes.map(func(b): return {"thing": b.thing, "at": main._xf(b), "fresh": b.fresh})}


func from_save(d: Variant) -> void:
	for g in gadgets.duplicate():
		remove(g)
	ads.from_save(d.get("ads", {}))
	ads.fill()
	box.from_save(d.get("box", {}))
	street.from_save(d.get("street", {}))
	if d.has("crate"):
		crate.global_transform = main._to_xf(d.crate)
	for s in d.get("remotes", []):
		add_remote().global_transform = main._to_xf(s)
	for s in d.get("gadgets", []):
		if Gadgets.MODELS.has(s.thing.model):
			var g := add_gadget(Gadgets.read(s.thing))
			g.global_transform = main._to_xf(s.at)
			g.switch(s.get("on", false))
	for s in d.get("boxes", []):
		if Gadgets.MODELS.has(s.thing.model):
			add_box(Gadgets.read(s.thing), s.fresh).global_transform = main._to_xf(s.at)
