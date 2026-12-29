class_name Contraptions
extends Addon
## Marble runs, catapults, and what else moves in the garage because somebody built it. The pieces are in
## run_parts.gd, and how marbles roll is in the simulator (marbles.rs). This file keeps the marbles: those on a
## frame belong to the simulator, all others to the game's own physics, and they go from one to the other.

const GOODS := {
	"marbles": {
		"name": "Jar of 20 marbles", "price": 6.0, "mass": 0.25, "box": Vector3(0.12, 0.13, 0.12), "thing": true,
		"about": "Glass, 16 mm wide, in red, blue, green and yellow. F lets them roll out where you look, and gathers them again.",
	},
	"paper_cups": {
		"name": "Ten paper cups", "price": 2.5, "mass": 0.08, "box": Vector3(0.10, 0.20, 0.10), "thing": true,
		"about": "Something to shoot at. F stacks them up where you look, as often as you like. Light enough for a marble from a catapult.",
	},
}
const NEAR := 0.05  ## metres from a frame at which its physics takes a marble, and at which it lets go of it again
const FAR := 0.14
const EVERY := 0.16  ## seconds between two marbles out of the jar

var marbles: Array[Marble] = []
var jars: Array[MarbleJar] = []
var packs: Array[PaperCups] = []
var _boxes := {}  ## frame to the box around it, in its own space
var _look_in := 0
var _next := 0.0
var _pouring := false
var _clicked := 0


static func of(main_: Node) -> Contraptions:
	for a in main_.addons:
		if a is Contraptions:
			return a
	return null


func key() -> String:
	return "contraptions"


func things() -> Array:
	return jars + packs + marbles


func unpack(goods: String) -> Carryable:
	if goods == "paper_cups":
		return add_pack()
	if goods != "marbles":
		return null
	return add_jar(range(20).map(func(i): return Marble.COLORS.keys()[i % 4]))


func add_jar(with: Array) -> MarbleJar:
	var j := MarbleJar.new()
	main.add_child(j)
	j.fill(with)
	jars.append(j)
	return j


func add_marble(color: String, at: Vector3, velocity := Vector3.ZERO) -> Marble:
	var m := Marble.new(color)
	main.add_child(m)
	m.global_position = at
	m.reset_physics_interpolation()
	m.loose(velocity)
	marbles.append(m)
	return m


func add_pack() -> PaperCups:
	var p := PaperCups.new()
	main.add_child(p)
	packs.append(p)
	return p


func remove(m: Marble) -> void:
	if m.on:
		m.on.sim.take_marble(m.id)
	marbles.erase(m)
	m.queue_free()


# ---- the player's hands

func interact(held: Carryable, at: Node3D) -> bool:
	if held is MarbleJar:
		if at is Marble and _next < -1.0:  # not one that only just came out of it
			_gather(held, at.global_position)
		else:
			_pour(held)
			_pouring = true
			_next = 0.45  # the second one only comes to those who keep the key down
		return true
	if held is PaperCups:
		var spot: Variant = main.player.spot()
		if spot == null:
			main.toast("Look at a flat place for them.", 3.0)
		else:
			held.stack(spot, main.player.rotation.y)
			Sounds.play("clack", spot, -14.0, 0.8)
		return true
	return false


## Pulls back the catapult that the player looks at, or lets go of it. False when there is none.
func pull(f: Frame) -> bool:
	var k := _catapult_at(f)
	if k < 0:
		return false
	var caught: bool = f.sim.springs()[k * 2 + 1] > 0.5
	f.sim.pull(k, not caught)
	Sounds.play("click" if caught else "rip", f.global_position, -14.0, 1.3)
	return true


func prompt(held: Carryable, at: Node3D, text: String) -> String:
	if held is MarbleJar:
		if at is Marble and _next < -1.0:
			return "F  gather the marbles"
		return text if held.left else text.replace("      F  ", "")
	if held is PaperCups:
		return "E  put down the %s      F  %s" % [held.title, held.use_hint()]
	if held == null and at is Frame:
		var k := _catapult_at(at)
		if k >= 0:
			return "%s:   E  pick up      F  %s" % [at.title, "let go" if at.sim.springs()[k * 2 + 1] > 0.5 else "pull the catapult back"]
	return text


