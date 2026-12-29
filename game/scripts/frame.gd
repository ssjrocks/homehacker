class_name Frame
extends Carryable
## Something built from pieces: a car, a robot, or just two tubes. Keeps the pieces and what joins them,
## draws them, and lets the simulator move the whole. What breaks off becomes a frame of its own.
## The board on it is one of the pieces, of the kind "board".

signal changed
signal told(text: String)  ## something the player should know, such as why a printed part broke

const BEHIND := 25.0  ## milliseconds that the picture is late, so that it moves evenly
const SNAPS := 45.0  ## metres a second of a propeller's tips: touching something faster than that breaks it off
const BENDS := 2.5  ## times what a joint can take: what breaks off then is bent, and can't be put back
const LOOK := 0.35  ## metres around it, at least, where it looks for things to run into
## Concrete in the garden: middle and size. Everything else at the height of the lawn is grass.
const PAVED := [[Vector3(0, 0, 0), Vector3(7.4, 0, 6.4)], [Vector3(0, 0, 9.1), Vector3(3.6, 0, 12.2)], [Vector3(5.3, 0, 3.65), Vector3(3.0, 0, 1.7)], [Vector3(2.82, 0, 4.03), Vector3(2.1, 0, 0.8)]]

static var next_uid := 1

var uid := 0
var pieces: Array = []  ## of {id, kind, at: Transform3D, part: the id on the board, link: {servo: a piece, back, much, straight: degrees of the servo}, info}
var joints: Array = []  ## of {a, b, how, at, out, on_a, on_b}, see Framing.joints_of
var next_id := 1
var board: ProtoBoard
var whole := {}  ## {pieces, joints} from before something broke off
var club := ""  ## the name of a robot that belongs to somebody else: it can't be taken, and isn't saved
var bag := {}  ## pieces that broke off and hang on it in a bag, by id: is it bent?
var torn_from := 0  ## the uid of the frame that this broke off from
var sim := CraftSim.new()
var editing := false:
	set(v):
		editing = v
		_start(Vector3.ZERO)
var fell := []  ## groups of pieces that have just broken off: [pieces, joints]; the addon makes frames of them
var bumped := 0.0  ## metres a second of the last blow

var _models := {}  ## by piece
var _arms := []  ## nodes that a servo turns, in the order of the simulation
var _wheels := []  ## and propellers, of [node, shaft, 1 or -1, its axis]
var _flaps := []  ## of [node, its piece, 1 or -1]
var _shapes := []
var _on_table := false  ## that somebody carries
var _shown := 0.0  ## milliseconds of the simulation that the picture shows
var _look_in := 0
var _ticked := 0  ## when a propeller last scraped something
var _clanged := 0  ## when it last made a noise by hitting something
var _seen := -1
var _known := {}  ## solids that never move, by what they are
var _walker := Vector3.INF
var _index := {}  ## piece to its number in the simulation
var _numbers := []  ## of the joints in the simulation, their places in `joints`
var _cuts := []  ## where its printed pieces could break: [piece, cut], see FramePrints.tell


func _init() -> void:
	super()
	title = "frame"
	uid = next_uid
	next_uid += 1


func _exit_tree() -> void:
	if board and is_instance_valid(board) and board.sim:
		board.sim.carry(null)


# ---- what it is made of

func find(id: int) -> Dictionary:
	for p in pieces:
		if p.id == id:
			return p
	return {}


## The piece that the body of a part of the board is, or nothing.
func piece_of(part: int) -> Dictionary:
	for p in pieces:
		if p.get("part", 0) == part:
			return p
	return {}


## All its holes, in its own space, with the piece they are in. Things that can be mounted on others all
## have this, see docs/PARALLEL.md.
func holes() -> Array:
	var out := []
	for p in pieces:
		for h in Framing.holes(p):
			out.append(Framing.moved(h, p.at).merged({"piece": p.id}))
	return out


func add_piece(d: Dictionary) -> int:
	if not d.has("id"):  # a piece that was only moved keeps its own
		d.id = next_id
		next_id += 1
	joints.append_array(Framing.joints_of(d, pieces))
	pieces.append(d)
	return d.id


## Holds a piece to another one with glue or a strap, at a point where they touch.
func hold(a: int, b: int, how: String, at: Vector3, out: Vector3) -> void:
	joints.append({"a": a, "b": b, "how": how, "at": at, "out": out})


func remove_piece(id: int, for_good := true) -> void:
	pieces = pieces.filter(func(p): return p.id != id)
	joints = joints.filter(func(j): return not id in [j.a, j.b])
	for p in pieces:
		if for_good and p.has("link") and p.link.servo == id:
			p.erase("link")


func joints_at(id: int) -> Array:
	return joints.filter(func(j): return id in [j.a, j.b])


