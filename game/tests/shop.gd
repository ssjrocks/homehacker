extends "res://tests/kit.gd"
## Earns and spends: orders at the web shop, fetches the parcel from the front door, builds with what
## was in it, films it with the webcam, uploads, buys machines and lets them mine.

var bank: Bank


func steps() -> void:
	bank = main.bank
	check(is_equal_approx(bank.money, 100.0), "a new garage starts with %s" % Bank.dollars(bank.money))
	check(bank.count("esp32c3") == 1 and bank.count("bmp280") == 0, "and with a few parts in the drawers")
	await prices()
	screens()
	await order_parts()
	await fetch()
	await drawers()
	await video()
	await machines()
	await keep()


## Everything can be bought, shown and paid for.
func prices() -> void:
	var all := Goods.shelves()
	var n := 0
	for s in all:
		for g in all[s]:
			n += 1
			if Goods.price(g) <= 0.0 or Goods.title(g) == "" or Goods.about(g) == "":
				check(false, "%s has a price, a name and a description" % g)
			var m := Photo.model(g)
			var size := Photo.bounds(m).size
			if size.length() < 0.002 or size.length() > (7.5 if g == "shed" else 4.5 if Goods.FURNITURE.has(g) or Goods.VEHICLES.has(g) else 2.0):
				check(false, "%s has a model of a sensible size (%s)" % [g, size])
			m.free()
	for k in Parts.ORDER:
		if not all.values().any(func(l): return k in l):
			check(false, "%s is for sale" % k)
	check(n > 45, "%d things for sale, each with a price, a text and a model" % n)


## Nothing of a computer stands between its screen and whoever sits at it.
func screens() -> void:
	for model in Goods.MACHINES:
		var n := Node3D.new()
		Machines.build(n, model)
		var glass: MeshInstance3D = n.find_child("glass", true, false)
		if glass:
			main.add_child(n)
			var size := Machines.screen(model)
			var eye := glass.to_global(Vector3(0, 0, size.y * 1.52))
			var things := n.find_children("*", "MeshInstance3D", true, false).filter(func(t): return t != glass)
			var hidden := 0
			for i in 41 * 41:
				var at := glass.to_global(Vector3((i % 41) / 40.0 - 0.5, (i / 41) / 40.0 - 0.5, 0) * Vector3(size.x, size.y, 0))
				for t: MeshInstance3D in things:
					if t.mesh.generate_triangle_mesh().intersect_segment(t.to_local(eye), t.to_local(at)):
						hidden += 1
						break
			check(hidden == 0, "nothing stands in front of the screen of the %s%s" % [model, "" if hidden == 0 else ", but %d of 1681 points are hidden" % hidden])
		n.free()


func order_parts() -> void:
	main.player.global_position = Vector3(-0.72, 0.02, -1.75)
	face(main.laptop.global_position + Vector3(0, 0.12, -0.05))
	await frames(6)
	await tap(KEY_F)
	check(main.mode == "laptop", "F opens the laptop")
	var desk: Desk = main.laptop.desk
	await desk_click(desk._buttons["Browser"])
	await desk_click(button(desk.browser, "Parts Bin"))
	var shop: PageShop = desk.browser._sites["partsbin"]
	check(shop.is_visible_in_tree(), "the Parts Bin opens in the browser")
	await frames(20)
	await shot("shop_1_boards")
	await desk_click(button(shop, "Sensors"))
	await frames(4)
	check("bmp280" in shop.shown(), "the shelf shows its goods: %s" % [shop.shown()])
	await frames(40)
	await shot("shop_2_sensors")
	shop._find.grab_focus()
	type_text("barometer")
	await frames(4)
	check(shop.shown() == ["bmp280", "bmp280_lga"], "searching for \"barometer\" finds %s" % [shop.shown()])
	await desk_click(button(shop, "Add"))
	await frames(3)
	check(bank.basket == {"bmp280": 1}, "Add puts it in the basket")
	var cost := bank.basket_total()
	await desk_click(button(shop, "Order and pay"))
	await frames(3)
	check(is_equal_approx(bank.money, 100.0 - cost), "it costs %s, which leaves %s" % [Bank.dollars(cost), Bank.dollars(bank.money)])
	check(bank.orders.size() == 1 and bank.basket.is_empty(), "the order is on its way")
	bank.put_in_basket("workstation")
	await frames(3)
	var pay := button(shop, "Order and pay")
	check(pay and pay.disabled and not bank.order(), "you can't order what you can't pay for")
	await shot("shop_3_basket")
	bank.put_in_basket("workstation", -1)
	await tap(KEY_ESCAPE)


