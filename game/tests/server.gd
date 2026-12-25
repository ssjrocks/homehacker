extends "res://tests/kit.gd"
## The garage's server: buying it, a weather station that reports to it, its page on the laptop,
## messages back to the board, cable and Wi-Fi, being switched off, and saving.


func card(page: PageServer, topic: String) -> PageServer.TopicCard:
	return page._by_topic.get(topic)


func value(page: PageServer, topic: String) -> String:
	return card(page, topic)._value.text if card(page, topic) else ""


func steps() -> void:
	var net: Network = main.network
	var l: Laptop = main.laptop
	var browser: AppBrowser = l.desk.browser
	check(Goods.SHELVES.Network.has("server") and Goods.price("server") < 100.0, "the shop has one for %s" % Bank.dollars(Goods.price("server")))
	await need(await until(func(): return l.wifi.on.get("ssid", "") == "garage", 5), "the laptop is on the garage's Wi-Fi")
	l.desk.show_app("Browser")
	browser.go("http://server/")
	check(browser._page.visible and browser._page.text.contains("Parts Bin sells one"), "without one: " + browser._page.get_parsed_text().c_escape())
	var s: NetGear = main.add_furniture("server")
	s.put_down(Vector3(0.55, World.BENCH_TOP, -2.55), 0.0)
	await wait(0.5)
	check(s.host == "server" and s.uplink and not s.wired, "it joins the Wi-Fi by itself: %s at %s" % [s.host, s.ip])
	browser.go(AppBrowser.HOME)
	check(browser._page.text.contains("http://server/"), "the router's page lists it")
	browser.go("http://server/")
	var page: PageServer = browser._sites.server
	await wait(0.4)
	check(page.visible and page._none.visible, "its page is still empty")

	# A weather station that reports.
	var b: ProtoBoard = main.boards[0]
	Builds.lay(b, "Weather station")
	b.put_down(Vector3(0.0, World.BENCH_TOP + 0.003, -2.4), 0.0)
	var chip: int = b.chips()[0].id
	b.plug(chip, l)
	b.sim.set_usb(chip, true)
	await wait(0.5)
	b.sim.flash(chip, ProjectSettings.globalize_path("res://../build/examples/mqtt_weather"), "mqtt_weather", Paths.boot_app0())
	await b.flashed
	await need(await until(func(): return value(page, "garage/warmth").is_valid_float() and value(page, "garage/humidity").is_valid_float(), 30), "the board's readings are on the page")
	check(value(page, "garage/warmth").to_float() > 5.0 and value(page, "garage/humidity").to_float() > 5.0, "%s degrees and %s %%" % [value(page, "garage/warmth"), value(page, "garage/humidity")])
	check(page._who.text.contains("1 board"), page._who.text)
	var climate: int = b.parts.filter(func(d): return d.kind == "dht22")[0].id
	check(await until(func(): return card(page, "garage/warmth")._curve.points.size() > 2, 12), "and a curve grows")

	# The other way: text for the LCD, and the lamp's button.
	var lcd: int = b.parts.filter(func(d): return d.kind == "lcd1602")[0].id
	var before: PackedByteArray = b.looks[lcd].frame.duplicate()
	page._topic.text = "garage/note"
	page._text.text = "Hello garage"
	page.send()
	check(value(page, "garage/note") == "Hello garage", "a note of one's own is there at once")
	check(await until(func(): return _bottom(b.looks[lcd].frame) != _bottom(before), 5), "and shows up on the LCD")
	page._topic.text = "garage/lamp"
	page._text.text = "on"
	page.send()
	check(await until(func(): return b.looks[chip].level > 0.05, 5), "the board's lamp goes on")
	card(page, "garage/lamp")._switch.pressed.emit()
	check(value(page, "garage/lamp") == "off" and await until(func(): return b.looks[chip].level < 0.01, 5), "and off again with the button")
	page._topic.text = "garage/#"
	page.send()
	check(page._said.text.contains("no + or #"), "a topic that can't be: " + page._said.text)
	page._topic.text = "garage/lamp"
	page.forget()
	check(card(page, "garage/lamp") == null, "a topic can be removed")
	main.open_laptop(l)
	await wait(1.2)
	await shot("server_1_page")
	main.close_laptop()
	main.player.global_position = Vector3(0.3, 0.02, -1.6)
	face(s.global_position + Vector3(0, 0.03, 0))
	await wait(0.5)
	await shot("server_2_box")

	# Switched off, it is gone for everybody. What it kept is still there afterwards.
	s.on = false
	await wait(0.5)
	check(page._head.text.contains("no answer"), "switched off: " + page._who.text)
	s.on = true
	await wait(0.5)
	check(value(page, "garage/note") == "Hello garage", "on again, it still has the note")
	check(await until(func(): return page._who.text.contains("1 board"), 25), "and the board comes back by itself")

	# Too far away, then by cable, and a second one.
	s.put_down(Vector3(0, 0, 160), 0.0)
	await wait(0.5)
	check(s.ailing().contains("on no network") and s.host == "", "too far away: " + s.ailing())
	s.put_down(Vector3(0.55, World.BENCH_TOP, -2.55), 0.0)
	main.bank.give("cable_10")
	s.ssid = "nowhere"
	net.plug(s, net.find_gear(Network.HOME), "cable_10")
	check(s.wired and s.host == "server" and s.ailing() == "", "by cable it needs no Wi-Fi")
	main.open_gear(s)
	await wait(0.6)
	await shot("server_3_settings")
	main._gear.close()
	var two: NetGear = main.add_furniture("server")
	two.put_down(Vector3(0.75, World.BENCH_TOP, -2.55), 0.0)
	await wait(0.5)
	check(two.host == "server2" and two.ip != s.ip, "a second one is called %s, at %s" % [two.host, two.ip])

	# Saved, with what it keeps.
	main.save()
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var again: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await wait(1.0)
	var s2: NetGear = again.network.find_gear(s.uid)
	check(s2 != null and s2.wired and s2.host == "server", "it is back after loading")
	check(BoardSim.server_kept(s.uid).get("garage/note", "") == "Hello garage", "and knows the note: %s" % [BoardSim.server_kept(s.uid).keys()])
	for x in again.boards:
		x.sim.close()
	again.queue_free()
	await frames(10)
	main.process_mode = Node.PROCESS_MODE_INHERIT
	main.close_laptop()
	b.set_input(climate, 0.0)


## The second line of an LCD's picture.
func _bottom(frame: PackedByteArray) -> PackedByteArray:
	return frame.slice(frame.size() / 2)
