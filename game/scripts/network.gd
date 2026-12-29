class_name Network
extends Node3D
## Radio waves and network cables: who hears which access point and how well, what is joined to what,
## and who is on the same network. Tells the simulation five times a second.

const PERIOD := 0.2
const JOIN := -88  ## dBm: weaker networks can't be joined
const LOST := -93  ## and weaker still is out of range
const LAPTOP := 1000000  ## the number of the first computer; chips go by the number of their part
const HOME := 1  ## the garage's own router, which is on the phone line
const POWER := 22.0  ## dBm, about what the law allows
const WASTE := 15.0  ## dB that go into housings, hands and reflections
const WAVE := 0.125  ## metres, at 2.4 GHz
const LONG_WAVE := 0.345  ## at 868 MHz, where LoRa is
## Radio modules on boards and how good their antennas are, in dB.
const MODULES := {"nrf24": -4.0, "hc05": -3.0, "lora": 1.0}
## How good the antennas are, in dB. The SuperMini's is known to be poor.
const ANTENNAS := {"esp32c3": -10.0, "xiao_c3": 0.0, "xiao_s3": 0.0, "xiao_sense": 0.0, "esp32": 0.0, "esp32s3": 1.0, "esp32c6": 1.0, "c3wroom": 1.0, "wroom32": 1.0}
const MUFFLED := -14.0  ## a module's antenna with copper under it
const NOSE := -5.0  ## the battery, the wires and the wet bottle around a board in the rocket
const FLOOR := 0.012  ## where cables lie

static var walls: Array = []  ## of [AABB, dB it takes away]

var main: Node
var theirs := []  ## what the neighbours have, which nobody can carry and nobody saves
var guests := {}  ## and their computers, by the number each has on the air: {at, wifi: a Wlan}
var cables: Array[Dictionary] = []  ## of {a, b: the gear at its ends, kind, mesh, from, to}
var sources: Array[Dictionary] = []  ## access points on the air: ssid, password, bssid, channel, lan, at, gain...
var chips := {}  ## running chips by number: what BoardSim.radio_state says, and at, gain, board, part
var _wait := 0.0
var _serving := []  ## numbers of the servers that run


func _ready() -> void:
	BoardSim.server_tell("[]")  # none is left from another garage


func _process(delta: float) -> void:
	_wait -= delta
	if _wait <= 0.0:
		_wait = PERIOD
		tick()


# ---- signals

func gain_of(b: ProtoBoard, kind: String, ref := "") -> float:
	return ANTENNAS.get(kind, -3.0) + (MUFFLED if b is CircuitBoard and b.muffled(ref) else 0.0) + (NOSE if main.rockets.any(func(r): return r.board == b) else 0.0)


static func _log10(v: float) -> float:
	return log(v) / log(10.0)


## How strong one antenna's signal is at another, in dBm. Both are {at, gain} and, for an upright
## rod, {up, rod}: rods send all around but hardly anything along their own line.
static func reach(from: Dictionary, to: Dictionary) -> float:
	return minf(POWER - WASTE - loss(from, to), -20.0)


## What gets lost between two antennas, in dB. Long waves lose less on the way, and in walls.
static func loss(from: Dictionary, to: Dictionary, wave := WAVE) -> float:
	var way: Vector3 = to.at - from.at
	var d := maxf(way.length(), 0.3)
	var db: float = from.gain + to.gain - 40.0 - 20.0 * _log10(d * WAVE / wave)
	# From here on, what the ground reflects arrives the wrong way round and takes half of it away.
	var free := 4.0 * maxf(from.at.y, 0.3) * maxf(to.at.y, 0.3) / wave
	if d > free:
		db -= 20.0 * _log10(d / free)
	for s in [from, to]:
		if s.has("rod"):
			var up := minf(absf(s.up.dot(way / d)), 0.999)
			db += maxf(20.0 * _log10(cos(PI / 2 * up) / sqrt(1.0 - up * up)), -13.0) * s.rod
	for w in walls:
		if w[0].intersects_segment(from.at, to.at) != null:
			db -= w[1] if wave == WAVE else w[1] / 2.0
	return -db


## Bars for a signal, 0 to 4.
static func bars(rssi: int) -> int:
	return 4 if rssi >= -60 else 3 if rssi >= -70 else 2 if rssi >= -80 else 1 if rssi > LOST else 0


