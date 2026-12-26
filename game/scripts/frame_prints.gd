class_name FramePrints
## Printed parts on frames: wheels, propellers, brackets and whatever else the player has drawn. Such a piece has
## its goods ("print:...") as its kind, and all there is to know about it is worked out from its shape, its plastic
## and how it was printed, see wheel.rs, blade.rs and snap.rs. One that broke has `cut` as well: the planes that
## it broke along, as [x, y, z of the normal, distance in metres, 1 or -1 for the side that is left].

const MM := 0.001
const BORE := Vector2(5.0, 5.65)  ## mm, a hole that goes onto an axle of 5 mm
const SCREW := Vector2(2.9, 4.6)  ## and one that takes an M3 screw
const TIGHT := 5.1  ## an axle in a wider hole than this sits to one side of it
const ROCKETRY := ["fin", "nose", "bay"]
const HOLD := 0.0038  ## metres: a screw that is held with that many newtons resists bending with this many newton metres each

static var _known := {}


static func is_print(piece: Dictionary) -> bool:
	return Prints.is_print(piece.kind)


## Kinds in the drawers that could go on a frame, the newest first.
static func kinds(bank: Bank) -> Array:
	var out := Prints.made.keys().filter(func(g): return bank.count(g) > 0 and not Prints.made[g].role in ROCKETRY)
	out.reverse()
	return out


## What there is to know about such a piece, like the entries of Framing.KINDS, with more: `made` (as Printed wants
## it), `rolls` (see wheel.rs) or `flies` (see blade.rs), `cuts` (see snap.rs), `boxes` it fills, and `turn` and
## `origin`, which take the shape's millimetres to the piece's.
static func of(piece: Dictionary) -> Dictionary:
	var key: String = piece.kind + (str(piece.cut) if piece.get("cut") else "")
	if not _known.has(key):
		_known[key] = _work_out(piece.kind, piece.get("cut", []))
	return _known[key]


static func made_of(r: Dictionary) -> Dictionary:
	return Prints.STUFF[r.stuff].merged({"infill": r.infill, "down": RocketPrints.down_of(r)})


static func _work_out(goods: String, cut: Array) -> Dictionary:
	var r: Dictionary = Prints.made.get(goods, {})
	var skin := Prints.faces(r.mesh) if r else PackedVector3Array()
	if skin.is_empty():
		return {"name": "Printed part", "mass": 0.01, "size": Vector3.ONE * 0.01, "holes": [], "about": "Its shape is gone.", "lost": true}
	var out := study(skin, r, cut)
	out.about = _words(out, r)
	return out


