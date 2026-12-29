class_name AppBrowser
extends VBoxContainer
## A small web browser for the pages boards serve on the laptop's network, without scripts or styles,
## and for sites that are part of the game: the shop, the video channel and the router's own page.

const HOME := "http://router/"
const SETTINGS := "http://router/settings"
const PATIENCE := 12.0  ## seconds that a board may take to answer
const SITES := {"partsbin": "Parts Bin, the shop", "tinkertube": "TinkerTube, your videos", "rocketclub": "The rocket club"}

var desk: Desk
var _bar := LineEdit.new()
var _page := RichTextLabel.new()
var _sites := {}  ## host to the page that is built in
var _more := {}  ## the sites that addons bring, see Addon.sites
var _http := HTTPRequest.new()
var _at := ""
var _back: Array[String] = []
var _live := PanelContainer.new()  ## says whether a page that reloads itself is up to date
var _live_text: Label
var _again := 0.0  ## seconds between reloads, 0 for a page that stays as it is
var _next := 0.0
var _patience := PATIENCE  ## a page that reloads itself soon gets less, see _loaded
var _asked := 0.0
var _good := -1.0  ## when the page was last loaded, in seconds since the start; -1: not yet
var _box := GearBox.new()
var _pictures := PagePictures.new()
var _plain := ""  ## the page's text, with the addresses of its pictures
var _settings := PanelContainer.new()


func _ready() -> void:
	var top := HBoxContainer.new()
	add_child(top)
	Ui.button(top, "Back", back)
	Ui.button(top, "Reload", func(): go(_at, false))
	Ui.button(top, "Devices", func(): go(HOME))
	Ui.button(top, "Parts Bin", func(): go("http://partsbin/"), "The web shop")
	Ui.button(top, "TinkerTube", func(): go("http://tinkertube/"), "Your video channel")
	Ui.button(top, "Rocket Club", func(): go("http://rocketclub/"), "Your flights, and badges that open up motors")
	for a in desk.main.addons:
		_more.merge(a.sites())
	for host in _more:
		Ui.button(top, _more[host][0], go.bind("http://%s/" % host), _more[host][1])
	_bar.size_flags_horizontal = SIZE_EXPAND_FILL
	_bar.text_submitted.connect(func(t): go(t))
	top.add_child(_bar)
	_page.size_flags_vertical = SIZE_EXPAND_FILL
	_page.bbcode_enabled = true
	_page.selection_enabled = true
	_page.add_theme_stylebox_override("normal", Ui.box(Color(0.965, 0.96, 0.945), 4, Color.TRANSPARENT, Vector2(40, 28)))
	_page.add_theme_color_override("default_color", Color(0.13, 0.13, 0.14))
	_page.add_theme_font_size_override("normal_font_size", 18)
	_page.add_theme_font_size_override("bold_font_size", 18)
	_page.meta_clicked.connect(func(m): go(_absolute(str(m))))
	add_child(_page)
	_live.visible = false
	_live_text = Ui.label(_live, "", 14, Color.WHITE)
	add_child(_live)
	_settings.size_flags_vertical = SIZE_EXPAND_FILL
	_settings.visible = false
	var scroll := ScrollContainer.new()
	_settings.add_child(scroll)
	_box.net = desk.main.network
	_box.custom_minimum_size.x = 620
	scroll.add_child(_box)
	add_child(_settings)
	_http.max_redirects = 0
	add_child(_http)
	_http.request_completed.connect(_loaded)
	_pictures.open = func(url: String) -> int: return _port(url.get_slice("/", 2))
	_pictures.resized.connect(func(): _page.text = _pictures.put_in(_plain, _absolute))
	add_child(_pictures)
	go(HOME, false)


func back() -> void:
	if _back:
		go(_back.pop_back(), false)


## The Parts Bin, with one thing in view.
func shop_for(goods: String) -> void:
	go("http://partsbin/")
	if _sites.has("partsbin"):
		_sites.partsbin.look_for(goods)


func network() -> Network:
	return desk.main.network


## True for the address of a site that is part of the game.
func built_in(host: String) -> bool:
	return SITES.has(host) or _more.has(host)


## The network this computer is on, 0 for none.
func lan() -> int:
	return desk.laptop.wifi.on.get("lan", 0)