## Which pieces hang together, as lists of their ids. Without the pieces in `but`.
func groups(but := []) -> Array:
	var out := []
	var left := pieces.map(func(p): return p.id).filter(func(i): return not i in but)
	while left:
		var group := [left.pop_front()]
		for i in group:
			for j in joints:
				var o: int = j.b if j.a == i else j.a if j.b == i else 0
				if o in left:
					group.append(o)
					left.erase(o)
		out.append(group)
	return out


## Everything that turns with a hinge or a knuckle: what hangs on its moving half, however far on.
func riders(id: int) -> Array:
	var out := joints.filter(func(j): return j.a == id and j.get("on_a", false) or j.b == id and j.get("on_b", false)).map(func(j): return j.b if j.a == id else j.a)
	var still := joints.filter(func(j): return j.a == id and not j.get("on_a", false) or j.b == id and not j.get("on_b", false)).map(func(j): return j.b if j.a == id else j.a)
	for i in out:
		for j in joints:
			var o: int = j.b if j.a == i else j.a if j.b == i else id
			if o != id and not o in out:
				out.append(o)
	return [] if still.any(func(s): return s in out) else out  # held on both sides, it can't turn


func all_mass() -> float:
	return pieces.reduce(func(sum, p): return sum + Framing.mass(p), 0.0)


## The box around all of it, in its own axes.
func bounds() -> AABB:
	var out := AABB()
	for p in pieces:
		var b: AABB = p.at * AABB(Framing.middle(p) - Framing.of(p).size / 2, Framing.of(p).size)
		out = b if out.size == Vector3.ZERO else out.merge(b)
	return out


# ---- the board on it

func mount(b: ProtoBoard, at: Transform3D, on := 0) -> void:
	if board == null:
		board = b
	if b.get_parent():
		b.get_parent().remove_child(b)
	add_child(b)
	b.held = false
	b.freeze = true
	b.collision_layer = 0
	var id := add_piece({"kind": "board", "at": at, "info": _board_info()})
	if on:
		hold(on, id, "strap", at.origin, Vector3.UP)
	b.transform = at


func _board_info() -> Dictionary:
	var weighs := board.payload_mass()
	for d in board.parts:
		if d.get("away", false) or piece_of(d.id):  # it counts as a piece, or lies somewhere else
			weighs -= Parts.of(d).mass
	return {"name": board.title.capitalize(), "mass": weighs, "size": Vector3(board.size.x, 0.014, board.size.z), "middle": Vector3(0, 0.007, 0), "strap": true, "holes": []}


## Takes the board off again. Bodies that it drives stay where they are only as long as it is there.
func take_board() -> ProtoBoard:
	var b := board
	board.sim.carry(null)
	for p in pieces.filter(func(q): return q.has("part") or q.kind == "board"):
		remove_piece(p.id)
	board = null
	b.bodies = {}
	var at := b.global_transform
	remove_child(b)
	get_parent().add_child(b)
	b.global_transform = at
	b.rebuild()
	return b


# ---- telling the simulation

static func _v(v: Vector3) -> Array:
	return [v.x, v.y, v.z]


static func _q(b: Basis) -> Array:
	var q := b.orthonormalized().get_rotation_quaternion()
	return [q.x, q.y, q.z, q.w]


