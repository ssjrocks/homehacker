class_name RocketPanel
extends Control
## Setting up a rocket. Anywhere: what to fill in, fins, nose, parachute and what rides in it. At the
## rocket workbench also bottles, tubes, stages, whole designs, and a forecast of the flight.

signal done

const WIDE := 410.0

var main: Node
var rocket: RocketNode
var bench: RocketBench  ## null when the rocket stands somewhere else
var _at := 0  ## the stage whose settings show
var _bar := 5.0  ## the pressure the forecast is for
var _chosen := ""  ## of the designs on the left
var _box: VBoxContainer
var _left: VBoxContainer
var _facts: Label
var _verdict: Label
var _fill_text: Label
var _push: Label
var _forecast: Label
var _hint: Label
var _name := LineEdit.new()


func _ready() -> void:
	theme = Ui.theme()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	visible = false
	_box = _side(PRESET_RIGHT_WIDE)
	_left = _side(PRESET_LEFT_WIDE)
	_name.placeholder_text = "Name of this design"
	_name.size_flags_horizontal = SIZE_EXPAND_FILL


## A panel along one side that scrolls when there is too much in it.
func _side(preset: LayoutPreset) -> VBoxContainer:
	var p := PanelContainer.new()
	add_child(p)
	p.set_anchors_and_offsets_preset(preset, PRESET_MODE_MINSIZE, 24)
	p.grow_horizontal = GROW_DIRECTION_BEGIN if preset == PRESET_RIGHT_WIDE else GROW_DIRECTION_END
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.custom_minimum_size.x = WIDE + 14
	p.add_child(s)
	var v := VBoxContainer.new()
	v.custom_minimum_size.x = WIDE
	v.add_theme_constant_override("separation", 7)
	s.add_child(v)
	return v


func open(r: RocketNode, at: RocketBench = null) -> void:
	rocket = r
	bench = at
	_at = 0
	_chosen = ""
	visible = true
	_fill()


func close() -> void:
	if _name.get_parent():
		_name.get_parent().remove_child(_name)
	visible = false
	done.emit()


func bank() -> Bank:
	return main.bank


# ---- changing it

## Swaps the parts of the old design for those of the new one. False when some are missing.
func refit(to: Dictionary) -> bool:
	RocketPrints.settle(to)
	if rocket.board and (not Rocketry.has_bay(to) or RocketPrints.has_front(to) and RocketPrints.no_room(to, rocket.board)):
		main.toast("Take the board out of the nose first.")
		return false
	var had := Rocketry.parts_of(rocket.design)
	var need := Rocketry.parts_of(to)
	for kind in had:
		need[kind] = need.get(kind, 0) - had[kind]
	var out := bank().short_of(need)
	if out:
		main.toast("Not in your drawers: %s." % ", ".join(out.keys().map(func(k): return Goods.title(k))))
		return false
	for kind in need:
		if need[kind] > 0:
			bank().take(kind, need[kind])
		elif need[kind] < 0:
			bank().give(kind, -need[kind])
	rocket.design = to
	rocket.restyle()
	return true


## Changes one thing in a copy of the design, and keeps it if the parts are there.
func _change(how: Callable) -> void:
	var d := rocket.design.duplicate(true)
	how.call(d)
	if refit(d):
		Sounds.play("tap", rocket.global_position, -14.0)
		if bench:
			bench.look_at_rocket(rocket.full_length())
	_fill()


func _set_body(d: Dictionary, kind: String) -> void:
	var s: Dictionary = d.stages[_at]
	s.body = kind
	if s.motor and not s.motor in Rocketry.motors_for(kind):
		s.motor = ""
	s.fill = minf(s.fill, Rocketry.BODIES[kind].volume * 0.9)


# ---- the right side: the rocket

func _clear(v: VBoxContainer) -> void:
	for c in v.get_children():
		v.remove_child(c)
		c.queue_free()