## The same for a shape that needn't be printed yet: `r` has name, role, stuff, infill, down, grams and holes.
static func study(skin: PackedVector3Array, r: Dictionary, cut := []) -> Dictionary:
	var ends := _ends(r.holes)
	var bores := ends.filter(func(e): return e.wide >= BORE.x and e.wide <= BORE.y)
	if not r.role in ["wheel", "prop"] and bores.any(func(e): return (e.at - bores[0].at).cross(bores[0].out).length() > 1.0):
		bores = []  # several next to each other are for M5 screws
	var box: Dictionary = Triangles.measure(skin)
	var turn := Basis(Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(0, 1, 0))  # what stood up stays up
	var origin: Vector3 = (box.low + box.high) / 2.0
	var made := made_of(r)
	var mass: float = r.grams / 1000.0
	var whole: float = absf(box.volume)
	var rolls := {}
	var flies := {}
	if bores:
		var b: Dictionary = bores[0]
		var way: Vector3 = b.out if b.out[b.out.abs().max_axis_index()] > 0.0 else -b.out
		origin = b.at - b.out * b.deep / 2.0
		var up := _to(way, Vector3.UP)
		var blade := _blade(up, origin, skin, mass, made)
		var side := _to(way, Vector3.RIGHT)
		var round_: Dictionary = _parse(Printed.wheel(Transform3D(side, -(side * origin)) * skin, mass, _laid(made, side)))
		var egg: bool = round_.is_empty() or round_.oval > round_.r * 0.5
		if blade and (r.role == "prop" or r.role != "wheel" and egg and blade.lift > 0.15 and blade.pitch > 0.01):
			flies = blade
			turn = up
		elif round_:
			rolls = round_
			turn = side
	for c in cut:
		skin = _halve(skin, Transform3D(turn, -(turn * origin)), c)
	if cut:
		mass *= absf(Triangles.measure(skin).volume) / maxf(whole, 0.001)
		if flies:  # what is left of it flies as it is now
			flies = _blade(turn, origin, skin, mass, made)
	var here := Transform3D(turn, -(turn * origin)) * skin
	made = _laid(made, turn)
	var low := Vector3.INF
	var high := -Vector3.INF
	var feel := Printed.corners(here)
	for p in feel:
		low = low.min(p)
		high = high.max(p)
	if feel.is_empty():
		low = -Vector3.ONE
		high = Vector3.ONE
	var out := {"name": r.name, "mass": maxf(mass, 0.0002), "size": (high - low) * MM, "middle": (low + high) / 2.0 * MM, "printed": true, "turn": turn, "origin": origin,
		"feel": Array(feel).map(func(p): return p * MM), "made": made, "faces": here, "holes": []}
	for e in ends:
		var at: Vector3 = turn * (e.at - origin)
		var way: Vector3 = (turn * e.out).normalized()
		var bore: bool = e in bores
		if not bore and (e.wide < SCREW.x or e.wide > SCREW.y) or cut and not _there(here, at, way, e.wide, e.deep):
			continue
		var holds := Printed.holds(here, at, way, e.wide, e.deep, made)
		var hole := {"at": at * MM, "out": way, "wide": e.wide * MM, "deep": e.deep * MM, "holds": holds}
		if bore:  # it is pushed on until the axle's end is where the nut goes
			hole.merge({"bore": true, "deep": 0.0, "at": at * MM + way * (-0.001 if flies else 0.002)}, true)
		out.holes.append(hole)
	var gap: float = maxf(bores[0].wide - TIGHT, 0.0) / 2.0 * MM if bores else 0.0
	if rolls:
		if gap > 0.0:  # a loose hole is one off its middle, as far as it is loose
			for i in rolls.shape.size():
				rolls.shape[i] -= gap * cos(TAU * i / rolls.shape.size())
			rolls.off += gap
			rolls.hop += 2.0 * gap
			rolls.heavy[0] -= mass * gap
		out.rolls = rolls
		out.wheel = {"r": rolls.r, "w": rolls.w, "tyre": rolls.tyre}
	elif flies:
		flies.heavy[0] -= mass * gap
		out.flies = flies
		out.prop = {"d": flies.d, "pitch": flies.pitch, "hand": flies.hand}
	if not flies:
		out.cuts = _parse(Printed.cuts(here, mass, made))
	if not rolls and not flies:
		out.boxes = Printed.blocks(here).map(func(b: AABB): return AABB(b.position * MM, b.size * MM))
	return out


static func _parse(json: String) -> Variant:
	return JSON.parse_string(json) if json else {}


static func _blade(up: Basis, origin: Vector3, skin: PackedVector3Array, mass: float, made: Dictionary) -> Dictionary:
	return _parse(Printed.blade(Transform3D(up, -(up * origin)) * skin, mass, _laid(made, up)))


static func _to(from: Vector3, to: Vector3) -> Basis:
	return Basis(Quaternion(from, to))


static func _laid(made: Dictionary, turn: Basis) -> Dictionary:
	return made.merged({"down": turn * made.down}, true)