## It as the simulation wants it, see CraftDef in craft.rs.
func definition() -> Dictionary:
	var out := {"pieces": [], "joints": [], "balls": [], "shafts": [], "wheels": [], "props": [], "wings": [], "arms": [], "blades": []}
	_index.clear()
	_numbers.clear()
	_blade_of.clear()
	_belts.clear()
	for p in pieces:
		_index[p.id] = out.pieces.size()
		if p.kind == "board":
			p.info = _board_info()
			out.board = {"at": _v(p.at.origin), "turn": _q(p.at.basis)}
		out.pieces.append({"mass": Framing.mass(p), "at": _v(p.at * Framing.middle(p)), "size": _v(Framing.of(p).size), "turn": _q(p.at.basis), "grip": Framing.of(p).get("grip", 1.0)})
		if Framing.of(p).has("boxes"):
			out.pieces[-1].blocks = Framing.boxes(p).map(func(b: AABB): return [_v(p.at * b.get_center()), _v(b.size)])
	for i in joints.size():
		var j: Dictionary = joints[i]
		var how: Dictionary = Framing.JOINTS[j.how]
		var much := 1.0  # a screw is as good as the weaker of the two things that it holds together
		if j.how in ["screw", "press"]:
			much = minf(Framing.of(find(j.a)).get("tough", 1.0), Framing.of(find(j.b)).get("tough", 1.0))
		_numbers.append(i)
		out.joints.append({"a": _index[j.a], "b": _index[j.b], "at": _v(j.at), "out": _v(j.out), "pull": how.pull * much, "shear": how.shear * much, "bend": how.bend * much, "wide": how.get("wide", 0.003)})
	var arm_of := {}  # piece to the arm it rides on
	var turning := pieces.filter(func(p): return Framing.of(p).has("turns") and p.has("link") and find(p.link.servo).has("part"))
	turning.sort_custom(func(a, b): return riders(a.id).size() > riders(b.id).size())  # those that carry others first
	for p in turning:
		var t: Dictionary = Framing.of(p).turns
		var arm := {"part": find(p.link.servo).part, "pivot": _v(p.at * t.pivot), "axis": _v(p.at.basis * t.axis), "ratio": p.link.get("much", 0.6) * (-1.0 if p.link.get("back", false) else 1.0), "centre": p.link.get("straight", 90.0)}
		if arm_of.has(p.id):
			arm.arm = arm_of[p.id]
		for r in riders(p.id):
			arm_of[r] = out.arms.size()
		_hold_back(arm, p)
		out.arms.append(arm)
		p.arm = out.arms.size() - 1
	var on_axle := {}
	for p in pieces:
		var ends := Framing.holes(p).filter(func(h): return h.has("shaft"))
		if ends.is_empty():
			continue
		var shaft := {"piece": _index[p.id], "axis": _v(p.at.basis * ends[0].out), "inertia": 2e-6, "drag": 0.0004}
		if p.has("part"):
			shaft.part = p.part
		if arm_of.has(p.id):
			shaft.arm = arm_of[p.id]
		elif p.has("arm") and ends[0].has("moves"):
			shaft.arm = p.arm
		for j in joints_at(p.id):
			var w := find(j.b if j.a == p.id else j.a)
			if j.how == "press" and Framing.of(w).has("prop"):
				var b: Dictionary = Framing.of(w).prop
				shaft.inertia += 0.05 * Framing.mass(w) * b.d * b.d
				on_axle[w.id] = [out.shafts.size(), signf((p.at.basis * ends[0].out).dot(w.at.basis.y)), Vector3.UP]
				out.props.append({"shaft": out.shafts.size(), "piece": _index[w.id], "at": _v(w.at.origin), "d": b.d, "pitch": b.pitch, "hand": b.hand})
			if j.how == "press" and Framing.of(w).has("blade"):
				var b: Dictionary = Framing.of(w).blade
				var way := signf((p.at.basis * ends[0].out).dot(w.at.basis * b.axis))
				shaft.inertia += b.inertia
				on_axle[w.id] = [out.shafts.size(), way, b.axis]
				if b.has("stops"):  # it is seen to turn by its angle
					_blade_of[w.id] = [out.blades.size(), -way]
				out.blades.append(_blade(b, w, out.shafts.size(), -way))
			if j.how == "press" and Framing.of(w).has("belt"):
				shaft.inertia += Framing.of(w).belt.inertia
				_belts[w.id] = [out.shafts.size(), -signf((p.at.basis * ends[0].out).dot(w.at.basis.x))]
			if j.how != "press" or not Framing.of(w).has("wheel"):
				continue
			var i: Dictionary = Framing.of(w).wheel
			shaft.inertia += 0.6 * Framing.mass(w) * i.r * i.r
			on_axle[w.id] = [out.shafts.size(), signf((p.at.basis * ends[0].out).dot(w.at.basis.x)), Vector3.RIGHT]
			out.wheels.append({"shaft": out.shafts.size(), "piece": _index[w.id], "at": _v(w.at.origin), "r": i.r, "w": i.w, "tyre": i.tyre})
		out.shafts.append(shaft)
	for p in pieces:
		for w in Framing.of(p).get("wings", []):
			var wing := {"piece": _index[p.id], "at": _v(p.at * w.at), "span": _v(p.at.basis * w.span), "ahead": _v(p.at.basis * w.ahead)}
			wing.merge({"b": w.b, "c": w.c, "aspect": w.aspect, "camber": w.camber})
			if w.has("way") and p.has("arm"):
				wing.merge({"flap": p.arm, "share": w.share, "way": w.way})
			if arm_of.has(p.id):
				wing.arm = arm_of[p.id]
			out.wings.append(wing)
	for p in pieces:
		if arm_of.has(p.id):
			out.pieces[_index[p.id]].arm = arm_of[p.id]
		if on_axle.has(p.id) and (Framing.of(p).has("wheel") or Framing.of(p).has("blade")):
			out.pieces[_index[p.id]].solid = false  # it is round, or turns
	_wheel_of = on_axle
	_arm_of = arm_of
	out.balls = _feelers(on_axle, arm_of)
	out.drag = _v(_drag())
	RunParts.tell(self, out, _index, arm_of)
	_cuts = FramePrints.tell(self, out)
	return out


