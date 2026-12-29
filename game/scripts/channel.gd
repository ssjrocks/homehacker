class_name Channel
## What a film is about and what people make of it: the names of things worth seeing, the title a video
## gets, how it is cut, what it earns and what viewers write below it.

## Dollars that seeing something adds to a video.
const POINTS := {
	"onboard": 4.5, "fight": 3.5, "launch": 3.0, "crash": 2.5, "motor": 2.0, "cat": 2.0, "machine": 3.0, "shot": 2.0, "marbles": 1.5, "stages": 2.0, "smoke": 1.5, "ride": 1.5, "parachute": 1.0, "display": 0.6, "lights": 0.5, "motion": 0.5, "mining": 0.4, "me": 0.4, "board": 0.3,
}
const TITLES := {
	"onboard": "On board a rocket", "fight": "Robots that fight", "launch": "Water rocket launch", "crash": "It came down hard", "cat": "The neighbour's cat has lunch", "motor": "Rocket motor launch", "stages": "One rocket on top of another", "smoke": "I let the magic smoke out",
	"ride": "Come along for a ride", "parachute": "It floated down", "machine": "A machine that runs by itself", "shot": "I built a catapult", "marbles": "Marbles all the way down", "display": "My own display works", "lights": "Blinking lights", "motion": "It moves", "mining": "My mining setup", "me": "Hello from my garage",
	"board": "This board runs my code", "garage": "My garage, uncut",
}
## The same as something to like, and the colour it has on the film strip.
const LIKES := {
	"onboard": ["a flight on board", Color(1.0, 0.55, 0.12)], "fight": ["robots that fight", Color(0.9, 0.2, 0.55)], "launch": ["a launch", Color(0.95, 0.30, 0.22)], "crash": ["a crash", Color(0.85, 0.12, 0.35)], "cat": ["a cat", Color(0.8, 0.55, 0.35)], "motor": ["a real motor", Color(0.98, 0.78, 0.2)],
	"stages": ["one rocket on another", Color(0.75, 0.45, 0.95)], "smoke": ["magic smoke", Color(0.6, 0.6, 0.65)], "ride": ["a ride", Color(0.35, 0.75, 0.95)], "parachute": ["a parachute", Color(0.3, 0.55, 0.95)],
	"machine": ["a machine that runs by itself", Color(0.98, 0.45, 0.35)], "shot": ["a catapult that shoots", Color(0.9, 0.65, 0.35)], "marbles": ["marbles that roll", Color(0.25, 0.7, 0.55)],
	"display": ["a display that works", Color(0.2, 0.8, 0.75)], "lights": ["lights", Color(0.45, 0.85, 0.35)], "motion": ["something that moves", Color(0.65, 0.8, 0.3)], "mining": ["a miner", Color(0.8, 0.65, 0.4)],
	"me": ["you", Color(0.95, 0.6, 0.65)], "board": ["a board that runs", Color(0.35, 0.6, 0.45)],
}
const HEIGHT := 1.0  ## dollars for the root of every metre a camera was carried up
const SPEED := 0.25  ## and for the root of every metre a second
const FIRST := 1.5  ## times as much for what the channel has never shown
const CUT := 0.4  ## of the whole on top when no second is boring
const LONG := 60.0  ## seconds; nobody pays for more
const LEAST := 3.0  ## seconds a video needs


## What is worth most of all that was seen.
static func subject(seen: Dictionary) -> String:
	var best := "garage"
	for what in seen:
		if POINTS.get(what, 0.0) > POINTS.get(best, 0.0):
			best = what
	return best


static func title(bank: Bank, about: String, except: Variant = null) -> String:
	var again := bank.videos.filter(func(v): return v.subject == about and not is_same(v, except)).size()
	return TITLES[about] + (", part %d" % (again + 1) if again else "")


## Makes a video of a whole film and puts it on the player's list.
static func add_video(bank: Bank, f: Film, lens: float) -> Dictionary:
	var v := {"id": f.id, "title": "", "subject": "", "seconds": snappedf(f.seconds, 0.1), "seen": {}, "lens": lens, "earned": 0.0, "views": 0, "high": 0.0, "fast": 0.0}
	measure(v)
	v.title = title(bank, v.subject)
	bank.videos.append(v)
	bank.changed.emit()
	_keep_picture_then_tell(bank, v)
	return v


