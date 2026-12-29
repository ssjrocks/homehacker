class_name PadWords
extends Translation
## Names the controller's buttons instead of the keys, in every text on the screen. It is a "language" that is only there
## while the controller is in use: Godot asks it about each text it draws, and draws everything anew when it comes or goes.
## The texts themselves stay as they are, with the names of the keys.

## Texts that are about nothing but keys, by how they begin. {A} and so on are the names of the buttons.
const WHOLE := [
	["WASD walk, Shift run, ", "Left stick walk, press it or hold {LB} to run\n{A} jump, right stick look around, {LT} zoom\n{Y} pick up and put down, {X} use, {B} leave\n{RB} or D-pad turn furniture\n{VIEW} fly along with the rocket\nScooter: {RT} ride, {LT} brake, left stick, {X} off\nIn menus and at the laptop the left stick moves\na pointer, {A} clicks"],
]
## What a transmitter's sticks do, in the words of Transmitter.KEYS. In mode 1 power and pitch are on the other side.
const STICKS := [
	["W S  gas      A D  steer      Shift  full power", "Left stick  gas      Right stick  steer      or {RT} {LT} and the left stick",
		"Right stick  gas and steer      or {RT} {LT} and the left stick"],
	["W S  drive      A D  turn      Shift  full power", "Left stick  drive      Right stick  turn      or {RT} {LT} and the left stick",
		"Right stick  drive and turn      or {RT} {LT} and the left stick"],
	["W S  drive      A D  turn", "Left stick  drive      Right stick  turn      or {RT} {LT} and the left stick",
		"Right stick  drive and turn      or {RT} {LT} and the left stick"],
	["W S A D  drive      Shift  faster", "Left stick  drive      Right stick  steer", "Right stick  drive and steer"],
	["W S  power, it stays      Arrows  roll, Down pulls the nose up      A D  rudder", "Left stick  power, it stays, and rudder      Right stick  roll, back pulls the nose up",
		"Right stick  power, it stays, and roll      Left stick  rudder, back pulls the nose up"],
	["W S  up and down      A D  turn      Arrows  lean and fly      Shift  faster", "Left stick  up and down, turn      Right stick  lean and fly",
		"Right stick  up and down, lean sideways      Left stick  fly ahead and back, turn"],
]
## [what to look for, what stands there instead], the first ones first. The names of the keys come after them.
const PHRASES := [
	["W A S D(\\[/b\\])? and look around with the mouse", "the left stick$1 and look around with the right one"],
	["the arrow keys or WASD move the sticks", "the controller's sticks are its sticks"],
	["R or (the )?mouse wheel", "{RB} or the D-pad"],
	["mouse wheel  changes", "D-pad  changes"],
	["mouse wheel  ", "D-pad  "],
	["the wheel tilts", "the D-pad tilts"],
	["Right mouse button  look around      Wheel  closer", "Right stick  look around      {RT} {LT}  closer, further"],
	["Drag to look around", "Look around with the right stick"],
	["Drag to turn it, wheel to zoom", "Right stick to turn it, {RT} and {LT} to zoom"],
	["Wheel: zoom. Right button: move the picture", "{RT} and {LT}: zoom. Right stick: move the picture"],
	["Right button: start over", "{X}: start over"],
	["[Rr]ight-click", "{X}"],
	["Hold the mouse and sweep", "Hold {A} and sweep"],
	["Hold the mouse (on|over)", "Hold {A} $1"],
	["hold the mouse on", "hold {A} on"],
]
const KEYS := {
	"walk": {"E": "Y", "F": "X", "C": "VIEW", "R": "RB", "Space": "A", "Esc": "MENU"},
	"ride": {"E": "Y", "F": "X", "C": "VIEW", "R": "RB", "Space": "A", "Esc": "MENU"},
	"pilot": {"E": "Y", "F": "X", "C": "VIEW", "Space": "RB", "Esc": "B", "Tab": "Y", "G": "LB"},
	"point": {"E": "Y", "F": "X", "C": "VIEW", "Space": "A", "Esc": "B", "R": "RB", "Del": "Y", "T": "L3", "V": "L3", "X": "Y", "Ctrl+Z": "LB", "Ctrl+Y": "VIEW"},
}
## A single letter is only taken for a key where it can be nothing else: "E  pick up", "press E", "E puts it down".
const BEFORE := "(?<=[Pp]ress |[Pp]ress \\[b\\]|with |Keep |hold |which is )"
const AFTER := "(?=  \\S| (?:puts?|switches|records|rides|sits|takes|turns|does|again|at the|removes|goes|starts|is for|goes to|to skip)\\b)"

var where := "walk"
var _there := false
var _seen := {}  ## what was asked before, so that a text is only looked through once
var _phrases := []
var _key: RegEx


func _init() -> void:
	locale = "en"
	for p in PHRASES:
		_phrases.append([RegEx.create_from_string(p[0]), p[1]])
	_key = RegEx.create_from_string("%s(E|F|C|R|G|T|V|X|Del|Space|Esc|Tab|Ctrl\\+[ZY])\\b|(?<![\\w+'-])(?<!\\d )(E|F|C|R|G|T|V|X|Del|Space|Esc|Tab|Ctrl\\+[ZY])%s" % [BEFORE, AFTER])


func _get_message(text: StringName, _context: StringName) -> StringName:
	if not _seen.has(text):
		if _seen.size() > 3000:  # numbers that change all the time
			_seen.clear()
		_seen[text] = StringName(put(text))
	return _seen[text]


## The text with the controller's buttons in it.
func put(text: String) -> String:
	for w in WHOLE:
		if text.begins_with(w[0]):
			return _named(w[1])
	if where == "pilot":
		for s in STICKS:
			text = text.replace(s[0], s[pad_mode()])
	for p in _phrases:
		text = p[0].sub(text, p[1], true)
	var out := ""
	var at := 0
	for m in _key.search_all(text):
		var k := m.get_string(1) + m.get_string(2)
		if KEYS[where].has(k):
			out += text.substr(at, m.get_start() - at) + "{%s}" % KEYS[where][k]
			at = m.get_end()
	return _named(out + text.substr(at))


## Where the third column of STICKS is for mode 1, and the second one for mode 2.
static func pad_mode() -> int:
	var pad := Gamepad._it()
	return 2 if pad and pad.mode == 1 else 1


static func _named(text: String) -> String:
	var pad := Gamepad._it()
	if pad and "{" in text:
		for b in Gamepad.NAMES.xbox:
			text = text.replace("{%s}" % b, pad.name_of(b))
	return text


## Comes and goes with the controller.
func turn(yes: bool) -> void:
	if yes == _there:
		return
	_there = yes
	_seen.clear()
	if yes:
		TranslationServer.add_translation(self)
	else:
		TranslationServer.remove_translation(self)
	_tell()


## The same key is another button now.
func say_anew() -> void:
	_seen.clear()
	if _there:
		_tell()


static func _tell() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree and tree.root:
		tree.root.propagate_notification(Node.NOTIFICATION_TRANSLATION_CHANGED)

