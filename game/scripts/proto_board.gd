class_name ProtoBoard
extends Carryable
## A solderable protoboard: 30 columns by 14 rows, wired like a breadboard. Keeps the layout,
## draws it, and runs it in the simulation.

signal serial(chip: int, bytes: PackedByteArray)
signal event(part: int, what: String)
signal flashed(chip: int, error: String)
signal changed

const P := Parts.P
const MM := 0.001
const SIZE := Vector3(30 * P + 0.008, 0.0016, 18 * P + 0.006)
const TOP := 0.0056
const WIRE_COLORS := {
	"red": Color(0.8, 0.08, 0.06), "black": Color(0.05, 0.05, 0.06), "yellow": Color(0.95, 0.8, 0.1),
	"green": Color(0.1, 0.6, 0.2), "blue": Color(0.1, 0.3, 0.85), "white": Color(0.9, 0.9, 0.9),
	"orange": Color(0.95, 0.45, 0.08), "purple": Color(0.5, 0.2, 0.7),
}
const CABLE_REACH := 1.8

static var next_id := 1

var parts: Array = []  ## of Dictionary: id, kind, c, y, rot or c2, y2, value, color, soldered, loose
var wires: Array = []  ## of Dictionary: id, c, y, c2, y2, color, soldered, loose
var looks := {}
var meter := NAN
var logs := {}  ## chip id to everything it said over USB
var cables := {}  ## chip id to {laptop, mesh}
var sim: BoardSim
## Set while a rocket flies: it feeds the sensors itself.
var fed_by_rocket := false

var _models := {}
var _tones := {}
var _carry := 0.0
var _track_pos := Vector3.ZERO
var _track_rot := Quaternion()
var _vel := Vector3.ZERO
var _accel := Vector3.ZERO
var _spin := Vector3.ZERO
var _charge_tick := 0.0


func _init() -> void:
	super()
	title = "protoboard"
	mass = 0.06
	hold_offset = Vector3(0, -0.1, -0.24)
	hold_turn = Vector3(40, 0, 0)
	add_shape(Vector3(SIZE.x, 0.022, SIZE.z), Vector3(0, 0.011, 0))


func _ready() -> void:
	_build_pcb()
	sim = BoardSim.new()
	sim.open(Paths.emulator(), Paths.chips(), Game.WIFI_SSID, Game.WIFI_PASSWORD)
	_track_pos = global_position
	_track_rot = global_basis.get_rotation_quaternion()
	rebuild()


func use_hint() -> String:
	return "work on it"


func use(main: Node) -> void:
	main.open_bench(self)


# ---- layout

func hole_pos(col: float, y: float) -> Vector3:
	return Vector3((col - 14.5) * P, TOP, (y - 8.5) * P)


## Nearest hole to a point on the board, or (-1, -1).
func hole_at(local: Vector3) -> Vector2i:
	var c := roundi(local.x / P + 14.5)
	var y := roundi(local.z / P + 8.5)
	return Vector2i(c, y) if Parts.hole_ok(c, y) else Vector2i(-1, -1)


func taken() -> Dictionary:
	var out := {}
	for d in parts:
		for h in Parts.pins_of(d).values():
			out[h] = d.id
	for w in wires:
		out[Vector2i(w.c, w.y)] = w.id
		out[Vector2i(w.c2, w.y2)] = w.id
	return out


func fits(d: Dictionary) -> bool:
	var used := taken()
	var seen := {}
	for h in Parts.pins_of(d).values():
		if not Parts.hole_ok(h.x, h.y) or used.get(h, d.get("id", -1)) != d.get("id", -1) or seen.has(h):
			return false
		seen[h] = true
	# Big parts can't sit on top of each other either.
	if Parts.INFO[d.kind].get("chip", false):
		for o in parts:
			if o.id != d.get("id", -1) and Parts.INFO[o.kind].get("chip", false) and footprint(o).intersects(footprint(d)):
				return false
	return true


## The part's area on the board, in hole steps.
func footprint(d: Dictionary) -> Rect2:
	var r := Rect2()
	var first := true
	for h in Parts.pins_of(d).values():
		var one := Rect2(Vector2(h) - Vector2(0.5, 0.5), Vector2.ONE)
		r = one if first else r.merge(one)
		first = false
	return r


