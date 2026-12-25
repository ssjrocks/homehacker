class_name PageAds
extends PanelContainer
## attic/: the small ads. A page of pictures, and for each a page of its own with the seller, some
## questions to ask, and a button to buy it.

const TINT := Color(0.16, 0.42, 0.36)
const PLAIN := Color(0.93, 0.93, 0.91)

var desk: Desk
var _open := -1  ## the ad that is being looked at
var _money: Label
var _all := VBoxContainer.new()
var _page := VBoxContainer.new()
var _note := ""
var _stale := false


func _ready() -> void:
	PageKit.paper(self)
	add_child(_all)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	_all.add_child(top)
	PageKit.label(top, Ads.NAME, 30, TINT)
	var says := PageKit.label(top, "Small ads from around the corner. Look twice, ask, and then decide.", 14, PageKit.SOFT)
	says.size_flags_horizontal = SIZE_EXPAND_FILL
	_money = PageKit.label(top, "", 18)
	_page.size_flags_vertical = SIZE_EXPAND_FILL
	_page.add_theme_constant_override("separation", 12)
	_all.add_child(_page)
	ads().changed.connect(func(): _stale = true)
	desk.main.bank.changed.connect(func(): _stale = true)
	_fill()


func ads() -> Ads:
	return Scrap.it.ads


func _process(_d: float) -> void:
	if _stale and is_visible_in_tree():
		_fill()


func show_ad(id: int) -> void:
	_open = id
	_note = ""
	_fill()


func _fill() -> void:
	_stale = false
	_money.text = "You have " + Bank.dollars(desk.main.bank.money)
	PageKit.clear(_page)
	if _note != "":
		Ui.wrapped(_page, _note, 900, 15, Color(0.1, 0.45, 0.2))
	for o in ads().orders:
		PageKit.label(_page, "On its way: %s" % Gadgets.title(o.thing), 14, PageKit.SOFT)
	var a := ads().find(_open)
	if a.is_empty():
		if _open >= 0:
			_open = -1
			PageKit.label(_page, "Somebody else was quicker. That ad is gone.", 15, Color(0.75, 0.2, 0.1))
		_list()
	else:
		_ad(a)


func _list() -> void:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.size_flags_horizontal = SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	scroll.add_child(grid)
	for a in ads().list:
		var c := PageKit.card(grid)
		c.get_parent().size_flags_horizontal = SIZE_EXPAND_FILL
		PageKit.picture(c, Photo.of("gadget:" + a.thing.model), Vector2(0, 130))
		PageKit.label(c, Gadgets.title(a.thing), 16)
		var t := Ui.wrapped(c, a.text, 180, 14, PageKit.SOFT.darkened(0.25))
		t.max_lines_visible = 3
		t.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
		t.custom_minimum_size.y = 62
		var low := HBoxContainer.new()
		c.add_child(low)
		var cost := PageKit.label(low, Bank.dollars(a.price), 17)
		cost.size_flags_horizontal = SIZE_EXPAND_FILL
		PageKit.button(low, "Look", show_ad.bind(a.id), Color(0.62, 0.84, 0.74)).name = "look%d" % a.id


func _ad(a: Dictionary) -> void:
	var who: Dictionary = Ads.SELLERS[a.seller]
	var row := HBoxContainer.new()
	row.size_flags_vertical = SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 22)
	_page.add_child(row)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 430
	left.add_theme_constant_override("separation", 10)
	row.add_child(left)
	PageKit.picture(left, Photo.of("gadget:" + a.thing.model), Vector2(430, 270))
	PageKit.label(left, Gadgets.title(a.thing), 24)
	Ui.wrapped(left, a.text, 430, 16, PageKit.INK)
	Ui.wrapped(left, Gadgets.MODELS[a.thing.model].about, 430, 14, PageKit.SOFT)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	row.add_child(right)
	var c := PageKit.card(right, Vector2(16, 12))
	PageKit.label(c, who.name, 19, TINT)
	PageKit.label(c, "Here since %d.  %s.  %s" % [who.since, Ui.count(who.sales, "sale"), "%.1f of 5 stars." % who.stars if who.sales else "Nobody has rated them yet."], 14)
	Ui.wrapped(c, "\"%s\"" % who.about, 420, 14, PageKit.SOFT)
	for s in a.said:
		var one := Ui.wrapped(right, "You:  " + s[0], 440, 15, PageKit.SOFT)
		one.size_flags_horizontal = SIZE_EXPAND_FILL
		Ui.wrapped(right, "%s:  %s" % [who.name, s[1]], 440, 16, PageKit.INK)
		if s[2] == "picture" and s[1].begins_with("Sure"):
			PageKit.picture(right, Photo.of("gadget:" + a.thing.model), Vector2(150, 100)).size_flags_horizontal = SIZE_SHRINK_BEGIN
	var free := Ads.QUESTIONS.keys().filter(func(q): return not a.said.any(func(s): return s[2] == q))
	for q in free:
		var b := PageKit.button(right, Ads.QUESTIONS[q], func(): ads().ask(a.id, q), PLAIN)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if not a.said.any(func(s): return s[2] == "less"):
		var b := PageKit.button(right, "Would you take %s?" % Bank.dollars(ads().offer_of(a)), func(): ads().ask(a.id, "less"), PLAIN)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	var gap := Control.new()
	gap.size_flags_vertical = SIZE_EXPAND_FILL
	right.add_child(gap)
	var low := HBoxContainer.new()
	low.add_theme_constant_override("separation", 14)
	right.add_child(low)
	PageKit.button(low, "Back to the ads", show_ad.bind(-1), PLAIN)
	var short: float = a.price - desk.main.bank.money
	var buy := PageKit.button(low, "Buy it for %s" % Bank.dollars(a.price), _buy.bind(a.id))
	buy.disabled = short > 0.004
	if short > 0.004:
		PageKit.label(low, "You are %s short." % Bank.dollars(short), 13, Color(0.75, 0.2, 0.1))


func _buy(id: int) -> void:
	var a := ads().find(id)
	if ads().buy(id, desk.main.bank):
		_open = -1
		_note = "It's yours. %s sends it off today: listen for the doorbell." % Ads.SELLERS[a.seller].name
		Sounds.tell("coin")
		_fill()
