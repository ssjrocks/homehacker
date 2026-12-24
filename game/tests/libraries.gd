extends "res://tests/kit.gd"
## The library manager, with an index of made-up libraries (tools/make_test_libraries.py): a sketch
## that misses one, finding and installing it, its example on a Nano, and taking it away again.


func buttons(n: Node, text: String) -> Array:
	return n.find_children("*", "Button", true, false).filter(func(b): return b.text == text and b.is_visible_in_tree())


func steps() -> void:
	var ide: AppIde = main.laptop.desk.ide
	var page: LibraryPage = ide._libraries
	main.open_laptop()
	main.laptop.desk.show_app("Sketchbook")
	var b: ProtoBoard = main.boards[0]
	var chip := b.add_part({"kind": "nano", "c": 2, "y": 6, "rot": 0})
	b.plug(chip, main.laptop)
	ide.refresh_ports()
	ide.choose(chip)
	ide.new_sketch()
	ide._code.text = "#include <MakerBlinker.h>\nvoid setup() {}\nvoid loop() {}\n"
	ide.compile(false)
	await until(func(): return not ide.busy, 60)
	check(ide._out.get_parsed_text().contains("Look for it"), "a missing library is offered: %s" % ide._out.get_parsed_text().right(160).c_escape())
	await shot("library_1_missing")
	ide._out.meta_clicked.emit("MakerBlinker.h")
	await need(await until(func(): return not page.busy and page.found.size() > 0, 15), "and found: %s" % page._said.text)
	check(page.found[0].name == "Maker Blinker" and page.found[0].needs == ["Maker Timer"], "the right one comes first: %s" % [page.found.map(func(l): return l.name)])
	await shot("library_2_found")
	page.search("blin")
	await until(func(): return not page.busy, 15)
	check(page.found.size() == 2, "two have blin in them")
	page.install("Maker Blinker")
	check(await until(func(): return not page.busy and page.installed.has("Maker Blinker"), 30) and page.installed.has("Maker Timer"), "installs it with what it needs: %s" % page._said.text)
	check(buttons(page, "Remove").size() == 1 and buttons(page, "Install").size() == 1 and buttons(page, "Examples").size() == 1, "its buttons change")
	await shot("library_3_installed")
	page.opened.emit(page.installed["Maker Blinker"].examples[0])
	check(ide.sketch == "Blink_Fast" and not page.visible and ide._code.text.contains("MakerBlinker blinker"), "its example opens as a sketch")
	ide.compile(true)
	await until(func(): return not ide.busy, 60)
	check(ide._out.get_parsed_text().contains("Uploaded"), "and runs on a Nano: %s" % ide._out.get_parsed_text().right(120).c_escape())
	var seen := {}
	await until(func():
		seen[b.looks[chip].level > 0.1] = true
		return seen.size() == 2, 5)
	check(seen.size() == 2 and b.logs[chip].contains("blinking"), "the LED blinks")
	page.opened.emit(page.installed["Maker Blinker"].examples[0])
	check(ide.sketch == "Blink_Fast_2" and FileAccess.file_exists(Paths.sketches().path_join("Blink_Fast_2/speed.h")), "a second copy gets a name of its own")
	ide.show_libraries(true)
	page.show_installed()
	await until(func(): return not page.busy, 15)
	check(page._list.get_child_count() == 2, "both are listed: %s" % page._said.text)
	page.remove("Maker Blinker")
	await until(func(): return not page.busy, 15)
	check(not page.installed.has("Maker Blinker") and page.installed.has("Maker Timer"), "and one can go again")
	page.search("surely not there")
	await until(func(): return not page.busy, 15)
	check(page._said.text.begins_with("Nothing found"), page._said.text)
	# An old list has to come from the internet, and there is none here.
	OS.execute("touch", ["-d", "2020-01-01", OS.get_environment("ARDUINO_DIRECTORIES_DATA").path_join("library_index.json")])
	page.search("timer")
	await until(func(): return not page.busy, 15)
	check(page._said.text.contains("can't be reached"), page._said.text)
	for k in LibraryPage.FOR:
		if not Parts.INFO.has(k):
			check(false, k + " is no part")
	ide.show_libraries(false)
	check(ide._code.is_visible_in_tree() and not page.visible, "back to the sketch")
