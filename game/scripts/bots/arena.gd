class_name Arena
extends Addon
## Robot fights in the field next to the garage: the others in the club, who is allowed in which class, what a win
## pays, and what became of all that so far. The ring itself is in robot_ring.gd, the referee in fight.gd.

const AT := Vector3(-10.0, 0, 27.0)
const LOSER := 5.0  ## what the club pays for losing to somebody for the first time
const AGAIN := 0.5  ## of the last prize for beating somebody once more, down to an eighth of the first
const ALONE := 1.361  ## kilograms that a robot without a driver may weigh
const REST := 240.0  ## seconds that the others need to repair theirs

var ring := RobotRing.new()
var fight: Fight
var sender := Transmitter.new()  ## the club's own, for whoever drives
var won := {}  ## by name, how often the player has
var lost := {}
var rests := {}  ## by name, seconds until they are ready again
var panel: ArenaPanel
var tournament: Tournament
var club := ClubSketch.new()
var for_cup := false  ## the fight in the ring belongs to the tournament

var _vehicles: Vehicles
var _rival: Frame
var _driver: Person
var _second: Person  ## who drives the first one, when it isn't the player
var _hud: ArenaHud
var _pays := 0.0
var _in := 0.0
var _gone_in := -1.0


func key() -> String:
	return "arena"


func start() -> void:
	ring.position = AT
	main.world.add_child(ring)
	var board := Usable.make(ring, "board of the robot club", "see who is here", Vector3(0.9, 1.5, 0.08), Vector3(-1.75, 0.0, -1.7), open_panel)
	_notice(board)
	ring.add_child(sender)
	sender.position = Vector3(RobotRing.SCALE_AT.x, RobotRing.SCALE_AT.y - 0.04, RobotRing.SCALE_AT.z - 0.4)
	sender.visible = false
	sender.freeze = true
	sender.collision_layer = 0
	sender.view = _both
	var layer := CanvasLayer.new()
	add_child(layer)
	panel = ArenaPanel.new()
	panel.arena = self
	layer.add_child(panel)
	club.main = main
	add_child(club)
	ring.add_child(Spectators.new(self))
	_hud = ArenaHud.new()
	_hud.arena = self
	layer.add_child(_hud)


func _notice(on: Node3D) -> void:
	var wood := MeshKit.shader_mat("res://shaders/wood.gdshader")
	for x in [-0.4, 0.4]:
		MeshKit.box(on, Vector3(0.05, 1.55, 0.05), wood, Vector3(x, 0.775, 0.03))
	MeshKit.box(on, Vector3(0.9, 0.98, 0.025), MeshKit.mat(Color(0.93, 0.9, 0.82), 0.8), Vector3(0, 1.055, 0))
	MeshKit.label(on, "TODAY IN THE RING", Vector3(0, 1.46, -0.014), 62.0, Color(0.12, 0.13, 0.14), Vector3(0, 180, 0))
	var y := 1.36
	for c in BotPlans.CLASSES + [{"name": "Sketches only", "most": ALONE}]:
		MeshKit.label(on, "%s, up to %d g" % [c.name, roundi(c.most * 1000)], Vector3(0, y, -0.014), 36.0, Color(0.6, 0.12, 0.08), Vector3(0, 180, 0))
		y -= 0.055
		for n in Rivals.in_class(BotPlans.CLASSES.find(c)) if c in BotPlans.CLASSES else Rivals.alone():
			MeshKit.label(on, "%s   $%d" % [n, roundi(Rivals.LIST[n].pays)], Vector3(0, y, -0.014), 32.0, Color(0.15, 0.16, 0.18), Vector3(0, 180, 0))
			y -= 0.046
		y -= 0.022


func vehicles() -> Vehicles:
	if _vehicles == null:
		_vehicles = Vehicles.of(main)
	return _vehicles


## The player's robot in the ring or on the scale, or null.
func entered() -> Frame:
	for f in vehicles().frames:
		if f.club == "" and f.torn_from == 0 and f.loose() and ring.holds(f):
			return f
	return null


