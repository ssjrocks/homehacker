class_name Transmitter
extends Carryable
## The box with two sticks that steers whatever has a receiver. Switched on, the player stands still, the
## keys move its sticks, and the eyes follow what drives. The left hand's stick goes up and down and sticks
## where it is left only on things that fly.

const REACH := 400.0
const EASE := {"steer": 0.10, "gas": 0.22, "fly": 0.12}  ## seconds a stick takes to follow a key
const KEYS := {
	"car": "W S  gas      A D  steer      Shift  full power      C  camera      Tab  next receiver      F  switch off",
	"bot": "W S  drive      A D  turn      Shift  full power      Space  weapon      C  camera      Tab  next receiver      F  switch off",
	"plane": "W S  power, it stays      Arrows  roll, Down pulls the nose up      A D  rudder      Space  autopilot      C  camera      Tab  next      F  switch off",
	"mower": "W S A D  drive      Shift  faster      Space  show it an edge      G  mow      C  camera      Tab  next receiver      F  switch off",
	"drone": "Space  motors      W S  up and down      A D  turn      Arrows  lean and fly      Shift  faster      C  camera      Tab  next      F  switch off",
}

const TURN := 0.7  ## of what a robot could do: it turns on the spot faster than anybody can steer

var on := false
var sticks := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]  ## the channels, from -1 to 1
var board: ProtoBoard  ## with the receiver that it steers
var receiver := 0

var view := Callable()  ## where to look instead of at what drives: gives [place, metres that have to be in sight], or []
var waits := false  ## its sticks stay at rest, whatever the keys say

var _by: Vehicles
var _eye := Camera3D.new()
var _knobs := []
var _said: Label
var _keys_are: Label
var _layer: CanvasLayer
var _full := false
var _drive := Vector2.ZERO  ## a robot's steering and gas, before they are mixed
var _waits := 0.0  ## seconds that a speed controller has to see "off" first, before it starts
var _seen := Vector3.INF
var _mows := {}  ## by receiver, where the switch for mowing was left: it goes on without the transmitter


func _init() -> void:
	super()
	title = "transmitter"
	mass = 0.45
	hold_offset = Vector3(0, -0.24, -0.42)
	hold_turn = Vector3(35, 0, 0)
	add_shape(Vector3(0.18, 0.05, 0.14), Vector3(0, 0.025, 0))
	_build()


func _build() -> void:
	const MM := 0.001
	var dark := MeshKit.mat(Color(0.1, 0.105, 0.12), 0.5)
	MeshKit.slab(self, Vector3(178, 40, 130) * MM, 14 * MM, dark, Vector3.ZERO)
	MeshKit.slab(self, Vector3(150, 3, 100) * MM, 8 * MM, MeshKit.mat(Color(0.19, 0.2, 0.225), 0.4), Vector3(0, 39, 0) * MM)
	for x in [-1, 1]:
		MeshKit.cyl(self, 21 * MM, 2 * MM, MeshKit.mat(Color(0.03, 0.03, 0.035), 0.6), Vector3(x * 46, 42.5, -8) * MM)
		var k := Node3D.new()
		k.position = Vector3(x * 46, 38, -8) * MM
		add_child(k)
		MeshKit.cyl(k, 2.5 * MM, 26 * MM, MeshKit.mat(Color(0.8, 0.81, 0.83), 0.25, 0.95), Vector3(0, 14, 0) * MM)
		MeshKit.cyl(k, 5 * MM, 7 * MM, dark, Vector3(0, 28, 0) * MM)
		_knobs.append(k)
	MeshKit.box(self, Vector3(38, 1, 18) * MM, MeshKit.mat(Color(0.35, 0.45, 0.36), 0.2), Vector3(0, 42.6, 32) * MM)
	MeshKit.cyl(self, 4 * MM, 120 * MM, dark, Vector3(0, 58, -76) * MM, Vector3(-35, 0, 0))


func use_hint() -> String:
	return "switch it on"


## Everything with a receiver that is in reach, the nearest first.
func receivers() -> Array:
	var out := []
	for b in _by.main.boards:
		for d in b.parts:
			if d.kind in DriveParts.RECEIVERS and b.global_position.distance_to(global_position) < REACH:
				out.append([b, d.id])
	out.sort_custom(func(a, b): return a[0].global_position.distance_to(global_position) < b[0].global_position.distance_to(global_position))
	return out


