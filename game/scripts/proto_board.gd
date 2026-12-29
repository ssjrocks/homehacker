class_name ProtoBoard
extends Carryable
## A solderable protoboard, wired like a breadboard. Keeps the layout and draws it. Its rig runs it.
## CircuitBoard builds on it, and changes what its holes are and what joins them.

signal serial(chip: int, bytes: PackedByteArray)
signal event(part: int, what: String)
signal flashed(chip: int, error: String)
signal changed

const P := Parts.P
const MM := 0.001
const THICK := 0.0016
const TOP := 0.0056
## How many columns of holes each size has, and whether it has the power rails at its edges.
const SIZES := {
	"mini": {"name": "mini protoboard", "cols": 17, "rails": false, "mass": 0.007},
	"half": {"name": "protoboard", "cols": 30, "rails": true, "mass": 0.018},
	"full": {"name": "large protoboard", "cols": 63, "rails": true, "mass": 0.036},
}
const UNDO := 60  ## steps remembered
const WIRE_COLORS := {
	"red": Color(0.8, 0.08, 0.06), "black": Color(0.05, 0.05, 0.06), "yellow": Color(0.95, 0.8, 0.1),
	"green": Color(0.1, 0.6, 0.2), "blue": Color(0.1, 0.3, 0.85), "white": Color(0.9, 0.9, 0.9),
	"orange": Color(0.95, 0.45, 0.08), "purple": Color(0.5, 0.2, 0.7),
}
const CABLE_REACH := 1.8
## What the player's hand can do to a sensor, by holding the mouse on it.
const HANDS := {
	"ldr": "cover it with your hand", "bh1750": "cover it with your hand",
	"thermistor": "warm it with a finger", "tmp36": "warm it with a finger", "ds18b20": "warm it with a finger", "dht22": "breathe on it", "sht31": "breathe on it", "bmp280": "warm it with a finger",
	"hcsr04": "put your hand in front of it", "mlx90614": "put your hand in front of it",
	"pir": "wave at it", "mq2": "blow smoke at it", "soil": "dip it in water", "slot": "put a finger in between", "ireye": "put your hand in front of it",
}

static var next_id := 1

var which := "half"  ## of SIZES
var cols := 30
var size := Vector3.ZERO  ## of the bare board
var rig: Rig
var past: Array = []  ## layouts to go back to
var future: Array = []  ## and forward again
var parts: Array = []  ## of Dictionary: id, kind, c, y, rot or c2, y2, value, color, soldered, loose; a chip has the name of its sketch
var wires: Array = []  ## of Dictionary: id, c, y, c2, y2, color, soldered, loose
var looks := {}
var sending := {}  ## sketches on their way over the air: chip to how much is there, 0 to 1
var meter := NAN
var logs := {}  ## chip id to everything it said over USB
var cables := {}  ## chip id to {laptop, mesh}
var sim: BoardSim:
	get: return rig.sim if rig else null
## Set while a rocket flies: it feeds the sensors itself.
var fed_by_rocket := false
var bodies := {}  ## where the bodies of parts are mounted, by id: a Transform3D in the board's space
var hand := ""  ## the kind of part the player's hand is at, or empty

var _beside := {}  ## the ground that each thing beside the board covers, by id
var _models := {}
var _bits := {}  ## part id to {name: node}, so moving bits aren't searched for every frame
var _axes := {}  ## part id to {axis: value}, for joysticks and knobs
var _was := {}  ## relays, to hear them click, and where stepper motors stood
var _hum := {}  ## how fast those turn, in steps a second
var _tones := {}
var _track_pos := Vector3.ZERO
var _track_rot := Quaternion()
var _vel := Vector3.ZERO
var _accel := Vector3.ZERO
var _spin := Vector3.ZERO
var _charge_tick := 0.0
var _dipped := 0.0  ## how wet its soil sensors were last told it is
var _finger := false


func _init(which_ := "half") -> void:
	super()
	if which_ == "":
		return  # a circuit board, which knows better
	which = which_ if SIZES.has(which_) else "half"
	var s: Dictionary = SIZES[which]
	cols = s.cols
	_begin(s.name, Vector3(cols * P + 0.008, THICK, (18 if s.rails else 12) * P + 0.006), s.mass)


func _begin(title_: String, size_: Vector3, mass_: float) -> void:
	title = title_
	size = size_
	mass = 0.04 + mass_
	hold_offset = Vector3(0, -0.1, -0.24)
	hold_turn = Vector3(40, 0, 0)
	add_shape(Vector3(size.x, 0.022, size.z), Vector3(0, 0.011, 0))


func _ready() -> void:
	_build_pcb()
	if rig == null:
		rig = Rig.new()
		rig.boards.append(self)
	_track_pos = global_position
	_track_rot = global_basis.get_rotation_quaternion()
	rebuild()


func use_hint() -> String:
	return "work on it"


func use(main: Node) -> void:
	main.open_bench(self)


# ---- layout

func hole_pos(col: float, y: float) -> Vector3:
	return Vector3((col - (cols - 1) / 2.0) * P, TOP, (y - 8.5) * P)


