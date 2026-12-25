class_name PageShop
extends PanelContainer
## partsbin/: the web shop. Pictures, prices, a basket, and delivery to the front door.

var desk: Desk
var _shelf := "Dev boards"
var _find := LineEdit.new()
var _money: Label
var _shelves := VBoxContainer.new()
var _grid := GridContainer.new()
var _scroll := ScrollContainer.new()
var _basket := VBoxContainer.new()
var _left := {}  ## goods to the label that says how many are in the drawers
var _note := ""
var _stale := false


func _ready() -> void:
	PageKit.paper(self)
	var all := VBoxContainer.new()
	add_child(all)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 16)
	all.add_child(top)
	PageKit.label(top, "Parts Bin", 30, Color(0.80, 0.36, 0.05))
	var says := PageKit.label(top, "Everything for the garage, at your front door in under a minute", 14, PageKit.SOFT)
	says.size_flags_horizontal = SIZE_EXPAND_FILL
	_find.placeholder_text = "Search"
	_find.custom_minimum_size.x = 220
	_find.clear_button_enabled = true
	for style in ["normal", "focus"]:
		_find.add_theme_stylebox_override(style, Ui.box(PageKit.CARD, 5, PageKit.EDGE.darkened(0.2), Vector2(10, 6)))
	for color in ["font_color", "caret_color", "clear_button_color"]:
		_find.add_theme_color_override(color, PageKit.INK)
	_find.add_theme_color_override("font_placeholder_color", PageKit.SOFT)
	_find.text_changed.connect(func(_t): _fill())
	top.add_child(_find)
	_money = PageKit.label(top, "", 18)
	var row := HBoxContainer.new()
	row.size_flags_vertical = SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 18)
	all.add_child(row)
	_shelves.custom_minimum_size.x = 170
	_shelves.add_theme_constant_override("separation", 1)
	var shelves := ScrollContainer.new()  # a list taller than the screen would push the page over the taskbar
	shelves.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	shelves.add_child(_shelves)
	row.add_child(shelves)
	for s in Goods.shelves():
		var b := PageKit.button(_shelves, s, show_shelf.bind(s), Color(0.93, 0.93, 0.91))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.name = s.validate_node_name()
	_scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	row.add_child(_scroll)
	_grid.columns = 3
	_grid.size_flags_horizontal = SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 12)
	_grid.add_theme_constant_override("v_separation", 12)
	_scroll.add_child(_grid)
	var side := PageKit.card(row, Vector2(14, 14))
	side.get_parent().custom_minimum_size.x = 290
	side.add_child(_basket)
	bank().changed.connect(func(): _stale = true)
	show_shelf(_shelf)


## Shows one thing there is to buy.
func look_for(goods: String) -> void:
	_find.text = Goods.title(goods)
	_fill()


func bank() -> Bank:
	return desk.main.bank


func show_shelf(s: String) -> void:
	_shelf = s
	_find.text = ""
	_fill()


## Goods on the open shelf, or the ones that match what is typed in the search field.
func shown() -> Array:
	var words := _find.text.strip_edges().to_lower()
	var all := Goods.shelves()
	if words == "":
		return all[_shelf]
	var out := []
	for s in all:
		for g in all[s]:
			if (Goods.title(g) + " " + Goods.about(g) + " " + s).to_lower().contains(words):
				out.append(g)
	return out


func _fill() -> void:
	for b in _shelves.get_children():
		b.set_pressed_no_signal(b.text == _shelf and _find.text == "")
	PageKit.clear(_grid)
	_left.clear()
	_scroll.scroll_vertical = 0
	for g in shown():
		var c := PageKit.card(_grid)
		c.get_parent().size_flags_horizontal = SIZE_EXPAND_FILL
		PageKit.picture(c, Photo.of(g), Vector2(0, 130))
		PageKit.label(c, Goods.title(g), 16).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var about := Ui.wrapped(c, Goods.about(g), 200, 12, PageKit.SOFT)
		about.max_lines_visible = 4
		about.text_overrun_behavior = TextServer.OVERRUN_TRIM_WORD_ELLIPSIS
		about.custom_minimum_size.y = 72
		about.tooltip_text = Goods.about(g)
		about.mouse_filter = MOUSE_FILTER_PASS
		var low := HBoxContainer.new()
		c.add_child(low)
		var cost := VBoxContainer.new()
		cost.size_flags_horizontal = SIZE_EXPAND_FILL
		cost.add_theme_constant_override("separation", 0)
		low.add_child(cost)
		PageKit.label(cost, Bank.dollars(Goods.price(g)) + Goods.pack_text(g), 17)
		_left[g] = PageKit.label(cost, "", 12, PageKit.SOFT)
		var locked := Club.locked(bank(), g)
		if locked:
			PageKit.button(low, locked, func(): desk.browser.go("http://rocketclub/"), Color(0.93, 0.93, 0.91)).add_theme_font_size_override("font_size", 12)
		else:
			PageKit.button(low, "Add", func():
				_note = ""
				bank().put_in_basket(g))
	_refresh()


func _refresh() -> void:
	_stale = false
	_money.text = "You have " + Bank.dollars(bank().money)
	for g in _left:
		_left[g].text = "" if Goods.is_thing(g) else "%s in your drawers" % ("%s l" % String.num(bank().count(g) / 10.0, 1) if Rocketry.LIQUIDS.has(g) else str(bank().count(g)))
	PageKit.clear(_basket)
	PageKit.label(_basket, "Basket", 20)
	if _note != "":
		Ui.wrapped(_basket, _note, 250, 14, Color(0.1, 0.45, 0.2))
	var goods := bank().basket
	if goods.is_empty() and _note == "":
		Ui.wrapped(_basket, "Nothing in it yet.", 250, 14, PageKit.SOFT)
	for g in goods:
		var row := HBoxContainer.new()
		_basket.add_child(row)
		var t := PageKit.label(row, Goods.title(g), 14)
		t.size_flags_horizontal = SIZE_EXPAND_FILL
		t.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var less := PageKit.button(row, "-", bank().put_in_basket.bind(g, -1), Color(0.93, 0.93, 0.91))
		less.add_theme_font_size_override("font_size", 12)
		PageKit.label(row, str(goods[g]), 14)
		var more := PageKit.button(row, "+", bank().put_in_basket.bind(g, 1), Color(0.93, 0.93, 0.91))
		more.add_theme_font_size_override("font_size", 12)
		PageKit.label(row, Bank.dollars(Goods.price(g) * goods[g]), 14)
	if not goods.is_empty():
		var total := bank().basket_total()
		var sum := PageKit.label(_basket, "Total  " + Bank.dollars(total), 20)
		sum.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		var short := total - bank().money
		if short > 0.004:
			Ui.wrapped(_basket, "You are %s short. Make a video and upload it on TinkerTube." % Bank.dollars(short), 250, 13, Color(0.75, 0.2, 0.1))
		var b := PageKit.button(_basket, "Order and pay", order)
		b.disabled = short > 0.004
	for o in bank().orders:
		Ui.wrapped(_basket, "On its way: " + Goods.list(o.goods), 250, 13, PageKit.SOFT)


func order() -> void:
	if bank().order():
		_note = "Thank you! The van is on its way. Listen for the doorbell: your parcel will be at the front door of the house, right next to the garage."
		Sounds.tell("coin")
		_refresh()


func _process(_d: float) -> void:
	if _stale and is_visible_in_tree():
		_refresh()
