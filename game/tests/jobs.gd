extends "res://tests/kit.gd"
## The neighbours and the work they have. In parts, each a run of its own:
##   HH_PART=mishap    half a lawn mown by hand, straight through the roses, and what Greta remembers of it
##   HH_PART=mow       the whole lawn, and all is well again
##   HH_PART=gadgets   every gadget and each of its faults, tried as its owner would
##   HH_PART=repair    one of them from the first word to the money
##   HH_PART=greenhouse  a board with a real sketch looks after Priya's chillies for two minutes
##   HH_PART=cat       another one tells her over Wi-Fi when her cat is at his bowl
##   HH_PART=eating    and then she sees him eat, live on her screen and on a film (eating_look: pictures of that)

var hood: Neighbourhood
var browser: AppBrowser


func steps() -> void:
	hood = main.addons.filter(func(a): return a is Neighbourhood)[0]
	var part := OS.get_environment("HH_PART")
	await call(part if part else "mow")


func buttons(on: Node) -> Array:
	return on.find_children("*", "Button", true, false).filter(func(b): return b.is_visible_in_tree())


func link(text: String) -> Button:
	for b in buttons(browser):
		if b.text.begins_with(text):
			return b
	return null


func words(on: Node) -> String:
	return "\n".join(on.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text))


## The page in the Browser of the laptop, opened with the mouse.
func open_page() -> PageNeighbours:
	main.open_laptop(main.laptop)
	await wait(0.8)
	main.laptop.desk.show_app("Browser")
	browser = main.laptop.desk.find_children("*", "AppBrowser", true, false)[0]
	await frames(3)
	await desk_click(link("Neighbours"))
	await wait(0.6)
	return browser._sites.neighbours


func close_page() -> void:
	await tap(KEY_ESCAPE)
	await wait(0.5)


## Walks with the real keys, past all of these places.
func walk(places: Array, run := false) -> bool:
	var p: Player = main.player
	press(KEY_W)
	press(KEY_SHIFT, run)
	for at: Vector3 in places:
		if not await until(func():
			face(Vector3(at.x, p.cam.global_position.y, at.z))
			return Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length() < 0.35, 14):
			press(KEY_W, false)
			press(KEY_SHIFT, false)
			return false
	press(KEY_W, false)
	press(KEY_SHIFT, false)
	await wait(0.2)
	return true


## Stands in front of a neighbour and presses F.
func talk(who: String) -> String:
	var door := Neighbourhood.house(who) * Neighbourhood.DOOR
	stand(door + Neighbourhood.house(who).basis.z * 1.5)
	await wait(0.2)
	face(door + Vector3(0, 1.5, 0))
	await wait(0.15)
	if main.player.target == null or main.player.target.title != Neighbourhood.PEOPLE[who].name:
		check(false, "looking at %s, the target is %s" % [who, main.player.target])
	await tap(KEY_F)
	return main._toast.text


func stand(at: Vector3) -> void:
	main.player.global_position = Vector3(at.x, 0.02, at.z)
	main.player.velocity = Vector3.ZERO


## Pushes the mower over the lawn, from one place to another in the lawn's own space, with W held down.
func push(l: Lawn, from: Vector2, to: Vector2, run := false) -> void:
	var dir := (to - from).normalized()
	var start: Vector3 = l.global_transform * Vector3(from.x - dir.x * Mower.AHEAD, 0, from.y - dir.y * Mower.AHEAD)
	var goal: Vector3 = l.global_transform * Vector3(to.x, 0, to.y)
	var mower: Mower = main.player.held
	stand(start)
	for i in 14:
		if i < 3:
			mower._last = Vector3.INF  # carried there, not pushed
		face(Vector3(goal.x, 0.6, goal.z))
		await physics_frame
	press(KEY_W)
	press(KEY_SHIFT, run)
	Input.flush_buffered_events()
	# One coasts a little after letting go, and with time running faster the key comes up later.
	var early := (0.6 if run else 0.23) + (0.2 if Engine.time_scale > 2.0 else 0.0)
	for i in 1500:
		await physics_frame
		var at := l.to_local(mower._pose.origin)
		if (to - Vector2(at.x, at.z)).dot(dir) < early:
			break
	press(KEY_W, false)
	press(KEY_SHIFT, false)
	Input.flush_buffered_events()
	for i in 6:
		await physics_frame


