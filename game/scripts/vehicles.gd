class_name Vehicles
extends Addon
## Frames in the garage: the kits they come in, what the player's hands do with them, the transmitter
## that steers them, and saving. Building on them happens in frame_editor.gd.

const GOODS := {
	"kit_car": {
		"name": "RC car, ready to drive", "price": 89.0, "mass": 1.6, "box": Vector3(0.36, 0.16, 0.24), "thing": true, "plan": "RC car",
		"about": "Built and wired, with battery and transmitter: put it down and drive. Everything on it can be taken off, moved and wired in another way.",
	},
	"kit_robot": {
		"name": "Robot on two wheels", "price": 42.0, "mass": 0.7, "box": Vector3(0.26, 0.14, 0.2), "thing": true, "plan": "Robot",
		"about": "Built and wired, but its chip is empty: upload the sketch robot, and it finds its way through the garage by itself.",
	},
	"kit_auto": {
		"name": "Self-driving car", "price": 74.0, "mass": 1.5, "box": Vector3(0.36, 0.16, 0.24), "thing": true, "plan": "Self-driving car",
		"about": "The RC car with an ESP32-C3 and a distance sensor in place of the receiver. Upload the sketch self_driving_car and stand back.",
	},
	"kit_drone": {
		"name": "Drone with four motors", "price": 149.0, "mass": 1.7, "box": Vector3(0.36, 0.18, 0.3), "thing": true, "plan": "Drone",
		"about": "Built and wired, with battery and transmitter, but its chip is empty: upload the sketch drone, and it holds its place, even in the wind.",
	},
	"kit_plane": {
		"name": "Plane, ready to fly", "price": 119.0, "mass": 1.6, "box": Vector3(0.62, 0.16, 0.26), "thing": true, "plan": "Plane",
		"about": "A foam wing of 1.2 m, with battery and transmitter. Put it on the gravel track in the field, give it full power, and pull up.",
	},
	"kit_autopilot": {
		"name": "Plane with an autopilot", "price": 129.0, "mass": 1.6, "box": Vector3(0.62, 0.16, 0.26), "thing": true, "plan": "Plane with an autopilot",
		"about": "The same plane with an ESP32-C3 on board, and with a transmitter. Upload the sketch plane, and it levels itself when you let go.",
	},
	"kit_bot": {
		"name": "Battle bot with a lifter", "price": 129.0, "mass": 1.5, "box": Vector3(0.34, 0.14, 0.28), "thing": true, "plan": "Battle bot",
		"about": "A beetle of aluminium, built and wired, with battery and transmitter. Its fork gets under others and tips them over. For the ring in the field.",
	},
	"kit_bot_disc": {
		"name": "Battle bot with a disc", "price": 149.0, "mass": 1.5, "box": Vector3(0.34, 0.14, 0.3), "thing": true, "plan": "Battle bot with a disc",
		"about": "The same floor with a steel disc in front that throws others into the air. It hits back as hard as it hits. With battery and transmitter.",
	},
	"kit_bot_chip": {
		"name": "Battle bot with a chip", "price": 135.0, "mass": 1.5, "box": Vector3(0.34, 0.14, 0.28), "thing": true, "plan": "Battle bot with a chip",
		"about": "The lifter with an ESP32-C3 and a distance sensor. Upload the sketch battle_bot: you drive, and it lifts the fork at the right moment. With battery and transmitter.",
	},
	"kit_bot_alone": {
		"name": "Battle bot on its own", "price": 139.0, "mass": 1.3, "box": Vector3(0.34, 0.14, 0.28), "thing": true, "plan": "Battle bot on its own",
		"about": "A heavy wedge with an ESP32-C3, a distance sensor and two infrared eyes that see where the floor ends. No transmitter: upload the sketch battle_bot_alone, and it fights by itself. With battery.",
	},
	"kit_mower": {
		"name": "Robot mower", "price": 169.0, "mass": 2.4, "box": Vector3(0.48, 0.2, 0.48), "thing": true, "plan": "Robot mower",
		"about": "Built and wired, with battery, transmitter and base station, but its chip is empty: upload the sketch mower. Show it a lawn once, and it mows it, lane by lane.",
	},
	"base_station": {
		"name": "Base station for RTK", "price": 49.0, "mass": 1.1, "box": Vector3(0.2, 0.14, 0.62), "thing": true,
		"about": "Stands outside on its tripod and tells RTK receivers within 500 m how wrong they are. That gets them down to a centimetre. Leave it where it is: moved, it finds a slightly different place.",
	},
	"transmitter": {
		"name": "Transmitter, 6 channels", "price": 26.0, "mass": 0.45, "box": Vector3(0.24, 0.12, 0.22), "thing": true,
		"about": "Two sticks that reach every receiver within 400 m. F switches it on, and the arrow keys or WASD move the sticks.",
	},
	"charger": {
		"name": "Charger for flight packs", "price": 12.0, "mass": 0.3,
		"about": "Charges 2S and 3S packs in less than a minute. Click a pack at the bench and put it on. The small cells charge from a USB cable and need none.",
	},
}
const SHELF := "Things that drive and fly"
const CRATE_AT := Vector3(1.72, 0, -2.72)

