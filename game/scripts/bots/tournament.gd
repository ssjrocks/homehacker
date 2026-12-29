class_name Tournament
extends Addon
## Tournament day at the robot ring. The club says so some time ahead, whoever pays the fee is in, and four robots of a
## class fight, everybody against everybody. In the breaks the player repairs and charges, while the others fight each
## other: in the ring if somebody stands there to see it, and otherwise only on paper. The two best get money and a cup.

signal changed  ## something that the boards show

const FIRST := 900.0  ## seconds of play before the first one in a garage
const QUIET := 1500.0  ## between two of them
const LIST_OPEN := 600.0  ## that one can enter for
const SOON := 45.0  ## until it starts once the player is in
const BREAK := 240.0  ## to repair and to charge, before each fight of the player
const NEAR := 14.0  ## metres from which somebody still watches
const HERE := 5.0  ## and for a robot to be at the ring
const CLASSES := [
	{"name": "Ant", "fee": 10.0, "pays": [60.0, 25.0]}, {"name": "Beetle", "fee": 20.0, "pays": [130.0, 50.0]}, {"name": "Mantis", "fee": 30.0, "pays": [240.0, 90.0]},
	{"name": "Sketches", "fee": 15.0, "pays": [110.0, 40.0]},  # for robots that nobody drives
]
const ME := ""  ## the player's name in the list
const ROUNDS := [[[0, 1], [2, 3]], [[0, 2], [1, 3]], [[0, 3], [1, 2]]]  ## the player is number 0

var arena: Arena
var phase := "quiet"  ## then "open" for entries, then "on"
var left := FIRST  ## seconds until that changes, or until the break is over
var number := 1  ## how many there have been, with this one
var fields: Array = []  ## for each class, who has come
var which := 0  ## the class that the player is in
var uid := 0  ## of the player's robot, 0 when they aren't in
var robot := ""  ## its name
var names: Array = []  ## the four of the player's class
var fights: Array = []  ## {a, b: numbers in names, round, won: a or b, -1 for nobody or -2 for not yet, points: of a and b, why}
var round_ := 0
var winners: Array = ["", "", "", ""]  ## of the last one, in each class
var trophies: Array[Trophy] = []

var _now := {}  ## the one of `fights` that is in the ring
var _board: TournamentBoard


func key() -> String:
	return "tournament"


func start() -> void:
	arena = main.addons.filter(func(a): return a is Arena)[0]
	arena.tournament = self
	_board = TournamentBoard.new()
	_board.day = self
	arena.ring.add_child(_board)


func things() -> Array:
	return trophies


func interact(held: Carryable, at: Node3D) -> bool:
	if held is Trophy and not at is Usable:
		held.use(main)
		return true
	return false


func prompt(held: Carryable, at: Node3D, text: String) -> String:
	return text + "      F  read it" if held is Trophy and not at is Usable else text


func add_trophy(about: Dictionary) -> Trophy:
	var t := Trophy.new(about)
	main.add_child(t)
	trophies.append(t)
	return t


func _process(delta: float) -> void:
	if phase == "on":
		_day(delta)
		return
	var was := left
	left -= delta
	if phase == "open" and left < 120.0 and was >= 120.0 and uid == 0:
		_tell("The tournament of the robot club starts in two minutes. The list at the ring is still open.")
	if left <= 0.0:
		if phase == "quiet":
			_open()
		else:
			_begin()


## Only for those who have to do with robots.
func _tell(text: String) -> void:
	if arena.won or arena.lost or uid or arena.vehicles().own().any(func(f): return f.pieces.any(func(p): return p.kind == "botmotor")):
		main.toast(text, 9.0)


static func time(seconds: float) -> String:
	var s := maxi(ceili(seconds), 0)
	return "%d:%02d" % [s / 60, s % 60]


## What the referee gave somebody, more or less than the others.
static func more(points: float) -> String:
	return "0" if roundi(points) == 0 else "%+d" % roundi(points)


# ---- before it

func _open() -> void:
	phase = "open"
	left = LIST_OPEN
	uid = 0
	names = []
	fights = []
	fields = []
	for i in CLASSES.size():
		var all := Rivals.in_class(i, true) if i < BotPlans.CLASSES.size() else Rivals.alone(false)  # two that load their sketches first would hold everything up
		all.shuffle()
		all = all.slice(0, 3)
		all.sort_custom(func(a, b): return strength(a) < strength(b))  # the hardest one comes last
		fields.append(all)
	_tell("Tournament day at the robot ring: it starts in ten minutes. Bring your robot and enter it at the board.")
	changed.emit()


## The player's robot: the one that is in, or before that the one in the ring, or any that stands beside it.
func mine() -> Frame:
	if uid == 0 and arena.entered():
		return arena.entered()
	for f in arena.vehicles().own():
		if f.loose() and f.torn_from == 0 and f.board and (f.uid == uid or uid == 0) and f.global_position.distance_to(arena.ring.global_position) < HERE:
			return f
	return null


