class_name Player
extends CharacterBody3D
## Walking about in the first person, carrying one thing at a time.

const WALK := 2.6
const RUN := 6.5
const REACH := 2.6
const EYE := 1.66

var cam := Camera3D.new()
var held: Carryable
var target: Node3D  ## what the player is looking at within reach
var active := true
var sensitivity := 0.0022

var _pitch := 0.0
var _bob := 0.0
var _step := 0.0


func _ready() -> void:
	var c := CollisionShape3D.new()
	var s := CapsuleShape3D.new()
	s.radius = 0.24
	s.height = 1.78
	c.shape = s
	c.position.y = 0.89
	add_child(c)
	collision_layer = 0
	collision_mask = 1
	cam.position.y = EYE
	cam.fov = 72.0
	cam.near = 0.02
	cam.far = 1500.0
	add_child(cam)
	cam.make_current()


func look(yaw: float, pitch: float) -> void:
	rotation.y = yaw
	_pitch = pitch
	cam.rotation = Vector3(pitch, 0, 0)


func _unhandled_input(e: InputEvent) -> void:
	if active and e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(rotation.y - e.relative.x * sensitivity, clampf(_pitch - e.relative.y * sensitivity, -1.5, 1.5))


func _physics_process(delta: float) -> void:
	var go := Vector2.ZERO
	if active:
		go = Vector2(
			float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_S)) - float(Input.is_physical_key_pressed(KEY_W))).normalized()
	var speed := RUN if Input.is_physical_key_pressed(KEY_SHIFT) else WALK
	var want := basis * Vector3(go.x, 0, go.y) * speed
	var grip := 12.0 if is_on_floor() else 2.0
	velocity.x = lerpf(velocity.x, want.x, 1.0 - exp(-delta * grip))
	velocity.z = lerpf(velocity.z, want.z, 1.0 - exp(-delta * grip))
	if is_on_floor():
		velocity.y = 3.4 if active and Input.is_physical_key_pressed(KEY_SPACE) else -0.1
	else:
		velocity.y -= 9.81 * delta
	move_and_slide()
	var ground_speed := Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and ground_speed > 0.5:
		_step += ground_speed * delta
		if _step > (0.85 if ground_speed < 4.0 else 1.5):
			_step = 0.0
			Sounds.play("step", global_position, -20.0, randf_range(0.85, 1.1))
	if active:
		_find_target()
	else:
		target = null


func _process(delta: float) -> void:
	var speed := Vector2(velocity.x, velocity.z).length() if is_on_floor() else 0.0
	_bob += speed * delta * 4.6
	cam.position.y = EYE + sin(_bob) * minf(speed, 4.0) * 0.0045
	if held:
		var t := cam.global_transform * Transform3D(Basis.from_euler(held.hold_turn * PI / 180.0), held.hold_offset)
		held.global_transform = held.global_transform.interpolate_with(t, 1.0 - exp(-delta * 22.0))


func _ray(mask: int) -> Dictionary:
	var from := cam.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_basis.z * REACH, mask, [get_rid()])
	return get_world_3d().direct_space_state.intersect_ray(q)


func _find_target() -> void:
	var hit := _ray(3)
	var c: Node3D = hit.get("collider")
	target = c if c is Carryable or c is Usable else null


## Where the held thing would go if put down now, or null when there's no flat spot in reach.
func spot() -> Variant:
	var hit := _ray(1)
	if hit and hit.normal.y > 0.7:
		return hit.position
	return null


func pick_up(thing: Carryable) -> void:
	held = thing
	thing.pick_up()
	Sounds.play("tap", thing.global_position, -16.0)


func put_down() -> void:
	var at: Variant = spot()
	var thing := held
	held = null
	if at == null:
		thing.let_go(-cam.global_basis.z * 1.5 + velocity)
	else:
		thing.put_down(at, rotation.y)
		Sounds.play("tap", thing.global_position, -12.0, 0.8)
