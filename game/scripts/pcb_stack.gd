class_name PcbStack
extends Carryable
## Bare circuit boards as they came from the factory, on top of each other. F takes one off.

const GAP := 0.0004

var design := {}
var count := 1
var pcb: Pcb

var _boards := Node3D.new()
var _shape: BoxShape3D


func _init(design_: Dictionary, count_: int) -> void:
	super()
	design = design_
	count = count_
	pcb = Pcb.from_save(design)
	hold_offset = Vector3(0, -0.1, -0.24)
	hold_turn = Vector3(40, 0, 0)
	add_shape(Vector3.ONE)
	_shape = get_child(0).shape
	_restack()


func _ready() -> void:
	add_child(_boards)
	_restack()


func _restack() -> void:
	title = "%s, bare board" % pcb.name if count == 1 else "%d bare boards: %s" % [count, pcb.name]
	mass = 0.03 + pcb.mass() * count
	var each := pcb.thick * 0.001 + GAP
	# Thin things are hard to point at, so it reaches up a little further than it looks.
	_shape.size = Vector3(pcb.w * 0.001 + 0.006, each * count + 0.012, pcb.h * 0.001 + 0.006)
	get_child(0).position.y = _shape.size.y / 2
	if not is_inside_tree():
		return
	for c in _boards.get_children():
		c.queue_free()
	var edge := MeshKit.mat((Pcb.COLORS[pcb.color] as Color).lerp(Color(0.6, 0.55, 0.35), 0.35), 0.6)
	for i in count:
		MeshKit.box(_boards, Vector3(pcb.w, pcb.thick, pcb.h) * 0.001, edge, Vector3(0, each * (i + 0.5), 0), Vector3(0, sin(i * 2.3) * 1.5, 0))
	var q := PlaneMesh.new()
	q.size = Vector2(pcb.w, pcb.h) * 0.001
	var m := StandardMaterial3D.new()
	m.roughness = 0.35
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.albedo_texture = PcbFace.texture(pcb, [], false)
	MeshKit.add(_boards, q, m, Vector3(0, each * count - GAP / 2 + 0.00005, 0), Vector3(0, sin((count - 1) * 2.3) * 1.5, 0))


func use_hint() -> String:
	return "take one"


func use(main: Node) -> void:
	main.take_pcb(self)


## True for a board that belongs in this stack and has nothing on it.
func takes(b: Carryable) -> bool:
	return b is CircuitBoard and b.parts.is_empty() and b.wires.is_empty() and b.cuts.is_empty() and b.pasted.is_empty() and Pcb.key(b.design) == Pcb.key(design)


func add(n: int) -> void:
	count += n
	_restack()
