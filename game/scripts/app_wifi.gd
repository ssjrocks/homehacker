class_name AppWifi
extends VBoxContainer
## The laptop's list of wireless networks. Carry the laptop around to see how far they reach.

var desk: Desk
var _now: Label
var _list := VBoxContainer.new()
var _asking := ""  ## the network whose password is being typed
var _trouble := ""
var _wait := 0.0
var _shown := []


func _ready() -> void:
	add_theme_constant_override("separation", 14)
	Ui.label(self, "Wi-Fi", 26)
	_now = Ui.wrapped(self, "", 900, 16, Ui.INK)
	_list.add_theme_constant_override("separation", 6)
	add_child(_list)
	Ui.wrapped(self, "The number is the signal in dBm. -40 is right next to the router, -70 is good, and below %d a network can't be joined. Walls, distance and the ground take signal away, and so does standing right under an antenna. Routers and access points to reach further are in the Parts Bin, under Network." % Network.JOIN, 900)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait > 0.0 or not is_visible_in_tree():
		return
	_wait = 0.5
	var w := desk.laptop.wifi
	_now.text = _trouble if _trouble else "Connected to %s, %d dBm." % [w.on.ssid, w.on.rssi] if w.on else "Not connected." if w.list else "Nothing in reach."
	_now.add_theme_color_override("font_color", Ui.BAD if _trouble else Ui.GOOD if w.on else Ui.ACCENT)
	var names := w.list.map(func(h): return h.ssid)
	if _asking and names.has(_asking) and _shown.has(_asking):
		_update()  # don't take the field away that is being typed into
	elif names == _shown and _list.get_child_count() == names.size() and _list.get_children().all(func(r): return r.get_meta("on") == (w.on.get("ssid", "") == r.get_meta("ssid"))):
		_update()
	else:
		fill()


func _update() -> void:
	for r in _list.get_children():
		for h in desk.laptop.wifi.list:
			if h.ssid == r.get_meta("ssid"):
				r.get_meta("bars").rssi = h.rssi
				r.get_meta("dbm").text = "%d dBm" % h.rssi


func fill() -> void:
	PageKit.clear(_list)
	var w := desk.laptop.wifi
	_shown = w.list.map(func(h): return h.ssid)
	for h in w.list:
		var here: bool = w.on.get("ssid", "") == h.ssid
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Ui.box(Ui.RAISED, 6, Ui.ACCENT if here else Ui.LINE, Vector2(16, 10)))
		p.custom_minimum_size.x = 640
		p.size_flags_horizontal = SIZE_SHRINK_BEGIN
		_list.add_child(p)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		p.add_child(row)
		var bars := SignalBars.new(h.rssi)
		row.add_child(bars)
		var t := Ui.label(row, h.ssid + ("" if h.password else "   (open)"), 17)
		t.size_flags_horizontal = SIZE_EXPAND_FILL
		var dbm := Ui.label(row, "%d dBm" % h.rssi, 14, Ui.DIM)
		if here:
			Ui.button(row, "Disconnect", func():
				w.leave()
				fill())
		elif _asking == h.ssid:
			var field := LineEdit.new()
			field.placeholder_text = "Password"
			field.custom_minimum_size.x = 200
			row.add_child(field)
			field.text_submitted.connect(func(s): connect_to(h.ssid, s))
			Ui.button(row, "Connect", func(): connect_to(h.ssid, field.text))
			field.grab_focus.call_deferred()
		else:
			Ui.button(row, "Connect", func():
				if h.password == "" or w.fits(h):
					connect_to(h.ssid, h.password)
				else:
					_asking = h.ssid
					_trouble = ""
					fill())
		for k in {"ssid": h.ssid, "bars": bars, "dbm": dbm, "on": here}:
			p.set_meta(k, {"ssid": h.ssid, "bars": bars, "dbm": dbm, "on": here}[k])


func connect_to(name_: String, password: String) -> bool:
	var ok := desk.laptop.wifi.join(name_, password)
	_trouble = "" if ok else "That password doesn't fit, or the signal of %s is too weak here." % name_
	if ok:
		_asking = ""
		desk.main.network.tick()
	_wait = 0.0
	fill()
	return ok
