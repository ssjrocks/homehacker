extends Job
## A lawn to mow by hand, with flower beds that aren't meant to be mown. It grows again.

const MIN := 0.3  ## less than this much mown isn't worth looking at
const GOOD := 0.92  ## from here on it counts as all of it: a few tufts at the edges are nobody's business
const HIGH := 0.105  ## metres on the whole: time to ask somebody
const PAUSE := 600.0  ## seconds until they ask again, also when most of it is still high

const ROSES := [Color(0.8, 0.08, 0.12), Color(0.93, 0.5, 0.55), Color(0.95, 0.92, 0.85)]
## size and at are the lawn and its middle, seen from the house; path is the way through it from the door.
const LAWNS := {
	"greta": {
		"size": Vector2(11, 8), "at": Vector2(0, 9.6), "path": Rect2(-0.6, -4, 1.2, 8), "mower": Vector3(3.6, 0, 5.1), "color": Color(0.72, 0.12, 0.08), "flower": "rose",
		"beds": [
			{"at": Vector2(-3.1, 0.4), "size": Vector2(0.95, 0.7), "flowers": 14, "colors": ROSES},
			{"at": Vector2(3.2, -1.6), "size": Vector2(0.8, 0.8), "flowers": 11, "colors": ROSES},
			{"at": Vector2(3.4, 2.3), "size": Vector2(1.0, 0.55), "flowers": 9, "colors": ROSES},
		],
	},
	"mo": {
		"size": Vector2(10, 7), "at": Vector2(0, 9.1), "path": Rect2(-0.6, -3.5, 1.2, 7), "mower": Vector3(-3.4, 0, 5.1), "color": Color(0.1, 0.32, 0.55), "flower": "sunflower",
		"beds": [
			{"at": Vector2(3.0, 0.2), "size": Vector2(0.9, 1.3), "flowers": 13, "colors": [Color(0.98, 0.72, 0.08), Color(0.95, 0.6, 0.05)]},
		],
	},
}

var lawn: Lawn
var mower: Mower
var _had := 0  ## flowers when the work began
var _cut := 0.0  ## how much is mown, looked up now and then
var _wait := 0.0
var _where := Vector3.ZERO  ## that something mows


static func people() -> Array:
	return LAWNS.keys()


func key() -> String:
	return "mow"


func title() -> String:
	return "Mow the lawn"


func pays() -> float:
	return 15.0 if who == "greta" else 13.0


func ask() -> String:
	var bad := hood.grudge(who, "flowers")
	if who == "greta":
		return "The grass is up to my knees. The mower is next to the door. " + ("And this time mind the roses. I counted them again." if bad else "Mind the roses, please.")
	return "I should have mown weeks ago, but I sleep when the sun shines. Would you? The mower is by the wall." + (" And leave the sunflowers standing this time." if bad else "")


func how() -> String:
	if mower.held:
		return "Walk with it: %s." % _so_far()
	return "Pick up the push mower with E and walk, or bring a robot that does it. %s Then tell %s at the door that you are done." % [_so_far() + ".", me().short]


func _so_far() -> String:
	var gone := _had - lawn.alive()
	return "%d %% is mown%s" % [roundi(lawn.mown() * 100.0), ", and %s down" % Ui.count(gone, l().flower + " is", l().flower + "s are") if gone > 0 else ""]


func l() -> Dictionary:
	return LAWNS[who]


func build() -> void:
	lawn = Lawn.new(l().size, l().beds, [l().path])
	lawn.position = Vector3(l().at.x, 0, l().at.y)
	add_child(lawn)
	lawn.flowers_mown.connect(_flowers_gone)
	Lawn.keep_clear(hood.main.world, lawn.global_transform, l().size)
	var stone := MeshKit.shader_mat("res://shaders/concrete.gdshader", {"color": Color(0.52, 0.5, 0.46), "joints": 0.6})
	var path: Rect2 = l().path
	MeshKit.box(lawn, Vector3(path.size.x - 0.1, 0.02, path.size.y + 0.6), stone, Vector3(path.get_center().x, 0.0, path.get_center().y))
	mower = Mower.new(l().color)
	add_child(mower)
	mower.home = global_transform * Transform3D(Basis(), l().mower)
	mower.pusher = hood.main.player
	mower.go_home()
	mower.pushed.connect(_mow)
	mower.picked.connect(_picked)
	_had = lawn.alive()


func things() -> Array:
	return [mower]


func offered() -> bool:
	return super() and lawn.average() > HIGH


func begin() -> void:
	_had = lawn.alive()


