class_name Printing
extends Addon
## 3D printing: the Shapes program on every computer, the printers, and what has come out of them.

var printers: Array[Printer3D] = []
var parts: Array[PrintedPart] = []
var panel := PrinterPanel.new()


func key() -> String:
	return "printing"


func apps() -> Array:
	return [["Shapes", AppShapes.new()]]


func start() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	panel.printing = self
	layer.add_child(panel)


func things() -> Array:
	return Array(printers, TYPE_NIL, "", null) + Array(parts, TYPE_NIL, "", null)


func unpack(goods: String) -> Carryable:
	return add_printer() if goods == Prints.PRINTER else null


func add_printer() -> Printer3D:
	var p := Printer3D.new()
	p.main = main
	p.said.connect(func(t): main.toast(t, 8.0))
	p.finished.connect(func(goods, at, yaw): add_part(goods).put_down(at, yaw))
	main.add_child(p)
	printers.append(p)
	return p


func add_part(goods: String) -> PrintedPart:
	var p := PrintedPart.new(goods)
	main.add_child(p)
	parts.append(p)
	return p


# ---- printed parts and the drawers

## Printed parts are counted even while everything else is free.
func stash(goods: String, n := 1) -> void:
	main.bank.stock[goods] = maxi(main.bank.count(goods) + n, 0)
	if main.bank.stock[goods] == 0:
		main.bank.stock.erase(goods)
	main.bank.changed.emit()


## All kinds in the drawers, the newest first.
func in_drawers() -> Array:
	var out: Array = main.bank.stock.keys().filter(func(g): return Prints.made.has(g) and main.bank.stock[g] > 0)
	out.reverse()
	return out


func put_away(p: PrintedPart) -> void:
	if p.boards():
		main.toast("Take the board out first.")
		return
	if main.player.held == p:
		main.player.held = null
	stash(p.goods)
	Sounds.play("tap", p.global_position, -12.0)
	main.toast("In your drawers: %s." % Goods.amounts({p.goods: 1}))
	parts.erase(p)
	p.queue_free()


func take_out(goods: String) -> void:
	stash(goods, -1)
	var p := add_part(goods)
	p.global_position = main.player.global_position + Vector3.UP
	main.player.pick_up(p)


## E with a board in hand at a printed box puts it in.
func grab(held: Carryable, at: Node3D) -> bool:
	if not (held is ProtoBoard and at is PrintedPart and at.hollow()):
		return false
	var no: String = at.no_room(held)
	if no:
		main.toast(no, 7.0)
		return true
	main.player.held = null
	at.take_in(held)
	Sounds.play("click", at.global_position, -10.0, 0.8)
	return true


func interact(held: Carryable, at: Node3D) -> bool:
	if held is PrintedPart:
		put_away(held)
		return true
	if held == null and at is PrintedPart:
		if at.boards():
			main.toast("Take the board out first.")
		else:
			put_away(at)
		return true
	return false


func prompt(held: Carryable, at: Node3D, text: String) -> String:
	if held is ProtoBoard and at is PrintedPart and at.hollow():
		return "E  put it into the %s" % at.title
	if held is PrintedPart:
		return "E  put down the %s      F  put it in your drawers" % held.title
	if held == null and at is PrintedPart:
		return "%s, %s g:   E  pick up      F  put it in your drawers" % [at.title, Ui.num(at.about.grams)]
	return text


# ---- standing at a printer

func open_panel(p: Printer3D) -> void:
	main._set_mode("printer")
	panel.open(p)


func close_panel() -> void:
	panel.close()
	main._set_mode("walk")


func _unhandled_input(e: InputEvent) -> void:
	if main.mode == "printer" and e is InputEventKey and e.pressed and e.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close_panel()


# ---- saving

func _used() -> Dictionary:
	var out := {}
	for g in main.bank.stock:
		out[g] = true
	for p in parts:
		out[p.goods] = true
	var vehicles := Vehicles.of(main)
	for f in vehicles.frames if vehicles else []:
		for p in f.pieces + f.whole.get("pieces", []):
			if Prints.is_print(p.kind):
				out[p.kind] = true
	var designs: Array = main.bank.designs.values() + main.spent.map(func(s): return {"stages": [s.stage]})
	for r in main.rockets + [main.rocket]:
		designs.append_array([r.design, r.plan])
	var on_rockets := {}
	for d in designs:
		if d.has("stages"):
			RocketPrints.count(d, on_rockets)
	return out.merged(on_rockets)


func to_save() -> Variant:
	var used := _used()
	var made := {}
	for g in Prints.made:
		if used.has(g):
			made[g] = Prints.made[g]
	return {"made": made, "printers": printers.map(func(p): return p.to_save().merged({"at": main._xf(p)})), "parts": parts.map(func(p): return {"goods": p.goods, "at": main._xf(p)})}


func from_save(d: Variant) -> void:
	Prints.made = d.get("made", {})
	for s in d.get("printers", []):
		var p := add_printer()
		p.global_transform = main._to_xf(s.at)
		p.from_save(s)
	for s in d.get("parts", []):
		if Prints.made.has(s.goods):
			add_part(s.goods).global_transform = main._to_xf(s.at)
	_sweep.call_deferred()


func _sweep() -> void:
	var meshes := {}
	for p in printers:
		if p.job:
			meshes[p.job.mesh] = true
	Prints.sweep(_used(), meshes)
	for g in main.bank.stock.keys():
		if Prints.is_print(g) and not Prints.made.has(g):
			main.bank.stock.erase(g)
