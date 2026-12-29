extends Node3D
## Puts the world together and decides who gets the player's keys and mouse.

const FLY_ALONG := "Press C to fly along."
## Parts of the game that look after themselves. One line each: preload("res://scripts/....gd"),
const ADDONS := [
	preload("res://scripts/vehicles.gd"),
	preload("res://scripts/scrap.gd"),
	preload("res://scripts/first_steps.gd"),
	preload("res://scripts/gamepad.gd"),
	preload("res://scripts/sharing.gd"),
	preload("res://scripts/jobs/neighbourhood.gd"),
	preload("res://scripts/robot_mowers.gd"),
	preload("res://scripts/contraptions/contraptions.gd"),
	preload("res://scripts/contraptions/home.gd"),
	preload("res://scripts/power.gd"),
	preload("res://scripts/sheds.gd"),
	preload("res://scripts/printing.gd"),
	preload("res://scripts/cameras.gd"),
	preload("res://scripts/track.gd"),
	preload("res://scripts/scooters.gd"),
	preload("res://scripts/bots/arena.gd"),
	preload("res://scripts/bots/tournament.gd"),
]

signal rang  ## the bell at the front door of the house

var world: World
var player: Player
var laptop: Laptop  ## the one the garage came with; `computers` has them all
var computers: Array[Laptop] = []
var miners: Array[Miner] = []
var parcels: Array[Parcel] = []
var stacks: Array[PcbStack] = []
var furniture: Array[Furniture] = []
var bank := Bank.new()
var network := Network.new()
var mint: Mint
var _using: Laptop  ## the computer the player sits at
var rocket: RocketNode  ## the one that flies, stands on the pad, or was in hand last; `rockets` has them all
var rockets: Array[RocketNode] = []
var spent: Array[SpentStage] = []
var _pad_ring := MeshInstance3D.new()
var _pad_sign := Label3D.new()
var boards: Array[ProtoBoard] = []
var mode := "walk"

var _editor: BoardEditor
var _panel: RocketPanel
var _gear: GearPanel
var _menu: Control
var _hud: Control
var _prompt: Label
var _zoom: Label  ## how many times larger things look
var _toast: Label
var _cross: Control
var _flight: Label
var _purse: Label
var _purse_until := 0.0
var _purse_sum := 0.0
var _free: CheckButton
var _gauge: Label3D
var _chase := Camera3D.new()
var _toast_until := 0.0
var _pump_wait := 0.0
var _save_wait := 60.0
var _updates: Updates
var addons: Array[Addon] = []


func _ready() -> void:
	add_child(Sounds.new())
	add_child(Photo.new())
	network.main = self
	add_child(network)
	mint = Mint.new()
	mint.main = self
	add_child(mint)
	bank.moved.connect(_money_moved)
	world = World.new()
	add_child(world)
	player = Player.new()
	player.position = Vector3(0.0, 0.02, -0.6)
	add_child(player)
	for a in ADDONS:
		add_addon(a.new())
	laptop = add_computer("laptop")
	rocket = add_rocket()
	_chase.fov = 65.0
	_chase.far = 1500.0
	add_child(_chase)
	_fixtures()
	_build_hud()
	_updates = Updates.new()
	_updates.main = self
	add_child(_updates)
	for a in addons:
		a.start()
	if SelfCheck.wanted():
		_fresh_start()
		var c := SelfCheck.new()
		c.main = self
		add_child(c)
	elif not _load():
		_fresh_start()
	refresh_ports()
	if network.find_gear(Network.HOME) == null:
		var r := add_furniture("router") as NetGear
		r.uid = Network.HOME
		r.ssid = Game.WIFI_SSID
		r.put_down(World.ROUTER_AT, 0.0)
	_set_mode("walk")


func add_addon(a: Addon) -> void:
	a.main = self
	addons.append(a)
	add_child(a)


func _fresh_start() -> void:
	# Never hand a new chip the memory of one from an earlier garage.
	for f in _chip_files():
		ProtoBoard.next_id = maxi(ProtoBoard.next_id, _part_of(f) + 1)
	laptop.put_down(Vector3(-0.72, World.BENCH_TOP, -2.52), 0.32)
	rocket.put_down(Vector3(1.05, 0.02, -1.55), 0.0)
	var b := add_board()
	b.put_down(World.BENCH_AT + Vector3(0.02, World.BENCH_TOP + 0.003, 0.12), 0.0)
	for a in addons:
		a.fresh()


func add_board(size := "half") -> ProtoBoard:
	return _add_board(ProtoBoard.new(size))


## A circuit board of the player's own design.
func add_pcb(design: Dictionary) -> CircuitBoard:
	return _add_board(CircuitBoard.new(design)) as CircuitBoard


func _add_board(b: ProtoBoard) -> ProtoBoard:
	add_child(b)
	boards.append(b)
	b.changed.connect(refresh_ports, CONNECT_DEFERRED)
	return b


func add_stack(design: Dictionary, count: int) -> PcbStack:
	var s := PcbStack.new(design, count)
	add_child(s)
	stacks.append(s)
	return s


## Takes a bare circuit board off its stack, or puts the one in hand back.
func take_pcb(s: PcbStack) -> void:
	if player.held:
		if s.takes(player.held):
			s.add(1)
			_put_back(player.held)
		else:
			toast("Only a bare board of the same kind goes back on this stack.")
		return
	var b := add_pcb(s.design)
	b.global_transform = s.global_transform
	player.pick_up(b)
	Sounds.play("tap", s.global_position, -12.0)
	if s.count > 1:
		s.add(-1)
	else:
		stacks.erase(s)
		s.queue_free()


func add_rocket() -> RocketNode:
	var r := RocketNode.new()
	add_child(r)
	rockets.append(r)
	r.message.connect(toast)
	r.landed.connect(_landed.bind(r))
	r.burst.connect(_burst.bind(r))
	r.dropped.connect(_dropped)
	r.picked.connect(_look_after.bind(r))
	return r