## Why the player can't enter this robot, or "".
func why_not_enter(f: Frame) -> String:
	if phase != "open":
		return "The list isn't open."
	if uid:
		return "You are in."
	if f == null:
		return "Bring your robot to the ring first."
	if BotPlans.class_of(f.all_mass()).is_empty():
		return "%d g is too much for every class." % roundi(f.all_mass() * 1000)
	if not Arena.can_be_driven(f):
		return "It has no receiver and no chip: nobody could drive it."
	if main.bank.money < CLASSES[class_of(f)].fee:
		return "You haven't got the money for it."
	return ""


static func class_of(f: Frame) -> int:
	if Arena.alone(f) and f.all_mass() <= Arena.ALONE + 0.0005:
		return CLASSES.size() - 1
	return BotPlans.CLASSES.find(BotPlans.class_of(f.all_mass()))


func enter() -> void:
	var f := mine()
	if why_not_enter(f):
		return
	which = class_of(f)
	uid = f.uid
	robot = f.title
	main.bank.spend(CLASSES[which].fee, "Robot club, entry fee")
	Sounds.tell("coin")
	left = minf(left, SOON)
	changed.emit()


func _begin() -> void:
	round_ = 0
	if uid == 0:
		for i in CLASSES.size():
			winners[i] = _best(fields[i])
		_tell("The tournament is over. The cups went to %s." % ", ".join(winners))
		_end()
		return
	phase = "on"
	left = BREAK
	names = [ME] + fields[which]
	for r in ROUNDS.size():
		for p in ROUNDS[r]:
			fights.append({"a": p[0], "b": p[1], "round": r, "won": -2, "points": [0.0, 0.0], "why": ""})
	Sounds.play("bell", arena.ring.global_position + Vector3(0, 1.5, 0), -4.0, 0.7, 80.0)
	main.toast("The tournament has begun. Your first fight is against %s, within four minutes: F at the board starts it." % names[1], 10.0)
	changed.emit()


# ---- the day

func called(i: int) -> String:
	return robot if names[i] == ME else names[i]


## The fight of this round with the player, or the one without, or {}.
func next(with_me: bool) -> Dictionary:
	for f in fights:
		if f.round == round_ and f.won == -2 and (f.a == 0) == with_me:
			return f
	return {}


func watched() -> bool:
	return Game.walker.is_finite() and Game.walker.distance_to(arena.ring.global_position) < NEAR


func _day(delta: float) -> void:
	if arena.fight:
		if arena.fight.first and not watched():  # nobody looks any more
			skip()
		return  # the clock stands still
	if next(true).is_empty():
		_finish()
		return
	left -= delta
	arena.ring.show_clock(time(left))
	var theirs := next(false)
	if theirs and watched() and left < BREAK - 6.0 and left > 30.0 and main.mode == "walk":
		_free_ring()
		_now = theirs
		arena.let_fight(names[theirs.a], names[theirs.b])
	elif left <= 0.0:
		var f := next(true)
		f.merge({"won": f.b, "points": [0.0, 3.0], "why": "%s didn't come" % robot}, true)
		main.toast("Nobody brought %s to the ring in time. The fight goes to %s." % [robot, called(f.b)], 9.0)
		_next_round()


## Whatever the player left in the ring waits beside it.
func _free_ring() -> void:
	var n := 0
	for f in arena.vehicles().own():
		if f.loose() and arena.ring.holds(f):
			f.put_down(arena.ring.to_global(Vector3(0.95 - n * 0.4, 0.03, -2.25)), arena.ring.global_rotation.y + PI)
			n += 1
	if n:
		main.toast("The others go first. Yours waits beside the ring.", 6.0)


## Why the player's next fight can't start, or "".
func why_not_fight(f: Frame) -> String:
	if arena.fight:
		return "There is a fight in the ring."
	if f == null:
		return "%s has to be here, in the ring or beside it." % robot
	if CLASSES[which].name == "Sketches" and class_of(f) != which:
		return "Only sketches count here: it must have a chip, no receiver, and weigh no more than %d g." % roundi(Arena.ALONE * 1000)
	if which < BotPlans.CLASSES.size() and (BotPlans.class_of(f.all_mass()).is_empty() or BotPlans.CLASSES.find(BotPlans.class_of(f.all_mass())) > which):
		return "It weighs %d g now, too much for this class." % roundi(f.all_mass() * 1000)
	if not Arena.can_be_driven(f):
		return "It has no receiver and no chip: nobody could drive it."
	return ""


## The player's next fight.
func fight() -> void:
	var f := mine()
	if phase != "on" or why_not_fight(f):
		return
	_now = next(true)
	arena.begin(names[_now.b], f)


## The referee has decided.
func fought(r: Dictionary, points: Array) -> void:
	if _now.is_empty():
		return
	_now.merge({"won": [_now.a, _now.b, -1][r.won], "points": points.duplicate(), "why": r.why}, true)
	var me: bool = _now.a == 0
	_now = {}
	if me:
		_next_round()
	changed.emit()


