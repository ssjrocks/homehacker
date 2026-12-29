class_name RunParts
## What marble runs and catapults are built of. Framing takes these pieces in, next to plates and tubes.
##
## "rails" is what a marble rolls on: bars, bent bars, bowls and boxes, in metres around the piece's own middle.
## The model is made from the same list, so one sees what the marble feels. The simulator's side is marbles.rs.
##
## Every rail starts at the back (+z) and goes down by 10 mm to its end, where the next one takes over: their ends
## meet with two screws. A block below each end has holes to the sides and down, for posts.

const MM := 0.001
const SHELF := "Marble runs"
const R := 8.0  ## of a marble, in millimetres
const WEIGHT := 0.0054
const BAR := 1.5
const UP := 6.5  ## from the middle of a block to the bars that a marble rolls on
const GAUGE := 5.0
const GUARD := Vector2(10.5, 8.5)  ## how far out and how much higher the bars at the sides are
const LEAN := 40.0  ## degrees that a catapult's arm leans back when it rests
const BACK := 55.0  ## and how much further it can be pulled
const PIVOT := Vector3(0, 30, -30)
const HOOK := 60.0  ## from the pivot to where the rubber bands are tied to the arm
const POST := Vector3(0, 85, -60)
const ARM := 110.0
const BAND := {"free": 0.060, "k": 90.0, "loss": 0.15}  ## of one rubber band: metres, newtons for a metre more, what it keeps
const STEEL := Color(0.70, 0.71, 0.74)
const RED := Color(0.78, 0.13, 0.10)
const BLUE := Color(0.10, 0.28, 0.62)


static func pieces() -> Dictionary:
	return {
		"rail_100": _rail("Rail, 100 mm", 100.0, 1.6, "Steel bars that a marble rolls on. Its end is 10 mm lower than its start, and the next rail screws on there."),
		"rail_200": _rail("Rail, 200 mm", 200.0, 2.4, "Steel bars that a marble rolls on. Its end is 10 mm lower than its start, and the next rail screws on there."),
		"bend_l": _bend("Bend to the left", 45.0, 1, PI / 2, 2.6),
		"bend_r": _bend("Bend to the right", 45.0, -1, PI / 2, 2.6),
		"turn_l": _bend("U-turn to the left", 30.0, 1, PI, 3.2),
		"turn_r": _bend("U-turn to the right", 30.0, -1, PI, 3.2),
		"funnel": _funnel(),
		"tray": _tray(),
		"post_100": _post(100, 1.2),
		"post_200": _post(200, 1.6),
		"post_300": _post(300, 2.2),
		"board_300": {
			"name": "Base board, 300 x 200 mm", "price": 6.0, "pack": 1, "mass": 0.150, "size": Vector3(300, 5, 200) * MM, "holes": _grid(29, 19, 2.5),
			"model": _board, "about": "Plywood, 5 mm thick, with holes every 10 mm on top. A run that stands on one can be carried about.",
		},
		"catapult": _catapult(),
	}


# ---- the catalogue

## Four bars from one end to the other, in millimetres.
static func _bars(a: Vector3, b: Vector3) -> Array:
	var side := (b - a).cross(Vector3.UP).normalized()
	return [-GAUGE, GAUGE, -GUARD.x, GUARD.x].map(func(x):
		var by: Vector3 = side * x + Vector3(0, UP + (GUARD.y if absf(x) > GAUGE else 0.0), 0)
		return bar(a + by, b + by))


static func bar(a: Vector3, b: Vector3, r := BAR) -> Dictionary:
	return {"form": "rod", "a": a * MM, "b": b * MM, "r": r * MM}


static func block(at: Vector3, size: Vector3, turn := Basis.IDENTITY) -> Dictionary:
	return {"form": "box", "at": at * MM, "size": size * MM, "turn": turn}


static func bowl(at: Vector3, a: Vector2, b: Vector2, r := BAR) -> Dictionary:
	return {"form": "bowl", "at": at * MM, "up": Vector3.UP, "a": a * MM, "b": b * MM, "r": r * MM}


