class_name Lessons
extends RefCounted
## What the first steps teach: from an empty board to the first flight. Each step looks at what the player
## has really built, and says what is wrong with it. FirstSteps shows them, one at a time.
##
## A step is {id, part, title, text, where, done, why, point, said}. `part` counts in PARTS, and `where` is the
## main.mode it happens in, "" for on foot. `done` says whether it is, `why` what is in the way of it or "", and
## `said` is the word of praise after it. `point` gives what to point at: {control} on screen, {desk} on the
## computer, {holes} on the board, {at, name} out in the world.

const PARTS := ["First light", "First sketch", "First sensor", "First rocket"]
const PIN := "4"  ## where the LED goes, as in the sketches blink and night_light
const SENSE := "1"
const FULL := Vector2(0.35, 1.0)  ## litres of water that make a good first flight

var main: Node3D
var steps: Array
var height := 0.0  ## of the first flight

var _rise := 0.0  ## when the LED went on last, in seconds
var _periods := []  ## the last few times between
var _lit := false
var _changes := 0
var _dark_since := 0.0
var _saw_dark := false  ## the LED was off with light on the sensor
var _flew := {}
var _mine: ProtoBoard
var _found := ""  ## the sketch that the list was scrolled to


func _init(main_: Node3D) -> void:
	main = main_
	steps = [
		{"id": "bench", "part": 0, "title": "Go to the workbench", "where": "",
			"text": "Walk with [b]W A S D[/b] and look around with the mouse. A green board full of holes lies on the workbench. Put the white cross on it and press [b]F[/b].",
			"done": func(): return main.mode == "bench" and at_mine(), "why": _why_bench, "point": func(): return at_board(),
			"said": "This is a protoboard. Parts go into its holes."},
		{"id": "chip", "part": 0, "title": "Put a chip board in", "where": "bench",
			"text": "Click [b]ESP32-C3 SuperMini[/b] in the list on the left, then the marked hole. It is a tiny computer. The name of each pin is printed next to it.",
			"done": func(): return not chip().is_empty(), "why": _why_no_chip, "point": func(): return at_part("esp32c3", Vector2i(0, 6)),
			"said": "It sits across the middle, so each of its pins has a column of its own."},
		{"id": "resistor", "part": 0, "title": "Add a resistor", "where": "bench",
			"text": "The five holes of a column are joined inside the board. Click [b]Resistor[/b], then a hole in the column of pin [b]4[/b], then one in an empty column. A resistor holds the current back, or the LED would burn out.",
			"done": func(): return lamp().step != "resistor", "why": func(): return lamp().why, "point": _point_resistor,
			"said": "One leg at pin 4, the other in a free column."},
		{"id": "led", "part": 0, "title": "Add an LED", "where": "bench",
			"text": "An LED has a long leg and a short one, and current only goes in at the [b]long leg[/b]. Click [b]LED[/b], then the column where the resistor ends: that is the long leg. Then click the empty column next to it for the short one.",
			"done": func(): return lamp().step in ["wire", ""], "why": func(): return lamp().why, "point": _point_led,
			"said": "The long leg is at the resistor. That is the right way round."},
		{"id": "wire", "part": 0, "title": "Close the circle", "where": "bench",
			"text": "Current has to come back to where it started. Press [b]2[/b] for Wire. Click the column of the LED's short leg, then the column of [b]GND[/b]. GND is short for ground, and means minus.",
			"done": func(): return lamp().step == "", "why": func(): return lamp().why, "point": _point_wire,
			"said": "Pin 4, resistor, LED, GND: a circle for the current."},
		{"id": "cable", "part": 0, "title": "Plug it in", "where": "bench",
			"text": "Press [b]5[/b] for Cables and click the chip board. The USB cable to the laptop brings power, and soon your sketch.",
			"done": func(): return plugged(), "why": _why_circuit, "point": _point_cable,
			"said": "It has power. Now it needs to be told what to do."},

		{"id": "sketchbook", "part": 1, "title": "Open the Sketchbook", "where": "laptop",
			"text": "At the bottom of the laptop's screen, click [b]Sketchbook[/b], and then [b]blink[/b] in the list on the left. A sketch is a program for your chip.",
			"done": func(): return reading("blink"), "why": func(): return "", "point": func(): return at_sketch("blink"),
			"said": "This is a real program. You don't have to understand it all."},
		{"id": "upload", "part": 1, "title": "Upload your first sketch", "where": "laptop",
			"text": "What stands in [b]setup[/b] happens once, what stands in [b]loop[/b] again and again: LED on, wait, LED off, wait. Press [b]Upload[/b]. The laptop translates it for the chip and sends it through the cable.",
			"done": func(): return runs("blink"), "why": _why_upload.bind("blink"), "point": func(): return at_upload("blink"),
			"said": "Your sketch is in the chip, and stays there even without power."},
		{"id": "look", "part": 1, "title": "Go and look", "where": "bench",
			"text": "Look at the LED on your board.",
			"done": func(): return main.mode == "bench" and _changes >= 3 and lit_lately(), "why": _why_dark, "point": func(): return at_board(),
			"said": "It blinks! Your first circuit runs your first sketch."},
		{"id": "faster", "part": 1, "title": "Make it yours", "where": "laptop",
			"text": "[b]delay(500)[/b] waits for 500 thousandths of a second. It is in there twice. Make both of them [b]delay(100)[/b] and press [b]Upload[/b] again.",
			"done": _other_pace, "why": _why_same_pace, "point": func(): return at_upload("blink"),
			"said": "It blinks five times a second now. That was your own change."},

		{"id": "order", "part": 2, "title": "Buy a light sensor", "where": "laptop",
			"text": "Open the [b]Browser[/b] and go to the [b]Parts Bin[/b], the web shop. The [b]Light resistor[/b] is on the shelf Sensors. Press [b]Add[/b], and then [b]Order and pay[/b].",
			"done": func(): return ordered("ldr") or owned("ldr"), "why": _why_order, "point": _point_order,
			"said": "The van is on its way. It takes 40 seconds."},
		{"id": "parcel", "part": 2, "title": "Fetch the parcel", "where": "",
			"text": "It comes to the front door of the house, right next to the garage. Go out through the big door and turn left. [b]F[/b] opens the parcel, and what is in it goes to your drawers.",
			"done": func(): return owned("ldr"), "why": _why_parcel, "point": _point_parcel,
			"said": "Three light resistors, in your drawers."},
		{"id": "sensor", "part": 2, "title": "Put the light resistor in", "where": "bench",
			"text": "The more light falls on it, the more current it lets through. One leg goes into the column of [b]3V3[/b], which is plus, and the other into the column of pin [b]1[/b].",
			"done": func(): return not light().part.is_empty(), "why": _why_light, "point": _point_light,
			"said": "Which way round doesn't matter for this one."},
		{"id": "divider", "part": 2, "title": "Give it a partner", "where": "bench",
			"text": "The chip can only measure a voltage. A resistor of [b]10 k[/b] from pin [b]1[/b] to [b]GND[/b] makes one: high when it is bright, low when it is dark. Click [b]Resistor[/b], and choose 10 k on the right before you put it in.",
			"done": func(): return not partner().part.is_empty() and partner().why == "", "why": func(): return partner().why, "point": _point_partner,
			"said": "Now pin 1 can tell light from dark."},
		{"id": "night", "part": 2, "title": "Upload the night light", "where": "laptop",
			"text": "Open the sketch [b]night_light[/b] and press [b]Upload[/b]. Ten times a second it asks pin 1 how bright it is. Below 2000 it switches the LED on.",
			"done": func(): return runs("night_light"), "why": _why_upload.bind("night_light"), "point": func(): return at_upload("night_light"),
			"said": "Now the chip feels something."},
		{"id": "cover", "part": 2, "title": "Make it dark", "where": "bench",
			"text": "Press [b]1[/b] for Select and hold the mouse on the light resistor, as if your hand covered it.",
			"done": _covered, "why": _why_uncovered, "point": _point_cover,
			"said": "Dark, so the light comes on. You built something that reacts to the world."},

		{"id": "rocket", "part": 3, "title": "Get the rocket ready", "where": "rocket",
			"text": "The rocket is a soda bottle. Fill in [b]0.6 l[/b] of water: the air pushes it out below, and that drives the rocket up. Then take [b]100 g[/b] of clay for the nose. With its weight in front it flies straight.",
			"done": func(): return ready() == "", "why": func(): return ready() if main.mode == "rocket" or pad_or_hand() else "", "point": func(): return {"at": rocket().global_position + Vector3(0, 0.5, 0), "name": "the rocket"},
			"said": "Stable: it will fly nose first."},
		{"id": "pad", "part": 3, "title": "Carry it out", "where": "",
			"text": "Look at the rocket and pick it up with [b]E[/b]. Carry it to the launch pad out in the field, and press [b]E[/b] there to clamp it on.",
			"done": func(): return main.pad_rocket() != null, "why": _why_no_pad, "point": func(): return {} if main.player.held is RocketNode else {"at": rocket().global_position + Vector3(0, 0.5, 0), "name": "the rocket"},
			"said": "Clamped on, and tight."},
		{"id": "pump", "part": 3, "title": "Pump it up", "where": "",
			"text": "Follow the hose from the pad to the pump. Look at it and hold [b]F[/b], until the orange box shows [b]5 bar[/b].",
			"done": func(): return main.pad_rocket() != null and main.pad_rocket().gauge() >= 4.7, "why": _why_no_pressure, "point": func(): return {"at": World.LAUNCHER_AT + Vector3(0.45, 1.1, 0.1), "name": "the pump"},
			"said": "That is twice as much as in a car's tyre."},
		{"id": "launch", "part": 3, "title": "Launch!", "where": "",
			"text": "Look at the orange box and press [b]F[/b]. With [b]C[/b] you fly along.",
			"done": func(): return rocket().flying or _flew.has("height"), "why": _why_no_launch, "point": func(): return {"at": World.LAUNCHER_AT + Vector3(0, 1.1, 0), "name": "launch"},
			"said": "There it goes!"},
		{"id": "flight", "part": 3, "title": "Watch it fly", "where": "",
			"text": "Up as long as water comes out, and then on by itself.",
			"done": func(): return _flew.get("height", 0.0) >= 15.0, "why": _why_low, "point": func(): return {},
			"said": ""},
	]


