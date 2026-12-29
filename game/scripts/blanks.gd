class_name Blanks
## The piles of blank protoboards on the bench in the garage, and on the long bench from the shop.

const PILES := [["half", Vector3(0.52, 0, 0.12), 0.08], ["mini", Vector3(0.53, 0, 0.21), 0.06], ["full", Vector3(0.71, 0, 0.13), 0.08]]


## Lays them out around `at`, which is the middle of a bench's top. Gives what the player can press.
static func lay(parent: Node3D, main: Node, at: Vector3) -> Array[Usable]:
	var out: Array[Usable] = []
	for pile in PILES:
		var which: String = pile[0]
		var here: Vector3 = at + pile[1]
		var s: Dictionary = ProtoBoard.SIZES[which]
		var u := Usable.make(parent, "blank %ss" % s.name, "take one", Vector3(flat(which).x + 0.01, 0.03, pile[2]), here, func(): pass)
		u.action = take.bind(main, which, u)
		out.append(u)
	return out


## What one sees of them.
static func look(parent: Node3D, at: Vector3) -> void:
	for pile in PILES:
		for i in 5:
			MeshKit.slab(parent, flat(pile[0]), 0.002, MeshKit.mat(Color(0.03, 0.2, 0.14), 0.45), at + pile[1] + Vector3(0, i * 0.0022, 0)).rotation.y = i * 0.04


static func flat(which: String) -> Vector3:
	var s: Dictionary = ProtoBoard.SIZES[which]
	return Vector3(s.cols * 0.00254 + 0.008, 0.0016, (18 if s.rails else 12) * 0.00254 + 0.006)


static func take(main: Node, which: String, from: Node3D) -> void:
	if main.player.held is ProtoBoard:
		main._put_back(main.player.held)
	elif main.player.held:
		main.toast("Your hands are full.")
	else:
		var b: ProtoBoard = main.add_board(which)
		b.global_position = from.global_position
		main.player.pick_up(b)
