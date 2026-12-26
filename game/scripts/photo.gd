class_name Photo
extends Node
## Takes the shop's pictures: puts the model of a thing in a little studio of its own, once.

static var _it: Photo
var _shots := {}  ## goods to ImageTexture
var _queue: Array[String] = []
var _view := SubViewport.new()
var _cam := Camera3D.new()
var _model: Node3D
var _now := ""
var _asked := -1  ## the frame in which pictures were last asked for
var _first := 0  ## how many were asked for in that frame and are still to be taken
var _wait := 0


func _ready() -> void:
	_it = self
	_view.size = Vector2i(480, 330)
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.WHITE
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	env.ambient_light_energy = 0.75
	var we := WorldEnvironment.new()
	we.environment = env
	_view.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -35, 0)
	sun.light_energy = 1.1
	_view.add_child(sun)
	_cam.fov = 26.0
	_cam.near = 0.005
	_view.add_child(_cam)
	_cam.make_current()


## The picture of something in the shop. It may take a moment to appear in the texture.
static func of(goods: String) -> Texture2D:
	if not _it._shots.has(goods):
		var blank := Image.create_empty(_it._view.size.x, _it._view.size.y, false, Image.FORMAT_RGB8)
		blank.fill(Color(0.96, 0.96, 0.95))
		_it._shots[goods] = ImageTexture.create_from_image(blank)
		if Engine.get_process_frames() != _it._asked:  # a new page goes before what is left of the last one
			_it._asked = Engine.get_process_frames()
			_it._first = 0
		_it._queue.insert(_it._first, goods)
		_it._first += 1
	return _it._shots[goods]


static func model(goods: String) -> Node3D:
	var n := Node3D.new()
	if Goods.is_machine(goods):
		Machines.build(n, goods)
	elif Goods.CAMERAS.has(goods):
		var head := Node3D.new()
		n.add_child(head)
		FilmCam.build(n, head, goods)
	elif Vehicles.info(goods) or goods in FrameLook.BODIES:
		FrameLook.goods(n, goods)
	elif Goods.is_thing(goods):
		Furniture.build(n, goods)
	elif Goods.CABLES.has(goods):
		var rings: int = {"cable_10": 3, "cable_20": 6, "cable_60": 11}[goods]
		for i in rings:
			var t := TorusMesh.new()
			t.inner_radius = 0.085 + 0.006 * (i % 2)
			t.outer_radius = t.inner_radius + 0.007
			MeshKit.add(n, t, MeshKit.mat(Goods.CABLES[goods].color, 0.5), Vector3(0, 0.0035 + i * 0.0055, 0))
		for s in [-1, 1]:
			MeshKit.box(n, Vector3(0.012, 0.009, 0.022), MeshKit.mat(Color(0.85, 0.9, 0.95, 0.6), 0.1), Vector3(0.09 + s * 0.012, 0.005, 0.03 + s * 0.02), Vector3(0, s * 25, 0))
	elif goods.begins_with("gadget:"):
		GadgetLook.outer(n, goods.get_slice(":", 1))
	elif goods == "hotair":
		SmallModels.station(n)
	elif Prints.info(goods):
		Prints.look(n, goods)
	elif Rocketry.info(goods):
		RocketLook.goods(n, goods)
	elif goods == "uno":
		PartModels.uno_body(n, Vector3.ZERO, Vector3(0.012, 0.012, 0.05))
	elif goods == "keypad":
		PartModels.keypad_body(n, Vector3.ZERO)
	elif goods == "motor":
		PartModels.motor_body(n, Vector3.ZERO)
	elif goods == "stepper":
		PartModels.stepper_body(n, Vector3.ZERO)
	elif goods == "nema17":
		PartModels.nema_body(n, Vector3.ZERO)
	elif goods in ["lipo", "batt9v", "psu"]:
		ProtoBoard.battery_body(n, goods, Vector3.ZERO)
	else:
		n.add_child(Parts.build({"kind": goods, "c": 0, "y": 0, "c2": 4, "y2": 0, "rot": 0, "value": Parts.INFO[goods].get("value", 220.0), "color": "red"}))
	return n


static func bounds(n: Node3D, at := Transform3D.IDENTITY) -> AABB:
	var out := AABB()
	var any := false
	if n is MeshInstance3D and n.mesh or n is MultiMeshInstance3D:
		out = at * n.get_aabb()
		any = true
	for c in n.get_children():
		if c is Node3D:
			var b := bounds(c, at * c.transform)
			if b.size != Vector3.ZERO:
				out = out.merge(b) if any else b
				any = true
	return out


func _process(_d: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _now == "":
		if _queue.is_empty():
			return
		_now = _queue.pop_front()
		_first = maxi(_first - 1, 0)
		_model = model(_now)
		_view.add_child(_model)
		var b := bounds(_model)
		var dir := Vector3(0.45, 0.75, 1.0).normalized()
		_cam.position = b.get_center() + dir * maxf(b.size.length() / 2 / tan(deg_to_rad(_cam.fov / 2)) * 0.95, 0.02)
		_cam.look_at(b.get_center())
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
		_wait = 3
		return
	_wait -= 1
	if _wait > 0:
		return
	var img := _view.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	_shots[_now].set_image(img)
	_model.queue_free()
	_view.remove_child(_model)
	_now = ""
