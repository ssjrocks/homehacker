extends Job
## Priya wants to know when her cat Ohm is at his bowl. A board next to it that notices him sends her a message over
## her own Wi-Fi. She pays by how many of his last three visits she heard of, and less when it cries wolf.
## The next time she wants to see him: with a board that has a camera, live on a little screen by her door, or on a film
## out of any other camera. Then she pays for what is really in the picture.

const FLAP := Vector3(-4.2, 0, 4.0)  ## from the middle of her house
const BOWL := Vector3(-2.75, 0, 5.35)
const SCREEN := Vector3(-1.95, 1.4, 4.02)
const WIFI := "priya"
const PASSWORD := "ohm12345"
const TOPIC := "cat"
const VISITS := 3
const LATE := 4.0  ## seconds that a message may take after he has gone in again
const LOOK := 0.2  ## seconds between two looks at what the cameras see
const ENOUGH := 0.8  ## of his meal, to have seen all of it
const BIG := 0.15  ## of the picture's height, for more than a dot with a tail
const TALL := 0.3  ## metres, him

var cat := Cat.new()
var visits := []  ## of his last visits while a board was listening, whether a message came. With cameras: how much of
	## his meal each of them saw, from 0 to 1, by the name of the film, or "live"
var screen: CatScreen
var alarms := 0  ## messages without a cat
var _gear: Array[NetGear] = []
var _next := 20.0
var _count := -1  ## messages so far, or -1 before the first look
var _rang := false
var _since := 99.0  ## seconds since he went in
var _open := false  ## a visit that isn't in the list yet
var _tick := 0.0
var _filming := false  ## it is the job with the camera that the player has said yes to
var _looks := 0  ## at him, during this meal
var _saw := {}  ## how many of them showed him, by camera
var _dot := false  ## he was in a picture, but too small


static func people() -> Array:
	return ["priya"]


func key() -> String:
	return "cat"


## Whether she wants pictures this time. She takes turns.
func pictures() -> bool:
	return _filming if on else done % 2 == 1


func title() -> String:
	return "Let me see Ohm eat" if pictures() else "Tell me when Ohm eats"


func pays() -> float:
	if pictures():
		return 40.0 if done == 1 else 16.0
	return 30.0 if done == 0 else 12.0


func ask() -> String:
	if pictures():
		return "Now I know when Ohm eats, and I'd love to see it! Could a camera watch his bowl for me? There is a little screen by my door, on the guest Wi-Fi. A film would do as well."
	return "Ohm swears he never gets anything to eat, and his bowl is always empty. Could a little board next to it send me a message whenever he comes? I'd switch the guest Wi-Fi on for it."


func how() -> String:
	if pictures():
		return _how_pictures()
	if not listening():
		return "Lay out the ready-made board \"Cat watcher\", or take a chip, a motion sensor and a battery. Put the sketch \"cat_watch\" on it, and stand it next to Ohm's bowl, left of Priya's door. Her guest Wi-Fi is \"%s\", the password %s, and her server wants to hear about \"%s\"." % [WIFI, PASSWORD, TOPIC]
	if visits.size() < VISITS:
		return "Your board is on Priya's Wi-Fi. Now step back at least six metres, for it sees you too, and wait for Ohm: %d of %d visits are over." % [visits.size(), VISITS]
	return "Priya heard of %d of Ohm's last %d visits%s. Go and see her." % [visits.count(true), VISITS, "" if alarms == 0 else ", and %s for nothing" % Ui.count(alarms, "message")]


func _how_pictures() -> String:
	if visits.size() >= VISITS:
		return "Ohm was there three times. %s Go and see her." % ("Stop the camera first: she can't watch a film that is still being recorded." if _still_running() else _seen_words())
	if not _watching():
		return "Lay out the ready-made board \"Live camera\" and put the sketch \"cat_camera\" on it. Stand it on the ground by Ohm's bowl, left of Priya's door, and turn it until the screen on her wall shows the bowl. Or take any camera from the shop, set it up there and press F to record."
	return "%s Leave it alone and wait for Ohm: %d of %d visits are over.%s" % ["Her screen shows what your board sees." if screen.live() else "Your camera is recording.", visits.size(), VISITS, " " + _seen_words() if visits else ""]


## How the pictures of him are so far.
func _seen_words() -> String:
	var good := visits.filter(func(v): return _worth(v) >= 1.0).size()
	if good == visits.size():
		return "He was in the picture every time."
	return "He was %s.%s" % ["in the picture for %d of them" % good if good else "not really in the picture yet", " Last time he was only a dot: go closer." if _dot else ""]