## Boards on the same network: address to what Network.devices says.
func devices() -> Dictionary:
	return network().devices(lan()) if lan() else {}


func _absolute(link: String) -> String:
	if link.contains("://"):
		return link
	var host := _at.get_slice("/", 2)
	if link.begins_with("/"):
		return "http://" + host + link
	return "http://" + host + "/" + link


func go(url: String, remember := true) -> void:
	url = url.strip_edges()
	if not url.contains("://"):
		url = "http://" + url
	if url.count("/") < 3:
		url += "/"
	if remember and _at != "" and _at != url:
		_back.append(_at)
	_at = url
	_bar.text = url
	_again = 0.0
	_good = -1.0
	_patience = PATIENCE
	_live.visible = false
	_http.cancel_request()
	_pictures.clear()
	var host := url.get_slice("/", 2).get_slice(":", 0)
	var here: Dictionary = desk.laptop.wifi.on
	var server := _server(host)
	_show_site("server" if server else host if here and built_in(host) and network().online(lan()) else "")
	if here.is_empty():
		_fail("Not connected", "This computer is on no network. Click the bars at the bottom right to pick one.")
	elif built_in(host):
		if not network().online(lan()):
			_fail("No internet", "The network \"%s\" isn't joined to the router in the garage, which has the phone line." % here.ssid)
	elif server:
		_sites.server.show_server(server)
	elif host.begins_with("server"):
		_fail("No server", "There is no \"%s\" on this network. The Parts Bin sells one, under Network: switch it on, and plug it into the router or let it join the Wi-Fi." % host)
	elif url == HOME:
		_show_router()
	elif url == SETTINGS:
		_page.visible = false
		_settings.visible = true
		_box.show_gear(_router())
	else:
		_page.text = "Loading..."
		_load()


func _fail(head: String, why: String) -> void:
	_page.text = "[font_size=28][b]%s[/b][/font_size]\n\n%s" % [head.replace("[", "[lb]"), why.replace("[", "[lb]")]


## The port on this computer that leads to a board's: 0 when nobody has that address, less when nothing listens.
func _port(where: String) -> int:
	return BoardSim.radio_open(Network.LAPTOP + desk.main.computers.find(desk.laptop), where.get_slice(":", 0), where.get_slice(":", 1).to_int() if where.contains(":") else 80)


## Fetches the page from the board that has its address.
func _load() -> void:
	var where := _at.get_slice("/", 2)
	var host := where.get_slice(":", 0)
	var to := _port(where)
	if to == 0:
		_no_answer("Can't reach " + host, "Nobody with that address answers on \"%s\". It may be out of range, or on another network. The Devices button lists who is there." % desk.laptop.wifi.on.get("ssid", ""))
	elif to < 0:
		_no_answer("No answer", "The board is on the network, but nothing listens at that port.")
	else:
		_http.cancel_request()
		_http.timeout = _patience
		_asked = _now()
		var err := _http.request("http://127.0.0.1:%d%s" % [to, _at.substr(_at.find("/", 7))], ["Host: " + host])
		if err != OK:
			_fail("That address doesn't work", error_string(err))


## A live page stays up when the board can't be reached any more, and says how old it is.
func _no_answer(head: String, why: String) -> void:
	if _good < 0.0:
		_fail(head, why)


## The server of this network that has a name or an address, or null.
func _server(host: String) -> NetGear:
	var all := network().servers(lan()) if lan() else {}
	for h in all:
		if host in [h, all[h].ip]:
			return all[h]
	return null


func _show_site(host: String) -> void:
	_settings.visible = false
	var own := built_in(host) or host == "server"
	if own and not _sites.has(host):
		var p: PanelContainer = _more[host][2].new() if _more.has(host) else {"partsbin": PageShop, "tinkertube": PageTube, "rocketclub": PageClub, "server": PageServer}[host].new()
		p.desk = desk
		p.size_flags_vertical = SIZE_EXPAND_FILL
		_sites[host] = p
		add_child(p)
	for h in _sites:
		_sites[h].visible = h == host
	_page.visible = not own


## The box whose page this is: the access point the laptop is on, or null on a board's own network.
func _router() -> NetGear:
	for s in network().sources:
		if s.has("gear") and s.bssid == desk.laptop.wifi.on.get("bssid"):
			return s.gear
	return null


