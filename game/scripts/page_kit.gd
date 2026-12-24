class_name PageKit
## The look of the web pages in the laptop's browser: dark ink on light paper.

const INK := Color(0.12, 0.13, 0.15)
const SOFT := Color(0.42, 0.44, 0.47)
const PAPER := Color(0.97, 0.97, 0.96)
const CARD := Color(1, 1, 1)
const EDGE := Color(0.86, 0.86, 0.84)


static func paper(c: PanelContainer, color := PAPER, pad := Vector2(22, 16)) -> void:
	c.add_theme_stylebox_override("panel", Ui.box(color, 4, Color.TRANSPARENT, pad))


static func card(parent: Node, pad := Vector2(12, 12)) -> VBoxContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Ui.box(CARD, 8, EDGE, pad))
	parent.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	p.add_child(v)
	return v


static func label(parent: Node, text: String, size := 15, color := INK) -> Label:
	return Ui.label(parent, text, size, color)


static func button(parent: Node, text: String, action: Callable, color := Color(0.98, 0.72, 0.2)) -> Button:
	var b := Ui.button(parent, text, action)
	b.add_theme_stylebox_override("normal", Ui.box(color, 5, color.darkened(0.15), Vector2(14, 7)))
	b.add_theme_stylebox_override("hover", Ui.box(color.lightened(0.15), 5, color.darkened(0.15), Vector2(14, 7)))
	b.add_theme_stylebox_override("pressed", Ui.box(color.darkened(0.1), 5, color.darkened(0.3), Vector2(14, 7)))
	b.add_theme_stylebox_override("disabled", Ui.box(Color(0.9, 0.9, 0.89), 5, EDGE, Vector2(14, 7)))
	var ink := INK if color.get_luminance() > 0.35 else Color.WHITE
	for s in ["font_color", "font_hover_color", "font_pressed_color"]:
		b.add_theme_color_override(s, ink)
	b.add_theme_color_override("font_disabled_color", Color(0.6, 0.6, 0.6))
	return b


static func picture(parent: Node, tex: Texture2D, size: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.custom_minimum_size = size
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t


static func clear(n: Node) -> void:
	for c in n.get_children():
		n.remove_child(c)
		c.queue_free()
