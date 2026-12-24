class_name Laptop
extends Carryable
## A laptop that can be carried anywhere. Its screen is a real interface, drawn into a texture.

const SCREEN := Vector2(0.320, 0.200)
const DESK := Vector2i(1440, 900)

var desk: Desk
var in_use := false
var cam := Camera3D.new()
var _view := SubViewport.new()
var _glass: MeshInstance3D
var _usb: Node3D


func _init() -> void:
	super()
	title = "laptop"
	mass = 1.6
	hold_offset = Vector3(0, -0.30, -0.42)
	hold_turn = Vector3(12, 0, 0)
	add_shape(Vector3(0.345, 0.022, 0.24), Vector3(0, 0.011, 0))
	add_shape(Vector3(0.345, 0.22, 0.05), Vector3(0, 0.12, -0.14))


func _ready() -> void:
	var shell := MeshKit.mat(Color(0.16, 0.17, 0.19), 0.38, 0.55)
	var dark := MeshKit.mat(Color(0.035, 0.037, 0.042), 0.55)
	MeshKit.slab(self, Vector3(0.345, 0.017, 0.238), 0.012, shell)
	# Keys, each its own small block.
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var key := BoxMesh.new()
	key.size = Vector3(0.0158, 0.002, 0.0152)
	mm.mesh = key
	mm.instance_count = 14 * 5
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(-0.1215 + (i % 14) * 0.0187, 0.0182, -0.082 + (i / 14) * 0.0185)))
	var keys := MultiMeshInstance3D.new()
	keys.multimesh = mm
	keys.material_override = dark
	add_child(keys)
	MeshKit.box(self, Vector3(0.095, 0.002, 0.0152), dark, Vector3(0, 0.0182, 0.0105))
	MeshKit.box(self, Vector3(0.105, 0.0006, 0.062), MeshKit.mat(Color(0.12, 0.125, 0.14), 0.25, 0.4), Vector3(0, 0.0172, 0.068))
	_usb = MeshKit.box(self, Vector3(0.004, 0.0055, 0.013), MeshKit.mat(Color(0.7, 0.7, 0.72), 0.3, 0.9), Vector3(-0.1715, 0.0085, -0.05))
	# The lid leans back a little.
	var lid := Node3D.new()
	lid.position = Vector3(0, 0.016, -0.116)
	lid.rotation_degrees.x = -14
	add_child(lid)
	MeshKit.box(lid, Vector3(0.345, 0.226, 0.007), shell, Vector3(0, 0.113, -0.0035))
	MeshKit.box(lid, Vector3(0.336, 0.217, 0.001), dark, Vector3(0, 0.113, 0.0002))
	MeshKit.cyl(self, 0.006, 0.26, shell, Vector3(0, 0.016, -0.116), Vector3(0, 0, 90))
	_view.size = Vector2i(1920, 1200)
	_view.size_2d_override = DESK
	_view.size_2d_override_stretch = true
	_view.disable_3d = true
	_view.gui_embed_subwindows = true
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_view)
	desk = Desk.new()
	desk.laptop = self
	_view.add_child(desk)
	var q := QuadMesh.new()
	q.size = SCREEN
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _view.get_texture()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.disable_fog = true
	_glass = MeshKit.add(lid, q, m, Vector3(0, 0.114, 0.0009))
	_glass.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.7, 0.82, 1.0)
	glow.light_energy = 0.05
	glow.omni_range = 0.6
	glow.position = Vector3(0, 0.1, 0.12)
	lid.add_child(glow)
	cam.fov = 38.0
	cam.near = 0.01
	_glass.add_child(cam)
	cam.position.z = SCREEN.y / 2 / tan(deg_to_rad(cam.fov / 2)) * 1.05


func use_hint() -> String:
	return "use it"


func use(main: Node) -> void:
	main.open_laptop()


func usb_point() -> Vector3:
	return _usb.global_position if _usb else global_position


func start() -> void:
	in_use = true
	cam.make_current()


func stop() -> void:
	in_use = false
	desk.let_go()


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
	return Vector2(hit.x / SCREEN.x + 0.5, 0.5 - hit.y / SCREEN.y) * Vector2(DESK)