func _fill() -> void:
	if _name.get_parent():
		_name.get_parent().remove_child(_name)
	_clear(_box)
	_clear(_left)
	_left.get_parent().get_parent().visible = bench != null
	var d := rocket.design
	_at = clampi(_at, 0, d.stages.size() - 1)
	Ui.label(_box, "Rocket: " + Rocketry.describe(d), 19).text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if bench or d.stages.size() > 1:
		_stages(d)
	var s: Dictionary = d.stages[_at]
	if bench:
		_bodies(s)
	if Rocketry.is_tube(s):
		_motors(s, _at == d.stages.size() - 1)
	else:
		_liquids(s)
	_choice("Fins", [["None", 0], ["2", 2], ["3", 3], ["4", 4]], s.fins, func(v): return func(x): x.stages[_at].merge({"fins": v, "lost": []}, true))
	RocketPrints.fin_rows(self, s)
	if s.fins and s.fin_part == "":
		_choice("Fin size", [["Small", 0.75], ["Normal", 1.0], ["Large", 1.3]], s.fin_size, func(v): return func(x): x.stages[_at].fin_size = v)
	if _at < d.stages.size() - 1:
		_choice("Lets go", [["at once", 0.0], ["0.5 s", 0.5], ["1 s", 1.0], ["2 s", 2.0]], s.wait, func(v): return func(x): x.stages[_at].wait = v, "after its push")
	if bench:
		_colors(s)
	_box.add_child(HSeparator.new())
	_choice("Nose", [["None", false], ["Nose cone", true]], d.nose_cone, func(v): return func(x): x.nose_cone = v)
	RocketPrints.front_rows(self, d)
	_choice("Clay in it", [["None", 0], ["15 g", 15], ["30 g", 30], ["50 g", 50], ["100 g", 100]], d.clay, func(v): return func(x): x.clay = v)
	_chutes(d)
	_board(d)
	if bench:
		Ui.label(_left, "This rocket", 19)
	else:
		_box.add_child(HSeparator.new())
	var where := _left if bench else _box
	_facts = Ui.wrapped(where, "", WIDE, 15, Ui.INK)
	_verdict = Ui.wrapped(where, "", WIDE)
	if bench:
		if rocket.has_bottles():
			Ui.label(_left, "Forecast for this pressure:", 14, Ui.DIM)
			Ui.slider(_left, 1.0, 20.0, 0.5, _bar, func(v):
				_bar = v
				_tell())
		_forecast = Ui.wrapped(_left, "", WIDE, 15, Ui.INK)
		_left.add_child(HSeparator.new())
	else:
		_forecast = null
		if not main.furniture.any(func(f): return f is RocketBench):
			Ui.wrapped(_box, "Other bottles, liquids, stages and motors: the Parts Bin has a rocket workbench.", WIDE, 13)
	Ui.button(_box, "Esc  Done", close)
	if bench:
		_designs()
	_tell()


func _stages(d: Dictionary) -> void:
	var row := _row("Stage")
	for i in d.stages.size():
		var where := "%d, bottom" % (i + 1) if i == 0 and d.stages.size() > 1 else str(i + 1)
		_toggle(row, where, i == _at, func():
			_at = i
			_fill())
	if bench and d.stages.size() < Rocketry.MOST_STAGES:
		Ui.button(row, "Add one on top", func():
			var kind := "bottle_05" if bank().has("bottle_05") else "bottle_2"
			_change(func(x):
				x.stages.append(Rocketry.new_stage(kind).merged({"color": x.stages.size() % Rocketry.COLORS.size()}, true)))
			_at = rocket.design.stages.size() - 1
			_fill(), "Takes a stage coupler")
	if bench and d.stages.size() > 1:
		Ui.button(row, "Remove", func(): _change(func(x): x.stages.remove_at(_at)))


func _bodies(s: Dictionary) -> void:
	for tubes in [false, true]:
		var kinds := Rocketry.BODIES.keys().filter(func(k): return Rocketry.BODIES[k].has("tube") == tubes)
		if tubes and s.body not in kinds and not kinds.any(func(k): return bank().has(k)):
			Ui.wrapped(_box, "Cardboard tubes take hobby motors. The rocket club decides who may buy them: see Rocket Club in the Browser.", WIDE, 13)
			continue
		var row := _row("Tube" if tubes else "Bottle")
		for k in kinds:
			_part(row, Rocketry.BODIES[k].short, k, s.body == k, func(): _change(func(x): _set_body(x, k)))


