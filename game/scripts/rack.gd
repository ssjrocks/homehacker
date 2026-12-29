class_name Rack
extends Furniture
## A rack for what is finished: four rockets stand on the left, ten boards lean on the right, tilted so that one sees them.
## Whatever is in it is still an ordinary rocket or board: E takes it out, and displays go on showing.

const WIDE := 1.9
const DEEP := 0.44
const HIGH := 1.9
const SIDE := 0.0  ## x of the wall between the two halves
const FLOOR := 0.14
const ROWS := [0.5, 0.79, 1.08, 1.37, 1.66]  ## heights of the shelves for boards
const TILT := 0.62  ## radians


func _init() -> void:
	super("rack")


## Free places for this thing, as transforms of what is put there; the origin of a board or a rocket is at its foot.
func places(what: Carryable) -> Array[Transform3D]:
	var out: Array[Transform3D] = []
	if what is RocketNode:
		for i in 4:
			out.append(global_transform * Transform3D(Basis(), Vector3(-0.83 + i * 0.225, FLOOR + what.stand, 0.09 if i % 2 else -0.07)))
	elif what is ProtoBoard:
		for y in ROWS:
			for x in [0.255, 0.68]:
				out.append(global_transform * Transform3D(Basis(Vector3.RIGHT, TILT), Vector3(x, y + 0.045, 0.0)))
	var near := 0.12 if what is RocketNode else 0.16
	var there := get_tree().get_nodes_in_group("carryable").filter(func(c): return c != what and c != self and c.collision_layer and not c is Furniture)
	return out.filter(func(p): return there.all(func(c): return c.global_position.distance_to(p.origin) > near))


## Puts it where the player looks, or as close to that as there is room. False when it isn't for this rack.
func take(what: Carryable, looked: Vector3, player: Player) -> bool:
	var free := places(what)
	if free.is_empty():
		return false
	free.sort_custom(func(a, b): return a.origin.distance_to(looked) < b.origin.distance_to(looked))
	player.held = null
	what.put_down(free[0].origin - Vector3(0, what.stand, 0), global_rotation.y)
	if what is ProtoBoard:
		what.global_transform = free[0]
	Sounds.play("tap", what.global_position, -10.0, 1.2)
	return true


static func model_of(n: Node3D) -> Array:
	var wood := Furniture._wood(Furniture.PINE)
	var up := Furniture._wood(Furniture.PINE, false)
	var felt := MeshKit.mat(Color(0.14, 0.16, 0.18), 0.95)
	var out := []
	var plank := func(size: Vector3, at: Vector3, m: Material) -> void:
		MeshKit.box(n, size, m, at)
		out.append([size, at])
	for x in [-WIDE / 2 + 0.0125, SIDE, WIDE / 2 - 0.0125]:
		plank.call(Vector3(0.025, HIGH, DEEP), Vector3(x, HIGH / 2, 0), up)
	plank.call(Vector3(WIDE - 0.05, 0.022, DEEP), Vector3(0, FLOOR - 0.011, 0), wood)
	plank.call(Vector3(WIDE / 2 - 0.02, 0.022, DEEP), Vector3(WIDE / 4, HIGH - 0.011, 0), wood)
	plank.call(Vector3(WIDE - 0.05, HIGH - FLOOR, 0.012), Vector3(0, (HIGH + FLOOR) / 2, -DEEP / 2 + 0.006), up)
	MeshKit.box(n, Vector3(WIDE - 0.05, FLOOR - 0.022, 0.018), wood, Vector3(0, (FLOOR - 0.022) / 2, DEEP / 2 - 0.03))
	# For the rockets: felt with a ring for each, and a rail that holds them at the back.
	MeshKit.box(n, Vector3(WIDE / 2 - 0.03, 0.002, DEEP - 0.03), felt, Vector3(-WIDE / 4, FLOOR + 0.001, 0))
	for i in 4:
		var ring := TorusMesh.new()
		ring.inner_radius = 0.058
		ring.outer_radius = 0.064
		MeshKit.add(n, ring, MeshKit.mat(Color(0.95, 0.5, 0.08), 0.5), Vector3(-0.83 + i * 0.225, FLOOR + 0.002, 0.09 if i % 2 else -0.07))
	MeshKit.box(n, Vector3(WIDE / 2 - 0.03, 0.05, 0.02), wood, Vector3(-WIDE / 4, 1.5, -DEEP / 2 + 0.02))
	MeshKit.label(n, "FLOWN", Vector3(-0.72, 1.72, -DEEP / 2 + 0.014), 60.0, Color(0.32, 0.2, 0.1), Vector3.ZERO)
	MeshKit.label(n, "NOT YET", Vector3(-0.27, 1.72, -DEEP / 2 + 0.014), 60.0, Color(0.32, 0.2, 0.1), Vector3.ZERO)
	# For the boards: tilted shelves with an edge in front.
	for y in ROWS:
		var shelf := MeshKit.box(n, Vector3(WIDE / 2 - 0.03, 0.014, 0.2), wood)
		shelf.transform = Transform3D(Basis(Vector3.RIGHT, TILT), Vector3(WIDE / 4, y + 0.03, 0.0)) * shelf.transform
		var lip := MeshKit.box(n, Vector3(WIDE / 2 - 0.03, 0.03, 0.012), up)
		lip.transform = Transform3D(Basis(Vector3.RIGHT, TILT), Vector3(WIDE / 4, y + 0.03, 0.0)) * Transform3D(Basis(), Vector3(0, 0.008, 0.1)) * lip.transform
		out.append([Vector3(WIDE / 2 - 0.03, 0.02, 0.17), Vector3(WIDE / 4, y + 0.01, 0.0)])
	return out
