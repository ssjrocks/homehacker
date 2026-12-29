extends "res://tests/kit.gd"
## Mining: the bill, the heat, the fan in the wall with a real sketch, the noise, and a garage from before all that.
##   HH_PART=bill   the meter, a bill that is paid, one that isn't, the market, and what the Miner program says
##   HH_PART=heat   machines slow down in a hot garage, and a thermostat with a real sketch keeps them cool and quiet
##   HH_PART=old    a garage saved before there were bills
##   HH_PART=price  cheap and dear hours, the meter's own page, and a board with a real sketch that mines only while power is cheap

var power: Power
var mint: Mint


func steps() -> void:
	power = Power.of(main)
	mint = main.mint
	await call(OS.get_environment("HH_PART") if OS.get_environment("HH_PART") else "bill")


func stand(at: Vector3) -> void:
	main.player.global_position = Vector3(at.x, 0.02, at.z)
	main.player.velocity = Vector3.ZERO


func add(model: String, at: Vector3, on := true) -> Miner:
	var m: Miner = main.add_miner(model)
	m.put_down(at, 0.0)
	m.mining = on
	return m


func miner_page() -> AppMiner:
	main.open_laptop(main.laptop)
	main.laptop.desk.show_app("Miner")
	await wait(0.6)
	return main.laptop.desk.miner


func bill() -> void:
	var bank: Bank = main.bank
	bank.money = 100.0
	stand(Vector3(-2.0, 0, 1.6))
	await wait(0.3)
	face(Vector3(-3.5, 1.5, 1.7))
	await wait(0.4)
	await shot("mining_1_wall")
	await tap(KEY_F)
	check(main._toast.text.begins_with("0 W just now"), "F reads the meter: " + main._toast.text)
	face(Vector3(-3.5, 1.95, 2.35))
	await wait(0.2)
	await tap(KEY_F)
	check(main._toast.text.contains("switch box"), "and asks how the fan runs: " + main._toast.text.left(60))
	var rig := add("miner_rig", Vector3(1.9, 0.02, 0.4), false)
	stand(Vector3(1.9, 0, 1.6))
	face(Vector3(1.9, 0.2, 0.4))
	await wait(0.2)
	await tap(KEY_F)
	check(rig.mining, "F switches the rig on")
	await wait(1.0)
	check(main._toast.text.contains("makes a power bill") and power.told, "the first time it is explained: " + main._toast.text.left(70))
	power.clock = PowerPrice.START  # in the middle of an hour
	var before := power.used
	var t0 := Time.get_ticks_msec()
	await wait(3.0)
	var rate := (power.used - before) / (Time.get_ticks_msec() - t0) * 60000.0
	check(absf(rate - 1250 * power.price() * 60.0) < 0.35 and bank.money == 100.0, "the meter counts %s a minute, and nothing is paid yet" % Bank.dollars(rate))
	power.left = 0.2
	var sum := power.used
	check(await until(func(): return bank.money < 100.0, 3), "after five minutes there is a bill: " + main._toast.text)
	check(absf(100.0 - bank.money - sum) < 0.05 and rig.mining and power.used < 0.05, "of what was on the meter, and mining goes on")

	# The market.
	bank.coins = 234.0
	mint.price = 5.0
	var app := await miner_page()
	check(app._bill.text.begins_with("Power bill so far") and app._noise.text.contains("Mo's window"), "the program knows it all: %s / %s / %s" % [app._bill.text, app._heat.text, app._noise.text])
	await shot("mining_2_program")
	var had := bank.money
	mint.price = 5.0
	await desk_click(app._ten)
	var ten := bank.money - had
	check(ten > 40.0 and ten < 60.0 and bank.coins > 223.0, "ten coins bring %s" % Bank.dollars(ten))
	had = bank.money
	mint.price = 5.0
	await desk_click(app._sell)
	check(bank.coins < 0.2 and bank.money - had > 500.0 and bank.money - had < 950.0 and mint.price < 3.0, "all the others %s, and the price falls to %s" % [Bank.dollars(bank.money - had), Bank.dollars(mint.price)])

	# A bill nobody can pay.
	bank.money = 1.0
	bank.coins = 0.0
	power.used = 8.0
	power.left = 0.1
	check(await until(func(): return power.owed > 0.0, 3), "a bill without the money for it: " + main._toast.text)
	check(not rig.mining and bank.money == 1.0, "mining stops, and the last dollar isn't taken")
	mint.toggle(rig)
	check(not rig.mining and main._toast.text.contains("until the last bill is paid"), "nothing goes on again: " + main._toast.text)
	await wait(0.6)
	check(app._bill.text.contains("isn't paid"), app._bill.text)
	await shot("mining_3_unpaid")
	main.save()
	power.owed = 0.0
	main._load()
	await wait(0.3)
	check(power.owed > 7.9 and bank.money == 1.0, "after loading it is still owed, and hasn't grown: %s" % Bank.dollars(power.owed))
	bank.earn(20.0, "test")
	await wait(0.6)
	check(power.owed == 0.0 and absf(bank.money - 13.0) < 0.05, "money comes in, the bill pays itself: %s" % main._toast.text)
	var again: Miner = main.miners[0]
	mint.toggle(again)
	check(again.mining, "and the power is back")
	# A big one comes before it is too big.
	bank.money = 30.0
	bank.coins = 0.0
	power.used = 29.5
	check(await until(func(): return power.used < 1.0, 3) and power.owed == 0.0 and bank.money < 1.0, "a large bill comes early, while it can still be paid")
	await tap(KEY_ESCAPE)
	again.put_down(Vector3(0, 0.02, 30), 0.0)
	await wait(0.6)
	check(not again.mining and main._toast.text.contains("No socket"), "out in the field there is no socket")
	check(is_equal_approx(mint.speed(main.laptop), 1.0) and power.reaches(main.laptop), "a laptop has its battery")
	# The 3D printer and the scooter still get their power while a bill is open.
	bank.money = 1.0
	power.owed = 8.0
	power.used = 3.0
	power.left = 0.01
	check(await until(func(): power.draw(100.0); return power.owed != 8.0, 3) and absf(power.owed - 11.0) < 0.05 and bank.money == 1.0, "what they use comes on top of it: %s" % Bank.dollars(power.owed))