## A weapon on a shaft, see BladeDef in craft.rs. `way` is -1 when it swings against the shaft's sense.
func _blade(b: Dictionary, w: Dictionary, shaft: int, way: float) -> Dictionary:
	var boxes: Array = b.boxes.map(func(x): return {"at": _v(w.at.basis * x[0]), "size": _v(x[1]), "turn": _q(w.at.basis)})
	var out := {"shaft": shaft, "piece": _index[w.id], "at": _v(w.at.origin), "boxes": boxes, "r": b.r, "wide": b.wide, "bite": b.bite, "drag": b.drag}
	if b.has("heavy"):
		out.merge({"heavy": b.heavy, "off": _v(w.at.basis * b.off)})
	if b.has("stops"):
		out.stops = b.stops if way > 0.0 else [-b.stops[1], -b.stops[0]]
	return out


## How hard a servo can push what hangs on its hinge. Wheels that it steers and flaps are light work.
func _hold_back(arm: Dictionary, p: Dictionary) -> void:
	var on := riders(p.id).map(func(id): return find(id)).filter(func(r): return not Framing.of(r).has("wheel"))
	var servo := find(p.link.servo)
	if on.is_empty() or not Framing.PUSH.has(servo.kind):
		return
	var pivot: Vector3 = p.at * Framing.of(p).turns.pivot
	var axis: Vector3 = (p.at.basis * Framing.of(p).turns.axis).normalized()
	var weighs := 2e-5
	for r in on:
		var from: Vector3 = r.at * Framing.middle(r) - pivot
		weighs += Framing.mass(r) * ((from - axis * from.dot(axis)).length_squared() + Framing.of(r).size.length_squared() / 18.0)
	var gear := maxf(absf(arm.ratio), 0.05)  # half the way, twice the push
	arm.merge({"strength": Framing.PUSH[servo.kind] / gear, "inertia": weighs, "quick": 12.0 * gear, "piece": _index[p.id]})


## Square metres that the wind pushes on, from each side: of all pieces together, but no more than of the
## box around them.
func _drag() -> Vector3:
	var box := bounds().size * 0.6
	var most := Vector3(box.y * box.z, box.x * box.z, box.x * box.y)
	var sum := Vector3.ZERO
	for p in pieces.filter(func(q): return not Framing.of(q).has("prop") and not Framing.of(q).has("wings")):
		var s: Vector3 = Framing.of(p).size
		var b: Basis = p.at.basis
		sum += (b.x.abs() * s.y * s.z + b.y.abs() * s.x * s.z + b.z.abs() * s.x * s.y) * 1.1
	return sum.min(most)


var _wheel_of := {}
var _arm_of := {}
var _belts := {}  ## lifts: [the shaft that drives it, its sense]
var _blade_of := {}  ## hammers: [which blade it is, its sense]


## Something that a hinge moves and that is large enough to reach the ground, unlike a knuckle with its wheel.
func _reaches(p: Dictionary) -> bool:
	return Framing.of(p).size.z > 0.05 and not p.has("arm")


## The corners that stick out furthest, each way: that is where it touches things.
func _feelers(wheels: Dictionary, arms: Dictionary) -> Array:
	const R := 0.002
	var points := []
	var out := []
	for p in pieces:
		var i := Framing.of(p)
		if i.has("slides"):
			out.append({"piece": _index[p.id], "at": _v(p.at * i.slides), "r": 0.006, "grip": 0.08})
		if wheels.has(p.id):
			continue
		if arms.has(p.id):  # what a servo moves touches the ground too, and lifts itself off it
			if _reaches(p):
				for x in [-1, 1]:
					for z in [-1, 1]:
						var end: Vector3 = Vector3(x, 0, z) * (i.size / 2 - Vector3.ONE * R).max(Vector3.ZERO)
						out.append({"piece": _index[p.id], "at": _v(p.at * (Framing.middle(p) + end)), "r": R, "arm": arms[p.id], "grip": i.get("grip", 1.0)})
			continue
		if i.has("feel"):  # it knows better than its box
			points.append_array(i.feel.map(func(at): return [p.id, p.at * at]))
			continue
		for k in 8:
			var corner := Vector3(1 if k & 1 else -1, 1 if k & 2 else -1, 1 if k & 4 else -1)
			points.append([p.id, p.at * (Framing.middle(p) + (i.size / 2 - Vector3.ONE * minf(R, i.size.y / 2)) * corner)])
	var taken := {}
	var ways := []
	for x in [-1, 0, 1]:
		for y in [-1, 0, 1]:
			for z in [-1, 0, 1]:
				ways.append(Vector3(x, y, z))
	if pieces.any(func(p): return Framing.of(p).has("rails")):  # tall, with things that stick out: it stands on what is lowest
		ways.append_array([Vector3(1, -9, 1), Vector3(1, -9, -1), Vector3(-1, -9, 1), Vector3(-1, -9, -1)])
	for way: Vector3 in ways:
		if way == Vector3.ZERO or points.is_empty():
			continue
		var best: Array = points[0]
		for q in points:
			if q[1].dot(way) > best[1].dot(way) + 1e-5:
				best = q
		if not taken.has(best):
			taken[best] = true
			out.append({"piece": _index[best[0]], "at": _v(best[1]), "r": R})
	return out


