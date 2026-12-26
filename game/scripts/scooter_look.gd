class_name ScooterLook
## The model of the scooter: its front is -z, and its wheels stand on y = 0. Parts that move have a
## name: "front" steers, "wheel_front" and "wheel_back" turn, "stand" folds away.

const WHEEL := 0.14  ## radius
const AXLES := [-0.52, 0.46]  ## along z
const TILT := 5.0  ## degrees that the steering column leans back
const BAR := 1.0  ## up along the column from the front axle
const GRIP := 0.27  ## from the middle to each hand
const DECK := 0.19  ## what the rider stands on
const RACK := 0.50  ## the top of the rack


static func build(n: Node3D) -> void:
	var paint := MeshKit.mat(Color(0.96, 0.66, 0.05), 0.35, 0.1)
	var dark := MeshKit.mat(Color(0.10, 0.11, 0.12), 0.55)
	var steel := MeshKit.mat(Color(0.62, 0.64, 0.67), 0.3, 0.85)
	# The deck with the battery in it, and grip tape on top.
	MeshKit.slab(n, Vector3(0.19, 0.055, 0.62), 0.045, paint, Vector3(0, 0.125, -0.01))
	MeshKit.slab(n, Vector3(0.165, 0.010, 0.58), 0.04, MeshKit.mat(Color(0.07, 0.075, 0.08), 0.95), Vector3(0, 0.18, -0.01))
	MeshKit.slab(n, Vector3(0.15, 0.02, 0.5), 0.03, dark, Vector3(0, 0.106, -0.01))
	for s in [-1, 1]:
		MeshKit.label(n, "PARTS BIN", Vector3(s * 0.0956, 0.152, -0.01), 34.0, Color(0.12, 0.10, 0.06), Vector3(0, s * 90, 0))
		# The fork at the back holds the wheel.
		_rod(n, [Vector3(s * 0.05, 0.15, 0.26), Vector3(s * 0.05, WHEEL, AXLES[1])], 0.013, dark)
	# The neck, up to where the column turns.
	var foot := Vector3(0, WHEEL, AXLES[0])
	var way := Vector3(0, cos(deg_to_rad(TILT)), sin(deg_to_rad(TILT)))
	_rod(n, [Vector3(0, 0.150, -0.27), Vector3(0, 0.20, -0.36), foot + way * 0.26], 0.026, paint)
	_rod(n, [foot + way * 0.21, foot + way * 0.34], 0.031, dark)
	_wheel(n, "wheel_back", Vector3(0, WHEEL, AXLES[1]))
	_guard(n, Vector3(0, WHEEL, AXLES[1]), -35.0, 100.0, dark)
	MeshKit.box(n, Vector3(0.05, 0.025, 0.012), MeshKit.mat(Color(0.9, 0.06, 0.04), 0.3, 0.0, 1.2), Vector3(0, RACK - 0.028, 0.765))
	var stand := Node3D.new()
	stand.name = "stand"
	stand.position = Vector3(-0.075, 0.115, 0.12)
	n.add_child(stand)
	_rod(stand, [Vector3.ZERO, Vector3(-0.085, -0.100, 0.02)], 0.008, steel)
	_rack(n, dark, steel)
	_front(n, foot, paint, dark, steel)


