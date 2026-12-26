extends "res://tests/kit.gd"
## Straps cameras to things and films with them. HH_PART picks one part:
## onboard (buy one, strap it to the rocket, fly, fetch the film), crash (what breaks and what stays),
## hands (tables, boards, walls, turning and tilting), keep (saving, old garages, a full disk),
## cut (the cutting tools), upload (over good, bad and no Wi-Fi), income (what earns what, and sponsors),
## board (the board with a camera, whose sketch shows it on a page), live (the same in a flying rocket), cost (how long drawing takes with a camera running; needs the graphics card, and nothing checks it).

var cameras: Cameras
var bank: Bank


func steps() -> void:
	cameras = Cameras.of(main)
	bank = main.bank
	var part := OS.get_environment("HH_PART")
	for p in ["onboard", "crash", "hands", "keep", "cut", "upload", "income", "board", "live", "cost"]:
		if part == p or part == "" and p != "cost":
			print("  -- ", p)
			await call(p)


# ---- helpers

func walk_to(at: Vector3, near := 0.3) -> void:
	var p: Player = main.player
	press(KEY_W)
	press(KEY_SHIFT)
	await until(func():
		face(Vector3(at.x, p.cam.global_position.y - 0.4, at.z))
		return Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length() < near, 30)
	press(KEY_W, false)
	press(KEY_SHIFT, false)
	await wait(0.3)


func wheel(up: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
	e.pressed = true
	Input.parse_input_event(e)
	await frames(2)


## A camera in the player's hands, without the shop.
func new_cam(model: String) -> FilmCam:
	var c := cameras.add_cam(model)
	main.player.pick_up(c)
	return c


## A rocket on the pad, ready to go, 5 bar.
func ready_rocket(chute: String) -> RocketNode:
	var r: RocketNode = main.rocket
	r.design = Rocketry.ready_made("Classic")
	r.design.chute = chute
	r.restyle()
	return r


## Opens the parachute at the top, as the logger in the nose would.
func fly(r: RocketNode) -> void:
	await until(func(): return not r.flying or r.sim.velocity().y < -1.0, 20)
	if r.flying and r.design.chute:
		r.sim.deploy()
	await until(func(): return not r.flying, 60)


# ---- the parts

func onboard() -> void:
	bank.money = 100.0
	bank.put_in_basket("cam_action")
	check(bank.order(), "an action camera costs %s, a new garage can buy it" % Bank.dollars(Goods.price("cam_action")))
	bank.orders[0].left = 0.1
	await until(func(): return main.parcels.size() == 1, 3)
	var box: Parcel = main.parcels[0]
	main.player.global_position = box.global_position + Vector3(0, 0, 1.4)
	face(box.global_position)
	await wait(0.3)
	await tap(KEY_F)
	var c: FilmCam = main.player.held as FilmCam
	await need(c != null and c.model == "cam_action", "F at the parcel puts it into your hands")
	check(main._toast.text.contains("F records"), "and says what to do: " + main._toast.text)
	await wait(0.3)
	await shot("cam_1_hand")

	# Onto the rocket in the garage, looking down along it.
	var r := ready_rocket("chute_bag")
	r.put_down(Vector3(0.3, 0.02, 3.8), 0.0)
	var bare: Dictionary = r.check(5.0)
	main.player.global_position = Vector3(0.3, 0.02, 5.0)
	face(r.to_global(Vector3(0, 0.27, 0)))
	await wait(0.4)
	check(main._prompt.text.contains("strap it to the rocket"), "the prompt says: " + main._prompt.text)
	await tap(KEY_E)
	await need(c.host == r and main.player.held == null, "E straps it to the rocket")
	check((-c._lens.global_basis.z).dot(-r.global_basis.y) > 0.95, "it looks down along the rocket")
	check(c.global_position.distance_to(r.to_global(Vector3(0, 0.27, 0))) < 0.09, "and sits on its side")
	var full: Dictionary = r.check(5.0)
	check(absf(full.mass - bare.mass - c.mass) < 0.001 and full.height < bare.height - 1.0, "the forecast knows it: %.0f g more, %.1f m instead of %.1f m" % [(full.mass - bare.mass) * 1000.0, full.height, bare.height])
	check(full.stability > 1.0, "it is still stable (%.2f)" % full.stability)
	await wait(0.4)
	await shot("cam_2_strapped")

	# Out to the pad with it, on foot.
	face(r.to_global(Vector3(0, 0.12, 0)))
	await wait(0.2)
	await tap(KEY_E)
	check(main.player.held == r, "the rocket can still be picked up")
	await walk_to(World.PAD_AT, 1.4)
	check(c.global_position.distance_to(r.global_position) < 0.4, "the camera comes along")
	face(World.PAD_AT + Vector3(0, 0.1, 0))
	await wait(0.3)
	await tap(KEY_E)
	await need(r.on_pad, "the rocket stands on the pad")
	main.player.global_position = World.PAD_AT + ((c.global_position - World.PAD_AT) * Vector3(1, 0, 1)).normalized() * 1.2 + Vector3(0, 0.02, 0)
	face(c.global_position)
	await wait(0.3)
	await need(main.player.target == c, "you can point at the camera on the rocket")
	check(main._prompt.text.contains("record") and main._prompt.text.contains("take it off"), "the prompt says: " + main._prompt.text)
	await shot("cam_3_pad")
	await tap(KEY_F)
	check(c.eye.recording, "F starts it")
	for i in 25:
		main.pump()
	main.player.global_position = World.LAUNCHER_AT + Vector3(-0.2, 0.02, -1.2)
	face(World.PAD_AT + Vector3(0, 3, 0))
	await wait(1.0)
	main.launch()
	await need(r.flying, "launched")
	await fly(r)
	var f: Dictionary = r.last_flight
	check(f.height > 25.0, "it flew %.1f m high with the camera and landed at %.1f m/s" % [f.height, f.speed])
	await wait(1.0)
	check(not c.broken and c.eye.recording, "the camera is still running")
	check(c.global_position.distance_to(r.global_position) < 0.6, "and still on the rocket")
	var out: Vector3 = (c.global_position - r.to_global(Vector3(0, 0.2, 0))) * Vector3(1, 0, 1)
	main.player.global_position = Vector3(c.global_position.x, 0.05, c.global_position.z) + out.normalized() * 0.9
	face(c.global_position)
	await wait(0.4)
	await shot("cam_4_found")
	if main.player.target == c:
		await tap(KEY_F)
	else:  # it lies under the rocket: a player would pick the rocket up first
		print("  it lies under the rocket")
		c.stop()
	check(c.films.size() == 1, "F stops it, one film is on its card")
	var film := Film.find(c.films[0])
	check(absf(film.top_height() - f.height) < 2.0, "the film says %.1f m up, the flight was %.1f m" % [film.top_height(), f.height])
	check(film.spans.has("onboard") and film.spans.has("parachute"), "it knows when it was in the air: %s" % [film.spans])

	# Home, next to the laptop.
	check(bank.videos.is_empty(), "nothing is on the laptop yet")
	main.player.pick_up(r)
	r.global_position = main.laptop.global_position
	main.player.global_position = main.laptop.global_position * Vector3(1, 0, 1) + Vector3(0.3, 0.02, 1.0)
	face(Vector3(main.laptop.global_position.x + 0.45, World.BENCH_TOP, main.laptop.global_position.z + 0.1))
	await wait(0.4)
	await tap(KEY_E)
	check(await until(func(): return c.plugged == main.laptop, 2), "put down beside the laptop, its cable goes in")
	await shot("cam_5_cable")
	check(await until(func(): return bank.videos.size() == 1, 20), "and the film comes across")
	await need(bank.videos.size() == 1, "one video: " + main._toast.text)
	var v: Dictionary = bank.videos[0]
	check(v.subject == "onboard" and absf(v.high - f.height) < 2.0, "\"%s\", %.0f s, %.1f m up" % [v.title, v.seconds, v.high])
	check(c.films.is_empty() and is_equal_approx(c.room(), 300.0), "the card is empty again")
	if DisplayServer.get_name() != "headless":
		check(film.pictures() > v.seconds * 8.0, "%d pictures, %.1f MB for %.0f s" % [film.pictures(), film.bytes() / 1e6, film.seconds])
		await contact_sheet(film, "cam_6_film")

	# Look at it.
	var l: Laptop = main.laptop
	main.open_laptop(l)
	l.desk.show_app("Camera")
	await wait(0.5)
	await desk_click(l.desk.camera._list.find_children("*", "Button", true, false)[0], l)
	check(l.desk.camera._play.visible and l.desk.camera._view.playing, "a click on it plays it")
	l.desk.camera._view.seek(film.top_at())
	await wait(0.4)
	check(l.desk.camera._view._time.text.contains("m up"), "with height and speed: " + l.desk.camera._view._time.text)
	await shot("cam_7_play")
	l.desk.browser.go("http://tinkertube/")
	l.desk.show_app("Browser")
	await frames(4)
	var tube: PageTube = l.desk.browser._sites["tinkertube"]
	var before := bank.money
	await desk_click(tube._upload, l)
	await until(func(): return v.earned > 0.0, 40)
	var got := bank.money - before
	var parts: Dictionary = bank.missing(Builds.plan("Rocket logger, parachute and GPS")[0])
	bank.want(parts)
	check(got > bank.basket_total(), "it earns %s, and the next build, a logger with parachute and GPS, needs parts for %s: %s" % [Bank.dollars(got), Bank.dollars(bank.basket_total()), parts])
	check(got < 60.0, "but not a fortune: %s" % [v.why])
	bank.basket.clear()
	await wait(0.3)
	await shot("cam_8_online")
	await desk_click(tube._grid.find_children("*", "Button", true, false)[0], l)
	check(tube._page.visible and tube._view.playing, "it has a page of its own")
	tube._view.seek(film.top_at())
	await wait(0.4)
	await shot("cam_9_page")
	await tap(KEY_ESCAPE)


## Pictures of a film side by side, to look at.
func contact_sheet(f: Film, name_: String) -> void:
	await until(f.ready, 5)
	var spans: Array = f.spans.get("onboard", [[0.0, f.seconds]])
	var from: float = maxf(spans[0][0] - 0.6, 0.0)
	var to: float = minf(spans[-1][1] + 0.6, f.seconds)
	var first := f.picture(0)
	var sheet := Image.create_empty(first.get_width() * 4, first.get_height() * 4, false, first.get_format())
	for i in 16:
		var img := f.picture(f.number(lerpf(from, to, pow(i / 15.0, 1.6))))
		sheet.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i(i % 4, i / 4) * img.get_size())
	sheet.save_png("res://../build/shots/%s.png" % name_)