## Whoever takes the mower has said yes, or lets a machine begin.
func _picked() -> void:
	if not on and offered():
		hood.take(self)
		hood.say(who, "Oh, are you mowing? %s for a good job. %s" % [Bank.dollars(hood.price(self)), "Mind the roses." if who == "greta" else "Mind the sunflowers."])


## A machine goes over the lawn with its blades running. Gives the litres of grass that they cut.
func robot(from: Vector3, to: Vector3) -> float:
	var a := lawn.to_local(from)
	var b := lawn.to_local(to)
	if maxf(absf(b.x) - l().size.x / 2, absf(b.z) - l().size.y / 2) > 0.3:
		return 0.0
	_where = to
	var off := lawn.cut(Vector2(a.x, a.z), Vector2(b.x, b.z), MowParts.WIDE)
	if off > 0.0:
		_picked()
	return off * Lawn.CELL * Lawn.CELL * 1000.0


func _mow(from: Vector3, to: Vector3, down_to: float) -> void:
	_where = to
	var a := lawn.to_local(from)
	var b := lawn.to_local(to)
	if maxf(absf(a.x) - l().size.x / 2, absf(a.z) - l().size.y / 2) > 1.0:
		return
	if lawn.cut(Vector2(a.x, a.z), Vector2(b.x, b.z), Mower.WIDE, maxf(down_to, Lawn.SHORT)) > 0.02:
		mower.bite()


func _flowers_gone(count: int) -> void:
	Sounds.play("rip", _where, -10.0, 1.3)
	hood.main.toast("There %s. %s has seen it." % ["goes a " + l().flower if count == 1 else "go %d %ss" % [count, l().flower], me().short], 4.0)


func _process(delta: float) -> void:
	# Grass grows a thousand times too fast here, so that there is work again after a while. A robot that takes ten
	# minutes would never get done with that, so it waits while somebody is at it.
	if not on:
		lawn.grow(delta)
	_wait -= delta
	if mower.held and _wait < 0.0:
		_wait = 0.4
		_cut = lawn.mown()
		mower.title = "push mower      %d %% is mown%s" % [roundi(_cut * 100.0), "      Slower: running only bends the grass" if mower.hurried > 0.0 else ""]
	elif not mower.held:
		mower.title = "push mower"


func judge() -> Dictionary:
	var cut := lawn.mown()
	var gone := _had - lawn.alive()
	if cut < MIN and gone == 0:
		return {"wait": "The lawn is still there, I see." if cut < 0.05 else "That's a start: %d %%. Go on!" % roundi(cut * 100.0)}
	var share := pow(clampf(cut / GOOD, 0.0, 1.0), 1.5)
	var r := {"share": share}
	if gone:
		r.share = share * maxf(1.0 - 0.06 * gone, 0.3)
		r.mood = -minf(0.08 + 0.03 * gone, 0.35)
		r.bad = ["flowers", "You mowed down %s of my %ss." % ["one" if gone == 1 else str(gone), l().flower]]
		r.says = "%s short, but what have you done to my %ss? %s gone!" % ["The grass is" if cut > 0.8 else "Some of the grass is", l().flower, "One is" if gone == 1 else "%d are" % gone]
	elif cut >= GOOD:
		var again := hood.grudge(who, "flowers")
		r.says = "Like a carpet! And every single %s is still standing." % l().flower if again else "Like a carpet! Look at those stripes."
		r.good = ["lawn", "You mowed my lawn and left every %s standing." % l().flower]
		if again:
			r.mood = 0.15
	else:
		r.says = "Much better! You only left a few tufts over there." if cut > 0.8 else "Well, it is shorter than it was. You left some over there."
	if cut < 0.88:
		r.sure = "%d %% of it is mown. Shall we leave it at that?" % roundi(cut * 100.0)
	return r


func end() -> void:
	if mower.held:
		hood.main.player.put_down()
	mower.go_home()
	rest = PAUSE
	if lawn.alive() == _had and _had == lawn.blooms.size():
		hood.mend(who, "flowers", "But last time you left them all standing.")
	# By the time the lawn needs it again there are new flowers.
	_had = lawn.alive()


func _physics_process(_d: float) -> void:
	if not on and rest <= 0.0 and lawn.alive() < lawn.blooms.size() and Engine.get_physics_frames() % 600 == 0 and lawn.average() > HIGH * 0.95:
		lawn.plant()


func to_save() -> Variant:
	var at := mower.global_position
	return {"lawn": lawn.to_save(), "had": _had, "mower": [at.x, at.z, mower.global_rotation.y]}


func from_save(d: Variant) -> void:
	lawn.from_save(d.lawn)
	_had = int(d.had)
	if on:
		mower.put_down(Vector3(d.mower[0], 0, d.mower[1]), d.mower[2])
