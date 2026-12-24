class_name Carryable
extends RigidBody3D
## Something the player can pick up with one key and use with another.

signal picked
signal placed

var title := "thing"
var held := false
## How it sits in the hands: offset from the camera, and turn.
var hold_offset := Vector3(0, -0.22, -0.55)
var hold_turn := Vector3(25, 0, 0)
## Height of its origin above whatever it stands on.
var stand := 0.0


func _init() -> void:
	add_to_group("carryable")
	# Static, not kinematic: a kinematic body's last position is written back to the node a tick
	# later, which undid putting things down and left them hanging in the air.
	freeze_mode = RigidBody3D.FREEZE_MODE_STATIC
	freeze = true
	continuous_cd = true
	collision_layer = 3  # 1 solid, 2 can be pointed at
	collision_mask = 1


func add_shape(size: Vector3, pos := Vector3.ZERO) -> void:
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	c.shape = b
	c.position = pos
	add_child(c)


## What F does, for the prompt; empty when it does nothing.
func use_hint() -> String:
	return ""


func use(_main: Node) -> void:
	pass


func can_carry() -> bool:
	return true


func pick_up() -> void:
	held = true
	freeze = true
	collision_layer = 0
	picked.emit()


## Stands it on a surface, upright, turned by `yaw`.
func put_down(at: Vector3, yaw: float) -> void:
	held = false
	collision_layer = 3
	global_transform = Transform3D(Basis(Vector3.UP, yaw), at + Vector3.UP * stand)
	freeze = true
	placed.emit()


func let_go(velocity: Vector3) -> void:
	held = false
	collision_layer = 3
	freeze = false
	linear_velocity = velocity
	placed.emit()
