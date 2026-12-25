class_name AppManual
extends HBoxContainer
## The manual: a list of its pages and a search on the left, the page on paper on the right. Manual has the texts.

const INK := Color(0.16, 0.15, 0.14)
const SOFT := Color(0.42, 0.40, 0.37)
const PAPER := Color(0.97, 0.95, 0.88)
const LINK := "9a4a00"
const WIDE := 780.0

var desk: Desk
var at := ""  ## the page that is open, or "" while there are search results

var _find := LineEdit.new()
var _list := Tree.new()
var _items := {}  ## page to its line in the list
var _scroll := ScrollContainer.new()
var _page := VBoxContainer.new()
var _back: Button
var _past: Array = []


func _ready() -> void:
	add_theme_constant_override("separation", 12)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 290
	add_child(left)
	_find.placeholder_text = "Search the manual"
	_find.clear_button_enabled = true
	_find.text_changed.connect(_search)
	_find.text_submitted.connect(func(_t):
		var found := Manual.search(_find.text)
		if found:
			open(found[0]))
	left.add_child(_find)
	_list.hide_root = true
	_list.focus_mode = FOCUS_NONE
	_list.size_flags_vertical = SIZE_EXPAND_FILL
	_list.add_theme_font_size_override("font_size", 15)
	_list.item_selected.connect(func():
		var to: Variant = _list.get_selected().get_metadata(0)
		if to and to != at:
			open(to))
	_list.item_mouse_selected.connect(func(_p, _b):  # a click on a chapter opens and closes it
		var i := _list.get_selected()
		if i and i.get_metadata(0) == null:
			i.collapsed = not i.collapsed
			i.deselect(0))
	left.add_child(_list)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(right)
	var top := HBoxContainer.new()
	right.add_child(top)
	_back = Ui.button(top, "Back", back)
	Ui.button(top, "Start page", open.bind(Manual.HOME))
	var sheet := PanelContainer.new()
	sheet.size_flags_vertical = SIZE_EXPAND_FILL
	sheet.add_theme_stylebox_override("panel", Ui.box(PAPER, 4, Color.TRANSPARENT, Vector2(12, 10)))
	right.add_child(sheet)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sheet.add_child(_scroll)
	var middle := CenterContainer.new()
	middle.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.add_child(middle)
	_page.custom_minimum_size.x = WIDE
	_page.add_theme_constant_override("separation", 9)
	middle.add_child(_page)
	_fill()
	open(Manual.HOME)


func _fill() -> void:
	var top := _list.create_item()
	var chapters := {}
	var shelves: TreeItem
	for a in Manual.all():
		var p: Dictionary = Manual._pages[a]
		if not chapters.has(p.chapter):
			var c: TreeItem
			if p.chapter.begins_with(Manual.PARTS):
				if shelves == null:
					shelves = _chapter(top, "Parts")
				c = _chapter(shelves, p.chapter.trim_prefix(Manual.PARTS))
			else:
				c = _chapter(top, p.chapter)
			chapters[p.chapter] = c
		var i := _list.create_item(chapters[p.chapter])
		i.set_text(0, p.title)
		i.set_metadata(0, a)
		_items[a] = i


func _chapter(under: TreeItem, name_: String) -> TreeItem:
	var c := _list.create_item(under)
	c.set_text(0, name_)
	c.set_custom_color(0, Ui.ACCENT)
	c.collapsed = under.get_child_count() > 1 or under != _list.get_root()
	return c


## Shows a page, or does what the link says.
func open(to: String, remember := true) -> void:
	var what := to.get_slice(":", 1) if ":" in to else ""
	match to.get_slice(":", 0):
		"app":
			desk.show_app(what)
			return
		"sketch":
			desk.show_app("Sketchbook")
			desk.ide.open(what)
			return
		"shop":
			desk.show_app("Browser")
			desk.browser.shop_for(what)
			return
		"start":
			for a in desk.main.addons:
				if a is FirstSteps:
					a.begin(what.to_int())
			return
	if not Manual.has(to):
		return
	if remember and at != "" and at != to:
		_past.append(at)
	at = to
	_back.disabled = _past.is_empty()
	var i: TreeItem = _items[to]
	var up := i.get_parent()
	if up.collapsed:  # come from elsewhere: only its own chapter stays open
		for c in _list.get_root().get_children():
			c.collapsed = true
	while up:
		up.collapsed = false
		up = up.get_parent()
	i.select(0)
	_list.scroll_to_item(i)
	_write(Manual.page(to))