## Works out again what there is to see in a video, after it was cut.
static func measure(v: Dictionary) -> void:
	var all := pieces(v)
	v.seconds = 0.0
	v.seen = {}
	v.high = 0.0
	v.fast = 0.0
	for p in all:
		v.seconds += p.to - p.from
		var f := Film.find(p.film)
		if f == null:
			continue
		for what in f.seen(p.from, p.to):
			v.seen[what] = POINTS.get(what, 0.0)
		v.high = snappedf(maxf(v.high, f.top_height(p.from, p.to)), 0.1)
		v.fast = snappedf(maxf(v.fast, f.top_speed(p.from, p.to)), 0.1)
	v.seconds = snappedf(v.seconds, 0.1)
	v.subject = subject(v.seen)


# ---- its pieces

## The pieces a video is made of: from which film, and from when to when.
static func pieces(v: Dictionary) -> Array:
	return v.get("pieces", [{"film": v.id, "from": 0.0, "to": v.seconds}])


static func length(v: Dictionary) -> float:
	return pieces(v).reduce(func(sum, p): return sum + p.to - p.from, 0.0)


## The number of the piece that a second of the video is in, and the second in its film.
static func spot(v: Dictionary, t: float) -> Array:
	var all := pieces(v)
	for i in all.size():
		var long: float = all[i].to - all[i].from
		if t < long or i == all.size() - 1:
			return [i, minf(all[i].from + t, all[i].to)]
		t -= long
	return [0, 0.0]


## A video that is online, or on its way, stays as it is.
static func editable(v: Dictionary) -> bool:
	return not v.is_empty() and v.earned <= 0.0 and not v.has("sent") and pieces(v).any(func(p): return Film.find(p.film) != null)


static func _take_apart(v: Dictionary) -> Array:
	if not v.has("pieces"):
		v.whole = v.seconds
		v.pieces = pieces(v).duplicate(true)
	return v.pieces


## Cuts it in two at a second. False when that is too close to where a piece ends.
static func cut(v: Dictionary, t: float) -> bool:
	var s := spot(v, t)
	var p: Dictionary = pieces(v)[s[0]]
	if s[1] - p.from < 0.3 or p.to - s[1] < 0.3:
		return false
	var all := _take_apart(v)
	p = all[s[0]]
	all.insert(s[0] + 1, {"film": p.film, "from": s[1], "to": p.to})
	p.to = s[1]
	return true


## Takes a piece out, if enough is left.
static func drop(bank: Bank, v: Dictionary, i: int) -> bool:
	var all := pieces(v)
	if all.size() < 2 or length(v) - (all[i].to - all[i].from) < LEAST:
		return false
	_take_apart(v).remove_at(i)
	_changed(bank, v)
	return true


## Keeps what people want to see, with a moment before and after, and leaves out the rest.
static func keep_best(bank: Bank, v: Dictionary) -> bool:
	var out := []
	for p in pieces(v):
		var f := Film.find(p.film)
		var good := []
		if f:
			var top := 0.0
			for what in f.seen(p.from, p.to):
				top = maxf(top, POINTS.get(what, 0.0))
			for what in f.spans:
				if POINTS.get(what, 0.0) >= minf(top, 1.0):
					for s in f.spans[what]:
						if s[1] >= p.from and s[0] <= p.to:
							good.append([maxf(s[0] - 1.0, p.from), minf(s[1] + 1.5, p.to)])
		good.sort_custom(func(a, b): return a[0] < b[0])
		for g in good:
			if out and out[-1].film == p.film and g[0] <= out[-1].to + 0.5 and g[0] >= out[-1].from:
				out[-1].to = maxf(out[-1].to, g[1])
			else:
				out.append({"film": p.film, "from": g[0], "to": g[1]})
	var sum: float = out.reduce(func(a, p): return a + p.to - p.from, 0.0)
	if sum < LEAST or sum > length(v) - 0.5:
		return false
	_take_apart(v)
	v.pieces = out
	_changed(bank, v)
	return true


## Puts another video, which isn't online yet, at the end of this one.
static func join(bank: Bank, v: Dictionary, other: Dictionary) -> void:
	_take_apart(v).append_array(pieces(other).duplicate(true))
	v.get_or_add("joined", []).append(other)
	bank.videos.erase(other)
	_changed(bank, v)