## The block at an end of a rail: `out` points away from the rail there.
static func foot(at: Vector3, out: Vector3) -> Dictionary:
	var side := out.cross(Vector3.UP)
	var holes := []
	for x in [-5, 5]:
		holes.append(Framing._hole(at + out * 5 + side * x, out, 4))
	for s in [-1, 1]:
		holes.append(Framing._hole(at + side * 15 * s, side * s, 5))
	for x in [-10, 0, 10]:
		holes.append(Framing._hole(at + side * x + Vector3(0, -5, 0), Vector3.DOWN, 5))
	return {"holes": holes, "box": block(at, Vector3(30, 10, 10) if absf(out.z) > 0.5 else Vector3(10, 10, 30))}


## A piece from its rails and its blocks. What stands in "rough" is also in the way of other pieces.
static func _of(name_: String, price: float, mass: float, rails: Array, feet: Array, rough: Array, about: String, more := {}) -> Dictionary:
	var boxes := []
	for b in feet.map(func(f): return f.box) + rough:
		boxes.append(AABB(b.at - b.size / 2, b.size))
	var all: AABB = boxes.reduce(func(sum, b): return b if sum == null else sum.merge(b), null)
	var list := rails + feet.map(func(f): return f.box)
	return {
		"name": name_, "price": price, "pack": 1, "mass": mass, "size": all.size, "middle": all.get_center(), "boxes": boxes,
		"holes": feet.reduce(func(sum, f): return sum + f.holes, []), "rails": list, "model": _look.bind(list), "about": about,
	}.merged(more, true)


static func _rail(name_: String, long: float, price: float, about: String) -> Dictionary:
	var a := Vector3(0, 5, long / 2)
	var b := Vector3(0, -5, -long / 2)
	return _of(name_, price, 0.018 + long * 0.00012, _bars(a, b), [foot(a + Vector3(0, 0, -5), Vector3.BACK), foot(b + Vector3(0, 0, 5), Vector3.FORWARD)],
		[block(Vector3(0, UP + 5, 0), Vector3(24, 13, long))], about)


## A bend: 10 mm straight on, round by `angle` to one side, and 10 mm straight on again.
static func _bend(name_: String, r: float, side: int, angle: float, price: float) -> Dictionary:
	var long := 20.0 + r * angle
	var from := Vector3(0, 5, 0)
	var first := Vector3(0, 5 - 100.0 / long, -10)
	var middle := Vector3(-side * r, first.y, -10)
	var out := Vector3.FORWARD.rotated(Vector3.UP, side * angle)
	var last := middle + Vector3(side * r, 0, 0).rotated(Vector3.UP, side * angle) + Vector3(0, -10.0 + 200.0 / long, 0)
	var end := last + out * 10 + Vector3(0, -100.0 / long, 0)
	var rails := _bars(from, first) + _bars(last, end)
	for x in [-GAUGE, GAUGE, -GUARD.x, GUARD.x]:
		var up := Vector3(0, UP + (GUARD.y if absf(x) > GAUGE else 0.0), 0)
		rails.append({"form": "arc", "at": (middle + up) * MM, "up": Vector3.UP, "from": Vector3(side * r + x, 0, 0) * MM, "angle": side * angle, "rise": (last.y - first.y) * MM, "r": BAR * MM})
	var wide := r + 12.0
	var rough := block(Vector3(-side * r / 2 + side * 6, UP + 5, -10 - wide / 2), Vector3(wide, 13, wide)) if angle < 2.0 else block(Vector3(-side * r, UP + 5, -5 - wide / 2), Vector3(2 * wide, 13, wide + 10))
	return _of(name_, price, 0.024 + long * 0.00012, rails, [foot(from + Vector3(0, 0, -5), Vector3.BACK), foot(end - out * 5, out)], [rough],
		"Steel bars that lead a marble round a corner and 10 mm down. Rails screw on at both ends.")


