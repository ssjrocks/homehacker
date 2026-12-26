class_name Ads
extends RefCounted
## The small ads: who sells what, what they say about it, and what they say when they are asked. Some
## tell the truth, some don't know, and some lie. The things themselves are real before anyone buys
## them, so that an honest answer can be a true one.

signal changed

const NAME := "Attic"
const MANY := 8
const DELIVERY := 40.0  ## seconds, like everything that comes with the van

## `truth`: "tells" (has tried it, and says so), "measures" (knows what is inside), "unsure" (hasn't
## tried it, and says so), "silent" (knows, and only says it when asked), "lies".
## `has`: how often a thing of theirs works, is dead or is a wreck. `price` against what it is worth,
## `least` what they come down to.
const SELLERS := [
	{"name": "Marta", "since": 2016, "sales": 61, "stars": 4.9, "truth": "tells", "has": [5, 5, 0], "price": 1.0, "least": 0.9, "about": "Clearing out my parents' house, bit by bit."},
	{"name": "Grandpa Heinz", "since": 2024, "sales": 4, "stars": 5.0, "truth": "unsure", "has": [4, 5, 1], "price": 0.75, "least": 0.8, "about": "My granddaughter set this up for me."},
	{"name": "RepairRita", "since": 2012, "sales": 348, "stars": 4.8, "truth": "measures", "has": [2, 8, 0], "price": 1.0, "least": 0.95, "about": "Repair shop. What I can't sell mended, I sell broken, and say so."},
	{"name": "Jules", "since": 2021, "sales": 12, "stars": 4.5, "truth": "tells", "has": [5, 4, 1], "price": 0.85, "least": 0.75, "about": "Moving on Friday. Everything has to go."},
	{"name": "flea_finn", "since": 2019, "sales": 190, "stars": 3.9, "truth": "unsure", "has": [3, 5, 2], "price": 0.8, "least": 0.6, "about": "House clearances. Sold as seen."},
	{"name": "T. Brandt", "since": 2018, "sales": 33, "stars": 3.4, "truth": "silent", "has": [2, 6, 2], "price": 0.95, "least": 0.7, "about": "No returns."},
	{"name": "gadgetking77", "since": 2020, "sales": 212, "stars": 2.7, "truth": "lies", "has": [1, 6, 3], "price": 1.2, "least": 0.65, "about": "BEST PRICES!!! FAST SHIPPING!!!"},
	{"name": "best-deals-4u", "since": 2026, "sales": 0, "stars": 0.0, "truth": "lies", "has": [0, 4, 6], "price": 0.6, "least": 1.0, "about": "Joined this week."},
]
const QUESTIONS := {
	"on": "Does it switch on?",
	"wet": "Was it ever dropped, or wet?",
	"picture": "Can you send a picture of it switched on?",
}
## Lines whose volts say whether a part of the circuit is alive, from the battery on.
const LINES := {"BAT": "the battery", "12V": "12 V", "MAIN": "what comes after the power switch", "ON": "what comes after the switch", "VCC": "the main supply", "5V": "5 V", "3V3": "3.3 V"}

var list: Array = []  ## of {id, seller, thing, how, price, text, said: [[question, answer], ...], least, left}
var orders: Array = []  ## of {thing, left, seller}
var _next := 1
var _look := 1.0
var _rng := RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()


## The first page anyone sees has something for everybody: a dead laptop from someone who knows what
## is wrong with it, and a dead toy car.
func fill() -> void:
	if list.is_empty():
		add("laptop", 2, "dead")
		add("buggy", 0, "dead")
	while list.size() < MANY:
		add()
	changed.emit()


