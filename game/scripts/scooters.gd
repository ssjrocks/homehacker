class_name Scooters
extends Addon
## Everything around the player's scooters: they come out of a parcel, charge in the garage, hear
## rockets by radio, and are saved.

const GOODS := "scooter"
const CHARGER := Vector3(-2.55, 1.15, 2.99)  ## inside the garage, next to the door
const CHARGER_WATTS := 100.0  ## on the power bill
const FULL_IN := 150.0  ## seconds from empty to full
const EAR := 2000000  ## the number of the first one's radio, see BoardSim.radio_listen
const ANTENNA := 2.0  ## dB
const HEAR := 0.1

var scooters: Array[Scooter] = []

var _charger: Node3D
var _lamp: MeshInstance3D
var _cables := {}  ## scooter to the cable that is in it
var _warned := {}  ## scooters whose rider knows that it is time to go home
var _wait := 0.0


func key() -> String:
	return "scooters"


func add_scooter(at: Transform3D) -> Scooter:
	var s := Scooter.new()
	main.add_child(s)
	s.put(at)
	s.told.connect(main.toast)
	scooters.append(s)
	if _charger == null:
		_charger = Node3D.new()
		_charger.position = CHARGER
		main.add_child(_charger)
		ScooterLook.charger(_charger)
		_lamp = _charger.get_node("lamp")
	return s


## The one the player is on, or null.
func ridden() -> Scooter:
	return main.player.ride


# ---- out of the parcel

func set_up(goods: String, parcel: Parcel, at: Variant) -> String:
	if goods != GOODS:
		return ""
	var where: Vector3 = parcel.global_position if at == null else at
	var yaw: float = main.player.rotation.y if at != null and parcel.held else PI
	add_scooter(_room(where, yaw, parcel))
	return "Your scooter! F rides it. Its charger hangs in the garage, next to the door: whatever you park in there gets plugged in."


## The place closest to `at` where a scooter fits, with its front to `yaw` if that is possible.
func _room(at: Vector3, yaw: float, parcel: Parcel) -> Transform3D:
	var q := PhysicsShapeQueryParameters3D.new()
	var b := BoxShape3D.new()
	b.size = Vector3(0.66, 1.1, 1.5)
	q.shape = b
	q.collision_mask = 1
	q.exclude = [parcel.get_rid()]
	var space := main.get_world_3d().direct_space_state
	for turn in [0.0, PI / 2]:
		for far in [0.0, 0.5, 0.9, 1.4, 2.0, 2.8]:
			for i in 12 if far > 0.0 else 1:
				var to := Transform3D(Basis(Vector3.UP, yaw + turn), Vector3(at.x, 0.0, at.z) + Vector3(sin(TAU * i / 12), 0, cos(TAU * i / 12)) * far)
				q.transform = to * Transform3D(Basis(), Vector3(0, 0.62, 0.05))
				var me: Vector3 = to.affine_inverse() * main.player.global_position
				if (absf(me.x) > 0.6 or absf(me.z) > 1.0) and space.intersect_shape(q, 1).is_empty():
					return to
	return Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, 0.0, at.z))


# ---- keys

## While riding, F gets off and E does nothing. With a rocket or a stage in hand both load the rack.
func grab(held: Carryable, at: Node3D) -> bool:
	if held == null or held is Furniture or not at is Scooter.Grip:
		return ridden() != null
	at.use(main)
	return true


func interact(_held: Carryable, _at: Node3D) -> bool:
	if ridden() == null:
		return false
	if not main._chase.current:
		ridden().leave()
	return true


## So that a camera can be strapped to a scooter, and is still there after loading.
func things() -> Array:
	return scooters.map(func(s): return s.grip)


# ---- charging

func _process(delta: float) -> void:
	_wait -= delta
	if _wait < 0.0:
		_wait = HEAR
		for i in scooters.size():
			_listen(scooters[i], EAR + i)
	var filling := false
	var near: Scooter = null
	for s in scooters:
		if near == null or s.global_position.distance_squared_to(main.player.global_position) < near.global_position.distance_squared_to(main.player.global_position):
			near = s
		_plug(s)
		if s.plugged and s.charge < Scooter.BATTERY:
			s.charge = minf(s.charge + Scooter.BATTERY / FULL_IN * delta, Scooter.BATTERY)
			if Airstrip.socket(s.global_position) == null:  # there the sun pays
				Power.of(main).draw(CHARGER_WATTS)
			s._name_it()
			_warned.erase(s)
			filling = true
		if s.rider:
			_mind_the_battery(s)
		_show_way(s, delta)
	if near:
		main.world.press_grass(near.shown())
	if _lamp:
		_lamp.material_override = MeshKit.mat(Ui.ACCENT if filling else Ui.GOOD if not _cables.is_empty() else Color(0.2, 0.2, 0.2), 0.4, 0.0, 2.0 if filling or not _cables.is_empty() else 0.0)


