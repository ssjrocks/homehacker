class_name CompileAhead
extends Node
## Compiles the open sketch while the player pauses, so that Verify and Upload find it done. Only a
## strong PC of the player's own does this, see OwnPcs. It works on a copy, so nothing is saved that
## the player hasn't saved, and at a low priority, so that the game stays smooth.

const PAUSE := 1.5  ## seconds without a change before it starts

var ide: AppIde
var _key := ""  ## what is being compiled, or was
var _pid := -1
var _code := -1  ## how it ended, 0 is well
var _seen := ""
var _still := 0.0
var _wait := 0.0


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0:
		return
	_wait = 0.25
	var pc: Laptop = ide.desk.laptop
	if not Scrap.it or not Scrap.it.pcs.ahead(pc) or not pc.in_use or not ide.is_visible_in_tree() or ide.busy or ide.sketch == "":
		_still = 0.0
		return
	var now := _key_now()
	if now != _seen:
		_seen = now
		_still = 0.0
		if now != _key:
			stop()
	_still += 0.25
	if _still > PAUSE and now != _key and Paths.arduino_cli() != "":
		_start(now)


## The sketch as it is now, with the files next to it, and the board it is for.
func _key_now() -> String:
	var from := Paths.sketches().path_join(ide.sketch)
	var files := Array(DirAccess.get_files_at(from)).filter(func(f): return f != ide.sketch + ".ino")
	return "|".join([ide.sketch, ide.target().kind, str(ide._code.text.hash())] + files.map(func(f): return "%s %d" % [f, FileAccess.get_modified_time(from.path_join(f))]))


func _source() -> String:
	return Paths.builds().path_join("ahead").path_join(ide.sketch)


func _build() -> String:
	return Paths.builds().path_join("ahead-%s-%s" % [ide.sketch, ide.target().kind])


func _start(key: String) -> void:
	stop()
	_key = key
	_code = -1
	var to := _source()
	DirAccess.make_dir_recursive_absolute(to)
	for f in DirAccess.get_files_at(to):
		DirAccess.remove_absolute(to.path_join(f))
	var from := Paths.sketches().path_join(ide.sketch)
	for f in DirAccess.get_files_at(from):
		DirAccess.copy_absolute(from.path_join(f), to.path_join(f))
	var ino := FileAccess.open(to.path_join(ide.sketch + ".ino"), FileAccess.WRITE)
	if ino == null:
		return
	ino.store_string(ide._code.text)
	ino.close()
	_pid = OS.create_process("sh", ["-c", "f=$1; shift; exec nice -n 15 \"$@\" > \"$f\" 2>&1", "sh", _build() + ".txt", Paths.arduino_cli()] + ide.arguments(ide.target().kind, _build(), to))


func _running() -> bool:
	if _pid < 0:
		return false
	if OS.is_process_running(_pid):
		return true
	_code = OS.get_process_exit_code(_pid)
	_pid = -1
	return false


## Gives up what it is doing. The compilers it started have to go too: one that lives on would write what
## was there before into the next build. They share its session, which has the number of the process.
func stop() -> void:
	if _running():
		OS.execute("pkill", ["-KILL", "-s", str(_pid)])
		OS.kill(_pid)
		_pid = -1
	_key = ""


func _exit_tree() -> void:
	stop()


## The finished build of the sketch as it is now: {dir, text}. Waits for one that is under way. {} when there is
## none, or when it went wrong: then it is compiled again, to show why.
func finish() -> Dictionary:
	if _key == "" or _key != _key_now():
		return {}
	var dir := _build()
	while _running():
		await get_tree().process_frame
	return {"dir": dir, "text": FileAccess.get_file_as_string(dir + ".txt")} if _code == 0 else {}
