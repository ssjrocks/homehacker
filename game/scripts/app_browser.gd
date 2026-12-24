class_name AppBrowser
extends VBoxContainer
## A small web browser for the pages boards serve on the garage Wi-Fi, without scripts or styles,
## and for two sites that are part of the game: the shop and the video channel.

const HOME := "http://router/"
const SITES := {"partsbin": "Parts Bin, the shop", "tinkertube": "TinkerTube, your videos"}

var desk: Desk
var _bar := LineEdit.new()
var _page := RichTextLabel.new()
var _sites := {}  ## host to the page that is built in
var _http := HTTPRequest.new()
var _at := ""
var _back: Array[String] = []


func _ready() -> void:
	var top := HBoxContainer.new()
	add_child(top)
	Ui.button(top, "Back", back)
	Ui.button(top, "Reload", func(): go(_at, false))
	Ui.button(top, "Devices", func(): go(HOME))
	Ui.button(top, "Parts Bin", func(): go("http://partsbin/"), "The web shop")
	Ui.button(top, "TinkerTube", func(): go("http://tinkertube/"), "Your video channel")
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
	_http.timeout = 12.0
	_http.max_redirects = 0
	add_child(_http)
	_http.request_completed.connect(_loaded)
	go(HOME, false)


func back() -> void:
	if _back:
		go(_back.pop_back(), false)


## Boards that are on the Wi-Fi: address to {port, name}.
func devices() -> Dictionary:
	var out := {}
	if desk and desk.main:
		for b in desk.main.boards:
			for d in b.chips():
				var l: Dictionary = b.looks.get(d.id, {})
				if l.get("ip", "") != "":
					out[l.ip] = {"port": l.port, "name": Parts.INFO[d.kind].name}
	return out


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
	var host := url.get_slice("/", 2).get_slice(":", 0)
	_show_site(host)
	if SITES.has(host):
		return
	if url == HOME:
		_show_router()
		return
	var dev: Dictionary = devices().get(host, {})
	if dev.is_empty():
		_page.text = "[font_size=28][b]Can't reach %s[/b][/font_size]\n\nNothing with that address is on the garage Wi-Fi. The Devices button lists what is." % host.replace("[", "")
		return
	_page.text = "Loading..."
	_http.cancel_request()
	var err := _http.request("http://127.0.0.1:%d%s" % [dev.port, url.substr(url.find("/", 7))], ["Host: " + host])
	if err != OK:
		_page.text = "That address doesn't work: " + error_string(err)


func _show_site(host: String) -> void:
	if SITES.has(host) and not _sites.has(host):
		var p: PanelContainer = PageShop.new() if host == "partsbin" else PageTube.new()
		p.desk = desk
		p.size_flags_vertical = SIZE_EXPAND_FILL
		_sites[host] = p
		add_child(p)
	for h in _sites:
		_sites[h].visible = h == host
	_page.visible = not SITES.has(host)


func _show_router() -> void:
	var t := "[font_size=28][b]Garage router[/b][/font_size]\n\nNetwork [b]%s[/b], password [b]%s[/b]\n\n[b]Connected devices[/b]\n" % [Game.WIFI_SSID, Game.WIFI_PASSWORD]
	var list := devices()
	for ip in list:
		t += "\n[url=http://%s/]%s[/url]   %s" % [ip, ip, list[ip].name]
	if list.is_empty():
		t += "\nNone. A board shows up here once its sketch has joined the Wi-Fi."
	t += "\n\n[b]On the web[/b]\n"
	for s in SITES:
		t += "\n[url=http://%s/]%s[/url]" % [s, SITES[s]]
	_page.text = t


func _loaded(result: int, code: int, headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS and not (result == HTTPRequest.RESULT_REDIRECT_LIMIT_REACHED and code >= 300):
		_page.text = "[font_size=28][b]No answer[/b][/font_size]\n\nThe board is on the network but nothing answered. Is a web server running in its sketch?"
		return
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
	_page.text = to_bbcode(text) if type.contains("html") else text.replace("[", "[lb]")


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


func _process(_d: float) -> void:
	if _at == HOME and is_visible_in_tree() and Engine.get_process_frames() % 60 == 0:
		_show_router()
