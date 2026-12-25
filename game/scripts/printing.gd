class_name Printing
extends Addon
## 3D printing: the Shapes program on every computer.


func key() -> String:
	return "printing"


func apps() -> Array:
	return [["Shapes", AppShapes.new()]]
