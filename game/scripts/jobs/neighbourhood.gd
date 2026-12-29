class_name Neighbourhood
extends Addon
## The people in the three houses around: how they feel about the player, what they remember, and the work they
## have. What that work is, each file of KINDS knows by itself, see Job.

## at and turn are those of their houses in World._neighbours. top, legs, skin, hair and so on are for Person.
const PEOPLE := {
	"greta": {
		"name": "Greta Lindqvist", "short": "Greta", "at": Vector3(-26, 0, -12), "turn": 18.0, "where": "the house to the west",
		"about": "Taught maths for forty years. Grows roses now, and counts them.",
		"top": Color(0.42, 0.22, 0.42), "legs": Color(0.2, 0.2, 0.24), "skin": Color(0.86, 0.68, 0.58), "hair": Color(0.74, 0.74, 0.75), "style": "bun", "glasses": true,
		"hello": ["Lovely day. My roses think so too.", "You can hear your rockets from here, dear. Do carry on.", "There are 34 roses in my garden. I counted them this morning."],
	},
	"mo": {
		"name": "Mo Haddad", "short": "Mo", "at": Vector3(30, 0, -16), "turn": -24.0, "where": "the house to the east",
		"about": "Bakes the town's bread at night. Buys every gadget there is, and breaks most of them.",
		"top": Color(0.82, 0.8, 0.74), "legs": Color(0.16, 0.2, 0.3), "skin": Color(0.66, 0.46, 0.33), "hair": Color(0.07, 0.05, 0.045), "style": "beard", "apron": Color(0.93, 0.92, 0.88),
		"hello": ["Morning! Or evening. I lose track.", "If it has a battery, I own two of it.", "Fresh rolls at six, if you are ever up that early."],
	},
	"priya": {
		"name": "Priya Nair", "short": "Priya", "at": Vector3(3, 0, -34), "turn": 4.0, "where": "the house behind the garage, to the north",
		"about": "Grows chillies and tomatoes under glass, and shares the house with a cat called Ohm.",
		"top": Color(0.13, 0.4, 0.36), "legs": Color(0.22, 0.28, 0.42), "skin": Color(0.55, 0.37, 0.26), "hair": Color(0.05, 0.035, 0.035), "style": "long",
		"hello": ["Ohm says hello. Well, he resists.", "Chillies want it warm, damp and bright. Me too.", "Come over whenever you like."],
	},
}
const DOOR := Vector3(1.15, 0, 5.0)  ## where they stand, from the middle of their house
const KINDS := [
	preload("res://scripts/jobs/job_mow.gd"),
	preload("res://scripts/jobs/job_repair.gd"),
	preload("res://scripts/jobs/job_greenhouse.gd"),
	preload("res://scripts/jobs/job_cat.gd"),
	preload("res://scripts/jobs/job_rolls.gd"),
]
const START := 0.5  ## how they feel about somebody they don't know yet
const FLOWERS := 8.0  ## dollars for a bunch of flowers
const YES := 14.0  ## seconds in which a second F says yes

var mood := {}  ## from 0 to 1, by person
var memories := {}  ## by person, of {id, bad, text, when, mended}
var paid: Array = []  ## the last jobs: {who, title, dollars, when}
var jobs: Array[Job] = []
var played := 0.0  ## seconds of play since there are neighbours
var persons := {}
var _asked := ""  ## what a second F would say yes to: the job, and what for
var _asked_until := 0.0


static func of(main_: Node) -> Neighbourhood:
	for a in main_.addons:
		if a is Neighbourhood:
			return a
	return null


func key() -> String:
	return "neighbours"


func sites() -> Dictionary:
	return {"neighbours": ["Neighbours", "who lives around you, and what they pay for", PageNeighbours]}


func start() -> void:
	for who in PEOPLE:
		mood[who] = START
		memories[who] = []
		_move_in(who)
	for k in KINDS:
		for who in k.people():
			var j: Job = k.new()
			j.hood = self
			j.who = who
			j.name = "%s_%s" % [j.key(), who]
			j.transform = house(who)
			main.world.add_child(j)
			jobs.append(j)
			j.build()


static func house(who: String) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, deg_to_rad(PEOPLE[who].turn)), PEOPLE[who].at)


