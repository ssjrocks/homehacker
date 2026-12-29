class_name PadPointer
extends CanvasLayer
## The pointer that the left stick moves where there is something to click. It sends the same events as a mouse, so
## everything that takes a mouse works with it. The right stick turns what can be turned and scrolls everything else, and
## the D-pad jumps to the next thing to click.

const HELP_FOR := 9.0  ## seconds that the line with the buttons stays
const FAST := 1150.0  ## units of the screen a second, with the stick pushed all the way
const SLOW := 0.42  ## of that over things that can be clicked
const CAREFUL := 0.62  ## and over a board or a drawing, where holes and corners are small
const TURN := 620.0  ## as many units of a mouse's way a second turn the view
## What the buttons do, for the first times that somebody is there.
const HELP := {
	"laptop": "{A}  click      D-pad  next button      Right stick  scroll or turn      {MENU}  keyboard      {LB}  undo      {B}  leave",
	"menu": "{A}  click      D-pad  next button      {B}  back to the garage",
	"view": "{A}  click      Right stick  look around, pressed: move      {RT} {LT}  closer, further      {RB}  turn it      {Y}  take it off      {LB}  undo      {B}  back",
	"": "{A}  click      D-pad  next button      Right stick  scroll      {MENU}  keyboard      {B}  back",
}

var pad: Gamepad
var at := Vector2(800, 450)
var there := false

var _look := Control.new()
var _help := Label.new()
var _helped := {}  ## how often, by mode
var _help_left := 0.0  ## seconds
var _mask := 0  ## buttons that are down
var _wheel := 0.0  ## of the next step
var _zoom := 0.0
var _by_keys := false  ## a list that dropped down was gone through with the D-pad
var _clicked := 0  ## pictures since a click that may have gone into a text


func _init() -> void:
	layer = 120
	add_child(_help)
	add_child(_look)
	_look.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_look.draw.connect(_arrow)
	_look.visible = false
	_help.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_help.theme = Ui.theme()
	_help.add_theme_font_size_override("font_size", 15)
	_help.add_theme_stylebox_override("normal", Ui.box(Color(0.03, 0.04, 0.05, 0.88), 6, Ui.LINE, Vector2(14, 7)))
	_help.visible = false


## An arrow like that of a mouse, a little larger, with its tip at the place it means.
func _arrow() -> void:
	var arrow := PackedVector2Array([Vector2(0, 0), Vector2(0, 25), Vector2(6, 19.5), Vector2(10.5, 29), Vector2(15, 27), Vector2(10.7, 17.8), Vector2(18.5, 17.5)])
	var shade := PackedVector2Array()
	for p in arrow:
		shade.append(p + Vector2(2, 3))
	_look.draw_colored_polygon(shade, Color(0, 0, 0, 0.35))
	_look.draw_colored_polygon(arrow, Ui.ACCENT if _mask else Color.WHITE)
	arrow.append(arrow[0])
	_look.draw_polyline(arrow, Color(0.03, 0.04, 0.05), 1.8, true)


func _process(delta: float) -> void:
	var now: bool = Gamepad.on and pad.where == "point"
	if now != there:
		there = now
		_look.visible = now
		_help_left = 0.0
		if now:
			at = _size() / 2
			_move(at)
			_explain()
	if Gamepad.on:
		if now and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
			Input.mouse_mode = Input.MOUSE_MODE_HIDDEN
	elif Input.mouse_mode == Input.MOUSE_MODE_HIDDEN:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	var left := _help_left
	_help_left -= delta
	if left > HELP_FOR and _help_left <= HELP_FOR and now:
		_help.position = _free_place(_help.get_minimum_size())
	_help.visible = now and _help_left > 0.0 and _help_left <= HELP_FOR and not pad.keys.open
	if not now:
		return
	var over := _over()
	var view := _view(over)
	var s := pad.stick(0, 1.8)
	if s != Vector2.ZERO:
		_by_keys = false
		_move((at + s * FAST * (SLOW if _clicks(over) or pad.keys.has(at) else CAREFUL if view else 1.0) * delta).clamp(Vector2.ZERO, _size() - Vector2.ONE))
	var r := pad.stick(1, 1.6)
	if r != Vector2.ZERO:
		if view and not pad.keys.has(at):
			_turn(view, r * TURN * delta, pad.held(JOY_BUTTON_RIGHT_STICK))
		else:
			_wheel += r.y * delta * 26.0
			while absf(_wheel) >= 1.0:
				wheel(_wheel < 0.0, 0.4)
				_wheel -= signf(_wheel)
	if not pad.keys.open:
		_zoom += (pad.trigger(true) - pad.trigger(false)) * delta * 11.0
		while absf(_zoom) >= 1.0:
			wheel(_zoom > 0.0)
			_zoom -= signf(_zoom)
	if _clicked:
		_clicked -= 1
		if _clicked == 0 and focus() and focus() == over and not pad.keys.open:
			pad.keys.show_up()
	_look.position = at


