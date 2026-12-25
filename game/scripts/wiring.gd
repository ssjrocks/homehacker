class_name Wiring
## Looks at what a player has wired up, and says in plain words what is missing. For parts with two legs,
## which is all it takes for an LED and a first sensor.


## Everything joined to one leg of a part: [part, pin name] pairs, the leg itself among them.
static func net(b: ProtoBoard, d: Dictionary, pin: String) -> Array:
	return b.net_at(b.pins_of(d)[pin])


static func touches(at: Array, d: Dictionary, pin: String) -> bool:
	return at.any(func(n): return n[0].id == d.id and n[1] == pin)


static func at_ground(at: Array, chip: Dictionary) -> bool:
	return at.any(func(n): return n[0].id == chip.id and n[1].begins_with("GND"))


## The chip's pin that these are joined to, as it is printed on the board, or "".
static func chip_pin(at: Array, chip: Dictionary) -> String:
	for n in at:
		if n[0].id == chip.id:
			return Parts.pin_label(n[1])
	return ""


static func legs(d: Dictionary) -> Array:
	return Parts.INFO[d.kind].leads


static func of_kind(b: ProtoBoard, kind: String) -> Array:
	return b.parts.filter(func(d): return d.kind == kind)


## The way from a pin of the chip through a resistor and an LED to GND: {resistor, led, end, why, step}. `end` is
## the leg where it goes on, as [part, pin], and `step` what comes next: "resistor", "led", "wire" or "" when it is closed.
static func lamp(b: ProtoBoard, chip: Dictionary, pin: String) -> Dictionary:
	var from := net(b, chip, pin)
	var out := {"resistor": {}, "led": {}, "end": [chip, pin], "why": "", "step": "resistor"}
	var closed := _closed(b, chip, from)
	if closed:
		return out.merged({"resistor": closed[0], "led": closed[1], "step": ""}, true)
	# The resistor: one leg at the pin, the other in a column of its own.
	for r in of_kind(b, "resistor"):
		var ends := legs(r).map(func(l): return net(b, r, l))
		var on := ends.map(func(e): return touches(e, chip, pin))
		var other: Array = ends[1 if on[0] else 0]
		if on[0] and on[1]:
			out.why = "Both legs of the resistor are in the same column. The board joins them, so the current goes past the resistor. Drag one leg to an empty column, with 1 Select."
		elif not on[0] and not on[1]:
			if out.why == "":
				var where := chip_pin(ends[0], chip) if chip_pin(ends[0], chip) else chip_pin(ends[1], chip)
				out.why = "Your resistor doesn't touch pin %s%s. One leg belongs in the column right at the %s that is printed on the chip board. Drag it there with 1 Select." % [pin, ": it is at pin %s" % where if where else "", pin]
		elif chip_pin(other, chip):
			out.why = "The other leg of your resistor is at pin %s of the chip. It needs an empty column, further away." % chip_pin(other, chip)
		else:
			out.merge({"resistor": r, "end": [r, legs(r)[1 if on[0] else 0]], "why": "", "step": "led"}, true)
			break
	var leds := of_kind(b, "led")
	if out.step == "resistor":
		if leds.any(func(l): return touches(from, l, "A") or touches(from, l, "K")):
			out.why = "Your LED sits right at pin %s, without a resistor. Then too much current flows, and it burns out. Take it off for now: 6 Delete, then click it." % pin
		return out
	# The LED: long leg where the resistor ends.
	var at: Array = net(b, out.end[0], out.end[1])
	for l in leds:
		var a := touches(at, l, "A")
		var k := touches(at, l, "K")
		if a and k:
			out.why = "Both legs of the LED are in the same column, so no current goes through it. Drag the short one to the next column, with 1 Select."
		elif k:
			out.why = "The LED is the wrong way round: its short leg is at the resistor, and it only lets current in at the long one. Take it off with 6 Delete and put it in again, long leg first."
		elif a:
			out.merge({"led": l, "end": [l, "K"], "why": "", "step": "wire"}, true)
			break
		elif out.why == "":
			out.why = "Your LED doesn't touch the resistor yet. Its long leg belongs in the column where the resistor ends."
	if out.step == "led":
		return out
	# And back to GND.
	var back := net(b, out.led, "K")
	if chip_pin(back, chip):
		out.why = "The short leg of the LED is at pin %s now. The current's way back is GND, the pin next to 5V." % chip_pin(back, chip)
	elif b.wires:
		var strip := b.strip(b.pins_of(out.led)["K"])
		var starts := b.wires.any(func(w): return strip in [b.strip(Vector2i(w.c, w.y)), b.strip(Vector2i(w.c2, w.y2))])
		out.why = "Your wire starts right, at the short leg, but it doesn't end at GND. That is the pin next to 5V." if starts \
			else "Your wire isn't in the column of the LED's short leg yet."
	return out


