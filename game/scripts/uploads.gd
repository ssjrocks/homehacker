class_name Uploads
extends Node
## Sends videos to TinkerTube, one after another, over the Wi-Fi of the computer the player started it on.
## It goes on when they walk away, waits while there is no connection, and carries on after loading.

signal online(video: Dictionary)  ## it has arrived and the ads have paid

const MB := 0.15  ## a second of film
const RATE := [0.0, 0.08, 0.2, 0.4, 0.6]  ## megabytes a second, for no bars to four

var main: Node
var pc: Laptop  ## the computer that sends them
var rate := 0.0  ## at the moment


## Puts everything that isn't online yet in the queue.
func send(from: Laptop) -> void:
	pc = from
	for v in main.bank.waiting():
		v.sent = 0.0
	main.bank.changed.emit()


## The video on its way, or an empty one.
func now() -> Dictionary:
	for v in main.bank.videos:
		if v.has("sent"):
			return v
	return {}


static func size(v: Dictionary) -> float:
	return maxf(v.seconds * MB, 0.1)


func _process(delta: float) -> void:
	var v := now()
	if v.is_empty():
		return
	if not is_instance_valid(pc):
		pc = main.laptop
	var on: Dictionary = pc.wifi.on
	rate = RATE[Network.bars(on.rssi)] if on and main.network.online(on.lan) else 0.0
	v.sent = minf(v.sent + rate * delta / size(v), 1.0)
	if v.sent >= 1.0:
		main.bank.publish(v)
		if not pc.in_use:
			main.toast("\"%s\" is online. %d people watched it, and the ads bring in %s." % [v.title, v.views, Bank.dollars(v.earned)], 7.0)
			Sounds.tell("coin")
		online.emit(v)