## Mows lane by lane up to `part` of the width, and stops at the flower beds.
func mow_lawn(l: Lawn, part := 1.0) -> void:
	var x := -l.size.x / 2 + 0.2
	while x < l.size.x * (part - 0.5) + 0.2:
		var at := minf(x, l.size.x / 2 - 0.2)
		var lines := [Vector2(-l.size.y / 2 - 0.05, l.size.y / 2 + 0.05)]
		for b: Dictionary in l.beds:
			var off: float = maxf(absf(at - b.at.x) - Mower.WIDE / 2, 0.0) / b.size.x
			if off < 1.0:
				var deep: float = b.size.y * sqrt(1.0 - off * off) - 0.03
				var cut := []
				for s: Vector2 in lines:
					cut.append(Vector2(s.x, minf(s.y, b.at.y - deep)))
					cut.append(Vector2(maxf(s.x, b.at.y + deep), s.y))
				lines = cut.filter(func(s): return s.y - s.x > 0.15)
		# Towards the house, for its owner and a table stand close to the other end.
		for s: Vector2 in lines:
			await push(l, Vector2(at, s.y), Vector2(at, s.x))
		x += 0.4


func height_at(l: Lawn, p: Vector2) -> float:
	var c := Vector2i(((p + l.size / 2) / Lawn.CELL).floor())
	return l.height(c.y * l.cols + c.x)


func mishap() -> void:
	var bank: Bank = main.bank
	check(hood.persons.size() == 3 and hood.mood.values().all(func(m): return Neighbourhood.feeling(m) == "friendly"), "three neighbours, all friendly: %s" % ", ".join(hood.PEOPLE.values().map(func(p): return p.name)))
	var j := hood.job("mow", "greta")
	var lawn: Lawn = j.lawn
	var mower: Mower = j.mower
	check(j.offered() and lawn.average() > 0.12 and lawn.alive() == 34, "Greta's grass is %.0f cm high, with %d roses in it" % [lawn.average() * 100, lawn.alive()])
	var page := await open_page()
	check(page.is_visible_in_tree() and words(page).contains("Greta Lindqvist") and words(page).contains("Mow the lawn for Mo"), "their page opens with a click")
	await shot("jobs_1_page")
	for b in buttons(page):
		if b.text == "I'll do it" and b.get_parent().get_parent().get_child(0).text.ends_with("Greta"):
			await desk_click(b)
			break
	await wait(0.6)
	check(j.on and words(page).contains("What you said you would do") and words(page).contains("0 % is mown"), "a click on the button takes the job, and it says what to do")
	await close_page()

	# Out of the garage, along the fence and over to Greta, with the keys.
	stand(Vector3(0, 0, 5.0))
	Engine.time_scale = 2.0
	var there := await walk([Vector3(-6, 0, 6), Vector3(-9.5, 0, 0), Vector3(-9.5, 0, -10.5), Vector3(-14, 0, -11), lawn.global_transform * Vector3(5.2, 0, -5.2)], true)
	Engine.time_scale = 1.0
	check(there, "one can walk over from the garage: %s" % main.player.global_position)
	face((Neighbourhood.house("greta") * Vector3(0, 1.0, 5.0)))
	await shot("jobs_2_greta")
	check((await talk("greta")).contains("still there"), "nothing done yet, and she says so: " + main._toast.text)
	check(hood.persons.greta.global_basis.z.dot((main.player.global_position - hood.persons.greta.global_position).normalized()) > 0.9, "and looks at who talks to her")

	# The mower: with E into the hands, and it stays on the ground.
	stand(mower.global_position + Neighbourhood.house("greta").basis.z * 1.5)
	face(mower.global_position + Vector3(0, 0.3, 0))
	await wait(0.2)
	await tap(KEY_E)
	await wait(0.3)
	await need(main.player.held == mower, "E takes the mower")
	check(absf(mower.global_position.y) < 0.02 and absf(mower.global_position.distance_to(main.player.global_position) - Mower.AHEAD) < 0.25, "it stands on the ground in front of the player: %s" % (mower.global_position - main.player.global_position))
	# One lane, and nothing but this lane.
	await push(lawn, Vector2(-5.2, -3.4), Vector2(-5.2, 3.2))
	check(height_at(lawn, Vector2(-5.2, 0)) < 0.045 and height_at(lawn, Vector2(-5.05, 1)) < 0.045, "short where it went: %.0f mm" % (height_at(lawn, Vector2(-5.2, 0)) * 1000))
	check(height_at(lawn, Vector2(-4.8, 0)) > 0.1 and height_at(lawn, Vector2(-5.2, 3.8)) > 0.1, "high next to it: %.0f mm" % (height_at(lawn, Vector2(-4.8, 0)) * 1000))
	await push(lawn, Vector2(0.9, -3.8), Vector2(0.9, 3.8), true)
	check(height_at(lawn, Vector2(0.9, 2)) > 0.09 and main._prompt.text.contains("Slower"), "running only bends the grass: %.0f mm, and the prompt says %s" % [height_at(lawn, Vector2(0.9, 2)) * 1000, main._prompt.text.c_escape()])
	# Half of the lawn, and straight through a flower bed.
	Engine.time_scale = 6.0 if DisplayServer.get_name() == "headless" else 2.0  # drawing, it has half the frames
	await mow_lawn(lawn, 0.3)
	Engine.time_scale = 1.0
	await push(lawn, Vector2(-3.1, -1.6), Vector2(-3.1, 2.2))
	var gone := 34 - lawn.alive()
	check(gone >= 3 and main._toast.text.contains("Greta has seen it"), "through the bed it takes %d roses: %s" % [gone, main._toast.text])
	face(lawn.global_transform * Vector3(-3.1, 0, 0.4))
	await shot("jobs_3_mishap")
	# She asks before she takes half a lawn for a whole one.
	var before := bank.money
	var mood: float = hood.mood.greta
	var t := await talk("greta")
	check(j.on and t.contains("F again") and bank.money == before, "she asks first: " + t)
	await tap(KEY_F)
	var paid := bank.money - before
	check(not j.on and paid > 0.5 and paid < hood.price(j) * 0.4, "for that she pays %s of %s: %s" % [Bank.dollars(paid), Bank.dollars(hood.price(j)), main._toast.text])
	check(hood.mood.greta < mood - 0.1, "and likes the player less: %.2f, then %.2f" % [mood, hood.mood.greta])
	check(hood.grudge("greta", "flowers").get("text", "").contains("%d of my roses" % gone), "she'll remember: %s" % [hood.memories.greta])
	await wait(0.2)
	check(main.player.held == null and mower.global_position.distance_to(mower.home.origin) < 0.01, "the mower is back at the wall")

	# All of it is still so after loading.
	var mown := lawn.mown()
	main.save()
	hood.mood.greta = 0.9
	hood.memories.greta = []
	lawn.let_grow()
	lawn.plant()
	main._load()
	await wait(0.3)
	check(absf(lawn.mown() - mown) < 0.02 and 34 - lawn.alive() == gone, "after loading %.0f %% is still mown and %d roses are gone" % [lawn.mown() * 100, 34 - lawn.alive()])
	check(hood.mood.greta < 0.45 and hood.grudges("greta").size() == 1, "and she hasn't forgotten")
	page = await open_page()
	check(words(page).contains("You mowed down %d of my roses" % gone) and words(page).contains(Neighbourhood.feeling(hood.mood.greta)), "it's on the page as well")
	await shot("jobs_4_memory")
	await close_page()

	# The grass comes back, the roses too, and she asks again.
	check(not j.offered(), "right after mowing she has nothing to mow")
	j.rest = 0.0
	lawn.grow(3600.0)
	await wait(0.1)
	lawn.plant()
	check(j.offered() and j.ask().contains("this time"), "an hour later she has: " + j.ask())


