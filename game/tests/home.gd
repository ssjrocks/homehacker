extends "res://tests/kit.gd"
## A board with a home box: light, door, blind and bell of the garage, with the example sketches.
## Parts: box (default), web, mqtt, look.
var home: Home
var b: ProtoBoard


func steps() -> void:
	home = main.addons.filter(func(a): return a is Home)[0]
	await wait(0.3)
	await call(OS.get_environment("HH_PART") if OS.get_environment("HH_PART") else "box")


## The ready-made board on the bench, with a sketch.
func made(sketch: String) -> void:
	b = main.add_board()
	b.put_down(World.BENCH_AT + Vector3(0, World.BENCH_TOP + 0.003, 0), 0.0)
	Builds.lay(b, "Smart garage")
	var chip: int = b.chips()[0].id
	b.plug(chip, main.laptop)
	b.sim.set_usb(chip, true)
	await wait(0.5)
	b.sim.flash(chip, ProjectSettings.globalize_path("res://../build/examples/" + sketch), sketch, Paths.boot_app0())
	await b.flashed


func shut(is_shut: bool) -> bool:
	return await until(func(): return home.shut == (1.0 if is_shut else 0.0), 14.0)


func stand(at: Vector3) -> void:
	main.player.global_position = at
	main.player.velocity = Vector3.ZERO


func box() -> void:
	main.bank.free_parts = true
	check(home.shut == 0.0 and home.down == 0.0 and Game.strip_light == 1.0, "a garage without a box: light on, door open, blind up")
	stand(Vector3(0.5, 0.02, 0.5))
	await made("bell_light")
	check(await until(func(): return home.keeper == b and home.asked == Home.LIGHT, 8.0), "the box is powered and says light")
	main.deliver({"led": 1})
	var dark := [0]
	var was := true
	for i in 100:
		await wait(0.05)
		if home._lit != was:
			was = home._lit
			dark[0] += int(not was)
	check(dark[0] >= 4, "a parcel rings, and the sketch blinks the light: %d times" % dark[0])
	check(home._lit, "then it is on again")


## The web page's buttons, and what they do in the garage.
func web() -> void:
	main.bank.free_parts = true
	stand(Vector3(0.5, 0.02, 0.5))
	await made("smart_garage")
	var browser: AppBrowser = main.laptop.desk.browser
	main.laptop.desk.show_app("Browser")
	if not await need(await until(func(): return browser.devices().size() == 1, 30.0), "it joins the Wi-Fi"):
		return
	var ip: String = browser.devices().keys()[0]
	var page := func(path: String, says: String) -> bool:
		browser.go("http://%s/%s" % [ip, path])
		return await until(func(): return browser._page.text.contains(says), 8.0)
	check(await page.call("", "My garage"), "its page: %s" % browser._page.get_parsed_text().left(200).c_escape())
	var bright := Game.light(Vector3(0, 1, -2))
	check(await page.call("light", "The light is off"), "a click on the light")
	await wait(0.3)
	check(not home._lit and Game.light(Vector3(0, 1, -2)) < bright * 0.8, "it is off, and a sensor sees that: %.0f lux instead of %.0f" % [Game.light(Vector3(0, 1, -2)), bright])
	check(await page.call("blind", "The blind is down") and await until(func(): return home.down == 1.0, 8.0), "the blind comes down")
	# the door, with somebody under it
	stand(Vector3(0.3, 0.02, Home.FRONT))
	check(await page.call("door", "The door is shut"), "a click on the door")
	await wait(11.0)
	check(home.shut < 0.5, "it doesn't come down on the player: %.2f" % home.shut)
	stand(Vector3(0.5, 0.02, 0.5))
	check(await shut(true), "then it shuts")
	check(Game.light(Vector3(0, 1, 2.5)) < 100.0, "and it is dark: %.0f lux at the door" % Game.light(Vector3(0, 1, 2.5)))
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(0.4, 0.6, 1.5), Vector3(0.4, 0.6, 5.0)))
	check(hit and absf(hit.position.z - Home.FRONT) < 0.1, "nobody gets through: %s" % hit.get("position", "nothing"))
	stand(Vector3(1.86, 0.02, 1.9))
	await wait(0.2)
	face(Vector3(1.86, 1.09, 2.94))
	await wait(0.2)
	check(main.player.target is Usable and main.player.target.title == "garage door", "the button at the wall: %s" % [main.player._ray(3)])
	await tap(KEY_F)
	check(await shut(false), "F opens it by hand")
	check(await page.call("door", "The door is open") and await page.call("door", "The door is shut"), "the page can shut it again")
	check(await shut(true), "and does")
	main.deliver({"led": 1})
	await wait(1.0)
	check(await page.call("", "rang 1 times"), "it counted the bell: %s" % browser._page.get_parsed_text().right(60).c_escape())
	# without the board everything is as it always was
	b.unplug(b.chips()[0].id)
	b.remove(b.parts.filter(func(d): return d.kind == "homebox")[0].id)
	check(await shut(false) and home.down < 0.3 and home._lit, "without the box: door open, blind going up, light on")