## The ends of its holes: at, out, wide, and deep: how far it is to the other end. In millimetres.
static func _ends(holes: Array) -> Array:
	var out := holes.map(func(h): return {"at": Vector3(h[0], h[1], h[2]), "out": Vector3(h[3], h[4], h[5]), "wide": float(h[6]), "deep": 3.0})
	for e in out:
		for o in out:
			var off: Vector3 = e.at - o.at
			var deep := off.dot(e.out)
			if o.out.dot(e.out) < -0.99 and o.wide == e.wide and deep > 0.1 and (off - e.out * deep).length() < 0.05:
				e.deep = minf(e.deep, deep) if e.has("met") else deep
				e.met = true
	return out


## Whether what is left still has plastic all the way round a hole.
static func _there(here: PackedVector3Array, at: Vector3, way: Vector3, wide: float, deep: float) -> bool:
	var side := way.cross(Vector3(0.31, 0.52, 0.79)).normalized()
	for i in 8:
		var hit := Triangles.hit(here, at - way * deep / 2.0, side.rotated(way, TAU * i / 8))
		if not hit or hit.at.distance_to(at - way * deep / 2.0) > wide * 0.8:
			return false
	return true


## What is left on one side of a plane. `c` is in the piece's metres, `to` takes the shape there in millimetres.
static func _halve(skin: PackedVector3Array, to: Transform3D, c: Array) -> PackedVector3Array:
	var n := Vector3(c[0], c[1], c[2])
	var gone: Vector3 = -n * c[4]
	var block := Solid.prism(Solid.rect(2000.0, 2000.0), 0.0, 1000.0)
	var there := Transform3D(Basis(Quaternion(Vector3(0, 0, 1), gone)) if absf(gone.z) < 0.9999 else Basis() if gone.z > 0 else Basis(Vector3.RIGHT, PI), n * c[3] * 1000.0)
	return Solid.combine([[skin, false], [to.affine_inverse() * (there * block), true]])


# ---- in words

static func _rpm(speed: float) -> int:
	return int(snappedf(speed * 60.0 / TAU, 100.0))


## What makes a wheel hop, or "".
static func _hops(w: Dictionary) -> String:
	if w.hop < 0.0008:
		return ""
	if w.off * 2.0 > w.oval:
		return "Its hole sits %s mm off the middle, so it hops by %s mm in every turn." % [Ui.num(snappedf(w.off * 1000, 0.1)), Ui.num(snappedf(w.hop * 1000, 0.1))]
	return "It isn't round, and hops by %s mm in every turn." % Ui.num(snappedf(w.hop * 1000, 0.1))


static func _wheel_words(w: Dictionary) -> String:
	var g: Array = w.tyre.grip
	var out := "It holds on to concrete %d %% as well as a rubber tyre, and %d %% on grass." % [roundi(g[0] / 0.95 * 100), roundi(g[1] / 0.5 * 100)]
	if w.soft < 0.3:
		out += " Hard plastic slides."
	return (_hops(w) + " " if _hops(w) else "It is round. ") + out


static func _blade_words(b: Dictionary) -> String:
	if b.blades == 0 or b.lift < 0.05:
		return "It moves no air to speak of."
	var out := "%d %s, %d mm across with a pitch of %d mm. Turns to the %s, and pushes %s as hard as a bought one with two blades." % [
		b.blades, "blade" if b.blades == 1 else "blades", roundi(b.d * 1000), roundi(b.pitch * 1000), "left" if b.hand > 0 else "right", "%d %%" % roundi(b.lift * 100) if b.lift < 1.25 else "%.1f times" % b.lift]
	if _uneven(b) > 0.4:
		out += " It is heavier on one side, and will shake."
	if b.soft < 1100.0:
		out += " So soft that it twists itself flat when it turns fast."
	if b.burst < 1600.0:
		out += " Flies apart at %d turns a minute; a drone hovers with about %d." % [_rpm(b.burst), 6000]
	return out


## How far its middle of mass is off the shaft, in millimetres.
static func _uneven(b: Dictionary) -> float:
	return Vector2(b.heavy[0], b.heavy[1]).length() / maxf(b.mass, 1e-4) * 1000.0


