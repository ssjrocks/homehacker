class_name PrintedPart
extends Carryable
## Something that came out of the printer. It lies as it was printed.

var goods := ""
var about := {}  ## its entry in Prints.made

var _body := MeshInstance3D.new()
var _size := Vector3.ZERO


func _init(which: String) -> void:
	super()
	goods = which
	about = Prints.made[goods]
	title = about.name
	mass = maxf(about.grams / 1000.0, 0.001)


func _ready() -> void:
	dress(self)
	add_shape(Vector3(maxf(_size.x, 0.012), maxf(_size.y, 0.006), maxf(_size.z, 0.012)), Vector3(0, maxf(_size.y, 0.006) / 2, 0))
	hold_offset = Vector3(0, -0.1 - _size.y / 2, -0.34 - maxf(_size.x, _size.z) * 0.6)


## Hangs its model into `n`, standing on y = 0.
func dress(n: Node3D) -> void:
	_body.mesh = Prints.mesh(about.mesh)
	var down := Vector3(about.down[0], about.down[1], about.down[2])
	var turn := Prints.lay(down)
	var box := Transform3D(turn, Vector3.ZERO) * _body.mesh.get_aabb()
	_body.material_override = Prints.plastic(about.bands, down, box.position.z, about.infill)
	var mid := box.get_center()
	_body.transform = Transform3D(Prints.to_world(), Vector3.ZERO) * Transform3D(turn, -Vector3(mid.x, mid.y, box.position.z))
	n.add_child(_body)
	_size = Vector3(box.size.x, box.size.z, box.size.y) / 1000.0


## Where something can be bolted to it: {at, out, wide} in metres, in its own space. `out` points out of the hole.
func holes() -> Array:
	return about.holes.map(func(h): return {"at": _body.transform * Vector3(h[0], h[1], h[2]), "out": (_body.basis * Vector3(h[3], h[4], h[5])).normalized(), "wide": h[6] / 1000.0})