func add_part(d: Dictionary) -> int:
	if not fits(d):
		return -1
	d.id = next_id
	next_id += 1
	d.merge({"soldered": false, "loose": false})
	if d.kind in ["lipo", "batt9v"]:
		d.merge({"input": 1.0})  # switched on
	elif d.kind == "pot":
		d.merge({"input": 0.5})
	parts.append(d)
	rebuild()
	return d.id


## Everything a hole is connected to, through copper and jumper wires: [part, pin name] pairs.
func net_at(h: Vector2i) -> Array:
	var strip := func(c: int, y: int) -> int:
		var row: int = Parts.ROWS[y]
		return -row - 1 if row in [0, 1, 12, 13] else c * 2 + int(row > 6)
	var seen := {strip.call(h.x, h.y): true}
	var grew := true
	while grew:
		grew = false
		for w in wires:
			if w.loose:
				continue
			var a: int = strip.call(w.c, w.y)
			var b: int = strip.call(w.c2, w.y2)
			if seen.has(a) != seen.has(b):
				seen[a] = true
				seen[b] = true
				grew = true
	var out := []
	for d in parts:
		var at := Parts.pins_of(d)
		for n in at:
			if not d.loose and seen.has(strip.call(at[n].x, at[n].y)):
				out.append([d, String(n)])
	return out


## Swaps a part for a new one of the same kind in the same holes. A new chip is blank.
func replace_part(id: int) -> int:
	var d := find(id)
	if d.is_empty():
		return -1
	if cables.has(id):
		unplug(id)
	d.id = next_id
	next_id += 1
	d.erase("charge")
	rebuild()
	return d.id


func add_wire(a: Vector2i, b: Vector2i, color: String) -> int:
	var used := taken()
	if a == b or used.has(a) or used.has(b) or not Parts.hole_ok(a.x, a.y) or not Parts.hole_ok(b.x, b.y):
		return -1
	wires.append({"id": next_id, "c": a.x, "y": a.y, "c2": b.x, "y2": b.y, "color": color, "soldered": false, "loose": false})
	next_id += 1
	rebuild()
	return next_id - 1


func find(id: int) -> Dictionary:
	for d in parts + wires:
		if d.id == id:
			return d
	return {}


func is_wire(id: int) -> bool:
	return wires.any(func(w): return w.id == id)


func remove(id: int) -> void:
	unplug(id)
	parts = parts.filter(func(d): return d.id != id)
	wires = wires.filter(func(d): return d.id != id)
	rebuild()


func solder(id: int) -> void:
	var d := find(id)
	if d and not d.soldered:
		d.soldered = true
		d.loose = false
		rebuild()


func reseat(id: int) -> void:
	var d := find(id)
	if d and d.loose:
		d.loose = false
		rebuild()


func loose_count() -> int:
	return (parts + wires).filter(func(d): return not d.soldered).size()


## A hard knock shakes out some of whatever isn't soldered. Returns how many came loose.
func shake(g: float) -> int:
	var n := 0
	for d in parts + wires:
		if not d.soldered and not d.loose and randf() < clampf((g - 15.0) / 120.0, 0.0, 0.8):
			d.loose = true
			n += 1
	if n > 0:
		rebuild()
	return n


func payload_mass() -> float:
	var m := 0.018
	for d in parts:
		m += Parts.INFO[d.kind].mass
	return m + wires.size() * 0.0003


## Tells the simulation the layout and redraws it.
func rebuild() -> void:
	if sim == null:
		return
	var def := {"parts": [], "wires": []}
	for d in parts:
		var pins := {}
		if not d.loose:
			var at := Parts.pins_of(d)
			for n in at:
				pins[n] = Parts.hole_id(at[n].x, at[n].y)
		def.parts.append({"id": d.id, "kind": d.kind, "value": float(d.get("value", 0.0)), "color": d.get("color", ""), "pins": pins})
	for w in wires:
		if not w.loose:
			def.wires.append({"a": Parts.hole_id(w.c, w.y), "b": Parts.hole_id(w.c2, w.y2)})
	var err := sim.rewire(JSON.stringify(def))
	if err != "":
		push_error("rewire: " + err)
	for d in parts:
		if d.has("input"):
			sim.set_input(d.id, d.input)
		if d.has("charge"):
			sim.set_charge(d.id, d.charge)
			d.erase("charge")
	_redraw()
	changed.emit()