func find(id: String) -> int:
	for i in steps.size():
		if steps[i].id == id:
			return i
	return -1


## The first step of a part.
func start_of(part: int) -> int:
	for i in steps.size():
		if steps[i].part == part:
			return i
	return 0


## The protoboard that all this happens on: one that was empty, so that nothing the player built before gets
## in the way. Null when there is none.
func board() -> ProtoBoard:
	var open: Variant = main._editor.board
	if is_instance_valid(open) and not open is CircuitBoard and open.parts.is_empty():
		_mine = open
	elif not is_instance_valid(_mine) or not _mine in main.boards:
		_mine = null
		for b in main.boards:
			if _mine == null and not b is CircuitBoard and b.parts.is_empty():
				_mine = b
	return _mine


func at_mine() -> bool:
	return board() != null and main._editor.board == board()


func number() -> int:
	return main.boards.find(board())


func set_number(n: int) -> void:
	_mine = main.boards[n] if n >= 0 and n < main.boards.size() else null


func _chip_on(b: ProtoBoard) -> Dictionary:
	for d in b.chips():
		var pins := b.pins_of(d)
		if not b is CircuitBoard and pins.has(PIN) and pins.has(SENSE) and pins.has("3V3"):
			return d
	return {}


## The chip on that board, or {}.
func chip() -> Dictionary:
	return _chip_on(board()) if board() else {}