var frames: Array[Frame] = []
var senders: Array[Transmitter] = []
var editor: FrameEditor
var _gather_in := 0


static func info(goods: String) -> Dictionary:
	return GOODS.get(goods, Contraptions.GOODS.get(goods, Framing.info(goods)))


static func shelves() -> Dictionary:
	var robots := BotParts.pieces().keys()
	var runs := RunParts.pieces().keys()
	var out := Framing.shelves()
	for k in out:
		out[k] = out[k].filter(func(g): return not g in robots and not g in runs)
	return {SHELF: GOODS.keys()}.merged(out).merged({RunParts.SHELF: Contraptions.GOODS.keys() + runs}).merged({BotParts.SHELF: robots})


static func of(main_: Node) -> Vehicles:
	for a in main_.addons:
		if a is Vehicles:
			return a
	return null


func key() -> String:
	return "vehicles"


func start() -> void:
	editor = FrameEditor.new()
	editor.vehicles = self
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(editor)
	_crate(CRATE_AT)


## The box of odds and ends next to the bench, where new frames begin.
func _crate(at: Vector3) -> void:
	var wood := MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.09, "light_tone": Color(0.70, 0.56, 0.38), "dark_tone": Color(0.5, 0.38, 0.24)})
	var n := Node3D.new()
	n.position = at
	main.add_child(n)
	const S := Vector3(0.46, 0.26, 0.34)
	MeshKit.box(n, Vector3(S.x, 0.012, S.z), wood, Vector3(0, 0.012, 0))
	for s in [-1, 1]:
		MeshKit.box(n, Vector3(S.x, S.y, 0.012), wood, Vector3(0, S.y / 2, s * S.z / 2))
		MeshKit.box(n, Vector3(0.012, S.y, S.z), wood, Vector3(s * S.x / 2, S.y / 2, 0))
	for i in 9:
		var m := Node3D.new()
		m.position = Vector3(-0.17 + i * 0.042, 0.24 + 0.02 * (i % 3), 0.05 * ((i * 7) % 5 - 2))
		m.rotation_degrees = Vector3(62 + (i * 13) % 30, (i * 47) % 180, 8 * (i % 3))
		n.add_child(m)
		FrameLook.goods(m, ["tube_200", "plate_100", "tube_300", "wheel_65", "tube_200", "plate_60", "tube_100", "wheel_rc", "tube_200"][i])
	MeshKit.label(n, "FRAMES", Vector3(0, 0.13, S.z / 2 + 0.007), 60.0, Color(0.12, 0.09, 0.06), Vector3.ZERO)
	Usable.make(main, "frame parts", "start something new", S, at, func():
		if main.player.held:
			main.toast("Your hands are full.")
		else:
			editor.open(null))


func things() -> Array:
	return own() + senders


