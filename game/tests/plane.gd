extends "res://tests/vehicles.gd"
## The plane from the shop, on the gravel strip in the field. Parts: fly (default) takes off, flies a turn by hand,
## and lands; auto does it with the autopilot's sketch; crash flies it into the ground; look takes pictures.
const STRIP := Track.START

func steps() -> void:
	v = Vehicles.of(main)
	main.bank.free_parts = true
	await wait(0.3)
	await call(OS.get_environment("HH_PART") if OS.get_environment("HH_PART") else "fly")


func hold(keys: Array, s: float) -> void:
	for k in keys:
		press(k)
	await wait(s)
	for k in keys:
		press(k, false)


## Out of its parcel, on the gravel, with the transmitter in hand.
func at_strip(goods: String) -> Frame:
	main.player.global_position = STRIP + Vector3(-1.7, 0.02, 0)
	main.player.look(-PI / 2, 0.0)
	main.deliver({goods: 1})
	await wait(0.3)
	main.player.pick_up(main.parcels[-1])
	await tap(KEY_F)
	var f: Frame = main.player.held as Frame
	await need(f != null and v.senders.size() == 1, "F opens the kit: %s in hand, the transmitter next to me" % (f.title if f else "nothing"))
	await wait(0.2)
	face(STRIP)
	await wait(0.2)
	await shot("plane_held")
	await tap(KEY_E)
	await wait(1.0)
	check(main.player.held == null and f.global_position.distance_to(STRIP) < 0.5 and Track.on(f.global_position) and absf(rad_to_deg(heading(f)) - 90.0) < 5.0, "E puts it on the gravel, along the track")
	main.player.pick_up(v.senders[0])
	return f


## Degrees: leaning to the right, nose up.
func leans(f: Frame) -> Vector2:
	return Vector2(-rad_to_deg(asin(f.global_basis.x.y)), rad_to_deg(asin(-f.global_basis.z.y)))


func say(f: Frame, what: String) -> void:
	var a := leans(f)
	if OS.has_environment("HH_CHIP"):
		var c: int = f.board.chips()[0].id
		what += (f.board.logs[c] as String).strip_edges().get_slice("\n", (f.board.logs[c] as String).strip_edges().count("\n"))
	print("  %s: at %.0f %.1f %.0f, %.1f m/s, sinks %.1f, leans %.0f, nose %.0f, heads %.0f" % [what, f.global_position.x, f.global_position.y - f.stand, f.global_position.z, f.sim.velocity().length(), -f.sim.velocity().y, a.x, a.y, rad_to_deg(atan2(-f.global_basis.z.x, f.global_basis.z.z))])


## Flies with the arrow keys for `s` seconds, as somebody would who wants it to lean and climb like that.
func pilot(f: Frame, lean: float, climb: float, s: float, until := Callable()) -> void:
	var end := Time.get_ticks_msec() + int(s * 1000)
	while Time.get_ticks_msec() < end and not (until.is_valid() and until.call()):
		var a := leans(f)
		var spin: Vector3 = f.global_basis.inverse() * f.sim.spin()
		var roll := lean - a.x + rad_to_deg(spin.z) * 0.35
		var pull := (climb - f.sim.velocity().y) * 5.0 - rad_to_deg(spin.x) * 0.4
		press(KEY_LEFT, roll < -7.0)
		press(KEY_RIGHT, roll > 7.0)
		press(KEY_DOWN, pull > 5.0)
		press(KEY_UP, pull < -5.0)
		await wait(0.04)
		if trace:
			_n += 1
			if _n % 25 == 0:
				say(f, "")
	for k in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN]:
		press(k, false)

var trace := OS.has_environment("HH_TRACE")
var _n := 0