func lamp() -> Dictionary:
	var c := chip()
	return {"resistor": {}, "led": {}, "end": [], "step": "resistor", "why": "First it takes a chip board. Click ESP32-C3 SuperMini on the left, then a hole near the left edge."} if c.is_empty() else Wiring.lamp(board(), c, PIN)


## The light resistor between plus and the pin that measures.
func light() -> Dictionary:
	return {"part": {}, "why": "There is no chip board on this board."} if chip().is_empty() else Wiring.between(board(), chip(), "ldr", "3V3", SENSE)


## The resistor that belongs to it.
func partner() -> Dictionary:
	if chip().is_empty():
		return light()
	var out := Wiring.between(board(), chip(), "resistor", SENSE, "GND", lamp().resistor)
	if out.part and (out.part.value < 4000.0 or out.part.value > 25000.0):
		out.why = "This resistor has %s. Click it with 1 Select, and choose 10 k on the right." % Parts.value_text(out.part.kind, out.part.value)
	elif out.part.is_empty() and Wiring.of_kind(board(), "resistor").size() < 2:
		out.why = ""  # it isn't there yet
	return out


func plugged() -> bool:
	var c := chip()
	return not c.is_empty() and board().cables.has(c.id) and board().looks.get(c.id, {}).get("powered", false)