## The player's frames, without those of others who are here for a fight.
func own() -> Array:
	return frames.filter(func(f): return f.club == "")


func add_frame() -> Frame:
	var f := Frame.new()
	f.told.connect(func(t): main.toast(t, 9.0))
	main.add_child(f)
	frames.append(f)
	return f


func add_sender() -> Transmitter:
	var t := Transmitter.new()
	main.add_child(t)
	senders.append(t)
	return t


func drop_frame(f: Frame) -> void:
	frames.erase(f)
	if f.board:
		f.take_board()
	f.queue_free()


## One of ReadyMade, built and wired.
func make(which: String) -> Frame:
	var f := add_frame()
	ReadyMade.build(f, main.add_board(ReadyMade.plan(which).size), which)
	return f


func unpack(goods: String) -> Carryable:
	if goods == "transmitter":
		main.toast.call_deferred("Transmitter: E puts it down, F switches it on.", 6.0)
		return add_sender()
	if not GOODS.has(goods) or not GOODS[goods].has("plan"):
		return null
	var f := make(GOODS[goods].plan)
	if goods == "kit_mower":
		var base := RobotMowers.of(main).add_base()
		base.put_down.call_deferred(main.player.global_position + main.player.global_basis * Vector3(-0.6, 0.02, -0.35), main.player.rotation.y)
	if goods in ["kit_car", "kit_drone", "kit_plane", "kit_autopilot", "kit_mower", "kit_bot", "kit_bot_disc", "kit_bot_chip"]:
		var t := add_sender()
		t.global_position = main.player.global_position
		t.put_down.call_deferred(main.player.global_position + main.player.global_basis * Vector3(0.45, 0.02, -0.35), main.player.rotation.y)
		main.toast.call_deferred({
			"kit_car": "RC car: E puts it on the floor. Then take the transmitter next to you and press F.",
			"kit_bot": "Battle bot: E puts it on the floor. Take the transmitter next to you, press F, and hold Space for the fork.",
			"kit_bot_disc": "Battle bot: E puts it on the floor. Take the transmitter next to you and press F. Space starts the disc.",
			"kit_bot_chip": "Battle bot: put it on the floor with E, plug the USB cable in and upload the sketch battle_bot. The transmitter lies next to you.",
			"kit_drone": "Drone: put it on the floor with E, plug the USB cable in and upload the sketch drone. The transmitter lies next to you.",
			"kit_plane": "Plane: carry it to the gravel track behind the launch pad and put it down with E. Then come back for the transmitter.",
			"kit_mower": "Robot mower: put it on the floor with E, plug the USB cable in and upload the sketch mower. It says on top what to do next. The transmitter and the base station stand next to you.",
			"kit_autopilot": "Plane: put it on the floor with E, plug the USB cable in and upload the sketch plane. The transmitter lies next to you.",
		}[goods], 9.0)
	elif goods == "kit_bot_alone":
		main.toast.call_deferred("Battle bot: put it on the floor with E, plug the USB cable in and upload the sketch battle_bot_alone. Its battery is off: in the ring the referee switches it on.", 9.0)
	else:
		main.toast.call_deferred("%s: put it on the floor with E. Its board shows up in the Sketch program when the cable is plugged in." % GOODS[goods].name, 9.0)
	return f


# ---- the player's hands

## The piece of a frame that the player looks at.
func piece_at(f: Frame) -> Dictionary:
	var eye: Camera3D = main.player.cam
	var from := eye.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - eye.global_basis.z * Player.REACH, 2, [main.player.get_rid()])
	var hit: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or hit.collider != f:
		return {}
	var shape: Node = f.shape_owner_get_owner(f.shape_find_owner(hit.shape))
	return f.find(shape.get_meta("piece", 0))


func grab(_held: Carryable, at: Node3D) -> bool:
	if at is Frame and at.club:
		main.toast("That isn't yours: it belongs to %s." % Rivals.LIST[at.club].who)
		return true
	return false


