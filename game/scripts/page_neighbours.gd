class_name PageNeighbours
extends PanelContainer
## neighbours/: who lives around the garage, how they feel about the player and why, and what they pay for.

const TINT := Color(0.16, 0.36, 0.2)

var desk: Desk
var _people := VBoxContainer.new()
var _work := VBoxContainer.new()
var _shown := ""  ## what the cards were made from
var _next := 0.0


func _ready() -> void:
	PageKit.paper(self)
	var all := VBoxContainer.new()
	all.add_theme_constant_override("separation", 10)
	add_child(all)
	PageKit.label(all, "Over the Fence", 30, TINT)
	PageKit.label(all, "The people around you, and what they would pay somebody for. Take what you like, when you like: nobody is in a hurry.", 15, PageKit.SOFT)
	var row := HBoxContainer.new()
	row.size_flags_vertical = SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 22)
	all.add_child(row)
	for v in [_people, _work]:
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_horizontal = SIZE_EXPAND_FILL
		scroll.size_flags_stretch_ratio = 1.0 if v == _people else 1.15
		row.add_child(scroll)
		v.size_flags_horizontal = SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 10)
		scroll.add_child(v)


func hood() -> Neighbourhood:
	return desk.main.addons.filter(func(a): return a is Neighbourhood)[0]


## Made anew only when something on it has changed, or a click could fall between two copies of a button.
func _process(delta: float) -> void:
	_next -= delta
	if _next > 0.0 or not is_visible_in_tree():
		return
	_next = 0.4
	var h := hood()
	var now := str([h.jobs.map(func(j): return [j.on, not j.on and j.offered(), j.how() if j.on else j.ask()]), h.memories, h.paid.size(), h.mood.values().map(func(v): return snappedf(v, 0.05)), desk.main.bank.money >= Neighbourhood.FLOWERS])
	if now != _shown:
		_shown = now
		_refresh(h)


func _refresh(h: Neighbourhood) -> void:
	PageKit.clear(_people)
	PageKit.clear(_work)
	for who in h.PEOPLE:
		_person(h, who)
	var taken := h.taken()
	var offers := h.offers()
	if taken:
		PageKit.label(_work, "What you said you would do", 19)
		for j in taken:
			_job(h, j)
	PageKit.label(_work, "What they need", 19)
	for j in offers:
		_job(h, j)
	if offers.is_empty():
		Ui.wrapped(_work, "Nothing right now. Grass grows and gadgets break, so look in again later.", 480, 15, PageKit.SOFT)
	if h.paid:
		PageKit.label(_work, "What they paid you", 19)
		var list := GridContainer.new()
		list.columns = 3
		list.add_theme_constant_override("h_separation", 26)
		_work.add_child(list)
		for i in range(h.paid.size() - 1, maxi(h.paid.size() - 11, -1), -1):
			var p: Dictionary = h.paid[i]
			PageKit.label(list, h.PEOPLE[p.who].short, 14)
			PageKit.label(list, p.title, 14)
			PageKit.label(list, Bank.dollars(p.dollars), 14)


func _person(h: Neighbourhood, who: String) -> void:
	var p: Dictionary = h.PEOPLE[who]
	var c := PageKit.card(_people, Vector2(14, 12))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	c.add_child(row)
	var face := Face.new()
	face.looks = p
	face.mood = h.mood[who]
	face.custom_minimum_size = Vector2(84, 92)
	row.add_child(face)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(v)
	PageKit.label(v, p.name, 18)
	var good: bool = h.mood[who] >= 0.42
	PageKit.label(v, "%s, and %s" % [p.where.left(1).to_upper() + p.where.substr(1), h.feeling(h.mood[who])], 13, Color(0.1, 0.45, 0.2) if good else Color(0.68, 0.2, 0.1))
	Ui.wrapped(v, p.about, 330, 14, PageKit.INK)
	for m in h.memories[who].slice(-3):
		Ui.wrapped(v, m.text, 330, 13, Color(0.68, 0.2, 0.1) if m.bad and not m.mended else PageKit.SOFT)
	if h.grudges(who):
		var b := PageKit.button(v, "Send flowers, " + Bank.dollars(h.FLOWERS), func(): h.send_flowers(who), Color(0.93, 0.72, 0.76))
		b.size_flags_horizontal = SIZE_SHRINK_BEGIN
		b.disabled = desk.main.bank.money < h.FLOWERS


func _job(h: Neighbourhood, j: Job) -> void:
	var c := PageKit.card(_work, Vector2(16, 12))
	PageKit.label(c, "%s for %s" % [j.title(), h.PEOPLE[j.who].short], 18, TINT if j.on else PageKit.INK)
	Ui.wrapped(c, j.how() if j.on else "\"%s\"" % j.ask(), 480, 15, PageKit.INK)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	c.add_child(row)
	if j.on:
		PageKit.button(row, "Give it back", func(): h.give_back(j), Color(0.9, 0.9, 0.88))
	else:
		PageKit.button(row, "I'll do it", func(): h.take(j), Color(0.55, 0.78, 0.5))
	PageKit.label(row, "up to " + Bank.dollars(h.price(j)), 16)


## A portrait with the same face as the one at the door.
class Face extends Control:
	var looks := {}
	var mood := 0.5

	func _draw() -> void:
		var c := size / 2
		draw_circle(c, 44.0, looks.top.lightened(0.55), true, -1.0, true)
		for bust in Geometry2D.intersect_polygons(_disc(c, 44.0), _disc(c + Vector2(0, 54), 34.0)):
			draw_colored_polygon(bust, looks.top)
		var hair: Color = looks.hair
		match looks.get("style", ""):
			"bun":
				draw_circle(c + Vector2(0, -36), 10.0, hair, true, -1.0, true)
			"long":
				draw_rect(Rect2(c + Vector2(-25, -8), Vector2(50, 40)), hair)
		draw_circle(c + Vector2(0, -7), 26.0, hair, true, -1.0, true)
		draw_circle(c + Vector2(0, 0), 22.0, looks.skin, true, -1.0, true)
		if looks.get("style", "") == "beard":
			draw_arc(c + Vector2(0, 3), 17.0, 0.15, PI - 0.15, 20, hair, 9.0, true)
		var smile := clampf((mood - 0.42) * 2.4, -1.0, 1.0)
		for s in [-1, 1]:
			draw_circle(c + Vector2(s * 8, -2), 2.4, Color(0.05, 0.05, 0.06), true, -1.0, true)
			var tilt := minf(smile, 0.0) * 3.5
			draw_line(c + Vector2(s * 4, -9 - tilt), c + Vector2(s * 12, -9 + tilt * 0.4), hair.darkened(0.2), 2.0, true)
			if looks.get("glasses", false):
				draw_arc(c + Vector2(s * 8, -2), 6.0, 0, TAU, 24, Color(0.12, 0.12, 0.13), 1.5, true)
		if looks.get("glasses", false):
			draw_line(c + Vector2(-2, -2), c + Vector2(2, -2), Color(0.12, 0.12, 0.13), 1.5, true)
		var mouth := PackedVector2Array()
		for i in 13:
			var x := (i - 6) / 6.0
			mouth.append(c + Vector2(x * 9.0, 12.0 - smile * 5.0 * (x * x - 0.4)))
		draw_polyline(mouth, Color(0.45, 0.12, 0.12), 2.2, true)

	func _disc(at: Vector2, r: float) -> PackedVector2Array:
		var out := PackedVector2Array()
		for i in 48:
			out.append(at + Vector2.from_angle(TAU * i / 48) * r)
		return out