## What an antenna hears of all access points. It never stands quite still.
func hear(me: Dictionary, id: int) -> Array:
	var out := []
	var t := Time.get_ticks_msec() / 1000.0
	for s in sources:
		if s.get("chip", -1) == id:
			continue
		var k: float = id * 1.7 + s.bssid[5] * 2.9
		var rssi := roundi(reach(s, me) + 1.2 * sin(t * 0.9 + k) + 0.8 * sin(t * 2.3 + k * 2.0))
		if rssi >= LOST - 4:
			out.append({"ssid": s.ssid, "password": s.password, "bssid": s.bssid, "channel": s.channel, "rssi": rssi, "lan": s.lan})
	return out


func gear() -> Array:
	return main.furniture.filter(func(f): return f is NetGear)


## The player's boxes and the neighbours', for whatever goes through the air.
func _everybody() -> Array:
	return gear() + theirs


func find_gear(uid: int) -> NetGear:
	for g in gear():
		if g.uid == uid:
			return g
	return null


func tick() -> void:
	chips = BoardSim.radio_state()
	for b in main.boards:
		for d in b.chips():
			if chips.has(d.id):
				chips[d.id].merge({"at": b.global_position + Vector3(0, 0.02, 0), "gain": gain_of(b, d.kind, d.get("ref", "")), "board": b, "part": d})
	for id in chips.keys():
		if not chips[id].has("at"):
			chips.erase(id)
	_check_cables()
	_find_lans()
	_find_sources()
	_tell_servers()
	var told := {}
	for id in chips:
		var peers := {}
		for o in chips:
			if o != id:
				peers[o] = roundi(reach(chips[id], chips[o]))
		told[id] = {"heard": hear(chips[id], id), "peers": peers}
	for i in main.computers.size():
		var c: Laptop = main.computers[i]
		var heard := hear({"at": c.global_position + Vector3(0, 0.15, 0), "gain": 0.0}, LAPTOP + i)
		c.wifi.hear(heard)
		told[LAPTOP + i] = {"heard": heard, "joined": c.wifi.on if c.wifi.on else null}
	for id in guests:
		var heard := hear({"at": guests[id].at, "gain": 0.0}, id)
		guests[id].wifi.hear(heard)
		told[id] = {"heard": heard, "joined": guests[id].wifi.on if guests[id].wifi.on else null}
	_tell_modules()
	var err := BoardSim.radio_tell(JSON.stringify(told))
	if err != "":
		push_error("radio: " + err)


## Losses between everything that doesn't use Wi-Fi: nRF24 modules among themselves, LoRa modules
## too, and whatever has Bluetooth.
func _tell_modules() -> void:
	var groups := {"nrf24": {}, "lora": {}, "bluetooth": {}}
	for b in main.boards:
		var nose := gain_of(b, "") - gain_of(null, "")
		for d in b.parts:
			if MODULES.has(d.kind):
				groups["bluetooth" if d.kind == "hc05" else d.kind][d.id] = {"at": b.global_position + Vector3(0, 0.02, 0), "gain": MODULES[d.kind] + nose}
	for a in main.addons:
		var own: Dictionary = a.antennas()
		for g in own:
			groups[g].merge(own[g])
	groups.bluetooth.merge(chips)
	for i in main.computers.size():
		groups.bluetooth[LAPTOP + i] = {"at": main.computers[i].global_position + Vector3(0, 0.15, 0), "gain": 0.0}
	var lists := {}
	for g in groups:
		lists[g] = PackedFloat64Array()
		var ids: Array = groups[g].keys()
		for i in ids.size():
			for k in range(i + 1, ids.size()):
				lists[g].append_array([ids[i], ids[k], loss(groups[g][ids[i]], groups[g][ids[k]], LONG_WAVE if g == "lora" else WAVE)])
	BoardSim.radio_paths(lists.nrf24 + lists.bluetooth, lists.lora, PERIOD)


## Everything that cables join is one local network, which goes by the lowest number in it.
func _find_lans() -> void:
	for g in _everybody():
		g.lan = g.uid
	var grew := true
	while grew:
		grew = false
		for c in cables:
			if c.a.on and c.b.on and c.a.lan != c.b.lan:
				c.a.lan = mini(c.a.lan, c.b.lan)
				c.b.lan = c.a.lan
				grew = true