## Makes a rocket the one that the keys and the flight view are about.
func _look_after(r: RocketNode) -> void:
	if rocket == null or not rocket.flying:
		rocket = r


func pad_rocket() -> RocketNode:
	for r in rockets:
		if r.on_pad:
			return r
	return null


## Puts a blank board back on its pile.
func _put_back(b: ProtoBoard) -> void:
	if b.parts.size() + b.wires.size() > 0:
		toast("There is still work on this board. Clear it first.")
		return
	player.held = null
	boards.erase(b)
	b.sim.close()
	b.queue_free()
	Sounds.play("tap", player.global_position, -12.0)


func refresh_ports() -> void:
	for c in computers:
		c.desk.ide.refresh_ports()


func add_computer(model: String) -> Laptop:
	var c := Laptop.new(model)
	c.desk = Desk.new()
	c.desk.main = self
	add_child(c)
	computers.append(c)
	return c


func add_miner(model: String) -> Miner:
	var m := Miner.new(model)
	add_child(m)
	miners.append(m)
	return m


func add_furniture(model: String) -> Furniture:
	var f: Furniture = RocketBench.new() if model == "bench_rocket" else Shed.new() if model == "shed" else Oscilloscope.new() if model == "scope" else NetGear.new(model) if NetGear.KINDS.has(model) else Furniture.new(model)
	add_child(f)
	furniture.append(f)
	return f


func add_parcel(goods: Dictionary, fresh := true) -> Parcel:
	var p := Parcel.new(goods)
	p.fresh = fresh
	add_child(p)
	parcels.append(p)
	return p


## The computer a cable from `at` would go to.
func nearest_computer(at: Vector3) -> Laptop:
	var best := laptop
	for c in computers:
		if c.lit and c.usb_point().distance_to(at) < best.usb_point().distance_to(at):
			best = c
	return best


# ---- deliveries

## The van has been: puts an order's parcels on the doormat. Parts come together in one box, every
## machine, every piece of furniture and every kind of circuit board in its own.
func deliver(goods: Dictionary) -> void:
	var boxes := []
	var small := {}
	for g in goods:
		if Goods.is_thing(g):
			for i in goods[g]:
				boxes.append({g: 1})
		elif Goods.is_pcb(g):
			boxes.append({g: goods[g]})
		else:
			small[g] = goods[g]
	if not small.is_empty():
		boxes.append(small)
	for b in boxes:
		var p := add_parcel(b)
		p.put_down(_free_spot(p.size), 0.0)
	Sounds.tell("bell", -10.0)
	rang.emit()
	toast("Ding dong! Your %s at the front door of the house, next to the garage." % ("parcel is" if boxes.size() == 1 else "%d parcels are" % boxes.size()), 9.0)


## A place at the front door that no other parcel stands on: the step first, then the path.
func _free_spot(size: Vector3) -> Vector3:
	for row in 5:
		for x in [0.0, 0.85, -0.85]:
			var at := World.DOOR_AT + Vector3(x, 0.02, 0.5 + row * 0.6)
			if get_tree().get_nodes_in_group("parcels").all(func(p): return p.global_position == Vector3.ZERO or Vector2(p.global_position.x - at.x, p.global_position.z - at.z).length() > (p.size.x + size.x) / 2):
				return at
	return World.DOOR_AT + Vector3(0, 0.8, 0.5)


## What an addon makes of goods that are its own, or null.
func _from_addon(goods: String) -> Carryable:
	for a in addons:
		var thing := a.unpack(goods)
		if thing:
			return thing
	return null


## Parts go to the drawers. A machine stands where its box stood, or where you look with the box in
## hand. Furniture goes into your hands, to find a place for it.
func open_parcel(p: Parcel) -> void:
	var in_hand := player.held == p
	var at: Variant = player.spot() if in_hand else p.global_position
	if in_hand:
		player.held = null
	var parts := {}
	var own_thing := false  # an addon says itself what to do with it
	var says := ""  # by an addon that has put something up
	for g in p.goods:
		var own := _from_addon(g)
		var by := addons.map(func(a): return a.set_up(g, p, at)).filter(func(x): return x != "")
		if by:
			says = by[0]
		elif own:
			own_thing = true
			own.global_transform = p.global_transform
			player.pick_up(own)
		elif Goods.FURNITURE.has(g):
			var f := add_furniture(g)
			f.global_transform = Transform3D(Basis(Vector3.UP, player.rotation.y), p.global_position)
			player.pick_up(f)
		elif Goods.is_machine(g):
			var thing: Carryable = add_miner(g) if Goods.MACHINES[g].form in ["stick", "box", "rig"] else add_computer(g)
			thing.global_transform = p.global_transform
			if at == null:
				thing.let_go(Vector3.ZERO)
			else:
				thing.put_down(at, player.rotation.y if in_hand else p.global_rotation.y)
			refresh_ports.call_deferred()
		elif Goods.is_pcb(g):
			var s := add_stack(Pcb.frozen[g], p.goods[g])
			s.global_transform = p.global_transform
			if in_hand:
				player.pick_up(s)
			else:
				s.put_down(p.global_position, p.global_rotation.y)
		else:
			parts[g] = p.goods[g] * Goods.pack(g)
			bank.give(g, parts[g])
	Sounds.play("rip", p.global_position)
	if says:
		toast(says, 9.0)
	elif Goods.is_pcb(p.goods.keys()[0]):
		toast("Your boards, %d of them. F takes one off the stack. Solder it at the bench, or anywhere else." % p.goods.values()[0], 8.0)
	elif player.held is Furniture:
		toast("%s: carry it to its place and press E. R or the mouse wheel turns it." % Goods.title(p.goods.keys()[0]), 8.0)
	elif not own_thing:
		toast("In your drawers: %s." % Goods.amounts(parts) if parts else "Unpacked: %s. Pick it up with E." % Goods.title(p.goods.keys()[0]), 7.0)
	parcels.erase(p)
	p.queue_free()


# ---- money on screen