## A point on the board in hole steps.
func grid(local: Vector3) -> Vector2:
	return Vector2(local.x / P + (cols - 1) / 2.0, local.z / P + 8.5)


## And back again.
func place(at: Vector2) -> Vector3:
	return hole_pos(at.x, at.y)


## The hole of each of a part's pins, by name.
func pins_of(d: Dictionary) -> Dictionary:
	return Parts.pins_of(d)


## Holes with the same number are joined by the board itself.
func strip(h: Vector2i) -> int:
	var row: int = Parts.ROWS[h.y]
	return 900 + row if row in [0, 1, 12, 13] else h.x * 2 + int(row > 6)


## A hole's number for the simulation, before that of the board among others is added.
func number(h: Vector2i) -> int:
	return Parts.hole_id(h.x, h.y)


## The same for the end of a part's pin, which may not be joined to its hole.
func pin_number(_d: Dictionary, _pin: String, h: Vector2i) -> int:
	return number(h)


## True when a pin has contact.
func joined(d: Dictionary, _pin: String) -> bool:
	return not d.loose


## What to call a hole.
func spot_name(h: Vector2i) -> String:
	var row: int = Parts.ROWS[h.y]
	if row in [0, 1, 12, 13]:
		return ("top " if row < 2 else "bottom ") + ("plus rail" if row in [0, 12] else "minus rail")
	return Parts.hole_name(h.x, h.y)


func has_hole(c: int, y: int) -> bool:
	return c >= 0 and c < cols and Parts.ROWS.has(y) and (SIZES[which].rails or y > 2 and y < 15)


## Nearest hole to a point on the board, or (-1, -1).
func hole_at(local: Vector3) -> Vector2i:
	var h := Vector2i(grid(local).round())
	return h if has_hole(h.x, h.y) else Vector2i(-1, -1)


func taken() -> Dictionary:
	var out := {}
	for d in parts:
		for h in pins_of(d).values():
			out[h] = d.id
	for w in wires:
		out[Vector2i(w.c, w.y)] = w.id
		out[Vector2i(w.c2, w.y2)] = w.id
	return out


func fits(d: Dictionary) -> bool:
	var used := taken()
	var seen := {}
	for h in pins_of(d).values():
		if not has_hole(h.x, h.y) or used.get(h, d.get("id", -1)) != d.get("id", -1) or seen.has(h):
			return false
		seen[h] = true
	# Big parts can't sit on top of each other either.
	if Parts.INFO[d.kind].get("wide", false):
		for o in parts:
			if o.id != d.get("id", -1) and Parts.INFO[o.kind].get("wide", false) and footprint(o).intersects(footprint(d)):
				return false
	return true


## The part's area on the board, in hole steps.
func footprint(d: Dictionary) -> Rect2:
	var r := Rect2()
	var first := true
	for h in pins_of(d).values():
		var one := Rect2(Vector2(h) - Vector2(0.5, 0.5), Vector2.ONE)
		r = one if first else r.merge(one)
		first = false
	return r


func add_part(d: Dictionary) -> int:
	if not fits(d):
		return -1
	d.id = next_id
	next_id += 1
	_set_up(d)
	parts.append(d)
	rebuild()
	return d.id


## Gives a new part what it starts with.
func _set_up(d: Dictionary) -> void:
	d.merge({"soldered": false, "loose": false})
	if d.kind in DriveParts.BATTERIES:
		d.merge({"input": 1.0})  # switched on
	elif d.kind == "psu":
		d.merge({"input": 0.0, "volts": 5.0, "amps": 0.5})
	elif d.kind == "pot":
		d.merge({"input": 0.5})
	elif d.kind == "buck":
		d.merge({"input": 5.0})  # volts
	elif d.kind == "switch":
		d.merge({"input": 0.0})


## Everything a hole is connected to, on the boards joined to this one too: [part, pin name] pairs.
func net_at(h: Vector2i) -> Array:
	return rig.net_at(self, h)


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
	d.erase("used")
	d.erase("sketch")
	rebuild()
	return d.id


func add_wire(a: Vector2i, b: Vector2i, color: String) -> int:
	var used := taken()
	if a == b or used.has(a) or used.has(b) or not has_hole(a.x, a.y) or not has_hole(b.x, b.y):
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
	if ribbon_of(id):
		rig.part(id)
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
	var m: float = SIZES[which].mass
	for d in parts:
		m += Parts.INFO[d.kind].mass
	return m + wires.size() * 0.0003


## Tells the simulation the layout and redraws it.
func rebuild() -> void:
	if rig == null:
		return
	rig.rewire()
	for d in parts:
		if d.has("input"):
			sim.set_input(d.id, d.input)
		if d.has("charge"):
			sim.set_charge(d.id, d.charge)
			d.erase("charge")
		if d.has("amps"):
			sim.set_axis(d.id, 1, d.volts)
			sim.set_axis(d.id, 2, d.amps)
		for a in _axes.get(d.id, {}):
			sim.set_axis(d.id, a, _axes[d.id][a])
	_redraw()
	changed.emit()


func set_input(id: int, v: float) -> void:
	var d := find(id)
	if d:
		if not d.kind in ["button", "touch", "keypad"]:
			d.input = v
		sim.set_input(id, v)


