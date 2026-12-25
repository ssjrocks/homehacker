class_name Gerber
## A design as the files that a real circuit board factory takes: a drawing of every layer in Gerber
## format, the holes in Excellon format, and a list of the parts. Factories count upwards from the
## bottom edge, in millionths of a millimetre.

const PAINT := 0.05  ## how much further than the pad the opening in the paint reaches
const VIA_HOLE := 0.4
const INK := 0.15  ## the thinnest line of white paint that prints well
const BOLD := 0.05  ## letters get this much added to their lines

var _h: float
var _shapes := {}  ## what the pen can look like, by number
var _pen := -1
var _body := PackedStringArray()


func _init(height: float) -> void:
	_h = height


## Every file by its name.
static func files(c: Pcb) -> Dictionary:
	var base := c.name.validate_filename().replace(" ", "_")
	var out := {
		base + "-F_Cu.gtl": copper(c, 0)._text("Copper,L1,Top"),
		base + "-B_Cu.gbl": copper(c, 1)._text("Copper,L2,Bot"),
		base + "-F_Mask.gts": _openings(c, false)._text("Soldermask,Top", false),
		base + "-B_Mask.gbs": _openings(c, true)._text("Soldermask,Bot", false),
		base + "-F_Silkscreen.gto": _letters(c)._text("Legend,Top"),
		base + "-Edge_Cuts.gm1": _outline(c)._text("Profile,NP"),
		base + ".drl": holes(c),
		base + "-parts.csv": parts_list(c),
	}
	if c.has_small():
		out[base + "-F_Paste.gtp"] = _paste(c)._text("Paste,Top")
	return out


## Packs them into one file in the downloads, as factories want it. Returns its path, or nothing.
static func save(c: Pcb) -> String:
	var path := Paths.downloads().path_join(c.name.validate_filename().replace(" ", "_") + "-gerber.zip")
	var zip := ZIPPacker.new()
	if zip.open(path) != OK:
		return ""
	var all := files(c)
	for f in all:
		zip.start_file(f)
		zip.write_file(all[f].to_utf8_buffer())
		zip.close_file()
	return path if zip.close() == OK else ""


# ---- the layers

static func copper(c: Pcb, side: int) -> Gerber:
	var g := Gerber.new(c.h)
	var ground := c.ground()
	if side == 1 and c.fill and ground != "":
		var gap := Copper.FILL_GAP_UM / 1000.0
		var r := Rect2(0, 0, c.w, c.h).grow(-0.3)
		g._area([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)])
		g._ink(false)
		for t in c.tracks:
			if t.layer == 1 and t.net != ground:
				g._line(Vector2(t.x1, t.y1), Vector2(t.x2, t.y2), t.w + 2 * gap)
		for v in c.vias:
			if v.net != ground:
				g._dot(Vector2(v.x, v.y), Copper.VIA_UM / 1000.0 + 2 * gap)
		for p in c.pads():
			if p.hole > 0.0 and p.net != ground:
				g._pad(p, gap)
		g._ink(true)
	for t in c.tracks:
		if t.layer == side:
			g._line(Vector2(t.x1, t.y1), Vector2(t.x2, t.y2), t.w)
	for v in c.vias:
		g._dot(Vector2(v.x, v.y), Copper.VIA_UM / 1000.0)
	for p in c.pads():
		if side == 0 or p.hole > 0.0:
			g._pad(p)
	return g


## Where the paint leaves the copper bare: on the pads. It covers the vias.
static func _openings(c: Pcb, back: bool) -> Gerber:
	var g := Gerber.new(c.h)
	for p in c.pads():
		if not back or p.hole > 0.0:
			g._pad(p, PAINT)
	return g


static func _paste(c: Pcb) -> Gerber:
	var g := Gerber.new(c.h)
	for p in c.pads():
		if p.hole <= 0.0:
			g._pad(p)
	return g


static func _outline(c: Pcb) -> Gerber:
	var g := Gerber.new(c.h)
	var at := [Vector2.ZERO, Vector2(c.w, 0), Vector2(c.w, c.h), Vector2(0, c.h)]
	for i in 4:
		g._line(at[i], at[(i + 1) % 4], 0.05)
	return g


static func _letters(c: Pcb) -> Gerber:
	var g := Gerber.new(c.h)
	var silk := PcbFace.silk(c)
	for r in silk.boxes:
		var at := [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]
		for i in 4:
			g._line(at[i], at[(i + 1) % 4], INK)
	for w in silk.words:
		g._word(w[0], w[1], w[2])
	return g


static func holes(c: Pcb) -> String:
	var by := {}  # places by how wide
	for v in c.vias:
		by.get_or_add(VIA_HOLE, []).append(Vector2(v.x, v.y))
	for p in c.pads():
		if p.hole > 0.0:
			by.get_or_add(p.hole, []).append(Vector2(p.x, p.y))
	var sizes := by.keys()
	sizes.sort()
	var out := "M48\n; Homehacker\nFMAT,2\nMETRIC\n"
	for i in sizes.size():
		out += "T%dC%.3f\n" % [i + 1, sizes[i]]
	out += "%\nG90\nG05\n"
	for i in sizes.size():
		out += "T%d\n" % (i + 1)
		for at in by[sizes[i]]:
			out += "X%.3fY%.3f\n" % [at.x, c.h - at.y]
	return out + "M30\n"


