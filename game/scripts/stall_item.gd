class_name StallItem
extends Carryable
## Something for sale on the flea market: an old appliance, a piece of a computer or a screen. It is
## the player's once it is paid for. `thing` has one of "gadget" (its state), "item" (as in the crate
## of used parts) or "goods" (something of the Parts Bin's).

var thing: Dictionary
var number := 0  ## which one of today's things
var price := 0.0
var firm := false  ## the seller has said their last word


func _init(what := {}) -> void:
	super()
	thing = what
	price = what.price
	title = what.name
	var n := Node3D.new()
	add_child(n)
	if thing.has("gadget"):
		GadgetLook.outer(n, thing.gadget.model)
	elif thing.has("goods"):
		Machines.build(n, thing.goods)
	else:
		GadgetLook.bit(n, thing.item, "", false)
	var box := Photo.bounds(n, Transform3D())
	n.position = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z)
	add_shape(box.size.max(Vector3.ONE * 0.05), Vector3(0, box.size.y / 2, 0))
	var card := Node3D.new()
	card.position = Vector3(0, 0.012, box.size.z / 2 + 0.03)
	card.rotation_degrees.x = 35  # leans, so that one can read it
	add_child(card)
	MeshKit.box(card, Vector3(0.085, 0.001, 0.045), MeshKit.mat(Color(0.96, 0.94, 0.85), 0.9), Vector3.ZERO)
	MeshKit.label(card, "$%d" % roundi(price), Vector3(0, 0.0012, 0), 34.0, Color(0.1, 0.1, 0.12))


func can_carry() -> bool:
	return false


func words() -> String:
	return "%s, %s:   F  buy it%s" % [title, Bank.dollars(price), "" if firm else "      E  haggle"]


## Asks for a better price, once. Returns what the seller says.
func haggle(rng: RandomNumberGenerator) -> String:
	if firm:
		return "\"I said %s, and that is that.\"" % Bank.dollars(price)
	firm = true
	if rng.randf() < 0.3:
		return "\"No, no. %s is what it costs.\"" % Bank.dollars(price)
	price = maxf(1.0, roundf(price * rng.randf_range(0.65, 0.9)))
	return "\"Oh, all right. %s, because it's you.\"" % Bank.dollars(price)
