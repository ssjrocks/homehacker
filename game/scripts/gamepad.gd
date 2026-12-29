class_name Gamepad
extends Addon
## Playing with a controller. Most of its buttons act as the keys the game already knows, so nothing else has to know
## about them. What a stick can do better than a key (how fast to walk, how far to push a transmitter's stick) is asked
## for here: walk(), sticks(), gas(). Where there is something to click, the left stick moves a pointer.
##
## A button is meant by its place: JOY_BUTTON_A is the lowest of the four, whatever is printed on it.

const MINE := 4242  ## the "device" of the clicks that come from here, to tell them from real ones. See is_mine()
const NAMES := {
	"xbox": {"A": "A", "B": "B", "X": "X", "Y": "Y", "LB": "LB", "RB": "RB", "LT": "LT", "RT": "RT", "L3": "L3", "R3": "R3", "VIEW": "View", "MENU": "Menu"},
	"playstation": {"A": "Cross", "B": "Circle", "X": "Square", "Y": "Triangle", "LB": "L1", "RB": "R1", "LT": "L2", "RT": "R2", "L3": "L3", "R3": "R3", "VIEW": "Share", "MENU": "Options"},
	"nintendo": {"A": "B", "B": "A", "X": "Y", "Y": "X", "LB": "L", "RB": "R", "LT": "ZL", "RT": "ZR", "L3": "L3", "R3": "R3", "VIEW": "Minus", "MENU": "Plus"},
}
const PULLED := 0.45  ## how far a trigger has to come to count as a button
const LOOK := Vector2(3.4, 2.3)  ## radians a second with the stick pushed all the way
const WHEEL := 0.10  ## seconds between two times that a button does something while it is held

static var on := false  ## the controller was used last, not the keyboard or the mouse
static var words := PadWords.new()
static var _all: Array[Gamepad] = []

## What the player can set.
var speed := 1.0  ## of looking
var dead := 0.15  ## how far a stick can be off its middle without meaning anything
var letters := "auto"  ## or one of NAMES
var inverted := false  ## looking: pushed ahead is down, as in a plane
var swapped := false  ## walk with the right stick, look with the left one
var shakes := true
var mode := 2  ## of the transmitter: 2 has the power on the left stick, 1 on the right one

var pointer: PadPointer
var keys: PadKeyboard
var page: PadPage
var shook := 0.0  ## how hard it shook last, for tests
var asked_for_keys := false  ## the player opened the keyboard, though there is no text to type into
var where := ""  ## "walk", "ride", "pilot" or "point"
var device := -1  ## the controller that was used last

var _state := {}  ## by device: {"axes": {axis: value}, "buttons": {button: true}}
var _doing := {}  ## by button (or "LT", "RT"): the key it holds down, or the name of what it does
var _keys := {}  ## that are held down from here
var _again := 0.0  ## until a held button turns the wheel once more
var _edge := 0.0  ## how long the look stick has been pushed all the way
var _nudge := 0.0  ## how far the mouse has moved lately
var _only := -1  ## in tests: listen to this device and to no other
var _races := false  ## a car is driven with the triggers
var _told := false  ## how to ride the scooter
var _away := false  ## somebody else has the keyboard, and probably the controller too


func key() -> String:
	return "gamepad"


func _enter_tree() -> void:
	_all.append(self)


func _exit_tree() -> void:
	_all.erase(self)
	if _all.is_empty() and on:
		on = false
		words.turn(false)


func start() -> void:
	var test := OS.get_environment("HH_PAD")
	if test:
		_only = test.to_int()
	pointer = PadPointer.new()
	pointer.pad = self
	add_child(pointer)
	keys = PadKeyboard.new()
	keys.pad = self
	add_child(keys)
	page = PadPage.new()
	page.pad = self
	add_child(page)
	Input.joy_connection_changed.connect(_plugged)
	# Godot would go through menus and lists with the controller itself, and then everything would happen twice.
	for a in InputMap.get_actions():
		for e in InputMap.action_get_events(a):
			if e is InputEventJoypadButton or e is InputEventJoypadMotion:
				InputMap.action_erase_event(a, e)


static func _it() -> Gamepad:
	return _all.back() if _all else null