## Moves one direction of a joystick (0 across, 1 up and down, 2 pressed), or a knob (0 clicks
## turned, 1 pressed).
func set_axis(id: int, axis: int, v: float) -> void:
	if not _axes.has(id):
		_axes[id] = {}
	_axes[id][axis] = v
	sim.set_axis(id, axis, v)


## Sets a bench supply: volts, and the most amps it may give.
func set_supply(id: int, volts: float, amps: float) -> void:
	var d := find(id)
	if d:
		d.volts = volts
		d.amps = amps
		sim.set_axis(id, 1, volts)
		sim.set_axis(id, 2, amps)


func axis(id: int, which: int) -> float:
	return _axes.get(id, {}).get(which, 0.0)


## Everything a USB cable can go into.
func sockets() -> Array:
	return parts.filter(func(d): return Parts.has_usb(d.kind))


func chips() -> Array:
	return parts.filter(func(d): return Parts.INFO[d.kind].get("chip", false))


# ---- undo

## Remembers a layout, as `to_save` gives it, before something changes.
func remember(layout: Dictionary) -> void:
	past.append(layout)
	if past.size() > UNDO:
		past.pop_front()
	future.clear()


## Goes back to a remembered layout. Parts that are still there keep their charge and their knobs.
func restore(layout: Dictionary) -> void:
	var now := {}
	for d in parts + wires:
		now[d.id] = d
	var keep := {}
	for d in layout.parts + layout.wires:
		keep[d.id] = true
	for id in now:
		if not keep.has(id):
			unplug(id)
			if ribbon_of(id):
				rig.part(id)
	var fresh: Array = layout.parts.duplicate(true)
	for d in fresh:
		if now.has(d.id):
			d.erase("charge")
			if now[d.id].has("input"):
				d.input = now[d.id].input
			if now[d.id].has("sketch"):
				d.sketch = now[d.id].sketch
	parts = fresh
	wires = layout.wires.duplicate(true)
	for d in parts + wires:
		if now.has(d.id):
			d.loose = now[d.id].loose
	rebuild()


# ---- ribbon cables

## The ribbon at a socket: {a, b, ...} of the rig, or nothing.
func ribbon_of(id: int) -> Dictionary:
	for r in rig.ribbons if rig else []:
		if id in [r.a, r.b]:
			return r
	return {}


## Where a ribbon leaves its socket, with x along the pins.
func ribbon_point(id: int) -> Transform3D:
	var m: Node3D = _models.get(id)
	return (m.global_transform if m else global_transform) * Transform3D(Basis(), Vector3(3.5 * P, 0.0125, 0))


func pull_ribbons() -> void:
	for d in parts:
		if d.kind == "ribbon" and ribbon_of(d.id):
			rig.part(d.id)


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
	if rig.boards[0] == self:
		rig.advance(delta)


## Works out what the sensors feel from how the board is being moved. The board jumps once per
## drawn frame while it is carried, so this follows it like a mass on a spring instead of
## differentiating the jumps.
func _follow(delta: float) -> void:
	const W := 18.0
	const STRONG := 15.0  # m/s2: people don't move things harder than this, however far they reach
	if global_position.distance_to(_track_pos) > 4.0:
		_track_pos = global_position
		_vel = Vector3.ZERO
	_accel = (global_position - _track_pos) * W * W - _vel * 2.0 * W
	var rocket := get_parent().get_parent() as RocketNode
	if freeze if rocket == null else rocket.freeze:
		_accel = _accel.limit_length(STRONG)
	_vel += _accel * delta
	_track_pos += _vel * delta
	var before := _track_rot
	_track_rot = _track_rot.slerp(global_basis.get_rotation_quaternion(), 1.0 - exp(-delta * 25.0)).normalized()
	var turn := _track_rot * before.inverse()
	_spin = turn.get_axis() * wrapf(turn.get_angle(), -PI, PI) / delta if absf(turn.w) < 1.0 - 1e-9 else Vector3.ZERO


## The numbers the sensors work from, BoardSim.ENV of them; see there.
func env() -> PackedFloat64Array:
	var here := global_position
	var back := global_basis.orthonormalized().inverse()
	var felt := (back * (_accel + Vector3.UP * 9.81)) / 9.81
	var spin := back * _spin * 180.0 / PI
	var field := back * Vector3(0, -43.0, -20.0)  # the Earth's, in microtesla: north, and down into the ground
	var flat := Vector2(_vel.x, _vel.z)
	var sky := Game.open_sky(here)
	var warm := Game.air(here)
	var light := Game.light(here)
	var place := Game.climate(here)
	var damp: float = place.damp if place else 48.0 if sky else 41.0
	_wet(1.0 if hand == "soil" else place.soil if place else 0.0)
	_between(hand == "slot")
	BotParts.look(self)
	var near := Game.walker.is_finite() and here.distance_to(Game.walker + Vector3(0, 1, 0)) < 6.0
	var moves := near and Game.walk_speed > 0.3 or Game.prowls(here)
	var smoke := Game.smoke(here)
	var ahead := _ahead()
	match hand:
		"ldr", "bh1750": light *= 0.015
		"pocket": light *= 0.00001
		"thermistor", "tmp36", "bmp280", "ds18b20": warm = 31.0
		"dht22", "sht31":
			warm += 6.0
			damp = 88.0
		"hcsr04", "mlx90614": ahead = [0.12, 33.0]
		"pir": moves = true
		"mq2": smoke += 2500.0
	return PackedFloat64Array([
		here.y, warm, felt.x, -felt.z, felt.y, spin.x, -spin.z, spin.y,
		here.x, -here.z, flat.length(), fposmod(rad_to_deg(atan2(flat.x, -flat.y)), 360.0),
		Game.clock, float(sky), light, damp, float(moves), smoke, ahead[0], ahead[1], field.x, -field.z, field.y,
	])


