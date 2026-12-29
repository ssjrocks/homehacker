extends "res://tests/kit.gd"
## Marble runs and catapults, built from pieces and played with: marbles from a jar, over rails, into a tray.
## Parts: run (default), catapult, keep, look.
var v: Vehicles
var c: Contraptions
const MM := 0.001


func steps() -> void:
	v = Vehicles.of(main)
	c = Contraptions.of(main)
	await wait(0.3)
	await call(OS.get_environment("HH_PART") if OS.get_environment("HH_PART") else "run")


## A frame from [kind, millimetres, degrees], standing at `at`.
func built(list: Array, at: Vector3) -> Frame:
	var f := v.add_frame()
	for q in list:
		f.add_piece({"kind": q[0], "at": Transform3D(Basis.from_euler(q[2] * PI / 180.0), q[1] * MM)})
	var bad := []
	for a in f.pieces:
		for b in f.pieces:
			if a.id < b.id and Framing.clash(a, b):
				bad.append([a.kind, b.kind])
	check(bad.is_empty(), "nothing is in the way of anything: %s" % [bad])
	check(f.groups().size() == 1, "all of it hangs together: %s" % [f.groups().map(func(g): return g.map(func(i): return f.find(i).kind))])
	f.rebuild()
	if OS.has_environment("HH_DUMP"):
		FileAccess.open(OS.get_environment("HH_DUMP"), FileAccess.WRITE).store_string(JSON.stringify(f.definition()))
	f.put_down(at, 0.0)
	return f


## Round and round, five times over, with posts that carry all of it.
func a_run() -> Array:
	var list := RunPlans.chain(["funnel", "rail_100", "turn_l", "rail_200", "turn_l", "rail_200", "turn_l", "rail_200", "turn_l", "rail_200", "bend_r", "rail_100"], Vector3(0, 200, 0))
	return list + [["board_300", Vector3(-30, -2.5, -125), Vector3(0, 90, 0)], RunPlans.post("post_300", list[0], 1, 1), RunPlans.post("post_200", list[3], 0, 1), RunPlans.post("post_200", list[3], 1, 1), RunPlans.post("post_200", list[1], 1, 1)]


func run() -> void:
	var bank: Bank = main.bank
	bank.free_parts = false
	for k in RunParts.pieces():
		check(Goods.known(k) and Goods.price(k) > 0.0, "%s: %s" % [k, Goods.title(k)])
	var list := a_run()
	var f := built(list, Vector3(0.4, 0.0, 0.6))
	for i in 6:
		await wait(0.1)
		print("  ", f.global_position, f.global_basis.y, f.pieces.size(), main.player.global_position)
	if not await need(f.global_position.y < 0.02 and f.global_basis.y.y > 0.999, "it stands: %s" % f.global_basis.y):
		return
	var top: Vector3 = f.global_transform * (list[0][1] * MM + Vector3(0, 0.09, 0))
	var all := []
	for i in 12:
		all.append(c.add_marble(["red", "blue", "green"][i % 3], top + Vector3(0.018 * (i % 3) - 0.018, 0.018 * (i / 6), 0.018 * (i / 3 % 2) - 0.009)))
	await wait(0.2)
	check(all.all(func(m): return m.on == f), "the frame has them: %d" % all.filter(func(m): return m.on == f).size())
	await _watch(f, 1.0)
	await shot("run_top")
	var end: Vector3 = f.global_transform * ((list[11][1] + Basis(Vector3.UP, deg_to_rad(list[11][2].y)) * Vector3(0, 0, -50)) * MM)
	await until(func(): return all.all(func(m): return m.global_position.y < end.y - 0.02), 20.0)
	check(f.global_basis.y.y > 0.999, "it still stands")
	for m in all:
		if m.global_position.y > end.y - 0.02:
			print("  still at ", f.to_local(m.global_position) / MM, " ", m.on)
	check(all.all(func(m): return m.global_position.y < end.y - 0.02), "all came down: %d" % all.filter(func(m): return m.global_position.y < end.y - 0.02).size())
	var past := all.filter(func(m): return m.global_position.distance_to(end) < 0.6)
	check(past.size() >= 10, "%d of 12 went through to the end" % past.size())
	await until(func(): return all.all(func(m): return m.on != null or m.sleeping), 20.0)
	check(all.all(func(m): return m.global_position.y > 0.0), "none fell through the floor")


## Follows every marble on a frame, millisecond by millisecond, and says where one suddenly gets fast.
func _watch(f: Frame, seconds: float) -> void:
	var was := {}
	var ms := f.sim.clock() - 150
	var said := 0
	var end := Time.get_ticks_msec() + seconds * 1000.0
	while Time.get_ticks_msec() < end:
		await process_frame
		while ms < f.sim.clock():
			var l := f.sim.marbles(ms)
			for i in l.size() / 8:
				var id := int(l[i * 8])
				var at := Vector3(l[i * 8 + 1], l[i * 8 + 2], l[i * 8 + 3])
				var v_: Vector3 = (at - was[id][0]) * 1000.0 if was.has(id) else Vector3.ZERO
				if was.has(id) and v_.length() > was[id][1].length() + 0.5 and said < 6:
					said += 1
					print("  ", ms, " marble ", id, " at ", f.to_local(at) / MM, " from ", was[id][1], " to ", v_)
					for j in l.size() / 8:
						var o := Vector3(l[j * 8 + 1], l[j * 8 + 2], l[j * 8 + 3])
						if o.distance_to(at) < 0.03 and j != i:
							print("      near: ", int(l[j * 8]), " at ", f.to_local(o) / MM, " ", o.distance_to(at) / MM)
				if OS.has_environment("HH_TRACE") and id in [1, 3, 7] and ms < 960:
					print("T ", ms, " ", id, " ", l.size() / 8, " ", f.to_local(at) / MM, " ", v_)
				was[id] = [at, v_]
			ms += 1
