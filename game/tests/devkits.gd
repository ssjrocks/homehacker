extends "res://tests/kit.gd"
## Flashes a small sketch, built for each kind of board by its real toolchain, and listens to it.
## The compiled files are in build/kinds (tools/build_kinds.sh makes them).

const KINDS := {"uno": [6, 6], "xiao_c3": [2, 4], "xiao_s3": [2, 4], "esp32c6": [2, 3], "esp32s3": [2, 3]}

var heard := {}


func steps() -> void:
	main.player.global_position = Vector3(0, 0.02, 2.0)
	var i := 0
	for k in KINDS:
		_one(k, Vector3(-1.4 + i * 0.45, World.BENCH_TOP + 0.003, -2.4))
		i += 1
	await until(func(): return heard.size() == KINDS.size(), 60)
	for k in KINDS:
		check(heard.get(k, false), "%s runs its own sketch" % Parts.INFO[k].name)


func _one(k: String, at: Vector3) -> void:
	var b: ProtoBoard = main.add_board()
	b.put_down(at, 0.0)
	var chip := b.add_part({"kind": k, "c": KINDS[k][0], "y": KINDS[k][1], "rot": 0})
	if chip < 0:
		check(false, "%s fits" % k)
		return
	b.plug(chip, main.laptop)
	b.sim.set_usb(chip, true)
	b.logs[chip] = ""
	await wait(0.5)
	b.sim.flash(chip, ProjectSettings.globalize_path("res://../build/kinds/" + k), "hello", Paths.boot_app0())
	var r: Array = await b.flashed
	if r[1] != "":
		check(false, "%s takes the sketch: %s" % [k, r[1]])
	if not await until(func(): return b.logs[chip].contains("hello 3"), 45):
		print("  %s said: %s" % [k, b.logs[chip].right(300).c_escape()])
		heard[k] = false
		return
	heard[k] = true
