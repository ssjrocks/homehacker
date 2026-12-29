class_name Sheds
extends Addon
## What goes with the player's sheds (shed.gd) and isn't theirs alone: which doors were open, and packing one up again.
## Where they stand is saved with the furniture.


func key() -> String:
	return "sheds"


func all() -> Array:
	return main.furniture.filter(func(f): return f is Shed)


func to_save() -> Variant:
	return {"open": all().map(func(s): return s.open)}


func from_save(d: Variant) -> void:
	var open: Array = d.get("open", [])
	for i in mini(open.size(), all().size()):
		if open[i] and not all()[i].open:
			all()[i].swing()


## A shed in the hands goes back into its flat pack with F.
func interact(held: Carryable, _at: Node3D) -> bool:
	if not held is Shed:
		return false
	main.player.held = null
	main.furniture.erase(held)
	held.queue_free()
	var p: Parcel = main.add_parcel({"shed": 1}, false)
	p.global_transform = main.player.cam.global_transform * Transform3D(Basis(), p.hold_offset)
	main.player.pick_up(p)
	Sounds.play("rip", p.global_position)
	main.toast("Packed up. The parcel keeps until you need it.")
	return true


func prompt(held: Carryable, _at: Node3D, text: String) -> String:
	return text + "      F  pack it up" if held is Shed else text