func crash() -> void:
	bank.money = 50.0
	var r := ready_rocket("")
	r.put_down(World.PAD_AT, 0.0)
	var phone := cameras.add_cam("cam_phone")
	phone.strap(r, r.to_global(Vector3(0.055, 0.2, 0)), Vector3.RIGHT, Vector3.FORWARD)
	var thumb := cameras.add_cam("cam_action")
	thumb.strap(r, r.to_global(Vector3(-0.055, 0.25, 0)), Vector3.LEFT, Vector3.FORWARD)
	phone.record()
	thumb.record()
	r.design.pressure = 6.0
	main.player.global_position = World.LAUNCHER_AT + Vector3(-0.2, 0.02, -1.2)
	face(World.PAD_AT + Vector3(0, 3, 0))
	await wait(0.6)
	main.launch()
	await need(r.flying, "launched with two cameras and no parachute")
	check(not phone.can_carry(), "nobody takes a camera off a rocket in the air")
	await fly(r)
	await wait(0.3)
	var hard: float = FilmCam.blow(r.last_flight.speed)
	print("  %.1f m up, hit the ground at %.1f m/s: %d g" % [r.last_flight.height, r.last_flight.speed, hard])
	check(phone.broken == (hard > 150.0), "the phone %s" % ("broke" if phone.broken else "got away with it"))
	check(not thumb.broken, "the action camera didn't")
	if not phone.broken:
		phone.shake(500.0)
	check(phone.films.size() == 1 and not phone.eye.recording, "the phone's film up to there is on its card")
	var film := Film.find(phone.films[0])
	check(film.spans.has("crash") and film.spans.has("onboard"), "with the crash at its end: %s" % [film.spans.keys()])
	check(phone.use_hint().contains("new lens"), "F now says: " + phone.use_hint())
	thumb.stop()
	phone.pick_up()
	phone.put_down(Vector3(-0.3, World.BENCH_TOP + 0.002, -2.4), 0.0)
	check(await until(func(): return bank.videos.size() == 1, 15), "a broken phone still hands over its film")
	check(bank.videos[0].subject == "onboard", "\"%s\"" % bank.videos[0].title)
	phone.use(main)
	check(not phone.broken and is_equal_approx(bank.money, 44.0), "a new lens costs $6.00")
	# Thrown at the garage wall by hand, nothing happens; off a roof it does.
	phone.pick_up()
	phone.global_position = Vector3(8.0, 1.6, 9.0)
	phone.let_go(Vector3(0, 0, 4.0))
	await wait(1.6)
	check(not phone.broken, "dropping it in the grass does no harm")
	phone.pick_up()
	phone.global_position = Vector3(8.0, 40.0, 9.0)
	phone.let_go(Vector3.ZERO)
	await until(func(): return phone.global_position.y < 0.2, 6)
	await wait(0.3)
	check(phone.broken, "falling 40 m does")

	# On the lower of two stages, and on the upper one.
	r.design = Rocketry.ready_made("Two stages")
	r.restyle()
	r.put_down(World.PAD_AT, 0.0)
	var low := thumb
	low.pick_up()
	low.strap(r, r.to_global(Vector3(-0.055, 0.2, 0)), Vector3.LEFT, Vector3.FORWARD)
	var high := cameras.add_cam("cam_action")
	high.strap(r, r.to_global(Vector3(-0.033, 0.45, 0)), Vector3.LEFT, Vector3.FORWARD)
	r.design.pressure = 5.0
	low.record()
	high.record()
	await wait(0.3)
	main.launch()
	check(await until(func(): return low.host is SpentStage, 5), "the camera on the lower stage falls with it")
	check(high.host == r and high._hit.y < 0.2, "the one on the upper stage goes on")
	await fly(r)
	await until(func(): return low.host.sim == null, 20)
	await wait(0.5)
	check(low.global_position.distance_to(low.host.global_position) < 0.5, "it lies where the stage lies")
	low.stop()
	high.stop()
	var a := Film.find(low.films[-1])
	var b := Film.find(high.films[-1])
	check(a.spans.has("stages") and b.spans.has("stages") and b.top_height() > a.top_height() + 3.0, "both films show it: %.0f m and %.0f m" % [a.top_height(), b.top_height()])


