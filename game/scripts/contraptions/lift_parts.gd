class_name LiftParts
## What a board needs to run a marble run by itself: a lift with a belt, a gate that lets through one marble at a
## time, points that send it left or right, and two sensors that sit on rails. In the way of RunParts, in millimetres.

const MM := 0.001
const ROLLER := 12.0  ## the belt round its roller
const HIGH := 9.0  ## the bars across it
const LONG := 110.0  ## from the middle of the belt to each roller
const FOOT := Vector3(0, 22.6, 40)  ## the lower roller
const ALONG := Vector3(0, 0.866025, -0.5)
const OFF := Vector3(0, 0.5, 0.866025)  ## the side on which marbles ride
const BARS := 10
const HANG := 36.6  ## the middle of a gate's axle
const HOLD := -36.0  ## where a gate holds a marble
const SWING := 24.0  ## degrees that points and gates go to either side, with a servo at 50 and 130
const WHITE := Color(0.92, 0.92, 0.9)


static func pieces() -> Dictionary:
	return {"lift": _lift(), "gate": _gate(), "points": _points()}


## Sensors belong to the board, and have a body that is screwed under the block of a rail.
static func bodies() -> Dictionary:
	var under := []
	for x in [-10, 0, 10]:
		under.append(Framing._hole(Vector3(x, 0, 0), Vector3.UP, 4))
	var slot := [RunParts.block(Vector3(0, -2, 0), Vector3(42, 4, 9)), RunParts.block(Vector3(-19, 9, 0), Vector3(4, 18, 9)), RunParts.block(Vector3(19, 9, 0), Vector3(4, 18, 9))]
	var eye := [RunParts.block(Vector3(-4, -2, 0), Vector3(34, 4, 9)), RunParts.block(Vector3(-19, 8, 4), Vector3(3, 24, 18))]
	return {
		"slot": {"part": true, "size": Vector3(42, 22, 9) * MM, "middle": Vector3(0, 7, 0) * MM, "holes": under, "rails": slot, "boxes": _boxes(slot),
			"beam": [Vector3(-17, 15.9, 0) * MM, Vector3(17, 15.9, 0) * MM]},
		"tcs34725": {"part": true, "size": Vector3(34, 24, 18) * MM, "middle": Vector3(-4, 8, 4) * MM, "holes": under, "rails": eye, "boxes": _boxes(eye),
			"eye": [Vector3(-16.5, 16.5, 9) * MM, Vector3.RIGHT]},
	}


static func info() -> Dictionary:
	return {
		"slot": {
			"name": "Light barrier", "size": Vector2(3, 1), "mass": 0.006,
			"about": "A beam of infrared light from one arm to the other. OUT is HIGH while something is in between. It fits under the block of a rail, so that marbles roll through it. 3.3 or 5 V.",
			"pins": [["VCC", 0, 0], ["GND", 1, 0], ["OUT", 2, 0]],
		},
		"tcs34725": {
			"name": "Colour sensor TCS34725", "size": Vector2(4, 1), "mass": 0.004,
			"about": "Lights up what is close in front of it, and says how much red, green and blue comes back. It fits under the block of a rail and sees the marbles that roll by there. I2C address 0x29. 3.3 or 5 V.",
			"pins": [["VCC", 0, 0], ["GND", 1, 0], ["SDA", 2, 0], ["SCL", 3, 0]],
		},
	}


static func _boxes(list: Array) -> Array:
	return list.map(func(b): return AABB(b.at - b.size / 2, b.size))


# ---- the lift