func mow() -> void:
	var bank: Bank = main.bank
	var j := hood.job("mow", "greta")
	var lawn: Lawn = j.lawn
	var mower: Mower = j.mower
	hood.remember("greta", "flowers", true, "You mowed down 7 of my roses.")
	hood.feel("greta", -0.25)
	stand(mower.global_position + Neighbourhood.house("greta").basis.z * 1.5)
	face(mower.global_position + Vector3(0, 0.3, 0))
	await wait(0.2)
	await tap(KEY_E)
	await wait(0.3)
	check(j.on and main._toast.text.contains("are you mowing"), "taking the mower says yes too: " + main._toast.text)
	Engine.time_scale = 6.0 if DisplayServer.get_name() == "headless" else 2.0  # drawing, it has half the frames
	await mow_lawn(lawn)
	Engine.time_scale = 1.0
	check(lawn.mown() > 0.92 and lawn.alive() == 34, "now %.1f %% is mown, and %d of 34 roses stand" % [lawn.mown() * 100, lawn.alive()])
	stand(lawn.global_transform * Vector3(4.5, 0, 5.0))
	face(lawn.global_transform * Vector3(-1.5, 0, -1.0))
	await shot("jobs_5_mown")
	var before := bank.money
	var mood: float = hood.mood.greta
	var price := hood.price(j)
	var t := await talk("greta")
	check(is_equal_approx(bank.money - before, price), "she pays all of it, %s: %s" % [Bank.dollars(bank.money - before), t])
	check(hood.mood.greta > mood + 0.1 and hood.grudges("greta").is_empty(), "and has forgiven: %.2f, then %.2f, %s" % [mood, hood.mood.greta, hood.memories.greta[0].text])
	await shot("jobs_6_paid")

	# Flowers help too, where something is to be made good.
	hood.remember("mo", "flowers", true, "You mowed down 5 of my sunflowers.")
	hood.feel("mo", -0.2)
	mood = hood.mood.mo
	before = bank.money
	await open_page()
	await desk_click(link("Send flowers"))
	await wait(0.6)
	check(is_equal_approx(before - bank.money, Neighbourhood.FLOWERS) and hood.mood.mo > mood and link("Send flowers") == null, "a bunch of flowers for %s: %.2f, then %.2f" % [Bank.dollars(before - bank.money), mood, hood.mood.mo])
	await close_page()


