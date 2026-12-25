class_name GearBox
extends VBoxContainer
## The settings of a router, access point, repeater, switch or server: its name, its cables, who is on it.
## Shown by the box itself and on the laptop, at http://router/settings.

const WIDE := 420.0
const ABOUT := {
	"router": "Makes a Wi-Fi network and has four sockets for cables.",
	"ap_mast": "Sends far across the ground, less far straight up. A cable joins it to a router: it then takes over that network's name and password.",
	"repeater": "Hears a network and sends it out again. Stand it halfway: where it still hears the router well, and closer to where you need it.",
	"switch": "More sockets for cables. No Wi-Fi of its own.",
	"server": "Boards tell it things and ask it for things, with MakerMqtt.h in their sketch. Open http://server/ in the Browser to see it all. Example: mqtt_weather.",
}

var net: Network
var gear: NetGear
var _state: Label
var _people := VBoxContainer.new()
var _trouble: Label
var _wait := 0.0


func show_gear(g: NetGear) -> void:
	gear = g
	fill()


func fill() -> void:
	if _people.get_parent():
		remove_child(_people)
	PageKit.clear(self)
	Ui.label(self, gear.title, 20)
	_state = Ui.wrapped(self, "", WIDE, 14)
	var power := CheckButton.new()
	power.text = "Switched on"
	power.focus_mode = FOCUS_NONE
	power.button_pressed = gear.on
	power.toggled.connect(func(on):
		gear.on = on
		net.tick()
		fill())
	add_child(power)
	if gear.model == "repeater":
		_pick_network("Repeats")
	elif gear.model == "server":
		_pick_network("Wi-Fi")
	elif gear.model != "switch":
		var name_ := _field("Name", gear.ssid)
		var password := _field("Password", gear.password)
		var row := HBoxContainer.new()
		add_child(row)
		Ui.button(row, "Save", func(): rename(name_.text, password.text))
		_trouble = Ui.wrapped(row, "", WIDE - 80, 13, Ui.BAD)
		_trouble.size_flags_vertical = SIZE_SHRINK_CENTER
	if NetGear.KINDS[gear.model].ports > 0:
		_cables()
	Ui.label(self, "Connected" if gear.model != "switch" else "On this network", 16)
	add_child(_people)
	Ui.wrapped(self, ABOUT[gear.model], WIDE, 13)
	_tell()


func _field(what: String, value: String) -> LineEdit:
	var row := HBoxContainer.new()
	add_child(row)
	Ui.label(row, what).custom_minimum_size.x = 90
	var f := LineEdit.new()
	f.text = value
	f.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(f)
	return f


## Gives it another name and password. False when they can't be used.
func rename(name_: String, password: String) -> bool:
	name_ = name_.strip_edges()
	var why := ""
	if name_ == "" or name_.to_utf8_buffer().size() > 32:
		why = "A name has 1 to 32 letters."
	elif password.length() in range(1, 8) or password.length() > 63:
		why = "A password has at least 8 letters. Leave it empty for an open network."
	_trouble.text = why
	if why:
		return false
	gear.ssid = name_
	gear.password = password
	gear.named = true
	net.tick()
	_trouble.add_theme_color_override("font_color", Ui.GOOD)
	_trouble.text = "Saved. Sketches need the new name and password too."
	return true


func _pick_network(what: String) -> void:
	var row := HBoxContainer.new()
	add_child(row)
	Ui.label(row, what).custom_minimum_size.x = 90
	var pick := OptionButton.new()
	pick.focus_mode = FOCUS_NONE
	pick.size_flags_horizontal = SIZE_EXPAND_FILL
	var names := [gear.ssid]
	for s in net.sources:
		if not s.has("chip") and not names.has(s.ssid):
			names.append(s.ssid)
	for n in names:
		pick.add_item(n)
	pick.item_selected.connect(func(i):
		gear.ssid = names[i]
		net.tick()
		_tell())
	row.add_child(pick)