## Under the hole it goes down steeply, or marbles that come out side by side hold each other there.
static func _funnel() -> Dictionary:
	var line := [Vector3(0, 43.7, 26), Vector3(0, 2.6, -28), Vector3(0, -2.5, -40), Vector3(0, -5, -70)]
	var rails := []
	for i in 3:
		rails += _bars(line[i], line[i + 1])
	for s in [-1, 1]:  # what comes two at a time rides up at the sides, and falls in behind
		for x in [[16.0, 16.0, 26], [20.5, 22.5, 20], [23.0, 31.0, 4]]:
			var from := Vector3(s * x[0], 25.5 + 0.7 * x[2] + UP + x[1], x[2])
			var to := Vector3(s * x[0], 7.3 + UP + x[1], -26)
			rails += [bar(from, to), bar(to, Vector3(s * GUARD.x, -3.7 + UP + GUARD.y + 1, -55))]
	var hole := Vector3(0, 64, 0)
	rails.append(block(Vector3(0, 55, 27), Vector3(46, 22, 2)))
	rails.append_array([bowl(hole, Vector2(20, 0), Vector2(20, -6)), bowl(hole, Vector2(20, 0), Vector2(55, 24)), bowl(hole, Vector2(55, 24), Vector2(55, 50))])
	for s in [-1, 1]:  # what carries it
		rails.append(bar(Vector3(s * 12, 0, 45), Vector3(s * 23, 64, 26)))
		rails.append(bar(Vector3(s * 12, -10, -65), Vector3(s * 21, 66, -18)))
	return _of("Funnel, 110 mm", 5.0, 0.052, rails, [foot(Vector3(0, 5, 45), Vector3.BACK), foot(Vector3(0, -5, -65), Vector3.FORWARD)],
		[block(Vector3(0, 82, 0), Vector3(100, 44, 100)), block(Vector3(0, 38, 0), Vector3(48, 56, 56)), block(Vector3(0, 12, -44), Vector3(24, 22, 32))],
		"Catches marbles from above and lets them out below, one after the other. Holds about twenty.")


static func _tray() -> Dictionary:
	var rails := [block(Vector3.ZERO, Vector3(100, 3, 100))]
	for s in [-1, 1]:
		rails.append(block(Vector3(s * 49, 13, 0), Vector3(2, 24, 100)))
		rails.append(block(Vector3(0, 13, s * 49), Vector3(100, 24, 2)))
	var holes := Framing._plate(9, 9).filter(func(h): return h.out.y < 0.0)
	var i := _of("Tray, 100 x 100 mm", 2.5, 0.038, rails, [], rails, "For the end of a marble run. Marbles that fall in stay in.")
	return i.merged({"holes": holes, "model": _look.bind(rails, "tray")}, true)


static func _post(high: int, price: float) -> Dictionary:
	var holes := []
	for x in [-10, 10]:
		for z in [-10, 10]:
			holes.append(Framing._hole(Vector3(x, 0, z), Vector3.DOWN, 3))
	holes.append(Framing._hole(Vector3(0, high, 0), Vector3.UP, 5))
	for i in range(1, high / 10):
		for d in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
			holes.append(Framing._hole(Vector3(0, i * 10, 0) + d * 5, d, 10))
	var parts := [block(Vector3(0, 1.5, 0), Vector3(30, 3, 30)), block(Vector3(0, high / 2.0, 0), Vector3(10, high, 10))]
	var i := _of("Post, %d mm" % high, price, 0.006 + high * 0.0001, parts, [], parts, "Stands on its foot, or screwed to a plate, and carries rails at any height: it has holes every 10 mm on all four sides.")
	return i.merged({"holes": holes, "pack": 2, "model": _look.bind(parts, "post", holes)}, true)


## Holes on top only.
static func _grid(nx: int, nz: int, up: float) -> Array:
	var out := []
	for x in nx:
		for z in nz:
			out.append(Framing._hole(Vector3((x - nx / 2) * 10, up, (z - nz / 2) * 10), Vector3.UP, 5))
	return out


static func _catapult() -> Dictionary:
	var floor_ := block(Vector3.ZERO, Vector3(60, 3, 160))
	var i := _of("Catapult", 14.0, 0.060, [floor_], [], [floor_, block(Vector3(0, 45, -30), Vector3(36, 86, 70))],
		"An arm of 11 cm with a cup for a marble, and rubber bands that pull it up. Look at it and press F to pull it back, and F again to let go. With a servo as its latch, a sketch lets go.")
	return i.merged({
		"holes": Framing._plate(5, 15), "model": _catapult_look,
		"spring": {"mass": 0.013, "off": Vector3(0, 71.5, 0) * MM, "inertia": 8.4e-5},
	}, true)