func fly() -> void:
	var f: Frame = await at_strip("kit_plane")
	if trace:
		FileAccess.open("res://../build/plane.json", FileAccess.WRITE).store_string(JSON.stringify(f.definition()))
	check(absf(leans(f).x) < 3.0 and f.sim.velocity().length() < 0.05, "it stands on its three wheels: leans %.1f degrees, %.3f m/s" % [leans(f).x, f.sim.velocity().length()])
	check(absf(f.balance()) < 5.0, "its weight is where the wing lifts: %.1f mm ahead of it" % f.balance())
	var pack: Dictionary = f.pieces.filter(func(p): return p.kind == "lipo2s")[0]
	pack.at.origin.z += 0.14
	f.rebuild()
	check(f.balance() < -20.0, "a battery further back makes it tail-heavy: %.0f mm" % f.balance())
	pack.at.origin.z -= 0.14
	f.rebuild()
	await wait(0.5)
	await tap(KEY_F)
	check(main.mode == "pilot" and v.senders[0].flies() == "plane" and v.senders[0].sticks[2] == -1.0, "the transmitter is on, and the power is off")
	press(KEY_W)
	await wait(3.0)
	press(KEY_W, false)
	var from := f.global_position
	await pilot(f, 0.0, 2.0, 6.0, func(): return height(f) > 1.0)
	var run := f.global_position - STRIP
	check(height(f) > 1.0 and absf(run.z) < 8.0, "it takes off after %.0f m" % Vector2(run.x, run.z).length())
	await pilot(f, 0.0, 2.0, 5.0)
	check(height(f) > 6.0 and absf(leans(f).x) < 25.0, "it climbs: %.0f m up at %.1f m/s, leans %.0f degrees" % [height(f), f.sim.velocity().length(), leans(f).x])
	var before := heading(f)
	await pilot(f, 35.0, 0.0, 5.0)
	var turned := rad_to_deg(angle_difference(before, heading(f)))
	check(f.whole.is_empty() and leans(f).x > 15.0, "Right turns it: by %.0f degrees in 5 s" % turned)
	await pilot(f, 0.0, 0.0, 2.0)
	await hold([KEY_S], 1.6)
	check(v.senders[0].sticks[2] == -1.0, "S takes the power away")
	await pilot(f, 0.0, -1.2, 25.0, func(): return height(f) < 0.7)
	await pilot(f, 0.0, -0.4, 4.0, func(): return f.sim.velocity().length() < 3.0)
	for i in 60:
		if f.sim.velocity().length() < 0.2:
			break
		await wait(0.2)
	check(f.whole.is_empty() and f.sim.velocity().length() < 0.3, "it lands in one piece, %.0f m away" % f.global_position.distance_to(STRIP))
	say(f, "at the end")


func height(f: Frame) -> float:
	return f.global_position.y - f.stand


func heading(f: Frame) -> float:
	return atan2(-f.global_basis.z.x, f.global_basis.z.z)


## The same with the sketch `plane` on its chip.
func auto() -> void:
	var f: Frame = await at_strip("kit_autopilot")
	await upload(f.board, "plane")
	if OS.has_environment("HH_CHIP"):
		f.board.sim.set_usb(f.board.chips()[0].id, true)
	await wait(3.0)
	check(f.sim.velocity().length() < 0.05 and f.board.looks[f.board.parts.filter(func(d): return d.kind == "motor2212")[0].id].level < 0.01, "with the transmitter off it stays where it is")
	await tap(KEY_F)
	press(KEY_W)
	await wait(2.6)
	press(KEY_W, false)
	press(KEY_DOWN)
	for i in 50:
		if height(f) > 9.0:
			break
		if trace and i % 5 == 0:
			say(f, "")
		await wait(0.1)
	press(KEY_DOWN, false)
	check(height(f) > 4.0, "Down pulls it up to %.0f m" % height(f))
	press(KEY_RIGHT)
	await wait(2.0)
	check(leans(f).x > 15.0 and leans(f).x < 40.0, "Right leans it, and no further than the sketch wants: %.0f degrees" % leans(f).x)
	press(KEY_RIGHT, false)
	await wait(2.0)
	check(absf(leans(f).x) < 10.0 and absf(leans(f).y) < 14.0, "let go, it levels itself: %.0f and %.0f degrees" % [leans(f).x, leans(f).y])
	await tap(KEY_SPACE)
	for i in 9:
		await wait(1.0)
		if trace:
			say(f, "")
	await _circles(f, "Space: it circles by itself")
	await tap(KEY_F)
	check(main.mode == "walk", "the transmitter is off")
	await wait(3.0)
	await _circles(f, "nobody steers, and it still circles")
	await tap(KEY_F)
	check(main.mode == "pilot", "the transmitter is on again, and the plane is mine")
	await wait(3.0)
	for i in 200:
		if trace and i % 5 == 0:
			say(f, "")
		if f.sim.velocity().length() < 0.2:
			break
		await wait(0.2)
	check(f.whole.is_empty() and f.sim.velocity().length() < 0.2 and height(f) < 0.1, "without power it glides down and lands in one piece")


