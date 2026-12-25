class_name Rig
extends RefCounted
## One circuit and the simulation that runs it: a protoboard on its own, or several that ribbon
## cables join. The first board of a rig keeps it going.

const REACH := 0.35  ## metres between two sockets
const STRANDS := 8

var sim := BoardSim.new()
var boards: Array[ProtoBoard] = []
var ribbons: Array[Dictionary] = []  ## of {a, b: the ids of the two sockets, cable, from, to}

var picture := {}  ## what an oscilloscope on it shows

var _carry := 0.0


func _init() -> void:
	sim.open(Paths.emulator(), Paths.chips(), Game.WIFI_SSID, Game.WIFI_PASSWORD)


## Runs a ribbon from one board's socket to another's. False when that can't be.
static func join(one: ProtoBoard, a: int, other: ProtoBoard, b: int) -> bool:
	var to := one.rig
	var from := other.rig
	if one == other or one.ribbon_of(a) or other.ribbon_of(b) or (to != from and to.boards.size() + from.boards.size() > BoardSim.BOARDS):
		return false
	if to != from:
		to._take_over(from, from.boards.duplicate(), from.ribbons)
		from.sim.close()
	var cable := Node3D.new()
	cable.top_level = true
	one.add_child(cable)
	to.ribbons.append({"a": a, "b": b, "cable": cable, "from": Transform3D(), "to": Transform3D()})
	to.rewire()
	to.update_ribbons()
	return true


## Takes away the ribbon at a socket. Boards that nothing joins any more get a circuit of their own.
func part(id: int) -> void:
	for r in ribbons.duplicate():
		if id in [r.a, r.b]:
			r.cable.queue_free()
			ribbons.erase(r)
	var left := boards.duplicate()
	while not left.is_empty():
		# Everything that can still be reached from the first board that is left.
		var group: Array[ProtoBoard] = [left.pop_front()]
		for b in group:
			for r in ribbons:
				for ends in [[r.a, r.b], [r.b, r.a]]:
					var far := owner_of(ends[1])
					if b.find(ends[0]) and far and not group.has(far):
						group.append(far)
						left.erase(far)
		if group[0] != boards[0]:
			var own := Rig.new()
			own._take_over(self, group, ribbons.filter(func(r): return group.any(func(b): return not b.find(r.a).is_empty())))
			own.rewire()
	rewire()


## Moves boards here from another rig, with their chips running on.
func _take_over(from: Rig, which: Array, cables: Array) -> void:
	from.poll()  # what the chips have said so far
	var ids := PackedInt64Array()
	for b in which:
		for d in b.parts:
			ids.append(d.id)
	from.sim.hand_over(sim, ids)
	for b in which:
		from.boards.erase(b)
		boards.append(b)
		b.rig = self
	for r in cables.duplicate():
		from.ribbons.erase(r)
		ribbons.append(r)


func owner_of(id: int) -> ProtoBoard:
	for b in boards:
		if not b.find(id).is_empty():
			return b
	return null


## The number of a hole for the simulation.
func hole(b: ProtoBoard, h: Vector2i) -> int:
	return boards.find(b) * BoardSim.HOLES + b.number(h)


## Pairs of holes that the ribbons join, as [board, hole, board, hole].
func _strands() -> Array:
	var out := []
	for r in ribbons:
		var a := owner_of(r.a)
		var b := owner_of(r.b)
		if a == null or b == null or a.find(r.a).loose or b.find(r.b).loose:
			continue
		var from := a.pins_of(a.find(r.a))
		var to := b.pins_of(b.find(r.b))
		for n in from:
			if a.joined(a.find(r.a), n) and b.joined(b.find(r.b), n):
				out.append([a, from[n], b, to[n]])
	return out


## Tells the simulation the layout of all its boards.
func rewire() -> void:
	var def := {"parts": [], "wires": []}
	for b in boards:
		DriveParts.join_up(b)
		for d in b.parts:
			if Parts.INFO[d.kind].has("contact"):
				continue  # a connector does nothing by itself, see CircuitBoard.number
			var pins := {}
			if not d.loose:
				var at := b.pins_of(d)
				for n in at:
					pins[n] = boards.find(b) * BoardSim.HOLES + b.pin_number(d, n, at[n])
				for s in _twins(b, d, at):
					def.wires.append({"a": pins[s[0]], "b": pins[s[1]]})
				for n in Parts.of(d).get("twins", {}):
					pins.erase(n)
				var plugs := DriveParts.plugs(b, d)
				for n in plugs:
					pins[n] = boards.find(b) * BoardSim.HOLES + plugs[n]
			def.parts.append({"id": d.id, "kind": d.kind, "value": float(d.get("value", 0.0)), "color": d.get("color", ""), "pins": pins, "place": boards.find(b)})
			if d.has("used") and d.used.fault:
				def.parts[-1].worn = {"fault": d.used.fault, "amount": d.used.amount}
		for w in b.wires:
			if not w.loose:
				def.wires.append({"a": hole(b, Vector2i(w.c, w.y)), "b": hole(b, Vector2i(w.c2, w.y2))})
	for s in _strands():
		def.wires.append({"a": hole(s[0], s[1]), "b": hole(s[2], s[3])})
	var err := sim.rewire(JSON.stringify(def))
	if err != "":
		push_error("rewire: " + err)