## The cup at the end of a catapult's arm, around its pivot, as if the arm stood upright. Open to the front.
static func _cup() -> Array:
	return [
		block(Vector3(0, ARM, -4), Vector3(23, 23, 2)),
		block(Vector3(10.5, ARM, -10), Vector3(2, 23, 12)), block(Vector3(-10.5, ARM, -10), Vector3(2, 23, 12)),
		block(Vector3(0, ARM + 10.5, -10), Vector3(23, 2, 12)), block(Vector3(0, ARM - 10.5, -10), Vector3(23, 2, 12)),
	]


# ---- telling the simulation

static func _v(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func _q(b: Basis) -> Array:
	var q := b.orthonormalized().get_rotation_quaternion()
	return [q.x, q.y, q.z, q.w]


## A rail as the simulator wants it, `at` the place of its piece in the frame.
static func _told(r: Dictionary, at: Transform3D) -> Dictionary:
	var out := r.duplicate()
	for k in ["a", "b", "at"]:
		if r.get(k) is Vector3:
			out[k] = _v(at * r[k])
	if r.form == "belt":
		out.way = 1.0
	for k in ["up", "from", "along"]:
		if r.has(k):
			out[k] = _v(at.basis * r[k])
	for k in ["a", "b"]:
		if r.get(k) is Vector2:
			out[k] = [r[k].x, r[k].y]
	if r.has("size"):
		out.size = _v(r.size)
		out.turn = _q(at.basis * r.turn)
	return out


## Everything on a frame that a marble can touch, see RunDef in marbles.rs. Pieces of other kinds are boxes.
static func tell(f: Frame, out: Dictionary, index: Dictionary, arms: Dictionary) -> void:
	var run := {"tracks": [], "springs": [], "beams": [], "eyes": []}
	for p in f.pieces:
		var i := Framing.of(p)
		if i.has("wheel") or i.has("prop") or i.has("blade"):
			continue
		var more := {"piece": index[p.id]}
		if arms.has(p.id):
			more.arm = arms[p.id]
		var rails: Array = i.rails if i.has("rails") else Framing.boxes(p).map(func(b): return {"form": "box", "at": b.get_center(), "size": b.size, "turn": Basis.IDENTITY})
		for r in rails:
			run.tracks.append(_told(r, p.at).merged(more))
			if r.form == "belt" and f._belts.has(p.id):
				run.tracks[-1].merge({"shaft": f._belts[p.id][0], "way": f._belts[p.id][1]})
		for r in i.get("swings", []):
			run.tracks.append(_told(r, p.at).merged(more).merged({"arm": p.arm} if p.has("link") and p.has("arm") else {}, true))
		if i.has("beam") and p.has("part"):
			run.beams.append({"part": p.part, "a": _v(p.at * i.beam[0]), "b": _v(p.at * i.beam[1])})
		if i.has("eye") and p.has("part"):
			run.eyes.append({"part": p.part, "at": _v(p.at * i.eye[0]), "out": _v(p.at.basis * i.eye[1])})
		if i.has("spring"):
			var lean := Transform3D(Basis(Vector3.RIGHT, deg_to_rad(LEAN)), PIVOT * MM)
			for r in _cup():
				run.tracks.append(_told(r, p.at * lean).merged(more).merged({"spring": run.springs.size(), "bounce": 0.1}))
			var on: Transform3D = p.at * lean
			var s := {"id": p.id, "piece": index[p.id], "pivot": _v(on.origin), "axis": _v(on.basis.x), "back": deg_to_rad(BACK), "mass": i.spring.mass, "inertia": i.spring.inertia,
				"off": _v(on.basis * i.spring.off), "post": _v(p.at * (POST * MM)), "hook": _v(on * Vector3(0, HOOK * MM, 0)), "free": BAND.free, "k": BAND.k * p.get("bands", 2), "loss": BAND.loss,
				"opens": p.get("opens", 60.0), "below": p.get("below", false)}
			var servo := f.find(p.link.servo) if p.has("link") else {}
			if servo.has("part"):
				s.latch = servo.part
			run.springs.append(s)
	out.run = run


# ---- how they look

static func _paint(form: Dictionary, look: String) -> Material:
	match look:
		"tray": return MeshKit.mat(BLUE, 0.4)
		"post": return MeshKit.mat(Color(0.24, 0.25, 0.28), 0.5, 0.3)
	match form.form:
		"box": return MeshKit.mat(RED, 0.45)
		"bowl":
			var m := MeshKit.mat(Color(0.16, 0.42, 0.80), 0.3)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			return m
	return MeshKit.mat(STEEL, 0.25, 0.9)


static func _look(rails: Array, look := "", holes := []) -> Node3D:
	var n := Node3D.new()
	for r in rails:
		var m := _paint(r, look)
		match r.form:
			"rod":
				MeshKit.add(n, MeshKit.tube(PackedVector3Array([r.a, r.b]), r.r, 8), m)
			"arc":
				var pts := PackedVector3Array()
				for k in 25:
					pts.append(r.at + (r.from as Vector3).rotated(r.up, r.angle * k / 24.0) + r.up * r.rise * k / 24.0)
				MeshKit.add(n, MeshKit.tube(pts, r.r, 8), m)
			"bowl":
				MeshKit.add(n, _turned(r.a, r.b, r.r), m, r.at)
			"box":
				var b := MeshKit.box(n, r.size, m, r.at)
				b.basis = r.turn
	FrameLook._dots(n, holes, 1.5)
	return n


## What a line draws when it goes round the y axis, with some thickness.
static func _turned(a: Vector2, b: Vector2, r: float) -> ArrayMesh:
	const SIDES := 48
	var off := (b - a).normalized().orthogonal() * r
	var ring := [a + off, b + off, b - off, a - off, a + off]
	var t := SurfaceTool.new()
	t.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in SIDES:
		for i in 4:
			var q := []
			for c in [[k, i], [k + 1, i], [k + 1, i + 1], [k, i + 1]]:
				var w: float = TAU * c[0] / SIDES
				q.append(Vector3(cos(w) * ring[c[1]].x, ring[c[1]].y, sin(w) * ring[c[1]].x))
			for j in [0, 1, 2, 0, 2, 3]:
				t.add_vertex(q[j])
	t.index()
	t.generate_normals()
	return t.commit()


static func _board() -> Node3D:
	var n := Node3D.new()
	MeshKit.box(n, Vector3(300, 5, 200) * MM, MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.4, "light_tone": Color(0.78, 0.63, 0.43), "dark_tone": Color(0.66, 0.50, 0.32)}))
	FrameLook._dots(n, _grid(29, 19, 2.5), 1.5)
	return n