func set_input(id: int, v: float) -> void:
	var d := find(id)
	if d:
		if d.kind != "button":
			d.input = v
		sim.set_input(id, v)


func chips() -> Array:
	return parts.filter(func(d): return Parts.INFO[d.kind].get("chip", false))


# ---- USB cables

func usb_point(id: int) -> Vector3:
	var m: Node3D = _models.get(id)
	var u: Node3D = m.find_child("usb", true, false) if m else null
	return u.global_position if u else global_position


func plug(id: int, laptop: Node3D) -> bool:
	if usb_point(id).distance_to(laptop.usb_point()) > CABLE_REACH:
		return false
	unplug(id)
	var mesh := MeshInstance3D.new()
	mesh.top_level = true
	mesh.material_override = MeshKit.mat(Color(0.07, 0.07, 0.08), 0.6)
	add_child(mesh)
	cables[id] = {"laptop": laptop, "mesh": mesh, "a": Vector3.INF, "b": Vector3.INF}
	if not logs.has(id):
		logs[id] = ""
	sim.set_usb(id, true)
	changed.emit()
	return true


func unplug(id: int) -> void:
	if cables.has(id):
		cables[id].mesh.queue_free()
		cables.erase(id)
		sim.set_usb(id, false)
		changed.emit()


func _update_cables() -> void:
	for id in cables.keys():
		var c: Dictionary = cables[id]
		var a := usb_point(id)
		var b: Vector3 = c.laptop.usb_point()
		if a.distance_to(b) > CABLE_REACH + 0.15:
			unplug(id)
			event.emit(id, "cable_pulled")
			continue
		if a.distance_to(c.a) > 0.001 or b.distance_to(c.b) > 0.001:
			c.a = a
			c.b = b
			var out: Vector3 = (a - global_position) * Vector3(1, 0, 1)
			out = out.normalized() * 0.05
			var side: Vector3 = c.laptop.global_basis.x.normalized() * -0.06
			var pts := PackedVector3Array()
			for i in 25:
				var t := i / 24.0
				var p := a.bezier_interpolate(a + out * 2.5, b + side * 2.5, b, t)
				# Slack lies on the bench.
				p.y = lerpf(a.y, b.y, t) - sin(t * PI) * minf(0.02, a.distance_to(b) * 0.05)
				pts.append(p)
			c.mesh.global_transform = Transform3D.IDENTITY
			c.mesh.mesh = MeshKit.tube(pts, 0.0019, 8)


# ---- running

func _physics_process(delta: float) -> void:
	_follow(delta)
	if fed_by_rocket:
		return
	_carry += delta * 1000.0
	var ms := int(_carry)
	_carry -= ms
	sim.advance(ms, env())


## Works out what the sensors feel from how the board is being moved. The board jumps once per
## drawn frame while it is carried, so this follows it like a mass on a spring instead of
## differentiating the jumps.
func _follow(delta: float) -> void:
	const W := 18.0
	const HANDS := 15.0  # m/s2: people don't move things harder than this, however far they reach
	if global_position.distance_to(_track_pos) > 4.0:
		_track_pos = global_position
		_vel = Vector3.ZERO
	_accel = (global_position - _track_pos) * W * W - _vel * 2.0 * W
	var rocket := get_parent().get_parent() as RocketNode
	if freeze if rocket == null else rocket.freeze:
		_accel = _accel.limit_length(HANDS)
	_vel += _accel * delta
	_track_pos += _vel * delta
	var before := _track_rot
	_track_rot = _track_rot.slerp(global_basis.get_rotation_quaternion(), 1.0 - exp(-delta * 25.0)).normalized()
	var turn := _track_rot * before.inverse()
	_spin = turn.get_axis() * wrapf(turn.get_angle(), -PI, PI) / delta if absf(turn.w) < 1.0 - 1e-9 else Vector3.ZERO


