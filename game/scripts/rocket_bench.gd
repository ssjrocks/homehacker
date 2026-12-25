class_name RocketBench
extends Furniture
## The workbench where rockets are built. One stands on its peg while it is worked on.

const PEG := Vector3(-0.34, 0.965, 0.02)  ## where the lowest nozzle goes

var cam := Camera3D.new()


func _init() -> void:
	super("bench_rocket")


func _ready() -> void:
	super()
	cam.fov = 40.0
	cam.cull_mask = Player.SELF_HIDDEN  # a tall rocket brings it to where the player stands
	add_child(cam)


func use_hint() -> String:
	return "build a rocket"


func use(main: Node) -> void:
	main.open_workshop(self)


func peg() -> Vector3:
	return to_global(PEG)


## The rocket on the peg, or null.
func rocket_on_it(all: Array) -> RocketNode:
	for r in all:
		if not r.held and not r.flying and r.global_position.distance_to(peg()) < 0.06:
			return r
	return null


## Backs off until a rocket this long fits into the picture between the two panels.
func look_at_rocket(long: float) -> void:
	var tall := maxf(long, 0.45) + 0.12
	var far := maxf(tall / 2.0 / tan(deg_to_rad(cam.fov / 2)), 1.0)
	cam.position = PEG + Vector3(far * 0.22, tall * 0.62, far * 0.97)
	cam.look_at(peg() + global_basis.y * (tall * 0.46))
	cam.make_current()


## Builds it standing on y = 0. Returns its solid boxes.
static func model_of(n: Node3D) -> Array:
	var wood := Furniture._wood(Furniture.PINE)
	var frame := Furniture._wood(Furniture.PINE, false)
	MeshKit.box(n, Vector3(1.4, 0.05, 0.66), wood, Vector3(0, 0.895, 0))
	for x in [-0.63, 0.63]:
		for z in [-0.26, 0.26]:
			MeshKit.box(n, Vector3(0.08, 0.87, 0.08), frame, Vector3(x, 0.435, z))
		MeshKit.box(n, Vector3(0.04, 0.09, 0.46), frame, Vector3(x, 0.24, 0))
	MeshKit.box(n, Vector3(1.24, 0.022, 0.58), wood, Vector3(0, 0.29, 0))
	# The peg a rocket stands on.
	var steel := MeshKit.mat(Color(0.6, 0.62, 0.65), 0.35, 0.8)
	MeshKit.cyl(n, 0.055, 0.012, steel, Vector3(PEG.x, 0.926, PEG.z))
	MeshKit.cyl(n, 0.0085, 0.16, steel, Vector3(PEG.x, 1.0, PEG.z))
	# Cutting mat, ruler, tape, glue, a knife and cut fins.
	MeshKit.box(n, Vector3(0.46, 0.003, 0.32), MeshKit.mat(Color(0.05, 0.28, 0.22), 0.8), Vector3(0.12, 0.9215, 0.12))
	MeshKit.box(n, Vector3(0.32, 0.002, 0.028), steel, Vector3(0.10, 0.924, 0.20), Vector3(0, 6, 0))
	var foam := MeshKit.mat(RocketLook.FOAM, 0.6)
	for i in 3:
		MeshKit.add(n, RocketLook.fin(0.0, 1.0, true), foam, Vector3(0.02 + i * 0.105, 0.9265, 0.13), Vector3(-90, 0, 0))
	var roll := TorusMesh.new()
	roll.inner_radius = 0.026
	roll.outer_radius = 0.042
	MeshKit.add(n, roll, MeshKit.mat(Color(0.75, 0.72, 0.62), 0.4), Vector3(0.42, 0.928, -0.10))
	MeshKit.cyl(n, 0.018, 0.10, MeshKit.mat(Color(0.95, 0.95, 0.92), 0.5), Vector3(0.50, 0.97, -0.17))
	MeshKit.cyl(n, 0.006, 0.03, MeshKit.mat(Color(0.9, 0.4, 0.05), 0.5), Vector3(0.50, 1.035, -0.17), Vector3.ZERO, 0.002)
	MeshKit.box(n, Vector3(0.12, 0.012, 0.018), MeshKit.mat(Color(0.95, 0.75, 0.05), 0.5), Vector3(0.40, 0.927, 0.18), Vector3(0, 35, 0))
	# Empty bottles and tubes on the shelf below.
	var below := ["bottle_2", "bottle_15", "bottle_2", "bottle_05", "bottle_1"]
	for i in below.size():
		var at := Node3D.new()
		at.position = Vector3(-0.46 + i * 0.16, 0.301, -0.06 + 0.10 * (i % 2))
		n.add_child(at)
		RocketLook.body(at, below[i], Rocketry.COLORS[i])
	for i in 3:
		MeshKit.cyl(n, 0.02 + i * 0.006, 0.5, MeshKit.mat(Color(0.72, 0.58, 0.40), 0.9), Vector3(0.44 + i * 0.045, 0.33, 0.12 - i * 0.07), Vector3(90, 0, 0))
	return Furniture._table(Vector3(1.4, 0.92, 0.66), 0.05, 0.08) + [[Vector3(1.26, 0.05, 0.58), Vector3(0, 0.275, 0)]]