## What goes on the board, the same parts on one line.
static func parts_list(c: Pcb) -> String:
	var by := {}
	for d in c.parts:
		by.get_or_add(Pcb.what_is(d), []).append(d.ref)
	var out := "Number on the board,Part,Quantity\n"
	for k in by:
		out += "\"%s\",\"%s\",%d\n" % [" ".join(by[k]), k, by[k].size()]
	return out


# ---- drawing

func _text(what: String, positive := true) -> String:
	var out := "%TF.GenerationSoftware,Homehacker,Homehacker," + str(ProjectSettings.get_setting("application/config/version")) + "*%\n"
	out += "%TF.SameCoordinates,Original*%\n%TF.FileFunction," + what + "*%\n%TF.FilePolarity," + ("Positive" if positive else "Negative") + "*%\n"
	out += "%FSLAX46Y46*%\n%MOMM*%\n%LPD*%\nG01*\n"
	for s in _shapes:
		out += "%%ADD%d%s*%%\n" % [_shapes[s], s]
	return out + "\n".join(_body) + "\nM02*\n"


func _at(p: Vector2) -> String:
	return "X%dY%d" % [roundi(p.x * 1e6), roundi((_h - p.y) * 1e6)]


func _take(shape: String) -> void:
	if not _shapes.has(shape):
		_shapes[shape] = 10 + _shapes.size()
	if _pen != _shapes[shape]:
		_pen = _shapes[shape]
		_body.append("D%d*" % _pen)


## Whether what comes next is drawn or taken away.
func _ink(on: bool) -> void:
	_body.append("%LPD*%" if on else "%LPC*%")


func _dot(at: Vector2, wide: float) -> void:
	_take("C,%.6f" % wide)
	_body.append(_at(at) + "D03*")


func _line(a: Vector2, b: Vector2, wide: float) -> void:
	_take("C,%.6f" % wide)
	_body.append(_at(a) + "D02*")
	_body.append(_at(b) + "D01*")


func _pad(p: Dictionary, more := 0.0) -> void:
	if p.round:
		_dot(Vector2(p.x, p.y), p.w + 2 * more)
		return
	_take("R,%.6fX%.6f" % [p.w + 2 * more, p.h + 2 * more])
	_body.append(_at(Vector2(p.x, p.y)) + "D03*")


func _area(points: Array) -> void:
	_body.append("G36*")
	for i in points.size() + 1:
		_body.append(_at(points[i % points.size()]) + ("D02*" if i == 0 else "D01*"))
	_body.append("G37*")


## Letters are areas with their outline, as the game's own font has them.
func _word(at: Vector2, text: String, high: float) -> void:
	var font := ThemeDB.fallback_font
	var ts := TextServerManager.get_primary_interface()
	var s := high / (PcbFace.BIG * 0.72)
	var x := at.x - PcbFace.width(text, high) / 2
	for i in text.length():
		var code := text.unicode_at(i)
		var loops := []
		for rid in font.get_rids():
			if ts.font_has_char(rid, code):
				loops = _loops(ts.font_get_glyph_contours(rid, PcbFace.BIG, ts.font_get_glyph_index(rid, PcbFace.BIG, code, 0)))
				break
		loops = loops.map(func(l): return l.map(func(p): return Vector2(x, at.y + high / 2) + p * s))
		var turns := loops.map(_turn)
		var outer: float = turns.reduce(func(a, v): return v if absf(v) > absf(a) else a, 0.0)
		for inside in [false, true]:
			for k in loops.size():
				if (turns[k] * outer < 0.0) == inside and absf(turns[k]) > 1e-6:
					_ink(not inside)
					_area(loops[k])
		_ink(true)
		for l in loops:
			for k in l.size():
				_line(l[k], l[(k + 1) % l.size()], BOLD)
		x += font.get_char_size(code, PcbFace.BIG).x * s


## Twice the area inside a line that closes, with the sign of the way it goes round.
static func _turn(loop: Array) -> float:
	var sum := 0.0
	for i in loop.size():
		sum += loop[i].cross(loop[(i + 1) % loop.size()])
	return sum


## The outlines of a letter as points. Fonts give curves, by a point that pulls them.
static func _loops(glyph: Dictionary) -> Array:
	var out := []
	var from := 0
	for last in glyph.get("contours", []):
		var p: Array = Array(glyph.points.slice(from, last + 1))
		from = last + 1
		# Between two points that pull there is one on the line, halfway.
		var all := []
		for i in p.size():
			var next: Vector3 = p[(i + 1) % p.size()]
			all.append(p[i])
			if p[i].z == TextServer.CONTOUR_CURVE_TAG_OFF_CONIC and next.z == TextServer.CONTOUR_CURVE_TAG_OFF_CONIC:
				var mid: Vector3 = (p[i] + next) / 2
				all.append(Vector3(mid.x, mid.y, TextServer.CONTOUR_CURVE_TAG_ON))
		var loop := []
		for i in all.size():
			var at := Vector2(all[i].x, all[i].y)
			if all[i].z == TextServer.CONTOUR_CURVE_TAG_ON:
				loop.append(at)
				continue
			var a: Vector3 = all[i - 1]
			var b: Vector3 = all[(i + 1) % all.size()]
			for t in [0.25, 0.5, 0.75]:
				loop.append(Vector2(a.x, a.y).lerp(at, t).lerp(at.lerp(Vector2(b.x, b.y), t), t))
		if loop.size() > 2:
			out.append(loop)
	return out
