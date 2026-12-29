class_name ClubSketch
extends Node
## Compiles the sketch of a robot of the club that has a chip of its own, from the game's examples, with the player's
## arduino-cli. Once is enough: what comes out stays with the other builds until the sketch or the library changes.

const KIND := "esp32c3"

var main: Node
var _is := {}  ## sketch to "ready", "making", "failed" or "no tools"
var _pid := -1
var _making := ""
var _began := 0


static func folder(sketch: String) -> String:
	return Paths.builds().path_join("club-" + sketch)


## Why its robot can't fight just now, or "".
func why_wait(sketch: String) -> String:
	match _is.get(sketch, ""):
		"ready":
			return ""
		"failed":
			return "Its sketch didn't compile. Try the example %s in Sketchbook, which says why." % sketch
		"no tools":
			return "Its sketch has to be compiled first, and this computer has no arduino-cli. Sketchbook tells you how to get it."
	return "Its sketch is being compiled, only this once. %d seconds so far." % seconds()


func making(sketch: String) -> bool:
	return _making == sketch


func seconds() -> int:
	return (Time.get_ticks_msec() - _began) / 1000 if _making else 0


## Sees to it that a sketch is ready soon.
func prepare(sketch: String) -> void:
	if _making or _is.get(sketch, "") == "ready":
		return
	var made := _made_from(sketch)
	if FileAccess.get_file_as_string(folder(sketch).path_join("made_from.txt")) == made:
		_is[sketch] = "ready"
	elif Paths.arduino_cli() == "":
		_is[sketch] = "no tools"
	elif _is.get(sketch, "") != "failed":
		_start(sketch)


## Everything that decides what comes out.
func _made_from(sketch: String) -> String:
	var all := ""
	for f in AppIde.example_files(sketch):
		all += FileAccess.get_file_as_string("res://examples".path_join(sketch).path_join(f)).md5_text()
	for f in AppIde.LIBRARY:
		all += FileAccess.get_file_as_string("res://libraries/MakerParts".path_join(f)).md5_text()
	return all.md5_text()


func _start(sketch: String) -> void:
	var from := Paths.builds().path_join("club").path_join(sketch)
	DirAccess.make_dir_recursive_absolute(from)
	for f in AppIde.example_files(sketch):
		var to := FileAccess.open(from.path_join(f), FileAccess.WRITE)
		if to == null:
			_is[sketch] = "failed"
			return
		to.store_string(FileAccess.get_file_as_string("res://examples".path_join(sketch).path_join(f)))
	_making = sketch
	_began = Time.get_ticks_msec()
	_is[sketch] = "making"
	var args: Array = main.laptop.desk.ide.arguments(KIND, folder(sketch), from)
	_pid = OS.create_process("sh", ["-c", "f=$1; shift; exec nice -n 15 \"$@\" > \"$f\" 2>&1", "sh", folder(sketch) + ".txt", Paths.arduino_cli()] + args)


func _process(_delta: float) -> void:
	if _making == "" or OS.is_process_running(_pid):
		return
	var good := OS.get_process_exit_code(_pid) == 0
	if good:
		var f := FileAccess.open(folder(_making).path_join("made_from.txt"), FileAccess.WRITE)
		f.store_string(_made_from(_making))
	_is[_making] = "ready" if good else "failed"
	_making = ""
	_pid = -1


## The compilers it started share its session, which has the number of the process.
func _exit_tree() -> void:
	if _pid > 0 and OS.is_process_running(_pid):
		OS.execute("pkill", ["-KILL", "-s", str(_pid)])
		OS.kill(_pid)