func heat() -> void:
	main.bank.money = 500.0
	power.told = true
	var rigs := [add("miner_rig", Vector3(1.9, 0.02, 0.4)), add("miner_rig", Vector3(1.9, 0.02, 1.1)), add("miner_rig", Vector3(1.9, 0.02, 1.8))]
	Engine.time_scale = 6.0
	await until(func(): return mint.speed(rigs[0]) < 0.75, 40)
	await wait(6.0)
	Engine.time_scale = 1.0
	var hot := Game.temperature + Game.garage_heat
	var slow := mint.totals()
	check(hot > 38.0 and hot < 60.0 and slow.x < 3 * 195 * 0.85, "three rigs: %.0f degrees, and they do %.0f instead of 585 MH/s" % [hot, slow.x])
	var loud := power.heard("mo")
	check(loud > Power.bears("mo"), "Mo hears %.0f dB" % loud)
	var hood := Neighbourhood.of(main)
	var mood: float = hood.mood.mo
	power._angry.mo = Power.PATIENCE - 0.5
	check(await until(func(): return hood.grudge("mo", "noise").size() > 0, 4), "after a while he says so: " + main._toast.text)
	check(hood.mood.mo < mood and hood.mood.greta >= 0.5, "and likes it less, %.2f instead of %.2f" % [hood.mood.mo, mood])
	var app := await miner_page()
	check(app._heat.text.contains("3 machines are slowed down") and app._heat.text.contains("Thermostat") and app._noise.text.contains("too much"), "the program says what helps: " + app._heat.text)
	await shot("mining_4_hot")
	main._set_mode("walk")

	# The ready-made board with the real sketch.
	var b: ProtoBoard = main.add_board()
	b.put_down(World.BENCH_AT + Vector3(0, World.BENCH_TOP + 0.003, 0), 0.0)
	Builds.lay(b, "Thermostat")
	var chip: int = b.chips()[0].id
	b.plug(chip, main.laptop)
	b.sim.set_usb(chip, true)
	await wait(0.5)
	b.sim.flash(chip, ProjectSettings.globalize_path("res://../build/examples/thermostat"), "thermostat", Paths.boot_app0())
	await b.flashed
	b.unplug(chip)
	check(await until(func(): return power.fan.on, 15), "a thermostat with a real sketch runs the fan in the wall, at %.0f degrees" % (Game.temperature + Game.garage_heat))
	stand(Vector3(0.6, 0, 1.4))
	face(Vector3(-3.5, 1.6, 1.0))
	await wait(1.0)
	await shot("mining_5_fan")
	Engine.time_scale = 4.0
	await wait(80.0)
	Engine.time_scale = 1.0
	var cool := Game.temperature + Game.garage_heat
	var fast := mint.totals()
	check(cool < hot - 8.0 and fast.x > slow.x * 1.15, "now it is %.0f degrees, and they do %.0f MH/s" % [cool, fast.x])
	var won := (fast.x - slow.x) * Mint.PER_HASH * 60.0 * Mint.FAIR - (fast.y + WallFan.WATTS - slow.y) * Mint.POWER * 60.0
	check(won > 3.0, "the fan brings %s a minute more than it costs" % Bank.dollars(won))
	check(power.heard("mo") <= Power.bears("mo") and power.heard("mo") < loud - 3.0, "and Mo hears %.0f dB" % power.heard("mo"))
	power._quiet.mo = Power.PATIENCE
	await wait(0.6)
	check(hood.grudge("mo", "noise").is_empty() and hood.mood.mo > mood - 0.02, "after a while of that he has forgiven it: " + hood.memories.mo[-1].text)
	# It stops by itself when there is nothing left to cool.
	for r in rigs:
		r.mining = false
	Engine.time_scale = 4.0
	check(await until(func(): return not power.fan.on, 90), "with the rigs off it stops again, at %.0f degrees" % (Game.temperature + Game.garage_heat))
	Engine.time_scale = 1.0

	# A motor with a propeller next to a machine does its bit too.
	Game.garage_heat = 24.0
	var there := mint.speed(rigs[0])
	b.looks[999] = {"level": 12.0}
	b.parts.append({"id": 999, "kind": "motor"})
	b.global_position = rigs[0].global_position + Vector3(0.4, 0.2, 0)
	check(mint.speed(rigs[0]) > there + 0.1, "a propeller close by helps as well: %d %%, then %d %%" % [there * 100, mint.speed(rigs[0]) * 100])


