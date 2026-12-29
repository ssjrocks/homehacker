class_name Laptop
extends Carryable
## A computer: a laptop, or a desktop PC with its screen. The screen is a real interface, drawn
## into a texture.

const DESK := Vector2i(1440, 900)

var model := "laptop"  ## which of Goods.MACHINES
var desk: Desk  ## set before this is added to the world
var webcam: Webcam
var inside := {}  ## what is in it, if it was mended: the state of the Gadget it was
var wifi := Wlan.new()
var in_use := false
var mining := false
var lit := true  ## has power and a picture. A screen without a PC doesn't: see OwnPcs
var cam := Camera3D.new()
var _view := SubViewport.new()
var _screen: Vector2
var _glass: MeshInstance3D
var _usb: Node3D
var _fans: Array[Node] = []
var _redraw := 0.0


func _init(which := "laptop") -> void:
	super()
	model = which
	var m: Dictionary = Goods.MACHINES[model]
	title = {"laptop": "laptop", "monitor": "screen"}.get(m.form, "computer")
	mass = m.mass
	var w: float = m.wide
	if m.form == "laptop":
		hold_offset = Vector3(0, -0.30, -0.42)
		hold_turn = Vector3(12, 0, 0)
		add_shape(Vector3(w, 0.022, w * 0.7), Vector3(0, 0.011, 0))
		add_shape(Vector3(w, w * 0.64, 0.05), Vector3(0, w * 0.35, -w * 0.41))
	else:
		hold_offset = Vector3(-0.1, -0.52, -0.75)
		hold_turn = Vector3(8, 0, 0)
		add_shape(Vector3(w, 0.1 + w * 0.64, 0.06), Vector3(0, (0.1 + w * 0.64) / 2, -0.08))
		add_shape(Vector3(0.45, 0.03, 0.14), Vector3(0, 0.015, 0.13))
		if m.form == "desktop":
			add_shape(Vector3(0.19, 0.42, 0.40), Vector3(w / 2 + 0.13, 0.21, -0.04))


func _ready() -> void:
	Machines.build(self, model)
	_screen = Machines.screen(model)
	_glass = find_child("glass", true, false)
	_usb = find_child("usb", true, false)
	_fans = find_children("fan*", "Node3D", true, false)
	webcam = Webcam.new()
	webcam.computer = self
	add_child(webcam)
	_view.size = Vector2i(1920, 1200)
	_view.size_2d_override = DESK
	_view.size_2d_override_stretch = true
	_view.disable_3d = true
	_view.gui_embed_subwindows = true
	add_child(_view)
	desk.laptop = self
	_view.add_child(desk)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _view.get_texture()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.disable_fog = true
	_glass.material_override = m
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.7, 0.82, 1.0)
	glow.light_energy = 0.05
	glow.omni_range = 0.6
	glow.position = Vector3(0, 0.0, 0.12)
	_glass.add_child(glow)
	cam.fov = 38.0
	cam.near = 0.01
	cam.cull_mask = Player.SELF_HIDDEN
	_glass.add_child(cam)
	cam.position.z = _screen.y / 2 / tan(deg_to_rad(cam.fov / 2)) * 1.05


func use_hint() -> String:
	return "use it"


func use(main: Node) -> void:
	main.open_laptop(self)


func usb_point() -> Vector3:
	return _usb.global_position if _usb else global_position


func start() -> void:
	in_use = true
	_view.notify_mouse_entered()  # or it wouldn't show what the mouse is over
	cam.make_current()


func stop() -> void:
	in_use = false
	_view.notify_mouse_exited()
	desk.let_go()


func _process(delta: float) -> void:
	# A screen nobody sits at is drawn twice a second.
	_redraw -= delta
	if in_use:
		_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
		_redraw = 0.0
	elif _redraw < 0.0:
		_redraw = 0.5
		_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	for f in _fans:
		f.rotate_object_local(Vector3.BACK, delta * (22.0 if mining else 5.0))


## True while a drop-down list is open on the screen: Esc closes that first.
func list_open() -> bool:
	return _view.get_embedded_subwindows().any(func(w): return w.visible and w.theme_type_variation != &"TooltipPanel")


## Passes the player's mouse and keys to the screen.
func send(e: InputEvent) -> void:
	if e is InputEventMouse:
		var p := _to_desk(e.position)
		var c: InputEventMouse = e.duplicate()
		if e is InputEventMouseMotion:
			c.relative = p - _to_desk(e.position - e.relative)
		c.position = p
		c.global_position = p
		_view.push_input(c, true)
	elif e is InputEventKey:
		_view.push_input(e.duplicate(), true)


## A point in the window as a point on the laptop's desktop.
func _to_desk(at: Vector2) -> Vector2:
	var inv := _glass.global_transform.affine_inverse()
	var from := inv * cam.project_ray_origin(at)
	var dir := inv.basis * cam.project_ray_normal(at)
	var hit := from - dir * (from.z / dir.z)
	return Vector2(hit.x / _screen.x + 0.5, 0.5 - hit.y / _screen.y) * Vector2(DESK)