## Over the home server.
func mqtt() -> void:
	main.bank.free_parts = true
	stand(Vector3(0.5, 0.02, 0.5))
	var s: NetGear = main.add_furniture("server")
	s.put_down(Vector3(0.55, World.BENCH_TOP, -2.55), 0.0)
	await made("mqtt_garage")
	var browser: AppBrowser = main.laptop.desk.browser
	main.laptop.desk.show_app("Browser")
	browser.go("http://server/")
	var page: PageServer = browser._sites.server
	await need(await until(func(): return page._who.text.contains("1 board"), 30.0), "the board is with the server: %s" % page._who.text)
	await wait(1.0)
	var send := func(topic: String, text: String) -> void:
		page._topic.text = topic
		page._text.text = text
		page.send()
	send.call("garage/light", "off")
	check(await until(func(): return not home._lit, 6.0), "garage/light off")
	send.call("garage/door", "shut")
	send.call("garage/blind", "down")
	check(await shut(true) and home.down == 1.0, "garage/door shut, and garage/blind down")
	main.deliver({"led": 1})
	check(await until(func(): return page._by_topic.has("garage/bell") and page._by_topic["garage/bell"]._value.text == "rings", 3.0), "garage/bell says that somebody rings")
	send.call("garage/door", "open")
	check(await shut(false), "and it opens again")


func look() -> void:
	main.bank.free_parts = true
	await made("smart_garage")
	await wait(0.5)
	home.set_process(false)
	for how in [[0.0, 0.0, true, "open"], [0.55, 0.5, true, "half"], [1.0, 1.0, false, "shut"]]:
		if OS.has_environment("HH_ONLY") and OS.get_environment("HH_ONLY") != how[3]:
			continue
		home.shut = how[0]
		home.down = how[1]
		home._pose()
		main.world.strips(how[2])
		await near("home_%s_in" % how[3], Vector3(2.6, 1.9, -2.4), Vector3(-1.2, 1.2, 2.2))
		if how[0] > 0.0:
			await near("home_%s_out" % how[3], Vector3(2.8, 1.7, 7.0), Vector3(0.4, 1.3, 3.0))
	main.world.strips(true)
	await near("home_board", b.global_position + Vector3(0.02, 0.10, 0.09), b.global_position + Vector3(0.012, 0.0, 0.0))


## A picture from close by, with a camera of its own.
func near(name_: String, from: Vector3, at: Vector3) -> void:
	var cam := Camera3D.new()
	cam.fov = 60.0
	cam.near = 0.02
	main.add_child(cam)
	cam.global_position = from
	cam.look_at(at)
	cam.make_current()
	await wait(0.3)
	await shot(name_)
	cam.queue_free()