## Watches it for one round.
func _circles(f: Frame, what: String) -> void:
	var low := INF
	var high := -INF
	var turned := 0.0
	var way := heading(f)
	var from := f.global_position
	for i in 48:
		await wait(0.25)
		low = minf(low, height(f))
		high = maxf(high, height(f))
		turned += rad_to_deg(angle_difference(way, heading(f)))
		way = heading(f)
		if trace and i % 4 == 0:
			say(f, "")
	print("  between %.1f and %.1f m, turned %.0f degrees in 12 s, %.0f m from where it was" % [low, high, turned, from.distance_to(f.global_position)])
	check(low > 8.0 and high - low < 3.0 and absf(turned) > 200.0, what)


func crash() -> void:
	var f: Frame = await at_strip("kit_plane")
	await tap(KEY_F)
	press(KEY_W)
	await wait(3.0)
	press(KEY_W, false)
	await pilot(f, 0.0, 3.0, 5.0)
	press(KEY_SHIFT)
	press(KEY_UP)
	for i in 120:
		await wait(0.05)
		if f.whole:
			break
	press(KEY_UP, false)
	press(KEY_SHIFT, false)
	await wait(2.0)
	await tap(KEY_F)
	check(not f.whole.is_empty() and v.frames.size() > 1, "nose down into the field breaks it: %d frames lie about" % v.frames.size())
	print("  came off: %s" % [v.frames.filter(func(o): return o != f).map(func(o): return o.pieces.map(func(p): return p.kind))])
	check(v.frames.all(func(o): return o.global_position.y > -0.05), "nothing falls through the ground")
	var all: int = f.whole.pieces.size() if f.whole else 0
	v.repair(f)
	check(f.pieces.size() == all, "the repair puts everything back: %d of %d" % [f.pieces.size(), all])


func look() -> void:
	var f: Frame = await at_strip("kit_autopilot")
	var cam := Camera3D.new()
	main.add_child(cam)
	cam.fov = 40
	cam.make_current()
	for p in [["front", Vector3(1.5, 0.55, 1.1)], ["back", Vector3(-1.3, 0.6, 0.9)], ["board", Vector3(-0.05, 0.42, 0.3)], ["tail", Vector3(-0.75, 0.3, 0.45)], ["nose", Vector3(0.75, 0.06, 0.35)]]:
		var to := f.global_position + (Vector3(-0.32, 0.03, 0) if p[0] == "tail" else Vector3(0.25, -0.03, 0) if p[0] == "nose" else Vector3.ZERO)
		cam.global_position = f.global_position + p[1]
		cam.look_at(to)
		await wait(0.2)
		await shot("plane_" + p[0])
	var t := v.senders[0]
	var g := v.make("Plane")
	f.put_down(STRIP + Vector3(-6, 0, 3), 0.0)
	g.put_down(STRIP, -PI / 2)
	await wait(0.6)
	main.player.cam.make_current()
	main.player.global_position = STRIP + Vector3(3, 0.02, -5)
	t.switch_on(v)
	if t.board != g.board:
		await tap(KEY_TAB)
	await wait(1.2)
	press(KEY_W)
	await wait(2.6)
	press(KEY_W, false)
	await pilot(g, 0.0, 2.0, 2.5)
	await shot("plane_eyes")
	await tap(KEY_C)
	await pilot(g, 30.0, 0.5, 2.5)
	await shot("plane_chase")
	t.switch_off()
	main.player.put_down()
	g.put_down(Vector3(0, 0, 9), PI)
	main.player.global_position = Vector3(-0.3, 0.02, 10.4)
	await wait(0.5)
	v.editor.open(g)
	await wait(0.5)
	await shot("plane_editor")
	g.pieces.filter(func(p): return p.kind == "lipo2s")[0].at.origin.z += 0.14
	g.rebuild()
	v.editor.picked = g.pieces.filter(func(p): return p.kind == "wing")[0].id
	v.editor._show_inspector()
	await wait(0.2)
	await shot("plane_editor_wing")
	v.editor.picked = 0
	v.editor._show_inspector()
	await wait(0.2)
	await shot("plane_editor_heavy")
	v.editor.close()