func _liquids(s: Dictionary) -> void:
	var b: Dictionary = Rocketry.BODIES[s.body]
	var row := _row("Liquid")
	for k in Rocketry.LIQUIDS:
		if bench or k == s.liquid or bank().has(k):
			_part(row, Rocketry.LIQUIDS[k].short, k, s.liquid == k, func(): _change(func(x):
				x.stages[_at].liquid = k
				x.stages[_at].fill = minf(x.stages[_at].fill, _most(k, b.volume))))
	_fill_text = Ui.label(_box, "", 15)
	Ui.slider(_box, 0.0, snappedf(b.volume * 0.9, 0.05), 0.05 if b.volume > 0.6 else 0.025, s.fill, func(v):
		s.fill = minf(v, _most(s.liquid, b.volume))
		rocket.restyle()
		_tell())
	_choice("Nozzle", Rocketry.NOZZLES.keys().map(func(k): return [Rocketry.NOZZLES[k].short, k, Rocketry.NOZZLES[k].about]), s.nozzle, func(v): return func(x): x.stages[_at].nozzle = v)
	_push = Ui.label(_box, "", 13, Ui.DIM)


## Litres of a liquid that are there, up to what fits.
func _most(kind: String, room: float) -> float:
	return room * 0.9 if bank().has(kind, ceili(room * 9.0)) else bank().count(kind) / 10.0


func _motors(s: Dictionary, top: bool) -> void:
	var row := _row("Motor")
	_toggle(row, "None", s.motor == "", func(): _change(func(x): x.stages[_at].motor = ""))
	for k in Rocketry.motors_for(s.body):
		_part(row, Rocketry.MOTORS[k].short, k, s.motor == k, func(): _change(func(x):
			x.stages[_at].motor = k
			if not x.stages[_at].delay in Rocketry.MOTORS[k].delays:
				x.stages[_at].delay = Rocketry.MOTORS[k].delays[1]))
	_hint = null
	if s.motor and top:
		_choice("Delay", Rocketry.MOTORS[s.motor].delays.map(func(t): return ["%d s" % t, t]), s.delay, func(v): return func(x): x.stages[_at].delay = v)
		_hint = Ui.wrapped(_box, "", WIDE, 13)
	elif s.motor:
		Ui.wrapped(_box, "Fitted without a delay: when it has burnt out it lights the stage above.", WIDE, 13)


func _colors(s: Dictionary) -> void:
	var row := _row("Color")
	for i in Rocketry.COLORS.size():
		var b := Ui.button(row, "", func(): _change(func(x): x.stages[_at].color = i))
		b.custom_minimum_size = Vector2(30, 26)
		for style in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(style, Ui.box(Rocketry.COLORS[i], 5, Ui.ACCENT if s.color == i else Ui.LINE, Vector2(4, 4)))


func _chutes(d: Dictionary) -> void:
	var row := _row("Parachute")
	_toggle(row, "None", d.chute == "", func(): _change(func(x): x.chute = ""))
	for k in Rocketry.CHUTES:
		if bank().has(k) or d.chute == k:
			_part(row, Rocketry.CHUTES[k].short, k, d.chute == k, func(): _change(func(x): x.chute = k))


func _board(d: Dictionary) -> void:
	if rocket.board:
		var loose := rocket.board.loose_count()
		var has_battery := rocket.board.parts.any(func(p): return p.kind in ["lipo", "batt9v"])
		Ui.wrapped(_box, "In the nose: your %s, %.0f g. %s%s" % ["circuit board" if rocket.board is CircuitBoard else "protoboard", rocket.payload() * 1000.0,
			"All soldered." if loose == 0 else "%d parts and wires aren't soldered and will shake loose." % loose,
			"" if has_battery else " It has no battery, so it is off."], WIDE, 14, Ui.DIM if loose == 0 and has_battery else Ui.ACCENT)
		Ui.button(_box, "Take the board out", func(): main.unload_board(rocket))
	elif not Rocketry.has_bay(d):
		Ui.wrapped(_box, "In the nose: nothing. It takes a nose cone, and a bottle or the 66 mm tube below it, to carry a board.", WIDE)
	else:
		Ui.wrapped(_box, "In the nose: nothing. Carry a protoboard here and press F on the rocket to put it in.", WIDE)
	var top: Dictionary = d.stages[-1]
	if d.chute and Rocketry.is_tube(top):
		Ui.wrapped(_box, "The motor's own charge opens the parachute after its delay.", WIDE)
	elif d.chute and not (rocket.board and rocket.board.parts.any(func(p): return p.kind == "servo")):
		Ui.wrapped(_box, "Nothing will open the parachute: that takes a servo on the board, turned past 120 degrees.", WIDE, 14, Ui.ACCENT)


# ---- the left side: whole designs