## Everything as it was filmed.
static func start_over(bank: Bank, v: Dictionary) -> void:
	for other in v.get("joined", []):
		bank.videos.append(other)
	v.erase("joined")
	if v.has("whole"):
		v.seconds = v.whole
	v.erase("whole")
	v.erase("pieces")
	_changed(bank, v)


## The title the video got by itself goes along with what it is about, one that the player wrote stays.
static func _changed(bank: Bank, v: Dictionary) -> void:
	var was: String = v.subject
	measure(v)
	if v.subject != was and v.title.begins_with(TITLES[was]):
		v.title = title(bank, v.subject, v)
	_keep_picture_then_tell(bank, v)
	bank.changed.emit()


## All films a list of videos needs.
static func films(videos: Array) -> Array:
	var out := []
	for v in videos:
		for p in [{"film": v.id}] + pieces(v):
			if not out.has(p.film):
				out.append(p.film)
		out.append_array(films(v.get("joined", [])))
	return out


# ---- what it earns

static func _fresh(n: int) -> float:
	return FIRST if n == 0 else maxf(1.0 / (1.0 + 0.35 * n), 0.25)


## How much of a video there is something to see in, from 0 to 1.
static func lively(v: Dictionary) -> float:
	var good := 0
	var all := 0
	for p in pieces(v):
		var f := Film.find(p.film)
		var t: float = p.from + 0.25
		while t < p.to:
			all += 1
			if f and f.spans.values().any(func(list): return list.any(func(s): return t > s[0] - 1.0 and t < s[1] + 1.5)):
				good += 1
			t += 0.5
	return float(good) / maxi(all, 1)


## Why a video earns what it does: [[what, dollars], ...]. New things count for more, and those the channel
## has shown before for less and less. So do height and speed, unless they are its best so far.
static func appraise(bank: Bank, v: Dictionary) -> Array:
	var online := bank.videos.filter(func(o): return o.earned > 0.0 and not is_same(o, v))
	var out := [["%s of film" % FilmView.clock(v.seconds), 0.25 + 0.015 * minf(v.seconds, LONG)]]
	var seen: Array = v.seen.keys()
	seen.sort_custom(func(a, b): return v.seen[a] > v.seen[b])
	for what in seen:
		var n := online.filter(func(o): return o.seen.has(what)).size()
		out.append([LIKES[what][0] + (", for the first time" if n == 0 else ""), v.seen[what] * _fresh(n)])
	if v.seen.has("onboard") or v.seen.has("ride"):
		var before := online.filter(func(o): return o.seen.has("onboard") or o.seen.has("ride"))
		for k in [["high", HEIGHT, "%d m up", "the highest so far"], ["fast", SPEED, "%d m/s", "the fastest so far"]]:
			var most: float = before.reduce(func(a, o): return maxf(a, o.get(k[0], 0.0)), 0.0)
			var now: float = v.get(k[0], 0.0)
			if now >= 1.0:
				var best := now > most * 1.05
				out.append([k[2] % roundi(now) + (", " + k[3] if best and before else ""), k[1] * sqrt(now) * (1.0 if best else minf(_fresh(before.size()), 1.0))])
	var sum: float = out.reduce(func(a, l): return a + l[1], 0.0)
	if v.lens > 1.0:
		out.append(["a sharp picture", sum * (v.lens - 1.0)])
	var part := lively(v)
	if part > 0.05:
		out.append(["nothing boring in it" if part > 0.9 else "%d %% of it is interesting" % roundi(part * 100.0), sum * v.lens * CUT * part])
	return out


static func worth(bank: Bank, v: Dictionary) -> float:
	return maxf(snappedf(appraise(bank, v).reduce(func(a, l): return a + l[1], 0.0), 0.01), 0.1)


# ---- what people write

