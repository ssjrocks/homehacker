class_name AppIde
extends VBoxContainer
## Sketchbook: edits real Arduino sketches on disk, compiles them with arduino-cli and flashes
## the result into whichever board is on the USB cable.

const EXAMPLES := ["blink", "beeper", "web_switch", "night_light", "parking_sensor", "burglar_alarm", "weather_station", "greenhouse", "thermostat", "bell_light", "smart_garage", "mqtt_garage", "cat_watch", "cat_camera", "strip_rainbow", "fan_speed", "code_lock", "color_thermometer", "data_logger", "running_lights", "second_hand", "strong_motor", "remote_lamp", "robot", "self_driving_car", "battle_bot", "battle_bot_alone", "glass_house", "drone", "plane", "mower", "catapult", "marble_sorter", "conveyor", "rocket_logger", "rocket_live", "rocket_radio", "ground_station", "flight_computer", "altitude_display", "rocket_lora", "ground_lora", "doorbell_button", "doorbell_bell", "bluetooth_lamp", "bluetooth_module", "mqtt_weather", "cheap_power", "live_camera"]
const LIBRARY := ["library.properties", "src/MakerParts.h", "src/MakerParts.cpp", "src/MakerRadio.h", "src/MakerNrf.h", "src/MakerLora.h", "src/MakerBluetooth.h", "src/MakerUpdates.h", "src/MakerCamera.h", "src/MakerMqtt.h"]
## Why a serial adapter or a USB socket has no chip, by what the simulation calls it.
const PORTS := {
	"no_chip": "The adapter's TXD goes to the chip's RXD, its RXD to the chip's TXD, and GND to GND.",
	"swapped": "The two lines are the wrong way round: TXD goes to RXD and RXD to TXD. One side talks where the other listens. On a USB socket, D- goes to IO18 and D+ to IO19.",
	"one_line": "Only one of the two lines arrives at the chip. It takes both, and GND.",
	"no_ground": "The two lines are right, but the adapter and the chip don't share a GND.",
}
const KINDS := ["esp32c3", "xiao_c3", "esp32", "esp32c6", "esp32s3", "xiao_s3", "xiao_sense", "nano", "uno", "atmega", "c3wroom", "wroom32"]

var desk: Desk
var busy := false
var sketch := ""

var _files := ItemList.new()
var _code := CodeEdit.new()
var _ports := OptionButton.new()
var _targets: Array = []  ## of {kind, board, id, air, link}; board null when nothing is plugged in, air when it is on the network, link is the bare chip behind a serial adapter or a socket
var _tabs := TabContainer.new()
var _out := RichTextLabel.new()
var _monitor := TextEdit.new()
var _send := LineEdit.new()
var _plot := Plot.new()
var _verify: Button
var _upload: Button
var _status: Label
var _password := LineEdit.new()  ## of the sketch in the board, when it wants one
var _look := 0.0
var _seen := []  ## what `_around` said when the list of ports was made
var _going := {}  ## the target of an upload that is on its way
var _libraries := LibraryPage.new()
var _saved := ""
var _thread: Thread
var _ahead := CompileAhead.new()
var _begun := 0
var _watching := {}  ## the board and chip the monitor shows
var _shown := -1
var _tick := 0.0