static func _words(i: Dictionary, r: Dictionary) -> String:
	var out := "Printed, %s, %s g. " % [Prints.STUFF[r.stuff].name, Ui.num(snappedf(i.mass * 1000, 0.1))]
	if i.has("rolls"):
		return out + _wheel_words(i.rolls)
	if i.has("flies"):
		return out + _blade_words(i.flies.merged({"mass": i.mass}))
	var bad := _misfits(r.holes)
	if i.holes.is_empty():
		return out + (bad if bad else "It has no holes for screws, but glue holds it anywhere.")
	return out + bad


## Holes that nothing goes into, in words, or "".
static func _misfits(holes: Array) -> String:
	for h in holes:
		if h[6] > 4.6 and h[6] < BORE.x:
			return "Its hole of %s mm is too narrow for an axle of 5 mm." % Ui.num(h[6])
		if h[6] > BORE.y and h[6] < 9.0:
			return "Its hole of %s mm is too wide for an axle of 5 mm: it would fall off." % Ui.num(h[6])
	if holes and holes.all(func(h): return h[6] > SCREW.y and h[6] < 9.0):
		return "Its holes of %s mm are too wide for the M3 screws that hold frames together." % Ui.num(holes[0][6])
	return ""


## For the Print page: what a design will be good for on a frame, or "".
static func promise(shape: Shape, grams: float, stuff: String, infill: float, down: Vector3) -> String:
	if shape.role in ROCKETRY + ["box"] or shape.faces().is_empty():
		return ""
	var holes := shape.holes().map(func(h): return [h.at.x, h.at.y, h.at.z, h.out.x, h.out.y, h.out.z, h.wide])
	var wants := {"wheel": "a wheel", "prop": "a propeller"}
	if holes.is_empty():
		return "\nIt has no hole for an axle yet." if wants.has(shape.role) else ""
	var i := study(shape.faces(), {"name": shape.name, "role": shape.role, "stuff": stuff, "infill": infill, "down": [down.x, down.y, down.z], "grams": grams, "holes": holes})
	if i.has("rolls"):
		return "\nAs a wheel: " + _wheel_words(i.rolls)
	if i.has("flies"):
		return "\nAs a propeller: " + _blade_words(i.flies.merged({"mass": i.mass}))
	if wants.has(shape.role):
		return "\nIt won't be %s. %s" % [wants[shape.role], _misfits(holes) if _misfits(holes) else "An axle needs a hole of 5.2 mm."]
	if i.holes.is_empty():
		return "\n" + _misfits(holes) if _misfits(holes) else ""
	# How much it carries as an arm: held at one end, pulled at the other.
	var least := INF
	for c in i.cuts:
		var far: float = maxf(absf(c.far[0] - c.at[0]), maxf(absf(c.far[1] - c.at[1]), absf(c.far[2] - c.at[2]))) * 2.0
		if far > 0.005:
			least = minf(least, minf(c.bend[0], c.bend[1]) / far)
	return "\nOn a frame: breaks from about %d N at its end." % roundi(least) if least < 5000.0 else ""


# ---- how it looks

static func dress(n: Node3D, p: Dictionary) -> void:
	var i := of(p)
	if i.has("lost"):
		MeshKit.box(n, i.size, MeshKit.mat(Color(0.5, 0.5, 0.5), 0.6))
		return
	var r: Dictionary = Prints.made[p.kind]
	if not i.has("mesh"):
		i.mesh = Prints.mesh(r.mesh)
		if p.get("cut"):
			var back := Transform3D(i.turn, -(i.turn * i.origin)).affine_inverse() * (i.faces as PackedVector3Array)
			i.mesh = Solid.mesh(back, Triangles.shade(back, 32.0))
	var down := RocketPrints.down_of(r)
	var laid := Transform3D(Prints.lay(down), Vector3.ZERO) * Prints.mesh(r.mesh).get_aabb()
	var hub := Node3D.new()
	hub.name = "blades"
	n.add_child(hub)
	MeshKit.add(hub, i.mesh, Prints.plastic(r.bands, down, laid.position.z, r.infill)).transform = Transform3D(i.turn.scaled(Vector3.ONE * MM), -(i.turn * i.origin) * MM)
	if i.has("prop"):
		var disc := MeshKit.cyl(n, i.prop.d / 2, 1.5 * MM, FrameLook._haze(), Vector3.ZERO, Vector3.ZERO, -1, 48)
		disc.name = "disc"
		disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		disc.visible = false