## Soil sensors are in water, in the earth of a greenhouse, or in dry air.
func _wet(how: float) -> void:
	if absf(how - _dipped) > 0.002:
		_dipped = how
		for d in parts:
			if d.kind == "soil":
				set_input(d.id, how)


## A finger in a light barrier.
func _between(on: bool) -> void:
	if on != _finger:
		_finger = on
		for d in parts:
			if d.kind == "slot":
				sim.set_input(d.id, float(on))


## How far away, and how warm, whatever the board's distance sensor or heat eye looks at is.
func _ahead() -> Array:
	const FAR := 5.0
	for d in parts:
		if not d.kind in ["hcsr04", "mlx90614"] or not _models.has(d.id):
			continue
		var m: Node3D = _models[d.id]
		var dir := m.global_basis.z.normalized()
		var from := m.to_global(Vector3(1.5 * P, 0.014, 0.012))
		var best := [FAR, Game.temperature]
		var q := PhysicsRayQueryParameters3D.create(from, from + dir * FAR, 1 | Marble.LAYER, [get_rid(), get_parent().get_rid()] if get_parent() is Frame else [get_rid()])
		var hit := get_world_3d().direct_space_state.intersect_ray(q)
		if hit:
			var warm: float = hit.collider.heat() if hit.collider.has_method("heat") else Game.air(hit.position)
			best = [from.distance_to(hit.position), warm]
		# The player has no body a ray can hit; a person is about 25 cm thick and 1.8 m tall.
		if Game.walker.is_finite():
			var to := Game.walker - from
			var along := Vector3(to.x, 0, to.z).dot(dir) / maxf(1.0 - dir.y * dir.y, 0.01)
			var at := from + dir * along
			var off := Vector2(at.x - Game.walker.x, at.z - Game.walker.z).length()
			if along > 0.2 and along - 0.2 < best[0] and off < 0.3 and at.y > Game.walker.y and at.y < Game.walker.y + 1.8:
				best = [along - 0.2, 31.0]
		return best
	return [FAR, Game.temperature]


func _process(delta: float) -> void:
	_update_cables()
	if rig.boards[0] == self:
		rig.poll()
		rig.update_ribbons()
	_show_looks(delta)
	_charge_tick += delta
	if _charge_tick > 1.0:
		_charge_tick = 0.0
		DriveParts.charge(self)
		for d in parts:
			if d.kind == "lipo" and looks.has(d.id) and not cables.is_empty() and looks[d.id].level < 1.0:
				sim.set_charge(d.id, looks[d.id].level + 0.02)


## Takes in what the simulation has to say. It speaks of all the boards of the rig.
func hear(s: Dictionary) -> void:
	looks = s.parts
	sending = s.sending
	meter = s.get("meter", NAN)
	for e in s.serial:
		if find(e[0]):
			var text: String = (logs.get(e[0], "") + e[1].get_string_from_utf8())
			logs[e[0]] = text.right(300000)
			serial.emit(e[0], e[1])
	for e in s.events:
		var d := find(e[0])
		if d.is_empty():
			continue
		if e[1] == "battery_short":
			d.input = 0.0  # its protection has cut it off
		elif e[1].ends_with("burnt") or e[1] == "chip_reversed":
			Game.puff(global_position, 1200.0)
		event.emit(e[0], e[1])
	for e in s.flashed:
		if find(e[0]):
			flashed.emit(e[0], e[1])


## A named bit of a part's model, or null.
func _bit(id: int, name_: String) -> Node3D:
	if not _bits.has(id):
		_bits[id] = {}
	var b: Dictionary = _bits[id]
	if not b.has(name_):
		b[name_] = _models[id].find_child(name_, true, false)
	return b[name_]


func _glow(id: int, name_: String, strength: float) -> void:
	var b := _bit(id, name_)
	if b:
		b.material_override.emission_energy_multiplier = strength


## Color LEDs: three bytes for each, on lenses called `names` with their number behind.
func _pixels(id: int, names: Array, frame: PackedByteArray) -> void:
	for i in names.size():
		var m: StandardMaterial3D = _bit(id, names[i]).material_override
		var c := Color8(frame[i * 3], frame[i * 3 + 1], frame[i * 3 + 2]) if frame.size() >= i * 3 + 3 else Color.BLACK
		m.emission = c
		m.albedo_color = Color(0.75, 0.75, 0.72).lerp(c, minf(c.get_luminance() * 4.0, 0.8))