func switch_on(by: Vehicles) -> void:
	_by = by
	var all := receivers()
	if all.is_empty():
		by.main.toast("Nothing with a receiver is in reach.", 5.0)
		return
	if not all.any(func(r): return r[0] == board and r[1] == receiver):
		board = all[0][0]
		receiver = all[0][1]
	on = true
	_rest()
	_seen = Vector3.INF
	by.main._set_mode("pilot")
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	Sounds.play("click", global_position)
	if _layer == null:
		_show_panel()
	_layer.visible = true
	by.main._toast.visible = false


func switch_off() -> void:
	on = false
	if is_instance_valid(board) and board.find(receiver):
		for i in 6:
			board.set_axis(receiver, i, 0.0)
		board.set_axis(receiver, 7, 0.0)
	_layer.visible = false
	for k in _knobs:
		k.rotation = Vector3.ZERO
	_by.main.player.cam.fov = Player.FOV
	_by.main._set_mode("walk")
	Sounds.play("click", global_position)


func _unhandled_input(e: InputEvent) -> void:
	if not on or not e is InputEventKey or not e.pressed or e.echo:
		return
	match e.physical_keycode:
		KEY_F, KEY_ESCAPE, KEY_E:
			switch_off()
		KEY_C:
			if _eye.current:
				_by.main.player.cam.make_current()
			else:
				_seen = Vector3.INF
				_eye.make_current()
		KEY_TAB:
			_next()
		KEY_SPACE when flies() == "bot" and not spins():
			pass  # it counts for as long as it is held, see _process
		KEY_SPACE when flies() != "car":
			sticks[4] = -sticks[4]
			Sounds.play("click", global_position)
		KEY_G when flies() == "mower":
			sticks[5] = -sticks[5]
			_mows[receiver] = sticks[5]
			Sounds.play("click", global_position)
		_:
			return
	get_viewport().set_input_as_handled()


func _next() -> void:
	var all := receivers()
	var now := all.find_custom(func(r): return r[0] == board and r[1] == receiver)
	board.set_axis(receiver, 7, 0.0)
	var to: Array = all[(now + 1) % all.size()] if all else [board, receiver]
	board = to[0]
	receiver = to[1]
	_rest()
	_seen = Vector3.INF


## All sticks in the middle, the switch off, and a plane's motor too.
func _rest() -> void:
	sticks.fill(0.0)
	_drive = Vector2.ZERO
	sticks[4] = -1.0
	if flies() == "bot":
		sticks[5] = -1.0
	if flies() == "plane":
		sticks[2] = -1.0
		_waits = 1.2
	elif flies() == "mower":
		sticks[5] = _mows.get(receiver, -1.0)


## "drone" when a propeller pushes it up, "plane" when it has wings, "mower" with a mowing deck, "bot" when each side has
## motors of its own that speed controllers for robots drive, otherwise "car".
func flies() -> String:
	var it := rides()
	if it is Frame:
		if it.pieces.any(func(p): return p.kind == "deck"):
			return "mower"
		for p in it.pieces:
			if Framing.of(p).has("prop") and absf(p.at.basis.y.y) > 0.7:
				return "drone"
		if it.pieces.any(func(p): return p.kind == "wing"):
			return "plane"
		if board.parts.any(func(d): return d.kind == "esc_bot"):
			return "bot"
	return "car"


## Its weapon turns for as long as it is switched on, unlike a fork or a hammer, which goes back when the key is let go.
func spins() -> bool:
	return board.parts.any(func(d): return d.kind == "motor2826")


## What the sticks of a robot with two sides do: the transmitter mixes gas and steering, so that channel 1 is the
## motors on the left and channel 2 those on the right.
static func mix(gas: float, turn: float) -> Array:
	var most := maxf(1.0, absf(gas) + absf(turn))
	return [(gas + turn) / most, (gas - turn) / most]


## What the sticks move: the frame, or the board alone.
func rides() -> Node3D:
	return board.get_parent() if board.get_parent() is Frame else board


func _ready() -> void:
	_eye.top_level = true
	_eye.fov = 60.0
	_eye.near = 0.02
	_eye.far = 1500.0
	add_child(_eye)