## Which catapult of a frame the player looks at, or -1. Its floor doesn't count: there F opens the frame.
func _catapult_at(f: Frame) -> int:
	if not f.loose() or not f.pieces.any(func(p): return p.kind == "catapult"):
		return -1
	var hit: Dictionary = main.player._ray(3)
	if hit.get("collider") != f:
		return -1
	var shape: Node = f.shape_owner_get_owner(f.shape_find_owner(hit.shape))
	var p := f.find(shape.get_meta("piece", 0))
	if p.get("kind", "") != "catapult" or (f.global_basis * p.at.basis.y).dot(hit.position - f.global_transform * p.at.origin) < 0.006:
		return -1
	return f.pieces.filter(func(q): return q.kind == "catapult").find(p)


func _gather(j: MarbleJar, at: Vector3) -> void:
	var near := marbles.filter(func(m): return not m.held and m.global_position.distance_to(at) < 0.6)
	for m in near:
		remove(m)
	j.fill(j.left + near.map(func(m): return m.color))
	Sounds.play("clack", at, -14.0, 2.2)


func _pour(j: MarbleJar) -> void:
	if j.left.is_empty():
		return
	var hit: Dictionary = main.player._ray(3)
	var out: Vector3 = main.player.cam.global_position - main.player.cam.global_basis.z * 0.5
	var color: String = j.left.pop_back()
	j.fill(j.left)
	if hit:
		# On top of another marble it needs a push to the side: a perfect tower falls asleep and stands for ever.
		var push := Vector3.RIGHT.rotated(Vector3.UP, randf() * TAU) * 0.2 if hit.collider is Marble else Vector3.ZERO
		add_marble(color, hit.position + hit.normal * 0.012 + Vector3(randf_range(-1, 1) * 0.002, 0.012, randf_range(-1, 1) * 0.002), push)
	else:
		add_marble(color, out, -main.player.cam.global_basis.z * 0.6)
	_next = EVERY


func _process(delta: float) -> void:
	_next -= delta
	_pouring = _pouring and main.player.held is MarbleJar and main.mode == "walk" and Input.is_physical_key_pressed(KEY_F)
	if _pouring and _next <= 0.0:
		_pour(main.player.held)
	for f in Vehicles.of(main).frames:
		RunParts.animate(f, delta)
	var by := {}
	for m in marbles:
		if m.on:
			by[m.id] = m
	if by.is_empty():
		return
	for f in Vehicles.of(main).frames:
		if not by.values().any(func(m): return m.on == f):
			continue
		var there: bool = f.loose()  # otherwise they lie still in it, wherever it goes
		var list := f.sim.marbles(int(f._shown)) if there else f.sim.marbles_on()
		for i in list.size() / 8:
			var m: Marble = by.get(int(list[i * 8]))
			if m == null:
				continue
			var at := Transform3D(Basis(Quaternion(list[i * 8 + 4], list[i * 8 + 5], list[i * 8 + 6], list[i * 8 + 7]).normalized()), Vector3(list[i * 8 + 1], list[i * 8 + 2], list[i * 8 + 3]))
			m.global_transform = at if there else Transform3D(at.basis, f.global_transform * at.origin)
		_sound(f)


func _sound(f: Frame) -> void:
	var c := f.sim.click()
	if c and c[1] > 0.2 and Time.get_ticks_msec() > _clicked + 45:
		_clicked = Time.get_ticks_msec()
		Sounds.play("clack", c[0], -34.0 + minf(c[1] * 9.0, 20.0), randf_range(2.6, 3.2))


# ---- who moves which marble