func _show_router() -> void:
	var on: Dictionary = desk.laptop.wifi.on
	if on.is_empty():
		_fail("Not connected", "This computer is on no network. Click the bars at the bottom right to pick one.")
		return
	var box := _router()
	var t := "[font_size=28][b]%s[/b][/font_size]\n\nNetwork [b]%s[/b], %s\n" % [(box.title if box else "A board's own network"), on.ssid.replace("[", "[lb]"),
		"password [b]%s[/b]" % on.password.replace("[", "[lb]") if on.password else "open to everyone"]
	if box:
		t += "[url=%s]Settings[/url]\n" % SETTINGS
	t += "\n[b]Connected boards[/b]\n"
	var list := devices()
	for ip in list:
		t += "\n[url=http://%s/]%s[/url]   %s%s" % [ip, ip, list[ip].name, "   %d dBm" % list[ip].rssi if list[ip].rssi else ""]
	if list.is_empty():
		t += "\nNone. A board shows up here once its sketch has joined this network."
	var servers := network().servers(lan())
	if servers:
		t += "\n\n[b]Servers[/b]\n"
		for h in servers:
			t += "\n[url=http://%s/]%s[/url]   %s, at %s" % [h, h, "what power costs" if servers[h].called else "what your boards say", servers[h].ip]
	if network().online(lan()):
		t += "\n\n[b]On the web[/b]\n"
		for s in SITES:
			t += "\n[url=http://%s/]%s[/url]" % [s, SITES[s]]
		for s in _more:
			t += "\n[url=http://%s/]%s[/url]   %s" % [s, _more[s][0], _more[s][1]]
	if _page.text != t:
		_page.text = t