# ---- telling the simulation

## Adds to the definition of a frame what its printed pieces are really like. Returns what the numbers of the cuts
## stand for: [the piece's id, the cut in the piece's own axes].
static func tell(f: Frame, out: Dictionary) -> Array:
	var cuts := []
	out.merge({"rims": [], "blades": [], "heavy": [], "cuts": []})
	for k in out.joints.size():
		var j: Dictionary = f.joints[f._numbers[k]]
		for id in [j.a, j.b]:
			var p := f.find(id)
			if is_print(p):
				_weaken(out.joints[k], p, j)
	for p in f.pieces:
		if not is_print(p) or of(p).has("lost"):
			continue
		var i := of(p)
		var b: Basis = p.at.basis
		var num: int = f._index[p.id]
		if f._wheel_of.has(p.id):
			var shaft: int = f._wheel_of[p.id][0]
			var it: Dictionary = i.get("rolls", i.get("flies", {}))
			var off := b * (Vector3(0, it.heavy[0], it.heavy[1]) if i.has("rolls") else Vector3(it.heavy[0], 0, it.heavy[1]))
			out.heavy.append({"shaft": shaft, "piece": num, "at": Frame._v(p.at.origin), "off": Frame._v(off)})
			if i.has("rolls"):
				out.shafts[shaft].inertia += it.inertia - 0.6 * i.mass * i.wheel.r * i.wheel.r
				for w in out.wheels.size():
					if out.wheels[w].piece == num:
						out.rims.append({"wheel": w, "shape": it.shape, "up": Frame._v(b.y), "ahead": Frame._v(b.z)})
			else:
				out.shafts[shaft].inertia += it.inertia - 0.05 * i.mass * it.d * it.d
				for w in out.props.size():
					if out.props[w].piece == num:
						out.blades.append({"prop": w, "lift": it.lift, "brake": it.brake, "burst": it.burst, "soft": it.soft})
		for c in i.get("cuts", []):
			var there: Dictionary = c.duplicate()
			there.piece = num
			for k in ["at", "far"]:
				there[k] = Frame._v(p.at * _vec(c[k]))
			for k in ["out", "u", "v"]:
				there[k] = Frame._v(b * _vec(c[k]))
			out.cuts.append(there)
			cuts.append([p.id, c])
	return cuts


static func _vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])


## A screw holds no better than the plastic around it.
static func _weaken(joint: Dictionary, p: Dictionary, j: Dictionary) -> void:
	if j.how in ["glue", "strap"]:
		return
	var best := {}
	for h in of(p).holes:
		if h.has("holds") and (best.is_empty() or (p.at * h.at).distance_to(j.at) < (p.at * best.at).distance_to(j.at)):
			best = h
	if best and (p.at * best.at).distance_to(j.at) < 0.005:
		joint.shear = minf(joint.shear, maxf(best.holds.y, 1.0))
		if j.how == "screw":
			joint.pull = minf(joint.pull, maxf(best.holds.x, 1.0))
			joint.bend = minf(joint.bend, maxf(best.holds.x * HOLD, 0.005))


# ---- breaking

## A piece has broken along one of its cuts. What is left are two pieces, each with the joints on its side.
static func snap(f: Frame, id: int, c: Dictionary) -> void:
	var p := f.find(id)
	if p.is_empty():
		return
	f.told.emit(why(p, c))
	_part(f, p, _vec(c.out), _vec(c.out).dot(_vec(c.at)), Vector3.ZERO)