# ---- what the rest of the game asks

## Where the player wants to walk: x to the right, y backwards, no longer than 1.
static func walk() -> Vector2:
	var it := _it()
	return it.stick(0, 1.15) if it and on and it.where == "walk" else Vector2.ZERO


## The sticks of a transmitter, by how far the thumbs push: roll or steering, pitch, power and rudder, each from -1 to 1.
## Empty while the keys are used. What `drives` can also be steered as in a racing game, with the triggers and the left stick.
static func sticks(of: Transmitter, drives: bool) -> Array:
	var it := _it()
	if it == null or not on or it.where != "pilot":
		return []
	it._sender = of
	return it._sticks(drives)


## On the scooter: how far the triggers for going and for braking are pulled, and which way the stick steers. Or nothing.
static func ride() -> Array:
	var it := _it()
	return [it.trigger(true), it.trigger(false), it.along(JOY_AXIS_RIGHT_X if it.swapped else JOY_AXIS_LEFT_X, 1.4)] if it and on and it.where == "ride" else []


## The trigger for a closer look is pulled.
static func zooms() -> bool:
	var it := _it()
	return it != null and on and it._doing.get("LT", "") is String and it._doing.get("LT", "") == "zoom"


# ---- the controller

func axis(a: JoyAxis) -> float:
	return _state.get(device, {}).get("axes", {}).get(a, 0.0)


func held(b: JoyButton) -> bool:
	return _state.get(device, {}).get("buttons", {}).has(b)


## The stick for walking (0) or the one for looking (1), without its dead zone. A curve above 1 gives finer control near the middle.
func stick(which: int, curve := 1.0) -> Vector2:
	if swapped:
		which = 1 - which
	var v := Vector2(axis(which * 2 as JoyAxis), axis(which * 2 + 1 as JoyAxis))
	return v.normalized() * pow(_live(v.length()), curve)


## The same for one direction alone, as a transmitter's stick needs it: a push forward that is a little off doesn't steer.
func along(a: JoyAxis, curve := 1.0) -> float:
	var v := axis(a)
	return signf(v) * pow(_live(absf(v)), curve)


## From the edge of the dead zone to just before the end, which worn sticks don't reach.
func _live(v: float) -> float:
	return clampf((v - dead) / (0.96 - dead), 0.0, 1.0)


func trigger(right: bool) -> float:
	return clampf((axis(JOY_AXIS_TRIGGER_RIGHT if right else JOY_AXIS_TRIGGER_LEFT) - 0.06) / 0.9, 0.0, 1.0)


## In mode 2 the left hand has power and rudder and the right one pitch and roll. In mode 1 power and pitch change hands.
func _sticks(drives: bool) -> Array:
	var l := Vector2(along(JOY_AXIS_LEFT_X, 1.4), -along(JOY_AXIS_LEFT_Y))
	var r := Vector2(along(JOY_AXIS_RIGHT_X, 1.4), -along(JOY_AXIS_RIGHT_Y))
	var out := [r.x, r.y, l.y, l.x] if mode == 2 else [r.x, l.y, r.y, l.x]
	if drives:
		var gas := trigger(true) - trigger(false)
		if gas != 0.0:
			_races = true
		elif absf(out[2]) > 0.5:
			_races = false
		if _races:  # and rolling along without gas it still steers
			out[2] = gas
			out[0] = l.x if absf(l.x) > absf(r.x) else r.x
	return out


## What the player calls this button.
func name_of(b: String) -> String:
	return NAMES[style()].get(b, b)


func style() -> String:
	if letters != "auto":
		return letters
	var n := Input.get_joy_name(device).to_lower() if device >= 0 else ""
	for w in ["nintendo", "switch", "joy-con", "joycon", "pro controller"]:
		if w in n:
			return "nintendo"
	for w in ["playstation", "dualshock", "dualsense", "sony", "ps3", "ps4", "ps5"]:
		if w in n:
			return "playstation"
	return "playstation" if n == "wireless controller" else "xbox"


func _input(e: InputEvent) -> void:
	if e is InputEventJoypadButton or e is InputEventJoypadMotion:
		get_viewport().set_input_as_handled()
	_listen(e)