## Why this robot can't fight that one, or "".
func why_not(f: Frame, name_: String) -> String:
	if fight:
		return "There is a fight in the ring."
	if tournament and tournament.phase == "on":
		return "Today the ring belongs to the tournament."
	if f == null:
		return "Put your robot into the ring first."
	if rests.get(name_, 0.0) > 0.0:
		return "They are still repairing. Ready in %d:%02d." % [int(rests[name_]) / 60, int(rests[name_]) % 60]
	var c := BotPlans.CLASSES.find(BotPlans.class_of(f.all_mass()))
	if Rivals.LIST[name_].has("alone"):
		if not alone(f) or f.all_mass() > ALONE + 0.0005:
			return "Only sketches fight here: up to %d g, with a chip and without a receiver." % roundi(ALONE * 1000)
		return club.why_wait(Rivals.LIST[name_].sketch) if Rivals.LIST[name_].has("sketch") else ""
	var theirs := BotPlans.CLASSES.find(BotPlans.class_of(Rivals.weight(name_)))
	if c < 0:
		return "Yours weighs %d g. That is too much for every class." % roundi(f.all_mass() * 1000)
	if c > theirs:
		return "Yours is too heavy for this class."
	if not can_be_driven(f):
		return "Yours has no receiver and no chip: nobody could drive it."
	return ""


static func can_be_driven(f: Frame) -> bool:
	return f.board != null and (f.board.parts.any(func(d): return d.kind in DriveParts.RECEIVERS) or not f.board.chips().is_empty())


func prize(name_: String) -> float:
	return roundf(Rivals.LIST[name_].pays * pow(AGAIN, mini(won.get(name_, 0), 3)))


# ---- a fight

## With `cup` it is a fight of the tournament for that robot of the player's, which has looked after the rest.
func begin(name_: String, cup: Frame = null) -> void:
	var mine := cup if cup else entered()
	if cup == null and why_not(mine, name_):
		return
	_clear()
	for_cup = cup != null
	var about: Dictionary = Rivals.LIST[name_]
	_rival = _bring(name_)
	ring.place(mine, 0)
	ring.place(_rival, 1)
	ring.mark(mine, 0)
	ring.mark(_rival, 1)
	_pays = prize(name_)
	fight = Fight.new(ring, mine, _rival, about)
	fight.over.connect(_done)
	add_child(fight)
	if about.has("sketch"):
		_load(_rival, about.sketch)
	_driver = _drives(name_, -0.62)
	var p: Player = main.player
	p.global_position = ring.to_global(RobotRing.DRIVER + Vector3(0.3, 0.05, 0.0))
	p.velocity = Vector3.ZERO
	p.look(PI, -0.45)
	var rx: Array = mine.board.parts.filter(func(d): return d.kind in DriveParts.RECEIVERS)
	if rx:
		sender.global_position = p.global_position + Vector3(0, 1.0, 0.3)
		sender.board = mine.board
		sender.receiver = rx[0].id
		sender.waits = true
		sender.switch_on(vehicles())
	else:
		main._set_mode("walk")
		_power(mine, false)
		main.toast("It has no receiver, so its sketch fights alone. The referee switches it on at the bell, and off when it is over.", 8.0)


## The club's robot gets its sketch, as from Sketchbook, and the countdown waits for it.
func _load(f: Frame, sketch: String) -> void:
	var its := fight
	its.waits = true
	var b := f.board
	var chip: int = b.chips()[0].id
	b.sim.set_usb(chip, true)
	await get_tree().create_timer(0.5).timeout
	if not is_instance_valid(b):
		return
	b.sim.flash(chip, ClubSketch.folder(sketch), sketch, Paths.boot_app0())
	var got: Array = await b.flashed
	b.sim.set_usb(chip, false)
	if got[1]:
		push_warning("%s: %s" % [f.title, got[1]])
	if is_instance_valid(its):
		its.waits = false


## The switch of its battery. Whoever fights without a driver starts at the bell, and lies still afterwards.
static func _power(f: Frame, on: bool) -> void:
	for d in f.board.parts:
		if d.kind in DriveParts.BATTERIES and (d.get("input", 0.0) > 0.5) != on:
			f.board.set_input(d.id, float(on))


## Without a receiver nobody drives it, only its sketch does.
static func alone(f: Frame) -> bool:
	return f.board != null and not f.board.parts.any(func(d): return d.kind in DriveParts.RECEIVERS) and not f.board.chips().is_empty()