func fetch() -> void:
	check(bank.orders[0].left > 20.0 and main.parcels.is_empty(), "nothing at the door yet")
	bank.orders[0].left = 0.5
	check(await until(func(): return main.parcels.size() == 1, 3), "then the parcel is there")
	check(main._toast.visible and main._toast.text.contains("Ding dong"), "and the doorbell says so: " + main._toast.text)
	# Out of the garage and round the corner, on foot.
	main.player.global_position = Vector3(0.6, 0.02, 2.0)
	var p: Parcel = main.parcels[0]
	for way in [Vector3(1.2, 0, 4.8), World.DOOR_AT + Vector3(0, 0, 1.6)]:
		await walk_to(way)
	check(main.player.global_position.distance_to(p.global_position) < 2.2, "the front door can be reached on foot (%.1f m away, at %s)" % [main.player.global_position.distance_to(p.global_position), main.player.global_position])
	face(p.global_position + Vector3(0, p.size.y / 2, 0))
	await frames(8)
	await shot("shop_4_door")
	await need(main.player.target == p, "the parcel is there to pick up")
	check(main._prompt.text.contains("open it"), "the prompt says: " + main._prompt.text)
	await tap(KEY_E)
	check(main.player.held == p, "E picks it up")
	await wait(0.4)
	await shot("shop_5_parcel")
	await tap(KEY_F)
	await frames(3)
	check(main.parcels.is_empty() and main.player.held == null, "F opens it, even in your hands")
	check(bank.count("bmp280") == 1, "the barometer is in the drawers")


func walk_to(at: Vector3) -> void:
	var p: Player = main.player
	press(KEY_W)
	await until(func():
		face(Vector3(at.x, p.cam.global_position.y, at.z))
		return Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length() < 0.25, 8)
	press(KEY_W, false)
	await wait(0.3)


## The editor takes parts out of the drawers and puts them back.
func drawers() -> void:
	var b: ProtoBoard = main.boards[0]
	main.open_bench(b)
	await frames(3)
	var ed: BoardEditor = main._editor
	await shot("shop_6_drawers")
	ed._pick_part("bmp280")
	ed._place(Vector2i(5, 13))
	check(b.parts.size() == 1 and bank.count("bmp280") == 0, "placing a part takes it out of its drawer")
	ed._pick_part("bmp280")
	ed._place(Vector2i(14, 13))
	check(b.parts.size() == 1, "with an empty drawer nothing is placed: " + main._toast.text)
	ed._take_off(b.parts[0].id)
	check(b.parts.is_empty() and bank.count("bmp280") == 1, "taking it off puts it back")
	# A ready-made board that needs more than there is.
	var need: Dictionary = bank.missing(Builds.plan("Weather station")[0])
	check(not need.is_empty(), "the weather station needs %s" % Goods.list(need))
	bank.want(need)
	check(need.keys().all(func(k): return bank.basket.get(k, 0) * Goods.pack(k) >= need[k]), "the basket gets enough packs for it: %s" % Goods.list(bank.basket))
	bank.basket = {}
	bank.free_parts = true
	check(bank.missing(Builds.plan("Weather station")[0]).is_empty(), "with free parts nothing is ever missing")
	bank.free_parts = false
	for board_ in Builds.LIST:
		var short: Dictionary = Bank.new().missing(Builds.plan(board_)[0])
		var c := 0.0
		for k in short:
			c += ceili(float(short[k]) / Goods.pack(k)) * Goods.price(k)
		check(c < 100.0, "%s: %s to buy in a new garage" % [board_, Bank.dollars(c)])
	# Blink runs on what the garage starts with.
	check(bank.missing(Builds.plan("Blink")[0]).is_empty(), "the first board, Blink, needs nothing from the shop")
	Builds.lay(b, "Blink")
	main._editor.close()
	await frames(2)