static func _lift() -> Dictionary:
	var middle := FOOT + ALONG * LONG
	var head := FOOT + ALONG * LONG * 2
	var turn := Basis(Vector3.RIGHT, Vector3(0, ALONG.y, ALONG.z), Vector3(0, OFF.y, OFF.z))  # y along the belt, z off it
	turn = turn.orthonormalized()
	# The marbles wait so high up at the belt that a bar lies level when it comes up below one. Any lower, and it
	# throws them back.
	var line := [Vector3(0, 20, 140), Vector3(0, 17, 55)]
	var rails := RunParts._bars(line[0], line[1])
	var out := [Vector3(0, 200.5 - RunParts.UP, -90), Vector3(0, 180, -145)]
	rails += RunParts._bars(out[0], out[1])
	var rough := []
	for s in [-1, 1]:
		rails.append(RunParts.block(middle + Vector3(s * 12, 0, 0), Vector3(2, 2 * LONG + 24, 44), turn))
		var skid := RunParts.block(Vector3(s * 19, 4, -2.5), Vector3(12, 8, 285))
		var leg := RunParts.block(Vector3(s * 14, 89, -140), Vector3(4, 170, 6))
		var ear := RunParts.block(Vector3(s * 23, FOOT.y + 15.5, FOOT.z + 20), Vector3(20, 3, 34))
		rails += [skid, leg, ear, RunParts.block(Vector3(s * 14, 11.5, 135), Vector3(4, 7, 8))]
		rough += [skid, leg, ear]
	for k in 6:  # the belt itself, in steps
		var at := FOOT + ALONG * LONG * 2 * k / 5.0
		rough.append(RunParts.block(at, Vector3(26, 44, 42)))
	rails.append({"form": "belt", "at": middle * MM, "along": ALONG, "up": OFF, "long": LONG * MM, "wide": 10.0 * MM, "r": ROLLER * MM, "cleats": BARS, "high": HIGH * MM})
	rough += [RunParts.block(Vector3(0, 26, 100), Vector3(24, 13, 80)), RunParts.block(Vector3(0, 197, -117), Vector3(24, 24, 54))]
	var i := RunParts._of("Marble lift", 18.0, 0.140, rails, [RunParts.foot(line[0] + Vector3(0, 0, -5), Vector3.BACK), RunParts.foot(out[1] + Vector3(0, 0, 5), Vector3.FORWARD)], rough,
		"A belt with bars across it that carries marbles up by 17 cm, one after the other. It wants a gear motor on its lower axle, on either side, and a rail or a funnel that brings the marbles.")
	var holes: Array = i.holes
	for s in [-1, 1]:
		for z in [-120, -60, 0, 60, 120]:
			holes.append(Framing._hole(Vector3(s * 20, 0, z), Vector3.DOWN, 4))
		for z in [10, 30]:
			holes.append(Framing._hole(Vector3(s * 26, FOOT.y + 14, FOOT.z + z), Vector3.DOWN, 3))
		holes.append({"at": (FOOT + Vector3(s * 14, 0, 0)) * MM, "out": Vector3(s, 0, 0), "wide": Framing.AXLE, "deep": 0.0, "bore": true})
	return i.merged({"holes": holes, "belt": {"inertia": 1.2e-5}, "model": _lift_look.bind(i.rails, turn)}, true)


static func _lift_look(rails: Array, turn: Basis) -> Node3D:
	var clear := MeshKit.mat(Color(0.75, 0.86, 0.95, 0.28), 0.1)
	clear.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var walls := rails.filter(func(r): return r.form == "box" and r.size.y > 0.2 and r.size.z > 0.03)
	var n := RunParts._look(rails.filter(func(r): return not r in walls and r.form != "belt"))
	for w in walls:
		var b := MeshKit.box(n, w.size, clear, w.at)
		b.basis = w.turn
	var black := MeshKit.mat(Color(0.07, 0.07, 0.08), 0.8)
	var grey := MeshKit.mat(Color(0.6, 0.61, 0.63), 0.4)
	for k in 2:
		var at := (FOOT + ALONG * LONG * 2 * k) * MM
		MeshKit.cyl(n, ROLLER * MM, 20 * MM, black, at, Vector3(0, 0, 90), -1, 28)
		MeshKit.cyl(n, 2.5 * MM, 32 * MM, grey, at, Vector3(0, 0, 90))
	for s in [-1, 1]:
		var b := MeshKit.box(n, Vector3(20, 2 * LONG, 1.2) * MM, black, (FOOT + ALONG * LONG + OFF * (ROLLER - 0.6) * s) * MM)
		b.basis = turn
	for k in BARS:
		var c := Node3D.new()
		c.name = "bar%d" % k
		n.add_child(c)
		for x in [[-8.0, 2.0], [0.0, 6.0], [8.0, 2.0]]:  # the rails go through between them
			MeshKit.box(c, Vector3(x[1], HIGH, 2) * MM, MeshKit.mat(Color(0.95, 0.72, 0.06), 0.45), Vector3(x[0], 0, 0) * MM)
	pose_belt(n, 0.0)
	return n