## The cable goes in when the scooter stands in the garage, a shed, or next to the flying club's roof, and comes out when somebody gets on.
func _plug(s: Scooter) -> void:
	var shed := Shed.around(s.global_position + Vector3(0, 0.1, 0))
	var club: Variant = Airstrip.socket(s.global_position)
	var there := s.rider == null and (shed != null or club != null or Game.rooms[0].has_point(s.global_position + Vector3(0, 0.1, 0)) or s.global_position.distance_to(CHARGER) < 3.5)
	if there == s.plugged:
		return
	s.plugged = there
	Sounds.play("click", s.global_position, -12.0, 1.0 if there else 0.8)
	if not there:
		_cables[s].queue_free()
		_cables.erase(s)
		return
	var plug: Vector3 = shed.socket() if shed else club if club != null else CHARGER + Vector3(0, -0.14, -0.035)
	var way := Network.way(plug, s.global_transform * Vector3(0.10, 0.15, 0.1))
	var line := PackedVector3Array()
	for i in way.size() - 1:
		for k in 6:
			line.append(way[i].lerp(way[i + 1], k / 6.0))
	line.append(way[-1])
	var cable := MeshInstance3D.new()
	cable.mesh = MeshKit.tube(line, 0.0045, 6)
	cable.material_override = MeshKit.mat(Color(0.07, 0.07, 0.08), 0.6)
	main.add_child(cable)
	_cables[s] = cable
	if s.percent() < 95.0:
		main.toast("The scooter is on its charger, and full in %s." % ("about %d minutes" % ceili((1.0 - s.percent() / 100.0) * FULL_IN / 60.0) if s.percent() < 60.0 else "a minute"))


## Says once when what is left is just enough for the way home.
func _mind_the_battery(s: Scooter) -> void:
	if not _warned.has(s) and s.charge > 0.0 and s.reach() < 1.35 * s.global_position.distance_to(CHARGER) + 150.0:
		_warned[s] = true
		main.toast("Battery at %d %%. That still gets you home, but not much further." % roundi(s.percent()), 7.0)


# ---- finding rockets

func antennas() -> Dictionary:
	var out := {}
	for i in scooters.size():
		out[EAR + i] = {"at": scooters[i].global_position + Vector3(0, 1.2, 0), "gain": ANTENNA}
	return {"nrf24": out}


## Takes what came in by radio. A flight computer sends: news height highest north east. The last two
## are metres from the launch pad, and only there when its GPS knows them.
func _listen(s: Scooter, ear: int) -> void:
	var got := BoardSim.radio_listen(ear)
	for text: String in got.said:
		var words := text.split(" ", false)
		if words.size() < 3 or not words[1].is_valid_float() or not words[2].is_valid_float():
			continue  # somebody else's message
		var at: Variant = s.heard.get("at")
		if words.size() >= 5 and words[3].is_valid_int() and words[4].is_valid_int():
			at = World.PAD_AT + Vector3(words[4].to_int(), 0, -words[3].to_int())
		s.heard = {"signal": got.signal, "ago": 0.0, "news": words[0]}
		if at != null and words[0] != "ready":  # a rocket that is ready stands on the pad, or was found
			s.heard.at = at


func _show_way(s: Scooter, delta: float) -> void:
	var found := {}
	if s.heard:
		s.heard.ago += delta
		if s.heard.has("at"):
			var way: Vector3 = s.heard.at - s.global_position
			found = {"to": atan2(way.x, -way.z), "metres": Vector2(way.x, way.z).length(), "old": s.heard.ago}
		elif s.heard.ago < 2.0:
			found = {"signal": s.heard.signal}
	s.dash.show_way(s.heading(), found)


# ---- saving

func to_save() -> Variant:
	var rockets: Array = [main.rocket] + main.rockets.filter(func(r): return r != main.rocket)  # as the save lists them
	return {"scooters": scooters.map(func(s: Scooter): return {
		"at": main._xf(s), "charge": s.charge, "metres": s.metres, "rocket": rockets.find(s.rack.rocket) if s.rack.rocket else -1,
		"stages": s.rack.stages.filter(func(x): return x != null).map(func(x): return main.spent.find(x)),
		"found": [s.heard.at.x, s.heard.at.z] if s.heard.has("at") else null,
	}), "ridden": scooters.find(ridden())}


func from_save(d: Variant) -> void:
	for one in d.scooters:
		var s := add_scooter(main._to_xf(one.at))
		s.charge = clampf(one.charge, 0.0, Scooter.BATTERY)
		s.metres = one.metres
		if int(one.rocket) in range(main.rockets.size()):
			s.rack.load_up(main.rockets[int(one.rocket)])
		for i in one.stages:
			if int(i) in range(main.spent.size()):
				s.rack.load_up(main.spent[int(i)])
		if one.found != null:
			s.heard = {"signal": ScooterDash.WEAK, "ago": 99.0, "news": "", "at": Vector3(one.found[0], 0, one.found[1])}
		s._name_it()
	if int(d.ridden) in range(scooters.size()):
		scooters[int(d.ridden)].get_on(main.player)
