class_name Trophy
extends Carryable
## A cup from the robot club, to put on a shelf. Gold for the first, silver and a little smaller for the second.

var about := {}  ## {class, place, robot, number: of the tournament}


func _init(about_: Dictionary) -> void:
	super()
	about = about_
	title = "%s cup" % ("gold" if about.place == 1 else "silver")
	hold_offset = Vector3(0.16, -0.36, -0.62)
	hold_turn = Vector3(8, 0, 0)
	var s := 1.0 if about.place == 1 else 0.82
	add_shape(Vector3(0.12, 0.26, 0.1) * s, Vector3(0, 0.13 * s, 0))
	var metal := MeshKit.mat(Color(1.0, 0.72, 0.24) if about.place == 1 else Color(0.82, 0.84, 0.87), 0.22, 0.95)
	var all := Node3D.new()
	all.scale = Vector3.ONE * s
	add_child(all)
	# A foot of wood with a plate, a stem, and the bowl, which is wider at the top.
	MeshKit.slab(all, Vector3(0.09, 0.055, 0.09), 0.006, MeshKit.mat(Color(0.12, 0.07, 0.045), 0.35))
	MeshKit.box(all, Vector3(0.07, 0.034, 0.001), metal, Vector3(0, 0.028, 0.0453))
	MeshKit.cyl(all, 0.03, 0.008, metal, Vector3(0, 0.059, 0))
	MeshKit.cyl(all, 0.016, 0.03, metal, Vector3(0, 0.077, 0), Vector3.ZERO, 0.007)
	MeshKit.ball(all, 0.0125, metal, Vector3(0, 0.096, 0), 0.8)
	MeshKit.cyl(all, 0.008, 0.02, metal, Vector3(0, 0.11, 0), Vector3.ZERO, 0.02)
	MeshKit.cyl(all, 0.02, 0.03, metal, Vector3(0, 0.134, 0), Vector3.ZERO, 0.043, 40)
	MeshKit.cyl(all, 0.043, 0.09, metal, Vector3(0, 0.194, 0), Vector3.ZERO, 0.052, 40)
	MeshKit.cyl(all, 0.0545, 0.005, metal, Vector3(0, 0.2405, 0), Vector3.ZERO, -1, 40)
	MeshKit.cyl(all, 0.048, 0.001, MeshKit.mat(Color(0.16, 0.12, 0.05) if about.place == 1 else Color(0.16, 0.17, 0.18), 0.5, 0.6), Vector3(0, 0.2432, 0), Vector3.ZERO, -1, 40)
	for side in [-1, 1]:
		var bow := PackedVector3Array()
		for i in 15:
			var a := PI * i / 14.0
			bow.append(Vector3(side * (0.045 + sin(a) * 0.034), 0.188 + cos(a) * 0.036, 0))
		MeshKit.add(all, MeshKit.tube(bow, 0.0042), metal)
	var ink := Color(0.13, 0.09, 0.03)
	for l in [["THE BENT AXLE", 0.0385, 6.0], ["%s, %s" % [about["class"], "1st" if about.place == 1 else "2nd"], 0.0285, 9.0], [about.robot, 0.018, 6.0]]:
		MeshKit.label(all, l[0], Vector3(0, l[1], 0.0462), l[2], ink, Vector3.ZERO)


func use_hint() -> String:
	return "read it"


func use(main: Node) -> void:
	main.toast("The Bent Axle, tournament %d. %s, %s place: %s." % [about.number, about["class"], "first" if about.place == 1 else "second", about.robot], 7.0)