func _show_looks(delta: float) -> void:
	for d in parts:
		var l: Dictionary = looks.get(d.id, {})
		var id: int = d.id
		if l.is_empty() or not _models.has(id):
			continue
		var m: Node3D = _models[id]
		var frame: PackedByteArray = l.get("frame", PackedByteArray())
		if Parts.INFO[d.kind].get("chip", false):
			_glow(id, "led", l.level * 5.0)
			_glow(id, "power", 3.0 if l.powered else 0.0)
			if d.kind in ["esp32s3", "esp32c6"]:
				_pixels(id, ["rgb"], frame)
			continue
		match d.kind:
			"led":
				_glow(id, "lens", l.level * 5.0)
				if l.broken:
					_bit(id, "lens").material_override.albedo_color = Color(0.08, 0.07, 0.06, 0.95)
				var light: OmniLight3D = _bit(id, "light")
				light.visible = l.level > 0.03
				light.light_energy = l.level * 0.06
			"rgbled":
				var c := Color.BLACK if frame.size() < 3 else Color8(frame[0], frame[1], frame[2])
				_bit(id, "lens").material_override.emission = c
				var light: OmniLight3D = _bit(id, "light")
				light.visible = c.get_luminance() > 0.02
				light.light_color = c
				light.light_energy = 0.07
			"seg7":
				for i in mini(frame.size(), 8):
					_glow(id, "seg%d" % i, frame[i] / 255.0 * 4.0)
			"ws2812":
				_pixels(id, range(8).map(func(i): return "px%d" % i), frame)
			"gps":
				# The module's lamp blinks once a second when it knows where it is.
				var on: bool = l.powered and l.level > 0.5 and fmod(Time.get_ticks_msec() / 1000.0, 1.0) < 0.12
				_glow(id, "power", 4.0 if on else 0.0)
			"oled":
				_show_screen(_bit(id, "screen"), frame)
			"lcd1602":
				_show_lcd(_bit(id, "screen"), frame)
			"tft":
				_show_tft(_bit(id, "screen"), frame, l.level)
				_glow(id, "power", 2.0 if l.powered else 0.0)
			"stepper", "nema17":
				_bit(id, "rotor").rotation.y = fposmod(-l.level, 1.0) * TAU
				# It sings at the speed of its steps.
				var steps := absf(l.level - _was.get(id, l.level)) * (2038.0 if d.kind == "stepper" else 200.0) / maxf(delta, 0.001)
				_was[id] = l.level
				_hum[id] = lerpf(_hum.get(id, 0.0), steps, 0.2)
				_buzz(id, m, _hum[id] if _hum[id] > 25.0 else 0.0, -32.0)
			"servo":
				_bit(id, "horn").rotation_degrees.y = l.level - 90.0
			"motor":
				_bit(id, "prop").rotate_y(clampf(l.level * delta, -0.4, 0.4) * TAU)
				_buzz(id, m, absf(l.level) * 3.0, -26.0)
			"pot":
				_bit(id, "knob").rotation_degrees.y = 135.0 - l.level * 270.0
			"encoder":
				_bit(id, "knob").rotation_degrees.y = -18.0 * l.level
				_glow(id, "power", 2.0 if l.powered else 0.0)
			"joystick":
				_bit(id, "stick").rotation_degrees = Vector3(axis(id, 1) * -22.0, 0, axis(id, 0) * -22.0)
				_glow(id, "power", 2.0 if l.powered else 0.0)
			"button":
				_bit(id, "cap").position.y = (4.0 if l.level > 0.5 else 4.7) * MM
			"switch":
				_bit(id, "slider").position.x = P + (1.3 if d.get("input", 0.0) > 0.5 else -1.3) * MM
			"keypad":
				for i in range(1, 17):
					_bit(id, "key%d" % i).position.y = (1.6 if i == roundi(l.level) else 2.5) * MM
			"psu":
				_bit(id, "volts").text = "%5.2f V" % l.volts if l.powered else "-- off --"
				_bit(id, "amps").text = "%5.3f A" % l.amps if l.powered else ""
				_bit(id, "limit").visible = l.powered and l.level > 0.5
			"ribbon":
				_bit(id, "plug").visible = not ribbon_of(id).is_empty()
			"relay":
				_glow(id, "power", 2.0 if l.powered else 0.0)
				_glow(id, "on", l.level * 3.0)
				if _was.get(id, 0.0) != l.level:
					_was[id] = l.level
					Sounds.play("click", m.global_position, -14.0, 1.4)
			"ireye":
				_glow(id, "power", 2.0 if l.powered else 0.0)
				_glow(id, "sees", 3.0 if l.powered and l.level > 0.5 else 0.0)
			"homebox":
				_glow(id, "power", 2.0 if l.powered else 0.0)
				for i in 4:
					_glow(id, ["light", "door", "blind", "bell"][i], 3.0 if l.powered and int(l.level) >> i & 1 else 0.0)
			"switchbox":
				_glow(id, "power", 2.0 if l.powered else 0.0)
				for i in 3:
					_glow(id, ["fan", "heat", "pump"][i], 3.0 if int(l.level) >> i & 1 else 0.0)
				if _was.get(id, 0.0) != l.level:
					_was[id] = l.level
					Sounds.play("click", m.global_position, -14.0, 1.1)
			"buzzer":
				_buzz(id, m, l.level)
			"hc05":
				# Quick blinks while it waits, two short ones when connected, slow ones for commands.
				var t := Time.get_ticks_msec() / 1000.0
				var lit := [false, fmod(t, 0.3) < 0.15, fmod(t, 2.0) < 0.1 or absf(fmod(t, 2.0) - 0.3) < 0.05, fmod(t, 2.0) < 1.0]
				_glow(id, "led", 4.0 if lit[clampi(roundi(l.level), 0, 3)] else 0.0)
				_glow(id, "power", 2.0 if l.powered else 0.0)
			"gearmotor", "motor380", "motor2212", "esc_car", "esc", "rc_rx", "rc_ibus", "drv8833", "botmotor", "motor2826", "esc_bot", "deck", "rtk", "toy_rx":
				DriveParts.animate(self, m, d, l)
			_:
				_glow(id, "power", 2.0 if l.powered else 0.0)