func hands() -> void:
	var table: Furniture = main.add_furniture("table_fold")
	table.put_down(Vector3(0, 0, 8.0), 0.0)
	var c := new_cam("cam_action")
	main.player.global_position = Vector3(0, 0.02, 9.3)
	face(Vector3(0.1, 0.74, 8.0))
	await wait(0.4)
	check(main._prompt.text.contains("put down"), "on a table: " + main._prompt.text)
	await tap(KEY_E)
	check(not c.fixed and absf(c.global_position.y - 0.74) < 0.02, "it stands on the table")
	check((-c._lens.global_basis.z).dot(Vector3.FORWARD) > 0.95, "and looks away from you")
	face(c.global_position + Vector3(0, 0.01, 0))
	await wait(0.3)
	await need(main.player.target == c, "looking at it")
	check(c.eye.watched, "its little screen is on")
	await wheel(true)
	await wheel(true)
	check((-c._lens.global_basis.z).y > 0.2, "the wheel tilts it up")
	await tap(KEY_R)
	check((-c._lens.global_basis.z).dot(Vector3.FORWARD) < 0.8, "R turns it")
	await shot("cam_hands_1_table")
	# The table takes it along.
	main.player.pick_up(table)
	await wait(0.2)
	table.goal = Transform3D(Basis(), Vector3(3, 0, 9))
	table.put_down(Vector3(3, 0, 9), 0.0)
	main.player.held = null
	await wait(0.2)
	check(absf(c.global_position.x - 3.1) < 0.4, "moving the table moves the camera (%s)" % c.global_position.snappedf(0.01))

	# On a board, which it follows into the player's hands and onto the ground.
	var b: ProtoBoard = main.boards[0]
	b.put_down(Vector3(0, 0.02, 12.0), 0.0)
	main.player.pick_up(c)
	main.player.global_position = Vector3(0, 0.02, 13.2)
	face(b.global_position + Vector3(0, 0.0, 0.01))
	await wait(0.4)
	await need(main.player.target == b, "looking at a board in the grass")
	await tap(KEY_E)
	check(c.host == b and c.global_basis.y.y > 0.95, "E straps it onto the board, upright")
	check((-c._lens.global_basis.z).dot(Vector3.FORWARD) > 0.95, "looking away from you")
	await tap(KEY_R)
	main.player.pick_up(b)
	await wait(0.5)
	check(c.global_position.distance_to(b.global_position) < 0.1 and c.collision_layer == 0, "it comes along in your hands, out of the way")
	main.player.put_down(Vector3(1.0, 0.02, 12.5))
	await wait(0.2)
	check(c.global_position.distance_to(b.global_position) < 0.1 and c.collision_layer == 2, "and back down")
	var weighed := b.payload_mass()
	main.rocket.design = Rocketry.ready_made("Classic")
	main.rocket.load_board(b)
	await wait(0.2)
	var loads: Array = main.rocket.loads()
	check(loads.size() == 1 and absf(loads[0].mass - 0.027) < 0.001 and loads[0].y > 0.3, "in the nose it still counts: %s, board %.0f g" % [loads, weighed * 1000.0])
	main.rocket.take_board(main)
	b.put_down(Vector3(1.0, 0.02, 12.5), 0.0)
	await wait(0.2)
	# When the thing goes, the camera stays.
	main.boards.erase(b)
	b.sim.close()
	b.queue_free()
	await wait(0.8)
	check(is_instance_valid(c) and not c.fixed and c.global_position.y < 0.1, "when the board is gone the camera drops into the grass (%s)" % c.global_position)

	# On a wall.
	main.player.pick_up(c)
	main.player.global_position = Vector3(2.4, 0.02, 5.0)
	face(Vector3(2.4, 1.5, 3.3))
	await wait(0.4)
	check(main._prompt.text.contains("strap it to the wall"), "at the garage's front: " + main._prompt.text)
	await tap(KEY_E)
	check(c.host == main.world and (-c._lens.global_basis.z).z > 0.9, "it sticks to the wall and looks out over the field")
	await tap(KEY_F)
	await wait(1.0)
	check(c.eye.recording and c.eye.seconds > 0.5, "and records there")
	await tap(KEY_F)
	await tap(KEY_R)
	check((-c._lens.global_basis.z).y > 0.9, "R makes it look up along the wall")

	# Filming oneself, by hand.
	main.player.pick_up(c)
	main.player.global_position = Vector3(0, 0.02, 9.3)
	await tap(KEY_R)
	await wait(0.4)
	await tap(KEY_F)
	check(c.eye.recording, "F records in the hand as well")
	await wait(3.6)
	await tap(KEY_F)
	check(c.films.size() == 1 and Film.find(c.films[0]).spans.has("me"), "R turns it round: %s" % [Film.find(c.films[0]).spans.keys()])
	await tap(KEY_F)
	await wait(0.6)
	await tap(KEY_F)
	check(c.films.size() == 1, "a film of half a second isn't kept")

	# The stick stands by itself, and isn't for strapping.
	var s := cameras.add_cam("cam_stick")
	main.player.held = null
	c.put_down(Vector3(-2, 0.0, 9), 0.0)
	main.player.pick_up(s)
	main.player.global_position = Vector3(0, 0.02, 18.5)
	face(World.PAD_AT + Vector3(-0.5, 0.0, -2.0))
	await wait(0.4)
	await tap(KEY_E)
	check(absf(s._lens.global_position.y - 1.295) < 0.03, "the webcam on a stick films from %.2f m" % s._lens.global_position.y)
	s.record()
	s.battery = 0.0003
	await wait(1.2)
	check(not s.eye.recording and main._toast.text.contains("battery"), "a flat battery ends it: " + main._toast.text)
	s.use(main)
	check(not s.eye.recording, "and then it doesn't start: " + main._toast.text)
	await shot("cam_hands_2_stick")