## Builds the model and the simulation anew after a change.
func rebuild() -> void:
	var box := bounds()
	stand = -box.position.y
	hold_offset = Vector3(0, -0.12 - box.end.y, -0.25 - box.size.length() / 2)
	hold_turn = Vector3(12, 0, 0)
	mass = maxf(all_mass(), 0.01)
	if board and pieces.any(func(p): return p.kind == "board"):
		_seat_bodies()
	for p in pieces:
		p.erase("arm")
	if pieces:
		var err := sim.build(JSON.stringify(definition()))
		if err:
			push_error("frame: " + err)
	if is_inside_tree():
		_start(Vector3.ZERO)
	_draw()
	changed.emit()


## Tells the board where the bodies of its parts are.
func _seat_bodies() -> void:
	var seat: Transform3D = pieces.filter(func(p): return p.kind == "board")[0].at
	var at := {}
	for p in pieces:
		if p.has("part"):
			at[p.part] = seat.affine_inverse() * p.at
	board.transform = seat
	if str(at) != str(board.bodies):
		board.bodies = at
		board.rebuild()


# ---- how it looks

func _draw() -> void:
	for n in _models.values() + _arms + _shapes:
		n.queue_free()
	_models.clear()
	_arms.clear()
	_shapes.clear()
	_wheels.clear()
	_flaps.clear()
	var turns := {}
	for p in pieces:
		if p.has("arm"):
			turns[p.arm] = p
	for i in turns.size():
		var n := Node3D.new()
		var over: int = _arm_of.get(turns[i].id, -1)
		(_arms[over] if over >= 0 else self).add_child(n)
		_arms.append(n)
	for p in pieces:
		var i := Framing.of(p)
		for box: AABB in Framing.boxes(p):
			var c := CollisionShape3D.new()
			var b := BoxShape3D.new()
			b.size = box.size
			c.shape = b
			c.transform = p.at * Transform3D(Basis(), box.get_center())
			c.set_meta("piece", p.id)
			add_child(c)
			_shapes.append(c)
		var n := Node3D.new()
		n.transform = p.at
		_models[p.id] = n
		var arm: int = _arm_of.get(p.id, -1)
		(_arms[arm] if arm >= 0 else self).add_child(n)
		if p.kind == "board":
			continue
		if i.get("part", false):
			if not p.has("part") or p.get("torn", false):
				DriveParts.body(n, p.kind)  # otherwise the board draws it, with its wires
			continue
		FrameLook.piece(n, p)
		for w in i.get("wings", []):
			if w.has("way"):
				_flaps.append([FrameLook.flap(n, w), p, w.way])
		if i.has("turns") and not i.has("wings"):
			var half := Node3D.new()
			(_arms[p.arm] if p.has("arm") else self).add_child(half)
			half.transform = p.at
			_models["half%d" % p.id] = half
			FrameLook.moving(half, p)
		if _wheel_of.has(p.id) and not _blade_of.has(p.id):
			_wheels.append([n] + _wheel_of[p.id] + [p.at])
	for j in joints:
		var n := FrameLook.joint(self, j, find(j.a), find(j.b))
		if n:
			_models["joint%d" % joints.find(j)] = n
			for side in ["a", "b"]:  # goes along with whatever turns
				if _arm_of.has(j[side]):
					n.reparent(_arms[_arm_of[j[side]]], false)
	for p in turns.values():
		_models["rod%d" % p.id] = FrameLook.rod(self, p, find(p.link.servo))


func model(id: int) -> Node3D:
	return _models.get(id)


