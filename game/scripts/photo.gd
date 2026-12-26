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
	if ":" in goods:
		_built(n, goods.get_slice(":", 0), goods.get_slice(":", 1))
	elif Goods.is_machine(goods):
		Machines.build(n, goods)
	elif goods == "scooter":
		ScooterLook.build(n)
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


## Something put together, for the manual: board:Blink, pcb:Blink and rocket:Classic, by the names of what is
## ready-made, and strips:half, a protoboard with colors on what is joined. shared: is a build out of a file.
static func _built(n: Node3D, what: String, name_: String) -> void:
	if what == "shared":
		Shared.seen[name_].model(n)
		return
	if what == "rocket":
		lying_rocket(n, Rocketry.ready_made(name_))
		return
	if what == "strips":
		var bare := ProtoBoard.new(name_)
		n.add_child(bare)
		for s in [[Vector2i(4, 3), Vector2i(4, 7), "green"], [Vector2i(5, 3), Vector2i(5, 7), "yellow"], [Vector2i(6, 3), Vector2i(6, 7), "purple"], [Vector2i(5, 10), Vector2i(5, 14), "blue"], [Vector2i(0, 0), Vector2i(29, 0), "red"], [Vector2i(0, 1), Vector2i(29, 1), "white"]]:
			var a := bare.hole_pos(s[0].x, s[0].y)
			var to := bare.hole_pos(s[1].x, s[1].y)
			var look := MeshKit.mat(Color(ProtoBoard.WIRE_COLORS[s[2]], 0.55), 0.5)
			MeshKit.box(n, (to - a).abs() + Vector3(0.0021, 0.0006, 0.0021), look, (a + to) / 2 + Vector3(0, 0.0004, 0))
		return
	var b := ProtoBoard.new("full" if name_ in Builds.LARGE else "half")
	Builds.lay(b, name_)
	if what == "pcb":
		var c := Pcb.from_board(b, name_)
		b.free()
		c.shrink()
		c.route()
		b = soldered(c)
	n.add_child(b)


## A rocket on its side: that way it fills the picture.
static func lying_rocket(n: Node3D, design: Dictionary) -> void:
	var lying := Node3D.new()
	lying.rotation_degrees = Vector3(0, 0, -78)
	n.add_child(lying)
	RocketLook.rocket(lying, design)


## A circuit board with all of its parts on it.
static func soldered(c: Pcb) -> CircuitBoard:
	var b := CircuitBoard.new(c.to_save())
	for i in c.parts.size():
		var id := b.fit_part(i)
		if id > 0:  # in a design with mistakes one part can be in the way of another
			b.solder(id)
	return b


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


## Moves the camera until the thing just fits into the picture.
func _come_closer(b: AABB) -> void:
	var middle := b.get_center()
	var room := Rect2(Vector2.ZERO, _view.size).grow(-_view.size.y * 0.06)
	for i in 40:
		var from := _cam.position
		_cam.position = middle + (from - middle) * 0.95
		if range(8).any(func(k): return _cam.is_position_behind(b.get_endpoint(k)) or not room.has_point(_cam.unproject_position(b.get_endpoint(k)))):
			_cam.position = from
			return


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
		var large := ":" in _now
		var flat := large and not _now.begins_with("rocket:")
		_view.size = Vector2i(960, 540) if large else Vector2i(480, 330)
		var dir := (Vector3(0.0, 1.0, 0.55) if flat else Vector3(0.45, 0.75, 1.0)).normalized()
		_cam.position = b.get_center() + dir * maxf(b.size.length() / 2 / tan(deg_to_rad(_cam.fov / 2)) * 0.95, 0.02)
		_cam.look_at(b.get_center())
		if large:
			_come_closer(b)
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
		_wait = 3
		if flat:  # what is printed on a board takes a few frames to draw
			_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
			_wait = 12
		return
	_wait -= 1
	if _wait > 0:
		return
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var img := _view.get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	_shots[_now].set_image(img)
	_model.queue_free()
	_view.remove_child(_model)
	_now = ""