func add(model := "", seller := -1, how := "") -> Dictionary:
	if seller < 0:
		seller = _rng.randi() % SELLERS.size()
	if model == "":
		var there := list.map(func(a): return a.thing.model)
		var all := Gadgets.MODELS.keys().filter(func(m): return there.count(m) < 2)
		model = all[_rng.randi() % all.size()]
	var who: Dictionary = SELLERS[seller]
	if how == "":
		var draw := _rng.randi() % 10
		how = "works" if draw < who.has[0] else "dead" if draw < who.has[0] + who.has[1] else "wreck"
	var years: Array = Gadgets.MODELS[model].years
	var thing := Gadgets.make(model, _rng.randi_range(years[0], years[1]), how, _rng)
	var a := {"id": _next, "seller": seller, "thing": thing, "how": how, "said": [], "left": _rng.randf_range(300.0, 1100.0)}
	_next += 1
	# What they ask goes by what they say it is, not by what it is.
	var whole: bool = how == "works" or who.truth == "lies"
	a.price = roundf(maxf(worth(thing, whole) * who.price * _rng.randf_range(0.88, 1.12), 3.0))
	a.least = roundf(a.price * who.least)
	a.text = _text(a)
	list.push_front(a)
	return a


## What a thing is worth, by the look of it.
static func worth(thing: Dictionary, whole: bool) -> float:
	var full: float = Gadgets.MODELS[thing.model].worth
	return full * (1.0 if whole else 0.36)


## An ad runs out when somebody else was quicker, and another takes its place.
func pass_time(delta: float) -> void:
	var gone := []
	for a in list:
		a.left -= delta
		if a.left <= 0.0:
			gone.append(a)
	if gone:
		for a in gone:
			list.erase(a)
		while list.size() < MANY:
			add()
		changed.emit()


func find(id: int) -> Dictionary:
	for a in list:
		if a.id == id:
			return a
	return {}


## Pays for it. False when there isn't enough money.
func buy(id: int, bank: Bank) -> bool:
	var a := find(id)
	if a.is_empty() or not bank.spend(a.price, NAME):
		return false
	list.erase(a)
	orders.append({"thing": a.thing, "left": DELIVERY, "seller": a.seller})
	add()
	changed.emit()
	return true


## Things that have arrived in the last `delta` seconds.
func arrivals(delta: float) -> Array:
	var out := []
	for o in orders.duplicate():
		o.left -= delta
		if o.left <= 0.0:
			orders.erase(o)
			out.append(o)
	if out:
		changed.emit()
	return out


# ---- what the player sells

## Seconds until somebody comes, on average, for a thing at so much of its worth. INF: nobody does.
static func wait_for(price: float, value: float) -> float:
	var much := price / maxf(value, 1.0)
	return INF if much > 1.6 else 12.0 + 40.0 * pow(much, 5.0)


## True when a buyer turns up within the next `delta` seconds. They look at the thing first, so what
## doesn't run has to be as cheap as one that doesn't.
func somebody_wants(thing: Dictionary, delta: float) -> bool:
	_look -= delta
	if _look > 0.0:
		return false
	_look = 1.0
	return _rng.randf() < 1.0 / wait_for(thing.sale, Repair.worth(thing))


# ---- what they say

func _pick(all: Array) -> String:
	return all[_rng.randi() % all.size()]


func _text(a: Dictionary) -> String:
	var what: String = Gadgets.MODELS[a.thing.model].what
	var years := Ui.count(a.thing.age, "year")
	match SELLERS[a.seller].truth:
		"tells":
			if a.how == "works":
				return _pick(["Works, I tried it this morning. %s old.", "In good order, a few scratches. I have had it for %s."]) % years
			return _pick(["Broken, %s old. For someone who likes to tinker, or for the parts.", "%s old, and it has stopped working. Too good for the bin."]) % years
		"measures":
			if a.how == "works":
				return "Checked and cleaned, runs as it should. %s old." % years
			return "Defective, %s old. I ran out of patience with it. Ask me what I found." % years
		"unsure":
			return _pick(["Found this %s in the cellar. I can't say whether it still works." % what, "%s, untested. I have no idea about these things." % Gadgets.sentence(what)])
		"silent":
			return _pick(["%s, used. Pick a fair price and it's yours.", "%s, was fine the last time I used it."]) % Gadgets.sentence(what)
	return _pick(["TOP %s!!! Works 100%%, like new!!!", "Perfect %s, hardly used, FIRST COME FIRST SERVED"]) % what.to_upper() if SELLERS[a.seller].sales else "Brand new %s, unwanted gift. Must go today, that is why it is so cheap." % what