func _listen(e: InputEvent) -> void:
	if e is InputEventJoypadButton or e is InputEventJoypadMotion:
		if _only >= 0 and e.device != _only or _away:
			return
		_hear(e)
	elif on and not is_mine(e):
		if e is InputEventKey and e.pressed or e is InputEventMouseButton and e.pressed:
			_use(false)
		elif e is InputEventMouseMotion:
			_nudge += e.screen_relative.length()
			if _nudge > 12.0:  # and not because somebody bumped into the table
				_use(false)


func _hear(e: InputEvent) -> void:
	var s: Dictionary = _state.get_or_add(e.device, {"axes": {}, "buttons": {}})
	if e is InputEventJoypadMotion:
		s.axes[e.axis] = e.axis_value
		if absf(e.axis_value) < 0.3:
			if e.device == device:
				_triggers()
			return  # a stick that never quite rests doesn't take over
	_take(e.device)
	if e is InputEventJoypadMotion:
		_triggers()
	elif e.pressed:
		s.buttons[e.button_index] = true
		_push(e.button_index)
	else:
		s.buttons.erase(e.button_index)
		_let_go(e.button_index)


## This controller is the one in the player's hands.
func _take(d: int) -> void:
	if d != device:
		_let_go_all()
		device = d
		words.say_anew()
	_use(true)


func _triggers() -> void:
	for t in ["LT", "RT"]:
		var v := axis(JOY_AXIS_TRIGGER_LEFT if t == "LT" else JOY_AXIS_TRIGGER_RIGHT)
		if v > PULLED and not _doing.has(t):
			_push(t)
		elif v < PULLED * 0.6 and _doing.has(t):
			_let_go(t)


func _plugged(d: int, there: bool) -> void:
	if there or not _state.has(d):
		return
	_state.erase(d)
	if d == device:
		var was := on
		_let_go_all()
		device = -1
		_use(false)
		if was:
			main.toast("The controller is gone. Mouse and keyboard work as always, and so does the controller once it is back.", 6.0)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_away = true  # whoever plays something else meanwhile shouldn't walk about in here
		_state.clear()
		_let_go_all()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		_away = false


## Changes between the controller and the keyboard: what the hints name, and which pointer there is.
func _use(yes: bool) -> void:
	_nudge = 0.0
	if on == yes:
		return
	on = yes
	if not yes:
		_let_go_all()
	words.turn(on)


# ---- what the buttons do

## What a button does here: a key that it holds down, something to call again and again while it is held, or the name of
## something else.
func _means(b: Variant) -> Variant:
	if b is int and b == JOY_BUTTON_START:
		return "keyboard" if where == "point" and main.mode != "menu" else KEY_ESCAPE
	if keys.open:
		match b:
			JOY_BUTTON_B: return "keyboard"
			JOY_BUTTON_X: return keys.stroke.bind(KEY_BACKSPACE)
			JOY_BUTTON_Y: return keys.stroke.bind(KEY_SPACE)
			JOY_BUTTON_LEFT_SHOULDER: return keys.stroke.bind(KEY_LEFT)
			JOY_BUTTON_RIGHT_SHOULDER: return keys.stroke.bind(KEY_RIGHT)
			"RT": return "enter"
			"LT": return "shift"
	match where:
		"walk", "ride":
			var p: Player = main.player
			match b:
				JOY_BUTTON_A: return KEY_SPACE
				JOY_BUTTON_X: return KEY_F
				JOY_BUTTON_Y: return KEY_E
				JOY_BUTTON_B: return KEY_ESCAPE if main._chase.current else KEY_F if p.ride else KEY_SPACE if p.chair else KEY_E if p.held else null
				JOY_BUTTON_BACK: return KEY_C
				JOY_BUTTON_RIGHT_SHOULDER: return KEY_R
				JOY_BUTTON_LEFT_SHOULDER: return KEY_SHIFT
				JOY_BUTTON_LEFT_STICK: return "run"
				JOY_BUTTON_DPAD_UP, JOY_BUTTON_DPAD_RIGHT: return pointer.wheel.bind(true)
				JOY_BUTTON_DPAD_DOWN, JOY_BUTTON_DPAD_LEFT: return pointer.wheel.bind(false)
				"LT": return "zoom" if where == "walk" else null
		"pilot":
			match b:
				JOY_BUTTON_A, JOY_BUTTON_RIGHT_SHOULDER: return KEY_SPACE  # with RB both thumbs stay on the sticks
				JOY_BUTTON_X: return KEY_F
				JOY_BUTTON_B: return KEY_ESCAPE
				JOY_BUTTON_Y: return KEY_TAB
				JOY_BUTTON_BACK: return KEY_C
				JOY_BUTTON_LEFT_SHOULDER: return KEY_G
		"point":
			match b:
				JOY_BUTTON_A: return "click"
				JOY_BUTTON_X: return "right click"
				JOY_BUTTON_B: return KEY_ESCAPE
				JOY_BUTTON_Y: return KEY_DELETE
				JOY_BUTTON_RIGHT_SHOULDER: return KEY_R
				JOY_BUTTON_LEFT_SHOULDER: return "undo"
				JOY_BUTTON_BACK: return "redo"
				JOY_BUTTON_LEFT_STICK: return KEY_T if main.mode == "frame" else KEY_V
				JOY_BUTTON_DPAD_UP: return pointer.jump.bind(Vector2.UP)
				JOY_BUTTON_DPAD_DOWN: return pointer.jump.bind(Vector2.DOWN)
				JOY_BUTTON_DPAD_LEFT: return pointer.jump.bind(Vector2.LEFT)
				JOY_BUTTON_DPAD_RIGHT: return pointer.jump.bind(Vector2.RIGHT)
	return null