## The character display hands over its picture as it looks, back light and all.
func _show_lcd(quad: MeshInstance3D, frame: PackedByteArray) -> void:
	const W := 96
	const H := 18
	var h := hash(frame)
	if quad.get_meta("hash", -1) == h:
		return
	quad.set_meta("hash", h)
	var m: StandardMaterial3D = quad.material_override
	var lit := frame.size() == W * H * 3
	m.albedo_texture = ImageTexture.create_from_image(Image.create_from_data(W, H, false, Image.FORMAT_RGB8, frame)) if lit else null
	m.albedo_color = Color.WHITE if lit else Color(0.03, 0.05, 0.14)


## The colour display, as bright as the light behind it.
func _show_tft(quad: MeshInstance3D, frame: PackedByteArray, light: float) -> void:
	const W := 128
	const H := 160
	var m: StandardMaterial3D = quad.material_override
	var on := frame.size() == W * H * 3
	m.albedo_color = Color.WHITE * maxf(light, 0.04) if on else Color(0.02, 0.02, 0.025)
	m.albedo_color.a = 1.0
	var h := hash(frame) if on else 0
	if quad.get_meta("hash", 0) == h:
		return
	quad.set_meta("hash", h)
	if not on:
		m.albedo_texture = null
		return
	var img := Image.create_from_data(W, H, false, Image.FORMAT_RGB8, frame)
	if m.albedo_texture is ImageTexture:
		m.albedo_texture.update(img)
	else:
		m.albedo_texture = ImageTexture.create_from_image(img)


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


func _buzz(id: int, at: Node3D, hz: float, db := -14.0) -> void:
	if not is_instance_valid(_tones.get(id)):
		if hz <= 0.0:
			return
		var p := Beeper.new()
		# Shrill and small: no louder than this up close, yet heard across the field, and clearly
		# more in one ear than the other, so a lost rocket can be found by its beeping.
		p.volume_db = db
		p.max_db = db + 10.0
		p.unit_size = 12.0
		p.max_distance = 200.0
		p.attenuation_filter_db = 0.0
		p.panning_strength = 1.5
		at.add_child(p)
		_tones[id] = p
	_tones[id].note(hz)


# ---- drawing

func _build_pcb() -> void:
	var m := StandardMaterial3D.new()
	m.albedo_texture = PcbPicture.texture(which)
	m.roughness = 0.45
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	MeshKit.slab(self, size, 0.002, m, Vector3(0, TOP - THICK, 0))
	for x in [-1, 1]:
		for z in [-1, 1]:
			MeshKit.cyl(self, 0.0025, TOP - THICK, MeshKit.mat(Color(0.9, 0.9, 0.85)), Vector3(x * (size.x / 2 - 0.004), (TOP - THICK) / 2, z * (size.z / 2 - 0.004)))


func model(id: int) -> Node3D:
	return _models.get(id)


func _redraw() -> void:
	for m in _models.values():
		m.queue_free()
	_models.clear()
	_bits.clear()
	_tones.clear()
	_beside.clear()
	var mounted := DriveParts.places(self)
	for d in parts:
		var laid := as_laid(d)
		var m := Parts.build(laid)
		add_child(m)
		m.position = seat(d)
		var drawn := DriveParts.draw(self, m, laid, mounted)
		if BESIDE.has(d.kind) and not drawn:
			_draw_battery(m, laid)
		match d.kind:
			"servo" when not drawn: _draw_servo(m, d)
			"uno": _draw_uno(m)
			"keypad": _draw_keypad(m)
		if d.loose:
			m.position.y += 0.004
			m.rotation_degrees += Vector3(9, 5, 12)
		var pins := pins_of(d)
		_draw_joints(m, pins.keys().filter(func(n): return has_joint(d, n)).map(func(n): return hole_pos(pins[n].x, pins[n].y)))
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
			_draw_joints(m, [hole_pos(w.c, w.y), hole_pos(w.c2, w.y2)])
		_models[w.id] = m


