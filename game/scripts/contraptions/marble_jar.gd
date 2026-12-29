class_name MarbleJar
extends Carryable
## A jar of marbles. F lets one roll out where you look, and more as long as the key is down. On a marble F gathers
## all that lie around there.

const HIGH := 0.10
const WIDE := 0.036

var left: Array = []  ## the colours of those inside
var _inside := Node3D.new()


func _init() -> void:
	super()
	title = "jar of marbles"
	add_shape(Vector3(WIDE * 2, HIGH, WIDE * 2), Vector3(0, HIGH / 2, 0))
	hold_offset = Vector3(0.14, -0.2, -0.42)
	hold_turn = Vector3(8, 0, 0)
	var glass := MeshKit.mat(Color(0.85, 0.93, 0.95, 0.22), 0.05)
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	MeshKit.cyl(self, WIDE, HIGH * 0.9, glass, Vector3(0, HIGH * 0.45, 0), Vector3.ZERO, -1, 32)
	MeshKit.cyl(self, WIDE * 1.04, HIGH * 0.12, MeshKit.mat(Color(0.75, 0.16, 0.10), 0.4), Vector3(0, HIGH * 0.93, 0), Vector3.ZERO, -1, 32)
	add_child(_inside)


func fill(with: Array) -> void:
	left = with
	for c in _inside.get_children():
		c.queue_free()
	for i in left.size():  # five to a layer
		var m := Marble.model(left[i])
		var a := TAU * (i % 5) / 5.0 + (i / 5) * 0.6
		m.position = Vector3(cos(a) * 0.022, 0.012 + (i / 5) * 0.0145, sin(a) * 0.022)
		_inside.add_child(m)


func use_hint() -> String:
	return "let one roll out" if held and left else ""