## Pads of a part that are joined inside it, as pairs of pin names, where both have contact.
static func _twins(b: ProtoBoard, d: Dictionary, at: Dictionary) -> Array:
	var twins: Dictionary = Parts.of(d).get("twins", {})
	return twins.keys().filter(func(n): return at.has(n) and b.joined(d, n) and b.joined(d, twins[n])).map(func(n): return [n, twins[n]])


## Everything a hole is connected to, through copper, jumper wires and ribbons: [part, pin name].
func net_at(on: ProtoBoard, h: Vector2i) -> Array:
	var strip := func(b: ProtoBoard, c: int, y: int) -> int:
		return boards.find(b) * BoardSim.HOLES + b.strip(Vector2i(c, y))
	var links := []
	for b in boards:
		for w in b.wires:
			if not w.loose:
				links.append([strip.call(b, w.c, w.y), strip.call(b, w.c2, w.y2)])
	for b in boards:
		for d in b.parts:
			var at := b.pins_of(d) if d.has("pack") or d.kind == "usb" else {}
			for s in _twins(b, d, at):
				links.append([strip.call(b, at[s[0]].x, at[s[0]].y), strip.call(b, at[s[1]].x, at[s[1]].y)])
	for s in _strands():
		links.append([strip.call(s[0], s[1].x, s[1].y), strip.call(s[2], s[3].x, s[3].y)])
	var seen := {strip.call(on, h.x, h.y): true}
	var grew := true
	while grew:
		grew = false
		for l in links:
			if seen.has(l[0]) != seen.has(l[1]):
				seen[l[0]] = true
				seen[l[1]] = true
				grew = true
	var out := []
	for b in boards:
		for d in b.parts:
			var at := b.pins_of(d)
			for n in at:
				if b.joined(d, n) and d.kind != "ribbon" and seen.has(strip.call(b, at[n].x, at[n].y)):
					out.append([d, String(n)])
	return out


# ---- running

func advance(delta: float) -> void:
	if boards[0].fed_by_rocket:
		return
	_carry += delta * 1000.0
	var ms := int(_carry)
	_carry -= ms
	var env := PackedFloat64Array()
	for b in boards:
		env.append_array(b.env())
	sim.advance(ms, env)


## Fetches what happened and tells every board.
func poll() -> void:
	var s := sim.poll()
	picture = s.get("scope", {})
	for b in boards.duplicate():
		b.hear(s)


## Redraws ribbons whose ends moved, and pulls out those that are too short.
func update_ribbons() -> void:
	for r in ribbons.duplicate():
		var a := owner_of(r.a)
		var b := owner_of(r.b)
		var from := a.ribbon_point(r.a) if a else Transform3D()
		var to := b.ribbon_point(r.b) if b else Transform3D()
		if a == null or b == null or from.origin.distance_to(to.origin) > REACH + 0.1:
			Sounds.play("click", from.origin, -8.0, 0.6)
			part(r.a)
			return
		if from.is_equal_approx(r.from) and to.is_equal_approx(r.to):
			continue
		r.from = from
		r.to = to
		_draw(r)


func _draw(r: Dictionary) -> void:
	for c in r.cable.get_children():
		c.queue_free()
	r.cable.global_transform = Transform3D.IDENTITY
	var a: Transform3D = r.from
	var b: Transform3D = r.to
	var lift := 0.012 + a.origin.distance_to(b.origin) * 0.3
	for i in STRANDS:
		var off := (i - (STRANDS - 1) / 2.0) * 0.00127
		var pts := MeshKit.arch(a * Vector3(off, 0, 0), b * Vector3(off, 0, 0), lift, 18)
		MeshKit.add(r.cable, MeshKit.tube(pts, 0.00066, 6), MeshKit.mat(Color(0.75, 0.12, 0.1) if i == 0 else Color(0.62, 0.63, 0.66), 0.55))
