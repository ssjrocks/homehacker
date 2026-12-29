class_name ToyRemote
extends Transmitter
## The remote control that came with a toy car. It moves only the receiver out of such a toy, and it knows
## only on and off: forwards, back, left and right.

const HELP := "W S  drive      A D  turn      C  camera      Tab  next receiver      F  switch off"


func _init() -> void:
	super()
	title = "toy remote control"
	mass = 0.12


func _build() -> void:
	const MM := 0.001
	look(self)
	for x in [-1, 1]:
		var k := Node3D.new()
		k.position = Vector3(x * 27, 22, 4) * MM
		add_child(k)
		var red := MeshKit.mat(Color(0.8, 0.12, 0.08), 0.45)
		MeshKit.cyl(k, 3 * MM, 8 * MM, red, Vector3(0, 4, 0) * MM)
		MeshKit.slab(k, Vector3(16, 4, 8) * MM if x > 0 else Vector3(8, 4, 16) * MM, 2 * MM, red, Vector3(0, 7, 0) * MM)
		_knobs.append(k)


## All of it that doesn't move, standing on y = 0. Inside the toy it looks the same.
static func look(n: Node3D) -> void:
	const MM := 0.001
	var body := MeshKit.mat(Color(0.12, 0.40, 0.22), 0.4)
	MeshKit.slab(n, Vector3(88, 21, 54) * MM, 9 * MM, body, Vector3.ZERO)
	for x in [-1, 1]:
		MeshKit.cyl(n, 13 * MM, 1.2 * MM, MeshKit.mat(Color(0.05, 0.05, 0.06), 0.6), Vector3(x * 27, 21.4, 4) * MM)
	MeshKit.cyl(n, 1.6 * MM, 0.8 * MM, MeshKit.mat(Color(1.0, 0.2, 0.1), 0.3), Vector3(0, 21.4, -12) * MM)
	MeshKit.label(n, "MUD WEASEL", Vector3(0, 21.6, 18) * MM, 5.0, Color(0.95, 0.85, 0.3))


func switch_on(by: Vehicles) -> void:
	_by = by
	if receivers().is_empty():
		by.main.toast("It only moves the receiver board that came out of a toy like its own, and there is none in reach.", 7.0)
		return
	super(by)


func receivers() -> Array:
	var out := []
	for b in _by.main.boards:
		for d in b.parts:
			if d.kind == "toy_rx" and b.global_position.distance_to(global_position) < REACH:
				out.append([b, d.id])
	out.sort_custom(func(a, b): return a[0].global_position.distance_to(global_position) < b[0].global_position.distance_to(global_position))
	return out


## A toy has no propellers, wings or weapons.
func flies() -> String:
	return "car"


func _process(delta: float) -> void:
	super(delta)
	if on:
		_keys_are.text = HELP
