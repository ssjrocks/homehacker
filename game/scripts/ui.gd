class_name Ui
## The look of every panel in the game, and small builders for them.

const INK := Color(0.90, 0.92, 0.94)
const DIM := Color(0.60, 0.65, 0.70)
const BACK := Color(0.075, 0.09, 0.105, 0.94)
const RAISED := Color(0.135, 0.158, 0.18)
const LINE := Color(0.23, 0.27, 0.30)
const ACCENT := Color(1.0, 0.62, 0.18)
const GOOD := Color(0.38, 0.85, 0.45)
const BAD := Color(1.0, 0.40, 0.32)

static var _theme: Theme


static func box(color: Color, radius := 6, border := Color.TRANSPARENT, pad := Vector2(10, 6)) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	if border.a > 0.0:
		s.border_color = border
		s.set_border_width_all(1)
	s.content_margin_left = pad.x
	s.content_margin_right = pad.x
	s.content_margin_top = pad.y
	s.content_margin_bottom = pad.y
	return s


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font_size = 15
	for c in ["Label", "Button", "CheckBox", "OptionButton", "LineEdit", "TextEdit", "CodeEdit", "RichTextLabel", "ItemList", "PopupMenu", "TabBar", "TabContainer"]:
		t.set_color("font_color", c, INK)
	t.set_color("default_color", "RichTextLabel", INK)
	for c in ["Button", "OptionButton"]:
		t.set_stylebox("normal", c, box(RAISED, 5, LINE))
		t.set_stylebox("hover", c, box(RAISED.lightened(0.08), 5, LINE.lightened(0.2)))
		t.set_stylebox("pressed", c, box(ACCENT.darkened(0.55), 5, ACCENT))
		t.set_stylebox("disabled", c, box(RAISED.darkened(0.3), 5, LINE.darkened(0.3)))
		t.set_stylebox("focus", c, StyleBoxEmpty.new())
		t.set_color("font_hover_color", c, Color.WHITE)
		t.set_color("font_pressed_color", c, Color(1, 0.9, 0.75))
		t.set_color("font_disabled_color", c, DIM.darkened(0.35))
	for c in ["Panel", "PanelContainer"]:
		t.set_stylebox("panel", c, box(BACK, 8, LINE, Vector2(14, 12)))
	for c in ["LineEdit", "TextEdit", "CodeEdit"]:
		t.set_stylebox("normal", c, box(Color(0.045, 0.055, 0.065), 4, LINE, Vector2(8, 6)))
		t.set_stylebox("focus", c, box(Color(0, 0, 0, 0), 4, ACCENT.darkened(0.3), Vector2(8, 6)))
		t.set_stylebox("read_only", c, box(Color(0.045, 0.055, 0.065), 4, LINE, Vector2(8, 6)))
	t.set_stylebox("panel", "ItemList", box(Color(0.045, 0.055, 0.065), 4, LINE, Vector2(6, 6)))
	t.set_stylebox("focus", "ItemList", StyleBoxEmpty.new())
	for k in ["selected", "selected_focus", "hovered_selected", "hovered_selected_focus"]:
		t.set_stylebox(k, "ItemList", box(ACCENT.darkened(0.55), 4, Color.TRANSPARENT, Vector2(6, 3)))
	t.set_stylebox("hovered", "ItemList", box(RAISED, 4, Color.TRANSPARENT, Vector2(6, 3)))
	t.set_stylebox("panel", "PopupMenu", box(Color(0.1, 0.12, 0.14), 6, LINE, Vector2(8, 8)))
	t.set_stylebox("hover", "PopupMenu", box(ACCENT.darkened(0.55), 4))
	t.set_stylebox("panel", "TabContainer", box(Color(0.06, 0.072, 0.085), 0, LINE, Vector2(8, 8)))
	t.set_stylebox("tab_selected", "TabContainer", box(Color(0.06, 0.072, 0.085), 4, LINE, Vector2(14, 6)))
	t.set_stylebox("tab_unselected", "TabContainer", box(RAISED.darkened(0.2), 4, Color.TRANSPARENT, Vector2(14, 6)))
	t.set_stylebox("tab_hovered", "TabContainer", box(RAISED, 4, Color.TRANSPARENT, Vector2(14, 6)))
	t.set_stylebox("tab_focus", "TabContainer", StyleBoxEmpty.new())
	t.set_color("font_selected_color", "TabContainer", ACCENT)
	t.set_color("font_unselected_color", "TabContainer", DIM)
	t.set_stylebox("panel", "TooltipPanel", box(Color(0.05, 0.06, 0.07, 0.97), 5, LINE))
	t.set_constant("separation", "VBoxContainer", 8)
	t.set_constant("separation", "HBoxContainer", 8)
	_theme = t
	return t


static func mono() -> Font:
	var f := SystemFont.new()
	f.font_names = ["JetBrains Mono", "Ubuntu Mono", "DejaVu Sans Mono", "Consolas", "monospace"]
	return f


## "1 part", "2 parts"
static func count(n: int, what: String, many := "") -> String:
	return "%d %s" % [n, what if n == 1 else many if many else what + "s"]


## A number without zeros behind the point: "86", "1.6".
static func num(v: float) -> String:
	return String.num(v, 1).trim_suffix(".0")


static func label(parent: Node, text: String, size := 15, color := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	parent.add_child(l)
	return l


static func wrapped(parent: Node, text: String, width: float, size := 14, color := DIM) -> Label:
	var l := label(parent, text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size.x = width
	return l


static func button(parent: Node, text: String, action: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.pressed.connect(action)
	parent.add_child(b)
	return b


static func slider(parent: Node, lo: float, hi: float, step: float, value: float, action: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = lo
	s.max_value = hi
	s.step = step
	s.value = value
	s.focus_mode = Control.FOCUS_NONE
	s.custom_minimum_size = Vector2(150, 22)
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.value_changed.connect(action)
	parent.add_child(s)
	return s


static func panel(parent: Node, preset: Control.LayoutPreset, margin := 16) -> VBoxContainer:
	var p := PanelContainer.new()
	parent.add_child(p)
	p.set_anchors_and_offsets_preset(preset, Control.PRESET_MODE_MINSIZE, margin)
	p.grow_horizontal = Control.GROW_DIRECTION_END if preset in [Control.PRESET_TOP_LEFT, Control.PRESET_BOTTOM_LEFT, Control.PRESET_LEFT_WIDE] else Control.GROW_DIRECTION_BEGIN if preset in [Control.PRESET_TOP_RIGHT, Control.PRESET_BOTTOM_RIGHT, Control.PRESET_RIGHT_WIDE, Control.PRESET_CENTER_RIGHT] else Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN if preset in [Control.PRESET_BOTTOM_LEFT, Control.PRESET_BOTTOM_RIGHT, Control.PRESET_CENTER_BOTTOM] else Control.GROW_DIRECTION_BOTH if preset == Control.PRESET_CENTER_RIGHT else Control.GROW_DIRECTION_END
	var v := VBoxContainer.new()
	p.add_child(v)
	return v