func _ready() -> void:
	_install_examples()
	var top := HBoxContainer.new()
	add_child(top)
	_verify = Ui.button(top, "Verify", func(): compile(false), "Compile the sketch")
	_upload = Ui.button(top, "Upload", func(): compile(true), "Compile, then write it into the board, through the cable or over Wi-Fi")
	_ports.focus_mode = FOCUS_NONE
	_ports.custom_minimum_size.x = 380
	_ports.item_selected.connect(func(_i): _watch())
	top.add_child(_ports)
	_password.placeholder_text = "Password of the board"
	_password.secret = true
	_password.custom_minimum_size.x = 190
	_password.visible = false
	_password.text_submitted.connect(func(_t): compile(true))
	top.add_child(_password)
	_status = Ui.label(top, "", 14, Ui.DIM)
	_status.size_flags_horizontal = SIZE_EXPAND_FILL
	Ui.button(top, "Libraries", show_libraries.bind(true), "Find and install more functions for your parts")
	Ui.button(top, "New sketch", new_sketch)
	Ui.button(top, "Open folder", func(): OS.shell_open(Paths.sketches().path_join(sketch)), "Show this sketch's folder on your real computer")
	var mid := HSplitContainer.new()
	mid.size_flags_vertical = SIZE_EXPAND_FILL
	mid.split_offsets = [190]
	add_child(mid)
	_files.custom_minimum_size.x = 170
	_files.item_selected.connect(func(i): open(_files.get_item_text(i)))
	_files.focus_mode = FOCUS_NONE
	mid.add_child(_files)
	var right := VSplitContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.split_offsets = [500]
	mid.add_child(right)
	_code.size_flags_vertical = SIZE_EXPAND_FILL
	_code.custom_minimum_size.y = 200
	_code.add_theme_font_override("font", Ui.mono())
	_code.add_theme_font_size_override("font_size", 15)
	_code.gutters_draw_line_numbers = true
	_code.auto_brace_completion_enabled = true
	_code.indent_automatic = true
	_code.indent_size = 2
	_code.indent_use_spaces = true
	_code.highlight_current_line = true
	_code.scroll_smooth = true
	_code.syntax_highlighter = _highlighter()
	_code.text_changed.connect(func(): _title())
	_ahead.ide = self
	add_child(_ahead)
	right.add_child(_code)
	_tabs.custom_minimum_size.y = 180
	_tabs.tab_focus_mode = FOCUS_NONE
	right.add_child(_tabs)
	_out.name = "Output"
	_out.scroll_following = true
	_out.selection_enabled = true
	_out.focus_mode = FOCUS_CLICK
	_out.add_theme_font_override("normal_font", Ui.mono())
	_out.add_theme_font_size_override("normal_font_size", 13)
	_tabs.add_child(_out)
	_tabs.add_child(_build_monitor())
	_plot.name = "Plotter"
	_plot.hovered.connect(func(x): _plot.cursor = x; _plot.queue_redraw())
	_tabs.add_child(_plot)
	_tabs.tab_changed.connect(func(_i): _shown = -1)
	_libraries.visible = false
	_libraries.size_flags_vertical = SIZE_EXPAND_FILL
	_libraries.closed.connect(show_libraries.bind(false))
	_libraries.opened.connect(copy_example)
	add_child(_libraries)
	_out.meta_clicked.connect(func(header):
		show_libraries(true)
		_libraries.search_header(str(header)))
	_list()
	open(EXAMPLES[0])
	refresh_ports()


func _build_monitor() -> Control:
	var v := VBoxContainer.new()
	v.name = "Serial monitor"
	_monitor.editable = false
	_monitor.size_flags_vertical = SIZE_EXPAND_FILL
	_monitor.add_theme_font_override("font", Ui.mono())
	_monitor.add_theme_font_size_override("font_size", 13)
	v.add_child(_monitor)
	var row := HBoxContainer.new()
	v.add_child(row)
	_send.placeholder_text = "Message to the board, Enter to send"
	_send.size_flags_horizontal = SIZE_EXPAND_FILL
	_send.text_submitted.connect(send)
	row.add_child(_send)
	Ui.button(row, "Clear", func():
		if _watching:
			_watching.board.logs[_watching.id] = ""
			_shown = -1)
	Ui.button(row, "Save as CSV", save_log, "Keep the lines that are numbers separated by commas, for the Data program")
	return v


func _highlighter() -> CodeHighlighter:
	var h := CodeHighlighter.new()
	h.number_color = Color(0.95, 0.68, 0.42)
	h.symbol_color = Color(0.72, 0.77, 0.82)
	h.function_color = Color(0.42, 0.75, 0.95)
	h.member_variable_color = Color(0.82, 0.86, 0.9)
	for w in "if else for while do switch case break continue return default const static struct class enum auto new delete true false public private volatile sizeof nullptr this".split(" "):
		h.add_keyword_color(w, Color(0.92, 0.50, 0.42))
	for w in "void int float double bool char byte long short unsigned signed String uint8_t int8_t uint16_t int16_t uint32_t int32_t uint64_t size_t File WebServer".split(" "):
		h.add_keyword_color(w, Color(0.40, 0.80, 0.72))
	for w in "HIGH LOW INPUT OUTPUT INPUT_PULLUP LED_BUILTIN RGB_BUILTIN NAN Serial Serial1 Wire WiFi LittleFS SERIAL_8N1".split(" "):
		h.add_keyword_color(w, Color(0.86, 0.74, 0.40))
	h.add_color_region("//", "", Color(0.45, 0.55, 0.50), true)
	h.add_color_region("/*", "*/", Color(0.45, 0.55, 0.50))
	h.add_color_region("\"", "\"", Color(0.65, 0.82, 0.48))
	h.add_color_region("'", "'", Color(0.65, 0.82, 0.48))
	h.add_color_region("#", "", Color(0.75, 0.58, 0.85), true)
	return h