func keep() -> void:
	var r := ready_rocket("chute_bag")
	r.put_down(Vector3(1.2, 0.02, 6.0), 0.4)
	var a := cameras.add_cam("cam_action")
	a.strap(r, r.to_global(Vector3(0.055, 0.25, 0)), r.global_basis.x, Vector3.FORWARD)
	a.turn()
	a.nod(1.0)
	var p := cameras.add_cam("cam_phone")
	p.put_down(Vector3(-1.0, 0.0, 8.0), 0.7)
	p.nod(1.0)
	p.battery = 0.4
	p.broken = true
	var film := make_film(8.0, 200)
	p.films.append(film.id)
	var stray := make_film(5.0, 200)
	var s := cameras.add_cam("cam_stick")
	main.player.pick_up(s)
	a.record()
	await wait(1.0)
	main.save()
	var again: Node = await load_again()
	var c := Cameras.of(again)
	check(c.cams.size() == 3, "three cameras come back")
	check(c.cams[0].host == again.rocket and c.cams[0].global_transform.is_equal_approx(a.global_transform), "one on the rocket, just as it sat")
	check(c.cams[0].films.size() == 1 and Film.find(c.cams[0].films[0]).seconds > 0.8, "with what it had recorded when the game was saved")
	check(c.cams[1].broken and absf(c.cams[1].battery - 0.4) < 0.01 and c.cams[1].films == [film.id] and c.cams[1].global_transform.is_equal_approx(p.global_transform), "one in the grass, broken, with its film")
	check(again.player.held == c.cams[2], "and one in your hands")
	check(FileAccess.file_exists(Film.log_file(film.id)) and not FileAccess.file_exists(Film.log_file(stray.id)), "films that nobody has are deleted")
	var late := Film.make()
	var big := PackedByteArray()
	big.resize(1280 * 720 * 4)
	for i in 6:
		late.add_picture(big, Vector2i(1280, 720), i * 0.1)
	late.finish(0.6)
	Film.settle()  # as when the game closes in the middle of it: without this it hangs
	check(Film._busy.is_empty() and late._tasks.is_empty(), "closing the game waits for pictures that are still being packed")
	await frames(3)
	check(late.ready() and late.pictures() == 6, "and they are all in the film")
	Film.throw_away(late.id)
	await gone(again)
	a.stop()

	# Films don't fill the disk.
	bank.videos.clear()
	var ids := []
	for i in 5:
		var f := make_film(10.0, 1000)
		ids.append(f.id)
		Channel.add_video(bank, f, 1.0)
	bank.videos[1].earned = 2.0
	bank.videos[3].earned = 2.0
	Film._full = Film.on_disk() - int(Film.find(ids[0]).bytes() * 1.5)
	cameras.tidy()
	var left := ids.map(func(id): return Film.find(id).pictures() > 0)
	check(left == [true, false, true, false, true], "when the disk is full, films that are online go first: %s" % [left])
	Film._full = Film.on_disk() - 1
	cameras.tidy()
	left = ids.map(func(id): return Film.find(id).pictures() > 0)
	check(left == [false, false, true, false, true], "then the oldest: %s" % [left])
	check(main._toast.text.contains("disk"), "and you are told: " + main._toast.text)
	check(bank.worth(bank.videos[0]) > 0.0, "it can still be uploaded, for %s" % Bank.dollars(bank.worth(bank.videos[0])))
	Film._full = Film.MOST_BYTES

	# A garage from before there were cameras, with videos in it.
	main.save()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file()))
	d.erase("addons")
	d.held = ""
	d.bank.videos = [{"id": "1700000000-0", "title": "Hello from my garage", "subject": "me", "seconds": 12.0, "seen": {"me": 0.4, "board": 0.3}, "lens": 1.0, "earned": 1.13, "views": 380},
		{"id": "1700000001-1", "title": "Water rocket launch", "subject": "launch", "seconds": 31.0, "seen": {"launch": 3.0}, "lens": 1.0, "earned": 0.0, "views": 0}]
	var file := FileAccess.open(Paths.save_file(), FileAccess.WRITE)
	file.store_string(JSON.stringify(d))
	file.close()
	again = await load_again()
	check(Cameras.of(again).cams.is_empty() and again.bank.videos.size() == 2, "an old garage loads with its videos")
	var l: Laptop = again.laptop
	again.open_laptop(l)
	l.desk.show_app("Camera")
	await frames(4)
	l.desk.camera.watch(again.bank.videos[1])
	await frames(4)
	check(l.desk.camera._view._none.text != "", "they can't be played: " + l.desk.camera._view._none.text.strip_edges())
	var worth: float = again.bank.worth(again.bank.videos[1])
	check(worth > 4.0 and worth < 7.0, "but the one that waits can still be uploaded, for %s" % Bank.dollars(worth))
	again.close_laptop()
	await gone(again)


