class_name RocketPrints
## Printed fins, nose cones and electronics bays on a rocket. A stage has `fin_part`, the goods its fins are (or
## "" for the usual ones), and `lost`, the numbers of those that have torn off. A design has `nose_part` and
## `bay_part`. What such a part does in the air is worked out from its shape alone, see printed.rs.

const OVER := ShapeKit.OVER  ## mm that a nose or a bay reaches over what is below it
const FAST := 250.0  ## m/s, more than any rocket here gets to
const HALF := 0.461  ## how blunt the usual nose cone is

static var _facts := {}  ## what has been worked out already: goods to its numbers


# ---- the parts

static func made(goods: String) -> Dictionary:
	return Prints.made.get(goods, {})


## Kinds with a role that are in the drawers, or on the rocket already.
static func kinds(role: String, bank: Bank, now: String) -> Array:
	var out := Prints.made.keys().filter(func(g): return made(g).role == role and (g == now or bank.count(g) > 0))
	out.reverse()
	return out


static func down_of(r: Dictionary) -> Vector3:
	return Vector3(r.down[0], r.down[1], r.down[2])


## As Printed.fin has it, with the lower end of its root in `base` (metres). Empty when it is no use as a fin.
static func fin(goods: String) -> Dictionary:
	if not _facts.has(goods):
		var r := made(goods)
		_facts[goods] = Printed.fin(Prints.faces(r.mesh), r.grams / 1000.0, Prints.STUFF[r.stuff].merged({"infill": r.infill, "down": down_of(r)})) if r else {}
	return _facts[goods]


## As Printed.cone has it, with `mass` in kg, `middle`, the height of its centre of mass above the seam in mm, and
## `seat`: the widest board it can carry, as width, and from and to which height above the seam it stands.
static func cone(goods: String) -> Dictionary:
	if not _facts.has(goods):
		var r := made(goods)
		var skin := Prints.faces(r.mesh)
		var m := Triangles.measure(skin)
		var c := Printed.cone(skin, OVER)
		c.mass = r.grams / 1000.0
		c.middle = m.middle.z - m.low.z - OVER
		# A nose gets narrower, so it is a matter of length against width: twice as long as wide is what boards are.
		var least := 10.0
		var most: float = c.wide * 2.0
		for i in 9:
			var w := (least + most) / 2.0
			var at := Printed.room(skin, w)
			if at.y - at.x >= (minf(w * 1.6, c.length * 0.8) if r.role == "nose" else c.length * 0.6):
				least = w
			else:
				most = w
		var room := Printed.room(skin, least)
		c.seat = Vector3(least, room.x - OVER, room.y - OVER) if room.y - room.x > 10.0 else Vector3.ZERO
		_facts[goods] = c
	return _facts[goods]


## Why a printed nose or bay doesn't go on a body, or "".
static func misfit(goods: String, body: String) -> String:
	var b: Dictionary = Rocketry.BODIES[body]
	var r: float = b.wide * 500.0
	var c := cone(goods)
	if b.has("tube"):
		return "" if c.outside <= r and c.outside > r - 2.5 else "Doesn't fit into this tube."
	return "" if c.inside >= r and c.inside < r + 2.5 else "Doesn't fit over this bottle."


## Takes off what is there no more, or doesn't fit.
static func settle(d: Dictionary) -> void:
	for s in d.stages:
		if s.fin_part and fin(s.fin_part).is_empty():
			s.fin_part = ""
		if s.fin_part == "" or s.fins == 0:
			s.lost = []
	for k in ["nose_part", "bay_part"]:
		if d[k] and (not d.nose_cone or not Prints.made.has(d[k]) or misfit(d[k], d.stages[-1].body)):
			d[k] = ""


# ---- on a design

