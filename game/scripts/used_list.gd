class_name UsedList
extends VBoxContainer
## The crate of used parts as a list, and the multimeter for the one that is picked. The meter only
## says what it reads and what a good part reads: whether it is good is for the player to say.

const WIDE := 300.0

var picked := -1
var chosen := false  ## the player has picked it. What was just taken out is only shown.
var _head: Label
var _rows := VBoxContainer.new()
var _card := VBoxContainer.new()
var _stale := false


func _ready() -> void:
	_head = Ui.label(self, "", 18)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(WIDE, 120)
	add_child(scroll)
	_rows.size_flags_horizontal = SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 4)
	scroll.add_child(_rows)
	_card.add_theme_constant_override("separation", 5)
	add_child(_card)
	box().changed.connect(func(): _stale = true)
	refresh()


static func box() -> UsedBox:
	return UsedBox.here


func _process(_d: float) -> void:
	if _stale and is_visible_in_tree():
		refresh()


func pick(uid: int, by_hand := true) -> void:
	picked = uid
	chosen = by_hand
	refresh()


## "good" is green, "bad" is red, and nothing yet is as it is.
static func color_of(item: Dictionary) -> Color:
	return {"good": Ui.GOOD, "bad": Ui.BAD}.get(item.said, Ui.INK)


func refresh() -> void:
	_stale = false
	_head.text = "Used parts, %d" % box().items.size()
	PageKit.clear(_rows)
	if box().items.is_empty():
		Ui.wrapped(_rows, "Nothing in the crate yet. What you take out of old things ends up in here.", WIDE - 10)
	for i in box().items:
		var b := Ui.button(_rows, UsedBox.title(i), pick.bind(i.uid), UsedBox.story(i))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.toggle_mode = true
		b.set_pressed_no_signal(i.uid == picked)
		b.add_theme_color_override("font_color", color_of(i))
		b.name = "used%d" % i.uid
	PageKit.clear(_card)
	var item := box().find(picked)
	if item.is_empty():
		return
	Ui.label(_card, UsedBox.title(item), 17)
	Ui.wrapped(_card, Gadgets.sentence(UsedBox.story(item)), WIDE)
	readings(_card, item, WIDE)
	if item.kind == "toy_remote":
		Ui.button(_card, "Take it out", func(): Scrap.it.hand_out(item.uid), "Into your hands. It moves the receiver board out of a toy.")
	var row := HBoxContainer.new()
	_card.add_child(row)
	if ScrapParts.is_cut(item.kind):  # there is nothing to find out about it
		Ui.button(row, "Throw it away", _toss, "Into the bin, for good").size_flags_horizontal = SIZE_EXPAND_FILL
		return
	for k in [["good", "It's good", "Marks it green, so that you find it again"], ["bad", "It's bad", "Marks it red"]]:
		var b := Ui.button(row, k[1], func(): box().mark(picked, k[0]), k[2])
		b.toggle_mode = true
		b.set_pressed_no_signal(item.said == k[0])
		b.size_flags_horizontal = SIZE_EXPAND_FILL
	Ui.button(row, "Throw it away", _toss, "Into the bin, for good").size_flags_horizontal = SIZE_EXPAND_FILL


## What the multimeter says about a loose part, next to what it says about a good one.
static func readings(to: Node, item: Dictionary, wide: float) -> void:
	if ScrapParts.is_cut(item.kind) or item.kind == "toy_remote":
		Ui.wrapped(to, Framing.KINDS[item.kind].about if ScrapParts.is_cut(item.kind) else Gadgets.PIECES.toy_remote.about, wide)
		return
	if Gadgets.PIECES.has(item.kind):
		Ui.wrapped(to, Gadgets.PIECES[item.kind].about, wide)
		Ui.wrapped(to, "A multimeter can't tell whether it works. Only an appliance it fits into can.", wide, 14, Ui.ACCENT)
		return
	for t in Wear.test(item):
		Ui.label(to, t[0], 13, Ui.DIM)
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", Ui.box(Color(0.66, 0.72, 0.62), 4, Color(0.3, 0.33, 0.28), Vector2(10, 2)))
		to.add_child(p)
		var l := Ui.label(p, t[1], 18, Color(0.08, 0.1, 0.07))
		l.add_theme_font_override("font", Ui.mono())
		Ui.wrapped(to, "A good one: %s" % t[2], wide, 13, Ui.ACCENT)


func _toss() -> void:
	box().take(picked)
	Sounds.tell("rip", -16.0)
	picked = -1
	refresh()
