class_name Fight
extends Node
## One fight, and its referee. A robot loses when it can't move for ten seconds, or leaves the floor of the ring,
## over the wall or down the pit. When nobody has after two minutes, the points decide.

signal over(result: Dictionary)

const LONG := 120.0  ## seconds
const COUNT := 10.0  ## seconds without moving
const READY := 3.5  ## from the board to the start: controllers want to hear "stop" first
const POINTS := {"piece": 3.0, "back": 3.0, "push": 0.5}
const HOLD := 6.0  ## seconds that one may hold the other one still

var ring: RobotRing
var them: Array[Frame] = []  ## the player's, and the other one
var names: Array = []
var pilot: BotPilot
var first: BotPilot  ## drives the first one too, when two of the others fight each other
var ready_in := READY
var waits := false  ## the countdown, for a robot that isn't ready yet
var left := LONG
var points := [0.0, 0.0]
var still := [0.0, 0.0]  ## seconds that they haven't moved
var result := {}  ## {won: 0, 1 or -1 for nobody, why, seconds}

var _all := [0, 0]  ## pieces at the start
var _lost := [0, 0]
var _stood := [Transform3D(), Transform3D()]
var _over := [0.0, 0.0]
var _locked := 0.0
var _said := 0


func _init(ring_: RobotRing, mine: Frame, its: Frame, about: Dictionary) -> void:
	ring = ring_
	them = [mine, its]
	names = [mine.title, its.title]
	_all = [mine.pieces.size(), its.pieces.size()]
	pilot = BotPilot.new(its, mine, about)
	pilot.pit = ring.to_global(RobotRing.PIT)
	pilot.middle = ring.global_position


## The first one isn't the player's: somebody of the club drives it.
func let_drive(about: Dictionary) -> void:
	first = BotPilot.new(them[0], them[1], about)
	first.pit = pilot.pit
	first.middle = pilot.middle


func going() -> bool:
	return ready_in <= 0.0 and result.is_empty()


func _physics_process(delta: float) -> void:
	if not them.all(is_instance_valid):
		_end(0 if is_instance_valid(them[0]) else 1, "is gone")
		return
	if first:
		first.step(delta, going())
	if result:
		pilot.step(delta, false)
		return
	if ready_in > 0.0:
		ready_in -= delta * float(not waits)
		pilot.step(delta, false)
		if ceili(ready_in) != _said and ready_in < 3.0:
			_said = ceili(ready_in)
			Sounds.play("coin", ring.global_position + Vector3(0, 1.5, 0), -8.0, 0.5 if _said > 0 else 1.0, 60.0)
		if ready_in <= 0.0:
			_stood = them.map(func(f): return f.global_transform)
		return
	left -= delta
	pilot.step(delta, true)
	for i in 2:
		_watch(i, delta)
	_pushing(delta)
	if result.is_empty() and left <= 0.0:
		var by: float = absf(points[0] - points[1])
		_end(-1 if by < 1.0 else 0 if points[0] > points[1] else 1, "by points, %d to %d" % [maxf(points[0], points[1]), minf(points[0], points[1])] if by >= 1.0 else "nobody is ahead after two minutes")


func _watch(i: int, delta: float) -> void:
	var f := them[i]
	if not f.loose() or not ring.holds(f):
		var here := ring.to_local(f.global_position)
		_end(1 - i, "%s %s" % [names[i], "was taken out" if f.held else "fell into the pit" if ring.in_pit(here) else "is out of the ring"])
		return
	# Knocked off.
	var gone: int = 0 if f.whole.is_empty() else f.whole.pieces.size() - f.pieces.size()
	if gone > _lost[i]:
		points[1 - i] += (gone - _lost[i]) * POINTS.piece
		_lost[i] = gone
	# On its back.
	var was: float = _over[i]
	_over[i] = _over[i] + delta if f.global_basis.y.y < 0.25 else 0.0
	if was < 1.0 and _over[i] >= 1.0:
		points[1 - i] += POINTS.back
	# Still there.
	var from: Transform3D = _stood[i]
	if f.global_position.distance_to(from.origin) > 0.06 or f.global_basis.z.angle_to(from.basis.z) > 0.35:
		_stood[i] = f.global_transform
		still[i] = 0.0
	else:
		still[i] += delta
	if still[i] >= COUNT and _locked <= 0.0:
		_end(1 - i, "%s couldn't move for ten seconds" % names[i])


## Who is pushing whom, and whether one holds the other or both are caught: then the referee parts them, and the count
## starts anew.
func _pushing(delta: float) -> void:
	if result:
		return
	var to := them[1].global_position - them[0].global_position
	to.y = 0.0
	if to.length() < 0.34:
		var v := (them[0].sim.velocity() + them[1].sim.velocity()).dot(to.normalized()) / 2.0
		if absf(v) > 0.12:
			points[0 if v > 0.0 else 1] += POINTS.push * delta
	_locked = _locked + delta if to.length() < 0.34 and maxf(still[0], still[1]) > 2.0 else 0.0
	if _locked > HOLD:
		_locked = 0.0
		ring.part(them)
		still = [0.0, 0.0]
		_stood = them.map(func(f): return f.global_transform)


## The player gives up, to save what is left.
func tap_out() -> void:
	if result.is_empty():
		_end(1, "%s gave up" % names[0])


func _end(won: int, why: String) -> void:
	if result:
		return
	result = {"won": won, "why": why, "seconds": LONG - left}
	Sounds.play("bell", ring.global_position + Vector3(0, 1.5, 0), -4.0, 0.7, 80.0)
	over.emit(result)