## The 14 numbers the sensors work from; see BoardSim.
func env() -> PackedFloat64Array:
	var felt := (global_basis.orthonormalized().inverse() * (_accel + Vector3.UP * 9.81)) / 9.81
	var spin := global_basis.orthonormalized().inverse() * _spin * 180.0 / PI
	var flat := Vector2(_vel.x, _vel.z)
	return PackedFloat64Array([
		global_position.y, Game.temperature, felt.x, -felt.z, felt.y, spin.x, -spin.z, spin.y,
		global_position.x, -global_position.z, flat.length(), fposmod(rad_to_deg(atan2(flat.x, -flat.y)), 360.0),
		Game.clock, 1.0 if Game.open_sky(global_position) else 0.0,
	])


func _process(delta: float) -> void:
	_update_cables()
	var s := sim.poll()
	looks = s.parts
	meter = s.get("meter", NAN)
	for e in s.serial:
		var text: String = (logs.get(e[0], "") + e[1].get_string_from_utf8())
		logs[e[0]] = text.right(300000)
		serial.emit(e[0], e[1])
	for e in s.events:
		if e[1] == "battery_short":
			find(e[0]).input = 0.0  # its protection has cut it off
		event.emit(e[0], e[1])
	for e in s.flashed:
		flashed.emit(e[0], e[1])
	_show_looks()
	_charge_tick += delta
	if _charge_tick > 1.0:
		_charge_tick = 0.0
		for d in parts:
			if d.kind == "lipo" and looks.has(d.id) and not cables.is_empty() and looks[d.id].level < 1.0:
				sim.set_charge(d.id, looks[d.id].level + 0.02)


func _show_looks() -> void:
	for d in parts:
		var l: Dictionary = looks.get(d.id, {})
		var m: Node3D = _models.get(d.id)
		if l.is_empty() or m == null:
			continue
		match d.kind:
			"led":
				var lens: MeshInstance3D = m.find_child("lens", true, false)
				lens.material_override.emission_energy_multiplier = l.level * 5.0
				if l.broken:
					lens.material_override.albedo_color = Color(0.08, 0.07, 0.06, 0.95)
				var light: OmniLight3D = m.find_child("light", true, false)
				light.visible = l.level > 0.03
				light.light_energy = l.level * 0.06
			"esp32c3", "esp32", "nano":
				m.find_child("led", true, false).material_override.emission_energy_multiplier = l.level * 5.0
				m.find_child("power", true, false).material_override.emission_energy_multiplier = 3.0 if l.powered else 0.0
			"bmp280", "mpu6050":
				m.find_child("power", true, false).material_override.emission_energy_multiplier = 2.0 if l.powered else 0.0
			"gps":
				# The module's lamp blinks once a second when it knows where it is.
				var on: bool = l.powered and l.level > 0.5 and fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.12
				m.find_child("power", true, false).material_override.emission_energy_multiplier = 4.0 if on else 0.0
			"oled":
				_show_screen(m.find_child("screen", true, false), l.get("frame", PackedByteArray()))
			"servo":
				m.find_child("horn", true, false).rotation_degrees.y = l.level - 90.0
			"pot":
				m.find_child("knob", true, false).rotation_degrees.y = 135.0 - l.level * 270.0
			"button":
				m.find_child("cap", true, false).position.y = (4.0 if l.level > 0.5 else 4.7) * MM
			"buzzer":
				_buzz(d.id, m, l.level)


func _show_screen(quad: MeshInstance3D, frame: PackedByteArray) -> void:
	var m: StandardMaterial3D = quad.material_override
	if frame.is_empty():
		m.albedo_texture = null
		m.albedo_color = Color.BLACK
		quad.set_meta("hash", 0)
		return
	var h := hash(frame)
	if quad.get_meta("hash", 0) == h:
		return
	quad.set_meta("hash", h)
	var px := PackedByteArray()
	px.resize(128 * 64 * 3)
	for page in 8:
		for x in 128:
			var b := frame[page * 128 + x]
			if b == 0:
				continue
			for bit in 8:
				if b >> bit & 1:
					var at := ((page * 8 + bit) * 128 + x) * 3
					px[at] = 170
					px[at + 1] = 225
					px[at + 2] = 255
	m.albedo_texture = ImageTexture.create_from_image(Image.create_from_data(128, 64, false, Image.FORMAT_RGB8, px))
	m.albedo_color = Color.WHITE