## Everything that turns with the handlebar.
static func _front(n: Node3D, foot: Vector3, paint: Material, dark: Material, steel: Material) -> void:
	var f := Node3D.new()
	f.name = "front"
	f.position = foot
	f.rotation_degrees.x = TILT
	n.add_child(f)
	_wheel(f, "wheel_front", Vector3.ZERO)
	_guard(f, Vector3.ZERO, -62.0, 62.0, dark)
	for s in [-1, 1]:
		_rod(f, [Vector3(s * 0.046, 0.0, 0), Vector3(s * 0.046, 0.15, 0), Vector3(s * 0.02, 0.195, 0)], 0.012, dark)
	MeshKit.cyl(f, 0.019, BAR - 0.19, paint, Vector3(0, 0.19 + (BAR - 0.19) / 2, 0))
	MeshKit.cyl(f, 0.024, 0.05, dark, Vector3(0, BAR, 0))
	_rod(f, [Vector3(-GRIP - 0.055, BAR + 0.008, 0.015), Vector3(-0.09, BAR, 0), Vector3(0.09, BAR, 0), Vector3(GRIP + 0.055, BAR + 0.008, 0.015)], 0.0115, dark)
	for s in [-1, 1]:
		var hand := Vector3(s * GRIP, BAR + 0.006, 0.0115)
		MeshKit.cyl(f, 0.0165, 0.115, MeshKit.mat(Color(0.05, 0.05, 0.055), 0.9), hand, Vector3(0, 0, 90), -1, 16)
		MeshKit.cyl(f, 0.02, 0.006, paint, hand + Vector3(s * 0.06, 0, 0), Vector3(0, 0, 90), -1, 16)
		_rod(f, [Vector3(s * 0.175, BAR + 0.002, -0.012), Vector3(s * 0.195, BAR - 0.004, -0.048), Vector3(s * 0.30, BAR - 0.012, -0.052)], 0.0045, steel)
		# Brake cables, down to the wheel.
		MeshKit.add(f, MeshKit.tube(_bend(Vector3(s * 0.17, BAR, -0.02), Vector3(s * 0.05, BAR - 0.02, -0.12), Vector3(s * 0.012, BAR - 0.3, -0.026)), 0.0028, 6), dark)
	# Bell and headlight.
	MeshKit.ball(f, 0.019, steel, Vector3(-0.135, BAR + 0.018, 0.004), 0.8)
	MeshKit.cyl(f, 0.03, 0.045, dark, Vector3(0, BAR - 0.115, -0.036), Vector3(90, 0, 0))
	MeshKit.cyl(f, 0.025, 0.004, MeshKit.mat(Color(1.0, 0.98, 0.9), 0.1, 0.0, 1.6), Vector3(0, BAR - 0.115, -0.06), Vector3(90, 0, 0))
	# The arm that holds the display.
	_rod(f, [Vector3(0, BAR + 0.02, 0), Vector3(0, BAR + 0.075, -0.034)], 0.009, dark)
	var d := ScooterDash.new()
	d.name = "dash"
	d.position = Vector3(0, BAR + 0.105, -0.042)
	d.rotation_degrees.x = -34.0
	f.add_child(d)


## A flat rack over the back wheel for the rocket, and a wire basket on either side for a stage.
static func _rack(n: Node3D, dark: Material, steel: Material) -> void:
	var y := RACK
	_rod(n, [Vector3(-0.14, y, 0.33), Vector3(-0.14, y, 0.75), Vector3(0.14, y, 0.75), Vector3(0.14, y, 0.33), Vector3(-0.14, y, 0.33)], 0.009, dark)
	for z in [0.42, 0.51, 0.60, 0.68]:
		_rod(n, [Vector3(-0.14, y, z), Vector3(0.14, y, z)], 0.005, steel)
	for s in [-1, 1]:
		_rod(n, [Vector3(s * 0.10, y, 0.36), Vector3(s * 0.066, 0.17, 0.27)], 0.008, dark)
		_rod(n, [Vector3(s * 0.10, y, 0.60), Vector3(s * 0.062, WHEEL, AXLES[1])], 0.008, dark)
		for z in [0.37, 0.70]:
			# What the rocket lies in, with a rubber edge.
			_rod(n, [Vector3(0, y + 0.012, z), Vector3(s * 0.035, y + 0.018, z), Vector3(s * 0.075, y + 0.055, z)], 0.008, dark)
			_rod(n, [Vector3(s * 0.14, y, z), Vector3(s * 0.125, 0.30, z), Vector3(s * 0.155, 0.245, z), Vector3(s * 0.215, 0.232, z), Vector3(s * 0.275, 0.245, z), Vector3(s * 0.305, 0.31, z), Vector3(s * 0.305, 0.38, z)], 0.0055, steel)
		_rod(n, [Vector3(s * 0.305, 0.38, 0.35), Vector3(s * 0.305, 0.38, 0.72)], 0.0055, steel)
		for x in [0.18, 0.25]:
			_rod(n, [Vector3(s * x, 0.238, 0.35), Vector3(s * x, 0.238, 0.72)], 0.004, steel)


