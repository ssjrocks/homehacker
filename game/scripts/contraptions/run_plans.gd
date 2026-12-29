class_name RunPlans
## Ready-made contraptions, and the two helpers that lay them out: rails that follow each other, and posts below
## them. Millimetres and degrees. In the way of ReadyMade: [kind, place, turn, more].

## Where a marble comes into a piece and where it leaves it, and which way it goes then. It comes in towards -z.
const WAYS := {
	"rail_100": [Vector3(0, 5, 50), Vector3(0, -5, -50), Vector3.FORWARD],
	"rail_200": [Vector3(0, 5, 100), Vector3(0, -5, -100), Vector3.FORWARD],
	"funnel": [Vector3(0, 5, 50), Vector3(0, -5, -70), Vector3.FORWARD],
	"bend_l": [Vector3(0, 5, 0), Vector3(-55, -5, -55), Vector3.LEFT],
	"bend_r": [Vector3(0, 5, 0), Vector3(55, -5, -55), Vector3.RIGHT],
	"turn_l": [Vector3(0, 5, 0), Vector3(-60, -5, 0), Vector3.BACK],
	"turn_r": [Vector3(0, 5, 0), Vector3(60, -5, 0), Vector3.BACK],
}


## Rails and bends that follow each other. The first one starts at `at`, looking along -z turned by `yaw`.
static func chain(kinds: Array, at: Vector3, yaw := 0.0) -> Array:
	var out := []
	for k in kinds:
		var w: Array = WAYS[k]
		var b := Basis(Vector3.UP, deg_to_rad(yaw))
		var place: Vector3 = at - b * w[0]
		out.append([k, place, Vector3(0, yaw, 0), {}])
		at = place + b * w[1]
		yaw += rad_to_deg(atan2(-w[2].x, -w[2].z))
	return out


## A post that stands at height 0 beside a piece of a chain: at its start or at its end, left (-1) or right (1) of
## the marble's way.
static func post(kind: String, piece: Array, end: int, side: int) -> Array:
	var b := Basis(Vector3.UP, deg_to_rad(piece[2].y))
	var way: Vector3 = b * (WAYS[piece[0]][2] if end else Vector3.FORWARD)
	var at: Vector3 = piece[1] + b * WAYS[piece[0]][end] + way * (-5 if end else 5) + way.cross(Vector3.UP) * side * 20
	return [kind, Vector3(at.x, 0, at.z), Vector3.ZERO, {}]