func _size() -> Vector2:
	return get_viewport().get_visible_rect().size


# ---- what is there

## The computer the player sits at, or nothing.
func _computer() -> Laptop:
	return pad.main._using if pad.main.mode == "laptop" else null


func _screen() -> Viewport:
	var l := _computer()
	return l._view if l else get_viewport()


func _over() -> Control:
	return _screen().gui_get_hovered_control()


## The text that has the focus and can be changed, or nothing.
func focus() -> Control:
	var c := _screen().gui_get_focus_owner()
	return c if (c is LineEdit or c is TextEdit) and c.editable else null


## How far down on the screen the player is typing.
func typing_at() -> float:
	var c := focus()
	if c == null:
		return 0.0
	var p := Vector2(c.get_caret_draw_pos()) if c is TextEdit else c.size
	return _on_screen(c.get_global_transform() * p).y


## A point of the computer's desktop, or of any other panel, as a point of the picture.
func _on_screen(p: Vector2) -> Vector2:
	var l := _computer()
	if l == null:
		return p
	var on := p / Vector2(Laptop.DESK)
	return l.cam.unproject_position(l._glass.to_global(Vector3((on.x - 0.5) * l._screen.x, (0.5 - on.y) * l._screen.y, 0)))


static func _clicks(c: Control) -> bool:
	return c is BaseButton and not c.disabled or c is LineEdit or c is Slider or c is ItemList or c is TabBar


## What the right stick can turn or move, or nothing.
static func _view(c: Control) -> Control:
	return c if c is BoardEditor or c is FrameEditor or c is GadgetPanel or c is ShapeView or c is SchematicView or c is LayoutView else null


## A list that dropped down.
func _menu() -> PopupMenu:
	for v in [_screen(), get_viewport()]:
		for w in v.get_embedded_subwindows():
			if w is PopupMenu and w.visible:
				return w
	return null


## Everything one could click now: {"box" on the screen, "control", "row" of a list}.
func _targets() -> Array:
	if pad.keys.has(at):
		return pad.keys.boxes().map(func(b): return {"box": b})
	var out := []
	var l := _computer()
	if l:
		_collect(l.desk, out, true)
	for layer_ in get_tree().root.find_children("*", "CanvasLayer", true, false):
		if layer_.visible and layer_.get_viewport() == get_viewport() and layer_ != self and layer_ != pad.keys:
			_collect(layer_, out, false)
	if pad.keys.open:
		out.append_array(pad.keys.boxes().map(func(b): return {"box": b}))
	return out


func _collect(n: Node, out: Array, on_desk: bool) -> void:
	if n is CanvasItem and not n.visible or n is Viewport:
		return
	if n is Control and n.mouse_filter != Control.MOUSE_FILTER_IGNORE:
		var add := func(box: Rect2, more: Dictionary):
			if on_desk:
				var a := _on_screen(box.position)
				box = Rect2(a, _on_screen(box.end) - a)
			more.box = box
			out.append(more)
		var all: Rect2 = n.get_global_rect()
		if n is ItemList:
			var down: float = n.get_v_scroll_bar().value
			for i in n.item_count:
				if n.is_item_selectable(i):
					var r: Rect2 = n.get_item_rect(i)
					add.call(Rect2(all.position + r.position - Vector2(0, down), r.size), {"control": n, "row": i})
			return
		if n is TabBar:
			for i in n.tab_count:
				var r: Rect2 = n.get_tab_rect(i)
				add.call(Rect2(all.position + r.position, r.size), {"control": n})
		elif _clicks(n) or n is TextEdit or n.gui_input.has_connections() and all.size.y < 300.0:
			add.call(all, {"control": n})
	for c in n.get_children(n is TabContainer or n is SpinBox):
		_collect(c, out, on_desk)


# ---- the D-pad

## Goes to the next thing to click in this direction. What is straight ahead comes before what is a little nearer.
func jump(way: Vector2) -> void:
	if _menu():
		_by_keys = true
		if way.y != 0.0:
			pad.keys.stroke(KEY_DOWN if way.y > 0.0 else KEY_UP)
		return
	if pad.keys.open and not pad.keys.has(at):  # who opened the keyboard wants to type
		go_to(pad.keys.box_of("g").get_center())
		return
	var side := Vector2(absf(way.y), absf(way.x))
	var best := {}
	var least := INF
	for t in _targets():
		var box: Rect2 = t.box
		var mid := box.get_center() - at
		if box.has_point(at) or mid.dot(way) < 4.0:
			continue
		var ahead := maxf(mid.dot(way) - (box.size * way).length() / 2, 0.0)
		var off := maxf(absf(mid.dot(side)) - (box.size * side).length() / 2, 0.0)
		var far := ahead + off * 2.4 + absf(mid.dot(side)) * 0.12
		if far < least:
			least = far
			best = t
	if best.is_empty():
		return
	var c: Control = best.get("control")
	if c and _bring_up(c, best.get("row", -1)):
		await get_tree().process_frame
		await get_tree().process_frame
		if not is_instance_valid(c):
			return
		var again := _targets().filter(func(t): return t.get("control") == c and t.get("row", -1) == best.get("row", -1))
		if again.is_empty():
			return
		best = again[0]
	var to: Vector2 = best.box.get_center()
	if way.x == 0.0 and best.box.size.x > 170.0:  # down a column of wide things, straight on
		to.x = clampf(at.x, best.box.position.x + 14, best.box.end.x - 14)
	go_to(to.clamp(Vector2.ZERO, _size() - Vector2.ONE))