## Whether the chip has this sketch in it.
func runs(sketch: String) -> bool:
	return chip().get("sketch", "") == sketch


func looks(d: Dictionary) -> Dictionary:
	return board().looks.get(d.id, {}) if d else {}


func owned(kind: String) -> bool:
	return main.bank.has(kind) or main.boards.any(func(b): return not Wiring.of_kind(b, kind).is_empty())


func ordered(kind: String) -> bool:
	return main.bank.orders.any(func(o): return o.goods.has(kind)) or main.parcels.any(func(p): return p.goods.has(kind))


func rocket() -> RocketNode:
	return main.rocket


func pad_or_hand() -> bool:
	return main.pad_rocket() != null or main.player.held is RocketNode


## What is wrong with the rocket, or "".
func ready() -> String:
	var r := rocket()
	if r.flying:
		return ""
	if not r.has_bottles():
		return "" if r.check().stability >= 1.0 else "It isn't stable yet. More clay in the nose helps."
	var full: float = r.design.stages[0].fill
	if full < 0.05:
		return "There is no water in it. Air alone is too light to push it far. Move the slider to about 0.6 l."
	if full < FULL.x:
		return "That is little water: it is gone after a moment. Move the slider to about 0.6 l."
	if full > FULL.y:
		return "That is so much water that hardly any room is left for the air, which does the pushing. 0.6 l is about right."
	if r.design.stages[0].fins < 3:
		return "It needs at least three fins to keep its nose in front."
	if not r.design.nose_cone:
		return "Give it the nose cone: the clay goes in there."
	return "" if r.check().stability >= 1.0 else "It may still weave or tumble. More clay in the nose makes it stable: take 100 g."


# ---- the LED, as the player sees it

## Watches the LED, all the time.
func watch(_delta: float) -> void:
	var b := board()
	var now := Time.get_ticks_msec() / 1000.0
	var led: Dictionary = {}
	if b:
		for d in Wiring.of_kind(b, "led"):
			led = d
			if b.looks.get(d.id, {}).get("level", 0.0) > 0.1:
				break
	var on: bool = led and b.looks.get(led.id, {}).get("level", 0.0) > 0.1
	if on != _lit:
		_lit = on
		_changes += 1
		if on:
			_periods.append(now - _rise)
			_periods = _periods.slice(-3)
			_rise = now
		else:
			_dark_since = now
	if b and b.hand == "" and not on and now - _dark_since > 0.4 and runs("night_light"):
		_saw_dark = true


func forget() -> void:
	_periods.clear()
	_changes = 0
	_saw_dark = false


func lit_lately() -> bool:
	return Time.get_ticks_msec() / 1000.0 - _rise < 4.0


## Its own pace instead of once a second. Two times in a row, as an upload stops it for a moment.
func _other_pace() -> bool:
	if _periods.size() < 3 or not lit_lately() or code("blink") == _example("blink"):
		return false
	return _periods.all(func(p): return p < 0.8) or _periods.all(func(p): return p > 1.6)


func _covered() -> bool:
	return _saw_dark and _lit and board().hand == "ldr" and Time.get_ticks_msec() / 1000.0 - _rise > 0.25


func landed(flight: Dictionary) -> void:
	_flew = flight
	height = flight.height


# ---- the computer

func desk() -> Desk:
	return main._using.desk if main._using else main.laptop.desk


func shows(app: String) -> bool:
	return main.mode == "laptop" and desk()._apps[app].visible


func reading(sketch: String) -> bool:
	return shows("Sketchbook") and desk().ide.sketch == sketch and not desk().ide._libraries.visible


## The text of a sketch, as it stands in the editor or in its file.
func code(sketch: String) -> String:
	var ide := desk().ide
	return ide._code.text if ide.sketch == sketch else FileAccess.get_file_as_string(ide._path(sketch))


func _example(sketch: String) -> String:
	return FileAccess.get_file_as_string("res://examples/%s/%s.ino" % [sketch, sketch])


# ---- what is in the way