func _buzz(id: int, at: Node3D, hz: float) -> void:
	if not _tones.has(id):
		if hz <= 0.0:
			return
		var p := AudioStreamPlayer3D.new()
		var g := AudioStreamGenerator.new()
		g.mix_rate = 22050.0
		g.buffer_length = 0.08
		p.stream = g
		# Shrill and small: no louder than this up close, yet heard across the field, and clearly
		# more in one ear than the other, so a lost rocket can be found by its beeping.
		p.volume_db = -14.0
		p.max_db = -4.0
		p.unit_size = 12.0
		p.max_distance = 200.0
		p.attenuation_filter_db = 0.0
		p.panning_strength = 1.5
		at.add_child(p)
		p.play()
		_tones[id] = {"player": p, "phase": 0.0}
	var t: Dictionary = _tones[id]
	if not is_instance_valid(t.player):
		_tones.erase(id)
		return
	var pb: AudioStreamGeneratorPlayback = t.player.get_stream_playback()
	if pb == null:
		return
	for i in pb.get_frames_available():
		t.phase = fmod(t.phase + hz / 22050.0, 1.0)
		var s := (0.5 if t.phase < 0.5 else -0.5) if hz > 0.0 else 0.0
		pb.push_frame(Vector2(s, s))


# ---- drawing

func _build_pcb() -> void:
	var m := StandardMaterial3D.new()
	m.albedo_texture = PcbPicture.texture()
	m.roughness = 0.45
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	MeshKit.slab(self, SIZE, 0.002, m, Vector3(0, TOP - SIZE.y, 0))
	for x in [-1, 1]:
		for z in [-1, 1]:
			MeshKit.cyl(self, 0.0025, TOP - SIZE.y, MeshKit.mat(Color(0.9, 0.9, 0.85)), Vector3(x * (SIZE.x / 2 - 0.004), (TOP - SIZE.y) / 2, z * (SIZE.z / 2 - 0.004)))


func model(id: int) -> Node3D:
	return _models.get(id)


func _redraw() -> void:
	for m in _models.values():
		m.queue_free()
	_models.clear()
	_tones.clear()
	var far := 0
	for d in parts:
		var m := Parts.build(d)
		add_child(m)
		m.position = hole_pos(d.c, d.y)
		if Parts.INFO[d.kind].get("far", false):
			_draw_battery(m, d, far)
			far += 1
		if d.kind == "servo":
			_draw_servo(m, d)
		if d.loose:
			m.position.y += 0.004
			m.rotation_degrees += Vector3(9, 5, 12)
		if d.soldered:
			_draw_joints(m, Parts.pins_of(d).values(), Vector2i(d.c, d.y), d.get("rot", 0) if not d.has("c2") else 0)
		_models[d.id] = m
	for w in wires:
		var m := Node3D.new()
		add_child(m)
		m.position = hole_pos(w.c, w.y)
		var span := hole_pos(w.c2, w.y2) - m.position
		var end := span if not w.loose else span + Vector3(0.004, 0.012, 0.003)
		var lift := 0.006 + span.length() * 0.28
		MeshKit.add(m, MeshKit.tube(MeshKit.arch(Vector3(0, 0.001, 0), end + Vector3(0, 0.001, 0), lift), 0.00075, 8), MeshKit.mat(WIRE_COLORS[w.color], 0.5))
		for at in [Vector3.ZERO, end]:
			MeshKit.cyl(m, 0.0004, 0.004, MeshKit.mat(Color(0.8, 0.8, 0.82), 0.3, 0.9), at, Vector3.ZERO, -1, 6)
		if w.soldered:
			_draw_joints(m, [Vector2i(w.c, w.y), Vector2i(w.c2, w.y2)], Vector2i(w.c, w.y), 0)
		_models[w.id] = m


func _draw_joints(m: Node3D, holes: Array, origin: Vector2i, rot: int) -> void:
	for h in holes:
		var off := Parts.turn(h.x - origin.x, h.y - origin.y, (4 - rot) % 4)
		MeshKit.cyl(m, 0.00095, 0.0009, MeshKit.mat(Color(0.82, 0.83, 0.85), 0.18, 0.95), Vector3(off.x * P, 0.0004, off.y * P), Vector3.ZERO, 0.0004, 10)