## Asks one of QUESTIONS, or for a lower price ("less"), and notes the answer.
func ask(id: int, what: String) -> void:
	var a := find(id)
	if a.is_empty() or a.said.any(func(s): return s[2] == what):
		return
	if what == "less":
		var offer := offer_of(a)
		a.said.append(["Would you take %s?" % Bank.dollars(offer), _haggle(a, offer), what])
	else:
		a.said.append([QUESTIONS[what], _answer(a, what), what])
	changed.emit()


func offer_of(a: Dictionary) -> float:
	return maxf(roundf(a.price * 0.75), 1.0)


func _haggle(a: Dictionary, offer: float) -> String:
	if offer >= a.least:
		a.price = offer
		return _pick(["All right, because it's you.", "Deal.", "Fine. But then you pay now."])
	if a.least < a.price:
		a.price = a.least
		return "No. %s, and that is my last word." % Bank.dollars(a.least)
	return _pick(["The price is the price.", "At that price? Then I'd rather keep it."])


func _answer(a: Dictionary, what: String) -> String:
	var truth: String = SELLERS[a.seller].truth
	var now := Gadgets.power(a.thing)
	if truth == "lies":
		return {
			"on": _pick(["Of course it does, why wouldn't it?", "100% working, no complaints so far!!!"]),
			"wet": _pick(["Never!!! Non-smoking household!", "What do you mean, wet?"]),
			"picture": _pick(["My camera is broken, sorry.", "No time for pictures, ten others want it.", "The picture in the ad is good enough."]),
		}[what]
	if truth == "unsure":
		return {
			"on": _pick(["No idea. I don't have a battery for it.", "I didn't dare to try."]),
			"wet": "There was water in the cellar that year. It stood on the floor, yes." if a.how == "wreck" else _pick(["Not that I know of.", "It was in a box on the shelf, nice and dry."]),
			"picture": "I would, but I don't know how to switch it on.",
		}[what]
	var runs: bool = now.runs
	return {
		"on": "Yes. %s" % " ".join(now.says) if runs else "No. This is what it does: %s" % " ".join(now.says) if truth != "measures" else _measured(now),
		"wet": "To be honest, yes. It got wet." if a.how == "wreck" else _pick(["No, never.", "No. It just got old."]),
		"picture": "Sure. Here it is, switched on." if runs else "That is the problem: it doesn't work." if truth != "silent" else "Well... it doesn't really work any more.",
	}[what]


## What someone with a multimeter has to say.
func _measured(now: Dictionary) -> String:
	var there := []
	for n in LINES:
		if now.volts.has(n):
			if now.volts[n] < 2.5:
				return "No. I measured it: %s, but no %s." % ["%s is there" % there[-1] if there else "I get nothing out of it", LINES[n].trim_prefix("the ")] if there else "No. I get nothing out of %s, so I'd start there." % LINES[n]
			there.append(Gadgets.sentence(LINES[n]) if LINES[n].begins_with("the") or LINES[n].begins_with("what") else LINES[n])
	return "Partly. All its voltages are there. %s" % " ".join(now.says)


# ---- saving

func to_save() -> Dictionary:
	return {"list": list, "orders": orders, "next": _next}


func from_save(d: Dictionary) -> void:
	list = d.get("list", []).filter(func(a): return Gadgets.MODELS.has(a.thing.model) and a.seller < SELLERS.size())
	orders = d.get("orders", []).filter(func(o): return Gadgets.MODELS.has(o.thing.model))
	for a in list + orders:
		a.thing = Gadgets.read(a.thing)
		a.seller = int(a.seller)
		if a.has("id"):
			a.id = int(a.id)
	_next = int(d.get("next", 1))
	changed.emit()
