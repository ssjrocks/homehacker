class_name AppData
extends HBoxContainer
## The downloads folder. Opens CSV files: one chart per column over the first column, and the numbers themselves.
## Builds that somebody has shared open in SharedPage.

var desk: Desk
var names := PackedStringArray()
var columns: Array[PackedFloat64Array] = []
var shared := SharedPage.new()

var _files := ItemList.new()
var _right := VBoxContainer.new()
var _title: Label
var _facts: Label
var _charts := VBoxContainer.new()
var _table := ItemList.new()
var _tabs := TabContainer.new()


func _ready() -> void:
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 250
	add_child(left)
	Ui.label(left, "Downloads", 16)
	_files.size_flags_vertical = SIZE_EXPAND_FILL
	_files.focus_mode = FOCUS_NONE
	_files.item_selected.connect(func(i): open(_files.get_item_text(i)))
	left.add_child(_files)
	Ui.button(left, "Open folder", func(): OS.shell_open(Paths.downloads()), "Show these files on your real computer")
	var right := _right
	right.size_flags_horizontal = SIZE_EXPAND_FILL
	add_child(right)
	shared.desk = desk
	shared.visible = false
	add_child(shared)
	visibility_changed.connect(look_again)
	_title = Ui.label(right, "No file open", 20)
	_facts = Ui.label(right, "Download a CSV file in the browser, or save one from the serial monitor.\nBuilds that somebody has shared with you show up here too, once their file is in this folder.", 15, Ui.DIM)
	_tabs.size_flags_vertical = SIZE_EXPAND_FILL
	_tabs.tab_focus_mode = FOCUS_NONE
	right.add_child(_tabs)
	_charts.name = "Charts"
	_tabs.add_child(_charts)
	_table.name = "Table"
	_table.add_theme_font_override("font", Ui.mono())
	_table.add_theme_font_size_override("font_size", 13)
	_tabs.add_child(_table)
	_list("")


## The player may have put something into the folder while the game was in the background.
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and is_node_ready():
		look_again()


func look_again() -> void:
	if is_visible_in_tree():
		_list(_files.get_item_text(_files.get_selected_items()[0]) if _files.is_anything_selected() else "")


func _list(current: String) -> void:
	_files.clear()
	var all := Array(DirAccess.get_files_at(Paths.downloads())).filter(func(f): return f.get_extension() in ["csv", Shared.END])
	all.sort_custom(func(a, b): return FileAccess.get_modified_time(Paths.downloads().path_join(a)) > FileAccess.get_modified_time(Paths.downloads().path_join(b)))
	for f in all:
		_files.add_item(f)
		if f == current:
			_files.select(_files.item_count - 1)


func open(file: String) -> void:
	_list(file)
	shared.visible = file.get_extension() == Shared.END
	_right.visible = not shared.visible
	if shared.visible:
		shared.open(file)
		return
	names = PackedStringArray()
	columns.clear()
	var rows := FileAccess.get_file_as_string(Paths.downloads().path_join(file)).split("\n", false)
	if rows.size() < 2:
		_title.text = file
		_facts.text = "Empty file."
		return
	names = rows[0].strip_edges().split(",")
	for n in names:
		columns.append(PackedFloat64Array())
	for i in range(1, rows.size()):
		var cells := rows[i].strip_edges().split(",")
		if cells.size() == names.size():
			for k in cells.size():
				columns[k].append(cells[k].to_float() if cells[k].is_valid_float() else NAN)
	_title.text = file
	var facts := PackedStringArray(["%d rows" % columns[0].size()])
	for k in range(1, mini(names.size(), 4)):
		var top := -INF
		for v in columns[k]:
			top = maxf(top, v)
		facts.append("highest %s %.1f" % [names[k], top])
	_facts.text = ",  ".join(facts)
	for c in _charts.get_children():
		_charts.remove_child(c)
		c.queue_free()
	for k in range(1, mini(names.size(), 6)):
		var p := Plot.new()
		p.size_flags_vertical = SIZE_EXPAND_FILL
		p.title = names[k]
		p.show_data(columns[0], [columns[k]] as Array[PackedFloat64Array], PackedStringArray([names[k]]))
		p.hovered.connect(_point)
		_charts.add_child(p)
	_table.clear()
	_table.max_columns = 1
	_table.add_item("   ".join(Array(names).map(func(n): return n.lpad(10))), null, false)
	for i in mini(columns[0].size(), 5000):
		_table.add_item("   ".join(columns.map(func(c): return String.num(c[i], 3).lpad(10))), null, false)


func _point(x: float) -> void:
	for p in _charts.get_children():
		p.cursor = x
		p.queue_redraw()
