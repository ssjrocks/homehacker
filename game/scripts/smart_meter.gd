class_name SmartMeter
extends Node3D
## What makes the meter in the garage a smart one: it is on the Wi-Fi as "meter", and speaks like the home server does.
## Under "power/price" it says the price in cents. "off" or "on", sent to "power/mining", switches the machines that mine.

const UID := 900003  ## out of the way of the player's own boxes
const PRICE := "power/price"
const MINING := "power/mining"

var power: Power
var gear: NetGear
var stopped := []  ## the machines that it has switched off, by their number in Mint.machines()
var _told := -1
var _heard := 0  ## messages about mining so far
var _tick := 0.0


func _init(power_: Power) -> void:
	power = power_
	var was := NetGear.next_uid
	gear = NetGear.new("server")
	NetGear.next_uid = was
	gear.uid = UID
	gear.called = "meter"
	gear.visible = false
	add_child(gear)
	gear.collision_layer = 0


func _ready() -> void:
	power.main.network.theirs.append(gear)


func _process(delta: float) -> void:
	_tick += delta
	if _tick < 0.4:
		return
	_tick = 0.0
	var home: NetGear = power.main.network.find_gear(Network.HOME)
	if home:
		gear.ssid = home.ssid
	if gear.host == "":
		return
	var now := PowerPrice.cents(power.clock)
	if now != _told and BoardSim.server_send(UID, PRICE, str(now), true):
		_told = now
	for t in BoardSim.server_state(UID).get("topics", []):
		if t.topic == MINING and t.count != _heard:
			_heard = t.count
			obey(t.text.strip_edges().to_lower())


## Does what somebody has sent. It only starts again what it has stopped itself.
func obey(text: String) -> void:
	var mint: Mint = power.main.mint
	var all := mint.machines()
	var n := 0
	if text in ["off", "0"]:
		for i in all.size():
			if all[i].mining:
				all[i].mining = false
				if not i in stopped:
					stopped.append(i)
				n += 1
	elif text in ["on", "1"]:
		for i in stopped:
			if i < all.size() and not all[i].mining and Mint.spec(all[i]).hash > 0.0 and power.refuses(all[i]) == "":
				all[i].mining = true
				n += 1
		stopped.clear()
	if n:
		power.main.bank.changed.emit()
		power.main.toast("The meter has switched %s %s: power costs %d cents, and your board said so." % [Ui.count(n, "machine"), "off" if text in ["off", "0"] else "on again", PowerPrice.cents(power.clock)], 6.0)
