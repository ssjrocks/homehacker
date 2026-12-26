class_name Paths
## Where the game keeps files and finds its tools. Sketches are real folders the player can open.


static func _dir(sub: String) -> String:
	var d := OS.get_user_data_dir().path_join(sub)
	DirAccess.make_dir_recursive_absolute(d)
	return d


static func chips() -> String:
	return _dir("chips")


static func sketches() -> String:
	return _dir("sketches")


static func builds() -> String:
	return _dir("builds")


static func library() -> String:
	return _dir("libraries/MakerParts")


## The folder arduino-cli gets as its own when the game installs a library.
static func arduino() -> String:
	return _dir("arduino")


static func downloads() -> String:
	return _dir("downloads")


## The player's circuit board designs, one file for each.
static func circuits() -> String:
	return _dir("circuits")


## The player's designs for the 3D printer, one file for each.
static func shapes() -> String:
	return _dir("shapes")


## STL files that go out to other programs or come in from them.
static func stl() -> String:
	return _dir("shapes/stl")


## The shapes of what the player has printed.
static func prints() -> String:
	return _dir("prints")


static func videos() -> String:
	return _dir("videos")


static func save_file() -> String:
	return OS.get_user_data_dir().path_join("save.json")


static func emulator() -> String:
	var beside := OS.get_executable_path().get_base_dir().path_join("esp-emu")
	if FileAccess.file_exists(beside):
		return beside
	return ProjectSettings.globalize_path("res://").path_join("../vendor/esp-emu/esp-emu").simplify_path()


## arduino-cli, which a desktop launcher's short PATH may not include.
static func arduino_cli() -> String:
	var home := OS.get_environment("HOME")
	var dirs := OS.get_environment("PATH").split(":", false)
	dirs.append_array([home.path_join(".local/bin"), home.path_join("bin"), "/usr/local/bin", "/snap/bin"])
	for d in dirs:
		if FileAccess.file_exists(d.path_join("arduino-cli")):
			return d.path_join("arduino-cli")
	return ""


## The small file every ESP32 upload includes, from the newest installed ESP32 core.
static func boot_app0() -> String:
	var base := OS.get_environment("HOME").path_join(".arduino15/packages/esp32/hardware/esp32")
	var versions := Array(DirAccess.get_directories_at(base))
	versions.sort_custom(func(a, b): return a.naturalnocasecmp_to(b) > 0)
	for v in versions:
		var f := base.path_join(v).path_join("tools/partitions/boot_app0.bin")
		if FileAccess.file_exists(f):
			return f
	return ""