func interact(held: Carryable, at: Node3D) -> bool:
	if at is Frame and at.club and not held is Transmitter:
		return grab(held, at)
	if held is Transmitter:
		held.switch_on(self)
		return true
	if at is Frame:
		if held is ProtoBoard and not held is CircuitBoard or held is CircuitBoard:
			if at.board:
				main.toast("There is a board on it already.")
				return true
			main.player.held = null
			editor.open(at, held)
			return true
		if held == null:
			if piece_at(at).get("kind", "") == "board":
				main.open_bench(at.board)
			elif not Contraptions.of(main).pull(at):
				editor.open(at)
			return true
	return false


func prompt(held: Carryable, at: Node3D, text: String) -> String:
	if held is Transmitter:
		return text + "      F  switch it on"
	if at is Frame and at.club:
		return at.title
	if at is Frame:
		if held is ProtoBoard:
			return text + ("" if at.board else "      F  mount it on the %s" % at.title)
		if held == null:
			return "%s:   E  pick up      F  %s" % [at.title, "wire its board" if piece_at(at).get("kind", "") == "board" else "work on it"]
	return text


# ---- what breaks off

func _physics_process(_delta: float) -> void:
	_gather_in -= 1
	if _gather_in <= 0:
		_gather_in = 4
		var free: Array[CraftSim] = []
		for f in frames:
			if f.loose():
				free.append(f.sim)
		CraftSim.gather(free)  # those that are close push each other
	for f in frames.duplicate():
		for g in f.fell:
			_drop(f, g[0], g[1])
		f.fell.clear()


func _drop(from: Frame, pieces: Array, joints: Array) -> void:
	var f := add_frame()
	f.title = "piece of the " + from.title if not from.title.begins_with("piece") else from.title
	f.torn_from = from.torn_from if from.torn_from else from.uid
	f.club = from.club
	var middle := Vector3.ZERO
	for p in pieces:
		middle += p.at.origin / pieces.size()
	for p in pieces:
		p.at.origin -= middle
		if p.has("part"):
			p.torn = true
		p.erase("link")
	for j in joints:
		j.at -= middle
	f.pieces = pieces
	f.joints = joints
	f.next_id = from.next_id
	f.rebuild()
	var at := from.sim.pose(from.sim.clock())
	f.global_transform = at * Transform3D(Basis(), middle)
	f.freeze = true
	var flung: Vector3 = pieces.reduce(func(sum, p): return sum + p.get("flung", Vector3.ZERO), Vector3.ZERO)
	pieces.map(func(p): p.erase("flung"))
	f._start(from.sim.velocity() + from.sim.spin().cross(at.basis * middle) + at.basis * flung, from.sim.spin())


## The pieces of a frame that lie about near it.
func debris(f: Frame) -> Array:
	return frames.filter(func(o): return o.torn_from == f.uid and o.global_position.distance_to(f.global_position) < 6.0)


## The pieces that a frame has lost.
func missing(f: Frame) -> Array:
	return [] if f.whole.is_empty() else f.whole.pieces.filter(func(o): return f.find(o.id).is_empty())


## Printed parts of a frame that broke in two, and that there are no others of in the drawers: goods to number.
func lacks(f: Frame) -> Dictionary:
	var out := FramePrints.broken(f, debris(f))
	for g in out.keys():
		if _spare(g, out[g]):
			out.erase(g)
		else:
			out[g] -= main.bank.count(g)
	return out


## What there is so many of in the drawers to take the place of a piece: the same, or a print of another color. Or "".
func _spare(goods: String, n := 1) -> String:
	return goods if main.bank.has(goods, n) else Prints.like(goods, main.bank, n)


func can_repair(f: Frame) -> bool:
	return not f.whole.is_empty() and (f.bag or debris(f) or FramePrints.broken(f, []) or missing(f).any(func(o): return _spare(o.kind) != "" or ScrapParts.another(o.kind)))