## Puts the bars where they are when the belt has run by `far` millimetres. The same sum as in marbles.rs.
static func pose_belt(n: Node3D, far: float) -> void:
	var bend := PI * ROLLER
	var all := 4 * LONG + 2 * bend
	for k in BARS:
		var s := fposmod(far + all * k / BARS, all)
		var foot := 0.0
		var a := 0.0  # which way it points: 0 is off the belt on the side of the marbles
		if s < 2 * LONG:
			foot = s - LONG
		elif s < 2 * LONG + bend:
			foot = LONG
			a = (s - 2 * LONG) / ROLLER
		elif s < 4 * LONG + bend:
			foot = 3 * LONG + bend - s
			a = PI
		else:
			foot = -LONG
			a = PI + (s - 4 * LONG - bend) / ROLLER
		var way := OFF * cos(a) + ALONG * sin(a)
		var bar := n.get_node("bar%d" % k) as Node3D
		bar.transform = Transform3D(Basis(Vector3.RIGHT, way, Vector3.RIGHT.cross(way)), (FOOT + ALONG * (LONG + foot) + way * (ROLLER + HIGH / 2)) * MM)


# ---- the gate and the points

## Two fingers on one axle above the rail. One is always down: the front one stops the marble, and when the servo
## goes over to the other side it lets it go, while the other finger holds back the next one.
static func _gate() -> Dictionary:
	var a := Vector3(0, 5, 50)
	var b := Vector3(0, -5, -50)
	var up := RunParts.UP + (HOLD / 100.0 * 10.0) + 8.1
	var axle := Vector3(0, up + 22, HOLD)
	var hang := []
	for z in [-47, -19]:
		hang.append(RunParts.block(Vector3(0, axle.y + 5, z), Vector3(30, 3, 3)))
		hang.append(RunParts.block(Vector3(0, axle.y + 1, z), Vector3(5, 8, 3)))
		for s in [-1, 1]:
			hang.append(RunParts.block(Vector3(s * 16.5, (axle.y + 6) / 2 - 2, z), Vector3(3, axle.y + 12, 3)))
	for s in [-1, 1]:
		hang.append(RunParts.block(Vector3(s * 16.5, -6.5, -34), Vector3(3, 3, 33)))
	var swings := []
	for f in [[-9.0, 1], [8.0, -1]]:
		var way := Basis(Vector3.BACK, deg_to_rad(SWING) * f[1])
		swings.append(RunParts.block(axle + Vector3(0, 0, f[0]) + way * Vector3(0, -10.75, 0), Vector3(5, 21.5, 2), way))
	var axle_ := RunParts.bar(axle + Vector3(0, 0, -15), axle + Vector3(0, 0, 19), 1.5)
	var i := RunParts._of("Gate, 100 mm", 5.0, 0.034, RunParts._bars(a, b) + hang, [RunParts.foot(a + Vector3(0, 0, -5), Vector3.BACK), RunParts.foot(b + Vector3(0, 0, 5), Vector3.FORWARD)],
		[RunParts.block(Vector3(0, RunParts.UP + 5, 0), Vector3(24, 13, 100)), RunParts.block(Vector3(0, axle.y, -34), Vector3(36, 14, 34))],
		"A rail with two fingers above it, moved by a servo. At 50 degrees it holds a marble. At 130 it lets it go and holds back the next one. So every turn there and back lets exactly one through.")
	return i.merged({"swings": swings, "half": RunParts._look.bind(swings + [axle_], "finger"), "turns": {"pivot": axle * MM, "axis": Vector3.BACK}, "horn": (axle + Vector3(0, 8, 19)) * MM}, true)