## A resistor and an LED, in either order, between these and GND: [resistor, led], or nothing.
static func _closed(b: ProtoBoard, chip: Dictionary, from: Array) -> Array:
	for r in of_kind(b, "resistor"):
		for l in of_kind(b, "led"):
			for way in [0, 1]:
				var near: String = legs(r)[way]
				var far: String = legs(r)[1 - way]
				if touches(from, r, near) and not touches(from, r, far) and touches(net(b, r, far), l, "A") and at_ground(net(b, l, "K"), chip):
					return [r, l]
				if touches(from, l, "A") and touches(net(b, l, "K"), r, near) and at_ground(net(b, r, far), chip):
					return [r, l]
	return []


## A part of this kind between two pins of the chip, either way round: {part, why}. The part is empty when there is
## none. `but` is left out: it has another job.
static func between(b: ProtoBoard, chip: Dictionary, kind: String, p: String, q: String, but := {}) -> Dictionary:
	var out := {"part": {}, "why": ""}
	var name_: String = Parts.INFO[kind].name.to_lower()
	for d in of_kind(b, kind):
		if d.id == but.get("id", -1):
			continue
		var ends := legs(d).map(func(l): return net(b, d, l))
		var at := func(e: Array, pin: String) -> bool:
			return at_ground(e, chip) if pin == "GND" else touches(e, chip, pin)
		for way in [0, 1]:
			var one: bool = at.call(ends[way], p)
			var two: bool = at.call(ends[1 - way], q)
			if one and two:
				return {"part": d, "why": ""}
			if one or two:
				var now := chip_pin(ends[1 - way] if one else ends[way], chip)
				out.why = "One leg of the %s is right, at %s. The other one belongs at %s%s. Drag it there with 1 Select." % [name_, p if one else q, q if one else p,
					", and is at %s now" % now if now else ""]
		if out.why == "":
			out.why = "The %s doesn't touch %s or %s yet. The names are printed on the chip board, next to its pins." % [name_, p, q]
	return out


# ---- where to click

## Empty holes that are joined to this one by the board itself.
static func beside(b: ProtoBoard, h: Vector2i) -> Array:
	var used := b.taken()
	var out := []
	for y in Parts.ROWS:
		if not Parts.ROWS[y] in [0, 1, 12, 13] and b.has_hole(h.x, y) and b.strip(Vector2i(h.x, y)) == b.strip(h) and not used.has(Vector2i(h.x, y)):
			out.append(Vector2i(h.x, y))
	return out


## The hole to suggest next to a pin: in this row if it is free, or else the one that is furthest from the chip.
static func by_pin(b: ProtoBoard, d: Dictionary, pin: String, row := -1) -> Vector2i:
	var all := beside(b, b.pins_of(d)[pin])
	for h in all:
		if h.y == row:
			return h
	return Vector2i(-1, -1) if all.is_empty() else all[0] if all[0].y < 9 else all[-1]


## A hole in an empty column, about `far` columns from this one and in the same row.
static func empty_near(b: ProtoBoard, from: Vector2i, far: int, least := 1, most := 8) -> Vector2i:
	var used := b.taken()
	var covered := b.parts.filter(func(d): return Parts.INFO[d.kind].get("wide", false)).map(func(d): return b.footprint(d))
	var best := Vector2i(-1, -1)
	for c in range(from.x - most, from.x + most + 1):
		var h := Vector2i(c, from.y)
		if absi(c - from.x) < least or not b.has_hole(c, from.y) or covered.any(func(f): return f.has_point(Vector2(c, f.get_center().y))):
			continue
		if used.keys().any(func(o): return b.strip(o) == b.strip(h)):
			continue
		if best.x < 0 or absi(c - from.x - far) < absi(best.x - from.x - far):
			best = h
	return best