func _designs() -> void:
	Ui.label(_left, "Designs", 19)
	var row := HBoxContainer.new()
	_left.add_child(row)
	row.add_child(_name)
	Ui.button(row, "Save this one", save_design)
	if rocket.plan and Rocketry.describe(rocket.plan) != Rocketry.describe(rocket.design):
		_design("As launched last", "What flew the last time, all stages.", rocket.plan)
	for k in bank().designs:
		_design(k, "Yours.", RocketPrints.swap(Rocketry.read(bank().designs[k]), bank(), rocket.design), true)
	_left.add_child(HSeparator.new())
	for k in Rocketry.READY:
		_design(k, Rocketry.READY[k].about, Rocketry.ready_made(k))
	_left.add_child(HSeparator.new())
	Ui.button(_left, "Start another rocket", func(): main.another_rocket(bench))
	if main.rockets.size() > 1:
		Ui.button(_left, "Take this one apart", func(): main.scrap_rocket(rocket, bench))


func _design(name_: String, about: String, d: Dictionary, own := false) -> void:
	var open_ := _chosen == name_
	var b := _toggle(_left, name_, open_, func():
		_chosen = "" if _chosen == name_ else name_
		_fill())
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if not open_:
		return
	Ui.wrapped(_left, "%s\n%s" % [about, Rocketry.describe(d)], WIDE, 14)
	var out := missing(d)
	if out:
		Ui.wrapped(_left, "Missing: " + Goods.amounts(out) + ".", WIDE, 14, Ui.ACCENT)
	var row := HBoxContainer.new()
	_left.add_child(row)
	Ui.button(row, "Build it", func(): build(d)).disabled = not out.is_empty()
	if out:
		var closed := out.keys().filter(func(k): return Club.locked(bank(), k) != "")
		if out.keys().any(func(k): return Prints.is_print(k)):
			Ui.wrapped(_left, "What is printed has to come out of your printer.", WIDE, 13)
		elif closed:
			Ui.wrapped(_left, "%s: %s of the rocket club." % [Goods.title(closed[0]), Club.locked(bank(), closed[0]).to_lower()], WIDE, 13)
		else:
			Ui.button(row, "Put it in the basket", func():
				bank().want(out)
				main.toast("In your basket at the Parts Bin: %s in all. Order it at a laptop." % Bank.dollars(bank().basket_total())))
	if own:
		Ui.button(row, "Share", func():
			var at := bench
			close()
			Sharing.of(main).share_rocket(d, name_, func(): main.open_workshop(at)), "Saves it as a file, for somebody else who has the game")
		Ui.button(row, "Forget it", func():
			bank().designs.erase(name_)
			_fill())


## What a design needs that is neither in the drawers nor in the rocket already.
func missing(d: Dictionary) -> Dictionary:
	var need := Rocketry.parts_of(d)
	var had := Rocketry.parts_of(rocket.design)
	for k in had:
		if need.has(k):
			need[k] -= had[k]
	need.merge(Rocketry.liquids_of(d))
	return bank().short_of(need)


func build(d: Dictionary) -> void:
	var new := d.duplicate(true)
	new.pressure = 0.0
	if refit(new):
		_at = 0
		Sounds.play("click", rocket.global_position)
		bench.look_at_rocket(rocket.full_length())
	_fill()


func save_design() -> void:
	var name_ := _name.text.strip_edges()
	if name_ == "" or Rocketry.READY.has(name_):
		name_ = "Design %d" % (bank().designs.size() + 1)
	bank().designs[name_] = rocket.design.duplicate(true)
	for s in bank().designs[name_].stages:
		s.lost = []
	_name.text = ""
	_chosen = name_
	_fill()


# ---- small pieces

func _row(name_: String) -> HFlowContainer:
	var row := HBoxContainer.new()
	_box.add_child(row)
	var l := Ui.label(row, name_)
	l.custom_minimum_size.x = 78
	l.size_flags_vertical = SIZE_SHRINK_BEGIN
	var flow := HFlowContainer.new()
	flow.size_flags_horizontal = SIZE_EXPAND_FILL
	flow.add_theme_constant_override("h_separation", 5)
	flow.add_theme_constant_override("v_separation", 5)
	row.add_child(flow)
	return flow


func _toggle(row: Node, text: String, on: bool, action: Callable, tip := "") -> Button:
	var b := Ui.button(row, text, action, tip)
	b.toggle_mode = true
	b.button_pressed = on
	return b