# ---- gadgets with a fault

## Every gadget as it was made, and with each of its faults: only the good one passes its owner's try.
func gadgets() -> void:
	const Repair := preload("res://scripts/jobs/job_repair.gd")
	var all := []
	var i := 0
	for what: String in Repair.GADGETS:
		var g: Dictionary = Repair.GADGETS[what]
		for k in range(-1, g.faults.size()):
			var j := Repair.new()
			j.hood = hood
			j.who = "mo"
			j.on = true
			j.position = Vector3(-8 + (i % 6) * 1.2, 0, 24 + i / 6 * 1.2)
			main.world.add_child(j)
			j.what = what
			j.fault = maxi(k, 0)
			j.begin()
			if k < 0:  # as it was made
				j.board.parts = []
				j.board.wires = []
				for d in g.parts:
					j.board.add_part(d.duplicate())
				for w in g.wires:
					j.board.add_wire(Vector2i(w[0], w[1]), Vector2i(w[2], w[3]), w[4])
			check(j.board.parts.size() == g.parts.size() and j.board.wires.size() >= g.wires.size() - 1, "%s: everything fits on its board" % g.name) if k < 0 else null
			all.append([j, k, g])
			i += 1
	await wait(2.0)
	var left := [all.size()]
	for a in all:
		_judge_one(a, left)
	await until(func(): return left[0] == 0, 20)
	for a in all:
		var said: String = a[2].name if a[1] < 0 else "%s, %s" % [a[2].name, a[2].faults[a[1]][0]]
		check(a.size() > 3 and (a[3] == 1.0 if a[1] < 0 else a[3] < 1.0), "%s: %s" % [said, a[3] if a.size() > 3 else "never tried"])


func _judge_one(a: Array, left: Array) -> void:
	a.append(await a[0].call("try_" + a[2]["try"]))
	left[0] -= 1


## One of them from the first word to the money: taken at the door, tried unmended, mended, brought back.
func repair() -> void:
	var j := hood.job("repair", "greta")
	hood.job("mow", "greta").rest = 9999.0  # one thing at a time
	var t := await talk("greta")
	check(t.contains("reading lamp") and t.contains("F again"), "Greta has something to mend: " + t)
	await tap(KEY_F)
	await need(j.on and j.board != null, "a second F says yes")
	var b: ProtoBoard = j.board
	await shot("jobs_7_gadget")
	stand(b.global_position + Neighbourhood.house("greta").basis.z * 0.9 - Vector3(0, b.global_position.y, 0))
	await wait(0.2)
	face(b.global_position)
	await wait(0.2)
	await tap(KEY_E)
	await need(main.player.held == b, "E picks it up from the table: " + b.title)
	var before: float = main.bank.money
	t = await talk("greta")
	check(t.contains("try it"), "she tries it: " + t)
	await wait(2.2)
	check(j.on and main.bank.money == before and main._toast.text.contains("My guess") and j.how().contains("hint"), "unmended it doesn't work, and there is a hint: " + main._toast.text)
	# Into the garage's saved state and back, in the hands.
	main.save()
	main._load()
	await wait(0.5)
	b = j.board
	await need(b != null and b in main.boards and b.title == "Greta's reading lamp", "after loading it is still the same gadget")
	main.player.held = null
	b.put_down(Vector3(0.1, World.BENCH_TOP + 0.003, -2.35), 0.0)
	stand(Vector3(0.1, 0, -1.6))
	face(b.global_position)
	await wait(0.2)
	await tap(KEY_F)
	await wait(0.4)
	check(main._editor.visible and main._editor.board == b, "on the bench F opens it")
	await shot("jobs_8_bench")
	var led: Dictionary = b.parts.filter(func(d): return d.kind == "led")[0].duplicate()
	b.remove(led.id)
	b.add_part({"kind": "led", "c": led.c2, "y": led.y2, "c2": led.c, "y2": led.y, "color": led.color})
	await tap(KEY_ESCAPE)
	await tap(KEY_ESCAPE) if main.mode != "walk" else null
	await wait(0.3)
	main.player.pick_up(b)
	var price := hood.price(j)
	var boards: int = main.boards.size()
	await talk("greta")
	await until(func(): return not j.on, 5)
	check(not j.on and is_equal_approx(main.bank.money - before, price), "mended, she pays %s: %s" % [Bank.dollars(main.bank.money - before), main._toast.text])
	check(main.player.held == null and main.boards.size() == boards - 1 and hood.memories.greta.any(func(m): return m.id == "repair"), "she keeps it, and remembers who mended it")
	# Whoever keeps parts of it isn't thanked for it.
	j.rest = 0.0
	hood.take(j)
	await wait(0.5)
	check(j.missing().is_empty(), "next there is a %s, with all its parts" % j.g().name)
	j.board.remove(j.board.parts.filter(func(d): return d.kind == "led")[0].id)
	check(j.missing() == ["LED"], "a missing part is noticed: %s" % [j.missing()])


