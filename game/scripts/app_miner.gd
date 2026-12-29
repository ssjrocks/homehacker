class_name AppMiner
extends VBoxContainer
## Mining: which machines are on, what they make and cost, and the market to sell the coins on.

var desk: Desk
var _coins: Label
var _worth: Label
var _sell: Button
var _ten: Button
var _sums: Label
var _bill: Label
var _heat: Label
var _rate: Label
var _strip := PriceStrip.new()
var _noise: Label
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
	_ten = Ui.button(top, "Sell 10", _part_with.bind(10.0))
	_sell = Ui.button(top, "Sell all", _part_with.bind(INF))
	for b in [_ten, _sell]:
		b.custom_minimum_size = Vector2(170, 46)
		b.size_flags_vertical = SIZE_SHRINK_CENTER
	_plot.custom_minimum_size.y = 190
	_plot.title = "Price of one garagecoin, in dollars"
	_plot.unit_x = " min"
	_plot.hovered.connect(func(x): _plot.cursor = x; _plot.queue_redraw())
	add_child(_plot)
	_rate = Ui.label(self, "", 16)
	_strip.power = mint().power()
	add_child(_strip)
	_sums = Ui.label(self, "", 16)
	_bill = Ui.label(self, "", 16)
	_heat = Ui.wrapped(self, "", 900, 16, Color.WHITE)
	_noise = Ui.wrapped(self, "", 900, 16, Color.WHITE)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	_rows.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(_rows)
	Ui.wrapped(self, "Mining turns electricity into coins, and all of that electricity ends up as heat. Selling many coins at once pushes their price down, and it recovers in a few minutes. Better gear is in the shop, under Mining. Garagecoins only exist in this game.", 900, 14)


func mint() -> Mint:
	return desk.main.mint


func _part_with(coins: float) -> void:
	if mint().sell(coins) > 0.0:
		Sounds.tell("coin")
	_tick = 1.0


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
	_sell.text = "Sell all for %s" % Bank.dollars(mint().brings())
	_sell.disabled = mint().brings() < 0.01
	_ten.text = "Sell 10 for %s" % Bank.dollars(mint().brings(10.0))
	_ten.disabled = bank.coins < 10.0
	for l in _live:
		l[1].set_pressed_no_signal(l[0].mining)
		var s := Mint.spec(l[0])
		var fast := mint().speed(l[0])
		var draws := mint().watts(l[0])
		l[2].text = "%.1f MH/s,  %d W,  makes %s and costs %s a minute%s" % [s.hash * fast, draws, Bank.dollars(s.hash * fast * Mint.PER_HASH * 60.0 * mint().price), Bank.dollars(draws * mint().power().price() * 60.0),
			",  slowed down to %d %% by the heat" % roundi(fast * 100) if l[0].mining and fast < 0.995 else ""]
	var t := mint().totals()
	var income := t.x * Mint.PER_HASH * 60.0 * mint().price
	_sums.text = "Nothing is mining." if t.y == 0.0 else "Together: %.0f MH/s and %d W. That makes %s and costs %s a minute." % [t.x, t.y, Bank.dollars(income), Bank.dollars(t.y * mint().power().price() * 60.0)]
	_rate.text = "Electricity: %s A board can stop the miners while it is dear: see the sketch cheap_power." % PowerPrice.words(mint().power().clock)
	_rate.modulate = PowerPrice.color(PowerPrice.cents(mint().power().clock)).lerp(Color.WHITE, 0.45)
	_tell(t.y > 0.0)
	var xs := PackedFloat64Array()
	var h := mint().history
	for i in h.size():
		xs.append((i - h.size() + 1) * Mint.STEP / 60.0)
	_plot.show_data(xs, [h] as Array[PackedFloat64Array], PackedStringArray(["price"]))


const FINE := Color(0.62, 0.85, 0.64)
const BAD := Color(1.0, 0.66, 0.35)

## Does a fan run where it stands?
func _aired(m: Node3D, p: Power) -> bool:
	var s := Shed.around(m.global_position)
	return s.fan.on if s else p.fan.on


## The bill, the heat and the noise, each with what helps against it.
func _tell(busy: bool) -> void:
	var p := mint().power()
	_bill.text = "The last power bill of %s isn't paid. The power for mining is off until you have the money: sell some coins." % Bank.dollars(p.owed) if p.owed > 0.0 \
		else "Power bill so far: %s. It comes after %d:%02d more with something running." % [Bank.dollars(p.used), int(p.left) / 60, int(p.left) % 60]
	_bill.modulate = BAD if p.owed > 0.0 else Color.WHITE
	var mining := mint().machines().filter(func(m): return m.mining)
	var hot := mining.filter(func(m): return mint().speed(m) < 0.995)
	var slow := hot.size()
	_heat.text = "It is %.0f degrees in the garage%s." % [Game.temperature + Game.garage_heat, ", and the fan in the wall is running" if p.fan.on else ""]
	for s: Shed in Shed.all.filter(func(s): return mining.any(func(m): return s.has_point(m.global_position))):
		_heat.text += " In the shed it is %.0f%s." % [s.warm, ", with its fan running" if s.fan.on else ""]
	if slow:
		_heat.text += " %s slowed down by the heat. %s" % ["One machine is" if slow == 1 else "%d machines are" % slow,
			"Spread them out, or stand some in the yard." if hot.all(func(m): return _aired(m, p)) else "The fan in the wall would help: a board with a switch box can run it, like the ready-made board \"Thermostat\"."]
	_heat.modulate = BAD if slow else FINE if busy else Color.WHITE
	var worst := ""
	for who in Neighbourhood.PEOPLE:
		if worst == "" or p.heard(who) - Power.bears(who) > p.heard(worst) - Power.bears(worst):
			worst = who
	var db := p.heard(worst)
	_noise.visible = busy
	_noise.text = "At %s's window it is %.0f dB loud. %s" % [Neighbourhood.PEOPLE[worst].short, ceilf(db),
		"That is too much for a neighbour, who minds more than %.0f. Cool machines are quiet ones, and in the garage they are quieter than outside." % Power.bears(worst) if db > Power.bears(worst) else "Nobody minds up to %.0f." % Power.bears(worst)]
	_noise.modulate = BAD if db > Power.bears(worst) else FINE
