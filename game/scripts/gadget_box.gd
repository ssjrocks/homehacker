class_name GadgetBox
extends Parcel
## The box in which something from the small ads arrives.

var thing: Dictionary


func _init(g := {}) -> void:
	super({})
	thing = g
	from = Ads.NAME
	size = GadgetLook.size(g.model) + Vector3(0.05, 0.04, 0.05)
	mass = Gadgets.MODELS[g.model].mass + 0.3
	hold_offset = Vector3(0, -0.24 - size.y / 2, -0.4 - size.z / 2)
	var c: CollisionShape3D = get_child(0)
	c.shape.size = size
	c.position.y = size.y / 2


func use(_main: Node) -> void:
	Scrap.it.open_box(self)