func build() -> void:
	var red := MeshKit.mat(Color(0.7, 0.12, 0.1), 0.3)
	MeshKit.cyl(self, 0.075, 0.045, red, BOWL + Vector3(0, 0.0225, 0), Vector3.ZERO, 0.062, 28)
	MeshKit.cyl(self, 0.054, 0.004, MeshKit.mat(Color(0.35, 0.2, 0.1), 0.9), BOWL + Vector3(0, 0.044, 0))
	MeshKit.label(self, "OHM", BOWL + Vector3(0, 0.022, 0.0735), 16.0, Color.WHITE, Vector3(-16, 0, 0))
	MeshKit.box(self, Vector3(0.9, 0.012, 0.6), MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": Color(0.5, 0.48, 0.45), "joints": 0.3}), BOWL + Vector3(0.15, 0.006, 0))
	var frame := MeshKit.mat(Color(0.88, 0.88, 0.86), 0.5)
	MeshKit.box(self, Vector3(0.3, 0.36, 0.05), frame, FLAP + Vector3(0, 0.2, 0.01))
	MeshKit.box(self, Vector3(0.22, 0.27, 0.052), MeshKit.mat(Color(0.12, 0.14, 0.16), 0.2), FLAP + Vector3(0, 0.185, 0.011))
	Lawn.keep_clear(hood.main.world, global_transform * Transform3D(Basis(), Vector3(-3.15, 0, 5.4)), Vector2(3.4, 2.8))
	cat.way = PackedVector3Array([FLAP - Vector3(0, 0, 0.4), FLAP + Vector3(0, 0, 0.9), BOWL + Vector3(-0.27, 0.012, 0)])
	add_child(cat)
	# Her router and her server stand indoors. Their numbers are out of the way of the player's own.
	var was := NetGear.next_uid
	for g in [["router", 900001], ["server", 900002]]:
		var n := NetGear.new(g[0])
		n.uid = g[1]
		n.ssid = WIFI
		n.password = PASSWORD
		n.named = true
		n.on = false
		n.position = Vector3(-2.0, 1.2, 3.2)
		n.visible = false
		add_child(n)
		n.collision_layer = 0
		_gear.append(n)
	NetGear.next_uid = was
	hood.main.network.theirs.append_array(_gear)
	screen = CatScreen.new(hood.main.network, _gear[0])
	screen.position = SCREEN
	add_child(screen)


## Somebody's board has found her server.
func listening() -> bool:
	return not BoardSim.server_state(_gear[1].uid).get("clients", []).is_empty()


## A camera is running that could see him.
func _watching() -> bool:
	return screen.live() or _cams().any(func(c): return c.eye.recording)


func _cams() -> Array:
	return Cameras.of(hood.main).cams


## What a visit is worth, from 0 to 1. A film counts when it can be watched: it is finished, and nobody threw it away.
func _worth(visit: Dictionary) -> float:
	var best := 0.0
	for k in visit:
		var film: Film = null if k == "live" else Film.find(k)
		if k == "live" or film and film.done:
			best = maxf(best, visit[k])
	return best


## Films of him that are still being recorded.
func _still_running() -> bool:
	return _cams().any(func(c): return c.eye.recording and visits.any(func(v): return v.has(c.eye.film.id)))


func begin() -> void:
	_filming = done % 2 == 1
	visits = []
	alarms = 0
	_open = false
	_next = 12.0


func judge() -> Dictionary:
	if pictures():
		return _judge_pictures()
	if visits.size() < VISITS:
		if listening():
			return {"wait": "It says hello to my server! Now let's see whether it notices Ohm. He has been there %s so far." % Ui.count(visits.size(), "time")}
		return {"wait": "Nothing has said hello to my server yet. The guest Wi-Fi is called \"%s\", and the password is %s." % [WIFI, PASSWORD]}
	var got := visits.count(true)
	if got == 0:
		return {"wait": "Ohm was there three times, and my phone kept quiet. Does it stand close enough to the bowl?"}
	var r := {"share": clampf(got / float(VISITS) - 0.1 * mini(alarms, 3), 0.1, 1.0)}
	if got == VISITS and alarms < 3:
		r.says = "Every single time! So he has five meals a day. That cat."
		r.good = ["cat", "You found out how often Ohm really eats."]
	else:
		r.says = "Now I know at least roughly when he eats."
		r.sure = "I heard of %d of his last %d visits%s. Shall I pay you for that, or do you want to try again?" % [got, VISITS, "" if alarms == 0 else ", and my phone rang %s for nothing" % Ui.count(alarms, "time")]
	return r


func _judge_pictures() -> Dictionary:
	if visits.size() < VISITS:
		if _watching():
			return {"wait": "%s Now let's see Ohm eat. He has been there %s so far." % ["There is a picture on my screen!" if screen.live() else "Your camera is running, I see.", Ui.count(visits.size(), "time")]}
		return {"wait": "There is no picture on my screen yet. The guest Wi-Fi is called \"%s\", and the password is %s. Or set up a camera and film him." % [WIFI, PASSWORD]}
	if _still_running():
		return {"wait": "Your camera is still recording. Stop it, and we can watch the film."}
	var sum := 0.0
	for v in visits:
		sum += _worth(v)
	if sum == 0.0:
		return {"wait": "He was only a dot in the picture. Could the camera go closer?" if _dot else "I have seen a lot of grass, but no Ohm. Does the camera look at his bowl?"}
	var r := {"share": clampf(sum / VISITS, 0.1, 1.0)}
	if r.share > 0.95:
		r.says = "Look at him! He eats like a little vacuum cleaner. I'll show this to everybody at work."
		r.good = ["cat", "You showed me how Ohm eats."]
	else:
		r.says = "Well, that is his ear. And his tail."
		r.sure = "I got to see %d %% of his last %d meals. Shall I pay you for that, or do you want to try again?" % [roundi(r.share * 100), VISITS]
	return r


func end() -> void:
	rest = 900.0
	visits = []
	alarms = 0


func _process(delta: float) -> void:
	for g in _gear:
		g.on = on
	screen.on = on and pictures()
	_next -= delta
	if _next <= 0.0 and not cat.out and not _open:  # the last visit has to be counted first
		_next = randf_range(16.0, 28.0) if on else randf_range(70.0, 160.0)
		_open = on and (_watching() if pictures() else listening())
		_rang = false
		_looks = 0
		_saw = {}
		cat.come()
	_since = 0.0 if cat.out else _since + delta
	if _open and _since > LATE:
		_open = false
		visits.append(_meal() if pictures() else _rang)
		if visits.size() > VISITS:
			visits.pop_front()
	_tick += delta
	if _tick > LOOK:
		_tick = 0.0
		if not pictures():
			_answer()
		elif _open and cat.eats():
			_look_at_him()


## Who has him in the picture just now.
func _look_at_him() -> void:
	if _looks == 0:
		_dot = false
	_looks += 1
	var eyes := {}
	if screen.live():
		eyes["live"] = Cameras.of(hood.main).on_boards.eyes.get(screen.chip)
	for c in _cams():
		if c.eye.recording:
			eyes[c.eye.film.id] = c.eye
	for k in eyes:
		var big: float = eyes[k].fills(cat.global_position + Vector3(0, 0.2, 0), TALL) if eyes[k] else 0.0
		if big > BIG:
			_saw[k] = _saw.get(k, 0) + 1
			if k == "live" and not _rang:
				_rang = true
				hood.say(who, "There he is, on my screen! Hello, Ohm!", 5.0)
		elif big > 0.0:
			_dot = true


## How much of the meal that is over now each camera saw.
func _meal() -> Dictionary:
	var out := {}
	for k in _saw:
		out[k] = snappedf(minf(_saw[k] / (ENOUGH * maxf(_looks, 1)), 1.0), 0.01)
	return out


## What came in at her server.
func _answer() -> void:
	var n := 0
	for t in BoardSim.server_state(_gear[1].uid).get("topics", []):
		if t.topic == TOPIC or t.topic.begins_with(TOPIC + "/"):
			n += t.count
	if n < _count:
		_count = n  # the server was off for a while
	var news := _count >= 0 and n > _count or _count < 0 and n > 0
	_count = n
	if not on or not news:
		return
	if _since <= LATE:
		if not _rang:
			hood.say(who, "Ping! There he is, at his bowl.", 5.0)
		_rang = true
	else:
		alarms += 1
		hood.say(who, "Ping! But I see no cat. Was that you?", 5.0)


func to_save() -> Variant:
	return {"visits": visits, "alarms": alarms, "filming": _filming}


func from_save(d: Variant) -> void:
	visits = d.get("visits", [])
	alarms = int(d.get("alarms", 0))
	_filming = d.get("filming", false)