func _draw_battery(m: Node3D, d: Dictionary, nth: int) -> void:
	# Lies beside the board with its leads running to the holes.
	var size := Vector3(35, 6, 22) * MM if d.kind == "lipo" else Vector3(48, 17, 26) * MM
	var at := Vector3(-0.02 + nth * 0.055, size.y / 2, SIZE.z / 2 + size.z / 2 + 0.004) - m.position
	var body := MeshKit.box(m, size, MeshKit.mat(Color(0.72, 0.74, 0.76), 0.35, 0.6) if d.kind == "lipo" else MeshKit.mat(Color(0.08, 0.08, 0.1), 0.4), at)
	body.name = "battery"
	if d.kind == "lipo":
		MeshKit.box(m, Vector3(35.2, 6.2, 4) * MM, MeshKit.mat(Color(0.9, 0.75, 0.1), 0.5), at + Vector3(0, 0, -9.1) * MM)
		MeshKit.label(m, "3.7V 500mAh", at + Vector3(0, 3.2, 2) * MM, 4.0, Color(0.1, 0.1, 0.1))
	else:
		MeshKit.box(m, Vector3(14, 17.2, 26.2) * MM, MeshKit.mat(Color(0.8, 0.5, 0.1), 0.4, 0.5), at + Vector3(17.1, 0, 0) * MM)
		MeshKit.label(m, "9V", at + Vector3(-5, 8.8, 0) * MM, 12.0, Color(0.95, 0.95, 0.95))
	var from := at + Vector3(-size.x / 4, 0, -size.z / 2)
	var ends := [Vector3.ZERO, Vector3((d.c2 - d.c) * P, 0, (d.y2 - d.y) * P)]
	for i in 2:
		var a := from + Vector3(0.002 * i, 0, 0)
		var b: Vector3 = ends[i]
		var pts := PackedVector3Array()
		for k in 17:
			pts.append(a.bezier_interpolate(a + Vector3(0, 0.004, -0.012), b + Vector3(0, 0.018, 0.004), b, k / 16.0))
		MeshKit.add(m, MeshKit.tube(pts, 0.0007, 8), MeshKit.mat(WIRE_COLORS["red" if i == 0 else "black"], 0.5))


## A servo stands at the board's end, on its own cable.
func _draw_servo(m: Node3D, d: Dictionary) -> void:
	var body: Node3D = m.get_node("body")
	var z := clampf(m.position.z, -0.012, 0.012)
	var back := m.transform.affine_inverse()
	body.transform = back * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(SIZE.x / 2 + 0.009, -0.004, z))
	var colors := [Color(0.32, 0.17, 0.08), Color(0.8, 0.08, 0.06), Color(0.95, 0.5, 0.08)]
	var i := 0
	for h in Parts.pins_of(d).values():
		var a := hole_pos(h.x, h.y) + Vector3(0, 0.0025, 0)
		var b := Vector3(SIZE.x / 2 + 0.003, 0.004, z + (i - 1) * 0.0013)
		var pts := PackedVector3Array()
		for k in 17:
			pts.append(back * a.bezier_interpolate(a + Vector3(0.002, 0.014, 0), b + Vector3(-0.012, 0.006, 0), b, k / 16.0))
		MeshKit.add(m, MeshKit.tube(pts, 0.00065, 8), MeshKit.mat(colors[i], 0.5))
		i += 1


# ---- saving

func to_save() -> Dictionary:
	var ps := []
	for d in parts:
		var c: Dictionary = d.duplicate()
		if d.kind in ["lipo", "batt9v"] and looks.has(d.id):
			c.charge = looks[d.id].level
		ps.append(c)
	return {"parts": ps, "wires": wires.duplicate(true)}


func from_save(s: Dictionary) -> void:
	parts = s.get("parts", [])
	wires = s.get("wires", [])
	for d in parts + wires:
		for k in ["id", "c", "y", "c2", "y2", "rot"]:
			if d.has(k):
				d[k] = int(d[k])  # JSON only knows floats
		next_id = maxi(next_id, d.id + 1)
	rebuild()
