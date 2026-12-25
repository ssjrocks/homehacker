class_name SmokeTrail
extends MeshInstance3D
## The smoke behind a rocket motor, or the spray behind a bottle: one ribbon that always faces the
## camera, widens, drifts with the wind and thins out. Particles would come in clumps, one for each
## frame of a fast rocket.

const MOST := 700

var _at := PackedVector3Array()
var _way := PackedVector3Array()
var _along := PackedFloat32Array()
var _born := PackedFloat32Array()
var _thick := PackedFloat32Array()
var _life := 9.0
var _now := 0.0
var _new := false
var _paint: ShaderMaterial


## Without a liquid it is smoke. Spray is gone sooner, and falls.
func _init(width: float, liquid := "") -> void:
	top_level = true
	cast_shadow = SHADOW_CASTING_SETTING_OFF
	_life = 2.2 if liquid else 9.0
	_paint = MeshKit.shader_mat("res://shaders/smoke.gdshader", {"width": width, "life": _life})
	if liquid:
		_paint.set_shader_parameter("tint", Rocketry.LIQUIDS[liquid].spray)
		_paint.set_shader_parameter("fall", 2.0)
	custom_aabb = AABB(Vector3(-600, -10, -600), Vector3(1200, 900, 1200))


## The nozzle is here now.
func add(at: Vector3, thick := 1.0) -> void:
	var n := _at.size()
	var far := at.distance_to(_at[-1]) if n else 0.0
	if n and far < 0.12 or n >= MOST:
		return
	_way.append((at - _at[-1]) / far if n else Vector3.UP)
	if n == 1:
		_way[0] = _way[1]  # known only now
	_along.append(_along[-1] + far if n else 0.0)
	_at.append(at)
	_born.append(_now)
	_thick.append(thick if n or _life > 5.0 else 0.0)  # spray fades in
	_new = true


## Nothing more comes, and the end is soft.
func finish() -> void:
	if _thick:
		_thick[-1] = 0.0
		_new = true


func _build() -> void:
	_new = false
	var v := PackedVector3Array()
	var way := PackedVector3Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	for i in _at.size():
		for side in [-1.0, 1.0]:
			v.append(_at[i])
			way.append(_way[i])
			uv.append(Vector2(side, _along[i]))
			uv2.append(Vector2(_born[i], _thick[i]))
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = way
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_TEX_UV2] = uv2
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLE_STRIP, a)
	m.surface_set_material(0, _paint)
	mesh = m


func _process(delta: float) -> void:
	_now += delta
	if _new and _at.size() > 1:
		_build()
	_paint.set_shader_parameter("now", _now)
	_paint.set_shader_parameter("wind", Game.wind * 0.8)
	if _born and _now > _born[-1] + _life:
		queue_free()


## The cloud that a motor blows over the pad.
static func cloud(parent: Node, at: Vector3, size: float) -> void:
	var p := GPUParticles3D.new()
	p.amount = 46
	p.lifetime = 4.0
	p.one_shot = true
	p.explosiveness = 0.8
	p.local_coords = false
	p.visibility_aabb = AABB(Vector3(-12, -2, -12), Vector3(24, 14, 24))
	var m := ParticleProcessMaterial.new()
	m.direction = Vector3.UP
	m.spread = 88.0
	m.initial_velocity_min = 0.6
	m.initial_velocity_max = 3.2
	m.damping_min = 1.2
	m.damping_max = 2.4
	m.gravity = Game.wind * 0.35 + Vector3(0, 0.12, 0)
	m.angle_max = 360.0
	m.scale_min = 0.6
	m.scale_max = 1.5
	var grow := Curve.new()
	grow.max_value = 3.0
	grow.add_point(Vector2(0, 0.35))
	grow.add_point(Vector2(1, 2.6))
	m.scale_curve = CurveTexture.new()
	m.scale_curve.curve = grow
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.8))
	fade.set_color(1, Color(1, 1, 1, 0))
	m.color_ramp = GradientTexture1D.new()
	m.color_ramp.gradient = fade
	p.process_material = m
	var q := QuadMesh.new()
	q.size = Vector2.ONE * size
	var w := StandardMaterial3D.new()
	w.albedo_color = Color(0.87, 0.87, 0.86, 0.4)
	w.vertex_color_use_as_albedo = true
	w.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	w.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	w.billboard_keep_scale = true
	w.albedo_texture = RocketNode.dot()
	w.roughness = 1.0
	w.proximity_fade_enabled = true
	w.proximity_fade_distance = 0.4
	q.material = w
	p.draw_pass_1 = q
	parent.add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)