## Two of the others fight each other, for the tournament.
func let_fight(one: String, two: String) -> void:
	_clear()
	for_cup = true
	var both := [_bring(one), _bring(two)]
	for i in 2:
		ring.place(both[i], i)
		ring.mark(both[i], i)
	_rival = both[1]
	fight = Fight.new(ring, both[0], both[1], Rivals.LIST[two])
	fight.let_drive(Rivals.LIST[one])
	fight.over.connect(_done)
	add_child(fight)
	_driver = _drives(two, -0.62)
	_second = _drives(one, 0.62)


func _drives(name_: String, x: float) -> Person:
	var who := Person.new(Rivals.looks(name_))
	who.position = Vector3(x, 0, 2.0)
	who.rotation.y = PI
	ring.add_child(who)
	return who


func _bring(name_: String) -> Frame:
	var v := vehicles()
	var f := v.add_frame()
	f.club = name_
	var b := ProtoBoard.new(ReadyMade.plan(name_).size)
	main.add_child(b)
	ReadyMade.build(f, b, name_)
	return f


func _done(r: Dictionary) -> void:
	if for_cup:
		_driver.mood = 0.2 if r.won == 0 else 0.9
		if _second:
			_second.mood = 0.2 if r.won == 1 else 0.9
		_gone_in = 7.0
		tournament.fought(r, fight.points)
		return
	var name_: String = fight.names[1]
	var who: String = Rivals.LIST[name_].who
	var pays := LOSER if lost.get(name_, 0) == 0 else 0.0
	if r.won == 0:
		pays = _pays
		won[name_] = won.get(name_, 0) + 1
	elif r.won < 0:
		pays = roundf(_pays / 2.0)
	else:
		lost[name_] = lost.get(name_, 0) + 1
	r.pays = pays
	r.who = who
	rests[name_] = REST
	if pays > 0.0:
		main.bank.earn(pays, "Robot club")
		Sounds.tell("coin")
	if _driver:
		_driver.mood = 0.2 if r.won == 0 else 0.9
	_gone_in = 7.0


## Between the two robots, and how far they are apart: that is what a driver looks at.
func _both() -> Array:
	if fight == null or not fight.them.all(is_instance_valid):
		return []
	var a: Vector3 = fight.them[0].global_position
	var b: Vector3 = fight.them[1].global_position
	return [a.lerp(b, 0.4), clampf(a.distance_to(b) + 0.45, 0.75, 1.9)]


## Takes the other robot away with all its pieces, and puts those of the player's into a bag on it.
func _clear() -> void:
	_gone_in = -1.0
	if fight:
		var mine := fight.them[0]
		if sender.on:
			sender.switch_off()
		fight.queue_free()
		fight = null
		if is_instance_valid(mine) and mine.club == "":
			ring.unmark(mine)
			var n := vehicles().gather_up(mine, ring.near)
			if n:
				main.toast("The referee has put %s of your robot into a bag that hangs on it. Look at it and press F to repair it." % Ui.count(n, "piece"), 8.0)
	for f in vehicles().frames.duplicate():
		if f.club:
			var b: ProtoBoard = f.board
			vehicles().drop_frame(f)
			if b:
				b.sim.close()
				b.queue_free()
	_rival = null
	if _driver:
		_driver.queue_free()
		_driver = null
	if _second:
		_second.queue_free()
		_second = null


## F at the board while a fight goes on.
func give_up() -> void:
	if fight:
		fight.tap_out()


func _process(delta: float) -> void:
	for n in rests:
		rests[n] = maxf(rests[n] - delta, 0.0)
	if fight:
		for f in fight.them:
			if is_instance_valid(f) and alone(f):
				_power(f, fight.going())
		sender.waits = fight.ready_in > 0.0 or not fight.result.is_empty()
		var t := fight.left if fight.ready_in <= 0.0 else fight.ready_in
		ring.show_clock("%d:%02d" % [int(t) / 60, int(t) % 60] if fight.ready_in <= 0.0 else str(ceili(maxf(t, 0.0))))
	if _gone_in > 0.0:
		_gone_in -= delta
		if _gone_in <= 0.0:
			_clear()
			ring.show_clock("")
	_in -= delta
	if _in <= 0.0:
		_in = 0.4
		_weigh()