## A rocket flight with a long wait before and after it.
func flight_film(high := 40.0) -> Dictionary:
	return Channel.add_video(bank, make_film(60.0, 200, {"onboard": [[25.0, 36.0]], "parachute": [[29.0, 36.0]], "me": [[1.0, 6.0]]}, high), 1.6)


func cut() -> void:
	var l: Laptop = main.laptop
	var v := flight_film()
	var other := Channel.add_video(bank, make_film(10.0, 200, {"lights": [[2.0, 9.0]]}), 1.6)
	check(v.title == "On board a rocket" and v.high > 39.0, "\"%s\", %.0f m up" % [v.title, v.high])
	main.open_laptop(l)
	l.desk.show_app("Camera")
	await wait(0.4)
	var app: AppCamera = l.desk.camera
	await desk_click(app._list.find_children("*", "Button", true, false)[1], l)
	check(app._view.video == v and app._tools.is_visible_in_tree(), "a video that isn't online yet comes with tools")
	var whole: float = bank.worth(v)
	check(app._worth.text.contains(Bank.dollars(whole)), app._worth.text)
	await shot("cut_1_whole")
	# By hand: cut before the flight, and take the first piece out.
	var strip: FilmStrip = app._view.strip
	var on := (strip.get_global_rect().position + Vector2(strip.place(20.0), 20.0)) / Vector2(Laptop.DESK)
	await click_at(l.cam.unproject_position(l._glass.to_global(Vector3((on.x - 0.5) * l._screen.x, (0.5 - on.y) * l._screen.y, 0))))
	check(absf(app._view.at - 20.0) < 1.0, "a click on the strip goes there: %.1f s" % app._view.at)
	await desk_click(button(app, "Cut here"), l)
	check(Channel.pieces(v).size() == 2, "Cut here makes two pieces")
	app._view.seek(5.0)
	await frames(2)
	await shot("cut_2_pieces")
	await desk_click(button(app, "Remove this piece"), l)
	check(Channel.pieces(v).size() == 1 and absf(v.seconds - 40.0) < 1.5, "Remove takes the first one out: %.1f s are left" % v.seconds)
	check(not v.seen.has("me") and v.seen.has("onboard"), "and what was only in there is gone: %s" % [v.seen.keys()])
	check(app._drop.disabled, "the last piece stays")
	# The easy way.
	await desk_click(button(app, "Start over"), l)
	check(not v.has("pieces") and absf(v.seconds - 60.0) < 0.2 and v.seen.has("me"), "Start over brings everything back")
	await desk_click(button(app, "Keep the best part"), l)
	check(v.seconds > 10.0 and v.seconds < 15.0 and v.seen.has("onboard"), "Keep the best part leaves %.1f s of flight" % v.seconds)
	check(bank.worth(v) > whole * 1.1, "which earns more: %s instead of %s" % [Bank.dollars(bank.worth(v)), Bank.dollars(whole)])
	# Another one at the end.
	check(app._others().size() == 1, "one more video could go on its end")
	app._offer()
	app._more.get_popup().id_pressed.emit(0)
	await frames(3)
	check(bank.videos.size() == 1 and v.seen.has("lights") and Channel.pieces(v).size() == 2, "added: %.1f s, %s" % [v.seconds, v.seen.keys()])
	app._view.seek(v.seconds - 10.5)
	if not app._view.playing:
		await desk_click(app._view._go, l)
	await wait(1.5)
	check(app._view.spot(app._view.at)[0] == other.id, "it plays on from one film into the other")
	await shot("cut_3_joined")
	# A title of one's own.
	await desk_click(app._name, l)
	app._name.select_all()
	await type_text("Up and away")
	await tap(KEY_ENTER)
	check(v.title == "Up and away", "it is called \"%s\"" % v.title)
	main.save()
	var again: Node = await load_again()
	var w: Dictionary = again.bank.videos[0]
	check(w.title == "Up and away" and Channel.pieces(w).size() == 2 and is_equal_approx(Channel.length(w), Channel.length(v)), "all of it is saved")
	check(FileAccess.file_exists(Film.log_file(other.id)), "with the film that was added")
	Channel.start_over(again.bank, w)
	check(again.bank.videos.size() == 2 and w.title == "Up and away" and absf(w.seconds - 60.0) < 0.2, "starting over gives both videos back")
	await gone(again)
	await desk_click(button(app, "Back to the webcam"), l)
	check(app._live.visible, "and back to the webcam")