## A propeller has lost a blade: it turned too fast, or it hit something.
static func burst(f: Frame, id: int, speed: float, hit := false) -> void:
	var p := f.find(id)
	if p.is_empty() or not of(p).has("flies"):
		return
	var b: Dictionary = of(p).flies
	if b.blades == 0:
		return
	var way := Vector3(sin(b.way), 0, cos(b.way))
	f.told.emit(("A blade of the %s has broken off: it hit something." % of(p).name) if hit else why_burst(p))
	Sounds.play("bang", f.global_position, -6.0, 1.9, 250.0)
	var out: Vector3 = way.cross(Vector3.UP) * -speed * b.d * 0.3
	_part(f, p, way, maxf(b.root, 0.0) if b.root > 0.004 else 0.0, (p.at.basis * (out + way * 2.0)).limit_length(25.0))


static func _part(f: Frame, p: Dictionary, n: Vector3, d: float, flung: Vector3) -> void:
	if f.whole.is_empty():
		f.whole = {"pieces": f.pieces.duplicate(true), "joints": f.joints.duplicate(true)}
	var off := p.duplicate(true)
	off.id = f.next_id
	f.next_id += 1
	p.cut = p.get("cut", []) + [[n.x, n.y, n.z, d, -1.0]]
	off.cut = off.get("cut", []) + [[n.x, n.y, n.z, d, 1.0]]
	off.of = p.get("of", p.id)  # what it was a part of
	if flung:
		off.flung = flung
	f.pieces.append(off)
	var back: Transform3D = p.at.affine_inverse()
	var gone := []
	for i in f.joints.size():
		var j: Dictionary = f.joints[i]
		for side in ["a", "b"]:
			if j[side] == p.id:
				var at: Vector3 = back * (j.at as Vector3)
				if at.dot(n) > d and not j.how == "press":
					j[side] = off.id
				elif j.how == "press" and not of(p).holes.any(func(h): return h.has("bore")):
					gone.append(i)  # its hole has broken open
	f._break(gone)


## Why a piece broke there, for the player.
static func why(p: Dictionary, c: Dictionary) -> String:
	var i := of(p)
	var out := "The %s has snapped! " % i.name
	var thick: float = c.thick * 1000.0
	if c.grain > 0.5 and i.made.between < 0.8:
		return out + "Its layers lay across the pull there, and only their hold on one another was left. Print it lying on another side."
	if thick < 3.0:
		return out + "It was only %s mm thick there. Make it thicker, or add a rib." % Ui.num(snappedf(thick, 0.1))
	if i.made.infill < 0.35 and thick > 4.0:
		return out + "Inside it was mostly air there: print it half full or solid."
	return out + "That was more than %s mm of this plastic can take. Make it wider or thicker there." % Ui.num(snappedf(thick, 0.1))


static func why_burst(p: Dictionary) -> String:
	var i := of(p)
	var b: Dictionary = i.flies
	var out := "The %s has flown apart at %d turns a minute! " % [i.name, _rpm(b.burst)]
	if b.grain > 0.5:
		return out + "Its layers lay across the blades. Print it lying flat, so that the lines run along them."
	if b.root < 0.004:
		return out + "Its hub was too weak for the pull of the blades."
	return out + "Its blades were only %s mm thick near the hub: too thin for the pull and the push of the air." % Ui.num(snappedf(b.thick * 1000, 0.1))


## Kinds that have to be printed again before a frame can be put together as it was: goods to how many.
static func broken(f: Frame, bits: Array) -> Dictionary:
	var out := {}
	var whole: Array = f.whole.get("pieces", [])
	for p in bits.reduce(func(all, d): return all + d.pieces, f.pieces.duplicate()):
		if p.get("cut") and not p.has("of"):
			for o in whole:
				if o.id == p.id and not o.get("cut"):
					out[p.kind] = out.get(p.kind, 0) + 1
	return out