func _why_bench() -> String:
	if main.player.held is ProtoBoard:
		return "You picked the board up, which is E. Press E again to put it down. F is for working on it."
	if main.player.held:
		return "You picked up the %s. E puts it down again." % main.player.held.title
	return "All your boards are in use. Take a new one off the pile between the drawers and the soldering station, and put it on the bench." if board() == null else ""


func _why_no_chip() -> String:
	if main.bank.has("esp32c3"):
		return ""
	return "There is no chip board left in your drawers. Order one at the laptop: Browser, Parts Bin."


## What keeps the LED from working, whatever step it is.
func _why_circuit() -> String:
	var c := chip()
	if c.is_empty():
		return lamp().why
	if looks(c).get("broken", false):
		return "The chip board has let its smoke out. Click it, and fit a new one. The Parts Bin sells them."
	var l := lamp()
	if l.step != "":
		return l.why if l.why else {"resistor": "There is no resistor at pin 4 any more.", "led": "There is no LED at the resistor any more.", "wire": "The LED's short leg has no way to GND any more."}[l.step]
	if looks(l.led).get("broken", false):
		return "The LED has burnt out, for good. Click it with 1 Select and fit a new one. Between pin 4 and the LED it needs a resistor of 220 ohm or more."
	return ""


func _why_dark() -> String:
	var why := _why_circuit()
	if why:
		return why
	if not plugged():
		return "Your board has no power. Plug the USB cable in again: 5 Cables, then click the chip board."
	if not runs("blink"):
		return "The sketch blink isn't in the chip. Upload it at the laptop."
	if lamp().resistor.value > 5000.0:
		return "The resistor is %s, so hardly any current gets through. Click it and choose 220 ohm." % Parts.value_text("resistor", lamp().resistor.value)
	return ""


func _why_upload(sketch: String) -> String:
	var ide := desk().ide
	if ide.busy:
		return ""
	if not plugged():
		return "The chip board isn't plugged in. At the bench: 5 Cables, then click it."
	if main.mode != "laptop" or not reading(sketch):
		return ""
	return _said_wrong(ide)


## What the compiler or the upload complained about, or "".
func _said_wrong(ide: AppIde) -> String:
	var said := ide._out.get_parsed_text()
	if said.contains("It didn't compile"):
		var hit := RegEx.create_from_string("\\.ino:(\\d+):\\d+: (?:fatal )?error: ([^\n]*)").search(said)
		return "The laptop doesn't understand your sketch%s. Often a ; or a bracket is missing, there or one line above. Ctrl+Z takes back what you typed." % (" at line %s" % hit.get_string(1) if hit else "")
	if said.contains("No board is connected"):
		return "The list next to Upload says \"not connected\". Choose the board on the cable there."
	if said.contains("isn't installed"):
		return "The compiler isn't on this computer yet. Below it says how to get it."
	return "The upload didn't work. Look at the orange or red line below, and press Upload again." if said.contains("Upload failed") or said.contains("was unplugged") else ""


func _why_same_pace() -> String:
	var ide := desk().ide
	if ide.busy:
		return ""
	if not plugged():
		return "The chip board isn't plugged in any more. At the bench: 5 Cables, then click it."
	if ide.sketch != "blink":
		return "This is the sketch %s. Click blink in the list on the left." % ide.sketch if shows("Sketchbook") else ""
	var wrong := _said_wrong(ide)
	if wrong and ide._code.text == ide._saved:
		return wrong
	if ide._code.text == _example("blink"):
		return ""
	if ide._code.text != ide._saved:
		return "Changed, but only here. The chip runs the old one until you press Upload."
	var waits := RegEx.create_from_string("delay\\((\\d+)\\)").search_all(ide._code.text).map(func(m): return m.get_string(1).to_int())
	if waits.size() == 2 and waits.reduce(func(a, n): return a + n) in range(800, 1600):
		return "That is still about once a second. Try smaller numbers, like 100."
	return _why_circuit()


func _why_order() -> String:
	var bank: Bank = main.bank
	if bank.basket.has("ldr"):
		return "It is in the basket. Now press Order and pay, on the right." if bank.money >= bank.basket_total() else "What is in the basket costs more than you have. Take something out again."
	return "" if bank.money >= Goods.price("ldr") else "You are out of money. The page Money in the manual says how to earn some."


