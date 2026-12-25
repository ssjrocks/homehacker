extends "res://tests/kit.gd"
## Straps cameras to things and films with them. HH_PART picks one part:
## onboard (buy one, strap it to the rocket, fly, fetch the film), crash (what breaks and what stays),
## hands (tables, boards, walls, turning and tilting), keep (saving, old garages, a full disk),
## cost (how long drawing takes with a camera running; needs the graphics card, and nothing checks it).

var cameras: Cameras
var bank: Bank


func steps() -> void:
	cameras = Cameras.of(main)
	bank = main.bank
	var part := OS.get_environment("HH_PART")
	for p in ["onboard", "crash", "hands", "keep", "cost"]:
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
	main.player.global_position = c.global_position + Vector3(0.9, 0.0, 0.5)
	main.player.global_position.y = 0.05
	face(c.global_position)
	await wait(0.4)
	await shot("cam_4_found")
	await tap(KEY_F)
	if c.eye.recording:  # it may lie under the rocket
		print("  it lies under the rocket: ", main.player.target)
		c.stop()
		if main.mode != "walk":  # F has opened the rocket's panel instead
			await tap(KEY_ESCAPE)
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
	var before := bank.money
	await desk_click(l.desk.browser._sites["tinkertube"]._upload, l)
	var got := bank.money - before
	check(got > 15.0, "it earns %s" % Bank.dollars(got))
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
	check(worth > 3.0 and worth < 5.0, "but the one that waits can still be uploaded, for %s" % Bank.dollars(worth))
	again.close_laptop()
	await gone(again)


## Off-screen a frame never takes less than 30 ms, whatever is drawn. So this shows whether recording makes
## some frames longer than the rest, and what one picture costs.
func cost() -> void:
	var c := cameras.add_cam("cam_action")
	var small: RID = c.eye._view.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(small, true)
	for place in [["garage", Vector3(0, 0.02, 1.0), Vector3(0, 1.0, -2.0)], ["field", Vector3(0, 0.02, 18.5), Vector3(0, 1.0, 0)], ["above", Vector3(0, 40.0, 22.0), Vector3(3, 0, 0)]]:
		main.player.set_physics_process(place[1].y < 1.0)
		main.player.global_position = place[1]
		face(place[2])
		c.put_down(place[1] + Vector3(0.3, 1.5, 0), 0.0)
		c.global_transform = Transform3D(Basis.looking_at(place[2] - c.global_position), c.global_position)
		for on in [false, true]:
			if on:
				c.record()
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
			print("  %s, %s: a frame takes %.2f ms, half of them under %.2f, 1 in 20 over %.2f, longest %.2f%s" % [place[0], "recording" if on else "without", mean, took[75], took[-8], took[-1],
				"; a picture %.2f ms on the graphics card, %.2f on the processor" % [RenderingServer.viewport_get_measured_render_time_gpu(small), RenderingServer.viewport_get_measured_render_time_cpu(small)] if on else ""])
		c.stop()


## A film made of nothing, with pictures of `bytes` bytes.
func make_film(seconds: float, bytes: int) -> Film:
	var f := Film.make()
	var junk := Image.create_empty(16, 9, false, Image.FORMAT_RGB8).save_jpg_to_buffer()
	junk.resize(maxi(bytes, junk.size()))
	for i in int(seconds * 4.0):
		f.times.append(i / 4.0)
		f._store(junk)
	f.note("lights", 1.0)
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