func back() -> void:
	if _past:
		open(_past.pop_back(), false)


# ---- the search

func _search(words: String) -> void:
	if words.strip_edges() == "":
		open(at if at else _past.pop_back() if _past else Manual.HOME, false)
		return
	if at:
		_past.append(at)
		at = ""
		_back.disabled = false
	_clear()
	_list.deselect_all()
	var found := Manual.search(words)
	_head("%s for \"%s\"" % [Ui.count(found.size(), "page") if found else "Nothing", words.strip_edges()])
	if found.is_empty():
		_say("Try another word, or a shorter one. Every part has a page as well: search for what is printed on it.")
	for a in found.slice(0, 25):
		var p := Manual.page(a)
		_say("[font_size=19][url=%s][color=#%s]%s[/color][/url][/font_size]   [color=#%s]%s[/color]\n%s" % [a, LINK, p.title, SOFT.to_html(false), p.chapter, _safe(Manual.excerpt(a, words))])


# ---- a page

func _clear() -> void:
	PageKit.clear(_page)
	_scroll.scroll_vertical = 0


func _write(p: Dictionary) -> void:
	_clear()
	_say("[color=#%s]%s[/color]" % [SOFT.to_html(false), p.chapter], 14)
	_head(p.title)
	var lines: PackedStringArray = p.text.split("\n")
	var n := 0
	var para := PackedStringArray()
	while n <= lines.size():
		var l := lines[n] if n < lines.size() else ""
		var other := l == "" or l.begins_with("## ") or l.begins_with("- ") or l.begins_with("| ") or l.begins_with("```") or l.begins_with("![")
		if other and para:
			_paragraph(" ".join(para))
			para.clear()
		if l.begins_with("## "):
			_say("[b]%s[/b]" % _rich(l.substr(3)), 20).add_theme_constant_override("line_separation", 0)
		elif l.begins_with("- "):
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			_page.add_child(row)
			_dot(row)
			_text(row, _rich(l.substr(2)), 17)
		elif l.begins_with("!["):
			_picture(l.get_slice("](", 1).trim_suffix(")"), l.get_slice("](", 0).substr(2))
		elif l.begins_with("```"):
			var code := PackedStringArray()
			n += 1
			while n < lines.size() and not lines[n].begins_with("```"):
				code.append(lines[n])
				n += 1
			_code("\n".join(code))
		elif l.begins_with("| "):
			var rows := []
			while n < lines.size() and lines[n].begins_with("| "):
				rows.append(lines[n].trim_prefix("| ").trim_suffix(" |").split(" | "))
				n += 1
			_table(rows)
			continue
		elif l != "":
			para.append(l)
		n += 1
	_ways_on(p.at)


## A line that is nothing but a link which does something is a button.
func _paragraph(text: String) -> void:
	var m := RegEx.create_from_string("^\\[([^\\]]+)\\]\\(((?:start|shop):[^)]*)\\)$").search(text)
	if m:
		var row := HBoxContainer.new()
		_page.add_child(row)
		PageKit.button(row, m.get_string(1), open.bind(m.get_string(2)))
	else:
		_say(_rich(text))


func _head(text: String) -> void:
	_say("[b]%s[/b]" % _safe(text), 30)


func _say(rich: String, size_ := 17) -> RichTextLabel:
	return _text(_page, rich, size_)