func video() -> void:
	var b: ProtoBoard = main.boards[0]
	var l: Laptop = main.laptop
	# The board stands before the laptop, and so does its maker.
	b.put_down(l.to_global(Vector3(0.02, 0.003, 0.28)), 0.0)
	main.player.global_position = l.to_global(Vector3(0.0, 0, 0.85)) * Vector3(1, 0, 1) + Vector3(0, 0.02, 0)
	face(l.global_position + Vector3(0, 0.15, 0))
	var chip: int = b.chips()[0].id
	b.plug(chip, l)
	b.sim.set_usb(chip, true)
	b.sim.flash(chip, ProjectSettings.globalize_path("res://../build/examples/web_switch"), "web_switch", Paths.boot_app0())
	await b.flashed
	main.open_laptop(l)
	l.desk.show_app("Camera")
	await wait(0.6)
	await shot("shop_7_camera")
	await desk_click(l.desk.camera._button, l)
	check(l.webcam.recording, "Record starts the webcam")
	await wait(1.0)
	await desk_click(l.desk.camera._button, l)
	check(bank.videos.is_empty(), "a second of nothing isn't kept: " + main._toast.text)
	await desk_click(l.desk.camera._button, l)
	await tap(KEY_ESCAPE)
	check(main.mode == "walk" and l.webcam.recording, "it goes on recording when you get up")
	await wait(4.5)
	l.webcam.stop()
	check(bank.videos.size() == 1, "one video is kept")
	var v: Dictionary = bank.videos[0]
	check(v.seen.has("me"), "it saw its maker")
	check(v.seen.has("board"), "it saw the board run: \"%s\", %s" % [v.title, v.seen.keys()])
	bank.videos.append(v.merged({"id": "second", "seconds": 40.0}, true))
	main.open_laptop(l)
	l.desk.show_app("Browser")
	await desk_click(button(l.desk.browser, "TinkerTube"), l)
	await frames(3)
	var tube: PageTube = l.desk.browser._sites["tinkertube"]
	await shot("shop_8_tube")
	check(tube._upload.text == "Upload 2 new videos", "the button says: " + tube._upload.text)
	var before := bank.money
	await desk_click(tube._upload, l)
	await frames(3)
	check(bank.money == before and tube._upload.disabled, "it takes a moment: " + tube._said.text)
	await until(func(): return bank.videos.all(func(o): return o.earned > 0.0), 60)
	var got := bank.money - before
	check(got > 0.5 and got < 8.0, "then both pay: " + tube._said.text)
	check(bank.videos.all(func(o): return o.earned > 0.0), "each brought in something: %s" % ", ".join(bank.videos.map(func(o): return Bank.dollars(o.earned))))
	await frames(3)
	check(tube._upload.disabled, "and there is nothing left to upload")
	before = bank.money
	tube.upload()
	await wait(0.5)
	check(is_equal_approx(bank.money, before), "a video only pays once")
	await shot("shop_9_uploaded")
	await tap(KEY_ESCAPE)


