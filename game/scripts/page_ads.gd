class_name PageAds
extends PanelContainer
## attic/: the small ads. A page of pictures, and for each a page of its own with the seller, some
## questions to ask, and a button to buy it.

const TINT := Color(0.16, 0.42, 0.36)
const PLAIN := Color(0.93, 0.93, 0.91)

var desk: Desk
var _open := -1  ## the ad that is being looked at
var _selling := false
var _prices := {}  ## what the player wants for each thing, before it is in the ads
var _money: Label
var _all := VBoxContainer.new()
var _page := VBoxContainer.new()
var _since := {}  ## when each went into the ads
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
	PageKit.button(top, "Buy", func(): _go(false), PLAIN).name = "buying"
	PageKit.button(top, "Sell", func(): _go(true), PLAIN).name = "selling"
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


func _go(selling: bool) -> void:
	_selling = selling
	show_ad(-1)


func _fill() -> void:
	_stale = false
	_money.text = "You have " + Bank.dollars(desk.main.bank.money)
	PageKit.clear(_page)
	if _note != "":
		Ui.wrapped(_page, _note, 900, 15, Color(0.1, 0.45, 0.2))
	for o in ads().orders:
		PageKit.label(_page, "On its way: %s" % Gadgets.title(o.thing), 14, PageKit.SOFT)
	var a := ads().find(_open)
	if _selling:
		_mine()
	elif a.is_empty():
		if _open >= 0:
			_open = -1
			PageKit.label(_page, "Somebody else was quicker. That ad is gone.", 15, Color(0.75, 0.2, 0.1))
		_list()
	else:
		_ad(a)


func _list() -> void:
	PageKit.label(_page, Scrap.it.street.news(), 14, TINT)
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


## The player's own things, each with a price to choose.
func _mine() -> void:
	Ui.wrapped(_page, "Buyers come to you and try a thing before they pay. One that runs, with its lid on, fetches the full price. One that doesn't is only worth its parts.", 900, 15, PageKit.SOFT)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_page.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 10)
	scroll.add_child(rows)
	if Scrap.it.gadgets.is_empty():
		PageKit.label(rows, "You have nothing old to sell.", 17)
	for g in Scrap.it.gadgets:
		_offer(rows, g)


func _offer(to: Node, g: Gadget) -> void:
	var full: float = Gadgets.MODELS[g.state.model].worth
	var up: bool = g.state.has("sale")
	var price: float = g.state.sale if up else _prices.get(g, roundf(full * 0.9))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	PageKit.card(to).add_child(row)
	PageKit.picture(row, Photo.of("gadget:" + g.state.model), Vector2(130, 84))
	var words := VBoxContainer.new()
	words.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(words)
	PageKit.label(words, "%s, %s old" % [g.title, Ui.count(g.state.age, "year")], 18)
	PageKit.label(words, "One that runs goes for about %s." % Bank.dollars(full), 14, PageKit.SOFT)
	if up:
		var waits: bool = Time.get_ticks_msec() / 1000.0 - _since.get(g, 0.0) > 60.0
		PageKit.label(words, "In the ads. " + ("Nobody wants it at this price. Does it run?" if waits else "Listen for the doorbell."), 14, TINT)
	var step := maxf(1.0, roundf(full * 0.05))
	var less := PageKit.button(row, "-", _ask_for.bind(g, maxf(price - step, 1.0)), PLAIN)
	PageKit.label(row, Bank.dollars(price), 20)
	var more := PageKit.button(row, "+", _ask_for.bind(g, minf(price + step, roundf(full * 1.6))), PLAIN)
	for b in [less, more]:
		b.custom_minimum_size.x = 40
		b.disabled = up
	PageKit.button(row, "Take it out of the ads" if up else "Put it in the ads", _advertise.bind(g, price), PLAIN if up else Color(0.62, 0.84, 0.74)).name = "sell"


func _ask_for(g: Gadget, price: float) -> void:
	_prices[g] = price
	_fill()


func _advertise(g: Gadget, price: float) -> void:
	if g.state.has("sale"):
		g.state.erase("sale")
	else:
		g.state.sale = price
		_since[g] = Time.get_ticks_msec() / 1000.0
	Sounds.tell("click")
	_fill()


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