## Puts printed parts from the drawers into a design in place of the same ones in another color or plastic that
## aren't there. `on` is the design of the rocket it is for, whose parts are there as well.
static func swap(d: Dictionary, bank: Bank, on := {}) -> Dictionary:
	var had := {}
	if on:
		count(on, had)
	var need := {}
	count(d, need)
	for g in need:
		var other := "" if bank.has(g, need[g] - had.get(g, 0)) else Prints.like(g, bank, need[g])
		if other:
			for s in d.stages:
				if s.fin_part == g:
					s.fin_part = other
			for k in ["nose_part", "bay_part"]:
				if d[k] == g:
					d[k] = other
	return d


## Which of a stage's fins are still there.
static func standing(s: Dictionary) -> Array:
	return range(int(s.fins)).filter(func(i): return not i in s.lost)


static func has_front(d: Dictionary) -> bool:
	return d.nose_cone and (d.nose_part != "" or d.bay_part != "")


## Adds the printed parts of a design to a list of kind to number.
static func count(d: Dictionary, out: Dictionary) -> void:
	for s in d.stages:
		if s.get("fin_part", "") and standing(s):
			out[s.fin_part] = out.get(s.fin_part, 0) + standing(s).size()
	for k in ["nose_part", "bay_part"]:
		if d.get(k, ""):
			out[d[k]] = out.get(d[k], 0) + 1


## Where the lower end of a fin's root is glued to a body, above its nozzle, in metres.
static func foot(body: String) -> float:
	var b: Dictionary = Rocketry.BODIES[body]
	return 0.004 if b.has("tube") else 0.034 + b.wide / 2 * 1.47 - 0.08 * b.fin


static func _bay_length(d: Dictionary) -> float:
	return cone(d.bay_part).length / 1000.0 if d.bay_part else 0.0


## From the top of the last stage to the tip.
static func length(d: Dictionary) -> float:
	return _bay_length(d) + (cone(d.nose_part).length / 1000.0 if d.nose_part else Rocketry.stock_nose(d))


## The `front` that the flight model wants.
static func front(d: Dictionary) -> Dictionary:
	var wide: float = Rocketry.BODIES[d.stages[-1].body].wide
	var up := _bay_length(d)
	var out := {"blunt": HALF, "side": wide * up, "board": board_at(d)}
	var tip := Rocketry.stock_nose(d)
	var parts := [[0.035 * wide * tip / (0.11 * 0.16), up + tip * 0.4]]
	out.lift = up + tip * 0.45
	if d.nose_part:
		var c := cone(d.nose_part)
		out.blunt = c.blunt
		out.lift = up + c.lift / 1000.0
		parts = [[c.mass, up + c.middle / 1000.0]]
	if d.bay_part:
		parts.append([cone(d.bay_part).mass, cone(d.bay_part).middle / 1000.0])
	out.mass = parts.reduce(func(a, p): return a + p[0], 0.0)
	out.centre = parts.reduce(func(a, p): return a + p[0] * p[1], 0.0) / out.mass
	return out


## How wide a board it carries, and how long, in mm; zero for none.
static func room(d: Dictionary) -> Vector2:
	var s: Vector3 = cone(d.bay_part if d.bay_part else d.nose_part).seat if d.bay_part or d.nose_part else Vector3.ZERO
	return Vector2(s.x, s.z - s.y)


## The middle of the board, above the last stage, in metres.
static func board_at(d: Dictionary) -> float:
	if not has_front(d):
		return 0.055
	var s: Vector3 = cone(d.bay_part if d.bay_part else d.nose_part).seat
	return (s.y + s.z) / 2000.0


## Why a board doesn't fit in, or "".
static func no_room(d: Dictionary, b: ProtoBoard) -> String:
	var part: String = d.bay_part if d.bay_part else d.nose_part
	var size := Vector2(minf(b.size.x, b.size.z), maxf(b.size.x, b.size.z)) * 1000.0
	var at := Printed.room(Prints.faces(made(part).mesh), size.x - 0.4)
	if at.y - at.x >= size.y - 0.5:
		return ""
	return "This board measures %s x %s mm. The %s has room for %s x %s." % [Ui.num(size.x), Ui.num(size.y), made(part).name, Ui.num(floorf(room(d).x)), Ui.num(floorf(room(d).y))]