## Puts the pieces that `near` finds into a bag that hangs on their frame, and says how many. They go where it goes.
## What is bent, or a print that broke in two, only shows what has to be replaced.
func gather_up(f: Frame, near: Callable) -> int:
	var n := 0
	for d in frames.duplicate():
		if d.torn_from == f.uid and not d.held and near.call(d.global_position):
			for p in d.pieces:
				var old: Array = f.whole.get("pieces", []).filter(func(o): return o.id == p.id)
				if old:
					f.bag[p.id] = true if p.get("bent") or p.get("cut") and not old[0].get("cut") else false
					n += 1
			drop_frame(d)
	return n


## Puts everything back where it was before the crash. What lies too far away stays there. For what is bent, broken in
## two or gone it takes a new one from the drawers, if there is one.
func repair(f: Frame) -> int:
	var back := 0
	gather_up(f, func(at): return at.distance_to(f.global_position) < 6.0)
	for p in f.pieces.filter(func(q): return q.get("cut") and not f.whole.pieces.any(func(o): return o.id == q.id and o.get("cut"))):
		f.pieces.erase(p)  # what is left of a print
	var here := f.pieces.map(func(p): return p.id)
	var short := {}  # what it takes that isn't in the drawers, by kind: how many are missing
	var fresh := {}
	for old in missing(f):
		var good: bool = f.bag.has(old.id) and not f.bag[old.id]
		var other := _spare(old.kind)
		var used := ScrapParts.another(old.kind, old.get("used", {}).get("model", "")) if not good and other == "" else {}
		if used:  # nothing new, but the crate has one
			_put_used(f, old, UsedBox.here.take(used.uid))
			good = true
		if not good and other == "":
			short[old.kind] = short.get(old.kind, 0) + 1
			continue
		if not good:
			main.bank.take(other)
			old.kind = other
			old.erase("used")
			if f.board and old.get("part", 0):
				f.board.find(old.part).erase("used")
			fresh[old.kind] = fresh.get(old.kind, 0) + 1
		f.bag.erase(old.id)
		f.pieces.append(old.duplicate(true))
		here.append(old.id)
		back += 1
	var list := func(of: Dictionary) -> String:
		return ", ".join(of.keys().map(func(k): return ("%d x " % of[k] if of[k] > 1 else "") + Goods.title(k)))
	if short:
		main.toast.call_deferred("%s back in place. Bent or gone, and not in your drawers: %s." % [Ui.count(back, "piece"), list.call(short)], 10.0)
	elif fresh:
		main.toast.call_deferred("%s back in place. New from your drawers: %s." % [Ui.count(back, "piece"), list.call(fresh)], 8.0)
	f.joints = f.whole.joints.filter(func(j): return j.a in here and j.b in here).duplicate(true)
	if f.pieces.size() == f.whole.pieces.size():
		f.whole = {}
		f.bag = {}
	if f.board:
		for d in f.board.parts:
			if f.piece_of(d.id):  # torn off, or its plug shaken out
				d.erase("away")
				d.loose = false
	f.rebuild()
	if f.board:
		f.board.rebuild()
	Sounds.play("click", f.global_position)
	return back


## A used part takes the place of a piece that is bent or gone.
func _put_used(f: Frame, old: Dictionary, item: Dictionary) -> void:
	old.used = ScrapParts.used_of(item)
	var d: Dictionary = f.board.find(old.part) if f.board and old.get("part", 0) else {}
	if d:
		d.merge(UsedBox.to_part(item), true)


# ---- saving

func to_save() -> Variant:
	return {"frames": own().map(func(f):
		var d: Dictionary = f.to_save()
		d.xf = main._xf(f)
		d.board = main.boards.find(f.board) if f.board else -1
		return d), "senders": senders.map(func(t): return main._xf(t))}


func from_save(d: Variant) -> void:
	for s in d.get("frames", []):
		var at := int(s.get("board", -1))
		var f := add_frame()
		f.global_transform = main._to_xf(s.xf)
		f.from_save(s, main.boards[at] if at >= 0 and at < main.boards.size() else null)
		f._start(Vector3.ZERO)
	for s in d.get("senders", []):
		add_sender().global_transform = main._to_xf(s)