func upload() -> void:
	var l: Laptop = main.laptop
	var a := flight_film()
	Channel.keep_best(bank, a)
	var b := Channel.add_video(bank, make_film(20.0), 1.0)
	main.open_laptop(l)
	l.desk.browser.go("http://tinkertube/")
	l.desk.show_app("Browser")
	await wait(0.5)
	var tube: PageTube = l.desk.browser._sites["tinkertube"]
	var up: Uploads = cameras.uploads
	var before := bank.money
	await desk_click(tube._upload, l)
	await wait(1.0)
	check(up.now() == a and a.sent > 0.05 and up.rate == 0.6 and bank.money == before, "on its way: " + tube._said.text)
	check(not Channel.editable(a) and Channel.editable(b) == false, "what is on its way can't be cut any more")
	await shot("upload_1")
	# The router goes off, and on again.
	var router: NetGear = main.network.find_gear(Network.HOME)
	router.on = false
	await wait(2.0)
	var stands: float = a.sent
	await wait(0.7)
	check(is_equal_approx(a.sent, stands) and stands < 1.0, "without internet it waits at %d %%" % roundi(stands * 100.0))
	main.save()
	router.on = true
	await until(func(): return a.earned > 0.0, 20)
	check(a.earned > 0.0 and bank.money > before, "then it goes on by itself: " + tube._said.text)
	await tap(KEY_ESCAPE)
	await until(func(): return b.earned > 0.0, 20)
	check(b.earned > 0.0 and up.now().is_empty(), "the second one follows while the player walks about: " + main._toast.text)
	# Saved halfway.
	var again: Node = await load_again()
	var w: Dictionary = again.bank.videos[0]
	check(w.has("sent") and w.earned == 0.0 and w.sent >= stands - 0.01, "a garage saved in between is still at it")
	again.network.find_gear(Network.HOME).on = true
	await until(func(): return w.earned > 0.0, 25)
	check(w.earned > 0.0, "and gets there")
	await gone(again)
	# Weak Wi-Fi: out in the field.
	var c := Channel.add_video(bank, make_film(30.0), 1.0)
	l.put_down(Vector3(14, 0.02, 60), 0.0)
	await wait(2.0)
	up.send(l)
	await wait(1.0)
	check(up.rate > 0.0 and up.rate < 0.6, "far from the router it is slower: %.2f MB/s at %d dBm" % [up.rate, l.wifi.on.get("rssi", -999)])
	check(up.now() == c, "but it moves")


func income() -> void:
	var first := flight_film()
	var says := func(v): return ", ".join(Channel.appraise(bank, v).map(func(l): return "%s %s" % [l[0], Bank.dollars(l[1])]))
	print("  first flight: ", says.call(first))
	var one := bank.worth(first)
	check(one > 22.0 and one < 45.0, "a first flight brings %s" % Bank.dollars(one))
	bank.publish(first)
	var same := flight_film()
	print("  the same again: ", says.call(same))
	check(bank.worth(same) < one * 0.75, "the same again %s" % Bank.dollars(bank.worth(same)))
	var higher := flight_film(80.0)
	check(bank.worth(higher) > bank.worth(same) + 3.0 and says.call(higher).contains("highest so far"), "twice as high %s" % Bank.dollars(bank.worth(higher)))
	for i in 9:
		var v := flight_film()
		bank.publish(v)
	var tired := flight_film()
	check(bank.worth(tired) < one * 0.4 and bank.worth(tired) > 3.0, "after ten of them %s" % Bank.dollars(bank.worth(tired)))
	Channel.keep_best(bank, tired)
	var new := Channel.add_video(bank, make_film(20.0, 200, {"crash": [[10.0, 10.0]], "onboard": [[2.0, 10.0]]}, 30.0), 1.6)
	check(bank.worth(new) > bank.worth(tired) + 4.0, "something nobody has seen yet helps: a crash, %s" % Bank.dollars(bank.worth(new)))
	var dull := Channel.add_video(bank, make_film(290.0, 200, {}), 1.0)
	check(bank.worth(dull) < 1.5, "five minutes of nothing: %s" % Bank.dollars(bank.worth(dull)))
	var simple := Channel.add_video(bank, make_film(60.0, 200, {"launch": [[20.0, 24.0]], "parachute": [[23.0, 24.0]], "me": [[1.0, 5.0]]}), 1.0)
	check(bank.worth(simple) > 4.0, "a launch filmed with the old laptop, just as before: %s" % Bank.dollars(bank.worth(simple)))
	for w in Channel.POINTS:
		check(Channel.WORDS.has(w) and Channel.LIKES.has(w) and Channel.TITLES.has(w), "%s has a title, a colour and something to say" % w)
	check(Channel.comments(first) == Channel.comments(first) and Channel.comments(first).size() >= 3, "people write: %s" % [Channel.comments(first)])

	# Sponsors.
	for who in Sponsors.LIST:
		var s: Dictionary = Sponsors.LIST[who]
		check(s.gift.keys().all(func(g): return Goods.known(g) and Goods.price(g) > 0.0) and Channel.POINTS.has(s.likes) and Channel.POINTS.has(s.wants), "%s would send %s" % [who, Sponsors.gift(who)])
	bank.videos = []
	var deals: Sponsors = cameras.sponsors
	check(deals.asking() == "", "nobody writes to an empty channel")
	var l: Laptop = main.laptop
	main.open_laptop(l)
	l.desk.browser.go("http://tinkertube/")
	l.desk.show_app("Browser")
	await wait(0.4)
	var tube: PageTube = l.desk.browser._sites["tinkertube"]
	var f := flight_film()
	cameras.uploads.send(l)
	await until(func(): return f.earned > 0.0, 30)
	await wait(0.3)
	check(deals.asking() == "Altimo Sensors", "after a flight somebody writes: " + main._toast.text)
	await shot("sponsor_1_letter")
	var had := bank.count("bmp280")
	await desk_click(button(tube, "Yes, please"), l)
	check(deals.waiting() == ["Altimo Sensors"] and bank.orders.size() == 1, "yes, please: " + tube._said.text)
	await shot("sponsor_2_yes")
	bank.orders[0].left = 0.1
	await until(func(): return main.parcels.size() == 1, 3)
	main.open_parcel(main.parcels[0])
	check(bank.count("bmp280") == had + 1, "a parcel with the parts stands at the door")
	var g := flight_film()
	cameras.uploads.send(l)
	await until(func(): return g.earned > 0.0, 30)
	await wait(0.2)
	check(g.why[-1][0] == "from Altimo Sensors" and deals.deals["Altimo Sensors"] == "done", "the next flight pays more: %s" % [g.why[-1]])
	check(deals.asking() == "Featherfall Parachutes", "and somebody else writes: " + deals.asking())
	await desk_click(button(tube, "No, thank you"), l)
	check(deals.asking() == "" and bank.orders.is_empty(), "one can say no")
	main.save()
	var again: Node = await load_again()
	check(Cameras.of(again).sponsors.deals == deals.deals, "what was agreed is saved: %s" % deals.deals)
	await gone(again)


