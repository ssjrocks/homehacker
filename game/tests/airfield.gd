extends "res://tests/plane.gd"
## The farmer's strip beyond the gravel track. Parts: rent (default) hires it, watches the tractor, saves and loads;
## land flies a plane from it, round, and back onto the line, and looks at what the contest makes of it;
## drone flies one up and down into the ring; power charges a scooter and a camera there; look takes pictures.
const LINE := Airstrip.MID

var field: Airfield


func steps() -> void:
	v = Vehicles.of(main)
	field = main.addons.filter(func(a): return a is Airfield)[0]
	main.bank.free_parts = true
	await wait(0.3)
	await call(OS.get_environment("HH_PART") if OS.get_environment("HH_PART") else "rent")


## Everything rented and mown, without the wait.
func ready_strip() -> void:
	main.bank.earn(200.0, "test")
	field._press()
	while field.strip.driven >= 0.0:
		field.strip._process(0.25)
	await wait(0.2)


func at_board() -> void:
	var b := LINE + Airstrip.BOARD_AT
	main.player.global_position = b + Vector3(0, 0.02, -2.2)
	face(b + Vector3(0, 1.4, 0))
	await wait(0.3)


func rent() -> void:
	var strip := field.strip
	check(not Airstrip.ready_ and not strip._turf.visible and strip._head.text == "STRIP TO LET", "the field is wild, and the board says that it is to let")
	await at_board()
	check(main.player.target == field._board, "I look at the board: %s" % main._prompt.text.replace("\n", " "))
	main.bank.money = 100.0
	await tap(KEY_F)
	check(not field.rented and main.bank.money == 100.0, "with $100 it can't be had: %s" % main._toast.text)
	main.bank.money = 200.0
	await tap(KEY_F)
	check(field.rented and is_equal_approx(main.bank.money, 200.0 - Airfield.RENT) and strip.driven >= 0.0, "with $200 it can: %s" % main._toast.text)
	await tap(KEY_F)
	check(is_equal_approx(main.bank.money, 200.0 - Airfield.RENT), "and it isn't paid twice")
	await wait(1.0)
	var from := strip._tractor.position
	check(from.distance_to(Airstrip.PARK) > 1.0, "the tractor drives off")
	# In its way.
	main.player.global_position = LINE + strip._tractor.position + strip._tractor.basis.z * 4.0
	await wait(0.6)
	from = strip._tractor.position
	await wait(0.6)
	check(strip._tractor.position.distance_to(from) < 0.01, "it waits for me when I stand in front of it")
	main.player.global_position = LINE + Vector3(0, 0.02, -15)
	await wait(0.3)
	var half := false
	var steps_ := 0
	var last := strip._tractor.transform
	var jump := 0.0
	var turn := 0.0
	while strip.driven >= 0.0 and steps_ < 2000:
		strip._process(0.1)
		steps_ += 1
		jump = maxf(jump, last.origin.distance_to(strip._tractor.position))
		turn = maxf(turn, last.basis.z.angle_to(strip._tractor.basis.z))
		last = strip._tractor.transform
		if strip.done > 1.48 and not half:
			half = true
			check(absf(strip._tractor.position.x) < 8.0 and absf(strip._tractor.position.z) < 0.1 and not Airstrip.ready_, "half way through the second lane it is in the middle: %.1f, %.1f" % [strip._tractor.position.x, strip._tractor.position.z])
	check(half and steps_ > 400 and steps_ < 800, "after %.0f s it is done" % (steps_ * 0.1))
	check(jump < 0.9 and rad_to_deg(turn) < 65.0, "without jumps: %.2f m and %.0f degrees in a tenth of a second" % [jump, rad_to_deg(turn)])
	check(Airstrip.ready_ and strip.done == 3.0 and strip._signs.visible and strip._tractor.position.distance_to(Airstrip.PARK) < 0.1, "the runway is mown, the signs are out, and the tractor is back")
	await at_board()
	await tap(KEY_F)
	check("bronze" in main._toast.text and strip._head.text == "LANDING CONTEST", "now the board explains the contest")
	# Mown on the way: whoever saves then finds it mown.
	field._judge(v.make("Plane"), {"at": LINE + Vector3(4, 0, 1), "sink": 0.9})
	check(field.landings.size() == 1 and is_equal_approx(field.best.plane, 80.5), "4 m off at 0.9 m/s are %.1f points" % field.best.plane)
	check(field.paid.plane == 50.0, "silver pays $50")
	main.save()
	var again := await garage()
	var it: Airfield = again.addons.filter(func(a): return a is Airfield)[0]
	check(it.rented and it.strip.done == 3.0 and Airstrip.ready_ and it.paid.plane == 50.0 and it.landings.size() == 1 and "81" in it.strip._rows[2].text, "saved and loaded: %s" % it.strip._rows[2].text)
	await gone(again)
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file()))
	d.addons.erase("airfield")
	var f := FileAccess.open(Paths.save_file(), FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	again = await garage()
	it = again.addons.filter(func(a): return a is Airfield)[0]
	check(not it.rented and not Airstrip.ready_ and it.strip._head.text == "STRIP TO LET", "a garage from before there was a strip")
	await gone(again)


## Puts a kit on the runway, with the transmitter in hand.
func on_strip(goods: String, at: Vector3) -> Frame:
	main.player.global_position = at + Vector3(-1.7, 0.02, 0)
	main.player.look(-PI / 2, 0.0)
	main.deliver({goods: 1})
	await wait(0.3)
	main.player.pick_up(main.parcels[-1])
	await tap(KEY_F)
	await wait(0.2)
	face(at)
	await wait(0.2)
	await tap(KEY_E)
	await wait(1.0)
	main.player.pick_up(v.senders[-1])
	main.player.global_position = LINE + Vector3(0, 0.02, -8)
	return v.frames.filter(func(f): return Airfield.what(f) != "")[-1]


## Steers for a place at a height, for so long.
func go(f: Frame, to: Vector3, high: float, s: float, until_ := Callable()) -> void:
	var end := Time.get_ticks_msec() + int(s * 1000)
	while Time.get_ticks_msec() < end and not (until_.is_valid() and until_.call()):
		var want := atan2(to.x - f.global_position.x, f.global_position.z - to.z)  # like a compass, as heading() is
		var off := rad_to_deg(angle_difference(heading(f), want))
		await pilot(f, clampf(off * 1.1, -38.0, 38.0), clampf((high - height(f)) * 0.6, -2.0, 2.2), 0.12)


func land() -> void:
	await ready_strip()
	var f: Frame = await on_strip("kit_plane", LINE + Vector3(-50, 0, 0))
	check(absf(rad_to_deg(heading(f)) - 90.0) < 6.0 and Airstrip.holds(f.global_position), "the plane stands at the west end of the runway")
	var got := []
	field.judged.connect(func(l): got.append(l))
	await tap(KEY_F)
	check(main.mode == "pilot", "the transmitter is on")
	press(KEY_W)
	await wait(3.0)
	press(KEY_W, false)
	await pilot(f, 0.0, 2.0, 6.0, func(): return height(f) > 1.0)
	check(height(f) > 1.0, "it takes off after %.0f m of mown grass" % (f.global_position.x + 50.0))
	# Round against the clock: out over the far side, back in the west, and onto the line.
	await go(f, Vector3(60, 0, 95), 12.0, 12.0, func(): return f.global_position.x > 50.0)
	await go(f, Vector3(0, 0, 125), 14.0, 14.0, func(): return f.global_position.x < 15.0)
	await go(f, Vector3(-95, 0, 118), 14.0, 20.0, func(): return f.global_position.x < -80.0)
	await go(f, Vector3(-105, 0, 80), 12.0, 14.0, func(): return f.global_position.z < 88.0)
	say(f, "turns in")
	await hold([KEY_S], 0.9)
	for i in 200:
		var x := f.global_position.x
		if height(f) < 0.6 or x > 45.0 or not got.is_empty():
			break
		var ahead := Vector3(x + 22.0, 0, LINE.z)
		await go(f, ahead, clampf(-x * 0.16, 0.0, 12.0), 0.12)
		if x > -14.0 and v.senders[0].sticks[2] > -1.0:
			press(KEY_S)
	press(KEY_S, false)
	say(f, "over the runway")
	press(KEY_S)
	await pilot(f, 0.0, -0.5, 6.0, func(): return f.sim.velocity().length() < 3.0)
	press(KEY_S, false)
	await until(func(): return not got.is_empty(), 25.0)
	say(f, "at the end")
	await need(got.size() == 1, "the club has seen one landing: %s" % [got])
	check(got[0].what == "plane" and got[0].note == "", "and it counts: %.1f m off, %.1f m/s, %.0f points" % [got[0].off, got[0].sink, got[0].points])
	check(main._toast.text.begins_with("%.1f m from the line" % got[0].off), main._toast.text)
	await shot("airfield_landed")
	# A hop doesn't count.
	press(KEY_W)
	await wait(0.6)
	press(KEY_W, false)
	press(KEY_S)
	await wait(2.0)
	press(KEY_S, false)
	check(got.size() == 1, "a roll along the runway is no landing")
	# Carried back, dropped from the hands and broken: nothing for the club.
	field._judge(f, {"at": LINE + Vector3(0, 0, 9), "sink": 0.5})
	check(got[-1].note == "beside the runway" and got[-1].points == 0.0, "beside the runway there are no points")


func drone() -> void:
	await ready_strip()
	var f := v.make("Drone")
	f.put_down(LINE + Vector3(0.4, 0, 0), PI)
	await wait(0.5)
	check(Airfield.what(f) == "drone", "a drone stands in the ring")
	await upload(f.board, "drone")
	main.player.global_position = LINE + Vector3(0, 0.02, -6)
	main.player.pick_up(v.add_sender())
	await wait(5.0)  # it finds out what "at rest" is
	face(f.global_position)
	var got := []
	field.judged.connect(func(l): got.append(l))
	await tap(KEY_F)
	await wait(0.4)
	await tap(KEY_SPACE)
	await wait(0.6)
	press(KEY_W)
	await until(func(): return height(f) > 4.6, 9.0)
	press(KEY_W, false)
	await wait(2.0)
	check(height(f) > Airfield.HIGH, "its sketch holds it %.1f m up" % height(f))
	press(KEY_S)
	await until(func(): return height(f) < 0.03, 15.0)
	await wait(0.5)
	await tap(KEY_SPACE)
	press(KEY_S, false)
	await until(func(): return not got.is_empty(), 8.0)
	await need(got.size() == 1, "the club has seen it land: %s" % [got])
	var l: Dictionary = got[0]
	check(l.what == "drone" and l.note == "" and l.off < 2.4 and l.sink < 1.5, "%.2f m from the middle at %.2f m/s are %.0f points" % [l.off, l.sink, l.points])
	check(is_equal_approx(l.points, clampf(100.0 - l.off * 30.0 - maxf(l.sink - 0.6, 0.0) * 25.0, 0.0, 100.0)), "as the board says")
	check(field.paid.drone == (60.0 if l.points >= 85 else 30.0 if l.points >= 65 else 15.0 if l.points >= 40 else 0.0), "the club has paid $%d" % field.paid.drone)


## The flying club's solar panel: a scooter next to its roof and a camera on its table charge, and the meter at home stands still.
func power() -> void:
	var scooters: Scooters = main.addons.filter(func(a): return a is Scooters)[0]
	var cameras: Cameras = main.addons.filter(func(a): return a is Cameras)[0]
	var beside: Vector3 = LINE + Vector3(Airstrip.POST_AT.x + 1.5, 0, Airstrip.POST_AT.z)
	var s := scooters.add_scooter(Transform3D(Basis(), beside))
	s.charge = Scooter.BATTERY * 0.4
	var c := cameras.add_cam("cam_action")
	c.put_down(LINE + Airstrip.TABLE_AT + Vector3(0.4, -0.01, 0.3), 0.0)
	c.battery = 0.2
	await wait(1.0)
	check(not s.plugged and not c.fed and c.battery <= 0.2, "before the strip is rented there is no power for me")
	await ready_strip()
	await wait(1.2)
	check(s.plugged and s.charge > Scooter.BATTERY * 0.4, "with the strip comes the socket: %.0f %%, %s" % [s.percent(), main._toast.text])
	check(c.fed and c.plugged == null and c.battery > 0.2, "the camera on the table charges, too: %.0f %%" % (c.battery * 100.0))
	check(Power.of(main).others == 0.0, "and none of it is on my meter: %.0f W" % Power.of(main).others)
	main.player.global_position = beside + Vector3(1.6, 0.02, -2.4)
	face(LINE + Airstrip.POST_AT + Vector3(-0.4, 0.1, 0.3))
	main._toast.visible = false
	await shot("airfield_power")
	main.player.global_position = LINE + Airstrip.SHELTER_AT + Vector3(-1.4, 0.02, 7.5)
	face(LINE + Airstrip.SHELTER_AT + Vector3(0, 1.9, 0))
	await shot("airfield_panel")
	main.player.global_position = LINE + Airstrip.TABLE_AT + Vector3(0.5, -0.81, -1.1)
	face(LINE + Airstrip.TABLE_AT + Vector3(0.2, 0, 0.1))
	await shot("airfield_table")
	c.put_down(LINE + Vector3(0, 0.03, -3), 0.0)
	s.put(Transform3D(Basis(), LINE + Vector3(20, 0, -3)))
	await wait(0.8)
	check(not s.plugged and not c.fed, "away from there both are off the cable")
	s.put(Transform3D(Basis(), Vector3(-2.0, 0, 1.0)))
	await wait(1.0)
	check(s.plugged and Power.of(main).others == Scooters.CHARGER_WATTS, "in the garage it is on my meter: %.0f W" % Power.of(main).others)


func look() -> void:
	main._toast.visible = false
	var cam: Camera3D = main.player.cam
	for p in [["1_wild", Vector3(1.5, 0.02, 58.5), LINE + Vector3(2, 0.8, -8)]]:
		main.player.global_position = p[1]
		face(p[2])
		await wait(0.6)
		await shot("airfield_" + p[0])
	await at_board()
	await shot("airfield_2_to_let")
	main.bank.earn(200.0, "test")
	field._press()
	main.player.global_position = LINE + Vector3(-9, 0.02, -7)
	while field.strip.done < 1.45:
		field.strip._process(0.1)
	field.strip.set_process(false)
	face(LINE + field.strip._tractor.position + Vector3(0, 0.5, 0))
	await wait(0.4)
	await shot("airfield_3_mowing")
	field.strip.set_process(true)
	while field.strip.driven >= 0.0:
		field.strip._process(0.25)
	field.landings = [{"what": "plane", "points": 88.0, "off": 3.4, "sink": 0.7, "note": ""}, {"what": "plane", "points": 0.0, "off": 20.0, "sink": 3.0, "note": "broken"}, {"what": "drone", "points": 71.0, "off": 0.42, "sink": 0.5, "note": ""}]
	field.best = {"plane": 88.0, "drone": 71.0}
	field._write()
	await at_board()
	main._toast.visible = false
	await shot("airfield_4_board")
	var i := 5
	for p in [[Vector3(-14, 0.02, 67), Vector3(8, 0.5, 80)], [Vector3(-54, 0.02, 78), Vector3(0, 0.6, 78)], [Vector3(-7.5, 0.02, 71.5), LINE + Vector3(6, 0.8, -9)], [Vector3(2, 0.02, 71.8), LINE + Vector3(0, 0, 1)]]:
		main.player.global_position = p[0]
		face(p[1])
		await wait(0.4)
		main._toast.visible = false
		await shot("airfield_%d" % i)
		i += 1
	# What it costs to draw, from where most of it is in sight.
	main.player.global_position = Vector3(-14, 0.02, 63)
	face(Vector3(8, 0.5, 80))
	var id: RID = main.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(id, true)
	for on in [true, false, true, false]:
		field.strip.visible = on
		await wait(0.8)
		var gpu := 0.0
		var cpu := 0.0
		for k in 40:
			await wait(0.02)
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(id) / 40.0
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(id) / 40.0
		print("  %s the airfield: %.2f ms on the graphics card, %.2f on the processor, %d draws" % ["with" if on else "without", gpu, cpu, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)])
	field.strip.visible = true
	var up := Camera3D.new()
	main.add_child(up)
	up.make_current()
	up.global_position = Vector3(-45, 22, 48)
	up.look_at(LINE)
	await wait(0.4)
	await shot("airfield_%d_above" % i)
	cam.make_current()
