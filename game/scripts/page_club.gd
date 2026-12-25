class_name PageClub
extends PanelContainer
## rocketclub/: badges, what they ask for and what they open up, and the log of flights.

const TINT := Color(0.10, 0.32, 0.55)

var desk: Desk
var _badges := VBoxContainer.new()
var _log := GridContainer.new()
var _facts: Label
var _stale := true


func _ready() -> void:
	PageKit.paper(self)
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", 12)
	add_child(all)
	PageKit.label(all, Club.NAME, 30, TINT)
	_facts = PageKit.label(all, "", 15, PageKit.SOFT)
	var row := HBoxContainer.new()
	row.size_flags_vertical = SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 24)
	all.add_child(row)
	_badges.custom_minimum_size.x = 430
	_badges.add_theme_constant_override("separation", 10)
	row.add_child(_badges)
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(scroll)
	_log.columns = 5
	_log.add_theme_constant_override("h_separation", 26)
	_log.add_theme_constant_override("v_separation", 7)
	scroll.add_child(_log)
	bank().changed.connect(func(): _stale = true)
	_refresh()


func bank() -> Bank:
	return desk.main.bank


func _refresh() -> void:
	_stale = false
	var flights := bank().flights
	_facts.text = "Your log: %s, the highest %.0f m. The club looks at each flight by itself." % [Ui.count(flights.size(), "flight"), Club.highest(bank())] if flights else "No flights in your log yet. Launch something!"
	PageKit.clear(_badges)
	for i in Club.BADGES.size():
		var b: Dictionary = Club.BADGES[i]
		var have := i < bank().badges
		var c := PageKit.card(_badges, Vector2(16, 12))
		PageKit.label(c, b.name + ("   yours" if have else ""), 19, Color(0.1, 0.45, 0.2) if have else PageKit.INK if i == bank().badges else PageKit.SOFT)
		Ui.wrapped(c, b.ask, 390, 14, PageKit.INK if i <= bank().badges else PageKit.SOFT)
		Ui.wrapped(c, "%s %s. Prize %s." % ["Opened:" if have else "Opens:", b.opens, Bank.dollars(b.prize)], 390, 13, PageKit.SOFT)
	PageKit.clear(_log)
	for head in ["Rocket", "Height", "In the air", "Hardest push", "Landing"]:
		PageKit.label(_log, head, 14, PageKit.SOFT)
	for i in range(flights.size() - 1, maxi(flights.size() - 41, -1), -1):
		var f: Dictionary = flights[i]
		PageKit.label(_log, f.name, 14)
		PageKit.label(_log, "%.1f m" % f.height, 14)
		PageKit.label(_log, "%.1f s" % f.time, 14)
		PageKit.label(_log, "%.0f g" % f.peak_g, 14)
		PageKit.label(_log, "%.0f m/s%s" % [f.speed, ", parachute" if f.chute else ""], 14)


func _process(_d: float) -> void:
	if _stale and is_visible_in_tree():
		_refresh()