# ---- sketches

## Earlier versions of the examples, by checksum. A copy the player never edited is brought up to date.
const OLD_EXAMPLES := [
	"a2a3a098f36664fd21b9c9a9ec30bdf2",  # rocket_logger up to 0.1.3: opened the parachute too early
	"9f5fdcfae52bb0ad3cd2472a043a7ac4",  # rocket_logger up to 0.1.6: hard to read
	"572e890acc5f7e610a52ded1e58e2d5d", "ac55a01a051bf2b316b4f2fb19fa3265",  # web_switch and rocket_live up to 0.3.1: no updates over Wi-Fi
	"efde9447fd5f4bc6b9a90f58930800a7",  # blink up to 0.4.2: not for Arduinos
	"ab0dba91bb1212df418473dbbe61caa4",  # flight_computer up to 0.4.5: didn't say where it is
]

## The same for files that sketches of the player's own share with an example. The editor doesn't
## show them, so nobody has changed them.
const OLD_FILES := {"rocket_logger/rocket_tools.h": [
	"2bd52b4c008575f67bbd0007e91d2173", "8e579a5afe8bb29cfb8699efe0942527",  # up to 0.3.0: its page stopped during a flight
	"a2c51c1a5d8c7d2dc7fb6a7941bedeb4",  # 0.3.1: no updates over Wi-Fi
	"7d790de196a7380551a64e310dcefa26",  # 0.3.2 to 0.4.1: marked the start of a gentle launch too late
], "flight_computer/telemetry.h": [
	"e3272be3e7c8762fb94f41679df1dada",  # 0.4.5: didn't say where it is
]}


## An example's sketch and whatever else lies in its folder.
static func example_files(e: String) -> Array:
	return Array(DirAccess.get_files_at("res://examples".path_join(e))).filter(func(f): return f.get_extension() in ["ino", "h", "cpp"])


func _install_examples() -> void:
	for e in EXAMPLES:
		var to := Paths.sketches().path_join(e)
		var file := to.path_join(e + ".ino")
		if not DirAccess.dir_exists_absolute(to) or FileAccess.get_md5(file) in OLD_EXAMPLES:
			DirAccess.make_dir_recursive_absolute(to)
			for f in example_files(e):
				_write(to.path_join(f), FileAccess.get_file_as_string("res://examples".path_join(e).path_join(f)))
	for f in OLD_FILES:
		for d in DirAccess.get_directories_at(Paths.sketches()):
			var file := Paths.sketches().path_join(d).path_join(f.get_file())
			if FileAccess.get_md5(file) in OLD_FILES[f]:
				_write(file, FileAccess.get_file_as_string("res://examples".path_join(f)))
	# The compiler needs the parts library as real files.
	for f in LIBRARY:
		var text := FileAccess.get_file_as_string("res://libraries/MakerParts".path_join(f))
		var to := Paths.library().path_join(f)
		if not FileAccess.file_exists(to) or FileAccess.get_file_as_string(to) != text:
			DirAccess.make_dir_recursive_absolute(to.get_base_dir())
			_write(to, text)


func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string(text)
	else:
		_say("Can't write %s: %s" % [path, error_string(FileAccess.get_open_error())], Ui.BAD)


func _path(name_: String) -> String:
	return Paths.sketches().path_join(name_).path_join(name_ + ".ino")


## The names of the player's sketches.
static func sketches() -> Array:
	return Array(DirAccess.get_directories_at(Paths.sketches())).filter(func(d): return FileAccess.file_exists(Paths.sketches().path_join(d).path_join(d + ".ino")))


func _list() -> void:
	_files.clear()
	for d in sketches():
		_files.add_item(d)
		if d == sketch:
			_files.select(_files.item_count - 1)