# ---- a greenhouse

func greenhouse() -> void:
	var j := hood.job("greenhouse", "priya")
	var g: Greenhouse = j.house
	check(j.offered() and absf(Game.air(g.global_position + Vector3(0, 1, 0)) - g.warm) < 0.01 and g.keeper == null, "Priya's greenhouse has an air of its own: %.0f degrees" % g.warm)
	var t := await talk("priya")
	check(t.contains("chillies want"), "she asks: " + t)
	await tap(KEY_F)
	check(j.on, "yes")
	# The ready-made board with the real sketch, on its battery.
	var b: ProtoBoard = main.add_board()
	b.put_down(World.BENCH_AT + Vector3(0, World.BENCH_TOP + 0.003, 0), 0.0)
	Builds.lay(b, "Greenhouse keeper")
	var chip: int = b.chips()[0].id
	b.plug(chip, main.laptop)
	b.sim.set_usb(chip, true)
	await wait(0.5)
	b.sim.flash(chip, ProjectSettings.globalize_path("res://../build/examples/greenhouse"), "greenhouse", Paths.boot_app0())
	await b.flashed
	var soil: int = b.parts.filter(func(d): return d.kind == "soil")[0].id
	var box: int = b.parts.filter(func(d): return d.kind == "switchbox")[0].id
	check(await until(func(): return b.logs.get(chip, "").contains("soil:") and int(b.looks[box].level) & 4 != 0, 15), "in dry air it wants to pump: %s" % b.logs.get(chip, "").right(40).c_escape())
	b.hand = "soil"
	check(await until(func(): return int(b.looks[box].level) & 4 == 0, 8), "in water it doesn't: %s" % b.logs.get(chip, "").right(40).c_escape())
	b.hand = ""
	main.open_bench(b)
	await wait(0.6)
	await shot("jobs_9_keeper")
	main._editor.close()
	main._set_mode("walk")
	b.unplug(chip)
	check(g.keeper == null, "in the garage it moves nothing in the greenhouse")
	# Over to the greenhouse, onto the bench at the back.
	main.player.pick_up(b)
	stand(g.to_global(Vector3(0, 0, 0.3)))
	face(g.to_global(Vector3(-0.1, 0.86, -1.2)))
	await wait(0.4)
	await shot("jobs_10_greenhouse")
	await tap(KEY_E)
	check(await until(func(): return g.keeper == b, 5), "on the bench in the greenhouse it takes over, at %s" % g.to_local(b.global_position))
	check(j.judge().get("wait", "").contains("two minutes"), "she wants to watch it: %s" % j.judge().get("wait", ""))
	# Two minutes with sun and clouds, a little faster.
	var used := {}
	var hot := [99.0, 0.0]
	var saw := []
	Engine.time_scale = 3.0
	await until(func():
		used.merge(g.on.duplicate().keys().filter(func(k): return g.on[k]).reduce(func(d, k): d[k] = true; return d, {}))
		hot[0] = minf(hot[0], g.warm)
		hot[1] = maxf(hot[1], g.warm)
		if saw.size() < g.record.size():
			saw.append("%.0f/%.0f" % [g.warm, g.soil * 100])
		return g.record.size() == Greenhouse.LONG, 70)
	Engine.time_scale = 1.0
	print("  every five seconds, degrees and wetness: ", " ".join(saw))
	check(used.size() == 3, "it used %s" % [used.keys()])
	check(g.share() > 0.85, "right for %d %% of the time, between %.0f and %.0f degrees" % [roundi(g.share() * 100), hot[0], hot[1]])
	await shot("jobs_11_at_work")
	var before: float = main.bank.money
	var price := hood.price(j)
	t = await talk("priya")
	check(not j.on and main.bank.money - before > price * 0.9, "she pays %s of %s: %s" % [Bank.dollars(main.bank.money - before), Bank.dollars(price), t])
	# It goes on, and pays a little more later.
	j.kept = j.KEEP - 0.5
	before = main.bank.money
	check(await until(func(): return main.bank.money > before, 20), "the board stays, and brings a share of the harvest")
	main.save()
	var wet := g.soil
	g.soil = 0.0
	main._load()
	await wait(1.0)
	check(absf(g.soil - wet) < 0.05 and await until(func(): return g.keeper != null, 8), "after loading it goes on working")
	# Without water the plants wither, and she says so.
	b = g.keeper
	b.remove(b.parts.filter(func(d): return d.kind == "soil")[0].id)
	g.health = 0.05
	j.on = true
	g.record = []
	for i in Greenhouse.LONG:
		g.record.append(0.1)
	g.health = 0.05
	var r: Dictionary = j.judge()
	check(r.share == 0.0 and r.bad[1].contains("wither"), "withered chillies are remembered: " + r.says)


