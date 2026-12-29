class_name LoopParts
## A loop for marbles: down a ramp, once round standing up, and out beside where it came in. In the way of
## RunParts, in millimetres. A marble needs 2.8 times the ring's radius, or it falls off at the top: a rolling ball
## keeps a third of its energy in its spin. The ramp has twice that, for it loses a good part of it on the way.

const HIGH := 170.0  ## the start of the ramp above the bottom of the ring
const RING := 34.0  ## from its middle to the bars
const FOOT := 60.0  ## the bend at the foot of the ramp
const EDGE := 50.0  ## and the one at its top: over a sharp edge marbles jump, and land without their spin
const STEEP := 40.0  ## degrees. Any steeper, and they slip
const ROOM := 2.0  ## how much further out the outer bars of the ring are than elsewhere: a marble that rubs on them is slow at the top
const ASIDE := 30.0  ## the way out is so far beside the way in
const PARTS := 12  ## that the ring is bent from
const LEGS := 40.0  ## the bottom of the ring above the ground
const START := Vector3(0, HIGH + 1, 262)
const END := Vector3(ASIDE, -5, -60)  ## not uphill, or the slow ones stay in the ring


## How far aside the ring is after `a` degrees: hardly at all at first and at last, for a push from the side brakes a marble.
static func _aside(a: float) -> float:
	return ASIDE * (deg_to_rad(a) - sin(deg_to_rad(a))) / TAU


static func pieces() -> Dictionary:
	return {"loop": _loop()}


## Bars bent round an axis along x, from the angle `a` to `b` in degrees, where 0 is the bottom and the marble goes on
## towards -z. They get from x to x + `aside` on the way.
static func _round(big: float, a: float, b: float, x: float, aside: float) -> Array:
	return [-RunParts.GAUGE, RunParts.GAUGE, -RunParts.GUARD.x, RunParts.GUARD.x].map(func(off):
		var outer := absf(off) > RunParts.GAUGE
		var r: float = big - (RunParts.GUARD.y if outer else 0.0)
		return {"form": "arc", "at": Vector3(x + off + (ROOM * signf(off) if outer else 0.0), RunParts.UP + big, 0) * RunParts.MM, "up": Vector3.RIGHT, "from": Vector3(0, -r, 0).rotated(Vector3.RIGHT, deg_to_rad(a)) * RunParts.MM,
			"angle": deg_to_rad(b - a), "rise": aside * RunParts.MM, "r": RunParts.BAR * RunParts.MM})


static func _loop() -> Dictionary:
	var rails := _round(FOOT, -STEEP, 0, 0, 0)
	for k in PARTS:
		var a := 360.0 / PARTS * k
		rails += _round(RING, a, a + 360.0 / PARTS, _aside(a), _aside(a + 360.0 / PARTS) - _aside(a))
	# The straight part of the ramp, with its outer bars square to it, and the edge above.
	var t := deg_to_rad(STEEP)
	var off := Vector3(0, cos(t), -sin(t))  # away from the bars, to the side of the marble
	var low := Vector3(0, RunParts.UP + FOOT, 0) - off * FOOT
	var high := low + Vector3(0, sin(t), cos(t)) * (HIGH - (1 - cos(t)) * (FOOT + EDGE)) / sin(t)
	var middle := high - off * EDGE
	for x in [-RunParts.GAUGE, RunParts.GAUGE, -RunParts.GUARD.x, RunParts.GUARD.x]:
		var more := RunParts.GUARD.y if absf(x) > RunParts.GAUGE else 0.0
		var by := Vector3(x, 0, 0) + off * more
		rails.append(RunParts.bar(low + by, high + by))
		rails.append({"form": "arc", "at": (middle + Vector3(x, 0, 0)) * RunParts.MM, "up": Vector3.LEFT, "from": Vector3(0, EDGE + more, 0) * RunParts.MM,
			"angle": t, "rise": 0.0, "r": RunParts.BAR * RunParts.MM})
	rails += RunParts._bars(START, Vector3(0, HIGH, middle.z)) + RunParts._bars(Vector3(ASIDE, 0, 0), END)
	var bones := []
	for leg in [[0.0, START.y - 3.5, 235.0], [ASIDE, -5.0, -25.0]]:
		bones.append(RunParts.block(Vector3(leg[0], 1.5 - LEGS, leg[2]), Vector3(30, 3, 30)))
		bones.append(RunParts.block(Vector3(leg[0], (leg[1] - LEGS) / 2, leg[2]), Vector3(8, leg[1] + LEGS, 8)))
	bones.append(RunParts.block(Vector3(ASIDE / 2, -3 - LEGS / 2 + 1.5, 0), Vector3(8, LEGS - 3, 8)))
	bones.append(RunParts.block(Vector3(ASIDE / 2, 2, 0), Vector3(ASIDE + 20, 3, 8)))
	bones.append(RunParts.block(Vector3(ASIDE / 2, 1.5 - LEGS, 105), Vector3(8, 3, 260)))
	for k in 9:  # what holds the bars of the ring together
		var a := deg_to_rad(40.0 * k + 20.0)
		var turn := Basis(Vector3.RIGHT, a)
		bones.append(RunParts.block(Vector3(_aside(rad_to_deg(a)), RunParts.UP + RING, 0) + turn * Vector3(0, -RING - 2.5, 0), Vector3(24, 2, 4), turn))
	var i := RunParts._of("Loop, with its ramp", 11.0, 0.115, rails + bones, [RunParts.foot(START + Vector3(0, 0, -5), Vector3.BACK), RunParts.foot(END + Vector3(0, 0, 5), Vector3.FORWARD)],
		[RunParts.block(Vector3(ASIDE / 2, RunParts.UP + RING, 0), Vector3(ASIDE + 24, 2 * RING + 8, 2 * RING + 8)), RunParts.block(Vector3(0, 60, 95), Vector3(24, 90, 100)), RunParts.block(Vector3(0, 135, 200), Vector3(24, 85, 105)),
			RunParts.block(Vector3(ASIDE / 2, 1.5 - LEGS, 105), Vector3(8, 3, 260))],
		"Down a steep ramp and once round, standing up. It wants its marbles 21 cm above the ground, and lets them out fast and low, beside where they came in. It stands on its own legs. Leave gaps between them.")
	var holes: Array = i.holes
	for leg in [Vector3(0, 0, 235), Vector3(ASIDE, 0, -25)]:
		for x in [-10, 10]:
			for z in [-10, 10]:
				holes.append(Framing._hole(leg + Vector3(x, -LEGS, z), Vector3.DOWN, 3))
	return i
