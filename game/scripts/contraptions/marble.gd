class_name Marble
extends Carryable
## A glass marble. On a frame the simulator moves it, in step with the board; anywhere else it is a thing like
## others in the garage. The addon Contraptions says which.

const COLORS := {"red": Color(0.85, 0.06, 0.05), "blue": Color(0.05, 0.20, 0.85), "green": Color(0.05, 0.62, 0.12), "yellow": Color(0.95, 0.72, 0.04)}
const LAYER := 2 | 16  ## can be pointed at, and other marbles bounce off it. It is in nobody's way

static var next_id := 1

var id := 0
var color := "red"
var on: Frame  ## that it rolls on


func _init(color_ := "red") -> void:
	super()
	title = "%s marble" % color_
	color = color_
	id = next_id
	next_id += 1
	stand = RunParts.R * 0.001
	mass = RunParts.WEIGHT
	angular_damp = 1.2
	hold_offset = Vector3(0.05, -0.07, -0.24)
	physics_material_override = PhysicsMaterial.new()
	physics_material_override.bounce = 0.45
	physics_material_override.friction = 0.15  # glass on glass: they don't stay on top of each other
	collision_mask = 1 | 16
	collision_layer = LAYER
	var c := CollisionShape3D.new()
	c.shape = SphereShape3D.new()
	c.shape.radius = RunParts.R * 0.001
	add_child(c)
	add_child(model(color))


static func model(color_: String) -> Node3D:
	var n := Node3D.new()
	var glass := MeshKit.mat(COLORS[color_], 0.06)
	glass.clearcoat_enabled = true
	MeshKit.ball(n, RunParts.R * 0.001, glass)
	for k in 2:  # a stripe, or one doesn't see it roll
		var t := TorusMesh.new()
		t.inner_radius = RunParts.R * 0.00093
		t.outer_radius = RunParts.R * 0.00101
		t.rings = 24
		t.ring_segments = 6
		var m := MeshInstance3D.new()
		m.mesh = t
		m.material_override = MeshKit.mat(COLORS[color_].lerp(Color.WHITE, 0.75), 0.1)
		m.rotation_degrees = Vector3(90 * k, 0, 25)
		n.add_child(m)
	return n


func pick_up() -> void:
	if on:
		on.sim.take_marble(id)
		on = null
	super()


func put_down(at: Vector3, yaw: float) -> void:
	super(at, yaw)
	loose(Vector3.ZERO)


func let_go(velocity: Vector3) -> void:
	super(velocity)
	loose(velocity)


## It rolls about by itself.
func loose(velocity: Vector3, spin := Vector3.ZERO) -> void:
	on = null
	collision_layer = LAYER
	freeze = false
	sleeping = false
	linear_velocity = velocity
	angular_velocity = spin


## Hands it over to a frame.
func ride(f: Frame, velocity: Vector3) -> void:
	on = f
	freeze = true
	f.sim.add_marble(id, RunParts.R * 0.001, mass, global_position, velocity, COLORS[color])