## Solder at some points of the board, as part of the model `m`.
func _draw_joints(m: Node3D, at: Array) -> void:
	for p in at:
		MeshKit.cyl(m, 0.00095, 0.0009, MeshKit.mat(Color(0.82, 0.83, 0.85), 0.18, 0.95), m.transform.affine_inverse() * p + Vector3(0, 0.0004, 0), Vector3.ZERO, 0.0004, 10)


## A part as it would lie on a protoboard, for drawing it.
func as_laid(d: Dictionary) -> Dictionary:
	return d


## Where a part's first pin is.
func seat(d: Dictionary) -> Vector3:
	return hole_pos(d.c, d.y)


func has_joint(d: Dictionary, _pin: String) -> bool:
	return d.soldered


const BESIDE := {"lipo": Vector3(35, 6, 22), "batt9v": Vector3(48, 17, 26), "psu": Vector3(96, 42, 74), "motor": Vector3(21, 6, 21), "stepper": Vector3(66, 8, 36), "nema17": Vector3(43, 40, 43)}  # mm


## A battery around the point `at`.
static func battery_body(m: Node3D, kind: String, at: Vector3) -> void:
	if kind == "psu":
		PartModels.psu_body(m, at - Vector3(0, BESIDE.psu.y / 2, 0) * MM)
		return
	var size: Vector3 = BESIDE[kind] * MM
	MeshKit.box(m, size, MeshKit.mat(Color(0.72, 0.74, 0.76), 0.35, 0.6) if kind == "lipo" else MeshKit.mat(Color(0.08, 0.08, 0.1), 0.4), at).name = "battery"
	if kind == "lipo":
		MeshKit.box(m, Vector3(35.2, 6.2, 4) * MM, MeshKit.mat(Color(0.9, 0.75, 0.1), 0.5), at + Vector3(0, 0, -9.1) * MM)
		MeshKit.label(m, "3.7V 500mAh", at + Vector3(0, 3.2, 2) * MM, 4.0, Color(0.1, 0.1, 0.1))
	else:
		MeshKit.box(m, Vector3(14, 17.2, 26.2) * MM, MeshKit.mat(Color(0.8, 0.5, 0.1), 0.4, 0.5), at + Vector3(17.1, 0, 0) * MM)
		MeshKit.label(m, "9V", at + Vector3(-5, 8.8, 0) * MM, 12.0, Color(0.95, 0.95, 0.95))


## The middle of a free place beside the board for the body of a part, `body` in metres.
func room_beside(d: Dictionary, body: Vector3) -> Vector2:
	# Tall things stand behind the board: in front, they would be in the way of the work.
	var behind: bool = d.kind in ["psu", "nema17"]
	var left := -body.x / 2 if behind else -0.038
	for r in _beside.values():
		if (r.position.y < 0.0) == behind:
			left = maxf(left, r.end.x + 0.007)
	var ground := Rect2(left, size.z / 2 + 0.004, body.x, body.z)
	if behind:
		var gap := 0.075 if parts.any(func(o): return o.kind == "uno") else 0.014
		ground.position.y = -size.z / 2 - gap - body.z
	_beside[d.id] = ground
	return ground.get_center()


func _draw_battery(m: Node3D, d: Dictionary) -> void:
	# Lies beside the board with its leads running to the holes. So does a motor.
	var body: Vector3 = BESIDE[d.kind] * MM
	var ground := room_beside(d, body)
	var at := Vector3(ground.x, body.y / 2, ground.y) - m.position
	if d.kind == "motor":
		PartModels.motor_body(m, at - Vector3(0, body.y / 2, 0))
		_draw_leads(m, d, at + Vector3(0, 0.002, -0.01))
		return
	if d.kind in ["stepper", "nema17"]:
		var foot := at - Vector3(0, body.y / 2, 0)
		if d.kind == "nema17":
			PartModels.nema_body(m, foot)
			_draw_cable(m, d, foot + Vector3(0, 0.006, body.z / 2), ["blue", "red", "green", "black"])
		else:
			PartModels.stepper_body(m, foot)
			_draw_cable(m, d, foot + Vector3(-0.017, 0.004, -body.z / 2), ["orange", "yellow", "green", "blue", "red", "black"])
		return
	battery_body(m, d.kind, at)
	if d.has("used"):
		GadgetLook.cell_text(m, d)
	if d.kind == "psu":
		_draw_leads(m, d, at + Vector3(-0.024, 0.012 - body.y / 2, body.z / 2 + 0.006), 0.008)
	else:
		_draw_leads(m, d, at + Vector3(-body.x / 4, 0, -body.z / 2))


## The battery, supply or motor beside the board that covers a point, or -1.
func beside_at(local: Vector3) -> int:
	for id in _beside:
		if _beside[id].has_point(Vector2(local.x, local.z)):
			return id
	return -1