func _money_moved(amount: float, why: String) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	_purse_sum = amount if now > _purse_until else _purse_sum + amount
	_purse.text = "%s   %s%s  %s" % [Bank.dollars(bank.money), "+" if _purse_sum > 0.0 else "", Bank.dollars(_purse_sum), why]
	_purse.add_theme_color_override("font_color", Ui.GOOD if _purse_sum > 0.0 else Ui.ACCENT)
	_purse.visible = true
	_purse_until = now + 4.0


## Shows the way to the pad while the rocket is in hand.
func _show_pad() -> void:
	var on: bool = player.held is RocketNode
	_pad_ring.visible = on
	_pad_sign.visible = on
	if on:
		var there := aims_at_pad()
		var m: StandardMaterial3D = _pad_ring.material_override
		m.albedo_color = Color(0.3, 1.0, 0.45) if there else Color(1.0, 0.7, 0.2)
		_pad_sign.text = "taken" if pad_rocket() else "press E" if there else "launch pad\n%d m" % roundi(player.global_position.distance_to(World.PAD_AT))


# ---- fixed things in the world

func _fixtures() -> void:
	# Piles of blank protoboards, one for each size.
	for pile in [["half", Vector3(0.52, 0, 0.12), 0.08], ["mini", Vector3(0.53, 0, 0.21), 0.06], ["full", Vector3(0.71, 0, 0.13), 0.08]]:
		var which: String = pile[0]
		var at: Vector3 = World.BENCH_AT + Vector3(0, World.BENCH_TOP, 0) + pile[1]
		var s: Dictionary = ProtoBoard.SIZES[which]
		var flat := Vector3(s.cols * 0.00254 + 0.008, 0.0016, (18 if s.rails else 12) * 0.00254 + 0.006)
		for i in 5:
			MeshKit.slab(self, flat, 0.002, MeshKit.mat(Color(0.03, 0.2, 0.14), 0.45), at + Vector3(0, i * 0.0022, 0)).rotation.y = i * 0.04
		Usable.make(self, "blank %ss" % s.name, "take one", Vector3(flat.x + 0.01, 0.03, pile[2]), at, func():
			if player.held is ProtoBoard:
				_put_back(player.held)
				return
			if player.held:
				toast("Your hands are full.")
				return
			var b := add_board(which)
			b.global_position = at
			player.pick_up(b))
	var torus := TorusMesh.new()
	torus.inner_radius = 0.6
	torus.outer_radius = 0.66
	var glow := StandardMaterial3D.new()
	glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_pad_ring.mesh = torus
	_pad_ring.material_override = glow
	_pad_ring.position = World.PAD_AT + Vector3(0, 0.04, 0)
	add_child(_pad_ring)
	_pad_sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_pad_sign.no_depth_test = true
	_pad_sign.fixed_size = true
	_pad_sign.pixel_size = 0.0011
	_pad_sign.font_size = 30
	_pad_sign.outline_size = 10
	_pad_sign.modulate = Color(1.0, 0.85, 0.5)
	_pad_sign.position = World.PAD_AT + Vector3(0, 1.0, 0)
	add_child(_pad_sign)
	# The launch controller and the pump, a safe way off from the pad.
	var box := World.LAUNCHER_AT
	var orange := MeshKit.mat(Color(0.92, 0.42, 0.06), 0.45)
	MeshKit.box(self, Vector3(0.04, 0.7, 0.04), MeshKit.mat(Color(0.7, 0.71, 0.73), 0.3, 0.9), box + Vector3(0, 0.35, 0))
	var face := Node3D.new()
	face.position = box + Vector3(0, 0.78, 0)
	face.rotation_degrees = Vector3(0, 235, 0)
	add_child(face)
	MeshKit.box(face, Vector3(0.24, 0.17, 0.11), orange)
	MeshKit.box(face, Vector3(0.17, 0.055, 0.002), MeshKit.mat(Color(0.02, 0.03, 0.02), 0.2), Vector3(0, 0.04, 0.056))
	_gauge = MeshKit.label(face, "0.0 bar", Vector3(0, 0.04, 0.058), 36.0, Color(1.0, 0.45, 0.15), Vector3.ZERO)
	MeshKit.cyl(face, 0.03, 0.02, MeshKit.mat(Color(0.8, 0.05, 0.04), 0.3), Vector3(0.05, -0.035, 0.06), Vector3(90, 0, 0))
	MeshKit.label(face, "LAUNCH", Vector3(-0.045, -0.035, 0.057), 20.0, Color.WHITE, Vector3.ZERO)
	Usable.make(self, "launch controller", "launch", Vector3(0.3, 0.9, 0.3), box, launch)
	Usable.make(self, "pump", "pump, hold for more", Vector3(0.3, 0.85, 0.3), box + Vector3(0.45, 0, 0.1), pump)


func pump() -> void:
	var r := pad_rocket()
	if r == null:
		toast("There is no rocket on the pad to pump up.")
	elif not r.has_bottles():
		toast("This rocket has a motor and no bottle. It needs no air.")
	else:
		_pump_wait = 0.32
		Sounds.play("pump", player.global_position, -22.0, 0.9 + r.gauge() * 0.04)
		r.pump(0.2)


## A bottle that burst is replaced by another one like it, or else by one from the recycling bin.
func _burst(stage: int, r: RocketNode) -> void:
	var s: Dictionary = r.design.stages[stage]
	var b: Dictionary = Rocketry.BODIES[s.body]
	var text := "The %s burst! It held %s bar." % [b.name, String.num(b.bar, 1)]
	if bank.has(s.body):
		bank.take(s.body)
		toast(text + " You fit another one.", 7.0)
	else:
		s.body = "bottle_2"
		toast(text + " You have no other, so you fit a 2 l soda bottle.", 7.0)