## A path to the door, a mat, a name on the wall, and somebody who stands there.
func _move_in(who: String) -> void:
	var p: Dictionary = PEOPLE[who]
	var home := Node3D.new()
	home.transform = house(who)
	main.world.add_child(home)
	var stone := MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": Color(0.52, 0.5, 0.46), "joints": 0.6})
	MeshKit.box(home, Vector3(3.4, 0.02, 1.5), stone, Vector3(0.5, -0.002, 4.75))
	Lawn.keep_clear(main.world, home.transform * Transform3D(Basis(), Vector3(0.5, 0, 4.75)), Vector2(3.4, 1.5))
	MeshKit.box(home, Vector3(0.9, 0.014, 0.5), MeshKit.mat(Color(0.3, 0.2, 0.13), 1.0), Vector3(0, 0.012, 4.35))
	MeshKit.box(home, Vector3(1.5, 0.07, 0.9), MeshKit.shader_mat("res://shaders/wood.gdshader", {"plank": 0.2, "light_tone": Color(0.36, 0.2, 0.16), "dark_tone": Color(0.22, 0.12, 0.1)}), Vector3(0, 2.42, 4.4), Vector3(10, 0, 0))
	MeshKit.box(home, Vector3(0.62, 0.2, 0.025), MeshKit.mat(Color(0.9, 0.89, 0.84), 0.5), Vector3(-1.05, 1.62, 4.02))
	var sign_ := MeshKit.label(home, p.name.get_slice(" ", 1), Vector3(-1.05, 1.62, 4.036), 88.0, Color(0.15, 0.14, 0.13), Vector3.ZERO)
	sign_.shaded = true
	MeshKit.ball(home, 0.03, MeshKit.mat(Color(0.85, 0.65, 0.25), 0.3, 0.9), Vector3(0.38, 1.05, 4.09))
	var person := Person.new(p)
	person.position = DOOR
	home.add_child(person)
	persons[who] = person
	Usable.make(home, p.name, "talk", Vector3(0.55, 1.8, 0.45), DOOR, talk.bind(who))


func _process(delta: float) -> void:
	played += delta
	for j in jobs:
		j.rest = maxf(j.rest - delta, 0.0)
	for who in mood:
		if mood[who] < START:
			mood[who] = minf(mood[who] + delta * 0.0002, START)  # time heals, but slowly: 0.012 a minute
		persons[who].mood = mood[who]


# ---- how they feel

static func feeling(v: float) -> String:
	return "cross with you" if v < 0.22 else "a little wary of you" if v < 0.42 else "friendly" if v < 0.72 else "very fond of you"


func feel(who: String, by: float) -> void:
	mood[who] = clampf(mood[who] + by, 0.0, 1.0)


## Keeps something in mind, by a short name: the same thing twice is one memory, the later one.
func remember(who: String, id: String, bad: bool, text: String) -> void:
	memories[who] = memories[who].filter(func(m): return m.id != id)
	memories[who].append({"id": id, "bad": bad, "text": text, "when": played, "mended": false})
	if memories[who].size() > 8:
		memories[who].pop_front()


## What they remember by that name, empty when nothing or when it has been made good.
func grudge(who: String, id: String) -> Dictionary:
	for m in memories[who]:
		if m.id == id and m.bad and not m.mended:
			return m
	return {}


func grudges(who: String) -> Array:
	return memories[who].filter(func(m): return m.bad and not m.mended)


func mend(who: String, id: String, how: String) -> void:
	var m := grudge(who, id)
	if m:
		m.mended = true
		m.text += " " + how


## Sorry, in petals. False when there isn't the money for it.
func send_flowers(who: String) -> bool:
	if grudges(who).is_empty() or not main.bank.spend(FLOWERS, "flowers"):
		return false
	for m in grudges(who):
		m.mended = true
		m.text += " Then you sent flowers."
	feel(who, 0.2)
	persons[who].wave()
	return true


# ---- work

func job(kind: String, who: String) -> Job:
	for j in jobs:
		if j.key() == kind and j.who == who:
			return j
	return null


func offers() -> Array:
	return jobs.filter(func(j): return not j.on and j.offered())


func taken() -> Array:
	return jobs.filter(func(j): return j.on)


