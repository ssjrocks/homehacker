extends "res://tests/kit.gd"
## The garage's network: how far it reaches, a board's page on the laptop, routers, masts, cables and
## repeaters from the shop, a board's own network, and saving it all.

var net: Network
var ip := ""


## The signal between the router's antenna and a device at a point.
func level(at: Vector3, gain := 0.0) -> float:
	return Network.reach(net.find_gear(Network.HOME).antenna(), {"at": at, "gain": gain})


func sketch(b: ProtoBoard, chip: int, dir: String) -> void:
	b.plug(chip, main.laptop)
	b.sim.set_usb(chip, true)
	b.logs[chip] = ""
	await wait(0.5)
	b.sim.flash(chip, ProjectSettings.globalize_path("res://../build/" + dir), "wifi_proof" if dir.ends_with("wifi_c3") else dir.get_file(), Paths.boot_app0())
	await b.flashed


func page_has(text: String, most := 8.0) -> bool:
	return await until(func(): return main.laptop.desk.browser._page.text.contains(text), most)


func steps() -> void:
	net = main.network
	var bank: Bank = main.bank
	bank.money = 1000.0
	var l: Laptop = main.laptop
	var browser: AppBrowser = l.desk.browser
	var router := net.find_gear(Network.HOME)
	await need(router != null and router.global_position.distance_to(World.ROUTER_AT) < 0.03, "the garage's router stands on its shelf")
	print("  signal in the garage %.0f, at the pad %.0f, 20 m up %.0f, 50 m up %.0f, 60 m out %.0f, behind the house %.0f" % [level(Vector3(-1, 1, 0)),
		level(World.PAD_AT + Vector3(0, 0.5, 0)), level(World.PAD_AT + Vector3(0, 20, 0)), level(World.PAD_AT + Vector3(0, 50, 0)), level(Vector3(0, 1, 60)), level(Vector3(13, 1, -1))])
	check(level(Vector3(-1, 1, 0)) > -55.0, "strong in the garage")
	check(level(Vector3(0, 1, 10)) > level(Vector3(0, 1, 40)) + 10.0, "weaker further away")
	check(level(Vector3(13, 1, -1)) < level(Vector3(0, 1, 12)) - 10.0, "the house is in the way")
	check(await until(func(): return l.wifi.on.get("ssid", "") == "garage", 3), "the laptop joins the garage's Wi-Fi at %d dBm" % l.wifi.on.get("rssi", -100))
	check(await until(func(): return l.desk._net.text == "garage" and l.desk._bars.rssi > -70, 2), "and the taskbar shows it")

	# A board's page, over the air.
	var b: ProtoBoard = main.boards[0]
	Builds.lay(b, "Rocket logger")
	var chip: int = b.chips()[0].id
	await sketch(b, chip, "examples/rocket_live")
	b.unplug(chip)
	await need(await until(func(): return browser.devices().size() == 1, 20), "a board joins the Wi-Fi")
	ip = browser.devices().keys()[0]
	l.desk.show_app("Browser")
	browser.go(AppBrowser.HOME)
	check(browser._page.text.contains(ip) and browser._page.text.contains("dBm"), "the router's page lists it: %s" % browser._page.get_parsed_text().c_escape())
	browser.go("http://%s/" % ip)
	await need(await page_has("Highest"), "its page: %s" % browser._page.get_parsed_text().left(200).c_escape())
	var first := browser._good
	check(await until(func(): return browser._good > first + 1.5, 6), "the page loads itself again")
	main.open_laptop()
	browser.go(AppBrowser.SETTINGS)
	await wait(0.6)
	check(browser._box.gear == router and browser._box.is_visible_in_tree(), "the router's settings open in the browser too")
	await shot("net_0_settings_page")
	browser.go("http://partsbin/")
	browser._sites["partsbin"].show_shelf("Network")
	await wait(0.6 if DisplayServer.get_name() == "headless" else 3.0)
	await shot("net_0_shop")
	browser.go("http://%s/" % ip)
	await page_has("Highest")
	await wait(0.5)
	check(browser._live.visible and browser._live_text.text == "Live", "and says that it is live")
	await shot("net_1_live")

	# Out of reach, and back.
	b.put_down(Vector3(0, 0.01, 110), 0.0)
	check(await until(func(): return browser._live_text.text.begins_with("No signal"), 12), "110 m out: " + browser._live_text.text)
	check(browser._page.text.contains("Highest"), "the last page stays up")
	check(await until(func(): return browser.devices().is_empty(), 6), "and the board is off the network")
	await shot("net_2_lost")
	main.close_laptop()

	# A mast from the shop, on a cable.
	for g in ["ap_mast", "cable_60", "repeater", "switch", "cable_10", "cable_10", "router", "cable_20"]:
		bank.put_in_basket(g)
	check(bank.order(), "ordered network gear for %s" % Bank.dollars(1000.0 - bank.money))
	bank.orders[0].left = 0.1
	await until(func(): return main.parcels.size() == 5, 3)
	for p in main.parcels.duplicate():
		main.player.held = null
		main.open_parcel(p)
		if main.player.held:
			var f: Furniture = main.player.held
			main.player.held = null
			f.put_down({"ap_mast": Vector3(3, 0, 45), "repeater": Vector3(0, 0, 40), "switch": Vector3(-1.2, World.BENCH_TOP, -2.4), "router": Vector3(-8, 0, 30)}[f.model], 0.0)
	await frames(3)
	var gear := {}
	for g in net.gear():
		if g != router:
			gear[g.model] = g
	await need(gear.size() == 4 and bank.count("cable_10") == 2, "four boxes unpacked, and the cables are in the drawers")
	var mast: NetGear = gear.ap_mast
	check(net.cable_for(router, mast) == "cable_60" and net.cable_for(router, gear.switch) == "cable_10", "%.0f m to the mast, %.0f m to the bench" % [Network.metres(router.plug_point(), mast.plug_point()), Network.metres(router.plug_point(), gear.switch.plug_point())])
	check(not net.online(mast.lan), "without a cable the mast is on its own")
	main.player.global_position = Vector3(0.9, 0.02, -1.7)
	await frames(6)
	face(router.global_position + Vector3(0, 0.07, 0))
	await frames(6)
	check(main.player.target == router, "looking at the router")
	await tap(KEY_F)
	await need(main.mode == "gear", "F opens its settings")
	await wait(0.6)
	await shot("net_3_settings")
	var plug := button(main._gear, "Plug in the 60 m cable")
	await need(plug != null, "it offers the long cable")
	plug.pressed.emit()
	await frames(3)
	check(net.cables.size() == 1 and bank.count("cable_60") == 0, "plugged in")
	check(mast.ssid == "garage" and mast.password == router.password and net.online(mast.lan), "the mast takes over the router's network")
	await tap(KEY_ESCAPE)
	check(main.mode == "walk", "Esc closes the settings")
	check(await until(func(): return browser.devices().has(ip), 15), "the board far out is back, over the mast at %s dBm" % browser.devices().get(ip, {}).get("rssi", "?"))
	check(browser.devices().get(ip, {}).get("bssid", [0])[-1] == mast.uid, "which is the one it uses")
	first = browser._good
	check(await until(func(): return browser._good > first and browser._live_text.text == "Live", 8), "and its page is live again")
	main.player.global_position = Vector3(3.5, 0.02, 41)
	face(mast.global_position + Vector3(0, 1.1, 0))
	await wait(0.4)
	await shot("net_4_mast")
	main.player.global_position = Vector3(-0.5, 0.02, 9)
	face(Vector3(0.6, 0.3, 3))
	await wait(0.4)
	await shot("net_5_cable")

	# The laptop goes along, and joins what is nearest.
	l.put_down(Vector3(2, 0.02, 47), 0.0)
	check(await until(func(): return l.wifi.on.get("bssid", [0])[-1] == mast.uid, 4), "out there the laptop uses the mast by itself, %d dBm" % l.wifi.on.get("rssi", -100))
	mast.on = false
	check(await until(func(): return l.wifi.on.get("bssid", [0])[-1] != mast.uid, 3), "switched off, it is gone")
	mast.on = true
	# Too far for the cable.
	mast.put_down(Vector3(3, 0, 75), 0.0)
	await wait(0.5)
	check(net.cables.is_empty() and bank.count("cable_60") == 1, "a cable that is too short comes out: " + main._toast.text)
	check(await until(func(): return l.wifi.on.get("bssid", [0])[-1] != mast.uid or not net.online(l.wifi.on.lan), 3), "the mast is on its own again")
	browser.go("http://partsbin/")
	check(await page_has("internet", 2) or not browser._page.visible or l.wifi.on.is_empty() or net.online(browser.lan()), "no shop without internet")
	mast.on = false

	# A repeater needs no cable.
	var rep: NetGear = gear.repeater
	rep.put_down(Vector3(0, 0, 30), 0.0)
	await wait(0.6)
	check(rep.uplink.get("rssi", -100) > -88 and rep.lan == router.lan, "the repeater hears the garage at %s dBm" % rep.uplink.get("rssi", "?"))
	check(await until(func(): return l.wifi.on.get("bssid", [0])[-1] == rep.uid, 4), "and the laptop out there uses it")
	rep.put_down(Vector3(0, 0, 160), 0.0)
	await wait(0.6)
	check(rep.uplink.is_empty() and rep.ailing().contains("can't hear"), "too far out: " + rep.ailing())
	rep.on = false

	# A router of its own, joined by hand, and the switch on the bench.
	var two: NetGear = gear.router
	var box := GearBox.new()
	box.net = net
	root.add_child(box)
	box.show_gear(two)
	box.visible = false
	check(not box.rename("field", "short"), "refused: " + box._trouble.text)
	check(box.rename("field", "watertowers"), "the second router is called field")
	l.put_down(Vector3(-7, 0.02, 32), 0.0)
	l.wifi.leave()
	await wait(0.5)
	var wifi: AppWifi = l.desk.wifi
	l.desk.show_app("Wi-Fi")
	check(l.wifi.list.any(func(h): return h.ssid == "field"), "the laptop lists %s" % [l.wifi.list.map(func(h): return "%s %d" % [h.ssid, h.rssi])])
	check(not wifi.connect_to("field", "wrongpassword"), "a wrong password: " + wifi._trouble)
	check(wifi.connect_to("field", "watertowers") and l.wifi.on.ssid == "field", "the right one joins")
	main.open_laptop()
	await wait(0.7)
	await shot("net_6_list")
	main.close_laptop()
	l.desk.show_app("Browser")
	browser.go("http://partsbin/")
	check(browser._page.text.contains("No internet"), "but it isn't on the internet")
	browser.go("http://%s/" % ip)
	check(await page_has("Can't reach"), "and doesn't reach the garage's board")
	net.plug(router, gear.switch, "cable_10")
	check(gear.switch.lan == router.lan, "the switch is on the garage's network")
	box.queue_free()

	# A board's own network.
	l.put_down(Vector3(-1.0, World.BENCH_TOP, -2.3), 0.0)
	b.put_down(Vector3(-0.4, World.BENCH_TOP, -2.4), 0.0)
	await sketch(b, chip, "proof/wifi_c3")
	await until(func(): return b.logs[chip].contains("ready"), 10)
	b.sim.serial_send(chip, "make shed secretkey\n".to_utf8_buffer())
	check(await until(func(): return l.wifi.list.any(func(h): return h.ssid == "shed"), 8), "a board makes a network of its own")
	check(wifi.connect_to("shed", "secretkey"), "and the laptop joins it")
	browser.go("http://192.168.4.1/")
	check(await until(func(): return not browser._page.text.contains("Loading"), 8) and not browser._page.text.contains("Can't reach"), "its page: " + browser._page.get_parsed_text().left(80).c_escape())
	check(browser.devices().has("192.168.4.1"), "the board is the only one there: %s" % [browser.devices().keys()])
	l.wifi.join("garage", Game.WIFI_PASSWORD)
	b.unplug(chip)

	# Save, and read it back.
	mast.put_down(Vector3(2, 0, 20), 0.3)
	net.plug(gear.switch, mast, "cable_60")
	main.save()
	var again: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await frames(4)
	var n2: Network = again.network
	check(n2.gear().size() == 5 and n2.find_gear(two.uid).ssid == "field" and not n2.find_gear(mast.uid).on, "all boxes come back with their settings")
	check(n2.cables.size() == 2 and n2.joined(n2.find_gear(gear.switch.uid), n2.find_gear(mast.uid)), "and the cables between them")
	check(again.laptop.wifi.known.has("field") and again.laptop.wifi.wanted == "garage", "the laptop still knows its networks")
	for x in again.boards:
		x.sim.close()
	again.queue_free()
	await frames(10)
