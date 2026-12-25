class_name PcbFace
extends Control
## One side of a finished circuit board, as the factory made it, drawn once into a texture.

const SCALE := 20.0  ## pixels per millimetre
const BIG := 48  ## the size at which letters are drawn, before they are shrunk
const TIN := Color(0.80, 0.80, 0.78)
const BARE := Color(0.62, 0.58, 0.40)  ## the board without paint, where a track was cut

static var _views := {}  ## of SubViewport, by what is on them

var pcb: Pcb
var cuts: Array  ## where the player cut a track, see CircuitBoard
var back := false


## The texture of a side. The back is seen from below, so left and right change places.
static func texture(design: Pcb, cuts_: Array, back_: bool) -> Texture2D:
	var key := "%s %s %s" % [Pcb.key(design.to_save()), hash(cuts_), back_]
	if not _views.has(key):
		var v := SubViewport.new()
		v.size = Vector2i((Vector2(design.w, design.h) * SCALE).round())
		v.disable_3d = true
		v.msaa_2d = Viewport.MSAA_4X
		v.render_target_update_mode = SubViewport.UPDATE_ONCE
		var f := PcbFace.new()
		f.pcb = design
		f.cuts = cuts_
		f.back = back_
		f.size = v.size
		v.add_child(f)
		Engine.get_main_loop().root.add_child.call_deferred(v)
		_views[key] = v
	return _views[key].get_texture()


func _draw() -> void:
	var paint: Color = Pcb.COLORS[pcb.color]
	var pale := paint.get_luminance() > 0.4
	var copper := paint.darkened(0.12) if pale else paint.lightened(0.10).lerp(Color(0.75, 0.55, 0.25), 0.10)
	var silk := Color(0.08, 0.08, 0.09) if pale else Color(0.90, 0.91, 0.88)
	var canvas := Transform2D(Vector2(-SCALE, 0), Vector2(0, SCALE), Vector2(size.x, 0)) if back else Transform2D(0.0, Vector2(SCALE, SCALE), 0.0, Vector2.ZERO)
	set_meta("canvas", canvas)
	draw_set_transform_matrix(canvas)
	draw_rect(Rect2(0, 0, pcb.w, pcb.h), paint)
	var side := 1 if back else 0
	copper_of(self, pcb, side, func(_net: String) -> Color: return copper, paint)
	for c in cuts:
		var t: Dictionary = pcb.tracks[c.track]
		if t.layer == side:
			var along := Vector2(t.x2 - t.x1, t.y2 - t.y1).normalized() * 0.3
			draw_line(Vector2(c.x, c.y) - along, Vector2(c.x, c.y) + along, BARE, t.w + 0.4)
	for v in pcb.vias:
		draw_circle(Vector2(v.x, v.y), Copper.VIA_UM / 2000.0, copper.lightened(0.1))
		draw_circle(Vector2(v.x, v.y), 0.2, Color(0.02, 0.02, 0.02))
	for p in pcb.pads():
		if back and p.hole <= 0.0:
			continue
		pad(self, p, TIN)
		if p.hole > 0.0:
			draw_circle(Vector2(p.x, p.y), p.hole / 2, Color(0.01, 0.01, 0.01))
	if not back:
		_silkscreen(silk)


## The ground fill and the tracks of one side, on any canvas that measures in millimetres.
static func copper_of(on: CanvasItem, design: Pcb, side: int, color: Callable, under: Color) -> void:
	var ground := design.ground()
	if side == 1 and design.fill and ground != "":
		var gap := Copper.FILL_GAP_UM / 1000.0
		on.draw_rect(Rect2(0, 0, design.w, design.h).grow(-0.3), color.call(ground))
		for t in design.tracks:
			if t.layer == 1 and t.net != ground:
				track(on, t, under, gap)
		for v in design.vias:
			if v.net != ground:
				on.draw_circle(Vector2(v.x, v.y), Copper.VIA_UM / 2000.0 + gap, under)
		for p in design.pads():
			if p.hole > 0.0 and p.net != ground:
				pad(on, p, under, gap)
	for t in design.tracks:
		if t.layer == side:
			track(on, t, color.call(t.net), 0.0)


