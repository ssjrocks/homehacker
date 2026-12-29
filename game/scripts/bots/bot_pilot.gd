class_name BotPilot
extends RefCounted
## Drives one of the others in the ring, with nothing a person wouldn't have: it sees where both robots were a
## moment ago, takes aim as well as it can, and moves the sticks of a transmitter.

const REACH := {"fork": 0.27, "hammer": 0.30}  ## metres ahead of its middle where these weapons still get somebody

var me: Frame
var it: Frame  ## the one it fights
var about := {}  ## see Rivals.LIST
var pit := Vector3.INF  ## where it doesn't want to go, in the world
var middle := Vector3.ZERO

var _seen := []  ## of [when, its place, its speed]
var _clock := 0.0
var _off := 0.0  ## radians that its aim is off by now
var _aim_in := 0.0
var _way := "come"  ## what it is doing: come, back, wait, turn
var _for := 0.0
var _side := 1.0
var _stuck := 0.0
var _hit_in := 0.0
var _weapon := ""
var _drive := Vector2.ZERO
var _brave := 0.0  ## seconds until it looks at the pit again
var _careful := true


func _init(me_: Frame, it_: Frame, about_: Dictionary) -> void:
	me = me_
	it = it_
	about = about_
	for p in me.pieces:
		if p.kind in ["fork", "hammer", "disc_90", "bar_160"]:
			_weapon = p.kind


func receiver() -> int:
	var at := me.board.parts.find_custom(func(d): return d.kind == "rc_rx") if me.board else -1
	return me.board.parts[at].id if at >= 0 else 0


## Its sticks for this moment. With `ready` false it waits for the start.
func step(delta: float, ready: bool) -> void:
	_clock += delta
	var rx := receiver()
	if rx == 0 or not is_instance_valid(it):
		return
	_seen.append([_clock, it.global_position, it.sim.velocity()])
	while _seen.size() > 2 and _seen[1][0] < _clock - about.slow:
		_seen.pop_front()
	var out := [0.0, 0.0, 0.0, 0.0, -1.0, -1.0]
	if ready:
		var want := _think(delta)
		# A thumb moves a stick in a tenth of a second.
		_drive = _drive.move_toward(want, delta * 9.0)
		var both := Transmitter.mix(_drive.y, _drive.x)
		out[0] = both[0]
		out[1] = both[1]
		out[4] = 1.0
		out[5] = _strike(delta)
	me.board.set_axis(rx, 7, 1.0)
	for i in 6:
		me.board.set_axis(rx, i, out[i])


## What a small sketch makes of a distance sensor in front and two eyes for the floor.
func _by_sketch(delta: float) -> Vector2:
	_for -= delta
	if _for <= 0.0 and _way != "turn":
		_go("turn", 0.0)
	var here := me.global_position
	var ahead := -me.global_basis.z
	# Where the floor ends a little ahead of it, or behind it when it drives back.
	var there: Vector3 = here + ahead * (-0.32 if _way == "back" else 0.14 + 0.32 * about.gas)
	_brave -= delta
	if _way != "turn" and _brave <= 0.0 and Vector2(there.x - pit.x, there.z - pit.z).length() < 0.32:
		if randf() > 0.6 + 0.4 * about.sure:
			_brave = 0.8  # it didn't see it
		else:
			_go("turn" if _way == "back" else "back", 0.0 if _way == "back" else 0.5)
	# What it sees doesn't change, although its wheels turn.
	_stuck = 0.0 if me.sim.velocity().length() > 0.06 or absf(me.sim.spin().y) > 0.4 else _stuck + delta
	if _stuck > 1.2:
		_go("back", 0.7)
		_stuck = 0.0
	var flat: Vector3 = _seen[0][1] - here
	flat.y = 0.0
	if _way == "turn" and flat.length() < about.sees and ahead.dot(flat.normalized()) > 0.96:
		_go("come", 0.35)
	elif _way == "turn" and _for < -3.0:
		_go("come", 0.4)  # nothing far and wide: it looks somewhere else
	match _way:
		"back":
			return Vector2(0.4 * _side, -0.7)
		"come":
			return Vector2(0.0, about.gas)
	return Vector2(0.22 + 0.1 * about.sure, 0.0)