func _text(parent: Node, rich: String, size_: int) -> RichTextLabel:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.fit_content = true
	t.scroll_active = false
	t.selection_enabled = true
	t.size_flags_horizontal = SIZE_EXPAND_FILL
	t.add_theme_color_override("default_color", INK)
	for s in ["normal", "bold", "mono"]:
		t.add_theme_font_size_override(s + "_font_size", size_)
	t.add_theme_font_override("mono_font", Ui.mono())
	t.add_theme_constant_override("line_separation", 3)
	t.text = rich
	t.meta_clicked.connect(func(m): open(str(m)))
	parent.add_child(t)
	return t


func _dot(row: Node) -> void:
	var d := Label.new()
	d.text = "\u2022"
	d.size_flags_vertical = SIZE_SHRINK_BEGIN
	d.add_theme_color_override("font_color", INK)
	d.add_theme_font_size_override("font_size", 17)
	row.add_child(d)


func _picture(of: String, caption: String) -> void:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", Ui.box(Color.WHITE, 8, PAPER.darkened(0.12), Vector2(8, 8)))
	c.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_page.add_child(c)
	var small := of.begins_with("part:") or of.begins_with("shop:")
	PageKit.picture(c, Photo.of(of.get_slice(":", 1) if small else of), Vector2(330, 227) if small else Vector2(620, 349))
	if caption:
		_say("[color=#%s]%s[/color]" % [SOFT.to_html(false), _rich(caption)], 14)


func _code(text: String) -> void:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", Ui.box(PAPER.darkened(0.07), 6, Color.TRANSPARENT, Vector2(16, 12)))
	_page.add_child(c)
	_text(c, "[code]%s[/code]" % _safe(text), 15)


func _table(rows: Array) -> void:
	var c := PanelContainer.new()
	c.add_theme_stylebox_override("panel", Ui.box(Color(1, 1, 1, 0.55), 6, PAPER.darkened(0.12), Vector2(16, 10)))
	c.size_flags_horizontal = SIZE_SHRINK_BEGIN
	_page.add_child(c)
	var g := GridContainer.new()
	g.columns = 2
	g.add_theme_constant_override("h_separation", 26)
	g.add_theme_constant_override("v_separation", 5)
	c.add_child(g)
	for r in rows:
		var a := _text(g, "[b]%s[/b]" % _rich(r[0]), 16)
		a.autowrap_mode = TextServer.AUTOWRAP_OFF
		a.size_flags_horizontal = SIZE_SHRINK_BEGIN
		_text(g, _rich(r[1]), 16).custom_minimum_size.x = 440


## The pages before and after this one.
func _ways_on(here: String) -> void:
	var all := Manual.all()
	var i := all.find(here)
	var line := HSeparator.new()
	line.modulate = Color(0, 0, 0, 0.35)
	_page.add_child(line)
	var row := HBoxContainer.new()
	_page.add_child(row)
	for step in [-1, 1]:
		var to: String = all[i + step] if i + step >= 0 and i + step < all.size() else ""
		if to:
			PageKit.button(row, ("Before: %s" if step < 0 else "Next: %s") % Manual._pages[to].title, open.bind(to), Color(0.90, 0.87, 0.79))
		if step < 0:
			var gap := Control.new()
			gap.size_flags_horizontal = SIZE_EXPAND_FILL
			row.add_child(gap)


# ---- Markdown to what a RichTextLabel knows

static func _safe(text: String) -> String:
	return text.replace("[", "[lb]")


static func _rich(text: String) -> String:
	var out := ""
	var from := 0
	for m in RegEx.create_from_string("\\[([^\\]]+)\\]\\(([a-z]+:(?:[^()]|\\([^)]*\\))*)\\)|\\*\\*([^*]+)\\*\\*|`([^`]+)`").search_all(text):
		out += _safe(text.substr(from, m.get_start() - from))
		if m.get_string(2):
			out += "[url=%s][color=#%s]%s[/color][/url]" % [m.get_string(2), LINK, _safe(m.get_string(1))]
		elif m.get_string(3):
			out += "[b]%s[/b]" % _safe(m.get_string(3))
		else:
			out += "[code]%s[/code]" % _safe(m.get_string(4))
		from = m.get_end()
	return out + _safe(text.substr(from))