## A wheel with a fat tyre on five spokes. It turns around x.
static func _wheel(n: Node3D, name_: String, at: Vector3) -> void:
	var w := Node3D.new()
	w.name = name_
	w.position = at
	n.add_child(w)
	var tyre := TorusMesh.new()
	tyre.inner_radius = 0.080
	tyre.outer_radius = WHEEL
	tyre.rings = 40
	tyre.ring_segments = 14
	MeshKit.add(w, tyre, MeshKit.mat(Color(0.055, 0.055, 0.06), 0.95), Vector3.ZERO, Vector3(0, 0, 90))
	var rim := MeshKit.mat(Color(0.62, 0.64, 0.67), 0.35, 0.8)
	MeshKit.cyl(w, 0.030, 0.062, rim, Vector3.ZERO, Vector3(0, 0, 90))
	for i in 5:
		var a := TAU * i / 5
		MeshKit.box(w, Vector3(0.026, 0.075, 0.016), rim, Vector3(0, cos(a), sin(a)) * 0.056, Vector3(rad_to_deg(a), 0, 0))
	var ring := TorusMesh.new()
	ring.inner_radius = 0.078
	ring.outer_radius = 0.093
	MeshKit.add(w, ring, rim, Vector3.ZERO, Vector3(0, 0, 90)).scale.y = 2.6


## A mudguard: a bent strip over a wheel, between two angles from straight up, backwards positive.
static func _guard(n: Node3D, at: Vector3, from: float, to: float, m: Material) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var r := WHEEL + 0.016
	var across := [[-0.038, -0.012], [-0.028, 0.0], [0.028, 0.0], [0.038, -0.012]]
	var steps := 16
	for i in steps:
		var a := [deg_to_rad(lerpf(from, to, float(i) / steps)), deg_to_rad(lerpf(from, to, float(i + 1) / steps))]
		for k in 3:
			for v in [[0, k], [1, k], [1, k + 1], [0, k], [1, k + 1], [0, k + 1]]:
				var out := Vector3(0, cos(a[v[0]]), sin(a[v[0]]))
				st.set_normal(out)
				st.add_vertex(at + out * (r + across[v[1]][1]) + Vector3(across[v[1]][0], 0, 0))
	var both := (m as StandardMaterial3D).duplicate()
	both.cull_mode = BaseMaterial3D.CULL_DISABLED
	MeshKit.add(n, st.commit(), both)


static func _rod(n: Node3D, points: Array, r: float, m: Material) -> void:
	MeshKit.add(n, MeshKit.tube(PackedVector3Array(points), r, 10), m)
	for i in range(1, points.size() - 1):  # bends without a gap
		MeshKit.ball(n, r, m, points[i])


static func _bend(a: Vector3, over: Vector3, b: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 13:
		var t := i / 12.0
		out.append(a.lerp(over, t).lerp(over.lerp(b, t), t))
	return out


## The box on the garage wall that charges it, with its back at z = 0 and its face to -z. "lamp" tells how it is doing.
static func charger(n: Node3D) -> void:
	var white := MeshKit.mat(Color(0.88, 0.89, 0.88), 0.45)
	var dark := MeshKit.mat(Color(0.10, 0.11, 0.12), 0.5)
	MeshKit.box(n, Vector3(0.17, 0.25, 0.07), white, Vector3(0, 0, -0.035))
	MeshKit.box(n, Vector3(0.13, 0.10, 0.004), dark, Vector3(0, 0.05, -0.071))
	MeshKit.label(n, "SCOOTER", Vector3(0, 0.065, -0.0735), 22.0, Color(0.96, 0.66, 0.05), Vector3(0, 180, 0))
	var l := MeshKit.ball(n, 0.009, MeshKit.mat(Color(0.2, 0.2, 0.2), 0.4), Vector3(0, 0.025, -0.073))
	l.name = "lamp"
	MeshKit.cyl(n, 0.013, 0.03, dark, Vector3(0, -0.13, -0.035))