func _why_parcel() -> String:
	if main.player.held is Parcel:
		return "Press F to open it."
	return "" if ordered("ldr") else "It isn't ordered yet. Go back to the Parts Bin, in the laptop's Browser."


func _why_light() -> String:
	var all := Wiring.of_kind(board(), "ldr") if board() else []
	if all.is_empty() or chip().is_empty():
		return "" if owned("ldr") else "You have no light resistor. The Parts Bin sells them, on the shelf Sensors."
	if Wiring.between(board(), chip(), "ldr", SENSE, "GND").part:
		return "It is between pin 1 and GND. Then light and dark are swapped. Drag the leg from GND to 3V3, with 1 Select."
	return light().why


func _why_uncovered() -> String:
	var why := _why_circuit()
	if why:
		return why
	if not plugged():
		return "Your board has no power. Plug the USB cable in again: 5 Cables, then click the chip board."
	if light().part.is_empty():
		return _why_light()
	if partner().part.is_empty() or partner().why:
		return partner().why if partner().why else "The 10 k resistor from pin 1 to GND is missing."
	if not runs("night_light"):
		return "The sketch night_light isn't in the chip. Upload it at the laptop."
	if not _saw_dark and _lit and board().hand == "" and Time.get_ticks_msec() / 1000.0 - _rise > 3.0:
		return "The LED is on already, so it is too dark here. In the sketch, make the number after DARK smaller, and upload it again."
	return ""


func _why_no_pad() -> String:
	var r := rocket()
	if main.player.held is RocketNode or main.player.held == null and r.global_position.distance_to(World.PAD_AT) > 6.0 and Game.clock >= 0.0 and r.global_position.z < 6.0:
		return ""
	if main.player.held:
		return "You are carrying the %s. E puts it down." % main.player.held.title
	return "It stands in the grass, not on the launch pad. Pick it up with E, look at the ring, and press E when it turns green."


func _why_no_pressure() -> String:
	if main.pad_rocket() == null:
		return "The rocket isn't on the pad any more. Pick it up with E, and clamp it on again."
	var bar: float = main.pad_rocket().gauge()
	if ready() != "" and bar < 0.1:
		return ready() + " Press F at the rocket to change that."
	return "Good, %.1f bar. Keep F pressed until it says 5." % bar if bar > 0.1 else ""


func _why_no_launch() -> String:
	if main.pad_rocket() == null and not rocket().flying:
		return "There is no rocket on the pad."
	return ""


## Why a flight didn't get far.
func _why_low() -> String:
	if not _flew.has("height") or _flew.height >= 15.0:
		return ""
	return "Only %.0f m high. That happens to everyone. Water, clay in the nose and 5 bar: then it goes over 40 m. Try it again." % _flew.height


## True after a flight that is worth another try.
func again() -> bool:
	return _flew.has("height") and _flew.height < 15.0


func try_again() -> void:
	_flew = {}


# ---- what to point at

func at_board() -> Dictionary:
	return {"at": board().global_position + Vector3(0, 0.05, 0), "name": "your board"} if board() else {}


func at_laptop() -> Dictionary:
	return {"at": main.laptop.global_position + Vector3(0, 0.3, -0.05), "name": "the laptop"}


## A part in the list on the left, and then the holes for it.
func at_part(kind: String, first: Vector2i, second := Vector2i(-1, -1)) -> Dictionary:
	var ed: BoardEditor = main._editor
	if not at_mine():
		return {}
	if ed.tool != "place" or ed.kind != kind:
		return {"control": ed._part_buttons[kind]}
	var h := first if ed._first.x < 0 else second
	return {"holes": [h]} if h.x >= 0 else {}


func at_tool(which: String, holes := []) -> Dictionary:
	var ed: BoardEditor = main._editor
	if not at_mine():
		return {}
	return {"control": ed._tool_buttons[which]} if ed.tool != which else {"holes": holes}


func _point_resistor() -> Dictionary:
	var b := board()
	if chip().is_empty() or lamp().why:
		return {}
	var from := Wiring.by_pin(b, chip(), PIN, 4)
	return at_part("resistor", from, Wiring.empty_near(b, main._editor._first if main._editor._first.x >= 0 else from, 7, 2))


func _point_led() -> Dictionary:
	var l := lamp()
	if l.step != "led" or l.why:
		return {}
	var b := board()
	var at := Wiring.by_pin(b, l.end[0], l.end[1], 5)
	return at_part("led", at, Wiring.empty_near(b, main._editor._first if main._editor._first.x >= 0 else at, 1))


