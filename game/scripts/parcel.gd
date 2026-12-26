class_name Parcel
extends Carryable
## A cardboard box from the shop. F opens it.

var goods := {}  ## goods to packs
var from := "Parts Bin"
var fresh := true  ## nobody has touched it yet: it still has a sign over it
var size: Vector3
var _sign := Label3D.new()


func _init(what := {}) -> void:
	super()
	add_to_group("parcels")
	goods = what
	title = "parcel"
	size = Vector3(0.26, 0.14, 0.20)
	for g in goods:
		if Goods.FURNITURE.has(g):
			size = Goods.FURNITURE[g].box
		elif Goods.VEHICLES.has(g):
			size = Goods.VEHICLES[g].box
		elif Goods.CAMERAS.has(g):
			size = Vector3(1.32, 0.1, 0.12) if g == "cam_stick" else Vector3(0.2, 0.08, 0.14)
		elif Vehicles.info(g).has("box"):
			size = Vehicles.info(g).box
		elif Goods.is_pcb(g):
			size = Vector3(0.17, 0.06, 0.13)
			from = AppCircuits.SHOP
		elif Goods.is_machine(g):
			size = {"laptop": Vector3(0.46, 0.09, 0.34), "desktop": Vector3(0.72, 0.52, 0.42), "monitor": Vector3(0.6, 0.42, 0.16), "stick": Vector3(0.16, 0.07, 0.12), "box": Vector3(0.32, 0.36, 0.42), "rig": Vector3(0.74, 0.44, 0.42)}[Goods.MACHINES[g].form]
	mass = 1.0 + size.x * size.y * size.z * 60.0
	hold_offset = Vector3(0, -0.24 - size.y / 2, -0.4 - size.z / 2)
	hold_turn = Vector3(10, 0, 0)
	add_shape(size, Vector3(0, size.y / 2, 0))


func _ready() -> void:
	var card := MeshKit.mat(Color(0.62, 0.46, 0.30), 0.9)
	var tape := MeshKit.mat(Color(0.78, 0.68, 0.48), 0.35)
	MeshKit.box(self, size, card, Vector3(0, size.y / 2, 0))
	MeshKit.box(self, Vector3(size.x + 0.001, 0.0006, 0.045), tape, Vector3(0, size.y, 0))
	for s in [-1, 1]:
		MeshKit.box(self, Vector3(0.0006, size.y * 0.35, 0.045), tape, Vector3(s * size.x / 2, size.y * 0.83, 0))
	MeshKit.box(self, Vector3(0.09, 0.0006, 0.06), MeshKit.mat(Color(0.95, 0.95, 0.93), 0.8), Vector3(size.x * 0.22, size.y + 0.0006, size.z * 0.28))
	MeshKit.label(self, from.to_upper() + "\nTo: the garage", Vector3(size.x * 0.22, size.y + 0.0012, size.z * 0.28), 8.0, Color(0.1, 0.1, 0.1))
	MeshKit.label(self, from.to_upper(), Vector3(0, size.y * 0.45, size.z / 2 + 0.001), minf(size.y, 0.2) * 260.0, Color(0.25, 0.15, 0.08), Vector3.ZERO)
	_sign.text = "your parcel"
	_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_sign.no_depth_test = true
	_sign.fixed_size = true
	_sign.pixel_size = 0.0011
	_sign.font_size = 30
	_sign.outline_size = 10
	_sign.modulate = Color(1.0, 0.85, 0.5)
	_sign.position = Vector3(0, size.y + 0.25, 0)
	add_child(_sign)
	if fresh:
		add_to_group("fresh_parcels")
	picked.connect(func():
		fresh = false
		remove_from_group("fresh_parcels"))
	_process(0.0)


## One sign is enough for a heap of parcels.
func _process(_d: float) -> void:
	var all := get_tree().get_nodes_in_group("fresh_parcels")
	_sign.visible = not all.is_empty() and all[0] == self
	_sign.text = "your parcel" if all.size() < 2 else "your %d parcels" % all.size()


func use_hint() -> String:
	return "open it"


func use(main: Node) -> void:
	main.open_parcel(self)