## Scrolls until it can be seen. True when something moved.
func _bring_up(c: Control, row: int) -> bool:
	if row >= 0:
		var list := c as ItemList
		var bar := list.get_v_scroll_bar()
		var r := list.get_item_rect(row)
		var was := bar.value
		if r.position.y < bar.value:
			bar.value = r.position.y - 6.0
		elif r.end.y > bar.value + list.size.y:
			bar.value = r.end.y - list.size.y + 6.0
		return bar.value != was
	var moved := false
	var up := c.get_parent()
	while up is Control:
		if up is ScrollContainer:
			var was := Vector2(up.scroll_horizontal, up.scroll_vertical)
			up.ensure_control_visible(c)
			moved = moved or was != Vector2(up.scroll_horizontal, up.scroll_vertical)
		up = up.get_parent()
	return moved


func go_to(p: Vector2) -> void:
	_move(p)


# ---- events, as from a mouse

func _move(to: Vector2) -> void:
	var by := _window(to) - _window(at)
	at = to
	_motion(at, by, _mask)


func _motion(to: Vector2, by: Vector2, mask: int, shift := false) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = by
	e.screen_relative = by
	e.button_mask = mask
	e.shift_pressed = shift
	_send(e, to)


## Turns a view, or moves it: as if the mouse was dragged with the button that does it there.
func _turn(view: Control, by: Vector2, moves: bool) -> void:
	var mask := MOUSE_BUTTON_MASK_RIGHT
	var shift := false
	if moves or view is SchematicView or view is LayoutView:
		mask = MOUSE_BUTTON_MASK_MIDDLE
	elif view is BoardEditor:  # there the right button has something else to do while measuring
		mask = MOUSE_BUTTON_MASK_MIDDLE
		shift = true
	_motion(at + by, by, _mask)  # it only counts how far the mouse went with the button down: there and back
	_motion(at, _window(at) - _window(at + by), _mask | mask, shift)


func button(b: MouseButton, down: bool) -> void:
	if b == MOUSE_BUTTON_LEFT and _by_keys and _menu():
		if down:
			pad.keys.stroke(KEY_ENTER)
			_by_keys = false
		return
	var bit := 1 << (b - 1)
	if down == (_mask & bit != 0):
		return
	_mask = _mask | bit if down else _mask & ~bit
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = down
	e.button_mask = _mask
	_send(e, at)
	_look.queue_redraw()
	if b == MOUSE_BUTTON_LEFT and not down and not pad.keys.has(at):
		_clicked = 3


## One step of the mouse wheel, or a part of one.
func wheel(up: bool, factor := 1.0) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_WHEEL_UP if up else MOUSE_BUTTON_WHEEL_DOWN
		e.pressed = down
		e.factor = factor
		e.button_mask = _mask
		_send(e, at)


func _send(e: InputEventMouse, to: Vector2) -> void:
	e.device = Gamepad.MINE
	e.position = _window(to)
	e.global_position = e.position
	Input.parse_input_event(e)


## A point of the picture as a point of the window, which is what a mouse tells.
func _window(p: Vector2) -> Vector2:
	return get_viewport().get_final_transform() * p


# ---- help

## Says what the buttons do here, the first two times.
func _explain() -> void:
	var m: String = pad.main.mode
	_helped[m] = _helped.get(m, 0) + 1
	if _helped[m] > 2:
		return
	_help.text = PadWords._named(HELP.get("view" if m in ["bench", "frame", "scrap"] else m, HELP[""]))
	_help.reset_size()
	_help_left = HELP_FOR + 0.5  # until then the laptop has come near, and everything is in its place


## At the bottom of the screen, or as far above it as it takes to cover nothing that can be clicked, nor the line above a row of buttons.
func _free_place(much: Vector2) -> Vector2:
	var lowest := Vector2((_size().x - much.x) / 2, _size().y - much.y - 10)
	var r := Rect2(lowest, much)
	var boxes := _targets().map(func(t): return t.box).filter(func(b): return b.size.y < 70.0)  # a whole sketch may be under it
	for i in 12:
		var under := boxes.filter(func(b): return b.intersects(r))
		if under.is_empty():
			return r.position
		r.position.y = under.map(func(b): return b.position.y).min() - much.y - 38.0
	return lowest
