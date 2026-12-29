class_name CatScreen
extends Node3D
## The little screen by Priya's door. It is on her guest Wi-Fi like any other computer, opens the page of every board
## it finds there, and shows the first picture that a page has. What it shows is what the sketch really sent.

const ID := Network.LAPTOP + 500000  ## its number on the air, far from those of the player's computers
const LOOK := 1.5  ## seconds between two pages it tries
const OLD := 3.0  ## seconds after which a picture isn't live any more

var net: Network
var home: NetGear  ## the router it belongs to
var on := false
var chip := 0  ## whose page it shows, or 0

var _wifi := Wlan.new()
var _pictures := PagePictures.new()
var _http := HTTPRequest.new()
var _at := ""  ## the page it is loading
var _asked := 0  ## and whose it is
var _turn := 0
var _wait := 0.0
var _glass: StandardMaterial3D
var _says: Label3D


func _init(net_: Network, home_: NetGear) -> void:
	net = net_
	home = home_
	_wifi.known = {home.ssid: home.password}
	_wifi.wanted = home.ssid


func _ready() -> void:
	MeshKit.box(self, Vector3(0.40, 0.27, 0.022), MeshKit.mat(Color(0.9, 0.9, 0.88), 0.4), Vector3(0, 0, 0.011))
	_glass = MeshKit.mat(Color(0.03, 0.04, 0.05), 0.2)
	_glass.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var glass := QuadMesh.new()
	glass.size = Vector2(0.32, 0.24)
	MeshKit.add(self, glass, _glass, Vector3(0, 0, 0.0235))
	_says = MeshKit.label(self, "", Vector3(0, 0, 0.0245), 13.0, Color(0.6, 0.68, 0.72))
	add_child(_pictures)
	_pictures.open = _port
	_http.timeout = 6.0
	add_child(_http)
	_http.request_completed.connect(_loaded)


## True while a live picture is on it.
func live() -> bool:
	return chip != 0


func _port(url: String) -> int:
	var where := url.get_slice("/", 2)
	return BoardSim.radio_open(ID, where.get_slice(":", 0), where.get_slice(":", 1).to_int() if where.contains(":") else 80)


func _process(delta: float) -> void:
	visible = on
	if not on:
		if net.guests.erase(ID):
			_http.cancel_request()
			_pictures.clear()
			_show(null)
		return
	net.guests[ID] = {"at": global_position, "wifi": _wifi}
	_pictures.poll(delta)
	var p: PagePictures.Picture = _pictures.all.values()[0] if _pictures.all else null
	if p and p.count and not p.stream and p.since > 1.0:  # a page with a single picture: look again every second
		p.count = 0
		p.wait = 0.0
	_show(p if p and p.count and p.since < OLD else null)
	# An address that never stops sending is a live picture without a page around it.
	if _http.get_http_client_status() == HTTPClient.STATUS_BODY and _http.get_body_size() < 0 and _http.get_downloaded_bytes() > 30000:
		_http.cancel_request()
		_open(_at)
	_wait -= delta
	if _wait <= 0.0 and not live():
		_wait = LOOK
		_try_next()


## Opens the page of the next board that is on her Wi-Fi.
func _try_next() -> void:
	var there := net.devices(home.lan)
	if there.is_empty() or _http.get_http_client_status() != HTTPClient.STATUS_DISCONNECTED:
		return
	_turn += 1
	var ip: String = there.keys()[_turn % there.size()]
	var port := _port("http://%s/" % ip)
	if port > 0:
		_at = "http://%s/" % ip
		_asked = there[ip].id
		_http.request("http://127.0.0.1:%d/" % port, ["Host: " + ip])


func _loaded(result: int, _code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or not on:
		return
	var m := RegEx.create_from_string("(?i)<img[^>]*\\bsrc\\s*=\\s*[\"']?([^\"' >]+)").search(body.get_string_from_utf8())
	if m:
		var to := m.get_string(1)
		_open(to if to.begins_with("http") else _at + to.trim_prefix("/"))


func _open(url: String) -> void:
	_pictures.put_in("[img]%s[/img]" % url, func(u): return u)


func _show(p: PagePictures.Picture) -> void:
	chip = _asked if p else 0
	_glass.albedo_texture = p.texture if p else null
	_glass.albedo_color = Color.WHITE if p else Color(0.03, 0.04, 0.05)
	_says.text = "" if p else "Wi-Fi: %s\nNo picture yet" % home.ssid
