class_name Conveyor
## A flat belt between two rollers, 30 cm long, that takes along whatever stands on it: cups, marbles, cans, boards.
## The frame's simulator turns its shaft, as with the marble lift. What marbles feel is in marbles.rs, all other
## things feel a body of its own on top, which stands still and whose surface runs. Millimetres, as in RunParts.

const MM := 0.001
const LONG := 150.0  ## from the middle to each roller
const WIDE := 80.0
const AXLES := 22.6  ## how high they are
const TOP := AXLES + LiftParts.ROLLER
const MARKS := 12  ## yellow lines across the belt
const WAKES := 0.3  ## seconds


static func pieces() -> Dictionary:
	var rails := []
	var rough := [RunParts.block(Vector3(0, AXLES - 0.5, 0), Vector3(WIDE, 2 * LiftParts.ROLLER - 1, 2 * LONG + 20))]
	for s in [-1, 1]:
		var skid := RunParts.block(Vector3(s * 50, 4, 0), Vector3(14, 8, 330))
		var side := RunParts.block(Vector3(s * 43.5, 18.5, 0), Vector3(3, 37, 330))
		var ear := RunParts.block(Vector3(s * 55, AXLES + 15.5, LONG - 20), Vector3(20, 3, 34))
		var rib := RunParts.block(Vector3(s * 46.5, AXLES + 9, LONG - 20), Vector3(3, 13, 34))
		rails += [skid, side, ear, rib]
		rough += [skid, side, ear]
	rails.append({"form": "belt", "at": Vector3(0, AXLES, 0) * MM, "along": Vector3.FORWARD, "up": Vector3.UP, "long": LONG * MM, "wide": WIDE / 2 * MM, "r": LiftParts.ROLLER * MM, "cleats": 0, "high": 0.0})
	var i := RunParts._of("Conveyor belt, 30 cm", 24.0, 0.420, rails, [], rough,
		"A flat belt 8 cm wide that takes along whatever stands on it. It wants a gear motor on the axle under one of its ears. Two of them in a row make a longer one.")
	var holes: Array = i.holes
	for s in [-1, 1]:
		for z in [-150, -100, -50, 0, 50, 100, 150]:
			holes.append(Framing._hole(Vector3(s * 50, 0, z), Vector3.DOWN, 4))
		for z in [-30, -10]:
			holes.append(Framing._hole(Vector3(s * 58, AXLES + 14, LONG + z), Vector3.DOWN, 3))
		for z in [-140, -100, 0, 100]:
			holes.append(Framing._hole(Vector3(s * 45, 27, z), Vector3(s, 0, 0), 3))
		holes.append({"at": Vector3(s * 46, AXLES, LONG) * MM, "out": Vector3(s, 0, 0), "wide": Framing.AXLE, "deep": 0.0, "bore": true})
	return {"conveyor": i.merged({"holes": holes, "belt": {"inertia": 6.0e-5, "flat": true}, "model": _look.bind(i.rails)}, true)}


static func _look(rails: Array) -> Node3D:
	var n := RunParts._look(rails.filter(func(r): return r.form != "belt"))
	var black := MeshKit.mat(Color(0.07, 0.07, 0.08), 0.85)
	var grey := MeshKit.mat(Color(0.6, 0.61, 0.63), 0.4)
	for s in [-1, 1]:
		MeshKit.cyl(n, LiftParts.ROLLER * MM, WIDE * MM, black, Vector3(0, AXLES, s * LONG) * MM, Vector3(0, 0, 90), -1, 28)
		MeshKit.cyl(n, 2.5 * MM, (WIDE + 14) * MM, grey, Vector3(0, AXLES, s * LONG) * MM, Vector3(0, 0, 90))
		MeshKit.box(n, Vector3(WIDE, 1.2, 2 * LONG) * MM, black, Vector3(0, AXLES + s * (LiftParts.ROLLER - 0.6), 0) * MM)
	var yellow := MeshKit.mat(Color(0.95, 0.72, 0.06), 0.6)
	for k in MARKS:
		var c := MeshKit.box(n, Vector3(WIDE - 6, 0.5, 2.5) * MM, yellow)
		c.name = "mark%d" % k
	pose(n, 0.0)
	return n


## Puts the lines where they are when the belt has run by `far` millimetres.
static func pose(n: Node3D, far: float) -> void:
	var bend := PI * LiftParts.ROLLER
	var all := 4 * LONG + 2 * bend
	for k in MARKS:
		var s := fposmod(far + all * k / MARKS, all)
		var foot := LONG
		var a := 0.0  # which way it faces: 0 is up
		if s < 2 * LONG:
			foot = s - LONG
		elif s < 2 * LONG + bend:
			a = (s - 2 * LONG) / LiftParts.ROLLER
		elif s < 4 * LONG + bend:
			foot = 3 * LONG + bend - s
			a = PI
		else:
			foot = -LONG
			a = PI + (s - 4 * LONG - bend) / LiftParts.ROLLER
		var way := Vector3.UP * cos(a) + Vector3.FORWARD * sin(a)
		(n.get_node("mark%d" % k) as Node3D).transform = Transform3D(Basis(Vector3.RIGHT, way, Vector3.RIGHT.cross(way)),
			(Vector3.UP * AXLES + Vector3.FORWARD * foot + way * LiftParts.ROLLER) * MM)


## Called before each picture for a frame that stands in the world: `speed` in metres a second, ahead is the front of the belt.
static func run(f: Frame, model: Node3D, speed: float, delta: float) -> void:
	var b := model.get_node_or_null("drags") as StaticBody3D
	if b == null:
		b = StaticBody3D.new()
		b.name = "drags"
		b.set_meta("belt", true)  # the frame it belongs to doesn't stand in its own way
		var s := CollisionShape3D.new()
		s.shape = BoxShape3D.new()
		s.shape.size = Vector3(WIDE, 3, 2 * LONG + 14) * MM
		s.position = Vector3(0, TOP - 1.4, 0) * MM
		b.add_child(s)
		var grip := PhysicsMaterial.new()
		grip.friction = 0.9
		b.physics_material_override = grip
		model.add_child(b)
	b.collision_layer = f.collision_layer & 1
	b.constant_linear_velocity = -model.global_basis.z.normalized() * speed
	# What has come to rest doesn't notice that the belt starts.
	var wait: float = b.get_meta("wait", 0.0) - delta
	if wait <= 0.0:
		wait = WAKES
		if absf(speed) > 0.003:
			for o in on_it(f, model):
				o.sleeping = false
	b.set_meta("wait", wait)


## The loose things that stand on it.
static func on_it(f: Frame, model: Node3D) -> Array:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = BoxShape3D.new()
	q.shape.size = Vector3(WIDE, 20, 2 * LONG + 10) * MM
	q.transform = model.global_transform * Transform3D(Basis(), Vector3(0, TOP + 11, 0) * MM)
	q.exclude = [f.get_rid()]
	return f.get_world_3d().direct_space_state.intersect_shape(q, 24).map(func(h): return h.collider).filter(func(o): return o is RigidBody3D)


## The bodies on top of a frame's belts, which its own sensors look past.
static func bodies(f: Frame) -> Array:
	var out: Array[RID] = []
	for id in f._belts:
		var m := f.model(id)
		var b := m.get_child(0).get_node_or_null("drags") if m else null
		if b:
			out.append(b.get_rid())
	return out
