class_name OwnPcs
extends Node3D
## PCs that the player has put together. The case is a Gadget with parts in it; a screen from the Parts
## Bin or the flea market that stands near one that runs plugs itself in and is a computer then. Its
## cores decide how it compiles, and its graphics card how much it mines.

const CABLE := 2.5  ## metres from a screen to its PC
const STRONG := 6  ## cores from which on a PC compiles while the player pauses

var main: Node
var hosts := {}  ## the PC of each screen that has one
var _cables := {}
var _covers := {}
var _wait := 0.0


## What a PC can do: cores, megahashes a second, and watts.
static func facts(g: Dictionary) -> Dictionary:
	var at := func(ref: String) -> float: return g.bits[ref].get("value", Gadgets.MODELS.pc.bits[ref].value) if g.bits[ref].in and not g.bits[ref].loose else 0.0
	var cores: float = at.call("CPU")
	var card: float = at.call("GPU")
	return {"cores": int(cores), "hash": card + cores * 0.5, "watts": roundi(25.0 + cores * 9.0 + Gadgets.card_amps(card) * 12.0)}


static func sentence(g: Dictionary) -> String:
	var f := facts(g)
	return "%s%s. It mines %.0f MH/s. A screen within %.1f m of it plugs itself in." % [Ui.count(f.cores, "core"), ": compiles while you pause, so uploads start at once" if f.cores >= STRONG else "", f.hash, CABLE]


## What the Miner needs to know about a screen: its first one mines for the PC.
func spec(c: Laptop) -> Dictionary:
	var base: Dictionary = Goods.MACHINES[c.model]
	if not hosts.has(c):
		return base
	var f := facts(hosts[c].state)
	var first: Laptop = hosts.find_key(hosts[c])
	return base.merged({"name": hosts[c].title, "hash": f.hash if first == c else 0.0, "watts": f.watts if first == c else 25}, true)


## How many files a computer compiles at once. `usual` is what the other ones do. A PC with two cores
## does half of that. More than usual doesn't help, a sketch has too few files (measured).
func jobs(c: Laptop, usual: int) -> int:
	return clampi(roundi(usual * facts(hosts[c].state).cores / 4.0), 1, usual) if hosts.has(c) else usual


func ahead(c: Laptop) -> bool:
	return hosts.has(c) and facts(hosts[c].state).cores >= STRONG


func _process(delta: float) -> void:
	_wait -= delta
	if _wait < 0.0:
		_wait = 0.3
		for c in main.computers:
			if c.model == "monitor":
				_plug(c)


func _host_of(c: Laptop) -> Gadget:
	var best: Gadget = null
	if c.held:
		return null
	for g in Scrap.it.gadgets:
		if g.state.model == "pc" and g.on and not g.held and g.now.get("runs", false) and g.global_position.distance_to(c.global_position) < CABLE:
			if best == null or g.global_position.distance_to(c.global_position) < best.global_position.distance_to(c.global_position):
				best = g
	return best


func _plug(c: Laptop) -> void:
	var g := _host_of(c)
	if not _covers.has(c):
		_covers[c] = _cover()
		c._view.add_child(_covers[c])
		c.tree_exiting.connect(_forget.bind(c))
	if g == null and hosts.has(c):
		hosts.erase(c)
		c.mining = false
		Sounds.play("click", c.global_position, -10.0, 0.8)
	elif g and hosts.get(c) != g:
		hosts[c] = g
		Sounds.play("click", c.global_position, -8.0, 1.2)
	c.lit = g != null
	c.desk.visible = c.lit
	_covers[c].visible = not c.lit
	var ends := [c.usb_point(), g.to_global(Vector3(0.1, 0.05, -g.size.z / 2))] if g else []
	if _cables.has(c) and _cables[c].ends == ends:
		return
	if _cables.has(c):
		_cables[c].mesh.queue_free()
		_cables.erase(c)
	if g:
		var m := MeshInstance3D.new()
		m.material_override = MeshKit.mat(Color(0.06, 0.06, 0.07), 0.5)
		m.mesh = MeshKit.tube(MeshKit.arch(ends[0], ends[1], 0.05), 0.003, 6)
		add_child(m)
		_cables[c] = {"mesh": m, "ends": ends}


func _forget(c: Laptop) -> void:
	hosts.erase(c)
	_covers.erase(c)
	if _cables.has(c):
		_cables[c].mesh.queue_free()
		_cables.erase(c)


## What a screen without a PC shows.
func _cover() -> Control:
	var p := ColorRect.new()
	p.color = Color(0.01, 0.015, 0.03)
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	var l := Label.new()
	l.text = "No signal\n\nThis screen plugs itself into a PC that is switched on,\nruns, and stands no more than %.1f m away." % CABLE
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", 34)
	l.add_theme_color_override("font_color", Color(0.45, 0.6, 0.85))
	l.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.add_child(l)
	return p
