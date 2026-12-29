class_name LibraryPage
extends VBoxContainer
## Sketchbook's library manager: finds Arduino libraries, installs them with arduino-cli in a folder
## of the game's own, and opens their examples.

signal opened(folder: String)  ## an example, to copy into the sketches
signal closed

const MOST := 40  ## results shown
## What most people use for the parts in the shop.
const FOR := {
	"ads1115": "Adafruit ADS1X15", "bh1750": "BH1750", "bmp280": "Adafruit BMP280 Library", "compass": "Adafruit HMC5883 Unified",
	"dht22": "DHT sensor library", "ds18b20": "DallasTemperature", "ds3231": "RTClib", "encoder": "Encoder", "gps": "TinyGPSPlus", "rtk": "TinyGPSPlus",
	"hc595": "ShiftRegister74HC595", "hcsr04": "NewPing", "ina219": "Adafruit INA219", "keypad": "Keypad", "lcd1602": "LiquidCrystal I2C", "lora": "LoRa",
	"mlx90614": "Adafruit MLX90614 Library", "mpu6050": "Adafruit MPU6050", "nema17": "AccelStepper", "nrf24": "RF24", "oled": "Adafruit SSD1306",
	"seg7": "SevSeg", "servo": "ESP32Servo", "sht31": "Adafruit SHT31 Library", "stepper": "AccelStepper",
	"tcs34725": "Adafruit TCS34725", "tft": "Adafruit ST7735 and ST7789 Library", "ws2812": "Adafruit NeoPixel",
}

var busy := false
var installed := {}  ## name to {version, sentence, author, examples}
var found: Array = []  ## of {name, version, sentence, author, needs}

var _find := LineEdit.new()
var _part := OptionButton.new()
var _list := VBoxContainer.new()
var _said: Label
var _thread: Thread
var _searched := ""
var _next := Callable()  ## a search asked for while something else was still going on


func _ready() -> void:
	var top := HBoxContainer.new()
	add_child(top)
	Ui.button(top, "Back to the sketch", func(): closed.emit())
	_find.placeholder_text = "A part or a library, for example DS18B20"
	_find.size_flags_horizontal = SIZE_EXPAND_FILL
	_find.text_submitted.connect(func(_t): search(_find.text))
	top.add_child(_find)
	Ui.button(top, "Search", func(): search(_find.text))
	_part.focus_mode = FOCUS_NONE
	_part.fit_to_longest_item = false
	_part.custom_minimum_size.x = 250
	_part.add_item("For a part from the shop...")
	for k in Parts.ORDER:
		if FOR.has(k):
			_part.add_item(Parts.INFO[k].name)
			_part.set_item_metadata(-1, k)
	_part.item_selected.connect(func(i):
		_part.select(0)
		if i > 0:
			_find.text = FOR[_part.get_item_metadata(i)]
			search(_find.text))
	top.add_child(_part)
	Ui.button(top, "Installed", show_installed, "What you have")
	_said = Ui.label(self, "", 14, Ui.DIM)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_list.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(_list)


func open() -> void:
	show()
	_find.grab_focus()
	if installed.is_empty() and not busy:
		show_installed()


## Where the game keeps the libraries it installed. The ones in the player's own Arduino folder work
## as well, but are left alone.
static func folder() -> String:
	return Paths.arduino().path_join("libraries")


# ---- arduino-cli

func _say(text: String, color := Ui.DIM) -> void:
	_said.text = text
	_said.add_theme_color_override("font_color", color)


## Runs arduino-cli on the side, then hands `then` its exit code and what it answered.
func _run(args: Array, then: Callable) -> void:
	var cli := Paths.arduino_cli()
	if cli == "":
		_say("arduino-cli isn't installed on this computer. Press Verify in a sketch to see how to get it.", Ui.BAD)
		return
	busy = true
	_draw()
	_thread = Thread.new()
	_thread.start(func():
		var out := []
		var code := OS.execute("env", ["ARDUINO_DIRECTORIES_USER=" + Paths.arduino(), cli] + args + ["--json"], out, true)
		_ran.call_deferred(code, str(out[0]) if out else "", then))


func _ran(code: int, text: String, then: Callable) -> void:
	_thread.wait_to_finish()
	_thread = null
	busy = false
	# A word of warning may stand around the answer.
	var from := text.find("{")
	var said: Variant = JSON.parse_string(text.substr(from, text.rfind("}") - from + 1)) if from >= 0 else null
	var answer: Dictionary = said if said is Dictionary else {}
	if code != 0:
		var why := str(answer.get("error", text)).strip_edges()
		if why.contains("downloads.arduino.cc") or why.contains("dial tcp"):
			why = "The list of libraries is on the internet, and it can't be reached."
		_say(why.left(220), Ui.BAD)
		_draw()
	else:
		then.call(answer)
	if not busy and _next.is_valid():
		var next := _next
		_next = Callable()
		next.call()


func _exit_tree() -> void:
	if _thread:
		_thread.wait_to_finish()