func launch() -> void:
	var r := pad_rocket()
	if r == null:
		toast("The pad is empty. Stand a rocket on it first.")
		return
	var first: Dictionary = r.design.stages[0]
	if Rocketry.is_tube(first):
		if first.motor == "":
			toast("There is no motor in the tube. Press F at the rocket to load one.")
			return
		if not bank.has("launch_kit"):
			toast("Motors need the launch rail and igniter box from the Parts Bin.")
			return
	elif r.pressure_in(0) < 0.5:
		toast("No pressure. Use the pump next to this box first." if Rocketry.fizz(first, 1e3) < 0.5 else "Not enough pressure yet. Give it a few seconds to fizz.")
		return
	for l in Rocketry.liquids_of(r.design):
		bank.take(l, Rocketry.liquids_of(r.design)[l])
	if r.board:
		for id in r.board.cables.keys():
			r.board.unplug(id)
	rocket = r
	r.launch()
	toast(FLY_ALONG, 3.0)


func _dropped(s: SpentStage) -> void:
	spent.append(s)


## Takes a stage that fell off back into the drawers.
func pack_up(s: SpentStage) -> void:
	var back := {"coupler": 1}
	if not Rocketry.is_free(s.stage.body):
		back[s.stage.body] = 1
	RocketPrints.count({"stages": [s.stage]}, back)
	for k in back:
		bank.give(k, back[k])
	Sounds.play("rip", s.global_position, -10.0)
	toast("Back in your drawers: %s." % Goods.amounts(back))
	if player.held == s:
		player.held = null
	spent.erase(s)
	s.queue_free()


func _landed(where: Vector3, r: RocketNode) -> void:
	var f := r.last_flight
	var club := Club.enter(bank, {"name": Rocketry.describe(r.plan), "height": f.height, "time": f.time, "peak_g": f.peak_g, "speed": f.speed, "chute": f.chute,
		"stages": int(f.stages), "motors": f.motors, "clock": f.clock})
	var way := where - player.global_position
	var names := ["north", "north-east", "east", "south-east", "south", "south-west", "west", "north-west"]
	var dir: String = names[roundi(fposmod(atan2(way.x, -way.z), TAU) / TAU * 8.0) % 8]
	toast("%s after %.1f s, about %d m to the %s." % ["It floated down" if f.chute else "It came down", f.time, roundi(Vector2(way.x, way.z).length() / 5.0) * 5, dir] + (" " + club if club else ""), 12.0 if club else 9.0)
	if _chase.current:
		await get_tree().create_timer(2.0).timeout
		if _chase.current:
			player.cam.make_current()
			player.active = mode == "walk"


# ---- moving boards in and out of the rocket

func load_board(r: RocketNode) -> void:
	var b := player.held as ProtoBoard
	if r.board:
		toast("There is already a board in the nose.")
		return
	if not r.design.nose_cone:
		toast("Fit the nose cone first: the board rides in it.")
		return
	if not Rocketry.has_bay(r.design):
		toast("This tube is too narrow for a board.")
		return
	var own := RocketPrints.has_front(r.design)
	if own and RocketPrints.no_room(r.design, b):
		toast(RocketPrints.no_room(r.design, b), 8.0)
		return
	if b.which == "full" and not own:
		toast("The large protoboard is too long for the nose. Use a smaller one.")
		return
	if b is CircuitBoard and not own and (maxf(b.size.x, b.size.z) > Rocketry.BOARD.x or minf(b.size.x, b.size.z) > Rocketry.BOARD.y):
		toast("This board is too large for the nose: %d by %d mm is the most." % [roundi(Rocketry.BOARD.x * 1000), roundi(Rocketry.BOARD.y * 1000)])
		return
	for d in b.parts:
		if d.kind in ["uno", "keypad", "psu", "stepper", "nema17"]:
			toast("The %s is too big for the nose of the rocket." % Parts.INFO[d.kind].name)
			return
	b.pull_ribbons()
	player.held = null
	r.load_board(b)
	Sounds.play("click", r.global_position)
	open_rocket(r)


func unload_board(r: RocketNode) -> void:
	var b := r.take_board(self)
	_panel.close()
	if player.held:
		player.put_down()
	player.pick_up(b)


# ---- who has the controls

func _set_mode(m: String) -> void:
	mode = m
	player.active = m == "walk"
	_cross.visible = m == "walk"
	_prompt.visible = m == "walk"
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if m == "walk" else Input.MOUSE_MODE_VISIBLE
	if m == "walk":
		player.cam.make_current()


func open_bench(b: ProtoBoard) -> void:
	_set_mode("bench")
	_editor.open(b)


func open_laptop(which: Laptop = laptop) -> void:
	_using = which
	_set_mode("laptop")
	_toast.visible = false  # it would cover the screen
	which.desk.ide.refresh_ports()
	which.start()


func open_rocket(r: RocketNode) -> void:
	_look_after(r)
	for f in furniture:
		if f is RocketBench and f.rocket_on_it([r]):
			open_workshop(f)
			return
	_set_mode("rocket")
	_panel.open(r)


## The rocket workbench, with the rocket on its peg, the one in hand, the nearest one, or a new one.
func open_workshop(b: RocketBench) -> void:
	var r := b.rocket_on_it(rockets)
	if player.held is RocketNode:
		if r:
			toast("There is already a rocket on the peg. Take it away first.")
			return
		r = player.held
		player.held = null
	elif player.held:
		toast("Put down the %s first." % player.held.title)
		return
	if r == null:
		for o in rockets:
			var far := o.global_position.distance_to(b.peg())
			if not o.flying and not o.on_pad and far < 4.0 and (r == null or far < r.global_position.distance_to(b.peg())):
				r = o
	var new := r == null
	if new:
		r = add_rocket()
	_to_peg(r, b)
	_set_mode("rocket")
	_panel.open(r, b)
	b.look_at_rocket(r.full_length())
	if new:
		toast("No rocket was close by, so you start a new one.")


func _to_peg(r: RocketNode, b: RocketBench) -> void:
	r.put_down(b.peg() - Vector3(0, r.stand, 0), b.global_rotation.y)
	_look_after(r)