func open(name_: String) -> void:
	save()
	sketch = name_
	_saved = FileAccess.get_file_as_string(_path(name_))
	_code.text = _saved
	_code.clear_undo_history()
	_list()
	_title()


func save() -> void:
	if sketch != "" and _code.text != _saved:
		_saved = _code.text
		_write(_path(sketch), _saved)
	_title()


func new_sketch() -> void:
	var n := 1
	while DirAccess.dir_exists_absolute(Paths.sketches().path_join("sketch_%d" % n)):
		n += 1
	var name_ := "sketch_%d" % n
	DirAccess.make_dir_recursive_absolute(Paths.sketches().path_join(name_))
	_write(_path(name_), "void setup() {\n  Serial.begin(115200);\n}\n\nvoid loop() {\n  \n}\n")
	open(name_)


## Shows the library manager instead of the sketch, or the sketch again.
func show_libraries(on: bool) -> void:
	for c in get_children():
		if c is Control:
			c.visible = (c == _libraries) == on
	if on:
		_libraries.open()


## Makes a sketch of the player's own from an example of a library.
func copy_example(from: String) -> void:
	var name_ := from.get_file()
	var n := 1
	while DirAccess.dir_exists_absolute(Paths.sketches().path_join(name_)):
		n += 1
		name_ = "%s_%d" % [from.get_file(), n]
	_copy(from, Paths.sketches().path_join(name_))
	# The main file goes by the name of its folder.
	var main := Paths.sketches().path_join(name_).path_join(from.get_file() + ".ino")
	if FileAccess.file_exists(main) and main != _path(name_):
		DirAccess.rename_absolute(main, _path(name_))
	if not FileAccess.file_exists(_path(name_)):
		_say("There is no sketch in %s." % from, Ui.BAD)
		return
	show_libraries(false)
	open(name_)


func _copy(from: String, to: String) -> void:
	DirAccess.make_dir_recursive_absolute(to)
	for f in DirAccess.get_files_at(from):
		DirAccess.copy_absolute(from.path_join(f), to.path_join(f))
	for d in DirAccess.get_directories_at(from):
		_copy(from.path_join(d), to.path_join(d))


func _title() -> void:
	if not busy:
		_status.text = sketch + (" (edited)" if _code.text != _saved else "")


func _unhandled_key_input(e: InputEvent) -> void:
	if is_visible_in_tree() and e.pressed and e.ctrl_pressed and e.keycode in [KEY_S, KEY_R, KEY_U]:
		if e.keycode == KEY_S: save()
		else: compile(e.keycode == KEY_U)
		accept_event()


# ---- boards on the cable

func refresh_ports() -> void:
	var before := target()
	_targets.clear()
	_ports.clear()
	var n := {"ttyACM": 0, "ttyUSB": 0}
	if desk and desk.main:
		_seen = _around()
		for b in desk.main.boards:
			for id in b.cables:
				if b.cables[id].laptop != desk.laptop:
					continue  # that cable goes to another computer
				var kind: String = b.find(id).kind
				var info: Dictionary = Parts.INFO[kind]
				var link := link_of(b, id)
				if kind == "usb" and link < 0:
					continue  # a USB socket that only takes power
				var port: String = info.get("port", "ttyACM")
				var on := "%s%d" % [port, n[port]]
				n[port] += 1
				if info.get("chip", false):
					_targets.append({"kind": kind, "board": b, "id": id, "air": "", "link": -1})
					_ports.add_item("%s on %s" % [info.name, on])
					continue
				# A bare chip has no port of its own. Without one the adapter is still there.
				var chip: String = b.find(link).get("kind", "atmega")
				_targets.append({"kind": chip, "board": b, "id": id, "air": "", "link": link})
				_ports.add_item("%s on %s" % [Parts.INFO[chip].name, on] if link >= 0 else "Serial adapter on %s, no chip" % on)
		for t in on_the_net():
			_targets.append(t)
			_ports.add_item("%s at %s, over Wi-Fi" % [Parts.INFO[t.kind].name, t.air])
	var there := _targets.size()
	for k in KINDS:
		_targets.append({"kind": k, "board": null, "id": -1, "air": "", "link": -1})
		_ports.add_item("%s, not connected" % Parts.INFO[k].name)
	var keep := -1
	for i in _targets.size():
		var t: Dictionary = _targets[i]
		if before and t.kind == before.kind and t.id == before.id and (there == 0 or i < there):
			if keep < 0 or t.air == before.air:  # the same way in, or else the other one
				keep = i
	_ports.select(maxi(keep, 0))
	_watch()


