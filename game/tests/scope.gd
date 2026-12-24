extends "res://tests/kit.gd"
## The oscilloscope and the bench power supply.


func steps() -> void:
	var bank: Bank = main.bank
	for k in ["psu", "led", "resistor", "esp32c3", "pot", "mosfet", "motor", "diode"]:
		bank.give(k, 4)
	var b: ProtoBoard = main.boards[0]
	b.put_down(World.BENCH_AT + Vector3(0.02, World.BENCH_TOP + 0.003, 0.12), 0.0)
	main.laptop.put_down(b.global_position + Vector3(-0.4, 0, 0), 0.3)
	Builds.lay(b, "Fan")
	var chip: int = b.chips()[0].id
	b.plug(chip, main.laptop)
	await until(func(): return b.looks.get(chip, {}).get("powered", false), 5)
	b.sim.flash(chip, ProjectSettings.globalize_path("res://../build/examples/fan_speed"), "fan_speed", Paths.boot_app0())
	var pot: int = b.parts.filter(func(d): return d.kind == "pot")[0].id
	b.set_input(pot, 0.4)
	main.open_bench(b)
	var ed: BoardEditor = main._editor

	# Without one, the tool offers it; too far away, it says so.
	ed._pick_tool("scope")
	check(ed.near_scope() == null and _says(ed, "You still need 1 x Two-channel oscilloscope"), "without an oscilloscope the tool offers one")
	button(ed._inspect, "Put in the shop's basket (%s)" % Bank.dollars(85.0)).pressed.emit()
	check(bank.basket.get("scope", 0) == 1, "and puts it in the basket")
	var s: Oscilloscope = main.add_furniture("scope")
	s.global_position = b.global_position + Vector3(0, 0, 3)
	ed._show_inspector()
	check(ed.near_scope() == null and _says(ed, "leads don't reach"), "too far away it can't be used")
	s.global_position = b.global_position + Vector3(0.42, 0, -0.1)
	ed._show_inspector()

	# PWM on the gate.
	var gate: Vector2i = Parts.pins_of(b.parts.filter(func(d): return d.kind == "mosfet")[0])["G"]
	var at := Vector2i(gate.x, 3 if gate.y < 8 else 14)
	ed.click(b.hole_pos(at.x, at.y))
	check(s.board == b and s.probes[0] == at, "a click hooks the first probe in")
	await until(func(): return s.stats(0).size() == 5 and s.stats(0)[3] > 0.0 and s._fit <= 0.0, 5)
	await wait(0.4)
	var st := s.stats(0)
	print("  ", s.words(0).replace("\n", ", "), ", ", Oscilloscope.seconds(Oscilloscope.TIMES[s.time]), " a square")
	var hz: float = st[3]
	check(hz > 900 and hz < 1100, "it measures the PWM frequency: %.0f Hz" % hz)
	check(absf(st[4] - _speed(b, chip)) < 0.01, "and the duty that the sketch says it set: %.0f %%" % (st[4] * 100))
	check(is_equal_approx(Oscilloscope.TIMES[s.time], 5e-4), "and it picked half a millisecond a square by itself")
	check(s.picture.caught and s.picture.lanes[0].size() == 1000, "the picture is lined up on an edge")
	b.set_input(pot, 0.7)
	await until(func(): return s.stats(0)[4] > 0.7 and absf(s.stats(0)[4] - _speed(b, chip)) < 0.01, 4)
	check(s.stats(0)[4] > 0.7 and absf(s.stats(0)[4] - _speed(b, chip)) < 0.01, "turned up, %.0f %%" % (s.stats(0)[4] * 100))
	b.set_input(pot, 0.4)

	# The second probe, on the knob.
	var knob: Vector2i = Parts.pins_of(b.find(pot))["W"]
	at = Vector2i(knob.x, 3 if knob.y < 8 else 14)
	ed.click(b.hole_pos(at.x, at.y))
	check(s.probes[1] == at, "the second click hooks the second one in")
	await wait(1.0)
	check(absf(s.stats(1)[2] - 0.4 * 3.29) < 0.12, "it sees the knob's voltage: " + s.words(1))
	await shot("scope_1_editor")
	s.set_hold(true)
	await wait(0.2)
	var was: PackedFloat32Array = s.picture.lanes[0]
	b.set_input(pot, 0.9)
	await wait(0.4)
	check(s.picture.lanes[0] == was, "Hold keeps the picture")
	s.set_hold(false)
	await wait(0.3)
	check(s.picture.lanes[0] != was, "and lets it go again")
	b.set_input(pot, 0.4)

	# Closing the editor leaves the probes on. Saving remembers them.
	ed.close()
	await wait(0.3)
	await until(func(): return s.stats(0)[3] > 900, 3)
	check(s.board == b and s.stats(0)[3] > 900, "it goes on without the editor")
	main.player.global_position = Vector3(0.25, 0.02, -2.1)
	face(s.global_position + Vector3(-0.2, 0.05, 0.05))
	await wait(0.4)
	await shot("scope_2_bench")
	check(s.use_hint() == "hold the picture", "F holds the picture")
	main.save()
	var again: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await frames(4)
	var other: Array = again.furniture.filter(func(f): return f is Oscilloscope)
	check(other.size() == 1 and other[0].board == again.boards[0] and other[0].probes == s.probes and other[0].time == s.time, "the probes are still in after loading")
	for x in again.boards:
		x.sim.close()
	again.queue_free()
	await frames(4)
	main.player.cam.make_current()
	main.open_bench(b)
	ed._pick_tool("scope")
	ed.click(b.hole_pos(at.x, at.y))
	check(s.probes[1] == Oscilloscope.NO_HOLE and s.board == b, "a click on a probe takes it out")
	ed.close()
	b.unplug(chip)
	main.player.pick_up(b)
	main.player.global_position = Vector3(0.2, 0.02, 0.5)
	await until(func(): return s.board == null, 2)
	check(s.board == null and s.probes[0] == Oscilloscope.NO_HOLE, "walking off with the board pulls the probes out")
	main.player.put_down(World.BENCH_AT + Vector3(0.02, World.BENCH_TOP + 0.003, 0.12))

	# The supply: an LED with no resistor lives at 10 mA and burns at half an amp.
	ed = main._editor
	var c: ProtoBoard = main.add_board("mini")
	c.put_down(World.BENCH_AT + Vector3(-0.1, World.BENCH_TOP + 0.003, 0.02), 0.0)
	main.open_bench(c)
	ed._pick_part("led")
	for h in [Vector2i(5, 4), Vector2i(6, 4)]:
		ed.click(c.hole_pos(h.x, h.y))
	ed._pick_part("psu")
	for h in [Vector2i(5, 7), Vector2i(6, 7)]:
		ed.click(c.hole_pos(h.x, h.y))
	var led: int = c.parts[0].id
	var psu: int = c.parts[1].id
	check(ed.selected == psu and c.parts[1].input == 0.0, "the supply lies there switched off, ready to be set")
	var sliders := ed._inspect.find_children("*", "HSlider", true, false)
	sliders[1].value = sqrt(0.01 / 3.0)
	check(absf(c.parts[1].amps - 0.01) < 0.001 and c.parts[1].volts == 5.0, "limit at %d mA" % (c.parts[1].amps * 1000))
	c.set_input(psu, 1.0)
	await wait(1.0)
	check(c.looks[psu].level > 0.5 and absf(c.looks[psu].amps - c.parts[1].amps) < 0.0005 and c.looks[led].level > 0.3 and not c.looks[led].broken,
		"it holds the current: %.2f V, %.1f mA" % [c.looks[psu].volts, c.looks[psu].amps * 1000])
	await shot("scope_3_supply")
	check(ed.thing_at(Vector3(c._beside[psu].get_center().x, 0, c._beside[psu].get_center().y)) == psu, "a click on the supply itself selects it")
	c.set_supply(psu, 5.0, 0.5)
	await until(func(): return c.looks[led].broken, 5)
	check(c.looks[led].broken, "with half an amp the LED burns out")
	var saved := c.to_save()
	check(saved.parts[1].volts == 5.0 and saved.parts[1].amps == 0.5, "its settings are saved")
	ed.close()
	main.player.pick_up(c)
	main.load_board(main.rocket)
	check(main.rocket.board == null, "it doesn't fly: " + main._toast.text)


## The duty that the sketch printed last.
func _speed(b: ProtoBoard, chip: int) -> float:
	return b.logs[chip].get_slice("speed:", b.logs[chip].count("speed:") - 1).to_float() / 255.0


func _says(ed: BoardEditor, text: String) -> bool:
	return ed._inspect.find_children("*", "Label", true, false).any(func(l): return text in l.text)