func _point_wire() -> Dictionary:
	var l := lamp()
	if l.step != "wire" or l.why:
		return {}
	var from := Wiring.by_pin(board(), l.led, "K", 4)
	var to := Wiring.by_pin(board(), chip(), "GND", 4)
	return at_tool("wire", [from if main._editor._first.x < 0 else to])


func _point_cable() -> Dictionary:
	var c := chip()
	return {} if c.is_empty() or _why_circuit() else at_tool("cable", [Vector2i(-1, -1)]).merged({"part": c.id})


func _point_light() -> Dictionary:
	if chip().is_empty() or _why_light():
		return {}
	return at_part("ldr", Wiring.by_pin(board(), chip(), "3V3", 5), Wiring.by_pin(board(), chip(), SENSE, 5))


func _point_partner() -> Dictionary:
	if chip().is_empty() or partner().why:
		return {}
	var ed: BoardEditor = main._editor
	if ed.tool == "place" and ed.kind == "resistor" and ed._value != 10000.0:
		var pick := ed._inspect.find_children("*", "OptionButton", true, false)
		return {"control": pick[0]} if pick else {}
	return at_part("resistor", Wiring.by_pin(board(), chip(), SENSE, 3), Wiring.by_pin(board(), chip(), "GND", 3))


func _point_cover() -> Dictionary:
	var ed: BoardEditor = main._editor
	if not at_mine() or light().part.is_empty():
		return {}
	return {"control": ed._tool_buttons["select"]} if ed.tool != "select" else {"part": light().part.id}


func at_sketch(sketch: String) -> Dictionary:
	if not shows("Sketchbook"):
		return {"desk": desk()._buttons["Sketchbook"]}
	var files := desk().ide._files
	for i in files.item_count:
		if files.get_item_text(i) == sketch and desk().ide.sketch != sketch:
			var r := files.get_item_rect(i)
			var bar := files.get_v_scroll_bar()
			if _found != sketch:  # once: from then on the list is the player's to scroll
				_found = sketch
				if r.position.y < bar.value or r.end.y > bar.value + files.size.y:
					bar.value = r.get_center().y - files.size.y / 2
			r.position -= Vector2(0, bar.value)
			r = r.intersection(Rect2(Vector2.ZERO, files.size))
			return {"desk": files, "rect": Rect2(files.global_position + r.position, r.size)}
	return {}


func at_upload(sketch: String) -> Dictionary:
	var to := at_sketch(sketch)
	if to or desk().ide.busy:
		return to
	return {"desk": desk().ide._upload} if sketch != "blink" or not runs("blink") or desk().ide._code.text != desk().ide._saved else {}


func _point_order() -> Dictionary:
	if not shows("Browser"):
		return {"desk": desk()._buttons["Browser"]}
	var browser := desk().browser
	var shop: PageShop = browser._sites.get("partsbin")
	if shop == null or not shop.is_visible_in_tree():
		return {"desk": _button(browser, "Parts Bin")}
	if main.bank.basket.has("ldr"):
		return {"desk": _button(shop, "Order and pay")}
	var at := shop.shown().find("ldr")
	if at < 0:
		return {"desk": _button(shop, "Sensors")}
	var add := _button(shop._grid.get_child(at), "Add")
	if add:
		shop._scroll.ensure_control_visible(add)
	return {"desk": add}


func _button(n: Node, text: String) -> Button:
	for b in n.find_children("*", "Button", true, false):
		if b.text == text and b.is_visible_in_tree():
			return b
	return null


func _point_parcel() -> Dictionary:
	if main.player.held is Parcel:
		return {}
	var here: Array = main.parcels.filter(func(p): return p.goods.has("ldr"))
	if here:
		return {} if here[0].fresh else {"at": here[0].global_position + Vector3(0, 0.4, 0), "name": "your parcel"}  # a new one has a sign of its own
	var left: float = main.bank.orders.filter(func(o): return o.goods.has("ldr")).map(func(o): return o.left).max() if ordered("ldr") else 0.0
	return {"at": World.DOOR_AT + Vector3(0, 1.0, 0.5), "name": "front door" + ("\nthe van needs %d s" % ceili(left) if left > 0.0 else "")}