## Moves the rocket on the peg aside and puts a new one there.
func another_rocket(b: RocketBench) -> void:
	var old := b.rocket_on_it(rockets)
	if old:
		var free := range(4).map(func(i): return b.to_global(Vector3(-0.55 + 0.34 * i + (0.1 if i > 0 else 0.0), 0.92, -0.2)))
		free = free.filter(func(p): return rockets.all(func(o): return o == old or o.global_position.distance_to(p) > 0.16))
		old.put_down(free[0] if free else b.to_global(Vector3(-0.95, 0.0, 0.0)), b.global_rotation.y)
	var r := add_rocket()
	_to_peg(r, b)
	_panel.open(r, b)
	b.look_at_rocket(r.full_length())


## Takes a rocket apart: its parts go back into the drawers.
func scrap_rocket(r: RocketNode, b: RocketBench) -> void:
	if r.board:
		toast("Take the board out of the nose first.")
		return
	var parts := Rocketry.parts_of(r.design)
	for k in parts:
		bank.give(k, parts[k])
	rockets.erase(r)
	r.queue_free()
	_panel.close()
	rocket = rockets[0]
	toast("Taken apart." + (" In your drawers: %s." % Goods.amounts(parts) if parts else ""))
	Sounds.play("rip", b.peg(), -10.0)


func open_gear(g: NetGear) -> void:
	_set_mode("gear")
	_gear.open(g)


func close_laptop() -> void:
	_using.stop()
	_set_mode("walk")


func _input(e: InputEvent) -> void:
	if mode == "laptop":
		if e is InputEventKey and e.physical_keycode == KEY_ESCAPE and not _using.list_open():
			if e.pressed:
				close_laptop()
		else:
			_using.send(e)
		get_viewport().set_input_as_handled()
	elif mode == "bench" and e is InputEventKey and e.pressed and not e.echo:
		if _editor.key(e):
			get_viewport().set_input_as_handled()


func _unhandled_input(e: InputEvent) -> void:
	if mode == "walk" and player.held is Furniture and e is InputEventMouseButton and e.pressed:
		if e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
			player.held.turn += deg_to_rad(7.5 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -7.5)
	if not (e is InputEventKey and e.pressed and not e.echo):
		return
	match e.physical_keycode:
		KEY_ESCAPE:
			if mode == "rocket":
				_panel.close()
			elif mode == "gear":
				_gear.close()
			elif mode == "menu":
				_close_menu()
			elif mode == "walk":
				if _chase.current:
					_toggle_chase()
				else:
					_open_menu()
		KEY_E:
			if mode == "walk":
				grab()
		KEY_F:
			if mode == "walk":
				interact()
		KEY_R:
			if mode == "walk" and player.held is Furniture:
				player.held.turn += PI / 4
		KEY_C:
			if mode == "walk" and (rocket.flying or _chase.current):
				_toggle_chase()


## E: pick up what you look at, or put down what you hold.
func grab() -> void:
	if addons.any(func(a): return a.grab(player.held, player.target)):
		return
	if player.held is RocketNode and aims_at_pad():
		if pad_rocket():
			toast("There is already a rocket on the pad.")
			return
		player.put_down(World.PAD_AT)
	elif player.held is Furniture and player.held.trouble != "":
		Sounds.play("tap", player.global_position, -10.0, 0.5)  # the prompt already says why not
	elif player.held:
		player.put_down()
	elif player.target is Carryable and player.target.can_carry():
		player.pick_up(player.target)


## True when the player looks at the launch pad, or at the space right above it, from close by.
func aims_at_pad() -> bool:
	var eye: Vector3 = player.cam.global_position
	var to := World.PAD_AT + Vector3(0, 0.3, 0) - eye
	if Vector2(to.x, to.z).length() > 3.2:
		return false
	var look: Vector3 = -player.cam.global_basis.z
	var near := eye + look * maxf(to.dot(look), 0.0)
	var off := near - (World.PAD_AT + Vector3(0, 0.3, 0))
	return Vector2(off.x, off.z).length() < 0.6 and absf(off.y) < 0.6


## F: use what you look at.
func interact() -> void:
	var t: Node3D = player.target
	if addons.any(func(a): return a.interact(player.held, t)):
		return
	if player.held is Parcel:
		player.held.use(self)
		return
	if t and t.has_method("use"):
		if player.held and t is Carryable and not (t is PcbStack and player.held is CircuitBoard) and not (t is RocketNode and player.held is ProtoBoard) and not (t is RocketBench and player.held is RocketNode):
			toast("Put down the %s first." % player.held.title)
			return
		t.use(self)
		if player.chair == t:
			toast("Walk or jump to get up again.", 3.0)


func _toggle_chase() -> void:
	if _chase.current:
		player.cam.make_current()
		player.active = true
	else:
		_chase.global_position = rocket.global_position + Vector3(1.5, 0.5, 2.5)
		_chase.make_current()
		player.active = false
		if _toast.text == FLY_ALONG:
			_toast.visible = false


# ---- on screen

func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_hud = Control.new()
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.theme = Ui.theme()
	layer.add_child(_hud)
	_cross = Control.new()
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cross.draw.connect(_draw_cross)
	_hud.add_child(_cross)
	_cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var low := VBoxContainer.new()
	_hud.add_child(low)
	low.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	low.offset_top = -165
	low.alignment = BoxContainer.ALIGNMENT_END
	low.offset_bottom = -92
	low.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zoom = _line(Control.PRESET_CENTER_BOTTOM, 90, 15, low)
	_zoom.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_prompt = _line(Control.PRESET_CENTER_BOTTOM, 90, 18, low)
	_prompt.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_editor = BoardEditor.new()
	_editor.main = self
	layer.add_child(_editor)
	_editor.done.connect(_set_mode.bind("walk"))
	_panel = RocketPanel.new()
	_panel.main = self
	layer.add_child(_panel)
	_panel.done.connect(_set_mode.bind("walk"))
	_gear = GearPanel.new()
	_gear.main = self
	layer.add_child(_gear)
	_gear.done.connect(_set_mode.bind("walk"))
	_menu = _build_menu()
	layer.add_child(_menu)
	var top := CanvasLayer.new()
	top.layer = 5
	add_child(top)
	var over := Control.new()
	over.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	over.mouse_filter = Control.MOUSE_FILTER_IGNORE
	over.theme = Ui.theme()
	top.add_child(over)
	var wide := VBoxContainer.new()
	over.add_child(wide)
	wide.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	wide.offset_top = 70
	wide.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast = _line(Control.PRESET_CENTER_TOP, 60, 18, wide)
	_toast.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_flight = _line(Control.PRESET_BOTTOM_LEFT, 24, 16)
	_purse = _line(Control.PRESET_TOP_RIGHT, 24, 18, over)


