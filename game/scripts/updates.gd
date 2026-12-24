class_name Updates
extends Node
## Looks for a newer release on GitHub and, when the player agrees, installs it over this copy.
## Sends nothing but ordinary download requests.

const FEED := "https://api.github.com/repos/ssjrocks/homehacker/releases/latest"

var main: Node
var _asked := false


func _ready() -> void:
	# Only a released copy looks by itself, not a run from the editor.
	if not OS.has_feature("editor") and OS.get_environment("HH_NO_UPDATE") == "":
		check(false)


static func newer(a: String, b: String) -> bool:
	var x := a.trim_prefix("v").split(".")
	var y := b.trim_prefix("v").split(".")
	for i in 3:
		var p := x[i].to_int() if i < x.size() else 0
		var q := y[i].to_int() if i < y.size() else 0
		if p != q:
			return p > q
	return false


func _fetch(url: String, to_file := "") -> Array:
	var h := HTTPRequest.new()
	h.timeout = 0.0 if to_file else 15.0
	h.download_file = to_file
	add_child(h)
	if h.request(url, ["User-Agent: homehacker"]) != OK:
		h.queue_free()
		return [false, 0, PackedByteArray()]
	var r: Array = await h.request_completed
	h.queue_free()
	return [r[0] == HTTPRequest.RESULT_SUCCESS, r[1], r[3]]


func check(asked: bool) -> void:
	_asked = asked
	var now := str(ProjectSettings.get_setting("application/config/version"))
	var r := await _fetch(FEED)
	if not r[0] or r[1] != 200:
		_tell("No release has been published yet." if r[1] == 404 else "Couldn't reach GitHub to look for updates.")
		return
	var d: Variant = JSON.parse_string(r[2].get_string_from_utf8())
	if not d is Dictionary or not newer(str(d.get("tag_name", "")), now):
		_tell("This is the newest version.")
		return
	var pack := ""
	var sums := ""
	for a in d.assets:
		if str(a.name).ends_with("linux-x86_64.tar.gz"):
			pack = a.browser_download_url
		elif a.name == "SHA256SUMS.txt":
			sums = a.browser_download_url
	_offer(str(d.tag_name), pack, sums, str(d.html_url))


func _tell(text: String) -> void:
	if _asked:
		main.toast(text)


func _offer(version: String, pack: String, sums: String, page: String) -> void:
	var c := ConfirmationDialog.new()
	c.title = "Update"
	c.dialog_text = "Homehacker %s is out.\nInstall it now? Your garage is saved first and the game restarts." % version
	c.ok_button_text = "Install"
	c.cancel_button_text = "Later"
	main.add_child(c)
	var before := Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	c.confirmed.connect(func():
		if OS.has_feature("editor") or pack == "" or sums == "":
			OS.shell_open(page)
		else:
			_install(pack, sums))
	c.visibility_changed.connect(func():
		if not c.visible:
			Input.mouse_mode = before)
	c.popup_centered()


func _install(pack: String, sums: String) -> void:
	main.toast("Downloading the update...", 600.0)
	var dir := OS.get_user_data_dir().path_join("update")
	DirAccess.make_dir_recursive_absolute(dir)
	var file := dir.path_join(pack.get_file())
	var list := await _fetch(sums)
	var got := await _fetch(pack, file)
	if not list[0] or list[1] != 200 or not got[0] or got[1] != 200:
		main.toast("The download failed. Nothing was changed.")
		return
	var want := ""
	for line in list[2].get_string_from_utf8().split("\n"):
		if line.ends_with(pack.get_file()):
			want = line.get_slice(" ", 0)
	if want == "" or FileAccess.get_sha256(file) != want:
		DirAccess.remove_absolute(file)
		main.toast("The download is damaged. Nothing was changed.")
		return
	# Unpack next to the game, then swap file by file; a running program's file can be replaced
	# by renaming over it.
	var exe := OS.get_executable_path()  # asked now: once replaced, Linux calls it "... (deleted)"
	var home := exe.get_base_dir()
	var fresh := home.path_join(".update")
	DirAccess.make_dir_recursive_absolute(fresh)
	var out := []
	if OS.execute("tar", ["-xzf", file, "-C", fresh, "--strip-components=1"], out, true) != 0:
		main.toast("Couldn't unpack the update into %s. Nothing was changed." % home)
		return
	DirAccess.remove_absolute(file)
	for f in DirAccess.get_files_at(fresh):
		if DirAccess.rename_absolute(fresh.path_join(f), home.path_join(f)) != OK:
			main.toast("Couldn't replace %s. Download the new version by hand." % f)
			return
	DirAccess.remove_absolute(fresh)
	main.quit()  # saves first
	OS.create_process(exe, OS.get_cmdline_args())
