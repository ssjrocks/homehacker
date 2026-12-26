class_name BoardCams
extends Node
## The cameras of boards. A sketch's driver sets the sensor up and takes its pictures; the simulator says
## which size and kind it wants, and this draws the world for it from where the lens is. Nothing is drawn
## while no sketch takes pictures.

const TILT := 0.25  ## of a right angle, where a new one looks
const MOST := 1.6  ## how far the ribbon bends: past straight up, and back over its own board

var main: Node
var eyes := {}  ## chip to its eye


func _process(_delta: float) -> void:
	var used := {}
	for b: ProtoBoard in main.boards:
		for d in b.parts:
			if d.kind != "xiao_sense":
				continue
			var lens := b._bit(d.id, "lens")
			if lens == null:
				continue
			var tilt: float = d.get("input", TILT)
			# Bent backwards the camera is turned round on its ribbon, so that its picture stands upright.
			lens.rotation = Vector3(tilt * PI / 2, -PI / 2, PI if tilt > 1.0 else 0.0)
			var wish: PackedInt32Array = b.looks.get(d.id, {}).get("camera", PackedInt32Array())
			if wish.is_empty():
				continue
			used[d.id] = true
			var eye: BoardEye = eyes.get(d.id)
			if eye == null or eye.wish != wish:
				if eye:
					eye.close()
				eye = BoardEye.new(wish)
				eye.main = main
				add_child(eye)
				eyes[d.id] = eye
			eye.body = b
			eye.board = b
			eye.id = d.id
			eye.lens = lens
	for id in eyes.keys():
		if not used.has(id):
			eyes[id].close()
			eyes.erase(id)
