class_name Addon
extends Node
## A part of the game that brings everything it needs in files of its own, so that main.gd only has to
## name it once, in ADDONS. Whatever the methods below don't cover it does itself: it sits in the scene
## tree, so _process and _unhandled_input work as usual, and `main` has the rest of the garage.

var main: Node3D


## Its name in the save file. Never change it once it was released.
func key() -> String:
	return ""


## The garage stands, and what was saved comes next. The player's boards and things aren't there yet.
func start() -> void:
	pass


## What to remember, in types that JSON knows: numbers come back as floats. Null for nothing.
func to_save() -> Variant:
	return null


## Everything else has been loaded. Isn't called for a new garage, or one from before this addon.
func from_save(_d: Variant) -> void:
	pass


## The things of its own that a player can carry, always in the same order. The one in the player's
## hands is there again after loading.
func things() -> Array:
	return []


## Takes one of its own goods out of the parcel it came in, and gives what to tell the player. "" when it
## knows nothing of them. `at` is where the player looks with the parcel in hand, or where it stands;
## null when there is no room in sight.
func unpack(_goods: String, _parcel: Parcel, _at: Variant) -> String:
	return ""


## Radio modules that are on no board: {"nrf24" or "lora": {number: {at, gain in dB}}}.
func antennas() -> Dictionary:
	return {}


## Programs for a computer that is being set up: [[name on the taskbar, its Control], ...]. Each
## gets a `desk` if it has such a variable.
func apps() -> Array:
	return []


## Pages for the Browser, by the name in their address: {"flea": ["Flea market", "what one finds there, in
## a few words", PageFlea]}. Each gets a button at the top of the Browser. The page is a PanelContainer with
## a variable `desk`, made when somebody first opens it; page_kit.gd has its looks.
func sites() -> Dictionary:
	return {}
