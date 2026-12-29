class_name Airfield
extends Addon
## The strip of land beyond the gravel track. The farmer lets it for good, mows and rolls a runway into it, and the flying
## club's contest is on there: whoever comes down close to the line across its middle, and gently, gets points and a medal.
## Every landing of a plane or a drone of the player's own counts, whoever flies it: the player, or a sketch.

const RENT := 180.0
const UP := 6.0  ## seconds in the air and metres of height that make a flight
const HIGH := 4.0
const NEAR := 15.0  ## metres around the strip where the club looks
const MEDALS := [["Gold", 85.0], ["Silver", 65.0], ["Bronze", 40.0]]
const PRIZE := {"plane": {"Gold": 100.0, "Silver": 50.0, "Bronze": 25.0}, "drone": {"Gold": 60.0, "Silver": 30.0, "Bronze": 15.0}}
const FAR := {"plane": 3.0, "drone": 30.0}  ## points that a metre costs
const HARD := 25.0  ## points for each metre a second that it sinks faster than this:
const SOFT := 0.6

signal judged(landing: Dictionary)

var strip: Airstrip
var rented := false
var paid := {"plane": 0.0, "drone": 0.0}  ## prize money so far: a better medal pays what is still missing
var best := {"plane": 0.0, "drone": 0.0}
var landings: Array = []  ## the last ones, newest first, of {what, points, off, sink, note}
var _board: Usable
var _flights := {}  ## by Frame: {air, top, sink, touch, rest, up, hung}


func key() -> String:
	return "airfield"


func start() -> void:
	strip = Airstrip.new(main.world._blades)
	main.world.add_child(strip)
	strip.mown.connect(func():
		main.toast("The runway is mown. Bert: \"The line is in the middle. Come down on it! And the club has a socket for you, on the post of its roof.\"", 9.0)
		_write())
	_board = Usable.make(strip, "Board", "", Vector3(2.1, 2.1, 0.12), Airstrip.BOARD_AT, _press)
	_write()


func to_save() -> Variant:
	return {"rented": rented, "paid": paid, "best": best, "landings": landings} if rented else null


func from_save(d: Variant) -> void:
	if not d is Dictionary or not d.get("rented", false):
		return
	rented = true
	for what in paid:
		paid[what] = float(d.get("paid", {}).get(what, 0.0))
		best[what] = float(d.get("best", {}).get(what, 0.0))
	landings = d.get("landings", [])
	strip.done = Airstrip.LANES
	_write()


func _press() -> void:
	if rented:
		main.toast("Land a plane near the white line, or a drone in the ring, after %d seconds in the air. The point where it first touches the ground counts, and how gently. 40 points are bronze, 65 silver, 85 gold." % UP, 12.0)
	elif not main.bank.spend(RENT, "Bert: a strip of his field"):
		main.toast("The strip costs %s, and you have %s." % [Bank.dollars(RENT), Bank.dollars(main.bank.money)])
	else:
		rented = true
		strip.mow()
		Sounds.play("click", _board.global_position)
		main.toast("Bert: \"It's yours! Give me a minute, I'll mow you a runway.\"", 7.0)
		_write()


func _write() -> void:
	_board.hint = "how the landing contest works" if rented else "rent the strip for %s" % Bank.dollars(RENT)
	if not rented:
		strip.write("STRIP TO LET", ["for planes and drones", "", "110 m long, 10 m wide,", "mown and rolled", "", "%s, once and for good" % Bank.dollars(RENT), "Bert, on the red tractor"])
		return
	var rows := ["Best:  plane %s   drone %s" % [_score(best.plane), _score(best.drone)], ""]
	for l in landings:
		rows.append("%s   %s   %.1f m off   %.1f m/s" % [_score(l.points), l.what, l.off, l.sink] if l.note == "" else "%s   %s   %s" % [_score(l.points), l.what, l.note])
	if landings.is_empty():
		rows.append_array(["Come down on the line,", "or with a drone in the ring.", "The first touch counts."])
	strip.write("LANDING CONTEST", rows)


static func _score(v: float) -> String:
	return "%d" % roundi(v) if v > 0.0 else "-"