func old() -> void:
	main.bank.money = 40.0
	add("miner_box", Vector3(1.9, 0.02, 0.4))
	add("miner_stick", Vector3(2.4, 0.02, 0.4))
	main.save()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file()))
	check(d.addons.erase("power"), "a garage from before there were bills, with %d machines on" % d.miners.size())
	var f := FileAccess.open(Paths.save_file(), FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	var again: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await wait(2.0)
	var p := Power.of(again)
	check(again.miners.size() == 2 and again.miners.all(func(m): return m.mining), "the machines go on mining")
	check(again.bank.money == 40.0 and p.used < 0.2 and p.owed == 0.0 and p.left > 290.0, "no bill waits: %s on the meter, the first comes in %.0f seconds" % [Bank.dollars(p.used), p.left])
	check(p.told and again._toast.text.contains("power bill"), "and it is explained: " + again._toast.text.left(80))
	await gone(again)


func price() -> void:
	# A day of prices: dear in the evening, cheap at night, and on average what it always was.
	var sum := 0.0
	for i in 24 * 200:
		sum += PowerPrice.factor(i * PowerPrice.HOUR)
	var day := PowerPrice.ahead(0.0)
	check(absf(sum / (24 * 200) - 1.0) < 0.01, "over 200 days electricity costs %.3f times what it did" % (sum / (24 * 200)))
	check(day[18] > 70 and day[2] < 15 and day != PowerPrice.ahead(24 * PowerPrice.HOUR), "%d cents in the evening, %d at night, and tomorrow is a little different" % [day[18], day[2]])
	for m in ["miner_rig", "miner_box", "desktop", "miner"]:
		var s: Dictionary = Goods.MACHINES.get(m, {})
		if s.has("hash"):
			var makes: float = s.hash * Mint.PER_HASH * 60.0 * Mint.FAIR
			var costs: float = s.watts * Mint.POWER * 60.0
			print("  %s makes %.2f a minute, and electricity costs from %.2f to %.2f" % [m, makes, costs * day[2] / PowerPrice.NORMAL, costs * day[18] / PowerPrice.NORMAL])

	main.bank.money = 100.0
	power.told = true
	power.clock = 2.0 * PowerPrice.HOUR + 1.0
	var rig := add("miner_rig", Vector3(1.9, 0.02, 0.4))
	var stick := add("miner_stick", Vector3(1.9, 0.02, 1.4), false)
	stand(Vector3(-2.0, 0, 1.6))
	await wait(0.6)
	var cheap := power.price()
	face(Vector3(-3.5, 1.5, 1.7))
	await wait(0.3)
	await shot("mining_5_cheap")
	await tap(KEY_F)
	check(power._rate.text == "%d ct" % day[2] and main._toast.text.contains("cheap"), "the meter shows it: " + main._toast.text)
	power.clock = 18.0 * PowerPrice.HOUR + 1.0
	await wait(0.4)
	var from := power.used
	var t0 := power.clock
	await wait(2.0)
	check(absf((power.used - from) / (power.clock - t0) - 1250 * power.price()) < 0.004 and power.price() > cheap * 5.0, "and counts by it: %.1f times as much in the evening" % (power.price() / cheap))
	var app := await miner_page()
	check(app._rate.text.contains("dear") and app._strip.is_visible_in_tree() and app._strip.size.y > 50.0, app._rate.text)
	await shot("mining_6_prices")

	# The meter's own page, on the garage's network.
	var web: AppBrowser = main.laptop.desk.browser
	main.laptop.desk.show_app("Browser")
	check(await until(func(): return main.network.servers(main.laptop.wifi.on.get("lan", 0)).has("meter"), 5), "the meter is on the Wi-Fi")
	web.go("http://meter/")
	await wait(1.0)
	var page: PageServer = web._sites.server
	check(page.is_visible_in_tree() and page._head.text == "Power meter" and page._by_topic.has("power/price"), "its page says what power costs")
	await shot("mining_7_meter")
	await tap(KEY_ESCAPE)

	# A board with the real sketch.
	var b: ProtoBoard = main.add_board()
	b.put_down(World.BENCH_AT + Vector3(0, World.BENCH_TOP + 0.003, 0), 0.0)
	b.parts.clear()
	b.wires.clear()
	b.add_part({"kind": "esp32c3", "c": 0, "y": 6, "rot": 0})
	b.rebuild()
	var chip: int = b.chips()[0].id
	b.plug(chip, main.laptop)
	b.sim.set_usb(chip, true)
	b.logs[chip] = ""
	power.clock = 18.0 * PowerPrice.HOUR + 1.0
	await wait(0.5)
	b.sim.flash(chip, ProjectSettings.globalize_path("res://../build/examples/cheap_power"), "cheap_power", Paths.boot_app0())
	await b.flashed
	check(rig.mining, "the rig mines while the board starts")
	power.clock = 18.0 * PowerPrice.HOUR + 1.0
	check(await until(func(): return not rig.mining, 45), "in the evening the board stops it: %s / %s" % [main._toast.text, b.logs[chip].right(40).c_escape()])
	check(power.smart.stopped == [main.mint.machines().find(rig)], "the meter remembers which one")
	main.save()
	# As when the game starts: what was there goes, and all of it comes out of the file.
	power.smart.stopped = []
	for x in main.boards:
		x.sim.close()
	for list in [main.boards, main.miners, main.furniture]:
		for x in list:
			main.remove_child(x)
			x.queue_free()
		list.clear()
	main.network.chips.clear()
	await frames(2)
	main.network.chips.clear()
	main._load()
	await wait(0.5)
	rig = main.miners[0]
	check(power.smart.stopped.size() == 1 and not rig.mining, "also after loading")
	# Nobody saves USB cables, so the board needs its own again.
	b = main.boards.filter(func(x): return x.chips().size() == 1 and x.chips()[0].kind == "esp32c3")[-1]
	b.plug(b.chips()[0].id, main.laptop)
	power.clock = 26.0 * PowerPrice.HOUR + 1.0
	check(await until(func(): return rig.mining, 60), "at night it mines again: %s / %s" % [main._toast.text, main.boards.map(func(x): return JSON.stringify(x.logs).right(120))])
	check(not main.miners[1].mining, "the stick, which nobody had switched on, stays off")
	mint.toggle(rig)
	power.clock = 27.0 * PowerPrice.HOUR + 1.0
	await wait(3.0)
	check(not rig.mining, "what the player switches off by hand stays off")
	power.from_save({"used": 1.0, "left": 100.0})
	check(power.clock == PowerPrice.START and power.smart.stopped.is_empty(), "a garage from before all this begins at a usual price: %d cents" % PowerPrice.cents(power.clock))
