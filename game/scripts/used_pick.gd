class_name UsedPick
extends VBoxContainer
## The used parts at the workbench: one line above the drawers that opens to a list of the crate.
## Used and new parts stay apart, because no two used ones are alike.

signal picked(item: Dictionary)

var _only: Variant = null  ## the kinds it offers, or null for all that fit on a board
var _head: Button
var _rows := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _uid := -1
var _stale := true


func _ready() -> void:
	_head = Ui.button(self, "", func(): _open(not _scroll.visible), "What you took out of old things. Each has its own story, and perhaps a fault.")
	_head.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_head.toggle_mode = true
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.visible = false
	add_child(_scroll)
	_rows.size_flags_horizontal = SIZE_EXPAND_FILL
	_rows.add_theme_constant_override("separation", 4)
	_scroll.add_child(_rows)
	UsedBox.here.changed.connect(func(): _stale = true)


func _process(_d: float) -> void:
	if _stale and get_parent().is_visible_in_tree():
		_fill()


## Offers just these kinds.
func only(kinds: Array) -> void:
	_only = kinds
	_stale = true


func _open(yes: bool) -> void:
	_scroll.visible = yes
	_head.set_pressed_no_signal(yes)


func show_picked(uid: int) -> void:
	_uid = uid
	for b in _rows.get_children():
		b.set_pressed_no_signal(b.name == "used%d" % uid)


func _fits(i: Dictionary) -> bool:
	return i.kind in _only if _only != null else Parts.INFO.has(i.kind) and not i.kind in Parts.SHELVES[Parts.BOARD_SHELF]


func _fill() -> void:
	_stale = false
	PageKit.clear(_rows)
	var all := UsedBox.here.items.filter(_fits)
	visible = not all.is_empty()
	_head.text = "Used parts   %d" % all.size()
	_scroll.custom_minimum_size.y = minf(all.size() * 36.0, 230.0)
	for i in all:
		var b := Ui.button(_rows, UsedBox.title(i), func(): picked.emit(i), UsedBox.story(i))
		b.name = "used%d" % i.uid
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		b.toggle_mode = true
		b.set_pressed_no_signal(i.uid == _uid)
		b.add_theme_color_override("font_color", UsedList.color_of(i))


## Where a used part comes from and what the player thinks of it, for the panel beside a board.
static func about(to: Node, item: Dictionary) -> void:
	var said := UsedBox.verdict(item)
	Ui.wrapped(to, "Used: %s%s." % [UsedBox.story(item), ", and " + said if said else ""], 270, 14, UsedList.color_of(item) if said else Ui.ACCENT)
	if said == "":
		Ui.wrapped(to, "Nobody has measured it yet. The crate of used parts has a multimeter.", 270)