## A small white cross with a dark edge, to show on bright and dark things alike. It has no size of
## its own: it draws around the point it is anchored to.
func _draw_cross() -> void:
	for edge in [1.0, 0.0]:
		var color := Color(0, 0, 0, 0.45) if edge else Color(1, 1, 1, 0.9)
		var arm: float = 5.0 + edge
		var half: float = 1.0 + edge
		_cross.draw_rect(Rect2(-arm, -half, arm * 2, half * 2), color)
		_cross.draw_rect(Rect2(-half, -arm, half * 2, arm - half), color)
		_cross.draw_rect(Rect2(-half, half, half * 2, arm - half), color)


func _line(preset: Control.LayoutPreset, margin: int, size: int, parent: Control = null) -> Label:
	var l := Ui.label(parent if parent else _hud, "", size)
	l.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, margin)
	l.grow_horizontal = Control.GROW_DIRECTION_END if preset == Control.PRESET_BOTTOM_LEFT else Control.GROW_DIRECTION_BOTH
	if preset == Control.PRESET_TOP_RIGHT:
		l.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	l.grow_vertical = Control.GROW_DIRECTION_END if preset in [Control.PRESET_CENTER_TOP, Control.PRESET_TOP_RIGHT] else Control.GROW_DIRECTION_BEGIN
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_stylebox_override("normal", Ui.box(Color(0.03, 0.04, 0.05, 0.72), 6, Color.TRANSPARENT, Vector2(14, 7)))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.visible = false
	return l


func toast(text: String, seconds := 5.0) -> void:
	_toast.autowrap_mode = TextServer.AUTOWRAP_OFF
	_toast.custom_minimum_size.x = 0
	_toast.text = text
	if _toast.get_minimum_size().x > 900:  # wider would run under the side panels
		_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_toast.custom_minimum_size.x = 760
	_toast.visible = true
	_toast_until = Time.get_ticks_msec() / 1000.0 + seconds


func _build_menu() -> Control:
	var back := ColorRect.new()
	back.color = Color(0.02, 0.03, 0.04, 0.6)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.theme = Ui.theme()
	back.visible = false
	var v := Ui.panel(back, Control.PRESET_CENTER, 0)
	v.get_parent().grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.get_parent().grow_vertical = Control.GROW_DIRECTION_BOTH
	v.custom_minimum_size.x = 340
	Ui.label(v, "Homehacker " + str(ProjectSettings.get_setting("application/config/version")), 24)
	Ui.wrapped(v, "WASD walk, Shift run, Space jump\nShift and right mouse button zoom, wheel for closer or further\nE pick up and put down, R or mouse wheel turn furniture\nF use, Esc leave\nC fly along with the rocket\nOn the scooter: W ride, Shift faster, S brake and back, A and D steer, F get off", 340)
	Ui.button(v, "Carry on", _close_menu)
	Ui.label(v, "Mouse speed", 14, Ui.DIM)
	Ui.slider(v, 0.0006, 0.006, 0.0002, 0.0022, func(x): player.sensitivity = x)
	Ui.button(v, "Window or full screen", func():
		var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MAXIMIZED if full else DisplayServer.WINDOW_MODE_FULLSCREEN))
	_free = CheckButton.new()
	_free.text = "Free parts: build without buying"
	_free.focus_mode = Control.FOCUS_NONE
	_free.toggled.connect(func(on):
		bank.free_parts = on
		bank.changed.emit())
	v.add_child(_free)
	Ui.button(v, "Look for updates", func(): _updates.check(true))
	Ui.button(v, "Save and quit", quit)
	return back


func _open_menu() -> void:
	_set_mode("menu")
	_free.set_pressed_no_signal(bank.free_parts)
	_menu.visible = true


func _close_menu() -> void:
	_menu.visible = false
	_set_mode("walk")


func _process(delta: float) -> void:
	Game.clock = fmod(Game.clock + delta, 86400.0)
	Game.blow(Game.clock)
	world.show_wind(delta)
	Game.walker = player.global_position
	Game.walk_speed = Vector2(player.velocity.x, player.velocity.z).length()
	for goods in bank.arrivals(delta):
		deliver(goods)
	if _purse.visible and Time.get_ticks_msec() / 1000.0 > _purse_until:
		_purse.visible = false
	if _toast.visible and Time.get_ticks_msec() / 1000.0 > _toast_until:
		_toast.visible = false
	var ready := pad_rocket()
	_gauge.text = "no rocket" if ready == null else "%.1f bar" % ready.gauge() if ready.has_bottles() else "motor" if ready.design.stages[0].motor else "no motor"
	if ready:
		world.guide(Rocketry.is_tube(ready.design.stages[0]) and bank.has("launch_kit"), Rocketry.BODIES[ready.design.stages[0].body].wide / 2)
	_show_pad()
	_zoom.visible = player.zooming
	if _zoom.visible:
		_zoom.text = "%d times closer      mouse wheel  changes that" % roundi(player.zoom)
	if mode == "walk":
		_show_prompt()
		_pump_wait -= delta
		var t := player.target as Usable
		if t and t.title == "pump" and _pump_wait < 0.0 and Input.is_physical_key_pressed(KEY_F) and pad_rocket():
			pump()
	if rocket.flying:
		_flight.visible = true
		var what: String = {"water": "pushed by the " + Rocketry.LIQUIDS[rocket.design.stages[0].liquid].short.to_lower(), "air": "pushed by air", "motor": "motor burning", "coast": "coasting"}.get(rocket.sim.phase(), "")
		var on := int(rocket.last_flight.stages)
		_flight.text = "%s%s   %.1f s" % ["stage %d   " % (on - rocket.sim.stage_count() + 1) if on > 1 else "", what, rocket.sim.flight_time()]
	else:
		_flight.visible = false
	if _chase.current:
		var v := rocket.sim.velocity()
		var want := rocket.global_position + Vector3(2.2, 0.8, 3.2) - v.limit_length(20.0) * 0.06
		want.y = maxf(want.y, 0.5)
		_chase.global_position = _chase.global_position.lerp(want, 1.0 - exp(-delta * 9.0))
		_chase.look_at(rocket.global_position + Vector3(0, 0.2, 0))
	_save_wait -= delta
	if _save_wait < 0.0 and not rocket.flying:
		_save_wait = 60.0
		save()