func _show_moves(delta: float) -> void:
	var angles := sim.arms()
	for i in mini(_arms.size(), angles.size()):
		for p in pieces:
			if p.get("arm", -1) == i:
				var t: Dictionary = Framing.of(p).turns
				var pivot: Vector3 = p.at * t.pivot
				var turn := Basis((p.at.basis * t.axis).normalized(), angles[i])
				_arms[i].transform = Transform3D(turn, pivot - turn * pivot)
	for f in _flaps:
		var arm: int = f[1].get("arm", -1)
		f[0].rotation.x = -angles[arm] * f[2] if arm >= 0 and arm < angles.size() else 0.0
	var blades := sim.blades() if _blade_of else PackedFloat64Array()
	for id in _blade_of:
		if _models.has(id) and _blade_of[id][0] < blades.size():
			var p := find(id)
			var axis: Vector3 = (p.at.basis * Framing.of(p).blade.axis).normalized()
			_models[id].transform = Transform3D(Basis(axis, -blades[_blade_of[id][0]] * _blade_of[id][1]) * p.at.basis, p.at.origin)
	var speeds := sim.shafts()
	var turned := sim.angles()
	for w in _wheels:
		if w[1] < speeds.size():
			var speed := 0.0 if held or editing or _on_table else speeds[w[1]]
			# As far as it had turned at the moment that the picture shows: one sees a wheel that isn't round hop.
			w[0].transform = w[4] * Transform3D(Basis(w[3], fposmod((turned[w[1]] - speed * clampf(sim.clock() - _shown, 0.0, 90.0) / 1000.0) * w[2], TAU)), Vector3.ZERO)
			if w[3] == Vector3.UP:
				FrameLook.blur(w[0], absf(speed))


## Millimetres that its weight sits too far forward for its wing to carry it, NAN without a wing. A wing lifts
## at a quarter of its depth.
func balance() -> float:
	var sum := 0.0
	var n := 0
	for p in pieces.filter(func(q): return q.kind == "wing"):
		for w in Framing.of(p).wings:
			sum += (sim.middle() - p.at * w.at).dot(p.at.basis * w.ahead) * 1000.0
			n += 1
	return sum / n if n else NAN


# ---- moving

func pick_up() -> void:
	super()
	_start(Vector3.ZERO)


func put_down(at: Vector3, yaw: float) -> void:
	super(at, yaw)
	_start(Vector3.ZERO)


func let_go(velocity: Vector3) -> void:
	held = false
	collision_layer = 3
	placed.emit()
	_start(velocity)


## Hands it over to the simulation where it is now, or takes it out while somebody holds it.
func _start(velocity: Vector3, spin := Vector3.ZERO) -> void:
	freeze = true
	if not is_inside_tree() or pieces.is_empty():
		return
	var free := not held and not editing and not _on_table
	if free:
		sim.put(global_transform, velocity, spin)
		_shown = sim.clock()
		_look_in = 0
	else:
		sim.leave()
	if board:
		board.sim.carry(sim if free else null)


## Whether the simulation moves it. Such frames push each other there.
func loose() -> bool:
	return is_inside_tree() and not held and not editing and not _on_table and not pieces.is_empty()


func moving() -> bool:
	return not held and not editing and sim.velocity().length() > 0.05


func _physics_process(delta: float) -> void:
	if held or editing or pieces.is_empty():
		return
	if (collision_layer == 0) != _on_table:  # Furniture that is carried takes along what stands on it
		_on_table = collision_layer == 0
		_start(Vector3.ZERO)
	if _on_table:
		return
	_look_in -= 1
	if _look_in <= 0:
		_look_in = 4
		_look_around(delta * 4)
	if board == null and (sim.still() < 1500 or _walker.distance_to(global_position) < 0.6):
		sim.advance(roundi(delta * 1000.0))
	var broken := []
	var snapped := []
	var burst := []
	var loads := PackedFloat64Array()
	var bent := []
	for e in sim.events():
		match e[0]:
			"broke":
				broken.append(_numbers[e[1]])
				if loads.is_empty():
					loads = sim.worst()
				if loads[e[1]] > BENDS:
					var j: Dictionary = joints[_numbers[e[1]]]
					bent.append(j.b if Framing.of(find(j.a)).get("tough", 1.0) >= Framing.of(find(j.b)).get("tough", 1.0) else j.a)
			"snapped":
				if e[1] < _cuts.size():
					snapped = _cuts[e[1]]
			"burst": burst = [_on_shaft(e[1]), e[2]]
			"strike":  # a propeller hits something
				if e[2] > SNAPS and FramePrints.is_print(find(_on_shaft(e[1]))):
					burst = [_on_shaft(e[1]), e[2] / Framing.of(find(_on_shaft(e[1]))).prop.d * 2.0, true]
				elif e[2] > SNAPS:
					var it: int = _on_shaft(e[1])
					broken.append_array(range(joints.size()).filter(func(i): return joints[i].how == "press" and it in [joints[i].a, joints[i].b]))
				elif Time.get_ticks_msec() > _ticked + 150:
					_ticked = Time.get_ticks_msec()
					Sounds.play("tap", global_position, -14.0, 1.4)
			"bump":
				bumped = e[1]
				if bumped > 0.4:
					Sounds.play("thud", global_position, -26.0 + minf(bumped * 5.0, 16.0), 1.5)
				if board and bumped > 2.0:
					board.shake(bumped * 8.0)
			"hit": _hit(e[1], e[2], e[3], e[4])
	if broken:
		_break(broken, bent)
	elif snapped:
		FramePrints.snap(self, snapped[0], snapped[1])
	elif burst:
		FramePrints.burst.callv([self] + burst)