func _push(b: Variant) -> void:
	where = _where()
	var does: Variant = _means(b)
	if does == null:
		return
	_doing[b] = does
	if does is int:
		press(does, true)
		return
	if does is Callable:
		does.call()
		_again = 0.35
		return
	match does:
		"run": press(KEY_SHIFT, not _keys.has(KEY_SHIFT))  # until the stick is let go
		"zoom": main.player.zooming = main.player.active
		"undo", "redo":
			keys.ctrl = true
			keys.stroke(KEY_Z if does == "undo" else KEY_Y)
			keys.ctrl = false
		"keyboard":
			asked_for_keys = not keys.open
			if keys.open:
				keys.put_away()
			else:
				keys.show_up()
				pointer.go_to(keys.box_of("g").get_center())
		"enter":
			keys.stroke(KEY_ENTER)
			if pointer.focus() is LineEdit:  # that was all of it
				keys.put_away()
		"shift": keys.shift = not keys.shift
		"click": pointer.button(MOUSE_BUTTON_LEFT, true)
		"right click": pointer.button(MOUSE_BUTTON_RIGHT, true)


func _let_go(b: Variant) -> void:
	if not _doing.has(b):
		return
	var does: Variant = _doing[b]
	_doing.erase(b)
	if does is int and not _doing.values().has(does):
		press(does, false)
	elif does is String and does == "click":
		pointer.button(MOUSE_BUTTON_LEFT, false)
	elif does is String and does == "right click":
		pointer.button(MOUSE_BUTTON_RIGHT, false)


func _let_go_all() -> void:
	for b in _doing.keys():
		_let_go(b)
	for k in _keys.keys():
		press(k, false)


## A key goes down or up, as if somebody had pressed it.
func press(k: Key, down: bool) -> void:
	if down == _keys.has(k):
		return
	if down:
		_keys[k] = true
	else:
		_keys.erase(k)
	send_key(k, down)


## An event of the keyboard. Its device has to be 0, or Godot's own actions (Enter, Backspace, the arrows) ignore it.
static func send_key(k: Key, down: bool, letter := 0, ctrl := false, shift := false) -> void:
	var e := InputEventKey.new()
	e.set_meta("controller", true)
	e.physical_keycode = k
	e.keycode = k
	e.unicode = letter if down else 0
	e.ctrl_pressed = ctrl
	e.shift_pressed = shift
	e.pressed = down
	Input.parse_input_event(e)


static func is_mine(e: InputEvent) -> bool:
	return e.device == MINE or e.has_meta("controller")


# ---- all the time

