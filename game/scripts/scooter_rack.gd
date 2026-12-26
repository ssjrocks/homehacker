class_name ScooterRack
extends Node3D
## The rack over the scooter's back wheel: the rocket lies on top, and a stage that dropped off lies in
## the wire basket on either side. What is on it can be taken off again with E, like anything else.

const FRONT := 0.27  ## where noses begin, right behind the rider
const SIDE := Vector3(0.215, 0.30, 0.0)  ## the middle of a stage in its basket

var rocket: RocketNode
var stages: Array = [null, null]  ## SpentStages, left and right

var _straps: Array[MeshInstance3D] = []


func _ready() -> void:
	for i in 3:
		var s := MeshKit.cyl(self, 1.0, 0.022, MeshKit.mat(Color(0.95, 0.35, 0.06), 0.8), Vector3.ZERO, Vector3(90, 0, 0), -1, 28)
		s.visible = false
		_straps.append(s)


## Why this can't go on the rack, or nothing.
func trouble(c: Carryable) -> String:
	if c is RocketNode:
		return "There is already a rocket on the rack." if rocket else ""
	if c is SpentStage:
		return "" if null in stages else "There is a stage on either side of the rack already."
	return "The rack is made for a rocket and its stages. Put down the %s first." % c.title


func load_up(c: Carryable) -> void:
	c.held = false
	c.freeze = true
	c.collision_layer = 2  # it can be pointed at, but nothing bumps into it
	if c is RocketNode:
		rocket = c
	else:
		stages[stages.find(null)] = c
	follow()


func all() -> Array:
	return ([rocket] + stages).filter(func(c): return c != null)


## Kilograms.
func load_mass() -> float:
	var sum := 0.0
	for c in all():
		sum += c.mass
	return sum


## Keeps everything in its place. Whatever was picked up or used up meanwhile is off the rack.
func follow() -> void:
	if not _still(rocket):
		rocket = null
	for i in 2:
		if not _still(stages[i]):
			stages[i] = null
	_lay(rocket, 0, Vector3(0, ScooterLook.RACK + 0.024, 0))
	_lay(stages[0], 1, SIDE * Vector3(-1, 1, 1))
	_lay(stages[1], 2, SIDE)


static func _still(c: Variant) -> bool:
	return is_instance_valid(c) and not c.is_queued_for_deletion() and c.collision_layer == 2 and not c.held


## Lays one down with its nose to the front. In the baskets `at` is its middle, on top what it lies on.
func _lay(c: Carryable, strap: int, at: Vector3) -> void:
	_straps[strap].visible = c != null
	if c == null:
		return
	var parts: Array = c.design.stages if c is RocketNode else [c.stage]
	var long: float = c.full_length() if c is RocketNode else Rocketry.BODIES[c.stage.body].length
	var wide: float = parts.map(func(s): return Rocketry.BODIES[s.body].wide).max()
	if c is RocketNode:
		at.y += maxf(wide / 2, 0.045)
	# Turned so that no fin points straight down.
	var fins := int(parts[0].fins)
	var turn := 0.0 if fins == 0 else PI / 4 if fins == 4 else -PI / 2
	var lying := Basis(Vector3.RIGHT, -PI / 2) * Basis(Vector3.UP, turn)
	var want := global_transform.orthonormalized() * Transform3D(lying, Vector3(at.x, at.y, FRONT + long))
	if not c.global_transform.is_equal_approx(want):
		c.global_transform = want
	# The strap goes around the bottle that lies on the rack.
	var s: Dictionary = parts[-1]
	var b: Dictionary = Rocketry.BODIES[s.body]
	var from_tail := 0.0
	for p in parts.slice(0, -1):
		from_tail += Rocketry.BODIES[p.body].length
	_straps[strap].position = Vector3(at.x, at.y, FRONT + long - from_tail - b.length * 0.42)
	_straps[strap].scale = Vector3(b.wide / 2 + 0.002, 1.0, b.wide / 2 + 0.002)