## The scale shows what stands on it.
func _weigh() -> void:
	if not Game.walker.is_finite() or Game.walker.distance_to(ring.global_position) > 15.0:
		return
	var plate := ring.to_global(RobotRing.SCALE_AT)
	var kg := 0.0
	for f in vehicles().frames:
		if f.loose() and absf(f.global_position.x - plate.x) < 0.22 and absf(f.global_position.z - plate.z) < 0.22 and f.global_position.y - plate.y < 0.3 and f.global_position.y > plate.y - 0.05:
			kg += f.all_mass()
	var c := BotPlans.class_of(kg)
	ring.show_weight("0 g" if kg == 0.0 else "%d g   %s" % [roundi(kg * 1000), c.name if c else "too heavy"])


# ---- the player

## Where the player's eyes meet the floor of the ring, in its own measures, or Vector3.INF. Hands reach over the wall
## and around the screen, so neither is in the way.
func _aim() -> Vector3:
	var eye: Camera3D = main.player.cam
	var from := ring.to_local(eye.global_position)
	var way := ring.global_basis.inverse() * -eye.global_basis.z
	if way.y > -0.05 or from.y < RobotRing.HIGH:
		return Vector3.INF
	var p := from + way * ((RobotRing.HIGH - from.y) / way.y)
	return p if maxf(absf(p.x), absf(p.z)) < RobotRing.HALF and p.distance_to(from) < Player.REACH + 0.5 else Vector3.INF


## One of the player's frames that lies in the ring where they look.
func _lies() -> Frame:
	var p := _aim()
	var best: Frame = null
	if p.is_finite():
		for f in vehicles().own():
			var d: float = ring.to_local(f.global_position).distance_to(p) if f.loose() else INF
			if d < 0.3 and (best == null or d < ring.to_local(best.global_position).distance_to(p)):
				best = f
	return best


func grab(held: Carryable, _at: Node3D) -> bool:
	if held is Frame:
		var p := _aim()
		if not p.is_finite():
			return false
		if fight:
			main.toast("Not while they fight.")
			return true
		const FREE := RobotRing.HALF - 0.16
		p = Vector3(clampf(p.x, -FREE, FREE), RobotRing.HIGH, clampf(p.z, -FREE, FREE))
		if Rect2(RobotRing.PIT.x, RobotRing.PIT.z, 0, 0).grow(RobotRing.PIT_WIDE / 2 + 0.12).has_point(Vector2(p.x, p.z)):
			p.z = RobotRing.PIT.z - RobotRing.PIT_WIDE / 2 - 0.2
		main.player.put_down(ring.to_global(p))
		return true
	if held == null and _lies():
		if fight:
			main.toast("Not while they fight.")
		else:
			main.player.pick_up(_lies())
		return true
	return false


func interact(held: Carryable, _at: Node3D) -> bool:
	if held == null and not fight and _lies():
		return vehicles().interact(null, _lies())
	return false


func prompt(held: Carryable, at: Node3D, text: String) -> String:
	if fight:
		return ("" if fight.result else "F  skip to the end" if fight.first else "F  give up") if at is Usable and at.get_parent() == ring else text
	if held is Frame and _aim().is_finite():
		return "E  put it into the ring"
	if held == null and _lies():
		return "%s:   E  pick up      F  work on it" % _lies().title
	return text


func open_panel() -> void:
	if fight:
		if fight.first == null:
			give_up()
		elif fight.result.is_empty():
			tournament.skip()
		return
	if main.player.held:
		main.toast("Your hands are full. Put it into the ring.")
		return
	main._set_mode("arena")
	panel.open()


func close_panel() -> void:
	panel.visible = false
	main._set_mode("walk")


func _unhandled_input(e: InputEvent) -> void:
	if main.mode == "arena" and e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close_panel()


func to_save() -> Variant:
	return {"won": won, "lost": lost, "rests": rests}


func from_save(d: Variant) -> void:
	for n in Rivals.LIST:
		if d.get("won", {}).has(n):
			won[n] = int(d.won[n])
		if d.get("lost", {}).has(n):
			lost[n] = int(d.lost[n])
		if d.get("rests", {}).has(n):
			rests[n] = float(d.rests[n])