static func _keys(less: Array, more: Array) -> float:
	return float(more.any(Input.is_physical_key_pressed)) - float(less.any(Input.is_physical_key_pressed))


func _process(delta: float) -> void:
	if not on:
		return
	if not is_instance_valid(board) or board.find(receiver).is_empty() or _by.main.mode != "pilot":
		switch_off()
		return
	_full = Input.is_physical_key_pressed(KEY_SHIFT)
	var kind := flies()
	var thumbs := Gamepad.sticks(self, kind in ["car", "bot", "mower"])  # empty while the keys are used
	if thumbs:
		_by_thumbs(kind, thumbs, delta)
	elif kind == "drone":
		var much := 1.0 if _full else 0.6
		var want := [_keys([KEY_LEFT], [KEY_RIGHT]) * much, _keys([KEY_DOWN], [KEY_UP]) * much, _keys([KEY_S], [KEY_W]), _keys([KEY_A], [KEY_D]) * much]
		for i in 4:
			sticks[i] = move_toward(sticks[i], want[i], delta / EASE.fly)
	elif kind == "plane":
		var much := 1.0 if _full else 0.6
		var want := [_keys([KEY_LEFT], [KEY_RIGHT]) * much, _keys([KEY_DOWN], [KEY_UP]) * much, 0.0, _keys([KEY_A], [KEY_D])]
		for i in [0, 1, 3]:
			sticks[i] = move_toward(sticks[i], want[i], delta / EASE.fly)
		_waits -= delta
		if _waits < 0.0:
			sticks[2] = clampf(sticks[2] + _keys([KEY_S], [KEY_W]) * delta * 1.4, -1.0, 1.0)
	elif kind == "bot":
		var much := 1.0 if _full else 0.6
		var turn := _keys([KEY_A, KEY_LEFT], [KEY_D, KEY_RIGHT]) * much * TURN
		_drive.x = move_toward(_drive.x, turn, delta / (0.45 if absf(turn) > absf(_drive.x) else 0.08))  # a tap turns it a little
		_drive.y = move_toward(_drive.y, _keys([KEY_S, KEY_DOWN], [KEY_W, KEY_UP]) * much, delta / EASE.steer)
		_mix_bot()
	else:
		var steer := _keys([KEY_A, KEY_LEFT], [KEY_D, KEY_RIGHT]) * (0.4 if kind == "mower" else 1.0)
		var gas := _keys([KEY_S, KEY_DOWN], [KEY_W, KEY_UP]) * (1.0 if _full else 0.55)
		sticks[0] = move_toward(sticks[0], steer, delta / EASE.steer)
		sticks[1] = move_toward(sticks[1], gas, delta / EASE.gas)
	if waits:
		_rest()
	var near := board.global_position.distance_to(global_position) < REACH
	board.set_axis(receiver, 7, 1.0 if near else 0.0)
	for i in 6:
		board.set_axis(receiver, i, sticks[i])
	if kind in ["car", "mower"]:
		_knobs[1].rotation = Vector3(0, 0, -sticks[0] * 0.5)
		_knobs[0].rotation = Vector3(-sticks[1] * 0.5, 0, 0)
	elif kind == "bot":
		_knobs[1].rotation = Vector3(0, 0, -_drive.x * 0.5)
		_knobs[0].rotation = Vector3(-_drive.y * 0.5, 0, 0)
	else:
		_knobs[1].rotation = Vector3(-sticks[1] * 0.5, 0, -sticks[0] * 0.5)
		_knobs[0].rotation = Vector3(-sticks[2] * 0.5, 0, -sticks[3] * 0.5)
	_keys_are.text = KEYS[kind] if kind != "plane" or board.chips() else KEYS.plane.replace("Space  autopilot      ", "")
	_watch(delta)
	_said.text = state()


func _mix_bot() -> void:
	var both := mix(_drive.y, _drive.x)
	sticks[0] = both[0]
	sticks[1] = both[1]
	sticks[5] = 1.0 if Input.is_physical_key_pressed(KEY_SPACE) and not spins() else -1.0