## What a chip sends on its first connection after a start can get lost on the way, and then comes again after 1, 3 or 7 seconds.
## A page that is loaded again and again doesn't wait for that: a new request gets through at once. One that is always
## slow gets more time with each try.
func _loaded(result: int, code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_TIMEOUT and _again > 0.0:
		_patience = minf(_patience * 2.0, PATIENCE)
		_next = _now()
		return
	if result != HTTPRequest.RESULT_SUCCESS and not (result == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED and code >= 300):
		_no_answer("No answer", "The board is on the network but nothing answered. Is a web server running in its sketch?")
		return
	_good = _now()
	_patience = clampf((_good - _asked) * 4.0, 2.5, PATIENCE)
	var type := "text/html"
	var saves := false
	for h in headers:
		var k := h.get_slice(":", 0).to_lower()
		var v := h.substr(h.find(":") + 1).strip_edges()
		if k == "content-type":
			type = v
		elif k == "content-disposition" and v.contains("attachment"):
			saves = true
		elif k == "location" and code >= 300 and code < 400:
			go(_absolute(v), false)
			return
	if code == 200 and (saves or type.contains("csv")):
		var name_ := _at.get_file().get_slice("?", 0).validate_filename()
		var f := FileAccess.open(Paths.downloads().path_join(name_), FileAccess.WRITE)
		f.store_buffer(body)
		f.close()
		_page.text = "[font_size=28][b]Downloaded %s[/b][/font_size]\n\n%.1f kB. It is open in the Data program." % [name_, body.size() / 1024.0]
		desk.data.open(name_)
		return
	var text := body.get_string_from_utf8()
	_plain = to_bbcode(text) if type.contains("html") else _picture(_at) if type.begins_with("image/") else text.replace("[", "[lb]")
	var page := _pictures.put_in(_plain, _absolute)
	if page != _page.text:
		_page.text = page
	_again = reload_after(text) if type.contains("html") else 0.0
	_next = _good + _again


## The text for a picture on a page.
static func _picture(src: String, width := "") -> String:
	return "[img%s]%s[/img]" % [" width=%d" % width.to_int() if width.to_int() > 0 else "", src.replace("[", "").replace("]", "")]


static func _now() -> float:
	return Time.get_ticks_msec() / 1000.0


## Seconds after which a page wants to be loaded again: <meta http-equiv="refresh" content="1">
static func reload_after(html: String) -> float:
	var m := RegEx.create_from_string("(?i)<meta[^>]*http-equiv\\s*=\\s*['\"]?refresh['\"]?[^>]*>").search(html)
	return maxf(_attr(m.get_string(), "content").to_float(), 0.2) if m else 0.0


## Turns simple HTML into what RichTextLabel understands.
static func to_bbcode(html: String) -> String:
	var out := ""
	var i := 0
	var stack: Array[String] = []
	html = html.replace("\r", "")
	var skip := RegEx.create_from_string("(?is)<(script|style|head|title)\\b.*?</\\1>|<!--.*?-->|<!doctype[^>]*>")
	html = skip.sub(html, "", true)
	while i < html.length():
		if html[i] != "<":
			var to := html.find("<", i)
			if to < 0:
				to = html.length()
			var s := html.substr(i, to - i)
			s = RegEx.create_from_string("\\s+").sub(s, " ", true).xml_unescape().replace("&nbsp;", " ").replace("&deg;", "°")
			if not (s == " " and (out == "" or out.ends_with("\n"))):
				out += s.replace("[", "[lb]")
			i = to
			continue
		var end := html.find(">", i)
		if end < 0:
			break
		var tag := html.substr(i + 1, end - i - 1).strip_edges()
		i = end + 1
		var closing := tag.begins_with("/")
		var name_ := tag.trim_prefix("/").get_slice(" ", 0).trim_suffix("/").to_lower()
		match name_:
			"h1", "h2", "h3":
				out += "[/b][/font_size]\n\n" if closing else ("" if out == "" or out.ends_with("\n") else "\n") + "[font_size=%d][b]" % {"h1": 30, "h2": 25, "h3": 21}[name_]
			"b", "strong":
				out += "[/b]" if closing else "[b]"
			"i", "em":
				out += "[/i]" if closing else "[i]"
			"p", "div", "form", "table", "ul", "ol":
				if closing:
					out += "\n\n" if name_ == "p" else "\n"
			"br", "tr":
				if not closing:
					out += "\n"
			"li":
				if not closing:
					out += "\n   -  "
			"td", "th":
				if closing:
					out += "    "
			"img":
				if _attr(tag, "src") != "":
					out += _picture(_attr(tag, "src"), _attr(tag, "width"))
			"hr":
				out += "\n" + "_".repeat(40) + "\n"
			"a", "button":
				if closing:
					out += stack.pop_back() if stack else ""
				else:
					var href := _attr(tag, "href")
					if href == "":
						# Buttons that go somewhere: onclick="location.href='/on'"
						var m := RegEx.create_from_string("location(?:\\.href)?\\s*=\\s*['\"]([^'\"]+)").search(tag)
						href = m.get_string(1) if m else ""
					out += "[url=%s][color=#1a5fb4]" % href if href != "" else ""
					stack.append("[/color][/url]" if href != "" else "")
	return out.strip_edges()


static func _attr(tag: String, name_: String) -> String:
	var m := RegEx.create_from_string("(?i)\\b" + name_ + "\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)'|([^\\s>]+))").search(tag)
	return m.get_string(1) + m.get_string(2) + m.get_string(3) if m else ""


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		_pictures.rest()
		return
	_pictures.poll(delta)
	# An address that never stops sending is a live picture without a page around it.
	if _http.get_http_client_status() == HTTPClient.STATUS_BODY and _http.get_body_size() < 0 and _http.get_downloaded_bytes() > 30000:
		_http.cancel_request()
		_plain = _picture(_at)
		_page.text = _pictures.put_in(_plain, _absolute)
	var since := _pictures.age()
	if since >= 0.0:
		_say_live(since > 2.0, since)
	if _at == HOME and Engine.get_process_frames() % 60 == 0:
		_show_router()
	if _again > 0.0:
		if _now() > _next and _http.get_http_client_status() == HTTPClient.STATUS_DISCONNECTED:
			_next = _now() + _again
			_load()
		var age := _now() - _good
		_say_live(age > maxf(_again * 2.0, _again + 1.5), age)


func _say_live(late: bool, age: float) -> void:
	_live.visible = true
	_live_text.text = "No signal for %d s. This is the last that came through." % age if late else "Live"
	_live.add_theme_stylebox_override("panel", Ui.box(Color(0.75, 0.2, 0.12) if late else Color(0.12, 0.45, 0.22), 4, Color.TRANSPARENT, Vector2(12, 5)))