## Plane, drone, or nothing for the club to look at.
static func what(f: Frame) -> String:
	var out := ""
	for p in f.pieces:
		if Framing.of(p).has("prop") and absf(p.at.basis.y.y) > 0.7:
			return "drone"
		if p.kind == "wing":
			out = "plane"
	return out


func _physics_process(delta: float) -> void:
	if not Airstrip.ready_:
		return
	for f: Frame in Vehicles.of(main).frames:
		if f.held or f.editing or f.pieces.is_empty() or f.club != "":
			_flights.erase(f)
			continue
		var low := f.global_position.y - f.stand
		if not _flights.has(f):
			if low < 0.5 or f.whole or what(f) == "":
				continue
			_flights[f] = {"air": 0.0, "top": 0.0, "sink": 0.0, "touch": {}, "rest": 0.0, "up": 0.0, "hung": 0.0}
		_watch(f, _flights[f], low, delta)
	for f in _flights.keys():
		if not is_instance_valid(f) or not f in Vehicles.of(main).frames:
			_flights.erase(f)


func _watch(f: Frame, t: Dictionary, low: float, delta: float) -> void:
	var v: Vector3 = f.sim.velocity()
	# On its nose or its back it lies higher than on its wheels. But a drone can stand still in the air, too.
	t.hung = t.hung + delta if low < 0.35 and v.length() < 0.05 else 0.0
	var flies: bool = low > 0.06 and f.whole.is_empty() and t.hung < 1.5
	if t.touch.is_empty():
		if flies:
			t.air += delta
			t.top = maxf(t.top, low)
			t.sink = maxf(-v.y, 0.0)
			return
		if t.air < UP or t.top < HIGH:
			_flights.erase(f)  # only a hop
			return
		var to := f.global_position - strip.global_position
		if absf(to.x) > Airstrip.LONG / 2 + NEAR or absf(to.z) > Airstrip.WIDE / 2 + NEAR:
			_flights.erase(f)
			return
		t.touch = {"at": f.global_position, "sink": t.sink}
	# It may hop on, but whoever flies off again has only touched the runway.
	t.up = t.up + delta if low > 1.0 else 0.0
	if t.up > 1.0:
		t.touch = {}
		return
	t.rest = t.rest + delta if v.length() < 0.15 else 0.0
	if t.rest > 0.6 or not f.whole.is_empty():
		_flights.erase(f)
		_judge(f, t.touch)


func _judge(f: Frame, touch: Dictionary) -> void:
	var kind := what(f)
	if kind == "":  # its wing lies somewhere else
		kind = "plane"
	var to: Vector3 = touch.at - strip.global_position
	var off := absf(to.x) if kind == "plane" else Vector2(to.x, to.z).length()
	var note := ""
	if not f.whole.is_empty():
		note = "broken"
	elif not Airstrip.holds(touch.at):
		note = "beside the runway"
	elif f.global_basis.y.y < 0.5:
		note = "not on its wheels" if kind == "plane" else "upside down"
	var points := 0.0 if note else clampf(100.0 - off * FAR[kind] - maxf(touch.sink - SOFT, 0.0) * HARD, 0.0, 100.0)
	var it := {"what": kind, "points": points, "off": off, "sink": touch.sink, "note": note}
	landings.push_front(it)
	landings.resize(mini(landings.size(), 5))
	var text := "%.1f m from the %s, and it sank at %.1f m/s: %d points." % [off, "line" if kind == "plane" else "middle", touch.sink, roundi(points)] if note == "" else "The club looks away: %s. No points." % note
	if points > best[kind]:
		best[kind] = points
	for m in MEDALS:
		if points < m[1]:
			continue
		var more: float = PRIZE[kind][m[0]] - paid[kind]
		if more > 0.0:
			paid[kind] += more
			main.bank.earn(more, "Flying club: %s for landing a %s" % [m[0].to_lower(), kind])
			Sounds.tell("coin")
			text += " %s! The flying club pays you %s." % [m[0], Bank.dollars(more)]
		break
	main.toast(text, 9.0)
	_write()
	judged.emit(it)
