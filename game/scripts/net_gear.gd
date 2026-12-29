class_name NetGear
extends Furniture
## A box with a network plug or an antenna: routers, access points, repeaters, switches and servers.

## gain is how strong the antenna is in dB, rod how flat it sends: a flat one reaches further along
## the ground and less far up. top is where the antenna is, plug where the cables go.
const KINDS := {
	"router": {"gain": 2.0, "rod": 1.0, "ports": 4, "top": Vector3(0, 0.11, 0), "plug": Vector3(0.05, 0.016, -0.06)},
	"ap_mast": {"gain": 5.0, "rod": 1.5, "ports": 1, "top": Vector3(0, 2.32, 0), "plug": Vector3(0, 0.10, -0.03)},
	"repeater": {"gain": 1.0, "rod": 1.0, "ports": 0, "top": Vector3(0, 0.10, 0), "plug": Vector3.ZERO},
	"switch": {"ports": 8, "top": Vector3(0, 0.03, 0), "plug": Vector3(0, 0.014, -0.05)},
	"server": {"gain": 0.0, "rod": 0.0, "ports": 1, "top": Vector3(0, 0.03, 0), "plug": Vector3(0.03, 0.02, -0.062)},
}

static var next_uid := Network.HOME + 1

var uid := 0
var ssid := ""
var password := ""
var named := false  ## the player or a router gave it its name
var on := true
var lan := 0
var uplink := {}  ## what a repeater, or a server without a cable, hears: {rssi, from}
var wired := false  ## a cable leads to something that is on
var ip := ""  ## of a server on a network
var host := ""  ## and its name there
var called := ""  ## the name it always has: the power meter is no server of the player's
var kept := {}  ## a server's messages that outlast being switched off: topic to text
var _lamp: StandardMaterial3D


func _init(which := "router") -> void:
	super(which)
	title = Goods.FURNITURE[which].name
	uid = next_uid
	next_uid += 1
	ssid = {"router": "router%d" % uid, "ap_mast": "mast%d" % uid, "repeater": Game.WIFI_SSID, "server": Game.WIFI_SSID}.get(which, "")
	password = Game.WIFI_PASSWORD


func _ready() -> void:
	super()
	for m in find_children("lamp*", "MeshInstance3D", true, false):
		if _lamp == null:
			_lamp = m.material_override.duplicate()
		m.material_override = _lamp


func use_hint() -> String:
	return "open its settings"


func use(main: Node) -> void:
	main.open_gear(self)


func plug_point() -> Vector3:
	return to_global(KINDS[model].plug)


func antenna() -> Dictionary:
	return {"at": to_global(KINDS[model].top), "gain": KINDS[model].gain, "rod": KINDS[model].rod, "up": global_basis.y}


## What it sends out, for Network.sources.
func source() -> Dictionary:
	return antenna().merged({"ssid": ssid, "password": password, "bssid": [2, 0x48, 0x48, 0, uid >> 8 & 255, uid & 255],
		"channel": [6, 11, 1][uid % 3], "lan": lan, "gear": self})


## What is wrong with it, if anything.
func ailing() -> String:
	if not on:
		return "It is switched off."
	if model == "repeater" and uplink.is_empty():
		return "It can't hear \"%s\" from here. Bring it closer to the router." % ssid
	if model == "server" and not wired and uplink.is_empty():
		return "It is on no network: it can't hear \"%s\" from here. Bring it closer, or plug in a cable." % ssid
	return ""


func _process(_d: float) -> void:
	if _lamp:
		var bad := ailing() != ""
		_lamp.emission = Color(1.0, 0.15, 0.08) if bad else Color(0.2, 1.0, 0.35)
		_lamp.emission_energy_multiplier = 0.0 if not on else 2.5 if bad or fmod(Time.get_ticks_msec() / 1000.0 + uid * 0.37, 1.3) > 0.12 else 0.4


## Small boxes also go onto shelves above the eye: look at the shelf's edge.
func aim(eye: Vector3, look: Vector3, yaw: float) -> void:
	super(eye, look, yaw)
	if model == "ap_mast":
		return
	var space := get_world_3d().direct_space_state
	var hit := _ray(space, eye, eye + look * 2.6)
	if hit and absf(hit.normal.y) < 0.7 and hit.position.y > 0.5:
		var over: Vector3 = hit.position - Vector3(hit.normal.x, 0, hit.normal.z).normalized() * 0.07
		var low := _ray(space, over + Vector3(0, 0.12, 0), over)
		if low and low.normal.y > 0.7:
			goal = Transform3D(Basis(Vector3.UP, yaw + turn), low.position)
			trouble = _trouble(space, eye)


func to_save() -> Dictionary:
	var s := {"uid": uid, "ssid": ssid, "password": password, "named": named, "on": on}
	if model == "server":
		if on:
			kept = BoardSim.server_kept(uid)
		s.kept = kept
	return s


func from_save(s: Dictionary) -> void:
	uid = int(s.uid)
	next_uid = maxi(next_uid, uid + 1)
	ssid = s.ssid
	password = s.password
	named = s.named
	on = s.on
	kept = s.get("kept", {})


# ---- models

