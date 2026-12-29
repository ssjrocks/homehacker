class_name LongBench
extends Furniture
## A second bench for electronics, as long as the one in the garage: with blank protoboards, a mat and a lamp. The drawers hold
## the same parts as everywhere, so it is as good a place to solder as the first one.

const LONG := 2.6
const DEEP := 0.75
const TOP := 0.92
const PILES := Vector3(0.32, TOP, 0.02)  ## the middle of the piles of blank boards, see Blanks
const LAMP := Vector3(-1.08, TOP, -0.2)

var _blanks: Array[Usable] = []


func _init() -> void:
	super("bench_long")


func _ready() -> void:
	super()
	_blanks = Blanks.lay(self, get_parent(), PILES)
	for b in _blanks:
		b.set_meta("moves", true)
	_bulb = find_child("bulb", true, false)
	_light = SpotLight3D.new()
	_light.spot_angle = 60.0
	_light.spot_range = 2.6
	_light.light_energy = 0.9
	_light.light_color = Color(1.0, 0.88, 0.7)
	_light.shadow_enabled = true
	_light.shadow_bias = 0.02
	_light.transform = Transform3D(Basis(), _bulb.position).looking_at(Vector3(-0.2, TOP, 0.12))
	add_child(_light)
	shine(false)


func use_hint() -> String:
	return "switch the lamp %s" % ("off" if lit else "on")


func use(_main: Node) -> void:
	shine(not lit)
	Sounds.play("click", global_position)


func shine(on: bool) -> void:
	lit = on
	_light.visible = on
	_bulb.material_override = MeshKit.mat(Color(1.0, 0.92, 0.75), 0.3, 0.0, 5.0) if on else MeshKit.mat(Color(0.8, 0.8, 0.76), 0.3)


func pick_up() -> void:
	super()
	for b in _blanks:
		b.collision_layer = 0


func put_down(at: Vector3, yaw: float) -> void:
	super(at, yaw)
	for b in _blanks:
		b.collision_layer = 3


static func model_of(n: Node3D) -> Array:
	var top := Furniture._wood({"plank": 0.19, "gloss": 0.4, "light_tone": Color(0.72, 0.55, 0.36), "dark_tone": Color(0.52, 0.36, 0.21)})
	var frame := MeshKit.mat(Color(0.86, 0.86, 0.83), 0.5)
	var front := MeshKit.mat(Color(0.16, 0.34, 0.33), 0.45)
	var steel := MeshKit.mat(Color(0.72, 0.73, 0.75), 0.3, 0.9)
	MeshKit.box(n, Vector3(LONG, 0.045, DEEP), top, Vector3(0, TOP - 0.0225, 0))
	MeshKit.box(n, Vector3(LONG, 0.12, 0.018), top, Vector3(0, TOP + 0.06, -DEEP / 2 + 0.009))
	# A chest of drawers on each side, and room for the knees between them.
	var out := [[Vector3(LONG, 0.045, DEEP), Vector3(0, TOP - 0.0225, 0)], [Vector3(LONG, 0.12, 0.018), Vector3(0, TOP + 0.06, -DEEP / 2 + 0.009)]]
	var box := Vector3(0.6, TOP - 0.045, 0.66)
	for s in [-1, 1]:
		var at := Vector3(s * (LONG / 2 - 0.34), 0, -0.02)
		MeshKit.box(n, box - Vector3(0, 0.06, 0), frame, at + Vector3(0, box.y / 2 + 0.03, 0))
		MeshKit.box(n, Vector3(box.x - 0.06, 0.06, box.z - 0.08), MeshKit.mat(Color(0.12, 0.12, 0.13), 0.8), at + Vector3(0, 0.03, 0))
		out.append([box, at + Vector3(0, box.y / 2, 0)])
		var y := 0.075
		for h in [0.26, 0.19, 0.14, 0.09, 0.09]:
			MeshKit.box(n, Vector3(box.x - 0.02, h - 0.008, 0.016), front, at + Vector3(0, y + h / 2, box.z / 2 + 0.006))
			MeshKit.cyl(n, 0.005, 0.2, steel, at + Vector3(0, y + h - 0.035, box.z / 2 + 0.03), Vector3(0, 0, 90))
			for x in [-0.09, 0.09]:
				MeshKit.box(n, Vector3(0.008, 0.008, 0.022), steel, at + Vector3(x, y + h - 0.035, box.z / 2 + 0.02))
			y += h + 0.004
	MeshKit.box(n, Vector3(LONG - 1.3, 0.3, 0.016), frame, Vector3(0, TOP - 0.2, -DEEP / 2 + 0.05))
	# On top: the mat, the blank boards, a strip of sockets, and small drawers.
	MeshKit.slab(n, Vector3(0.62, 0.003, 0.42), 0.015, MeshKit.mat(Color(0.07, 0.24, 0.36), 0.75), Vector3(-0.2, TOP, 0.12))
	Blanks.look(n, PILES)
	MeshKit.box(n, Vector3(0.42, 0.055, 0.045), MeshKit.mat(Color(0.9, 0.9, 0.88), 0.45), Vector3(-0.35, TOP + 0.0275, -0.33))
	for i in 5:
		MeshKit.cyl(n, 0.018, 0.004, MeshKit.mat(Color(0.1, 0.1, 0.11), 0.5), Vector3(-0.51 + i * 0.08, TOP + 0.0275, -0.307), Vector3(90, 0, 0))
	var cab := Vector3(0.45, TOP, -0.27)
	MeshKit.box(n, Vector3(0.5, 0.2, 0.15), MeshKit.mat(Color(0.12, 0.14, 0.17), 0.5), cab + Vector3(0, 0.1, 0))
	for i in 18:
		var p := cab + Vector3(-0.2 + (i % 6) * 0.08, 0.04 + (i / 6) * 0.06, 0.076)
		MeshKit.box(n, Vector3(0.074, 0.053, 0.008), MeshKit.mat(Color(0.75, 0.85, 0.92, 0.55), 0.15), p)
		MeshKit.box(n, Vector3(0.022, 0.012, 0.008), MeshKit.mat(Color(0.92, 0.92, 0.9), 0.4), p + Vector3(0, -0.008, 0.007))
	out.append([Vector3(0.5, 0.2, 0.15), cab + Vector3(0, 0.1, 0)])
	# The lamp on its arm.
	var dark := MeshKit.mat(Color(0.1, 0.1, 0.11), 0.4, 0.3)
	MeshKit.cyl(n, 0.07, 0.018, dark, LAMP + Vector3(0, 0.009, 0))
	var elbow := LAMP + Vector3(0.1, 0.38, -0.05)
	var head := LAMP + Vector3(0.5, 0.5, 0.12)
	Furniture._rod(n, LAMP, elbow, 0.006, steel)
	Furniture._rod(n, elbow, head, 0.006, steel)
	MeshKit.ball(n, 0.012, dark, elbow)
	MeshKit.cyl(n, 0.062, 0.09, dark, head, Vector3(0, 0, -10), 0.026)
	MeshKit.ball(n, 0.024, frame, head + Vector3(0.006, -0.04, 0)).name = "bulb"
	return out
