class_name SelfCheck
extends Node
## Proves this copy of the game works, without touching the player's garage:
##   homehacker.x86_64 --headless -- --self-check
## Builds the blinker, compiles it, flashes it and watches the LED. Exit code 0 means all is well.

var main: Node


static func wanted() -> bool:
	return "--self-check" in OS.get_cmdline_user_args()


func _ready() -> void:
	_run.call_deferred()


func _until(test: Callable, most: float) -> bool:
	var end := Time.get_ticks_msec() + most * 1000.0
	while Time.get_ticks_msec() < end:
		if test.call():
			return true
		await get_tree().process_frame
	return false


func _say(ok: bool, what: String) -> bool:
	print("%s %s" % ["ok   " if ok else "FAIL ", what])
	return ok


func _run() -> void:
	print("Homehacker %s self-check" % ProjectSettings.get_setting("application/config/version"))
	var ok := await _steps()
	print("self-check passed" if ok else "self-check failed")
	for b in main.boards:
		b.sim.close()
	get_tree().quit(0 if ok else 1)


func _steps() -> bool:
	if not _say(FileAccess.file_exists(Paths.emulator()), "ESP32 emulator: " + Paths.emulator()):
		return false
	if not _say(Paths.arduino_cli() != "", "arduino-cli: " + Paths.arduino_cli()):
		return false
	var b: ProtoBoard = main.boards[0]
	Builds.lay(b, "Blink")
	var chip: int = b.chips()[0].id
	var ide: AppIde = main.laptop.desk.ide
	_say(b.plug(chip, main.laptop), "USB cable plugged in")
	ide.refresh_ports()
	ide.open("blink")
	ide.choose(chip)
	ide.compile(true)
	await _until(func(): return not ide.busy, 240.0)
	if not _say(await _until(func(): return "blink 2" in str(b.logs[chip]), 15.0), "blink compiled, uploaded and running"):
		print(ide._out.get_parsed_text())
		return false
	var led: int = b.parts.filter(func(p): return p.kind == "led")[0].id
	var lit := await _until(func(): return b.looks[led].level > 0.05, 5.0)
	var dark := await _until(func(): return b.looks[led].level < 0.01, 5.0)
	return _say(lit and dark, "the LED blinks")
