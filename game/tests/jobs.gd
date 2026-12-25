extends "res://tests/kit.gd"
## The neighbours and the work they have. In parts, each a run of its own:
##   HH_PART=mishap    half a lawn mown by hand, straight through the roses, and what Greta remembers of it
##   HH_PART=mow       the whole lawn, and all is well again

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
	var up := true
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
		for s: Vector2 in lines:
			if up:
				await push(l, Vector2(at, s.x), Vector2(at, s.y))
			else:
				await push(l, Vector2(at, s.y), Vector2(at, s.x))
		up = not up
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