## The bare chip that is wired to a serial adapter or a USB socket, or -1.
static func link_of(b: ProtoBoard, id: int) -> int:
	return b.looks.get(id, {}).get("link", -1) if not Parts.INFO[b.find(id).kind].get("chip", false) else -1


## What changes by itself: boards on the Wi-Fi, and chips behind adapters.
func _around() -> Array:
	var out := on_the_net().map(func(t): return [t.id, t.air])
	for b in desk.main.boards:
		for id in b.cables:
			if b.cables[id].laptop == desk.laptop:
				out.append([id, link_of(b, id)])
	return out


## Boards that take a new sketch over the network this laptop is on.
func on_the_net() -> Array:
	var out := []
	var on: Dictionary = desk.laptop.wifi.on if desk.laptop else {}
	if on.is_empty():
		return out
	var near: Dictionary = desk.main.network.devices(on.lan)
	for ip in near:
		var c: Dictionary = desk.main.network.chips[near[ip].id]
		if c.board.looks.get(near[ip].id, {}).get("updates", false):
			out.append({"kind": c.part.kind, "board": c.board, "id": near[ip].id, "air": ip, "link": -1})
	return out


func target() -> Dictionary:
	return _targets[_ports.selected] if _ports.selected >= 0 and _ports.selected < _targets.size() else {}


func choose(id: int) -> void:
	for i in _targets.size():
		if _targets[i].id == id:
			_ports.select(i)
			_watch()


func _watch() -> void:
	var t := target()
	_watching = t if t and t.board else {}
	_password.visible = false
	_shown = -1


# ---- compiling and uploading

func _say(text: String, color := Ui.INK) -> void:
	_out.push_color(color)
	_out.add_text(text.strip_edges(false) + "\n")
	_out.pop()


func compile(then_upload: bool) -> void:
	if busy:
		return
	save()
	_out.clear()
	_tabs.current_tab = 0
	var t := target()
	if then_upload and t.board == null:
		_say("No board is connected. Plug one in with a USB cable: open the protoboard and use the USB cable tool. Later uploads can go over Wi-Fi, when the sketch in the board has allowUpdates() in it.", Ui.BAD)
		return
	if then_upload and t.air == "" and t.link < 0 and not Parts.INFO[t.board.find(t.id).kind].get("chip", false):
		_say("There is no chip on the serial adapter. " + PORTS.get(t.board.looks.get(t.id, {}).get("trouble", ""), PORTS.no_chip), Ui.BAD)
		return
	var cli := Paths.arduino_cli()
	if cli == "":
		_say("The compiler, arduino-cli, isn't installed on this computer.\nGet it from arduino.github.io/arduino-cli, then run:\n  arduino-cli core install arduino:avr\n  arduino-cli core install esp32:esp32 --additional-urls https://espressif.github.io/arduino-esp32/package_esp32_index.json", Ui.BAD)
		return
	busy = true
	_verify.disabled = true
	_upload.disabled = true
	_begun = Time.get_ticks_msec()
	var dir := Paths.builds().path_join(sketch + "-" + t.kind)
	var args := arguments(t.kind, dir, Paths.sketches().path_join(sketch))
	_say("Compiling %s for %s..." % [sketch, Parts.INFO[t.kind].name], Ui.DIM)
	var name_ := sketch
	var early: Dictionary = await _ahead.finish()
	if early:
		_say("This PC did it while you paused.", Ui.DIM)
		_compiled(0, early.text, t, name_, early.dir, then_upload)
		return
	_thread = Thread.new()
	_thread.start(func():
		var out := []
		var code := OS.execute(cli, args, out, true)
		_compiled.call_deferred(code, out[0] if out else "", t, sketch, dir, then_upload))


## What the compiler is told: for which board, where to build, and from which folder.
func arguments(kind: String, dir: String, from: String) -> Array:
	return ["compile", "--no-color", "--fqbn", Parts.INFO[kind].fqbn, "--library", Paths.library(), "--libraries", LibraryPage.folder(), "--build-path", dir, "--jobs", str(Scrap.it.pcs.jobs(desk.laptop, maxi(2, OS.get_processor_count() / 3))), from]