## Steering (to the right) and gas.
func _think(delta: float) -> Vector2:
	if about.way == "sketch":
		return _by_sketch(delta)
	_aim_in -= delta
	if _aim_in <= 0.0:
		_aim_in = randf_range(0.4, 0.9)
		_off = randf_range(-1.0, 1.0) * (1.0 - about.sure) * 0.9
	var here := me.global_position
	var there: Vector3 = _seen[0][1] + _seen[0][2] * about.slow * about.sure  # where it will be by now, they think
	var flat := Vector2(there.x - here.x, there.z - here.z)
	var far := flat.length()
	var gas: float = lerpf(0.5, 1.0, about.sure)
	_for -= delta
	# Wheels that turn while nothing moves: out of here, the other way.
	var moves := me.sim.velocity().length() > 0.06 or absf(me.sim.spin().y) > 0.7
	_stuck = 0.0 if moves or _way == "wait" else _stuck + delta
	if _stuck > 0.9:
		_go("back", 0.7)
		_stuck = 0.0
	if _for <= 0.0 and _way != "come":
		_go("come", 0.0)
	match about.way:
		"shy":
			if far < 0.3 and _way == "come" and _for < -1.1:
				_go("back", 1.1)
		"patient":
			# Keeps its front to the other one, and only comes when that is close or looks away.
			if _way == "come" and far > 0.65 and _for < -2.5:
				_go("wait", randf_range(1.0, 2.2))
			elif _way == "wait" and (far < 0.5 or not _looks_at_me()):
				_go("come", 0.0)
		"wild":
			if far < 0.22 and _way == "come" and _for < -1.6:
				_go("back", 0.55)  # to come again with all it has
		"bully":
			if far < 0.25 and _way == "come" and _for < -4.0:
				_go("back", 0.5)
	if _way == "come" and pit.is_finite():
		there = _around(here, there)
		flat = Vector2(there.x - here.x, there.z - here.z)
	var ahead := -me.global_basis.z
	if pit.is_finite() and _brave <= 0.0:  # too close to the pit, and on the way into it
		var to := pit - (here + me.sim.velocity() * 0.12)
		to.y = 0.0
		if to.length() < 0.37:
			if _careful:
				return Vector2(0.0, -signf(ahead.dot(to)) * up())
			_brave = 0.6  # it didn't see it
		_careful = randf() < about.sure + 0.2
	_brave -= delta
	var off := wrapf(atan2(-ahead.x, -ahead.z) - atan2(-flat.x, -flat.y), -PI, PI) + _off  # more than 0: it is to the right
	if absf(ahead.y) > 0.8:
		off = 0.0
	match _way:
		"back":
			return Vector2(0.35 * _side, -gas * up())
		"wait":
			return Vector2(clampf(off * 0.9, -0.5, 0.5), 0.0)
	return Vector2(clampf(off * 0.9, -0.6, 0.6), gas * up() * clampf(1.25 - absf(off) * 1.1, 0.0, 1.0))


## Upside down it goes the other way.
func up() -> float:
	return 1.0 if me.global_basis.y.y > -0.1 else -1.0


func _go(way: String, seconds: float) -> void:
	_way = way
	_for = seconds
	_side = 1.0 if randf() < 0.5 else -1.0


func _looks_at_me() -> bool:
	var to := me.global_position - it.global_position
	return (-it.global_basis.z).dot(to.normalized()) > 0.6


## A way to `there` that doesn't lead over the pit.
func _around(here: Vector3, there: Vector3) -> Vector3:
	var a := Vector2(here.x, here.z)
	var b := Vector2(there.x, there.z)
	var p := Vector2(pit.x, pit.z)
	var near := Geometry2D.get_closest_point_to_segment(p, a, b)
	const WIDE := 0.36
	if near.distance_to(p) > WIDE:
		return there
	var out := near - p
	if out.length() < 0.02:
		out = Vector2(middle.x, middle.z) - p
	var by := p + out.normalized() * (WIDE + 0.12)
	if a.distance_to(by) < 0.12:
		return there
	return Vector3(by.x, there.y, by.y)


## Channel 6: a fork that goes up when something stands on it, a hammer that falls.
func _strike(delta: float) -> float:
	_hit_in -= delta
	if not REACH.has(_weapon):
		return -1.0
	if _hit_in > 0.0:
		return 1.0 if _hit_in > (0.55 if _weapon == "hammer" else 0.6) else -1.0
	var at := me.global_transform.affine_inverse() * (_seen[0][1] as Vector3)
	var over := me.global_basis.y.y < 0.3  # on its back it tries to throw itself round
	if over or at.z < -0.08 and at.z > -REACH[_weapon] and absf(at.x) < 0.11 * (1.6 - about.sure * 0.6):
		_hit_in = 1.15 if _weapon == "hammer" else 1.3
		return 1.0
	return -1.0