static func track(on: CanvasItem, t: Dictionary, color: Color, more: float) -> void:
	var a := Vector2(t.x1, t.y1)
	var b := Vector2(t.x2, t.y2)
	on.draw_line(a, b, color, t.w + more * 2)
	for p in [a, b]:
		on.draw_circle(p, t.w / 2 + more, color)


static func pad(on: CanvasItem, p: Dictionary, color: Color, more := 0.0) -> void:
	if p.round:
		on.draw_circle(Vector2(p.x, p.y), p.w / 2 + more, color)
	else:
		on.draw_rect(Rect2(p.x - p.w / 2, p.y - p.h / 2, p.w, p.h).grow(more), color)


func _silkscreen(ink: Color) -> void:
	var s := silk(pcb)
	for r in s.boxes:
		draw_rect(r, ink, false, 0.15)
	for w in s.words:
		words(self, w[0], w[1], w[2], ink)


## Outlines, numbers and names, for the picture and for the factory: boxes, and words as [middle, text,
## height].
static func silk(pcb: Pcb) -> Dictionary:
	var out := {"boxes": [], "words": []}
	for i in pcb.parts.size():
		out.boxes.append(pcb.area_of(i).grow(-0.1))
		var d: Dictionary = pcb.parts[i]
		var r := pcb.area_of(i)
		var mine := pcb.pads().filter(func(p): return p.part == i)
		if d.kind in Pcb.OFF_BOARD or mine.size() == 2:
			for p in mine:  # which end is which matters here
				if p.pin in ["+", "-", "A", "K"] or mine.size() > 2:
					out.words.append([Vector2(p.x, p.y + 1.75), Parts.pin_label(p.pin), 1.0])
		# In the middle of the part, or above it where that is too small or has pads.
		var room := Rect2(r.get_center(), Vector2.ZERO).grow_individual(width(d.ref, 1.4) / 2, 0.9, width(d.ref, 1.4) / 2, 0.9)
		var inside := r.size.y > 5.0 and not mine.any(func(p): return Rect2(p.x - p.w / 2, p.y - p.h / 2, p.w, p.h).intersects(room))
		out.words.append([r.get_center() if inside else Vector2(r.get_center().x, r.position.y - 0.75), d.ref, 1.4 if inside else 1.0])
	var sign := "%s  v%d" % [pcb.name, maxi(pcb.version, 1)]
	var at := _room_for(pcb, Vector2(width(sign, 1.2), 1.2))
	if at.is_finite():
		out.words.append([at, sign, 1.2])
	return out


## The middle of a free spot of this size, the lower the better.
static func _room_for(pcb: Pcb, need: Vector2) -> Vector2:
	var taken := range(pcb.parts.size()).map(func(i): return pcb.area_of(i).grow_side(SIDE_TOP, 1.6 if pcb.area_of(i).size.y < 5.0 else 0.0))
	taken.append_array(pcb.pads().map(func(p): return Rect2(p.x - p.w / 2, p.y - p.h / 2, p.w, p.h)))
	var y := pcb.h - 0.6 - need.y
	while y > 0.5:
		for i in 9:
			var one := Rect2(lerpf(0.8, pcb.w - need.x - 0.8, [0.5, 0.375, 0.625, 0.25, 0.75, 0.125, 0.875, 0.0, 1.0][i]), y, need.x, need.y)
			if one.position.x > 0.5 and not taken.any(func(r): return r.intersects(one.grow(0.3))):
				return one.get_center()
		y -= 0.8
	return Vector2.INF


## How wide words of a height are.
static func width(text: String, high: float) -> float:
	return ThemeDB.fallback_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, BIG).x * high / (BIG * 0.72)


## Text that small needs a large font, shrunk. Writes around a point, `high` in the canvas' own measure. The canvas keeps its transform as "canvas".
static func words(on: CanvasItem, at: Vector2, text: String, high: float, color: Color) -> void:
	var font := ThemeDB.fallback_font
	var s := high / (BIG * 0.72)
	var wide := width(text, high) / s
	var was := on.get_meta("canvas", Transform2D.IDENTITY) as Transform2D
	on.draw_set_transform_matrix(was * Transform2D(0.0, Vector2(s, s), 0.0, at + Vector2(-wide * s / 2, high / 2)))
	on.draw_string(font, Vector2.ZERO, text, HORIZONTAL_ALIGNMENT_LEFT, -1, BIG, color)
	on.draw_set_transform_matrix(was)