## It met another frame, or a blade hit it.
func _hit(speed: float, push: float, at: Vector3, blade: bool) -> void:
	bumped = push / maxf(mass, 0.05)  # what it does to this one: a light thing may come fast and hardly be felt
	if board and bumped > 2.0:
		board.shake(bumped * 8.0)
	if Time.get_ticks_msec() < _clanged + 60 or speed < 0.4:
		return
	_clanged = Time.get_ticks_msec()
	if blade and push > 0.05:
		Sounds.play("clang", at, -20.0 + minf(push * 9.0, 18.0), clampf(1.5 - push * 0.2, 0.7, 1.5))
	elif not blade:
		Sounds.play("clack", at, -24.0 + minf(speed * 6.0, 18.0), 1.2)


func _process(delta: float) -> void:
	if not held and not editing and not pieces.is_empty() and not _on_table and collision_layer:
		var now := float(sim.clock()) - BEHIND
		_shown += delta * 1000.0
		_shown = now if absf(now - _shown) > 90.0 else lerpf(_shown, now, 1.0 - exp(-delta * 6.0))
		var a := sim.pose(int(_shown))
		global_transform = a.interpolate_with(sim.pose(int(_shown) + 1), fposmod(_shown, 1.0))
	_show_moves(delta)


## The piece that is propeller number `n` of the simulation.
func _on_shaft(n: int) -> int:
	var blades := pieces.filter(func(p): return Framing.of(p).has("prop") and _wheel_of.has(p.id))
	blades.sort_custom(func(a, b): return _wheel_of[a.id][0] < _wheel_of[b.id][0])
	return blades[n].id if n < blades.size() else 0


## Takes joints away that gave in, and parts with what no longer hangs on it.
func _break(which: Array, bent := []) -> void:
	if whole.is_empty():
		whole = {"pieces": pieces.duplicate(true), "joints": joints.duplicate(true)}
	joints = range(joints.size()).filter(func(i): return not i in which).map(func(i): return joints[i])
	Sounds.play("rip", global_position, -8.0, 0.7)
	var all := groups()
	var weight := func(g: Array) -> float:
		return g.reduce(func(sum, i): return sum + Framing.mass(find(i)) + (100.0 if find(i).kind == "board" else 0.0), 0.0)
	all.sort_custom(func(a, b): return weight.call(a) > weight.call(b))
	for g in all.slice(1):
		var off := pieces.filter(func(p): return p.id in g)
		fell.append([off.duplicate(true), joints.filter(func(j): return j.a in g)])
		for p in off:
			if p.id in bent and p.kind != "board":
				for q in fell[-1][0]:
					if q.id == p.id:
						q.bent = true
			remove_piece(p.id)
			if p.has("part") and board:  # its wires tear out
				var d := board.find(p.part)
				if d:
					d.merge({"loose": true, "away": true}, true)
	if board and all.size() > 1:
		board.bodies = {}  # drawn anew in any case
	rebuild()


