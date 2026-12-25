class_name Wlan
extends RefCounted
## A computer's Wi-Fi: the networks it knows, and the one it is on.

var known := {Game.WIFI_SSID: Game.WIFI_PASSWORD}  ## names with their passwords
var wanted := Game.WIFI_SSID  ## the one the player picked last
var off := false  ## the player disconnected it
var on := {}  ## the access point it uses, as Network.hear gives it
var list: Array = []  ## the strongest access point of every name in reach, best first


func hear(all: Array) -> void:
	list.clear()
	var best := {}
	for h in all:
		if h.rssi >= Network.LOST and h.rssi > best.get(h.ssid, {"rssi": -999}).rssi:
			best[h.ssid] = h
	list = best.values()
	list.sort_custom(func(a, b): return a.rssi > b.rssi)
	if on:
		var now := all.filter(func(h): return h.bssid == on.bssid and h.ssid == on.ssid and h.rssi >= Network.LOST and fits(h))
		on = now[0] if now else {}
		if on and best[on.ssid].rssi > on.rssi + 8 and fits(best[on.ssid]):
			on = best[on.ssid]  # another access point of the same network is much nearer
	if on.is_empty() and not off:
		var can := list.filter(func(h): return known.has(h.ssid) and fits(h) and h.rssi >= Network.JOIN)
		for h in can:
			if on.is_empty() or h.ssid == wanted:
				on = h


## Whether it has the right password.
func fits(h: Dictionary) -> bool:
	return h.password == "" or known.get(h.ssid, "") == h.password


## Picks a network. False when the password is wrong or the network out of reach.
func join(name_: String, password: String) -> bool:
	for h in list:
		if h.ssid == name_:
			if h.password not in ["", password] or h.rssi < Network.JOIN:
				return false
			known[name_] = password
			wanted = name_
			off = false
			on = h
			return true
	return false


func leave() -> void:
	off = true
	on = {}


func to_save() -> Dictionary:
	return {"known": known, "wanted": wanted, "off": off}


func from_save(s: Dictionary) -> void:
	known = s.get("known", known)
	wanted = s.get("wanted", wanted)
	off = s.get("off", false)
