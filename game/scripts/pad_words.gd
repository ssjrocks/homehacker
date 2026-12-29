class_name PadWords
extends Translation
## Names the controller's buttons instead of the keys, in every text on the screen. It is a "language" that is only there
## while the controller is in use: Godot asks it about each text it draws, and draws everything anew when it comes or goes.
## The texts themselves stay as they are, with the names of the keys.

## Texts that are about nothing but keys, by how they begin. {A} and so on are the names of the buttons.
const WHOLE := [
	["WASD walk, Shift run, ", "Left stick walk, press it or hold {LB} to run\n{A} jump, right stick look around, {LT} zoom\n{Y} pick up and put down, {X} use, {B} leave\n{RB} or D-pad turn furniture\n{VIEW} fly along with the rocket\nIn menus and at the laptop the left stick moves\na pointer, {A} clicks"],
]
## [what to look for, what stands there instead], the first ones first. The names of the keys come after them.
const PHRASES := [
	["W A S D(\\[/b\\])? and look around with the mouse", "the left stick$1 and look around with the right one"],
	["the arrow keys or WASD move the sticks", "the controller's sticks are its sticks"],
	["R or (the )?mouse wheel", "{RB} or the D-pad"],
	["mouse wheel  changes", "D-pad  changes"],
	["mouse wheel  ", "D-pad  "],
	["the wheel tilts", "the D-pad tilts"],
]
const KEYS := {
	"walk": {"E": "Y", "F": "X", "C": "VIEW", "R": "RB", "Space": "A", "Esc": "MENU"},
	"ride": {"E": "Y", "F": "X", "C": "VIEW", "R": "RB", "Space": "A", "Esc": "MENU"},
	"pilot": {"E": "Y", "F": "X", "C": "VIEW", "Space": "A", "Esc": "B"},
	"point": {"E": "Y", "F": "X", "C": "VIEW", "Space": "A", "Esc": "B"},
}
## A single letter is only taken for a key where it can be nothing else: "E  pick up", "press E", "E puts it down".
const BEFORE := "(?<=[Pp]ress |[Pp]ress \\[b\\]|with |Keep |hold |which is )"
const AFTER := "(?=  \\S| (?:puts?|switches|records|rides|sits|takes|turns|does|again|at the|removes|goes|starts|is for)\\b)"

var where := "walk"
var _there := false
var _seen := {}  ## what was asked before, so that a text is only looked through once
var _phrases := []
var _key: RegEx


func _init() -> void:
	locale = "en"
	for p in PHRASES:
		_phrases.append([RegEx.create_from_string(p[0]), p[1]])
	_key = RegEx.create_from_string("%s(E|F|C|R|Space|Esc)\\b|(?<![\\w+'-])(?<!\\d )(E|F|C|R|Space|Esc)%s" % [BEFORE, AFTER])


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

