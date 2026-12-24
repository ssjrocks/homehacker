class_name Usable
extends StaticBody3D
## Something fixed in place that the player can use.

var title := "thing"
var hint := "use"
var action: Callable


static func make(parent: Node3D, name_: String, hint_: String, size: Vector3, pos: Vector3, action_: Callable) -> Usable:
	var u := Usable.new()
	u.title = name_
	u.hint = hint_
	u.action = action_
	u.collision_layer = 3
	var c := CollisionShape3D.new()
	var b := BoxShape3D.new()
	b.size = size
	c.shape = b
	c.position = Vector3(0, size.y / 2, 0)
	u.add_child(c)
	u.position = pos
	parent.add_child(u)
	return u


func use_hint() -> String:
	return hint


func use(_main: Node) -> void:
	action.call()