func _show_prompt() -> void:
	var text := ""
	var t: Node3D = player.target
	if player.held:
		text = "E  put down the %s" % player.held.title
		if player.held is Furniture:
			text = ("E  put the %s here" % player.held.title if player.held.trouble == "" else player.held.trouble) + "      R or mouse wheel  turn it"
		elif player.held is RocketNode:
			text = "E  clamp the rocket on the launch pad" if aims_at_pad() else text + "      the launch pad is out in the field"
			if t is RocketBench:
				text += "      F  work on it here"
		if t is RocketNode and player.held is ProtoBoard:
			text += "      F  put it in the rocket's nose"
		elif player.held is Parcel:
			text += "      F  open it"
		elif t is PcbStack and t.takes(player.held):
			text += "      F  put it back on its stack"
		elif t is Usable:
			text += "      F  %s" % ("put it back" if player.held is ProtoBoard and t.title.begins_with("blank") else t.use_hint())
	elif t:
		var name_: String = t.title
		if t is Carryable and t.can_carry():
			text = "%s:   E  pick up" % name_ + ("      F  %s" % t.use_hint() if t.use_hint() != "" else "")
		elif t is Usable:
			text = "%s:   F  %s" % [name_, t.use_hint()]
	for a in addons:
		text = a.prompt(player.held, t, text)
	_prompt.visible = text != "" and not _chase.current
	_cross.visible = not _chase.current
	if _prompt.text != text:
		_prompt.text = text


# ---- saving

static func _xf(n: Node3D) -> Array:
	var q := n.global_basis.get_rotation_quaternion()
	var p := n.global_position
	return [p.x, p.y, p.z, q.x, q.y, q.z, q.w]


static func _to_xf(a: Array) -> Transform3D:
	return Transform3D(Basis(Quaternion(a[3], a[4], a[5], a[6]).normalized()), Vector3(a[0], a[1], a[2]))


## Up to 0.4.3 rockets and stages fell through the roof of the house. What is still in there turns up at its front door.
static func _in_reach(at: Transform3D) -> Transform3D:
	if World.HOUSE.has_point(at.origin):
		at.origin = World.DOOR_AT + Vector3(1.0, 0.1, 1.4)
	return at


func save() -> void:
	_forget_designs()
	for c in computers:
		c.desk.ide.save()
		c.desk.circuits.store()
	var d := {"version": 1, "boards": [], "clock": Game.clock, "laptop": _xf(laptop), "rocket": rocket.to_save(),
		"rocket_at": _xf(rocket), "on_pad": rocket.on_pad, "player": _xf(player), "in_rocket": boards.find(rocket.board),
		"held": _held_name(), "bank": bank.to_save(), "computers": [], "miners": [], "parcels": [], "furniture": [], "ribbons": [], "cables": network.to_save(), "price": mint.price, "prices": Array(mint.history), "more_rockets": [], "spent": [], "stacks": []}
	for s in stacks:
		d.stacks.append({"design": s.design, "count": s.count, "at": _xf(s)})
	for r in rockets:
		if r != rocket:
			d.more_rockets.append({"rocket": r.to_save(), "at": _xf(r), "on_pad": r.on_pad, "board": boards.find(r.board)})
	for s in spent:
		d.spent.append({"stage": s.stage, "at": _xf(s)})
	for c in computers:
		d.computers.append({"model": c.model, "at": _xf(c), "mining": c.mining, "wifi": c.wifi.to_save()})
	for m in miners:
		d.miners.append({"model": m.model, "at": _xf(m), "mining": m.mining})
	for p in parcels:
		d.parcels.append({"goods": p.goods, "at": _xf(p), "fresh": p.fresh})
	for f in furniture:
		d.furniture.append({"model": f.model, "at": _xf(f), "lit": f.lit})
		if f is Oscilloscope:
			d.furniture[-1].scope = f.to_save(boards)
		elif f is NetGear:
			d.furniture[-1].net = f.to_save()
	if player.chair:
		var up := player.feet()
		d.player = [up.x, up.y, up.z] + d.player.slice(3)
	for b in boards:
		d.boards.append({"at": _xf(b), "layout": b.to_save()})
		if b.rig.boards[0] == b:
			for r in b.rig.ribbons:
				d.ribbons.append([r.a, r.b])
		b.sim.save()
	d.addons = {}
	for a in addons:
		d.addons[a.key()] = a.to_save()
	# Written beside the old one first, so a crash halfway never costs the save.
	var f := FileAccess.open(Paths.save_file() + ".new", FileAccess.WRITE)
	if f == null:
		toast("Couldn't save: " + error_string(FileAccess.get_open_error()))
		return
	f.store_string(JSON.stringify(d, " "))
	f.close()
	DirAccess.rename_absolute(Paths.save_file() + ".new", Paths.save_file())


## Drops the designs of boards that have arrived and were unpacked.
func _forget_designs() -> void:
	var there := {}
	for o in bank.orders:
		there.merge(o.goods)
	for p in parcels:
		there.merge(p.goods)
	for g in Pcb.frozen.keys():
		if not there.has(g):
			Pcb.frozen.erase(g)


