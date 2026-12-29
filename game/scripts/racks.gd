class_name Racks
extends Addon
## E with a rocket or a board in the hands puts it into the rack (rack.gd) one looks at.


func key() -> String:
	return "racks"


func grab(held: Carryable, at: Node3D) -> bool:
	if not at is Rack or not (held is RocketNode or held is ProtoBoard):
		return false
	if held is ProtoBoard and held.rig.boards.size() > 1:
		return false  # joined to others by a ribbon: it lies down as usual
	var ray: Dictionary = main.player._ray(3)
	if not at.take(held, ray.get("position", at.global_position), main.player):
		main.toast("There is no free place for it in the rack.")
	return true


func prompt(held: Carryable, at: Node3D, text: String) -> String:
	if at is Rack and (held is RocketNode or held is ProtoBoard and held.rig.boards.size() == 1):
		return "E  put the %s in the rack" % held.title
	return text