func _physics_process(_delta: float) -> void:
	if marbles.is_empty():
		return
	_look_in -= 1
	if _look_in <= 0:
		_look_in = 30
		_boxes.clear()
	for f in Vehicles.of(main).frames:
		if not _boxes.has(f):
			_boxes[f] = f.bounds()
	for m in marbles.duplicate():
		if m.held:
			continue
		if m.on:
			if not is_instance_valid(m.on) or not _boxes.has(m.on):
				m.loose(Vector3.ZERO)
			elif m.on.loose() and not _boxes[m.on].grow(FAR).has_point(m.on.global_transform.affine_inverse() * m.global_position):
				var was: Dictionary = m.on.sim.take_marble(m.id)
				if was:
					m.global_position = was.at
				m.loose(was.get("vel", Vector3.ZERO), was.get("spin", Vector3.ZERO))
			continue
		if m.global_position.y < -2.0:
			remove(m)
			continue
		if m.sleeping:
			continue
		for f in _boxes:
			if f.loose() and _boxes[f].grow(NEAR).has_point(f.global_transform.affine_inverse() * (m.global_position + m.linear_velocity * 0.02)):
				m.ride(f, m.linear_velocity)
				break


# ---- on film

## What somebody with a camera gets to see: marbles that roll, a machine that a board runs, a catapult that shoots.
## `sees` says whether a point is in the picture, and `before` is what this camera saw when it last looked.
func on_film(sees: Callable, before: Dictionary) -> Array:
	var out := []
	for f in Vehicles.of(main).frames:
		var arm := f.sim.springs()
		if arm:
			if before.get(f, 0.0) > 0.6 and arm[0] < 0.3 and sees.call(f.global_position + Vector3(0, 0.05, 0), 9.0, f):
				out.append("shot")
			before[f] = arm[0]
	var rolling := {}
	for m in marbles:
		if m.on and is_instance_valid(m.on):
			var at: Vector3 = m.on.to_local(m.global_position)
			if at.distance_to(before.get(m.id, at)) > 0.004 and sees.call(m.global_position, 4.0, m.on):
				rolling[m.on] = rolling.get(m.on, 0) + 1
			before[m.id] = at
	for f: Frame in rolling:
		if rolling[f] >= 2:
			out.append("marbles")
			if f.board and f.pieces.any(func(p): return Framing.of(p).has("belt")) and Array(f.sim.shafts()).any(func(s): return absf(s) > 1.0):
				out.append("machine")
	return out


# ---- saving

func to_save() -> Variant:
	var out := {"jars": [], "marbles": []}
	for j in jars:
		out.jars.append({"at": main._xf(j), "left": j.left})
	for m in marbles:
		var at: Vector3 = m.on.global_transform.affine_inverse() * m.global_position if m.on else m.global_position
		out.marbles.append({"color": m.color, "at": [at.x, at.y, at.z], "on": m.on.uid if m.on else 0})
	if packs:
		out.packs = packs.map(func(p): return p.to_save(main))
	return out if jars or marbles or packs else null


func from_save(d: Variant) -> void:
	for s in d.get("packs", []):
		add_pack().from_save(main, s)
	for s in d.get("jars", []):
		add_jar(s.left).global_transform = main._to_xf(s.at)
	for s in d.get("marbles", []):
		var at := Vector3(s.at[0], s.at[1], s.at[2])
		var on: Array = Vehicles.of(main).frames.filter(func(f): return f.uid == int(s.on))
		var m := add_marble(s.color, on[0].global_transform * at if on else at)
		if on:
			m.ride(on[0], Vector3.ZERO)


## How something of the shop's looks, for its picture.
static func picture(n: Node3D, goods: String) -> void:
	if goods == "marbles":
		var j := MarbleJar.new()
		j.fill(range(20).map(func(i): return Marble.COLORS.keys()[i % 4]))
		for c in j.get_children():
			if not c is CollisionShape3D:
				j.remove_child(c)
				n.add_child(c)
		j.free()
	elif goods == "paper_cups":
		var places := PaperCups.places()
		for at in places:
			var one := PaperCups.look()
			one.position = at
			n.add_child(one)
