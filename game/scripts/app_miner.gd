class_name AppMiner
extends VBoxContainer
## Mining: which machines are on, what they make and cost, and the market to sell the coins on.

var desk: Desk
var _coins: Label
var _worth: Label
var _sell: Button
var _sums: Label
var _plot := Plot.new()
var _rows := VBoxContainer.new()
var _known := -1
var _tick := 1.0
var _live := []  ## of [machine, switch, label]


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 26)
	add_child(top)
	var purse := VBoxContainer.new()
	purse.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(purse)
	_coins = Ui.label(purse, "", 28)
	_worth = Ui.label(purse, "", 16, Ui.DIM)
	_sell = Ui.button(top, "Sell all", func():
		if mint().sell() > 0.0:
			Sounds.tell("coin")
		_tick = 1.0)
	_sell.custom_minimum_size = Vector2(170, 46)
	_sell.size_flags_vertical = SIZE_SHRINK_CENTER
	_plot.custom_minimum_size.y = 300
	_plot.title = "Price of one garagecoin, in dollars"
	_plot.unit_x = " min"
	_plot.hovered.connect(func(x): _plot.cursor = x; _plot.queue_redraw())
	add_child(_plot)
	_sums = Ui.label(self, "", 16)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_rows.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	Ui.wrapped(self, "Mining turns electricity into coins, and all of that electricity ends up as heat in the garage. Better gear is in the shop, under Mining. Garagecoins only exist in this game.", 900, 14)


func mint() -> Mint:
	return desk.main.mint


func _list() -> void:
	PageKit.clear(_rows)
	_live.clear()
	var seen := {}
	for m in mint().machines():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		_rows.add_child(row)
		var sw := CheckButton.new()
		sw.focus_mode = FOCUS_NONE
		sw.toggled.connect(func(_on): mint().toggle(m))
		row.add_child(sw)
		var s := Mint.spec(m)
		seen[m.model] = seen.get(m.model, 0) + 1
		var name_: String = s.name + (" (this one)" if m == desk.laptop else "") + ("  no. %d" % seen[m.model] if seen[m.model] > 1 else "")
		Ui.label(row, name_, 16).custom_minimum_size.x = 330
		_live.append([m, sw, Ui.label(row, "", 15, Ui.DIM)])


func _process(delta: float) -> void:
	_tick += delta
	if _tick < 0.25 or not is_visible_in_tree():
		return
	_tick = 0.0
	var bank: Bank = desk.main.bank
	var all := mint().machines()
	if all.size() != _known:
		_known = all.size()
		_list()
	_coins.text = "%.4f garagecoins" % bank.coins
	_worth.text = "worth %s at today's price of %s" % [Bank.dollars(bank.coins * mint().price), Bank.dollars(mint().price)]
	_sell.text = "Sell all for %s" % Bank.dollars(bank.coins * mint().price)
	_sell.disabled = bank.coins * mint().price < 0.01
	for l in _live:
		l[1].set_pressed_no_signal(l[0].mining)
		var s := Mint.spec(l[0])
		l[2].text = "%.1f MH/s,  %d W,  makes %s and costs %s a minute" % [s.hash, s.watts, Bank.dollars(s.hash * Mint.PER_HASH * 60.0 * mint().price), Bank.dollars(s.watts * Mint.POWER * 60.0)]
	var t := mint().totals()
	var income := t.x * Mint.PER_HASH * 60.0 * mint().price
	_sums.text = "Nothing is mining." if t.y == 0.0 else "Together: %.0f MH/s and %d W. That makes %s and costs %s a minute. It is %.0f degrees in the garage.%s" % [
		t.x, t.y, Bank.dollars(income), Bank.dollars(t.y * Mint.POWER * 60.0), Game.temperature + Game.garage_heat, " Too hot: the machines have slowed down." if mint().too_hot() else ""]
	var xs := PackedFloat64Array()
	var h := mint().history
	for i in h.size():
		xs.append((i - h.size() + 1) * Mint.STEP / 60.0)
	_plot.show_data(xs, [h] as Array[PackedFloat64Array], PackedStringArray(["price"]))