# ---- a cat

## Mo's rolls: a belt with its sketch serves them one at a time, one that doesn't stop drops them, and one without a sketch stands still.
func rolls() -> void:
	var j := hood.job("rolls", "mo")
	for o in ["mow", "repair"]:
		hood.job(o, "mo").rest = 9999.0
	var t := await talk("mo")
	check(t.contains("warm rolls"), "Mo asks: " + t)
	await tap(KEY_F)
	check(j.on and j.belt().is_empty() and "to the right of Mo's door" in j.how(), "yes. " + j.how())
	main.bank.free_parts = true
	var v := Vehicles.of(main)
	var f := v.make("Conveyor belt")
	main.player.pick_up(f)
	stand(j.to_global(j.COUNTER + Vector3(-0.1, 0, 1.2)))
	face(j.to_global(j.COUNTER + Vector3(0, j.TOP, 0.02)))
	await wait(0.4)
	await tap(KEY_E)
	await wait(1.5)
	check(f.global_position.y > 0.7 and not f.moving() and not j.belt().is_empty(), "it stands on the counter, %.2f m up" % f.global_position.y)
	stand(j.to_global(j.COUNTER + Vector3(-0.3, 0, 1.0)))
	face(j.to_global(j.COUNTER + Vector3(0, 0.75, 0)))
	check(await until(func(): return j.results.size() == 1, 25.0) and not j.results[0] and "doesn't bring" in j.why, "without a sketch: " + j.why)
	var chip: int = f.board.chips()[0].id
	f.board.sim.set_usb(chip, true)
	await wait(0.5)
	f.board.sim.flash(chip, ProjectSettings.globalize_path("res://../build/examples/conveyor"), "conveyor", Paths.boot_app0())
	await f.board.flashed
	j.results = []
	check(await until(func(): return j.results.size() >= 1, 20.0) and j.results[-1], "with the sketch the first one is served: %s %s" % [j.results, j.why])
	await until(func(): return j._roll != null and j._still > 0.5 and j._age > 1.5, 10.0)
	await shot("rolls_served")
	check(await until(func(): return j.results.size() == j.ROLLS, 60.0), "Mo tries five")
	check(j.results.count(true) == j.ROLLS, "all of them were served: %s %s" % [j.results, j.why])
	var had: float = main.bank.money
	t = await talk("mo")
	check(t.contains("best gadget") and main.bank.money > had + 40.0, "Mo pays: " + t)
	check(not j.on and j._roll == null and not j.offered(), "and that is it for now")
	# Another day, with an eye that nobody asks: the belt never stops.
	j.rest = 0.0
	hood.take(j)
	var eye: Dictionary = f.board.parts.filter(func(d): return d.kind == "ireye")[0]
	f.board.wires = f.board.wires.filter(func(w): return w.color != "green")
	f.board.rebuild()
	check(await until(func(): return j.results.size() >= 1, 20.0) and not j.results[0] and "fell off at the end" in j.why, "without the eye's wire: %s" % j.why)
	print("  ", eye.kind, " ", j.judge())
	hood.give_back(j)
	check(not j.on and j.offered(), "given back, Mo asks again")