## Off-screen a frame never takes less than 30 ms, whatever is drawn. So this shows whether recording makes
## some frames longer than the rest, and what one picture costs.
## The example live_camera on the XIAO Sense, seen in the laptop's Browser.
func board() -> void:
	var b: ProtoBoard = main.add_board("half")
	Builds.lay(b, "Live camera")
	b.put_down(Vector3(-1.45, World.BENCH_TOP + 0.003, -2.35), -PI / 2)  # its camera looks into the garage
	var chip: int = b.chips()[0].id
	b.plug(chip, main.laptop)
	b.sim.set_usb(chip, true)
	b.logs[chip] = ""
	var seen: BoardCams = cameras.on_boards
	await wait(0.5)
	check(seen.eyes.is_empty(), "without a sketch nothing is drawn")
	b.sim.flash(chip, ProjectSettings.globalize_path("res://../build/examples/live_camera"), "live_camera", Paths.boot_app0())
	await need(await until(func(): return b.logs[chip].contains("Open http://"), 40 if DisplayServer.get_name() == "headless" else 150), "the sketch has started: " + b.logs[chip].right(200))
	check(not b.logs[chip].contains("No camera"), "and found its camera")
	await need(await until(func(): return seen.eyes.has(chip), 5), "it takes pictures")
	var eye: BoardEye = seen.eyes[chip]
	check(Array(eye.wish) == [320, 240, 1, 0, 0], "as its driver has set them up: %s" % eye.wish)
	var ip: String = b.looks[chip].ip
	var l: Laptop = main.laptop
	main.player.global_position = Vector3(-1.1, 0.02, -0.6)
	main.player.rotation.y = 0.0
	main.open_laptop(l)
	l.desk.show_app("Browser")
	var web: AppBrowser = l.desk.browser
	web.go("http://%s/" % ip)
	var pics: PagePictures = web._pictures
	var first := func(): return pics.all.values()[0] if pics.all else null
	check(await until(func(): return first.call() and first.call().count > 5, 20), "its page shows them live: \"%s\"" % web._page.get_parsed_text().left(60).c_escape())
	await need(first.call() != null, "a picture is on the page")
	var p: PagePictures.Picture = first.call()
	check(p.stream and Vector2i(p.texture.get_size()) == Vector2i(320, 240), "a stream, %s" % p.texture.get_size())
	check(web._live.visible and web._live_text.text == "Live", "the Browser says that it is live")
	var n := p.count
	await wait(3.0)
	var rate := (p.count - n) / 3.0
	check(rate > 2.0, "%.1f pictures a second arrive, %.1f kB each" % [rate, eye.last.size() / 1024.0])
	var sent := Image.new()
	check(sent.load_jpg_from_buffer(eye.last) == OK and sent.get_size() == Vector2i(320, 240) and eye.last.size() < 320 * 240 / 5, "small enough for the driver's memory")
	await wait(0.5)
	await shot("board_1_page")
	# Up at the ceiling, with the slider next to the board.
	var lens := b._bit(chip, "lens")
	check(absf(-lens.global_basis.z.normalized().y - sin(BoardCams.TILT * PI / 2)) < 0.02, "it looks a little up")
	b.set_input(chip, 1.0)
	await wait(0.6)
	check(-lens.global_basis.z.normalized().y > 0.99, "the slider tilts it straight up")
	await shot("board_3_up")
	b.set_input(chip, 0.1)
	# The picture alone, without a page.
	web.go("http://%s/camera" % ip)
	check(await until(func(): return first.call() and first.call().count > 2, 20), "its address alone shows the picture too")
	# Nobody looks: the line is closed.
	l.desk.show_app("Camera")
	await wait(0.5)
	check(first.call().line == null, "with the page out of sight nothing is sent")
	l.desk.show_app("Browser")
	n = first.call().count
	check(await until(func(): return first.call().count > n + 2, 15), "and it goes on when one looks again")
	await tap(KEY_ESCAPE)
	await wait(0.3)
	main.player.global_position = b.global_position * Vector3(1, 0, 1) + Vector3(0.2, 0.02, 0.75)
	face(b.global_position)
	await wait(0.3)
	await shot("board_4_part")
	main.open_bench(b)
	var ed: BoardEditor = main._editor
	ed._pick_tool("select")
	ed.click(b.hole_pos(b.find(chip).c + 3, b.find(chip).y + 3))
	await wait(0.5)
	check(ed.selected == chip, "the board with the camera is picked at the bench")
	var sliders := ed._inspect.find_children("*", "HSlider", true, false)
	check(sliders.size() == 1 and is_equal_approx(sliders[0].value, 0.1), "with a slider for the tilt")
	sliders[0].value = 1.5
	await wait(0.3)
	check(-lens.global_basis.z.normalized().dot(b.global_basis.x) < -0.6 and lens.global_basis.y.y > 0.6, "which goes on to look back over the board, the right way up")
	await shot("board_5_bench")
	sliders[0].value = 0.1
	ed.close()
	main.save()
	b.set_input(part_of(b, "lipo"), 0.0)
	b.unplug(chip)
	check(await until(func(): return seen.eyes.is_empty(), 5), "without power it sees nothing")
	var again: Node = await load_again()
	var same: Array = again.boards.filter(func(o): return o.parts.any(func(d): return d.kind == "xiao_sense"))
	check(same.size() == 1 and absf(same[0].parts[0].input - 0.1) < 0.001, "the board and its tilt are saved")
	await gone(again)