func _where() -> String:
	if get_tree().root.get_embedded_subwindows().any(func(w): return w.visible and w is AcceptDialog):
		return "point"
	match main.mode:
		"walk": return "ride" if main.player.ride else "walk"
		"pilot": return "pilot"
	return "point"


func _process(delta: float) -> void:
	_nudge = maxf(_nudge - delta * 30.0, 0.0)
	for w in get_tree().root.get_embedded_subwindows():  # an open list has all keys and buttons to itself
		if not w.window_input.is_connected(_listen):
			w.window_input.connect(_listen)
	var now := _where()
	if now != where:
		_let_go_all()
		where = now
		_races = false
		if now == "ride" and on and not _told:
			_told = true
			main.toast("%s  ride, further is faster      %s  brake, and then back      Left stick  steer      %s  get off" % [name_of("RT"), name_of("LT"), name_of("X")], 7.0)
		words.where = now
		if on:
			words.say_anew()
	if not on:
		return
	_again -= delta
	if _again < 0.0:
		_again = WHEEL
		for d in _doing.values():
			if d is Callable:
				d.call()
	if where in ["walk", "ride"]:
		_look(delta)
		if _keys.has(KEY_SHIFT) and not _doing.values().has(KEY_SHIFT) and stick(0).length() < 0.2:
			press(KEY_SHIFT, false)


## The right stick turns the head: slowly near the middle, faster after a moment at the edge, and with a steadier hand
## when there is something within reach.
func _look(delta: float) -> void:
	var p: Player = main.player
	if not p.active:
		return
	var s := stick(1, 1.9)
	_edge = minf(_edge + delta, 0.6) if absf(s.x) > 0.95 else 0.0
	if s == Vector2.ZERO:
		return
	var turn := s * LOOK * speed / p.zoom * delta
	turn.x *= 1.0 + _edge * 1.1
	if inverted:
		turn.y = -turn.y
	if p.target:
		turn *= 0.6
	p.look(p.rotation.y - turn.x, clampf(p._pitch - turn.y, -1.5, 1.5))


# ---- shaking

var _went := Vector3.ZERO
var _whose: Object
var _calm := 0.0
var _sender: Transmitter  ## the one the sticks were asked for last


## Feels hits and hard landings: whatever the player steers, or their own feet, that changes its speed at one blow.
func _physics_process(delta: float) -> void:
	_calm -= delta
	var what: Object = null
	var now := Vector3.ZERO
	match where:
		"walk":
			what = main.player
			now = Vector3(0, main.player.velocity.y, 0)  # legs stop when they like
		"ride":
			what = main.player.ride
			now = -main.player.ride.global_basis.z * main.player.ride.speed if what else now
		"pilot":
			if is_instance_valid(_sender) and is_instance_valid(_sender.board) and _sender.rides() is Frame:
				what = _sender.rides()
				now = what.sim.velocity()
	var blow := now.distance_to(_went) if what and what == _whose else 0.0
	_whose = what
	_went = now
	var least: float = {"walk": 5.0, "ride": 1.2, "pilot": 0.8}.get(where, INF)
	if on and blow > least and _calm < 0.0:
		_calm = 0.25
		shake(clampf(blow / least * 0.3, 0.3, 1.0))


## Lets the controller shake, from a tap (0) to a crash (1).
func shake(hard: float) -> void:
	shook = hard
	if shakes and on and device >= 0:
		Input.start_joy_vibration(device, hard * 0.6, hard * hard, 0.12 + 0.2 * hard)


# ---- saving

func to_save() -> Variant:
	return {"speed": speed, "dead": dead, "letters": letters, "mode": mode, "inverted": inverted, "swapped": swapped, "shakes": shakes}


func from_save(d: Variant) -> void:
	speed = clampf(d.get("speed", 1.0), 0.2, 3.0)
	dead = clampf(d.get("dead", 0.15), 0.02, 0.5)
	letters = d.get("letters", "auto") if d.get("letters", "auto") in NAMES else "auto"
	mode = 1 if d.get("mode", 2) == 1 else 2
	inverted = d.get("inverted", false)
	swapped = d.get("swapped", false)
	shakes = d.get("shakes", true)