func cat() -> void:
	var j := hood.job("cat", "priya")
	hood.job("greenhouse", "priya").rest = 9999.0  # one thing at a time
	var ohm: Cat = j.cat
	var net: Network = main.network
	var bowl: Vector3 = j.to_global(j.BOWL)
	check(net.servers(900001).is_empty() and not net.sources.any(func(s): return s.ssid == "priya"), "her Wi-Fi is off as long as nobody needs it")
	var t := await talk("priya")
	check(t.contains("Ohm swears"), "she asks: " + t)
	await tap(KEY_F)
	check(j.on, "yes")
	await wait(1.0)
	check(net.sources.any(func(s): return s.ssid == "priya") and net.servers(900001).has("server"), "her guest Wi-Fi and her server are on")
	check(not net.gear().any(func(g): return g.ssid == "priya"), "but her boxes aren't among those the player can plug cables into")
	# The ready-made board with the real sketch.
	var b: ProtoBoard = main.add_board()
	b.put_down(World.BENCH_AT + Vector3(0, World.BENCH_TOP + 0.003, 0), 0.0)
	Builds.lay(b, "Cat watcher")
	var chip: int = b.chips()[0].id
	b.plug(chip, main.laptop)
	b.sim.set_usb(chip, true)
	await wait(0.5)
	b.sim.flash(chip, ProjectSettings.globalize_path("res://../build/examples/cat_watch"), "cat_watch", Paths.boot_app0())
	await b.flashed
	b.unplug(chip)
	# Over to the bowl, and down on the ground next to it with E.
	main.player.pick_up(b)
	stand(bowl + Vector3(0.7, 0, 1.2))
	await wait(0.3)
	face(bowl + Vector3(0.45, 0, 0.1))
	await wait(0.3)
	await tap(KEY_E)
	check(main.player.held == null and b.global_position.distance_to(bowl) < 1.2, "the board stands %.1f m from the bowl" % b.global_position.distance_to(bowl))
	check(await until(func(): return j.listening(), 25), "it finds her Wi-Fi and her server: %s" % [b.logs.get(chip, "").right(60).c_escape()])
	j._next = 0.0
	stand(bowl + Vector3(1.5, 0, 6.5))
	await wait(0.2)
	face(bowl)
	check(await until(func(): return ohm.speed > 0.0 and ohm.position.z > 4.6, 12), "Ohm comes out of his flap")
	await until(func(): return ohm.speed == 0.0 and ohm.out, 8)
	check(ohm.position.distance_to(j.BOWL) < 0.35, "and stops at his bowl")
	stand(bowl + Vector3(0.9, 0, 1.4))
	await wait(0.2)
	face(bowl + Vector3(0, 0.15, 0))
	main.player.velocity = Vector3.ZERO
	await wait(0.3)
	await shot("jobs_12_ohm")
	stand(bowl + Vector3(1.5, 0, 6.5))
	await wait(0.2)
	face(bowl)
	check(main._toast.text.contains("There he is"), "her phone rings: " + main._toast.text)
	# Two more visits, a little sooner than he would like.
	for k in [2, 3]:
		await until(func(): return j.visits.size() == k - 1, 20)
		j._next = maxf(9.0, 0.0)
		await until(func(): return j.visits.size() == k, 40)
	check(j.visits == [true, true, true] and j.alarms == 0, "three visits, three messages: %s, %d for nothing" % [j.visits, j.alarms])
	await shot("jobs_13_watch")
	# Somebody else in front of the sensor is a false alarm. The pause of the sketch has to be over.
	stand(bowl + Vector3(0.5, 0, 3.0))
	j._next = 90.0
	for k in 12:
		face(main.player.global_position + Vector3(6 if k % 2 else -6, 1.6, 0))
		press(KEY_W)
		await until(func(): return j.alarms > 0, 1.2)
		press(KEY_W, false)
		if j.alarms > 0:
			break
		await wait(0.6)
	check(j.alarms > 0, "walking past it is a message for nothing: " + main._toast.text)
	j.alarms = 0
	var before: float = main.bank.money
	var price := hood.price(j)
	main.save()
	j.visits = []
	main._load()
	await wait(0.3)
	check(j.on and j.visits.size() == 3, "all of that is still known after loading")
	t = await talk("priya")
	check(not j.on and is_equal_approx(main.bank.money - before, price), "she pays %s: %s" % [Bank.dollars(main.bank.money - before), t])
	await wait(0.6)
	check(not net.sources.any(func(s): return s.ssid == "priya") and hood.memories.priya.any(func(m): return m.id == "cat"), "her Wi-Fi is off again, and she remembers it")


# ---- the same cat, in pictures