func _find_sources() -> void:
	sources.clear()
	for id in chips:
		var own: Dictionary = chips[id].get("own", {})
		if own:
			sources.append(own.merged({"bssid": Array(own.bssid), "at": chips[id].at, "gain": chips[id].gain, "chip": id}, true))
	var left := []
	for g in _everybody():
		g.uplink = {}
		if g.model == "repeater":
			left.append(g)
		elif g.on and g.model in ["router", "ap_mast"]:
			sources.append(g.source())
	# A repeater carries on what it hears itself, maybe from another repeater.
	var grew := true
	while grew:
		grew = false
		for g in left.duplicate():
			if g.on and _join(g):
				sources.append(g.source())
				left.erase(g)
				grew = true
	for g in _everybody():
		if g.model == "server":
			g.wired = cables.any(func(c): return g in [c.a, c.b] and c.a.on and c.b.on)
			if g.on and not g.wired:
				_join(g)


## Puts a box without a cable on the network it is set to, through the strongest antenna it hears.
func _join(g: NetGear) -> bool:
	var best := {}
	for s in sources:
		if s.ssid == g.ssid and not s.has("chip"):
			var rssi := roundi(reach(s, g.antenna()))
			if rssi >= JOIN and rssi > best.get("rssi", -999):
				best = {"rssi": rssi, "from": s}
	if best:
		g.uplink = best
		g.lan = best.from.lan
		g.password = best.from.password
	return not best.is_empty()


## Servers on a network, by the name they have there: "server", then "server2" and so on.
func servers(lan: int) -> Dictionary:
	var out := {}
	for g in _everybody():
		if g.model == "server" and g.on and g.lan == lan and g.host:
			out[g.host] = g
	return out


func _tell_servers() -> void:
	var list := []
	var n := {}
	for g in _everybody():
		if g.model != "server":
			continue
		g.ip = ""
		g.host = ""
		if not g.on:
			if _serving.has(g.uid):
				g.kept = BoardSim.server_kept(g.uid)
			continue
		var there: bool = g.ailing() == ""
		var ip := [10, 77, 1, 7]
		if there and g.called:
			g.ip = "10.77.1.7"
			g.host = g.called
		elif there:
			n[g.lan] = n.get(g.lan, 0) + 1
			g.ip = "10.77.1.%d" % (8 + n[g.lan])
			g.host = "server" if n[g.lan] == 1 else "server%d" % n[g.lan]
			ip[3] = 8 + n[g.lan]
		list.append({"id": g.uid, "lan": g.lan if there else 0, "ip": ip, "name": g.host})
		if not _serving.has(g.uid):
			list[-1].kept = g.kept
	if list.is_empty() and _serving.is_empty():
		return
	_serving = list.map(func(s): return s.id)
	var err := BoardSim.server_tell(JSON.stringify(list))
	if err != "":
		push_error("server: " + err)


# ---- who is there

## Whether the phone line is on this network.
func online(lan: int) -> bool:
	var home := find_gear(HOME)
	return home != null and home.on and home.lan == lan


## Chips that something on a network can reach: address to {id, name, rssi, by}.
func devices(lan: int) -> Dictionary:
	var out := {}
	for id in chips:
		var c: Dictionary = chips[id]
		var name_: String = Parts.INFO[c.part.kind].name
		if c.has("own") and c.own.lan == lan:
			out["192.168.4.1"] = {"id": id, "name": name_, "rssi": 0, "by": c.own.ssid}
		elif c.get("lan", 0) == lan:
			for s in sources:
				if s.bssid == Array(c.bssid):
					out[c.ip] = {"id": id, "name": name_, "rssi": roundi(reach(s, c)), "by": s.ssid, "bssid": s.bssid}
	return out


# ---- cables

func ports_used(g: NetGear) -> int:
	return cables.filter(func(c): return g in [c.a, c.b]).size()


func ports_free(g: NetGear) -> int:
	return NetGear.KINDS[g.model].ports - ports_used(g)


## The way a cable takes along the ground, through the garage door if it has to, and through the door of a shed.
static func way(a: Vector3, b: Vector3) -> PackedVector3Array:
	var from := Shed.around(a)
	var to := Shed.around(b)
	if from != to:
		var out_ := PackedVector3Array()
		if from:
			var gate := from.doorway(FLOOR)
			out_.append_array([a, Vector3(a.x, minf(FLOOR, a.y), a.z), gate[0]])
			out_.append_array(way(gate[1], b))
		else:
			var gate := to.doorway(FLOOR)
			out_.append_array(way(a, gate[1]))
			out_.append_array([gate[0], Vector3(b.x, minf(FLOOR, b.y), b.z), b])
		return out_
	var out := PackedVector3Array([a, Vector3(a.x, minf(FLOOR, a.y), a.z)])
	var in_a := Game.rooms[0].has_point(a)
	if in_a != Game.rooms[0].has_point(b):
		var t := clampf((3.1 - a.z) / (b.z - a.z), 0.0, 1.0) if absf(b.z - a.z) > 0.01 else 0.5
		var x := clampf(lerpf(a.x, b.x, t), -1.4, 1.4)
		for z in ([2.8, 3.5] if in_a else [3.5, 2.8]):
			out.append(Vector3(x, FLOOR, z))
	out.append(Vector3(b.x, minf(FLOOR, b.y), b.z))
	out.append(b)
	return out