# ---- looks

static func _part(n: Node3D, goods: String) -> MeshInstance3D:
	var r := made(goods)
	var mesh := Prints.mesh(r.mesh)
	var laid := Transform3D(Prints.lay(down_of(r)), Vector3.ZERO) * mesh.get_aabb()
	return MeshKit.add(n, mesh, Prints.plastic(r.bands, down_of(r), laid.position.z, r.infill))


## Printed fins around a body, each by its number.
static func fins(n: Node3D, s: Dictionary) -> void:
	for i in standing(s):
		var pole := Node3D.new()
		pole.rotation.y = TAU * i / s.fins
		n.add_child(pole)
		var box := Prints.mesh(made(s.fin_part).mesh).get_aabb()
		var m := _part(pole, s.fin_part)
		m.scale = Vector3.ONE * 0.001
		m.position = Vector3(Rocketry.BODIES[s.body].wide / 2 - 0.0005, foot(s.body) - fin(s.fin_part).base, 0) - Vector3(box.position.x, 0, box.get_center().z) * 0.001


## Nose and bay on top of the last stage, which ends at `y`.
static func front_look(n: Node3D, y: float, d: Dictionary) -> void:
	for k in ["bay_part", "nose_part"]:
		if d[k]:
			var box := Prints.mesh(made(d[k]).mesh).get_aabb()
			var m := _part(n, d[k])
			var mid := box.get_center()
			m.transform = Transform3D(Prints.to_world(), Vector3(0, y - OVER / 1000.0, 0)) * Transform3D(Basis(), -Vector3(mid.x, mid.y, box.position.z))
		if k == "bay_part":
			y += _bay_length(d)
	if d.nose_part == "":
		var top: Dictionary = d.stages[-1]
		RocketLook.nose(n, y, Rocketry.BODIES[top.body].wide / 2, Rocketry.stock_nose(d), false, Rocketry.COLORS[top.color])


# ---- tearing off

## Fin number `i` of a stage has gone: a piece of it flies away from the rocket.
static func tear(rocket: RocketNode, stage: int, i: int) -> void:
	var s: Dictionary = rocket.design.stages[stage]
	var up := 0.0
	for k in stage:
		up += Rocketry.BODIES[rocket.design.stages[k].body].length
	var turn := rocket.global_basis * Basis(Vector3.UP, TAU * i / s.fins)
	var at: Vector3 = rocket.global_transform * Vector3(0, up + foot(s.body), 0) + turn.x * Rocketry.BODIES[s.body].wide / 2
	s.lost.append(i)
	var b := RigidBody3D.new()
	var m := _part(b, s.fin_part)
	var box := m.mesh.get_aabb()
	m.scale = Vector3.ONE * 0.001
	m.position = -box.get_center() * 0.001
	var c := CollisionShape3D.new()
	c.shape = BoxShape3D.new()
	c.shape.size = (box.size * 0.001).max(Vector3.ONE * 0.004)
	b.add_child(c)
	b.collision_layer = 0
	b.collision_mask = 1
	b.mass = maxf(made(s.fin_part).grams / 1000.0, 0.002)
	b.linear_damp = 1.6
	b.angular_damp = 0.4
	b.add_to_group("torn_fins")
	rocket.get_parent().add_child(b)
	b.global_transform = Transform3D(turn, at)
	b.linear_velocity = rocket.sim.velocity() * 0.8 + turn.x * 5.0
	b.angular_velocity = turn * Vector3(randf_range(-9, 9), randf_range(-14, 14), randf_range(-20, 20))
	b.get_tree().create_timer(90.0).timeout.connect(b.queue_free)
	Sounds.play("bang", at, -4.0, 2.2, 250.0)
	rocket.restyle()