# ---- what the buttons do

func search(text: String) -> void:
	_look(text.strip_edges(), text.strip_edges())


func _look(text: String, want: String) -> void:
	if text == "":
		return
	_find.text = text
	_find.caret_column = text.length()
	if busy:
		_next = _look.bind(text, want)
		return
	_searched = want
	_say("Searching...")
	_run(["lib", "search", text, "--omit-releases-details"], _found)


## Looks for the library that a sketch wants with #include <header>.
func search_header(header: String) -> void:
	_look(header.get_file().get_basename().replace("_", " "), header.get_file())


func _found(answer: Dictionary) -> void:
	found = []
	for l in answer.get("libraries", []):
		var at: Dictionary = l.get("latest", {})
		found.append({
			"name": l.name, "version": at.get("version", ""), "sentence": at.get("sentence", ""), "author": at.get("author", ""),
			"needs": at.get("dependencies", []).map(func(d): return d.name), "headers": at.get("provides_includes", []),
		})
	# The one that is called so comes first, or that has the header the sketch asked for.
	var want := _searched.to_lower()
	var rank := func(l: Dictionary) -> int:
		var name_: String = l.name.to_lower()
		if name_ == want or name_ == want.get_basename().replace("_", " ") or name_ == want.get_basename():
			return 0
		return 1 if _searched in l.headers else 2 if name_.begins_with(want) else 3
	var order := {}
	for i in found.size():
		order[found[i].name] = rank.call(found[i]) * 100000 + i
	found.sort_custom(func(a, b): return order[a.name] < order[b.name])
	_say("Nothing found for %s." % _searched if found.is_empty() else
		"The first %d of %d." % [MOST, found.size()] if found.size() > MOST else "%d found." % found.size())
	_read_installed(false)


func install(name_: String) -> void:
	if busy:
		return
	_say("Installing %s, with what it needs..." % name_)
	_run(["lib", "install", name_], func(_a):
		_say("%s is installed. Add its #include line to your sketch, or start from one of its examples." % name_, Ui.GOOD)
		_read_installed(false))


func remove(name_: String) -> void:
	if busy:
		return
	_say("Removing %s..." % name_)
	_run(["lib", "uninstall", name_], func(_a):
		_say("%s is gone." % name_)
		_read_installed(false))


func show_installed() -> void:
	found = []
	_find.text = ""
	_read_installed(true)


func _read_installed(say: bool) -> void:
	_run(["lib", "list"], func(answer: Dictionary):
		installed = {}
		for e in answer.get("installed_libraries", []):
			var l: Dictionary = e.library
			installed[l.name] = {"version": l.get("version", ""), "sentence": l.get("sentence", ""), "author": l.get("author", ""), "examples": l.get("examples", [])}
		if say:
			_say("%s installed. MakerParts is always there, and so are the libraries in your own Arduino folder." % Ui.count(installed.size(), "library").replace("librarys", "libraries"))
		_draw())


# ---- the list

func _draw() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	if found.is_empty():
		var names := installed.keys()
		names.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) < 0)
		for n in names:
			_card(installed[n].merged({"name": n, "needs": []}))
	else:
		for l in found.slice(0, MOST):
			_card(l)


func _card(l: Dictionary) -> void:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", Ui.box(Ui.RAISED.darkened(0.25), 6, Ui.LINE, Vector2(12, 8)))
	_list.add_child(card)
	var row := HBoxContainer.new()
	card.add_child(row)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 2)
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(words)
	Ui.label(words, "%s   %s" % [l.name, l.version], 16)
	Ui.wrapped(words, l.sentence, 300, 14, Ui.INK.darkened(0.15))
	var by := "by " + str(l.author).get_slice("<", 0).strip_edges().left(80)
	Ui.label(words, by + ("" if l.needs.is_empty() else "      also installs " + ", ".join(l.needs)), 13, Ui.DIM).clip_text = true
	var have: Dictionary = installed.get(l.name, {})
	if have and have.examples:
		var pick := MenuButton.new()
		pick.text = "Examples"
		pick.flat = false
		pick.focus_mode = FOCUS_NONE
		for style in ["normal", "hover", "pressed"]:
			pick.add_theme_stylebox_override(style, get_theme_stylebox(style, "Button"))
		for e in have.examples:
			pick.get_popup().add_item(str(e).get_file())
		pick.get_popup().index_pressed.connect(func(i): opened.emit(str(have.examples[i])))
		pick.size_flags_vertical = SIZE_SHRINK_CENTER
		row.add_child(pick)
	var b: Button
	if have.is_empty():
		b = Ui.button(row, "Install", install.bind(l.name))
	elif have.version != l.version:
		b = Ui.button(row, "Update to " + l.version, install.bind(l.name), "You have " + have.version)
	else:
		b = Ui.button(row, "Remove", remove.bind(l.name))
	b.size_flags_vertical = SIZE_SHRINK_CENTER
	b.custom_minimum_size.x = 90
	b.disabled = busy