## A red and a black lead from a thing beside the board to its two holes.
func _draw_leads(m: Node3D, d: Dictionary, from: Vector3, apart := 0.002) -> void:
	var ends := [Vector3.ZERO, Vector3((d.c2 - d.c) * P, 0, (d.y2 - d.y) * P)]
	for i in 2:
		var a := from + Vector3(apart * i, 0, 0)
		var out := 0.012 if apart > 0.002 else -0.012
		var b: Vector3 = ends[i]
		var pts := PackedVector3Array()
		for k in 17:
			pts.append(a.bezier_interpolate(a + Vector3(0, 0.004, out), b + Vector3(0, 0.018, 0.004), b, k / 16.0))
		MeshKit.add(m, MeshKit.tube(pts, 0.0007, 8), MeshKit.mat(WIRE_COLORS["red" if i == 0 else "black"], 0.5))


## One wire for each pin of a thing beside the board, from the point `from` on its edge.
func _draw_cable(m: Node3D, d: Dictionary, from: Vector3, colors: Array) -> void:
	var turned := Basis(Vector3.UP, -m.rotation.y)
	var out := Vector3(0, 0.004, 0.012 if from.z + m.position.z < 0.0 else -0.012)
	var i := 0
	for p in Parts.INFO[d.kind].pins:
		var a := turned * (from + Vector3((i - (colors.size() - 1) / 2.0) * 0.0014, 0, 0))
		var b := Vector3(p[1] * P, 0.0025, 0)
		var pts := PackedVector3Array()
		for k in 17:
			pts.append(a.bezier_interpolate(a + turned * out, b + Vector3(0, 0.018, 0), b, k / 16.0))
		MeshKit.add(m, MeshKit.tube(pts, 0.0006, 6), MeshKit.mat(WIRE_COLORS[colors[i]], 0.5))
		i += 1


## A servo stands at the board's end, on its own cable.
func _draw_servo(m: Node3D, d: Dictionary) -> void:
	var body: Node3D = m.get_node("body")
	var z := clampf(m.position.z, -0.012, 0.012)
	var back := m.transform.affine_inverse()
	body.transform = back * Transform3D(Basis(Vector3.UP, PI / 2), Vector3(size.x / 2 + 0.009, -0.004, z))
	var colors := [Color(0.32, 0.17, 0.08), Color(0.8, 0.08, 0.06), Color(0.95, 0.5, 0.08)]
	var i := 0
	for h in pins_of(d).values():
		var a := hole_pos(h.x, h.y) + Vector3(0, 0.0025, 0)
		var b := Vector3(size.x / 2 + 0.003, 0.004, z + (i - 1) * 0.0013)
		var pts := PackedVector3Array()
		for k in 17:
			pts.append(back * a.bezier_interpolate(a + Vector3(0.002, 0.014, 0), b + Vector3(-0.012, 0.006, 0), b, k / 16.0))
		MeshKit.add(m, MeshKit.tube(pts, 0.00065, 8), MeshKit.mat(colors[i], 0.5))
		i += 1


## The Uno lies behind the board, on its ribbon.
func _draw_uno(m: Node3D) -> void:
	var flat := Node3D.new()
	flat.transform = m.transform.affine_inverse()
	m.add_child(flat)
	PartModels.uno_body(flat, Vector3(0, 0, -size.z / 2 - 0.034), m.transform * Vector3(6.5 * P, 9.0 * MM, 3 * P))


func _keypad_at() -> Vector3:
	return Vector3(-size.x / 2 - 0.03, 0, 0.004)


## The keypad lies to the left of the board, on a flat cable.
func _draw_keypad(m: Node3D) -> void:
	var flat := Node3D.new()
	flat.transform = m.transform.affine_inverse()
	m.add_child(flat)
	PartModels.keypad_body(flat, _keypad_at())
	for i in 8:
		var a := _keypad_at() + Vector3(0.023, 0.002, (i - 3.5) * 0.0013)
		var b := m.transform * Vector3(i * P, 3.0 * MM, 0)
		flat.add_child(PartModels._cord(a, b, 0.02, 0.0006, Color(0.35, 0.35, 0.37) if i else Color(0.8, 0.2, 0.15)))


## The keypad and its key, 1 to 16, at a point on the board's plane, or nothing.
func key_at(p: Vector3) -> Array:
	for d in parts:
		if d.kind == "keypad":
			var c := roundi((p.x - _keypad_at().x) / (11 * MM) + 1.5)
			var r := roundi((p.z - _keypad_at().z) / (12 * MM) + 1.5)
			if c >= 0 and c < 4 and r >= 0 and r < 4:
				return [d.id, r * 4 + c + 1]
	return []


# ---- saving

func to_save() -> Dictionary:
	var ps := []
	for d in parts:
		var c: Dictionary = d.duplicate()
		if d.kind in DriveParts.BATTERIES and looks.has(d.id):
			c.charge = looks[d.id].level
		ps.append(c)
	return {"size": which, "parts": ps, "wires": wires.duplicate(true)}


func from_save(s: Dictionary) -> void:
	parts = s.get("parts", [])
	wires = s.get("wires", [])
	for d in parts + wires:
		for k in ["id", "c", "y", "c2", "y2", "rot"]:
			if d.has(k):
				d[k] = int(d[k])  # JSON only knows floats
		next_id = maxi(next_id, d.id + 1)
	rebuild()