## What is solid around it, and what it stands on.
func _look_around(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var q := PhysicsShapeQueryParameters3D.new()
	var ball := SphereShape3D.new()
	var v := sim.velocity()
	ball.radius = bounds().size.length() / 2 + LOOK + v.length() * 0.12
	q.shape = ball
	var here := sim.pose(sim.clock())
	q.transform = Transform3D(Basis(), here * bounds().get_center() + v * 0.06)
	q.collision_mask = 1
	q.exclude = [get_rid()]
	var solids: Array[Dictionary] = [{"key": 1, "shape": "plane", "at": Transform3D(), "ground": 1}]
	for hit in space.intersect_shape(q, 40):
		var s := _solid(hit.collider, hit.shape)
		if s:
			solids.append(s)
	var walker := Game.walker
	if walker.is_finite() and walker.distance_to(here.origin) < ball.radius + 1.5:
		var way := (walker - _walker) / delta if _walker.is_finite() else Vector3.ZERO
		solids.append({"key": 2, "shape": "capsule", "at": Transform3D(Basis(), walker + Vector3(0, 0.89, 0)), "size": Vector3(0.2, 0.69, 0), "vel": way.limit_length(8.0), "ground": 3})
	_walker = walker
	var zones: Array[Dictionary] = []
	for p in PAVED:
		zones.append({"at": p[0], "size": p[1], "ground": 0})
	zones.append(Track.ZONE)
	if Airstrip.ready_:
		zones.append(Airstrip.ZONE)
	sim.surround(solids, zones, Game.wind if Game.open_sky(here.origin) else Vector3.ZERO)


func _solid(on: Object, shape: int) -> Dictionary:
	if not on is CollisionObject3D or on == board or on is Frame and on.loose():
		return {}
	var key := on.get_instance_id() * 64 + shape
	if _known.has(key):
		return _known[key]
	if on.has_meta("belt"):  # what runs on top of a conveyor, see Conveyor
		return {}
	var owner_ := on.shape_find_owner(shape) as int
	var s: Shape3D = on.shape_owner_get_shape(owner_, 0)
	var out := {"key": key, "at": on.global_transform * on.shape_owner_get_transform(owner_), "ground": 3 if on is Furniture else 0}
	if on.has_meta("floor"):  # several shapes that are one floor
		if shape > 0:
			return {}
		out.merge(on.get_meta("floor"), true)
		out.at = on.global_transform * Transform3D(Basis(), out.from)
	elif s is BoxShape3D:
		out.merge({"shape": "box", "size": s.size})
	elif s is ConvexPolygonShape3D:
		out.merge({"shape": "hull", "points": s.points})
	elif s is CapsuleShape3D or s is CylinderShape3D:
		out.merge({"shape": "capsule", "size": Vector3(s.radius, maxf(s.height / 2 - s.radius, 0.0), 0)})
	elif s is SphereShape3D:
		out.merge({"shape": "capsule", "size": Vector3(s.radius, 0, 0)})
	else:
		return {}
	if on is StaticBody3D:
		if on.physics_material_override and on.physics_material_override.friction < 0.1:
			out.ground = 4
		if not on.has_meta("moves"):
			_known[key] = out
	return out


# ---- F and saving

func use_hint() -> String:
	return "work on it"


func to_save() -> Dictionary:
	var list := func(of: Array) -> Array:
		return of.map(func(p):
			var d: Dictionary = p.duplicate()
			d.at = _v(p.at.origin) + _q(p.at.basis)
			d.erase("arm")
			if p.kind == "board":
				d.erase("info")
			return d)
	var tied := func(of: Array) -> Array:
		return of.map(func(j): return j.merged({"at": _v(j.at), "out": _v(j.out)}, true))
	var out := {"uid": uid, "title": title, "pieces": list.call(pieces), "joints": tied.call(joints), "torn_from": torn_from}
	if bag:
		out.bag = bag
	if whole:
		out.whole = {"pieces": list.call(whole.pieces), "joints": tied.call(whole.joints)}
	return out


## `b` is the board that was on it.
func from_save(s: Dictionary, b: ProtoBoard) -> void:
	uid = int(s.uid)
	next_uid = maxi(next_uid, uid + 1)
	title = s.get("title", "frame")
	torn_from = int(s.get("torn_from", 0))
	for id in s.get("bag", {}):
		bag[int(id)] = bool(s.bag[id])
	if b:
		board = b
		b.get_parent().remove_child(b)
		add_child(b)
		b.freeze = true
		b.collision_layer = 0
	pieces = _read_pieces(s.pieces)
	joints = _read_joints(s.joints, pieces)
	if s.has("whole"):
		whole = {"pieces": _read_pieces(s.whole.pieces)}
		whole.joints = _read_joints(s.whole.joints, whole.pieces)
	rebuild()


func _read_pieces(from: Array) -> Array:
	var out := []
	for p in from:
		if not Framing.KINDS.has(p.kind) and p.kind != "board" and not p.has("info") and not Prints.made.has(p.kind) or p.kind == "board" and board == null:
			continue
		var a: Array = p.at
		p.at = Transform3D(Basis(Quaternion(a[3], a[4], a[5], a[6]).normalized()), Vector3(a[0], a[1], a[2]))
		for k in ["id", "part"]:
			if p.has(k):
				p[k] = int(p[k])
		if p.has("used"):
			p.used.merge({"uid": int(p.used.uid), "age": int(p.used.age)}, true)
		if p.has("link"):
			p.link.servo = int(p.link.servo)
		if p.kind == "board":
			p.info = _board_info()
		next_id = maxi(next_id, p.id + 1)
		out.append(p)
	return out


static func _read_joints(from: Array, among: Array) -> Array:
	var ids := among.map(func(p): return p.id)
	var out := []
	for j in from:
		j.a = int(j.a)
		j.b = int(j.b)
		j.at = Vector3(j.at[0], j.at[1], j.at[2])
		j.out = Vector3(j.out[0], j.out[1], j.out[2])
		if j.a in ids and j.b in ids:
			out.append(j)
	return out