## Nobody wants to see the rest of it.
func skip() -> void:
	arena._clear()
	if _now:
		_on_paper(_now)
	_now = {}
	changed.emit()


func _next_round() -> void:
	var theirs := next(false)
	if theirs:
		_on_paper(theirs)
	round_ += 1
	left = BREAK
	changed.emit()


## How good somebody is, in numbers that only mean something next to each other.
static func strength(who: String) -> float:
	return Rivals.LIST[who].pays


## Works out how a fight between two of the others ends.
func _on_paper(f: Dictionary) -> void:
	var a := strength(names[f.a])
	var first := randf() < a / (a + strength(names[f.b]))
	var most := float(randi_range(3, 12))
	var least := floorf(most * randf_range(0.0, 0.7))
	f.merge({"won": f.a if first else f.b, "points": [most, least] if first else [least, most], "why": "%s couldn't go on" % names[f.b if first else f.a]}, true)


static func _best(of: Array) -> String:
	var left_: float = randf() * of.reduce(func(sum, n): return sum + strength(n), 0.0)
	for n in of:
		left_ -= strength(n)
		if left_ <= 0.0:
			return n
	return of[-1]


## The four, the best first: {who: number in names, fought, score, points: what the referee gave, less what the others got}.
func table() -> Array:
	var out := range(names.size()).map(func(i): return {"who": i, "fought": 0, "score": 0, "points": 0.0})
	for f in fights:
		if f.won == -2:
			continue
		for k in 2:
			var row: Dictionary = out[f.a if k == 0 else f.b]
			row.fought += 1
			row.score += 1 if f.won == -1 else 3 if f.won == row.who else 0
			row.points += f.points[k] - f.points[1 - k]
	out.sort_custom(func(a, b): return a.score > b.score if a.score != b.score else a.points > b.points if absf(a.points - b.points) > 0.01 else a.who < b.who)
	return out


func place() -> int:
	return table().find_custom(func(row): return row.who == 0) + 1


## The player goes home: whatever they haven't fought yet is lost.
func withdraw() -> void:
	if phase != "on" or arena.fight:
		return
	while not next(true).is_empty():
		var f := next(true)
		f.merge({"won": f.b, "points": [0.0, 3.0], "why": "%s went home" % robot}, true)
		_next_round()
	_finish()


func _finish() -> void:
	arena.ring.show_clock("")
	var at := place()
	for i in CLASSES.size():
		winners[i] = _best(fields[i]) if i != which else called(table()[0].who)
	if at <= 2:
		var pays: float = CLASSES[which].pays[at - 1]
		main.bank.earn(pays, "Robot club, tournament")
		Sounds.tell("coin")
		var cup := add_trophy({"class": CLASSES[which].name, "place": at, "robot": robot, "number": number})
		var hands: bool = main.player.held == null and main.mode == "walk"
		if hands:
			main.player.pick_up(cup)
		else:
			cup.put_down(arena.ring.to_global(Vector3(0.45, 0.03, -2.3)), arena.ring.global_rotation.y + PI)
		main.toast("%s place in the tournament: %s, and a cup%s." % ["First" if at == 1 else "Second", Bank.dollars(pays), "" if hands else " that stands beside the ring"], 10.0)
	else:
		main.toast("The tournament is over. %s is %s, and the cup goes to %s." % [robot, ["third", "last"][at - 3], winners[which]], 10.0)
	_end()


## The table stays on the board until the next one.
func _end() -> void:
	phase = "quiet"
	left = QUIET
	number += 1
	uid = 0
	_now = {}
	changed.emit()


# ---- the save file

## A fight that goes on isn't in it: after loading it starts anew.
func to_save() -> Variant:
	return {"phase": phase, "left": left, "number": number, "fields": fields, "which": which, "uid": uid, "robot": robot, "names": names, "fights": fights,
		"round": round_, "winners": winners, "trophies": trophies.map(func(t): return {"at": main._xf(t), "about": t.about})}


func from_save(d: Variant) -> void:
	phase = str(d.get("phase", "quiet"))
	left = float(d.get("left", QUIET))
	number = int(d.get("number", 1))
	which = int(d.get("which", 0))
	uid = int(d.get("uid", 0))
	robot = str(d.get("robot", ""))
	round_ = int(d.get("round", 0))
	names = d.get("names", [])
	fields = d.get("fields", [])
	winners = d.get("winners", winners)
	fights = d.get("fights", []).map(func(f): return {"a": int(f.a), "b": int(f.b), "round": int(f.round), "won": int(f.won), "points": f.points, "why": f.why})
	for s in d.get("trophies", []):
		s.about.place = int(s.about.place)
		s.about.number = int(s.about.number)
		add_trophy(s.about).global_transform = main._to_xf(s.at)
	if (names + fields.reduce(func(sum, f): return sum + f, [])).any(func(n): return n != ME and not Rivals.LIST.has(n)):
		_end()  # somebody who isn't in the club any more
		names = []
		fights = []
		fields = []
	changed.emit()