## What the player gets for it: whom people like they pay better.
func price(j: Job) -> float:
	return snappedf(j.pays() * (0.9 + 0.2 * mood[j.who]), 0.5)


func take(j: Job) -> void:
	if j.on or not j.offered():
		return
	j.on = true
	j.begin()


## No harm done, unless there was some.
func give_back(j: Job) -> void:
	if j.on:
		var r: Dictionary = j.judge()
		if r.has("bad"):
			remember(j.who, r.bad[0], true, r.bad[1])
			feel(j.who, r.get("mood", -0.1))
		j.on = false
		j.end()
		j.rest = 0.0


func say(who: String, text: String, seconds := 9.0) -> void:
	main.toast("%s: \"%s\"" % [PEOPLE[who].short, text], seconds)


## F at somebody. They look at what is finished, or offer what there is to do. A second F says yes.
func talk(who: String) -> void:
	var sure := ""
	if Time.get_ticks_msec() / 1000.0 < _asked_until:
		sure = _asked
	_asked = ""
	var wait := ""
	for j in taken():
		if j.who != who:
			continue
		var r: Dictionary = j.judge()
		if r.has("wait"):
			wait = r.wait
			continue
		if r.has("sure") and sure != "sure " + j.name:
			_ask("sure " + j.name)
			main.toast("%s: \"%s\"    F again: yes" % [PEOPLE[who].short, r.sure], YES)
			return
		settle(j, r)
		return
	for j in offers():
		if j.who != who:
			continue
		if sure == "take " + j.name:
			take(j)
			say(who, "Wonderful. " + j.how())
			return
		if wait == "":
			_ask("take " + j.name)
			main.toast("%s: \"%s\"    Up to %s.    F again: say yes" % [PEOPLE[who].short, j.ask(), Bank.dollars(price(j))], YES)
			return
	if wait:
		say(who, wait)
		return
	var bad := grudges(who)
	if mood[who] < 0.42 and bad:
		say(who, bad[-1].text + " I haven't forgotten.")
	else:
		var hello: Array = PEOPLE[who].hello
		say(who, hello[randi() % hello.size()])


func _ask(what: String) -> void:
	_asked = what
	_asked_until = Time.get_ticks_msec() / 1000.0 + YES


## Pays for a job by what became of it.
func settle(j: Job, r: Dictionary) -> void:
	var who := j.who
	var share := clampf(r.share, 0.0, 1.0)
	var sum := snappedf(price(j) * share, 0.05)
	j.on = false
	j.done += 1
	feel(who, r.get("mood", lerpf(-0.12, 0.1, share)))
	for kind in ["bad", "good"]:
		if r.has(kind):
			remember(who, r[kind][0], kind == "bad", r[kind][1])
	j.end()
	paid.append({"who": who, "title": j.title(), "dollars": sum, "when": played})
	if paid.size() > 30:
		paid.pop_front()
	if sum > 0.0:
		main.bank.earn(sum, PEOPLE[who].name)
		Sounds.tell("coin")
	if mood[who] > 0.4:
		persons[who].wave()
	say(who, "%s %s" % [r.says, "Here is %s." % Bank.dollars(sum) if sum > 0.0 else "I can't pay you for that."], 11.0)


# ---- saving

func things() -> Array:
	var out := []
	for j in jobs:
		out.append_array(j.things())
	return out


func to_save() -> Variant:
	var d := {"mood": mood, "memories": memories, "paid": paid, "played": played, "jobs": {}}
	for j in jobs:
		d.jobs["%s:%s" % [j.key(), j.who]] = {"on": j.on, "done": j.done, "rest": j.rest, "own": j.to_save()}
	return d


func from_save(d: Variant) -> void:
	played = d.get("played", 0.0)
	paid = d.get("paid", [])
	for who in PEOPLE:
		mood[who] = clampf(d.get("mood", {}).get(who, START), 0.0, 1.0)
		memories[who] = d.get("memories", {}).get(who, [])
	for j in jobs:
		var s: Dictionary = d.get("jobs", {}).get("%s:%s" % [j.key(), j.who], {})
		if s:
			j.on = s.on
			j.done = int(s.done)
			j.rest = s.rest
			if s.get("own") != null:
				j.from_save(s.own)
