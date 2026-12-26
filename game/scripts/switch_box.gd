class_name SwitchBox
## What the switch boxes on the boards in a place say, for anything there that runs on mains current.

const FAN := 1
const HEAT := 2
const PUMP := 4


## [the board, its three switches as bits]. Several boxes add up, and the board is the last of them.
static func in_room(boards: Array, inside: Callable) -> Array:
	var got := [null, 0]
	for b: ProtoBoard in boards:
		if inside.call(b.global_position):
			for d in b.parts:
				if d.kind == "switchbox" and b.looks.get(d.id, {}).get("powered", false):
					got = [b, got[1] | int(b.looks[d.id].level)]
	return got


## A cord that hangs a little between two places.
static func cord(parent: Node3D, a: Vector3, b: Vector3, color: Color) -> void:
	var line := PackedVector3Array()
	for i in 13:
		var t := i / 12.0
		var up := sin(t * PI)
		line.append(a.lerp(b, t) + Vector3(0, up * (0.05 - 0.09 * a.distance_to(b)), 0.02 * up))
	MeshKit.add(parent, MeshKit.tube(line, 0.0028, 6), MeshKit.mat(color, 0.6))