func _compiled(code: int, text: String, t: Dictionary, name_: String, dir: String, then_upload: bool) -> void:
	if _thread:
		_thread.wait_to_finish()
	_thread = null
	for line in text.replace(Paths.sketches().path_join(name_) + "/", "").split("\n", false):
		var bad := line.contains("error:") or line.begins_with("Error")
		_say(line, Ui.BAD if bad else Ui.ACCENT if line.contains("warning:") else Ui.INK)
	if code != 0:
		_finish("It didn't compile.", Ui.BAD)
		_offer_library(text)
		return
	if not then_upload:
		_finish("Compiled in %.1f s." % ((Time.get_ticks_msec() - _begun) / 1000.0), Ui.GOOD)
		return
	var b: ProtoBoard = t.board
	if not is_instance_valid(b) or t.air == "" and not b.cables.has(t.id):
		_finish("The board was unplugged before the upload.", Ui.BAD)
		return
	if t.air:
		_say("Uploading to %s over Wi-Fi..." % t.air, Ui.DIM)
		b.sim.update(t.id, dir, name_, Paths.boot_app0(), Network.LAPTOP + desk.main.computers.find(desk.laptop), _password.text)
	else:
		var through: bool = t.link >= 0 and b.find(t.id).get("kind", "") == "serial"
		_say("Uploading..." if not through else "Connecting to the chip. " + (
			"It listens for a second after a restart, which the adapter's DTR does through 100 nF." if t.kind == "atmega" else
			"It has to wait for a sketch: hold its button from IO0 to GND and press the one from EN to GND."), Ui.DIM)
		b.sim.flash(t.id, dir, name_, Paths.boot_app0())
	_going = t
	var done := ["", ""]
	while str(done[0]) != str(t.id):  # another chip on the same board may be done first
		done = await b.flashed
	_going = {}
	if done[1] == "":
		b.find(t.link if t.link >= 0 else t.id)["sketch"] = name_
		_password.visible = false
		var waits: bool = t.kind == "wroom32" and t.air == ""  # nothing restarts it from here
		_finish("Uploaded in %.1f s. %s" % [(Time.get_ticks_msec() - _begun) / 1000.0, "Now restart the chip: press the button from EN to GND." if waits else "The board has restarted."], Ui.GOOD)
		if t.air and not _has_updates(dir, name_):
			_say("This sketch has no allowUpdates() in it, so the next upload to this board needs the USB cable.", Ui.ACCENT)
		b.logs[t.id] = ""
		_shown = -1
	elif t.air and done[1] == "silent":
		_finish("The board didn't answer. Is it still switched on and in reach of the Wi-Fi?", Ui.BAD)
	elif t.air and done[1] == "password":
		_finish("The sketch in the board asks for its password. Type it in next to Upload, and press Upload again.", Ui.BAD)
		_password.visible = true
		_password.grab_focus()
	else:
		_finish("Upload failed: " + done[1] + (". The board still has its old sketch." if t.air else ""), Ui.BAD)
		if done[1] == "the chip doesn't answer":
			_say(_silent(t), Ui.ACCENT)


## Why a bare chip may not have answered.
func _silent(t: Dictionary) -> String:
	var why: String = t.board.looks.get(t.link, {}).get("trouble", "")
	if why in ["held", "no_crystal", "crystal_load", "half"]:
		return BoardEditor.BARE[why]
	if t.kind == "atmega":
		return "Nothing restarted it, and only right after a restart does it listen for a sketch. Put 100 nF between the adapter's DTR and RESET, with 10 k from RESET to VCC."
	if t.kind == "c3wroom":
		return "It wasn't waiting for a sketch. Keep the button from IO9 to GND pressed while you press the one from EN to GND."
	return "It wasn't waiting for a sketch. At the bench, click the button from IO0 to GND and choose Keep it pressed, press the one from EN to GND, and let the first one go. Then upload."


## Whether the compiled sketch will take updates over the air itself.
func _has_updates(dir: String, name_: String) -> bool:
	return FileAccess.get_file_as_string(dir.path_join(name_ + ".ino.map")).contains("ArduinoOTAClass6handle")