static func model_of(n: Node3D, which: String) -> Array:
	var black := MeshKit.mat(Color(0.09, 0.095, 0.105), 0.4)
	var white := MeshKit.mat(Color(0.88, 0.89, 0.9), 0.4)
	match which:
		"router":
			MeshKit.slab(n, Vector3(0.19, 0.03, 0.11), 0.02, black)
			for s in [-1, 0, 1]:
				MeshKit.cyl(n, 0.0045, 0.15, black, Vector3(s * 0.07, 0.10, -0.042), Vector3(0, 0, -s * 14))
			for i in 5:
				_lamp_at(n, i, Vector3(-0.04 + i * 0.018, 0.016, 0.055))
			_sockets(n, 4, Vector3(0.05, 0.016, -0.0555))
			return [[Vector3(0.19, 0.14, 0.11), Vector3(0, 0.07, 0)]]
		"repeater":
			var blue := MeshKit.mat(Color(0.24, 0.36, 0.46), 0.45)
			MeshKit.slab(n, Vector3(0.085, 0.055, 0.05), 0.012, blue)
			for s in [-1, 1]:
				MeshKit.cyl(n, 0.004, 0.1, blue, Vector3(s * 0.034, 0.095, -0.01))
			_lamp_at(n, 0, Vector3(0, 0.032, 0.0255))
			MeshKit.label(n, "REPEATER", Vector3(0, 0.016, 0.0258), 5.0, Color(0.85, 0.9, 0.95), Vector3.ZERO)
			return [[Vector3(0.09, 0.14, 0.055), Vector3(0, 0.07, 0)]]
		"switch":
			MeshKit.box(n, Vector3(0.20, 0.028, 0.095), MeshKit.mat(Color(0.12, 0.24, 0.42), 0.4, 0.5), Vector3(0, 0.014, 0))
			_sockets(n, 8, Vector3(0, 0.014, -0.048))
			for i in 8:
				_lamp_at(n, i, Vector3(-0.07 + i * 0.02, 0.014, 0.048))
			return [[Vector3(0.20, 0.03, 0.095), Vector3(0, 0.015, 0)]]
		"server":
			# A small computer without a fan: ribs on top carry the warmth away.
			var dark := MeshKit.mat(Color(0.13, 0.14, 0.16), 0.45, 0.6)
			MeshKit.slab(n, Vector3(0.13, 0.034, 0.12), 0.008, dark)
			for i in 11:
				MeshKit.box(n, Vector3(0.004, 0.008, 0.106), dark, Vector3(-0.055 + i * 0.011, 0.038, 0))
			MeshKit.box(n, Vector3(0.018, 0.007, 0.002), MeshKit.mat(Color(0.1, 0.2, 0.55), 0.4), Vector3(-0.045, 0.017, 0.0605))
			MeshKit.box(n, Vector3(0.018, 0.007, 0.002), MeshKit.mat(Color(0.1, 0.2, 0.55), 0.4), Vector3(-0.02, 0.017, 0.0605))
			_lamp_at(n, 0, Vector3(0.05, 0.017, 0.0605))
			MeshKit.label(n, "SERVER", Vector3(0.02, 0.017, 0.0608), 5.0, Color(0.8, 0.82, 0.85), Vector3.ZERO)
			_sockets(n, 1, Vector3(0.03, 0.02, -0.0605))
			return [[Vector3(0.13, 0.042, 0.12), Vector3(0, 0.021, 0)]]
	# A mast on a cross of feet, with a weatherproof box and two rods at the top.
	var steel := MeshKit.mat(Color(0.62, 0.64, 0.67), 0.4, 0.8)
	for i in 4:
		var a := i * PI / 2 + PI / 4
		MeshKit.add(n, MeshKit.tube(PackedVector3Array([Vector3(0, 0.1, 0), Vector3(cos(a) * 0.38, 0.012, sin(a) * 0.38)]), 0.012), steel)
		MeshKit.cyl(n, 0.03, 0.012, black, Vector3(cos(a) * 0.38, 0.006, sin(a) * 0.38))
	MeshKit.cyl(n, 0.018, 2.0, steel, Vector3(0, 1.08, 0))
	MeshKit.box(n, Vector3(0.15, 0.2, 0.06), white, Vector3(0, 2.0, 0.045))
	_lamp_at(n, 0, Vector3(0, 1.93, 0.077))
	for s in [-1, 1]:
		MeshKit.cyl(n, 0.009, 0.36, white, Vector3(s * 0.055, 2.28, 0.045))
	MeshKit.add(n, MeshKit.tube(PackedVector3Array([Vector3(0, 0.10, -0.03), Vector3(0, 0.6, -0.022), Vector3(0, 1.9, -0.022), Vector3(0, 1.94, 0.02)]), 0.004), black)
	return [[Vector3(0.05, 2.1, 0.05), Vector3(0, 1.05, 0)], [Vector3(0.16, 0.56, 0.08), Vector3(0, 2.18, 0.045)], [Vector3(0.52, 0.1, 0.52), Vector3(0, 0.055, 0)]]


static func _lamp_at(n: Node3D, i: int, at: Vector3) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.1, 0.2, 0.12)
	m.emission_enabled = true
	m.emission = Color(0.2, 1.0, 0.35)
	m.emission_energy_multiplier = 2.5
	MeshKit.box(n, Vector3(0.006, 0.003, 0.002), m, at).name = "lamp%d" % i


static func _sockets(n: Node3D, count: int, mid: Vector3) -> void:
	for i in count:
		var x := (i - (count - 1) / 2.0) * 0.0205
		MeshKit.box(n, Vector3(0.0165, 0.013, 0.002), MeshKit.mat(Color(0.75, 0.76, 0.78), 0.35, 0.7), mid + Vector3(x, 0, 0))
		MeshKit.box(n, Vector3(0.012, 0.009, 0.002), MeshKit.mat(Color(0.02, 0.02, 0.02), 0.8), mid + Vector3(x, 0, -0.0006))