## What is in the player's hands, as the save file calls it. Boards are just their number.
func _held_name() -> String:
	var h := player.held
	if h == null:
		return ""
	if h is RocketNode:
		return "rocket"  # what is in hand is always the current one
	if h == laptop:
		return "laptop"
	var lists := {"computer": computers, "miner": miners, "parcel": parcels, "furniture": furniture, "stack": stacks}
	for kind in lists:
		var at := Array(lists[kind], TYPE_NIL, "", null).find(h)  # a typed list balks at other types
		if at >= 0:
			return "%s:%d" % [kind, at]
	for a in addons:
		if h in a.things():
			return "%s:%d" % [a.key(), a.things().find(h)]
	return str(boards.find(h))


func _load() -> bool:
	if not FileAccess.file_exists(Paths.save_file()):
		return false
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(Paths.save_file()))
	if not d is Dictionary or not d.has("boards"):
		push_warning("the save file can't be read; starting fresh")
		DirAccess.rename_absolute(Paths.save_file(), Paths.save_file() + ".broken")
		return false
	Game.clock = d.clock
	Prints.made = d.get("addons", {}).get("printing", {}).get("made", {})  # rockets are made of them
	laptop.global_transform = _to_xf(d.laptop)
	rocket.from_save(d.rocket)
	rocket.global_transform = _in_reach(_to_xf(d.rocket_at))
	if d.on_pad:
		rocket.mount(rocket.global_rotation.y)
	player.global_position = _to_xf(d.player).origin + Vector3(0, 0.02, 0)
	player.look(_to_xf(d.player).basis.get_euler().y, 0.0)
	for s in d.boards:
		var b := add_pcb(s.layout.design) if s.layout.has("design") else add_board(s.layout.get("size", "half"))
		b.global_transform = _to_xf(s.at)
		b.from_save(s.layout)
	for r in d.get("ribbons", []):
		var ends := boards.filter(func(b): return b.find(int(r[0])))
		ends.append_array(boards.filter(func(b): return b.find(int(r[1]))))
		if ends.size() == 2:
			Rig.join(ends[0], int(r[0]), ends[1], int(r[1]))
	# A garage from before there was a shop starts with the same money and drawers as a new one.
	bank.from_save(d.get("bank", {}))
	mint.price = d.get("price", Mint.FAIR)
	if d.has("prices"):
		mint.history = PackedFloat64Array(d.prices)
	for i in d.get("computers", []).size():
		var s: Dictionary = d.computers[i]
		if Goods.is_machine(s.model):
			var c := laptop if i == 0 else add_computer(s.model)
			c.global_transform = _to_xf(s.at)
			c.mining = s.mining
			c.wifi.from_save(s.get("wifi", {}))
	for s in d.get("miners", []):
		if Goods.is_machine(s.model):
			var m := add_miner(s.model)
			m.global_transform = _to_xf(s.at)
			m.mining = s.mining
	for s in d.get("furniture", []):
		if Goods.FURNITURE.has(s.model):
			var f := add_furniture(s.model)
			f.global_transform = _to_xf(s.at)
			if s.lit:
				f.shine(true)
			if f is Oscilloscope and s.has("scope"):
				f.from_save(s.scope, boards)
			elif f is NetGear and s.has("net"):
				f.from_save(s.net)
	network.from_save(d.get("cables", []))
	for s in d.get("parcels", []):
		var goods := Bank._whole(s.goods)
		if not goods.is_empty():
			var p := add_parcel(goods, s.fresh)
			p.global_transform = _to_xf(s.at)
	for s in d.get("stacks", []):
		add_stack(s.design, int(s.count)).global_transform = _to_xf(s.at)
	_forget_designs()
	# Chips and SD cards that were thrown away leave their memory behind; it is no use to anyone now.
	for f in _chip_files():
		if not boards.any(func(b): return b.parts.any(func(p): return p.id == _part_of(f))):
			DirAccess.remove_absolute(Paths.chips().path_join(f))
	if int(d.in_rocket) >= 0:
		rocket.load_board(boards[int(d.in_rocket)])
	for s in d.get("more_rockets", []):
		var r := add_rocket()
		r.from_save(s.rocket)
		r.global_transform = _in_reach(_to_xf(s.at))
		if s.on_pad:
			r.mount(r.global_rotation.y)
		if int(s.board) >= 0:
			r.load_board(boards[int(s.board)])
	for s in d.get("spent", []):
		var old := SpentStage.new(Rocketry.read({"stages": [s.stage]}).stages[0])
		add_child(old)
		old.global_transform = _in_reach(_to_xf(s.at))
		spent.append(old)
	var own := {}
	for a in addons:
		if d.get("addons", {}).get(a.key()) != null:
			a.from_save(d.addons[a.key()])
		own[a.key()] = a.things()
	var hand := str(d.get("held", ""))
	if hand == "rocket":
		player.pick_up(rocket)
	elif hand == "laptop":
		player.pick_up(laptop)
	elif hand.contains(":"):
		var all: Array = {"computer": computers, "miner": miners, "parcel": parcels, "furniture": furniture, "stack": stacks}.merged(own).get(hand.get_slice(":", 0), [])
		var at := hand.get_slice(":", 1).to_int()
		if at < all.size():
			player.pick_up(all[at])
	elif hand.is_valid_int() and hand.to_int() in range(boards.size()):
		player.pick_up(boards[hand.to_int()])
	return true


## Files with the flash memory of a chip and what belongs to it, or with what is on an SD card.
func _chip_files() -> Array:
	return Array(DirAccess.get_files_at(Paths.chips())).filter(func(f):
		return f.begins_with("chip-") and f.get_extension() in ["bin", "sym", "fuses", "elf", "runs"] or f.begins_with("card-") and f.ends_with(".img") or f.begins_with("hc05-") and f.ends_with(".json"))


## The number of the part such a file belongs to.
func _part_of(file: String) -> int:
	return file.get_slice("-", 1).to_int()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit()


func quit() -> void:
	if not rocket.flying and not SelfCheck.wanted():
		save()
	for b in boards:
		b.sim.close()
	get_tree().quit()