## The camera board in the nose of a rocket, watched on the laptop while it flies.
func live() -> void:
	var b: ProtoBoard = main.boards[0]
	Builds.lay(b, "Live camera")
	for d in b.parts + b.wires:
		b.solder(d.id)
	var chip: int = b.chips()[0].id
	b.set_input(chip, 1.2)  # in the nose that is outwards and a little down
	b.plug(chip, main.laptop)
	b.sim.set_usb(chip, true)
	b.logs[chip] = ""
	await wait(0.5)
	b.sim.flash(chip, ProjectSettings.globalize_path("res://../build/examples/live_camera"), "live_camera", Paths.boot_app0())
	await b.flashed
	b.unplug(chip)
	var r := ready_rocket("chute_bag")
	main.player.pick_up(b)
	main.load_board(r)
	main._panel.close()
	check(r.board == b, "the camera board is in the nose")
	await need(await until(func(): return b.looks.get(chip, {}).get("ip", "") != "" and cameras.on_boards.eyes.has(chip), 40), "it runs on its battery")
	r.fill(0.6)
	r.restyle()
	r.put_down(World.PAD_AT, 0.0)
	for i in 25:
		main.pump()
	var l: Laptop = main.laptop
	l.desk.show_app("Browser")
	var web: AppBrowser = l.desk.browser
	main.open_laptop(l)
	await wait(1.0)
	var pics: PagePictures = web._pictures
	for i in 8:  # its web server starts a moment after it has its address
		web.go("http://%s/" % b.looks[chip].ip)
		if await until(func(): return not pics.all.is_empty(), 4):
			break
	var seen := await until(func(): return pics.all and pics.all.values()[0].count > 5, 20)
	await need(seen, "its page shows the pad" if seen else "its page shows the pad, but: " + web._page.get_parsed_text().left(200))
	var p: PagePictures.Picture = pics.all.values()[0]
	check(cameras.on_boards.eyes[chip]._cam.near > 0.04, "the lens looks out through a hole in the nose")
	var bay := Shape.new("bay")
	var wide := bay.faces()
	for i in wide.size():
		wide[i] *= Vector3(1.4, 1.4, 1.0)
	var printed := Prints.add({"name": "wide bay", "mesh": Prints.keep(wide)})
	var fat := r.design.merged({"bay_part": printed}, true)
	check(BoardEye.hole(fat) > BoardEye.hole(r.design) + 0.01, "in a printed bay that is wider it starts further out: %.0f mm, not %.0f" % [BoardEye.hole(fat) * 1000, BoardEye.hole(r.design) * 1000])
	Prints.made.erase(printed)
	await shot("live_1_pad")
	main.launch()
	await need(r.flying, "launched")
	var got := []
	var top := 0.0
	var shown := false
	while r.flying and r.sim.velocity().y > -2.0:
		top = maxf(top, r.global_position.y)
		got.append([r.global_position.y, p.count])
		if top > 15.0 and not shown:
			shown = true
			await shot("live_2_up")
		await wait(0.1)
	r.sim.deploy()
	var on_way: int = got[-1][1] - got[0][1]
	check(top > 25.0, "it flew %.0f m high" % top)
	check(on_way >= 3, "%d live pictures arrived on the way up: %s" % [on_way, range(0, got.size(), 5).map(func(i): return "%.0f m %d" % got[i])])
	await wait(1.5)
	await shot("live_3_down")
	await until(func(): return not r.flying, 60)
	r.put_down(Vector3(95, 0, 30), 0.0)
	var n := p.count
	check(await until(func(): return web._live_text.text.begins_with("No signal"), 15), "far out in the field the page says that nothing comes any more")
	await shot("live_4_far")
	await wait(15.0)  # long enough for the board to notice that its visitor is gone
	n = p.count
	r.put_down(World.PAD_AT, 0.0)
	check(await until(func(): return p.count > n + 5 and web._live_text.text == "Live", 25), "and carried back into reach it goes on by itself")
	await shot("live_5_back")


func part_of(b: ProtoBoard, kind: String) -> int:
	return b.parts.filter(func(d): return d.kind == kind)[0].id


func cost() -> void:
	var c := cameras.add_cam("cam_action")
	var small: RID = c.eye._view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(small, true)
	var live := BoardEye.new(PackedInt32Array([320, 240, 1, 0, 0]))  # what a camera on a board draws while its sketch takes pictures
	live.main = main
	main.add_child(live)
	live.set_process(false)
	for place in [["garage", Vector3(0, 0.02, 1.0), Vector3(0, 1.0, -2.0)], ["field", Vector3(0, 0.02, 18.5), Vector3(0, 1.0, 0)], ["above", Vector3(0, 40.0, 22.0), Vector3(3, 0, 0)]]:
		main.player.set_physics_process(place[1].y < 1.0)
		main.player.global_position = place[1]
		face(place[2])
		c.put_down(place[1] + Vector3(0.3, 1.5, 0), 0.0)
		c.global_transform = Transform3D(Basis.looking_at(place[2] - c.global_position), c.global_position)
		live.lens = c._lens if "_lens" in c else c
		var before := live.pictures
		for what in ["without", "recording", "board's camera"]:
			if what == "recording":
				c.record()
			elif what != "without":
				c.stop()
			live.set_process(what == "board's camera")
			await wait(1.0)
			await frames(20)
			var took := []
			var from := Time.get_ticks_usec()
			while took.size() < 150:
				await process_frame
				took.append((Time.get_ticks_usec() - from) / 1000.0)
				from = Time.get_ticks_usec()
			var mean: float = took.reduce(func(a, b): return a + b) / took.size()
			took.sort()
			print("  %s, %s: a frame takes %.2f ms, half of them under %.2f, 1 in 20 over %.2f, longest %.2f%s" % [place[0], what, mean, took[75], took[-8], took[-1],
				"; a picture %.2f ms on the graphics card, %.2f on the processor" % [RenderingServer.viewport_get_measured_render_time_gpu(small), RenderingServer.viewport_get_measured_render_time_cpu(small)] if what == "recording" else ""])
		live.set_process(false)
		check(live.pictures > before + 10, "the board's camera took %d pictures" % (live.pictures - before))


## A film made of nothing, with pictures of `bytes` bytes.
func make_film(seconds: float, bytes := 200, spans := {"lights": [[1.0, 1.0]]}, high := 0.0) -> Film:
	var f := Film.make()
	var junk := Image.create_empty(16, 9, false, Image.FORMAT_RGB8).save_jpg_to_buffer()
	junk.resize(maxi(bytes, junk.size()))
	for i in int(seconds * 4.0):
		f.times.append(i / 4.0)
		f._store(junk)
	f.spans = spans.duplicate(true)
	if high > 0.0:  # up and down in the middle of it
		for i in int(seconds * 4.0):
			f.note_move(i / 4.0, high * maxf(1.0 - pow((i / 4.0 - seconds / 2.0) / 5.0, 2.0), 0.0), 9.0)
	f.finish(seconds)
	return f


func load_again() -> Node:
	var again: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await frames(6)
	return again


func gone(m: Node) -> void:
	for b in m.boards:
		b.sim.close()
	m.queue_free()
	await frames(10)