static func _stick(n: Node3D, a: Vector3, b: Vector3, thick: float, m: Material) -> void:
	var s := MeshKit.box(n, Vector3(thick, a.distance_to(b) + thick * 0.8, thick) * MM, m, (a + b) / 2 * MM)
	s.basis = Basis(Quaternion(Vector3.UP, (b - a).normalized()))


static func _catapult_look() -> Node3D:
	var n := Node3D.new()
	var wood := MeshKit.mat(Color(0.74, 0.58, 0.38), 0.7)
	MeshKit.box(n, Vector3(60, 3, 160) * MM, wood)
	FrameLook._dots(n, Framing._plate(5, 15), 1.5)
	for s in [-15, 15]:
		var side := Vector3(s, 0, 0)
		_stick(n, side + Vector3(0, 1, -30), side + PIVOT, 6, wood)
		_stick(n, side + Vector3(0, 1, -76), side + POST, 6, wood)
		_stick(n, side + POST, side + Vector3(0, 62, 2), 6, wood)
		_stick(n, side + Vector3(0, 62, 2), side + Vector3(0, 1, 18), 6, wood)
	_stick(n, POST + Vector3(-15, 0, 0), POST + Vector3(15, 0, 0), 5, wood)
	_stick(n, Vector3(-15, 60, -6), Vector3(15, 60, -6), 6, MeshKit.mat(Color(0.1, 0.1, 0.11), 0.8))  # the stop
	MeshKit.cyl(n, 2 * MM, 40 * MM, FrameLook._alu(), PIVOT * MM, Vector3(0, 0, 90))
	MeshKit.box(n, Vector3(12, 14, 4) * MM, FrameLook._alu(), Vector3(0, 8, 74) * MM)  # the latch
	var arm := Node3D.new()
	arm.name = "arm"
	n.add_child(arm)
	MeshKit.box(arm, Vector3(10, ARM + 14, 5) * MM, wood, Vector3(0, (ARM + 10) / 2, 0) * MM)
	for b in _cup():
		MeshKit.box(arm, b.size, MeshKit.mat(RED, 0.45), b.at)
	for k in 2:
		var band := MeshKit.cyl(n, 1.0 * MM, 1.0, MeshKit.mat(Color(0.72, 0.52, 0.30), 0.7), Vector3.ZERO, Vector3.ZERO, -1, 8)
		band.name = "band%d" % k
	pose_catapult(n, 0.0)
	return n


