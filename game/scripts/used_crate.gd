class_name UsedCrate
extends Carryable
## The wooden crate in the garage that holds the used parts. It can be moved, and F looks through it.

const SIZE := Vector3(0.46, 0.24, 0.32)


func _init() -> void:
	super()
	title = "crate of used parts"
	mass = 3.0
	hold_offset = Vector3(0, -0.42, -0.62)
	hold_turn = Vector3(10, 0, 0)
	add_shape(SIZE, Vector3(0, SIZE.y / 2, 0))


func _ready() -> void:
	var wood := MeshKit.mat(Color(0.52, 0.37, 0.22), 0.85)
	var dark := MeshKit.mat(Color(0.36, 0.25, 0.15), 0.9)
	MeshKit.box(self, Vector3(SIZE.x, 0.012, SIZE.z), dark, Vector3(0, 0.012, 0))
	for z in [-1, 1]:
		for i in 3:
			MeshKit.box(self, Vector3(SIZE.x, 0.062, 0.011), wood, Vector3(0, 0.045 + i * 0.076, z * (SIZE.z - 0.011) / 2))
	for x in [-1, 1]:
		for i in 3:
			MeshKit.box(self, Vector3(0.011, 0.062, SIZE.z - 0.022), wood, Vector3(x * (SIZE.x - 0.011) / 2, 0.045 + i * 0.076, 0))
		for z in [-1, 1]:
			MeshKit.box(self, Vector3(0.026, 0.225, 0.026), dark, Vector3(x * (SIZE.x / 2 - 0.024), 0.122, z * (SIZE.z / 2 - 0.024)))
	MeshKit.label(self, "USED PARTS", Vector3(0, 0.121, SIZE.z / 2 + 0.001), 44.0, Color(0.12, 0.08, 0.05), Vector3.ZERO)
	# A few leftovers that nobody will ever sort.
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 5:
		var n := Node3D.new()
		n.position = Vector3(rng.randf_range(-0.15, 0.15), 0.03 + i * 0.012, rng.randf_range(-0.08, 0.08))
		n.rotation_degrees = Vector3(rng.randf_range(-20, 20), rng.randf_range(0, 360), rng.randf_range(-20, 20))
		add_child(n)
		GadgetLook.piece(n, ["disk", "fan", "speaker", "memory", "blower"][i])
	for i in 6:
		var from := Vector3(rng.randf_range(-0.18, 0.18), 0.1, rng.randf_range(-0.12, 0.12))
		var to := Vector3(rng.randf_range(-0.18, 0.18), 0.1, rng.randf_range(-0.12, 0.12))
		MeshKit.add(self, MeshKit.tube(MeshKit.arch(from, to, 0.08), 0.0022, 6), MeshKit.mat([Color(0.7, 0.1, 0.08), Color(0.08, 0.08, 0.09), Color(0.85, 0.7, 0.1), Color(0.1, 0.3, 0.7)][i % 4], 0.5))


func use_hint() -> String:
	return "look through it"


func use(_main: Node) -> void:
	Scrap.it.open_crate()