func _cables() -> void:
	var free := net.ports_free(gear)
	Ui.label(self, "Cables   (%s free)" % Ui.count(free, "socket"), 16)
	for c in net.cables:
		if gear in [c.a, c.b]:
			var row := HBoxContainer.new()
			add_child(row)
			var t := Ui.label(row, "%s   %s" % [label_of(c.b if c.a == gear else c.a), Goods.CABLES[c.kind].name], 14)
			t.size_flags_horizontal = SIZE_EXPAND_FILL
			Ui.button(row, "Unplug", func():
				net.unplug(c)
				fill())
	if free < 1:
		return
	for g in net.gear():
		if g == gear or net.joined(gear, g) or net.ports_free(g) < 1:
			continue
		var row := HBoxContainer.new()
		add_child(row)
		var far := Network.metres(gear.plug_point(), g.plug_point())
		var kind := net.cable_for(gear, g)
		var t := Ui.label(row, "%s   %.0f m of cable" % [label_of(g), maxf(far, 1.0)], 14, Ui.DIM)
		t.size_flags_horizontal = SIZE_EXPAND_FILL
		if kind != "":
			Ui.button(row, "Plug in the %d m cable" % Goods.CABLES[kind].metres, func():
				net.plug(gear, g, kind)
				fill())
		else:
			var need := Network.fitting(gear, g)
			Ui.label(row, "too far for any cable" if need == "" else "takes a %d m cable" % Goods.CABLES[need].metres, 14, Ui.ACCENT)
	if net.gear().size() < 2:
		Ui.wrapped(self, "There is nothing else to plug in yet. Access points and switches are in the Parts Bin, under Network.", WIDE, 13)


static func label_of(g: NetGear) -> String:
	return g.title + (" \"%s\"" % g.ssid if g.model not in ["switch", "server"] else "")


func _tell() -> void:
	_wait = 0.5
	var bad := gear.ailing()
	var good := "Hears \"%s\" at %d dBm." % [gear.ssid, gear.uplink.rssi] if gear.uplink else "Working. It is on the internet." if net.online(gear.lan) else "Working, but without a cable to the garage's router there is no internet here."
	if gear.model == "server" and not bad:
		good = "Working, %s. Boards reach it as \"%s\", at %s." % ["by cable" if gear.wired else "on \"%s\" at %d dBm" % [gear.ssid, gear.uplink.rssi], gear.host, gear.ip]
	_state.text = bad if bad else good
	_state.add_theme_color_override("font_color", Ui.BAD if bad else Ui.GOOD if gear.uplink or net.online(gear.lan) or gear.model == "server" else Ui.ACCENT)
	PageKit.clear(_people)
	if gear.model == "server":
		for c in BoardSim.server_state(gear.uid).get("clients", []):
			Ui.label(_people, c, 14)
		if _people.get_child_count() == 0:
			Ui.label(_people, "Nobody.", 14, Ui.DIM)
		return
	var own := [2, 0x48, 0x48, 0, gear.uid >> 8 & 255, gear.uid & 255]
	var list := net.devices(gear.lan)
	for ip in list:
		if gear.model == "switch" or list[ip].get("bssid", []) == own:
			_person(list[ip].name + "   " + ip, list[ip].rssi)
	for c in net.main.computers:
		if c.wifi.on and (c.wifi.on.bssid == own or gear.model == "switch" and c.wifi.on.lan == gear.lan):
			_person(Goods.title(c.model), c.wifi.on.rssi)
	if _people.get_child_count() == 0:
		Ui.label(_people, "Nobody.", 14, Ui.DIM)


func _person(text: String, rssi: int) -> void:
	var row := HBoxContainer.new()
	_people.add_child(row)
	row.add_child(SignalBars.new(rssi))
	Ui.label(row, text, 14).size_flags_horizontal = SIZE_EXPAND_FILL
	Ui.label(row, "%d dBm" % rssi, 13, Ui.DIM)


func _process(delta: float) -> void:
	_wait -= delta
	if _wait < 0.0 and gear and is_visible_in_tree():
		_tell()