## Why it went, for the player.
static func why(goods: String, speed: float) -> String:
	var f := fin(goods)
	if speed > f.flutter * 0.9:
		return "A fin has torn off! From %d m/s on these flutter like a flag. Make them thicker, or shorter." % f.flutter
	return "A fin has broken off at its root! It was too weak for the wind from the side. Make it thicker, or print it lying flat."


## What the workbench has to say about a flight this fast.
static func warning(d: Dictionary, speed: float) -> String:
	for s in d.stages:
		if s.fin_part and s.fins and speed > fin(s.fin_part).flutter * 0.95:
			return " The printed fins start to flutter at %d m/s, and would tear off." % fin(s.fin_part).flutter
	return ""


## For the Print page: what a fin will be good for once it is printed, or "".
static func promise(shape: Shape, grams: float, stuff: String, infill: float, down: Vector3) -> String:
	if shape.role != "fin":
		return ""
	var f: Dictionary = Printed.fin(shape.faces(), grams / 1000.0, Prints.STUFF[stuff].merged({"infill": infill, "down": down}))
	if f.is_empty():
		return "\nThis is no use as a rocket fin: it has to lie flat, with a straight edge on the left."
	if f.flutter > FAST:
		return "\nAs a rocket fin it is steady at any speed that a rocket gets to here."
	return "\nAs a rocket fin it is steady up to %d m/s. Faster than that it flutters, and tears off." % f.flutter


# ---- in the rocket's panel

static func fin_rows(p: RocketPanel, s: Dictionary) -> void:
	var some := kinds("fin", p.bank(), s.fin_part).filter(func(g): return not fin(g).is_empty())
	if s.lost:
		Ui.wrapped(p._box, "%d of %d fins left. The others have torn off." % [standing(s).size(), s.fins] if standing(s) else "All fins have torn off.", p.WIDE, 14, Ui.ACCENT)
		if s.fin_part:
			Ui.button(p._box, "Fit new ones", func(): p._change(func(x): x.stages[p._at].lost = []))
	if some.is_empty():
		return
	var row := p._row("Made of")
	p._toggle(row, "Foam board", s.fin_part == "", func(): p._change(func(x):
		x.stages[p._at].fin_part = ""
		x.stages[p._at].lost = []))
	for g in some:
		var f := fin(g)
		_button(p, row, g, s.fin_part == g, "%s g each. %s" % [Ui.num(f.mass * 1000), "They flutter from %d m/s on." % f.flutter if f.flutter < FAST else "Steady at any speed."], func(x):
			x.stages[p._at].fin_part = g
			x.stages[p._at].lost = []
			x.stages[p._at].fins = maxi(x.stages[p._at].fins, 3))


static func front_rows(p: RocketPanel, d: Dictionary) -> void:
	var body: String = d.stages[-1].body
	for k in [["nose_part", "nose", "Shape", "Usual"], ["bay_part", "bay", "Bay", "None"]]:
		var some := kinds(k[1], p.bank(), d[k[0]])
		if some.is_empty() or not d.nose_cone:
			continue
		var row := p._row(k[2])
		p._toggle(row, k[3], d[k[0]] == "", func(): p._change(func(x): x[k[0]] = ""))
		for g in some:
			var c := cone(g)
			var bad := misfit(g, body)
			var tip := "%s g, %d mm long." % [Ui.num(c.mass * 1000), c.length]
			if c.seat.x > 0.0:
				tip += " Room for a board of %d x %d mm." % [c.seat.x, c.seat.z - c.seat.y]
			_button(p, row, g, d[k[0]] == g, bad if bad else tip, func(x): x[k[0]] = g).disabled = bad != ""


static func _button(p: RocketPanel, row: Node, goods: String, on: bool, tip: String, change: Callable) -> Button:
	return p._toggle(row, "%s (%d)" % [made(goods).name, p.bank().count(goods)], on, func(): p._change(change), tip)