## A short rail that turns on its start, and two rails that it can lead to.
static func _points() -> Dictionary:
	var pivot := Vector3(0, 0, -12)
	var y := func(z: float) -> float: return 5.0 + z / 12.0
	var rails := RunParts._bars(Vector3(0, 5, 0), Vector3(0, y.call(-13), -13))
	var feet := [RunParts.foot(Vector3(0, 5, -5), Vector3.BACK)]
	var swings := RunParts._bars(Vector3(0, y.call(-13), -13), Vector3(0, y.call(-70), -70))
	for s in [-1, 1]:
		var way := Vector3(0, 0, -1).rotated(Vector3.UP, deg_to_rad(SWING) * -s)
		var from := pivot + way * 59.5
		from.y = y.call(-71)
		var mid := Vector3(s * 30, y.call(-97), -97)
		rails += RunParts._bars(from, mid) + RunParts._bars(mid, Vector3(s * 30, -5, -120))
		feet.append(RunParts.foot(Vector3(s * 30, -5, -115), Vector3.FORWARD))
	var base := [RunParts.block(Vector3(0, -7, -60), Vector3(8, 4, 116)), RunParts.block(Vector3(0, -7, -115), Vector3(70, 4, 10)), RunParts.block(Vector3(0, -2, -12), Vector3(8, 8, 8))]
	var i := RunParts._of("Points", 6.0, 0.048, rails + base, feet, base + [RunParts.block(Vector3(0, RunParts.UP + 5, -6), Vector3(24, 13, 12)), RunParts.block(Vector3(0, RunParts.UP + 5, -66), Vector3(84, 13, 106))],
		"A rail that a servo turns to one side or the other, like the points of a railway: at 50 degrees to the left, at 130 to the right.")
	return i.merged({"swings": swings, "half": RunParts._look.bind(swings, "finger"), "turns": {"pivot": pivot * MM, "axis": Vector3.DOWN}, "horn": Vector3(12, 3, -40) * MM}, true)


# ---- how the sensors look

static func body(n: Node3D, kind: String) -> void:
	var black := MeshKit.mat(Color(0.06, 0.06, 0.07), 0.5)
	if kind == "slot":
		for r in bodies().slot.rails:
			MeshKit.box(n, r.size, black, r.at)
		for s in [-1, 1]:
			MeshKit.cyl(n, 2.2 * MM, 0.6 * MM, MeshKit.mat(Color(0.35, 0.05, 0.4), 0.1), Vector3(s * 16.9, 15.9, 0) * MM, Vector3(0, 0, 90))
		Parts._led_smd(n, "power", Vector3(19, 18.2, 0) * MM, Color(0.2, 1.0, 0.3))
		return
	for r in bodies().tcs34725.rails.slice(0, 1):
		MeshKit.box(n, r.size, black, r.at)
	MeshKit.box(n, Vector3(3, 6, 9) * MM, black, Vector3(-19, -1, 0) * MM)
	MeshKit.box(n, Vector3(1.6, 20, 18) * MM, MeshKit.mat(Color(0.04, 0.10, 0.28), 0.45), Vector3(-19, 11, 4) * MM)
	MeshKit.box(n, Vector3(0.8, 2.4, 2) * MM, MeshKit.mat(Color(0.1, 0.1, 0.12), 0.2), Vector3(-17.8, 16.5, 9) * MM)
	Parts._led_smd(n, "power", Vector3(-17.9, 16.5, 4) * MM, Color(1, 1, 1))


static func build(n: Node3D, kind: String) -> void:
	var pins: int = Parts.INFO[kind].pins.size()
	Parts._header(n, pins, 0)
	MeshKit.box(n, Vector3(pins * 2.54, 9, 2.6) * MM, MeshKit.mat(Color(0.1, 0.1, 0.11), 0.5), Vector3((pins - 1) / 2.0 * Parts.P, 5 * MM, 0))


static func words(d: Dictionary, l: Dictionary) -> String:
	if not l.powered:
		return "No power"
	if d.kind == "slot":
		return "Something is in between: OUT is HIGH" if l.level > 0.5 else "The beam gets through: OUT is LOW"
	return "Its lamp is on. It sees what is a few centimetres in front of it"