const WHO := ["solder_sam", "Tilda", "NoPlanB", "old_radio_joe", "mrs_ohm", "Kestrel9", "pocketwrench", "Yusuf builds", "tinfoil_tina", "404 garage", "Bea", "lawn_dart", "quietfan", "Mo in the shed", "volt_age", "Grandpa Finn"]
const WORDS := {
	"onboard": ["I could see my own roof from up there!", "Played the way up five times.", "My stomach dropped at the top.", "The ground gets small so fast."],
	"fight": ["I jumped when they hit.", "Who sweeps up all those screws?", "My money was on the other one.", "More steel in front, less talking.", "Did it still work afterwards?"],
	"launch": ["That whoosh!", "My neighbours would call somebody.", "Pump harder next time!", "How much water do you put in?"],
	"crash": ["Rest in pieces.", "Oof. Did anything survive?", "The best part is always the landing.", "And that is why we use parachutes."],
	"cat": ["More cat, less wires!", "I came for the rockets and stayed for the cat.", "He looks like he runs that garage.", "Ten out of ten, would pet."],
	"machine": ["I have watched this for ten minutes. Help.", "What happens if you put a grape in?", "It has a better job than I do.", "So satisfying."],
	"shot": ["Now with a bigger one!", "Where did it land?", "My knight is worried."],
	"marbles": ["I followed the blue one.", "Do it again! Do it again!", "Mine always get lost under the sofa."],
	"motor": ["Now we're talking.", "I can almost smell it.", "Which motor is that?"],
	"stages": ["Two of them! Who thought of that?", "The second one going off got me."],
	"smoke": ["You can't put that back in.", "I know that smell.", "What did you connect to what?"],
	"ride": ["Where are we going?", "I got a little dizzy."],
	"parachute": ["So peaceful on the way down.", "Is that a bin bag?", "It opened! I was holding my breath."],
	"display": ["Clean. Will you share the sketch?", "I want one that shows my bus."],
	"lights": ["My cat watched this to the end.", "Blinking lights never get old."],
	"motion": ["It moves! It moves!", "Teach it to make coffee."],
	"mining": ["How is your electricity bill?", "Warm garage, I guess."],
	"me": ["Nice garage!", "Hello from the other side of the pond."],
	"board": ["First try? I don't believe you.", "Tidy wiring. Mine looks like soup."],
	"garage": ["What am I looking at?", "I like the lamp."],
	"high": ["%d m? With things from a kitchen?", "%d m! Next stop: the moon."],
}


## A few words below a video that is online. Always the same ones for the same video.
static func comments(v: Dictionary) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(v.id)
	var about: Array = v.seen.keys()
	about.sort_custom(func(a, b): return v.seen[a] > v.seen[b])
	if about.is_empty():
		about = ["garage"]
	about = about.slice(0, 3)
	if v.get("high", 0.0) > 20.0:
		about.insert(1, "high")
	var names := WHO.duplicate()
	var out := []
	for what in about:
		var text: String = WORDS[what][rng.randi() % WORDS[what].size()]
		var i := rng.randi() % names.size()
		out.append([names[i], text % roundi(v.high) if what == "high" else text])
		names.remove_at(i)
	return out


# ---- the picture that stands for it

## The film and the second in it that show best what a video is about.
static func best_moment(v: Dictionary) -> Array:
	for p in pieces(v):
		var f := Film.find(p.film)
		if f == null or v.subject != "garage" and not f.seen(p.from, p.to).has(v.subject):
			continue
		if v.subject == "onboard":
			if f.top_height(p.from, p.to) >= v.high - 0.2:
				return [f, f.top_at(p.from, p.to)]
			continue
		if v.subject == "garage":
			return [f, (p.from + p.to) / 2.0]
		for s in f.spans[v.subject]:
			if s[1] >= p.from and s[0] <= p.to:
				return [f, clampf(s[0] + 0.3, p.from, p.to)]
	return [Film.find(pieces(v)[0].film), pieces(v)[0].from]


## The picture stays when the film has to go.
static func keep_picture(v: Dictionary) -> void:
	var b := best_moment(v)
	var f: Film = b[0]
	if f == null:
		return
	while not f.ready():
		await Engine.get_main_loop().process_frame
	var img := f.picture(f.number(b[1]))
	if img:
		img.save_jpg(picture_file(v), 0.85)
		_pictures.erase(v.id)


## Pages that are open show it as soon as it is there.
static func _keep_picture_then_tell(bank: Bank, v: Dictionary) -> void:
	await keep_picture(v)
	if is_instance_valid(bank):
		bank.changed.emit()


static func picture_file(v: Dictionary) -> String:
	return Paths.videos().path_join(v.id + ".jpg")


static var _pictures := {}


## The picture that stands for a video, or null.
static func picture(v: Dictionary) -> Texture2D:
	if not _pictures.has(v.id):
		var file := picture_file(v)
		var img := Image.load_from_file(file) if FileAccess.file_exists(file) else null
		if img == null:
			return null  # it may still be on its way
		_pictures[v.id] = ImageTexture.create_from_image(img)
	return _pictures[v.id]