## A button for something out of the drawers, with how much of it there is.
func _part(row: Node, text: String, kind: String, on: bool, action: Callable) -> void:
	var free := Rocketry.is_free(kind) or bank().free_parts
	var n := bank().count(kind)
	var b := _toggle(row, text if free else "%s (%s)" % [text, "%.1f l" % (n / 10.0) if Rocketry.LIQUIDS.has(kind) else str(n)], on, action, Goods.about(kind))
	b.disabled = not on and not bank().has(kind)
	if b.disabled:
		b.tooltip_text += "\nNot in your drawers. The Parts Bin sells it."


## Each option is a text, a value and perhaps a tip. `make` turns a value into a function that sets it
## in a design.
func _choice(name_: String, options: Array, now: Variant, make: Callable, after := "") -> void:
	var row := _row(name_)
	for o in options:
		_toggle(row, o[0], now == o[1], func(): _change(make.call(o[1])), o[2] if o.size() > 2 else "")
	if after:
		Ui.label(row, after, 13, Ui.DIM)


func _tell() -> void:
	var d := rocket.design
	var s: Dictionary = d.stages[_at]
	var c := rocket.check(_bar if bench else -1.0)
	if not Rocketry.is_tube(s):
		var b: Dictionary = Rocketry.BODIES[s.body]
		var text := "%s: %.2f l, %d %% full" % [Rocketry.LIQUIDS[s.liquid].short, s.fill, roundi(s.fill / b.volume * 100)]
		var own := Rocketry.fizz(s, 1e3)
		_fill_text.text = text + (", makes %.1f bar" % own if own > 0.0 else "")
		_fill_text.add_theme_color_override("font_color", Ui.BAD if own > b.bar else Ui.INK)
		var bar: float = own + (_bar if bench else d.pressure)
		_push.visible = bar > 0.05 and bar <= b.bar and c.pushes[_at] > 0.0
		_push.text = "Pushes for %.2f s at %.1f bar." % [c.pushes[_at], bar]
	var parts := []
	for i in c.all.size():
		parts.append("%.2f%s" % [c.all[i], "" if c.all.size() == 1 else " with all of it" if i == 0 else " for the top" if i == c.all.size() - 1 else " without the first"])
	_facts.text = "Weight %.0f g    Stability %s" % [c.mass * 1000.0, ", ".join(parts)]
	if c.stability >= 1.0:
		_verdict.text = "Stable: it will fly nose first."
		_verdict.add_theme_color_override("font_color", Ui.GOOD)
	elif c.stability > 0.2:
		_verdict.text = "Just stable. It may weave, and turn into the wind. Clay in the nose helps."
		_verdict.add_theme_color_override("font_color", Ui.ACCENT)
	else:
		_verdict.text = "Unstable: it will tumble. More or larger fins help, and so does clay in the nose."
		_verdict.add_theme_color_override("font_color", Ui.BAD)
	if _hint:
		_hint.text = "The top comes %.1f s after the motor has burnt out. " % c.coast + (
			"This opens at %.0f m/s." % c.eject if c.eject < 25.0 else "This opens at %.0f m/s, which is hard on the parachute." % c.eject if c.eject < 50.0 else "This opens at %.0f m/s: the parachute will tear!" % c.eject)
		_hint.add_theme_color_override("font_color", Ui.DIM if c.eject < 25.0 else Ui.BAD)
	if _forecast:
		var words := ""
		if rocket.has_bottles():
			words = "%.1f bar: " % _bar
			for i in d.stages.size():
				var p: Dictionary = Rocketry.BODIES[d.stages[i].body]
				if p.has("bar") and _bar + Rocketry.fizz(d.stages[i], 1e3) > p.bar:
					_forecast.text = "%.1f bar is too much: the %s bursts at %.1f." % [_bar, p.name, p.bar]
					return
		if c.height < 1.0:
			words += "it won't get off the ground. " + ("Load a motor." if Rocketry.is_tube(d.stages[0]) and d.stages[0].motor == "" else "")
		else:
			words += "about %.0f m high in still air, at most %.0f m/s and %.0f g. At the top after %.1f s, and down at %.0f m/s%s." % [
				c.height, c.speed, c.peak_g, c.time, c.landing, " on the parachute" if d.chute else ""]
			if c.exit < 9.0:
				words += " It leaves the guide at only %.0f m/s, so wind will turn it." % c.exit
			words += RocketPrints.warning(d, c.speed)
		_forecast.text = words
