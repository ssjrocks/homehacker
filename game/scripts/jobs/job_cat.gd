extends Job
## Priya wants to know when her cat Ohm is at his bowl. A board next to it that notices him sends her a message over
## her own Wi-Fi. She pays by how many of his last three visits she heard of, and less when it cries wolf.

const FLAP := Vector3(-4.2, 0, 4.0)  ## from the middle of her house
const BOWL := Vector3(-2.75, 0, 5.35)
const WIFI := "priya"
const PASSWORD := "ohm12345"
const TOPIC := "cat"
const VISITS := 3
const LATE := 4.0  ## seconds that a message may take after he has gone in again

var cat := Cat.new()
var visits := []  ## of his last visits while a board was listening, whether a message came
var alarms := 0  ## messages without a cat
var _gear: Array[NetGear] = []
var _next := 20.0
var _count := -1  ## messages so far, or -1 before the first look
var _rang := false
var _since := 99.0  ## seconds since he went in
var _open := false  ## a visit that isn't in the list yet
var _tick := 0.0


static func people() -> Array:
	return ["priya"]


func key() -> String:
	return "cat"


func title() -> String:
	return "Tell me when Ohm eats"


func pays() -> float:
	return 30.0 if done == 0 else 12.0


func ask() -> String:
	return "Ohm swears he never gets anything to eat, and his bowl is always empty. Could a little board next to it send me a message whenever he comes? I'd switch the guest Wi-Fi on for it."


func how() -> String:
	if not listening():
		return "Lay out the ready-made board \"Cat watcher\", or take a chip, a motion sensor and a battery. Put the sketch \"cat_watch\" on it, and stand it next to Ohm's bowl, left of Priya's door. Her guest Wi-Fi is \"%s\", the password %s, and her server wants to hear about \"%s\"." % [WIFI, PASSWORD, TOPIC]
	if visits.size() < VISITS:
		return "Your board is on Priya's Wi-Fi. Now step back at least six metres, for it sees you too, and wait for Ohm: %d of %d visits are over." % [visits.size(), VISITS]
	return "Priya heard of %d of Ohm's last %d visits%s. Go and see her." % [visits.count(true), VISITS, "" if alarms == 0 else ", and %s for nothing" % Ui.count(alarms, "message")]


func build() -> void:
	var red := MeshKit.mat(Color(0.7, 0.12, 0.1), 0.3)
	MeshKit.cyl(self, 0.075, 0.045, red, BOWL + Vector3(0, 0.0225, 0), Vector3.ZERO, 0.062, 28)
	MeshKit.cyl(self, 0.054, 0.004, MeshKit.mat(Color(0.35, 0.2, 0.1), 0.9), BOWL + Vector3(0, 0.044, 0))
	MeshKit.label(self, "OHM", BOWL + Vector3(0, 0.022, 0.0735), 16.0, Color.WHITE, Vector3(-16, 0, 0))
	MeshKit.box(self, Vector3(0.9, 0.012, 0.6), MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": Color(0.5, 0.48, 0.45), "joints": 0.3}), BOWL + Vector3(0.15, 0.006, 0))
	var frame := MeshKit.mat(Color(0.88, 0.88, 0.86), 0.5)
	MeshKit.box(self, Vector3(0.3, 0.36, 0.05), frame, FLAP + Vector3(0, 0.2, 0.01))
	MeshKit.box(self, Vector3(0.22, 0.27, 0.052), MeshKit.mat(Color(0.12, 0.14, 0.16), 0.2), FLAP + Vector3(0, 0.185, 0.011))
	Lawn.keep_clear(hood.main.world, global_transform * Transform3D(Basis(), Vector3(-3.35, 0, 5.05)), Vector2(2.7, 2.1))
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


## Somebody's board has found her server.
func listening() -> bool:
	return not BoardSim.server_state(_gear[1].uid).get("clients", []).is_empty()


func begin() -> void:
	visits = []
	alarms = 0
	_open = false
	_next = 12.0


func judge() -> Dictionary:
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


func end() -> void:
	rest = 900.0
	visits = []
	alarms = 0


func _process(delta: float) -> void:
	for g in _gear:
		g.on = on
	_next -= delta
	if _next <= 0.0 and not cat.out:
		_next = randf_range(16.0, 28.0) if on else randf_range(70.0, 160.0)
		_open = on and listening()
		_rang = false
		cat.come()
	_since = 0.0 if cat.out else _since + delta
	if _open and _since > LATE:
		_open = false
		visits.append(_rang)
		if visits.size() > VISITS:
			visits.pop_front()
	_tick += delta
	if _tick > 0.2:
		_tick = 0.0
		_answer()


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
	return {"visits": visits, "alarms": alarms}


func from_save(d: Variant) -> void:
	visits = d.get("visits", [])
	alarms = int(d.get("alarms", 0))