static func metres(a: Vector3, b: Vector3) -> float:
	var sum := 0.0
	var pts := way(a, b)
	for i in pts.size() - 1:
		sum += pts[i].distance_to(pts[i + 1])
	return sum


## The shortest kind of cable that reaches from one to the other, "" when none does.
static func fitting(a: NetGear, b: NetGear) -> String:
	var need := metres(a.plug_point(), b.plug_point())
	for k in Goods.CABLES:
		if Goods.CABLES[k].metres >= need:
			return k
	return ""


## The shortest cable in the drawers that reaches, "" when there is none.
func cable_for(a: NetGear, b: NetGear) -> String:
	var need := metres(a.plug_point(), b.plug_point())
	for k in Goods.CABLES:
		if Goods.CABLES[k].metres >= need and main.bank.has(k):
			return k
	return ""


func joined(a: NetGear, b: NetGear) -> bool:
	return cables.any(func(c): return a in [c.a, c.b] and b in [c.a, c.b])


func plug(a: NetGear, b: NetGear, kind: String) -> void:
	main.bank.take(kind)
	_add_cable(a, b, kind)
	# An access point that is new takes over the network it is plugged into.
	_find_lans()
	for pair in [[a, b], [b, a]]:
		if pair[0].model == "ap_mast" and not pair[0].named:
			for g in gear():
				if g.model == "router" and g.lan == pair[1].lan:
					pair[0].ssid = g.ssid
					pair[0].password = g.password
					pair[0].named = true
	Sounds.play("click", a.global_position)
	tick()


func _add_cable(a: NetGear, b: NetGear, kind: String) -> void:
	var mesh := MeshInstance3D.new()
	mesh.material_override = MeshKit.mat(Goods.CABLES[kind].color, 0.5)
	add_child(mesh)
	cables.append({"a": a, "b": b, "kind": kind, "mesh": mesh, "from": Vector3.INF, "to": Vector3.INF})


func unplug(c: Dictionary) -> void:
	c.mesh.queue_free()
	cables.erase(c)
	main.bank.give(c.kind)
	Sounds.play("click", c.a.global_position, -4.0, 0.8)
	tick()


## Lays cables anew whose ends moved, and pulls out those that are too short by now.
func _check_cables() -> void:
	for c in cables.duplicate():
		var from: Vector3 = c.a.plug_point()
		var to: Vector3 = c.b.plug_point()
		if from.is_equal_approx(c.from) and to.is_equal_approx(c.to):
			continue
		if metres(from, to) > Goods.CABLES[c.kind].metres + 0.5:
			cables.erase(c)
			c.mesh.queue_free()
			main.bank.give(c.kind)
			Sounds.play("click", from, -4.0, 0.8)
			main.toast("The %s was too short and came out. It is back in your drawers." % Goods.CABLES[c.kind].name.to_lower())
			continue
		c.from = from
		c.to = to
		var pts := way(from, to)
		var line := PackedVector3Array([pts[0]])
		for i in pts.size() - 1:
			var long := pts[i].distance_to(pts[i + 1])
			var flat := absf(pts[i].y - pts[i + 1].y) < 0.05
			var side := (pts[i + 1] - pts[i]).cross(Vector3.UP).normalized() * 0.09
			var n := maxi(ceili(long / 0.4), 1)
			for k in range(1, n + 1):
				var t := float(k) / n
				line.append(pts[i].lerp(pts[i + 1], t) + (side * sin(t * long * 1.1) * sin(t * PI) if flat else Vector3.ZERO))
		c.mesh.mesh = MeshKit.tube(line, 0.0035, 6)


# ---- saving

func to_save() -> Array:
	return cables.map(func(c): return [c.a.uid, c.b.uid, c.kind])


func from_save(list: Array) -> void:
	for c in list:
		var a := find_gear(int(c[0]))
		var b := find_gear(int(c[1]))
		if a and b and Goods.CABLES.has(c[2]):
			_add_cable(a, b, c[2])