## Turns the arm of a catapult's model, and stretches its rubber bands. `angle` is how far it is pulled back.
static func pose_catapult(n: Node3D, angle: float) -> void:
	var arm := n.get_node("arm") as Node3D
	arm.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(LEAN) + angle), PIVOT * MM)
	for k in 2:
		var side := Vector3([-7, 7][k], 0, 0) * MM
		var a := POST * MM + side
		var b := arm.transform * (Vector3(0, HOOK, 0) * MM) + side
		var band := n.get_node("band%d" % k) as Node3D
		var way := b - a
		band.transform = Transform3D(Basis(Quaternion(Vector3.UP, way.normalized())).scaled_local(Vector3(1, way.length(), 1)), (a + b) / 2)


## Moves what moves on a frame: called before each picture.
static func animate(f: Frame, delta: float) -> void:
	if f._belts:
		var turned := f.sim.angles()
		var turns := f.sim.shafts()
		for id in f._belts:
			var m := f.model(id)
			var shaft: int = f._belts[id][0]
			if m == null or shaft >= turned.size():
				continue
			var far: float = turned[shaft] * f._belts[id][1] * LiftParts.ROLLER
			if Framing.of(f.find(id)).belt.has("flat"):
				Conveyor.pose(m.get_child(0), far)
				Conveyor.run(f, m.get_child(0), turns[shaft] * f._belts[id][1] * LiftParts.ROLLER * MM if f.loose() else 0.0, delta)
			else:
				LiftParts.pose_belt(m.get_child(0), far)
	var springs := f.sim.springs()
	var k := 0
	for p in f.pieces:
		if not Framing.of(p).has("spring"):
			continue
		var m := f.model(p.id)
		if m and k * 2 < springs.size():
			pose_catapult(m.get_child(0), springs[k * 2])
		k += 1


# ---- the panel on the right in the frame editor

static func options(ed: FrameEditor, panel: Node, p: Dictionary) -> void:
	if not Framing.of(p).has("spring"):
		return
	var f := ed.frame
	var o := OptionButton.new()
	o.focus_mode = Control.FOCUS_NONE
	o.add_item("Let go by hand", 0)
	var servos := f.pieces.filter(func(q): return Framing.PUSH.has(q.kind) and q.has("part"))
	for s in servos:
		o.add_item("Servo %d is its latch" % (servos.find(s) + 1), s.id)
		if p.get("link", {}).get("servo", 0) == s.id:
			o.select(o.item_count - 1)
	o.item_selected.connect(func(i):
		ed._remember()
		p.erase("link")
		if i:
			p.link = {"servo": o.get_item_id(i)}
		f.rebuild()
		ed._show_inspector())
	panel.add_child(o)
	if p.has("link"):
		Ui.wrapped(panel, "It holds as long as the servo stands below 60 degrees, and lets go above.", 270, 13)
	var l := Ui.label(panel, "", 13, Ui.DIM)
	var says := func(): l.text = Ui.count(roundi(p.get("bands", 2)), "rubber band")
	says.call()
	var bar_ := Ui.slider(panel, 1, 4, 1, p.get("bands", 2), func(v):
		p.bands = int(v)
		says.call())
	bar_.drag_ended.connect(func(_c): f.rebuild())
