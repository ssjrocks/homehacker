class_name PagePictures
extends Node
## The pictures on a page in the Browser. One that comes from a board can also be a stream: the board keeps
## the line open and sends the next picture into the same place (multipart/x-mixed-replace).

signal resized  ## a picture turned out to have another size than its place on the page

const AGAIN := 2.0  ## seconds until a broken stream is tried again

static var _number := 0

var open: Callable  ## from an address to a port on this computer, 0 or less when nobody answers
var all := {}  ## address to the picture


class Picture:
	var url := ""
	var texture := ImageTexture.create_from_image(Image.create_empty(320, 240, false, Image.FORMAT_RGB8))
	var line: StreamPeerTCP
	var asked := false
	var head := {}  ## what the answer says about itself, once it is here
	var stream := false
	var raw := PackedByteArray()  ## as it comes in
	var got := PackedByteArray()  ## the file or the stream itself
	var count := 0  ## pictures that have arrived
	var since := 0.0  ## seconds since the last one
	var wait := 0.0


## Puts the pictures a page asks for into its text, and lets go of those it doesn't have any more.
func put_in(page: String, absolute: Callable) -> String:
	var used := {}
	var out := ""
	var at := 0
	for m in RegEx.create_from_string("\\[img( width=\\d+)?\\](.*?)\\[/img\\]").search_all(page):
		var url: String = absolute.call(m.get_string(2))
		if not all.has(url):
			var p := Picture.new()
			p.url = url
			_number += 1
			p.texture.take_over_path("res://page_picture_%d.tres" % _number)
			all[url] = p
		used[url] = true
		out += page.substr(at, m.get_start() - at) + "[img%s]%s[/img]" % [m.get_string(1), all[url].texture.resource_path]
		at = m.get_end()
	for url in all.keys():
		if not used.has(url):
			all.erase(url)
	return out + page.substr(at)


func clear() -> void:
	all.clear()


## Seconds since the last picture of a stream on this page, or -1 when it has none.
func age() -> float:
	var most := -1.0
	for p in all.values():
		if p.stream:
			most = maxf(most, p.since)
	return most


## Closes the lines while nobody looks at the page.
func rest() -> void:
	for p in all.values():
		if p.line and p.stream:
			p.line = null
			p.wait = 0.0


func poll(delta: float) -> void:
	for p: Picture in all.values():
		p.since += delta
		if p.line == null:
			p.wait -= delta
			if p.wait <= 0.0 and (p.stream or p.count == 0):
				_start(p)
			continue
		p.line.poll()
		match p.line.get_status():
			StreamPeerTCP.STATUS_CONNECTING:
				pass
			StreamPeerTCP.STATUS_CONNECTED:
				if not p.asked:
					p.asked = true
					p.line.put_data(("GET %s HTTP/1.1\r\nHost: %s\r\n\r\n" % [p.url.substr(p.url.find("/", 7)), p.url.get_slice("/", 2)]).to_ascii_buffer())
				_read(p)
			_:
				_finish(p)


func _start(p: Picture) -> void:
	p.wait = AGAIN
	var port: int = open.call(p.url)
	if port <= 0:
		return
	p.line = StreamPeerTCP.new()
	p.asked = false
	p.head = {}
	p.raw = PackedByteArray()
	p.got = PackedByteArray()
	if p.line.connect_to_host("127.0.0.1", port) != OK:
		p.line = null


func _read(p: Picture) -> void:
	var n := p.line.get_available_bytes()
	if n <= 0:
		return
	p.raw.append_array(p.line.get_data(n)[1])
	if p.head.is_empty():
		var text := p.raw.slice(0, 2000).get_string_from_ascii()
		var end := text.find("\r\n\r\n")
		if end < 0:
			return
		for l in text.left(end).split("\r\n"):
			p.head[l.get_slice(":", 0).to_lower()] = l.substr(l.find(":") + 1).strip_edges().to_lower()
		p.stream = p.head.get("content-type", "").begins_with("multipart/x-mixed-replace")
		p.raw = p.raw.slice(end + 4)
	if p.head.get("transfer-encoding", "") == "chunked":
		_join_chunks(p)
	else:
		p.got.append_array(p.raw)
		p.raw = PackedByteArray()
	if p.stream:
		_take_parts(p)
	elif p.head.has("content-length") and p.got.size() >= p.head["content-length"].to_int():
		_finish(p)


## Some servers send in pieces, each one with its length in front.
func _join_chunks(p: Picture) -> void:
	while true:
		var text := p.raw.slice(0, 20).get_string_from_ascii()
		var end := text.find("\r\n")
		var size := text.left(maxi(end, 0)).hex_to_int()
		if end < 0 or p.raw.size() < end + 4 + size:
			return
		p.got.append_array(p.raw.slice(end + 2, end + 2 + size))
		p.raw = p.raw.slice(end + 4 + size)


## The line is closed, or the file is complete.
func _finish(p: Picture) -> void:
	p.line = null
	p.wait = AGAIN
	if not p.stream and p.got.size() > 0:
		_show(p, p.got)


## Takes whole pictures out of what has come so far, and shows the newest.
func _take_parts(p: Picture) -> void:
	var newest := PackedByteArray()
	while true:
		var head := p.got.slice(0, 400).get_string_from_ascii()
		var end := head.find("\r\n\r\n")
		if end < 0:
			break
		var m := RegEx.create_from_string("(?i)content-length:\\s*(\\d+)").search(head.left(end))
		if m == null:  # not a part's head; go on behind it
			p.got = p.got.slice(end + 4)
			continue
		var size := m.get_string(1).to_int()
		if p.got.size() < end + 4 + size:
			break
		newest = p.got.slice(end + 4, end + 4 + size)
		p.got = p.got.slice(end + 4 + size)
	if newest:
		_show(p, newest)


func _show(p: Picture, data: PackedByteArray) -> void:
	var img := Image.new()
	var jpg := data.size() > 2 and data[0] == 0xFF and data[1] == 0xD8
	if data.size() < 8 or (img.load_jpg_from_buffer(data) if jpg else img.load_png_from_buffer(data)) != OK:
		return
	p.count += 1
	p.since = 0.0
	if Vector2i(p.texture.get_size()) == img.get_size() and p.count > 1:
		p.texture.update(img)
	else:
		var old := Vector2i(p.texture.get_size())
		p.texture.set_image(img)
		if old != img.get_size():
			resized.emit()
