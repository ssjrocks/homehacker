extends Job
## A gadget with a fault in it. The neighbour says what it does wrong, the player finds out why, and brings it back.
## Whoever gave it tries it out at the door: the circuit itself decides, however it was mended.

const NEAR := 4.0  ## metres from the door at which a gadget counts as brought back
const TABLE := Vector3(2.45, 0, 4.75)
const TOP := 0.72

## Each gadget: its parts and wires as in Builds, what it is for, and what can be wrong with it. A fault is
## [its name, how the neighbour tells of it, a hint after the first try, what it does to the plan]. That is a list of
## [what, which part or wire, value]: "turn" swaps the legs of a part, "set" gives it another value, "lose" takes away
## a wire, "loose" pulls it out a little, "flat" empties a battery, and "swap" exchanges two parts.
const GADGETS := {
	"lamp": {
		"name": "reading lamp", "who": ["greta", "mo"], "pays": 14.0, "try": "lamp",
		"about": "A switch, a resistor and a white LED on a 9 V battery.",
		"parts": [
			{"kind": "batt9v", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
			{"kind": "switch", "c": 6, "y": 4, "rot": 0},
			{"kind": "resistor", "c": 7, "y": 5, "c2": 13, "y2": 5, "value": 330.0},
			{"kind": "led", "c": 13, "y": 4, "c2": 14, "y2": 4, "color": "white"},
		],
		"wires": [[0, 4, 0, 0, "red"], [1, 4, 1, 1, "black"], [8, 3, 8, 0, "red"], [14, 5, 14, 1, "black"]],
		"faults": [
			["led", "I changed its little light myself, dear, and since then it stays dark.", "The LED sits the wrong way round: current only goes in at the long leg, A.", [["turn", 3]]],
			["wire", "The cat carried it around by one of its wires. Now it does nothing.", "One wire is missing. Follow the way from the battery's plus back to its minus.", [["lose", 3]]],
			["resistor", "Somebody at the market mended it. It glows, but one can't read by it.", "The resistor is far too large: 330 ohms are enough for one LED on 9 volts.", [["set", 2, 330000.0]]],
			["battery", "It got weaker and weaker, and then it went out.", "Everything is where it belongs. Measure the battery, and swap it for a fresh one.", [["flat", 0]]],
		],
	},
	"night": {
		"name": "night light", "who": ["mo", "priya"], "pays": 18.0, "try": "night",
		"about": "A light resistor and a transistor that switch an LED on in the dark.",
		"parts": [
			{"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
			{"kind": "resistor", "c": 5, "y": 4, "c2": 10, "y2": 4, "value": 22000.0},
			{"kind": "ldr", "c": 10, "y": 5, "c2": 12, "y2": 5},
			{"kind": "npn", "c": 16, "y": 4, "rot": 0},
			{"kind": "resistor", "c": 18, "y": 5, "c2": 23, "y2": 5, "value": 220.0},
			{"kind": "led", "c": 24, "y": 4, "c2": 23, "y2": 4, "color": "red"},
		],
		"wires": [[0, 4, 0, 0, "red"], [1, 4, 1, 1, "black"], [5, 3, 5, 0, "red"], [12, 3, 12, 1, "black"], [10, 3, 17, 3, "yellow"], [16, 3, 16, 1, "black"], [24, 3, 24, 0, "red"]],
		"faults": [
			["wire", "I dropped it down the stairs. Now it's dark day and night.", "A wire is missing: the transistor's E has to go to minus.", [["lose", 5]]],
			["swap", "I took it apart to clean it. Now it shines all day and goes out at night!", "The light resistor and the 22 k resistor have changed places, so it does the opposite.", [["swap", 1, 2]]],
			["led", "New LED, same darkness. What do they sell people these days?", "The LED sits the wrong way round.", [["turn", 5]]],
		],
	},
	"fan": {
		"name": "pocket fan", "who": ["mo"], "pays": 16.0, "try": "fan",
		"about": "A button and a motor, and a diode that catches the kick when the motor is switched off.",
		"parts": [
			{"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
			{"kind": "button", "c": 6, "y": 7, "rot": 0},
			{"kind": "diode", "c": 18, "y": 5, "c2": 14, "y2": 5},
			{"kind": "motor", "c": 14, "y": 3, "c2": 18, "y2": 3},
		],
		"wires": [[0, 4, 0, 0, "red"], [1, 4, 1, 1, "black"], [6, 4, 6, 0, "red"], [8, 4, 14, 4, "yellow"], [18, 4, 18, 1, "black"]],
		"faults": [
			["diode", "When I press it, it doesn't even twitch. Then the battery sulks for a while.", "The diode sits the wrong way round and joins plus to minus. Its ring, K, belongs to plus.", [["turn", 2]]],
			["wire", "It fell into the flour. I shook it, and something flew off.", "A wire is missing: the motor's minus goes nowhere.", [["lose", 4]]],
			["motor", "It blows backwards! My face stays hot and my neck gets cold.", "The motor's two wires have changed places.", [["turn", 3]]],
		],
	},
	"guard": {
		"name": "cellar light", "who": ["mo", "greta"], "pays": 20.0, "try": "guard",
		"about": "A motion sensor and a transistor that switch an LED on when somebody comes.",
		"parts": [
			{"kind": "lipo", "c": 0, "y": 3, "c2": 1, "y2": 3, "value": 500.0},
			{"kind": "pir", "c": 5, "y": 7, "rot": 0},
			{"kind": "resistor", "c": 6, "y": 4, "c2": 12, "y2": 4, "value": 1000.0},
			{"kind": "npn", "c": 11, "y": 6, "rot": 0},
			{"kind": "resistor", "c": 13, "y": 5, "c2": 19, "y2": 5, "value": 150.0},
			{"kind": "led", "c": 20, "y": 4, "c2": 19, "y2": 4, "color": "yellow"},
		],
		"wires": [[0, 4, 0, 0, "red"], [1, 4, 1, 1, "black"], [5, 3, 5, 0, "red"], [7, 3, 7, 1, "black"], [11, 3, 11, 1, "black"], [20, 3, 20, 0, "red"]],
		"faults": [
			["wire", "I walk past it and nothing happens. It used to say hello.", "The motion sensor has no plus: a wire is missing.", [["lose", 2]]],
			["resistor", "You have to bring a torch to see whether it's on.", "The resistor in front of the LED is far too large. 150 ohms were right.", [["set", 4, 150000.0]]],
			["led", "I put a new LED in. A cheap one, clearly.", "The LED sits the wrong way round.", [["turn", 5]]],
		],
	},
}

var what := ""  ## the gadget they talk about, a key of GADGETS
var fault := 0
var board: ProtoBoard  ## it, while the player works at it
var _told := false  ## the hint was given
var _trying := false


static func people() -> Array:
	return ["mo", "greta"]


func key() -> String:
	return "repair"


func title() -> String:
	return "Mend the " + g().name


func g() -> Dictionary:
	return GADGETS[what]


func f() -> Array:
	return g().faults[fault]


func pays() -> float:
	return g().pays


func ask() -> String:
	return "Can you mend my %s? %s" % [g().name, f()[1]]


func how() -> String:
	var it := "The %s is on the table by the door, or wherever you put it. %s Open it with F, find what is wrong, and bring it back." % [g().name, g().about]
	return it + (" A hint: " + f()[2] if _told else "")


func build() -> void:
	_think_of_one()
	var wood := MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.16, "light_tone": Color(0.6, 0.47, 0.32), "dark_tone": Color(0.42, 0.3, 0.19)})
	MeshKit.box(self, Vector3(0.9, 0.035, 0.55), wood, TABLE + Vector3(0, TOP - 0.018, 0))
	for x in [-1, 1]:
		for z in [-1, 1]:
			MeshKit.box(self, Vector3(0.045, TOP - 0.035, 0.045), wood, TABLE + Vector3(x * 0.4, TOP / 2 - 0.018, z * 0.23))
	MeshKit.solid(self, Vector3(0.9, TOP, 0.55), TABLE + Vector3(0, TOP / 2, 0))


## What broke next: whatever they own, one after the other, the easy faults first.
func _think_of_one() -> void:
	var mine := GADGETS.keys().filter(func(k): return who in GADGETS[k].who)
	what = mine[done % mine.size()]
	fault = (done / mine.size() + (0 if who == "greta" else 1)) % g().faults.size()
	_told = false


## The gadget as it was made, and then with its fault.
func plan() -> Array:
	var parts: Array = g().parts.duplicate(true)
	var wires: Array = g().wires.duplicate(true)
	for w in f()[3]:
		match w[0]:
			"turn":
				var d: Dictionary = parts[w[1]]
				var at := [d.c, d.y]
				d.c = d.c2
				d.y = d.y2
				d.c2 = at[0]
				d.y2 = at[1]
			"set": parts[w[1]].value = w[2]
			"flat": parts[w[1]].charge = 0.0
			"lose": wires[w[1]] = null
			"swap":
				var a: Dictionary = parts[w[1]]
				var b: Dictionary = parts[w[2]]
				for k in ["c", "y", "c2", "y2"]:
					var keep: int = a[k]
					a[k] = b[k]
					b[k] = keep
	return [parts, wires.filter(func(x): return x != null)]


func begin() -> void:
	board = hood.main.add_board()
	board.title = "%s's %s" % [me().short, g().name]
	var p := plan()
	for d in p[0]:
		board.add_part(d)
	for w in p[1]:
		board.add_wire(Vector2i(w[0], w[1]), Vector2i(w[2], w[3]), w[4])
	for d in board.parts + board.wires:
		d.soldered = true  # as it came out of the shop
	board.put_down(global_transform * (TABLE + Vector3(0, TOP, 0)), global_rotation.y)


## Parts of the gadget that aren't on it any more.
func missing() -> Array:
	var have := board.parts.map(func(d): return d.kind)
	var out := []
	for d in g().parts:
		if d.kind in have:
			have.erase(d.kind)
		else:
			out.append(Parts.INFO[d.kind].name)
	return out


func judge() -> Dictionary:
	if board == null:
		return {"wait": "Where did it go?"}
	if _trying:
		return {"wait": "One moment, I'm trying it."}
	var door := global_transform * Neighbourhood.DOOR
	if board.global_position.distance_to(door) > NEAR:
		return {"wait": "Bring me the %s when it works again, and I'll try it." % g().name}
	_try()
	return {"wait": "Let me try it."}


## Uses the gadget as its owner would, and looks at what it does.
func _try() -> void:
	_trying = true
	var works: float = await call("try_" + g()["try"])
	_trying = false
	if not on or board == null:
		return
	if works <= 0.0:
		_told = true
		hood.feel(who, -0.01)
		hood.say(who, "No, it still isn't right. My guess: " + f()[2], 13.0)
		return
	var gone := missing()
	var r := {"share": works, "says": "It works! Just as it did when it was new." if works >= 1.0 else "It does something again, but it was better once."}
	if gone:
		r.says += " But where is its %s?" % gone[0]
		r.share = works * 0.6
		r.bad = ["parts", "You kept a part of my %s." % g().name]
		r.mood = -0.1
	elif works >= 1.0:
		r.good = ["repair", "You mended my %s." % g().name]
	hood.settle(self, r)


func level(kind: String, nth := 0) -> float:
	var all := board.parts.filter(func(d): return d.kind == kind)
	if nth >= all.size():
		return 0.0
	var l: Dictionary = board.looks.get(all[nth].id, {})
	return 0.0 if l.get("broken", false) else l.get("level", 0.0)


func use_part(kind: String, v: float) -> void:
	for d in board.parts:
		if d.kind == kind:
			board.set_input(d.id, v)


func _pause(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## How well a light does what it should: bright when `lit`, dark when not.
func _score(lit: float, dark: float) -> float:
	return 0.0 if dark > 0.12 or lit < 0.15 else 1.0 if lit > 0.45 else 0.5


func try_lamp() -> float:
	use_part("switch", 1.0)
	await _pause(0.9)
	var a := level("led")
	use_part("switch", 0.0)
	await _pause(0.6)
	var b := level("led")
	return _score(maxf(a, b), minf(a, b))


func try_night() -> float:
	await _pause(0.6)
	var by_day := level("led")
	board.hand = "pocket"
	await _pause(0.9)
	var by_night := level("led")
	board.hand = ""
	return _score(by_night, by_day)


func try_guard() -> float:
	board.hand = "pir"
	await _pause(1.0)
	var lit := level("led")
	board.hand = ""
	return _score(lit, 0.0)


func try_fan() -> float:
	var still := absf(level("motor"))
	use_part("button", 1.0)
	await _pause(1.6)
	var turns := level("motor")
	use_part("button", 0.0)
	return 0.0 if turns < 0.12 or still > 0.05 else 1.0


func end() -> void:
	if board:
		var main: Node3D = hood.main
		if main.player.held == board:
			main.player.held = null
		if main._editor.visible and main._editor.board == board:
			main._set_mode("walk")
		main.boards.erase(board)
		board.sim.close()
		board.queue_free()
		board = null
	rest = 420.0
	_think_of_one()


func to_save() -> Variant:
	return {"what": what, "fault": fault, "told": _told, "board": hood.main.boards.find(board)}


func from_save(d: Variant) -> void:
	if GADGETS.has(d.what) and int(d.fault) < GADGETS[d.what].faults.size():
		what = d.what
		fault = int(d.fault)
		_told = d.told
	var i := int(d.board)
	if on and i >= 0 and i < hood.main.boards.size():
		board = hood.main.boards[i]
		board.title = "%s's %s" % [me().short, g().name]
	elif on:
		on = false