func eating() -> void:
	var j := hood.job("cat", "priya")
	hood.job("greenhouse", "priya").rest = 9999.0
	j.done = 1  # she knows when he eats
	var ohm: Cat = j.cat
	var bowl: Vector3 = j.to_global(j.BOWL)
	var t := await talk("priya")
	check(t.contains("I'd love to see it"), "now she wants to see him: " + t)
	await tap(KEY_F)
	check(j.on and j.pictures(), "yes")
	var b := await filmer(j)
	var chip: int = b.chips()[0].id
	var side: Vector3 = j.global_basis * Vector3(0.75, 0, 0.35)
	aim_board(b, j, side)  # first it looks the other way
	stand(bowl + Vector3(1.6, 0, 3.5))
	face(bowl)
	check(j.how().contains("Live camera"), "how it is done: " + j.how())
	check(await until(func(): return j.screen.live(), 45), "her screen opens the board's page, and the picture is on it: " + j.how())
	await send_him(j)
	await until(func(): return j.visits.size() == 1, 25)
	check(j.visits.size() == 1 and j._worth(j.visits[0]) == 0.0, "the camera looked the other way, so she saw nothing: " + j.how())
	aim_board(b, j, -side)
	await wait(0.5)
	stand(bowl + Vector3(0.6, 0, 1.5))
	face(j.screen.global_position)
	await wait(0.3)
	await send_him(j)
	await until(func(): return ohm.eats(), 12)
	await wait(1.5)
	await shot("jobs_14_screen")
	check(j._saw.get("live", 0) > 4 and main._toast.text.contains("on my screen"), "there he is: " + main._toast.text)
	stand(bowl + Vector3(1.6, 0, 3.5))
	await until(func(): return j.visits.size() == 2, 15)
	check(j._worth(j.visits[1]) == 1.0, "she saw the whole meal: %s" % j.visits[1])

	# For the next one a camera from the shop films as well, until somebody stands in the way of the board.
	var cam := Cameras.of(main).add_cam("cam_action")
	cam.put_down(bowl + j.global_basis * Vector3(-0.1, 0, 0.8), 0.0)
	var to: Vector3 = bowl + Vector3(0, 0.15, 0) - cam.global_position
	cam.put_down(cam.global_position, atan2(-to.x, -to.z))
	cam.record()
	await wait(0.3)
	b.set_input(chip, 1.4)  # and the board's looks up into the sky
	await send_him(j)
	await until(func(): return j.visits.size() == 3, 25)
	var name_: String = cam.eye.film.id
	check(j.visits[2].get("live", 0.0) == 0.0 and j.visits[2].get(name_, 0.0) == 1.0, "the third meal is only on film: %s" % j.visits[2])
	check(j.judge().get("wait", "").contains("still recording") and j._worth(j.visits[2]) == 0.0, "she can't watch it yet: " + j.judge().get("wait", ""))
	cam.stop()
	check(Film.find(name_).seen().has("cat") and Channel.POINTS.cat > 0.0, "the film knows that a cat is in it")
	check(j._worth(j.visits[2]) == 1.0, "now she can: " + j.how())
	main.save()
	var were: Array = j.visits.duplicate(true)
	j.visits = []
	main._load()
	await wait(0.3)
	check(j.on and j.pictures() and JSON.stringify(j.visits) == JSON.stringify(were), "all of that is still known after loading")
	# Two of three are worth two thirds, and she asks first.
	var r: Dictionary = j.judge()
	check(absf(r.share - 2.0 / 3.0) < 0.02 and r.sure.contains("67 %"), "she pays for what is in the pictures: " + r.sure)
	j.visits[0] = {"live": 1.0}
	var before: float = main.bank.money
	var price := hood.price(j)
	t = await talk("priya")
	check(not j.on and is_equal_approx(main.bank.money - before, price), "for three good ones all of %s: %s" % [Bank.dollars(main.bank.money - before), t])
	await wait(0.5)
	check(not j.screen.visible and main.network.guests.is_empty() and not j.pictures(), "her screen goes dark, and next time she wants messages again")


## Ohm comes now, and not again by himself.
func send_him(j: Job) -> void:
	await until(func(): return not j.cat.out and not j._open, 25)
	j._next = 0.0
	await until(func(): return j.cat.out, 5)
	j._next = 999.0


## The ready-made board with the camera and the real sketch, running on its battery.
func filmer(_j: Job) -> ProtoBoard:
	var b: ProtoBoard = main.add_board()
	b.put_down(World.BENCH_AT + Vector3(0, World.BENCH_TOP + 0.003, 0), 0.0)
	Builds.lay(b, "Live camera")
	var chip: int = b.chips()[0].id
	b.plug(chip, main.laptop)
	b.sim.set_usb(chip, true)
	await wait(0.5)
	b.sim.flash(chip, ProjectSettings.globalize_path("res://../build/examples/cat_camera"), "cat_camera", Paths.boot_app0())
	await b.flashed
	b.unplug(chip)
	return b


## Puts the board beside the bowl, turned so that its camera looks that way.
func aim_board(b: ProtoBoard, j: Job, way: Vector3) -> void:
	var now := -b._bit(b.chips()[0].id, "lens").global_basis.z
	b.put_down(j.to_global(j.BOWL) + j.global_basis * Vector3(0.75, 0.012, 0.35), b.global_rotation.y + Vector2(way.x, way.z).angle_to(Vector2(now.x, now.z)))


## Only pictures: Ohm at his bowl, and on her screen.
func eating_look() -> void:
	var j := hood.job("cat", "priya")
	j.done = 1
	j.on = true
	j.begin()
	j._next = 999.0
	var bowl: Vector3 = j.to_global(j.BOWL)
	var b := await filmer(j)
	aim_board(b, j, j.global_basis * Vector3(-0.75, 0, -0.35))
	j.cat.come()
	j.cat._at = 9.0
	stand(bowl + Vector3(1.0, 0, 1.6))
	face(bowl + Vector3(0.1, 0.5, 0))
	await until(func(): return j.cat.eats(), 20)
	j.cat._eating = 999.0
	await need(await until(func(): return j.screen.live(), 150), "her screen has a picture")
	await wait(4.0)
	await shot("jobs_15_filmed")
	stand(j.to_global(j.SCREEN) + j.global_basis.z * 0.9)
	face(j.screen.global_position)
	await wait(2.0)
	await shot("jobs_16_screen")