## With a controller its sticks are the transmitter's, one to one. Keys jump from nothing to everything and are smoothed
## for that, thumbs aren't. `thumbs` are roll or steering, pitch, power and rudder. Pushed all the way is full power.
func _by_thumbs(kind: String, thumbs: Array, delta: float) -> void:
	match kind:
		"drone":
			for i in 4:
				sticks[i] = thumbs[i]
		"plane":
			for i in [0, 1, 3]:
				sticks[i] = thumbs[i]
			_waits -= delta
			if _waits < 0.0:
				sticks[2] = clampf(sticks[2] + thumbs[2] * delta * 1.4, -1.0, 1.0)  # it springs back, the power stays
		"bot":
			_drive = Vector2(thumbs[0] * TURN, thumbs[2])
			_mix_bot()
		_:
			sticks[0] = thumbs[0] * (0.4 if kind == "mower" else 1.0)
			sticks[1] = thumbs[2]


## Turns the head after what drives, or flies the camera behind it.
func _watch(delta: float) -> void:
	var it := rides()
	var at: Vector3 = it.global_position + Vector3(0, 0.03, 0)
	var smooth := 1.0 - exp(-delta * 7.0)
	if _eye.current:
		var back := it.global_basis.z
		back.y = 0.0
		var far := maxf(0.85, it.bounds().size.length() * 2.2) if it is Frame else 0.85
		var want := at + (back.normalized() if back.length() > 0.1 else Vector3.BACK) * far + Vector3(0, far * 0.45, 0)
		if not _seen.is_finite():
			_eye.global_position = want
		_eye.global_position = _eye.global_position.lerp(want, 1.0 - exp(-delta * 4.0))
		_eye.look_at(at + Vector3(0, 0.06, 0))
	else:
		var eye: Camera3D = _by.main.player.cam
		var seen: Array = view.call() if view.is_valid() else []
		var wide := 1.1
		if seen:
			at = seen[0]
			wide = seen[1]
		var to := at - eye.global_position
		var yaw := atan2(-to.x, -to.z)
		var pitch := atan2(to.y, Vector2(to.x, to.z).length())
		var p: Player = _by.main.player
		p.look(lerp_angle(p.rotation.y, yaw, smooth), lerpf(p.cam.rotation.x, clampf(pitch, -1.3, 1.3), smooth))
		# The eyes narrow on what is far away, as people's do.
		eye.fov = lerpf(eye.fov, clampf(rad_to_deg(2.0 * atan(wide / to.length())), 12.0, 58.0), 1.0 - exp(-delta * 3.0))
	_seen = at


# ---- on the screen

func _show_panel() -> void:
	_layer = CanvasLayer.new()
	add_child(_layer)
	var all := Control.new()
	all.mouse_filter = Control.MOUSE_FILTER_IGNORE
	all.theme = Ui.theme()
	_layer.add_child(all)
	all.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var bar := Ui.panel(all, Control.PRESET_CENTER_BOTTOM)
	_said = Ui.label(bar, "", 18)
	_said.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_keys_are = Ui.label(bar, KEYS.car, 14, Ui.DIM)
	_keys_are.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER


## One line about what is being steered.
func state() -> String:
	var it := rides()
	var out: String = it.title
	if not board.looks.has(receiver) or not board.looks[receiver].powered:
		return out + ":  its receiver has no power"
	if it is Frame:
		out += "   %.1f km/h" % (it.sim.velocity().length() * 3.6)
		if flies() == "bot":
			if spins():
				out += "   weapon %s" % ("on" if sticks[4] > 0.0 else "off")
		elif flies() == "mower":
			out += "   mows" if sticks[5] > 0.0 else "   learns this edge" if sticks[4] > 0.0 else ""
			for d in board.parts:
				if d.kind == "rtk" and board.looks.has(d.id):
					out += "   " + ["finds no satellites", "knows its place to a metre", "", "", "knows its place to a centimetre", "a base station helps, wait"][clampi(roundi(board.looks[d.id].level), 0, 5)]
		elif flies() != "car":
			out += "   %.1f m up" % maxf(it.global_position.y - it.stand, 0.0)
			out += "   motors %s" % ("on" if sticks[4] > 0.0 else "off") if flies() == "drone" else "   power %d %%" % roundi(sticks[2] * 50.0 + 50.0)
	for d in board.parts:
		if d.kind in DriveParts.BATTERIES and board.looks.has(d.id):
			out += "   battery %d %%" % roundi(board.looks[d.id].level * 100)
			break
	if board.global_position.distance_to(global_position) > REACH:
		out += "   out of reach"
	return out