func machines() -> void:
	bank.money = 2000.0
	bank.basket = {"desktop": 1, "miner_rig": 1, "miner_stick": 2, "led": 1}
	check(bank.order(), "a big order")
	bank.orders[0].left = 0.1
	await until(func(): return not main.parcels.is_empty(), 3)
	check(main.parcels.size() == 5, "every machine comes in a box of its own (%d boxes)" % main.parcels.size())
	var apart := true
	for p in main.parcels:
		for q in main.parcels:
			if p != q and p.global_position.distance_to(q.global_position) < 0.3:
				apart = false
	check(apart, "and none stands inside another")
	main.player.global_position = World.DOOR_AT + Vector3(-1.5, 0.02, 4.4)
	face(World.DOOR_AT + Vector3(0, 0.4, 1.0))
	await wait(0.5)
	await shot("shop_10_boxes")
	for p in main.parcels.duplicate():
		main.open_parcel(p)
	await frames(4)
	check(main.computers.size() == 2 and main.miners.size() == 3, "unpacked: a computer and three miners")
	var pc: Laptop = main.computers[1]
	pc.put_down(Vector3(-1.9, 0.02, 1.2), 0.0)
	var rig: Miner = main.miners.filter(func(m): return m.model == "miner_rig")[0]
	rig.put_down(Vector3(2.0, 0.02, 0.5), -0.6)
	main.player.global_position = Vector3(0.4, 0.02, 2.4)
	face(Vector3(0.6, 0.3, 0.6))
	await frames(6)
	await shot("shop_11_garage")
	main.open_laptop(pc)
	pc.desk.show_app("Miner")
	await wait(0.6)
	var sw: CheckButton = pc.desk.miner._live[0][1]
	await desk_click(sw, pc)
	check(main.laptop.mining, "a switch in the Miner program turns a machine on")
	main.mint.toggle(rig)
	var coins := bank.coins
	var money := bank.money
	var meter := Power.of(main).used
	await wait(3.0)
	check(bank.coins > coins, "mining makes coins: %.5f in 3 s" % (bank.coins - coins))
	check(Power.of(main).used > meter, "and costs electricity: %s a minute" % Bank.dollars((Power.of(main).used - meter) * 20.0))
	check(Game.garage_heat > 0.1, "and warms the garage: %.2f degrees already" % Game.garage_heat)
	await shot("shop_12_miner")
	bank.coins = 10.0
	money = bank.money
	await wait(0.4)
	await desk_click(pc.desk.miner._sell, pc)
	check(bank.coins < 0.1 and bank.money > money + 5.0, "selling 10 coins brought %s" % Bank.dollars(bank.money - money))
	# What a rig earns in the long run, at the usual price.
	for m in Goods.SHELVES["Mining"]:
		var s: Dictionary = Goods.MACHINES[m]
		var net: float = s.hash * Mint.PER_HASH * 60.0 * Mint.FAIR - s.watts * Mint.POWER * 60.0
		check(s.price / net > 12.0 and s.price / net < 60.0, "%s has paid for itself after %.0f minutes (%s a minute)" % [s.name, s.price / net, Bank.dollars(net)])
	bank.money = 0.0
	bank.coins = 0.0
	Power.of(main).used = 5.0
	Power.of(main).left = 0.1
	check(await until(func(): return not rig.mining and not main.laptop.mining, 3), "without money for the bill the power goes off")
	check(bank.money == 0.0, "and there are no debts beyond that bill")
	Power.of(main).owed = 0.0
	bank.money = 77.5
	await tap(KEY_ESCAPE)


## Saves, and reads it back in a second game. Then the same with a save from before there was a shop.
func keep() -> void:
	main.miners[0].mining = true
	var p: Parcel = main.add_parcel({"led": 2})
	p.put_down(Vector3(1.0, 0.02, 1.0), 0.0)
	bank.put_in_basket("servo", 2)
	bank.order()
	main.player.pick_up(main.computers[1])
	main.save()
	var again: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await frames(4)
	var c: Bank = again.bank
	check(absf(c.money - bank.money) < 0.2 and c.stock == bank.stock, "money and drawers come back: %s" % Bank.dollars(c.money))
	check(c.orders.size() == 1 and c.orders[0].goods == {"servo": 2}, "the order is still on its way")
	check(c.videos.size() == 2, "the videos are there")
	check(again.computers.size() == 2 and again.computers[1].model == "desktop" and again.miners.size() == 3, "so are the machines")
	check(again.miners[0].mining and not again.miners[1].mining, "the one that was mining still is")
	check(again.player.held == again.computers[1], "and the computer is still in your hands")
	check(again.parcels.size() == 1 and again.parcels[0].goods == {"led": 2}, "an unopened parcel waits")
	await gone(again)

	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file()))
	for k in ["bank", "computers", "miners", "parcels", "price", "prices"]:
		d.erase(k)
	d.held = ""
	var f := FileAccess.open(Paths.save_file(), FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	again = load("res://scenes/main.tscn").instantiate()
	root.add_child(again)
	await frames(4)
	check(is_equal_approx(again.bank.money, 100.0) and again.bank.stock == Bank.DRAWERS, "a garage from before the shop starts with $100 and the same drawers")
	check(again.boards[0].parts.size() == main.boards[0].parts.size(), "and keeps the board that was built in it")
	await gone(again)
