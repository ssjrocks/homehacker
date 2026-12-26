class_name ScooterDash
extends Node3D
## The display on the scooter's handlebar: speed, battery, a compass, and the way to a rocket that says
## by radio where it is. Its middle is the origin, and it faces +z.

const SIZE := Vector2(0.178, 0.108)
const DIAL := Vector3(0.045, 0.012, 0.0102)
const RADIUS := 0.034
const WEAK := -104.0  ## dBm: the least its receiver hears
const STRONG := -50.0

var _speed: Label3D
var _charge: Label3D
var _way: Label3D  ## under the dial
var _middle: Label3D
var _card := Node3D.new()  ## the compass card with its N
var _arrow: MeshInstance3D
var _cells: Array[MeshInstance3D] = []


func _init() -> void:
	MeshKit.box(self, Vector3(SIZE.x, SIZE.y, 0.016), MeshKit.mat(Color(0.09, 0.095, 0.10), 0.5))
	MeshKit.box(self, Vector3(SIZE.x - 0.012, SIZE.y - 0.012, 0.0006), MeshKit.mat(Color(0.012, 0.018, 0.022), 0.12), Vector3(0, 0, 0.0082))
	var ink := Color(0.90, 0.96, 1.0)
	var dim := Color(0.52, 0.60, 0.66)
	_speed = _text("0", Vector3(-0.044, 0.016, 0.009), 44.0, ink)
	_text("km/h", Vector3(-0.044, -0.013, 0.009), 11.0, dim)
	for i in 5:
		_cells.append(MeshKit.box(self, Vector3(0.0062, 0.009, 0.0004), null, Vector3(-0.0765 + i * 0.0078, -0.034, 0.0087)))
	_charge = _text("100 %", Vector3(-0.0175, -0.034, 0.009), 11.0, ink)
	# The dial.
	var ring := TorusMesh.new()
	ring.inner_radius = RADIUS
	ring.outer_radius = RADIUS + 0.0012
	MeshKit.add(self, ring, _glow(dim), DIAL, Vector3(90, 0, 0)).scale.y = 0.2
	_card.position = DIAL
	add_child(_card)
	for i in 8:
		var a := TAU * i / 8
		if i > 0:
			MeshKit.box(_card, Vector3(0.0012, 0.005 if i % 2 == 0 else 0.003, 0.0002), _glow(dim), Vector3(sin(a), cos(a), 0) * (RADIUS - 0.004), Vector3(0, 0, -rad_to_deg(a)))
	_text("N", Vector3(0, RADIUS - 0.0065, 0), 12.0, Color(1.0, 0.45, 0.35), _card)
	_middle = _text("", DIAL + Vector3(0, 0, 0.0003), 17.0, ink)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in [Vector3(0, 0.024, 0), Vector3(0.0125, -0.014, 0), Vector3(0, -0.007, 0), Vector3(0, 0.024, 0), Vector3(0, -0.007, 0), Vector3(-0.0125, -0.014, 0)]:
		st.set_normal(Vector3.BACK)
		st.add_vertex(v)
	_arrow = MeshKit.add(self, st.commit(), _glow(Ui.ACCENT), DIAL + Vector3(0, 0, 0.0006))
	_arrow.visible = false
	_way = _text("", Vector3(DIAL.x, -0.036, 0.009), 14.0, ink)
	show_power(100.0)
	show_way(0.0, {})


static func _glow(c: Color) -> StandardMaterial3D:
	return MeshKit.mat(c, 1.0, 0.0, 0.7)


func _text(what: String, at: Vector3, height_mm: float, color: Color, parent: Node3D = self) -> Label3D:
	return MeshKit.label(parent, what, at, height_mm, color, Vector3.ZERO)


func show_speed(metres_a_second: float) -> void:
	_put(_speed, str(roundi(absf(metres_a_second) * 3.6)))


func show_power(percent: float, charging := false) -> void:
	_put(_charge, "%d %%" % roundi(percent))
	var color := Ui.GOOD if percent > 25.0 else Ui.ACCENT if percent > 10.0 else Ui.BAD
	for i in 5:
		var on := percent > i * 20.0 + (1.0 if i else 0.0)
		if charging and not on and i == mini(int(percent / 20.0), 4):  # the one that fills up blinks
			on = Time.get_ticks_msec() % 1000 < 500
		_cells[i].material_override = _glow(color) if on else MeshKit.mat(Color(0.10, 0.12, 0.13), 0.8)


## `heading` in radians, clockwise from north. `found` says what the radio knows: {to: the direction of
## the rocket, like the heading, metres, old: seconds} or {signal: dBm} or nothing.
func show_way(heading: float, found: Dictionary) -> void:
	_card.rotation.z = heading
	_arrow.visible = found.has("to")
	_middle.visible = not _arrow.visible
	_put(_middle, compass(heading))
	if _arrow.visible:
		_arrow.rotation.z = heading - found.to
		var fresh: bool = found.old < 3.0
		_arrow.material_override = _glow(Ui.ACCENT if fresh else Color(0.55, 0.45, 0.33))
		_way.modulate = Color(0.90, 0.96, 1.0) if fresh else Color(0.62, 0.64, 0.66)
		_put(_way, "%d m" % roundi(found.metres))
	elif found.has("signal"):
		_way.modulate = Color(0.90, 0.96, 1.0)
		_put(_way, "signal %d %%" % percent_of(found.signal))
	else:
		_put(_way, "")


## How loud the rocket is, from 0 to 100.
static func percent_of(dbm: float) -> int:
	return roundi(clampf((dbm - WEAK) / (STRONG - WEAK), 0.0, 1.0) * 100.0)


## The short name of a direction, in radians clockwise from north.
static func compass(heading: float) -> String:
	return ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][roundi(fposmod(heading, TAU) / TAU * 8.0) % 8]


func _put(l: Label3D, text: String) -> void:
	if l.text != text:
		l.text = text


## Everything on it in one line, for tests and for those who can't see it.
func said() -> String:
	return "%s km/h, %s, %s%s" % [_speed.text, _charge.text, _middle.text if _middle.visible else "arrow", ", " + _way.text if _way.text else ""]