## When a sketch wants a library that isn't there, a click looks for it.
func _offer_library(text: String) -> void:
	var missing := RegEx.create_from_string("fatal error: (\\S+\\.h(?:pp)?): No such file").search(text)
	if missing == null:
		return
	_say("The sketch needs a library with %s in it." % missing.get_string(1), Ui.ACCENT)
	_out.push_color(Ui.ACCENT)
	_out.push_meta(missing.get_string(1))
	_out.add_text("Look for it")
	_out.pop()
	_out.pop()
	_out.add_text("\n")


func _finish(text: String, color: Color) -> void:
	busy = false
	_verify.disabled = false
	_upload.disabled = false
	_say(text, color)
	_title()


func _exit_tree() -> void:
	save()
	if _thread:
		_thread.wait_to_finish()


# ---- serial monitor and plotter

func send(text: String) -> void:
	_send.clear()
	if _watching:
		_watching.board.sim.serial_send(_watching.id, (text + "\n").to_utf8_buffer())


func log_text() -> String:
	if _watching and is_instance_valid(_watching.board):
		return _watching.board.logs.get(_watching.id, "")
	return ""


func save_log() -> void:
	var rows := PackedStringArray()
	var width := 0
	for line in log_text().split("\n"):
		var cells := line.strip_edges().split(",")
		if cells.size() < 2 or (width > 0 and cells.size() != width):
			continue
		var numbers := Array(cells).all(func(c): return c.is_valid_float())
		if numbers and rows.is_empty():
			continue  # data without its heading
		if not numbers:
			rows.clear()  # a new heading starts a new table
		width = cells.size()
		rows.append(",".join(cells))
	if rows.size() < 2:
		_say("The monitor has no table to save: it needs a heading line, then numbers separated by commas.", Ui.BAD)
		_tabs.current_tab = 0
		return
	var name_ := "serial_%s.csv" % Time.get_datetime_string_from_system().replace(":", "").replace("T", "_")
	_write(Paths.downloads().path_join(name_), "\n".join(rows) + "\n")
	desk.data.open(name_)
	desk.show_app("Data")


func _process(delta: float) -> void:
	_tick += delta
	if busy:
		_status.text = "Working on %s, %.0f s" % [sketch, (Time.get_ticks_msec() - _begun) / 1000.0]
		if _going and _going.air and is_instance_valid(_going.board):
			_status.text = "Sending over Wi-Fi: %d %%" % roundi(_going.board.sending.get(_going.id, 0.0) * 100)
	_look += delta
	if _look > 1.0 and is_visible_in_tree() and not busy and not _ports.get_popup().visible:
		_look = 0.0
		if _around() != _seen:
			refresh_ports()
	if _tick < 0.1 or not is_visible_in_tree() or _tabs.current_tab == 0:
		return
	_tick = 0.0
	var text := log_text()
	if text.length() == _shown and text.length() < 290000:
		return
	_shown = text.length()
	if _tabs.current_tab == 1:
		_monitor.text = text.right(60000) if _watching else "No board is connected."
		if _watching and _watching.air and not _watching.board.cables.has(_watching.id):
			_monitor.text = "What a board prints only comes through the USB cable. Over Wi-Fi you can upload."
		_monitor.scroll_vertical = _monitor.get_line_count()
	else:
		_replot(text.right(40000))


func _replot(text: String) -> void:
	var names := PackedStringArray()
	var series: Array[PackedFloat64Array] = []
	var lines := text.split("\n")
	for i in range(maxi(1, lines.size() - 500), lines.size() - 1):
		var row := PackedFloat64Array()
		var labels := PackedStringArray()
		for cell in lines[i].strip_edges().replace("\t", ",").replace(" ", ",").split(",", false):
			var v := cell.get_slice(":", cell.get_slice_count(":") - 1)
			if v.is_valid_float():
				row.append(v.to_float())
				labels.append(cell.get_slice(":", 0) if cell.contains(":") else "value %d" % (row.size()))
		if row.is_empty():
			continue
		if row.size() != series.size():
			series.clear()
			for k in row.size():
				series.append(PackedFloat64Array())
			names = labels
		for k in row.size():
			series[k].append(row[k])
	var xs := PackedFloat64Array()
	for i in (series[0].size() if series else 0):
		xs.append(i)
	_plot.show_data(xs, series, names)
