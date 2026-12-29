class_name TournamentBoard
extends Node3D
## The board of the tournament beside the ring: when it is, who has come, and then the table.

const WIDE := 1.1
const HIGH := 0.8
const INK := Color(0.13, 0.14, 0.16)
const RED := Color(0.6, 0.12, 0.08)

var day: Tournament

var _title: Label3D
var _paper := Node3D.new()
var _in := 0.0


func _ready() -> void:
	position = Vector3(-2.95, 0, -1.55)
	rotation.y = 0.28
	var board := Usable.make(get_parent(), "board of the tournament", "see how it stands", Vector3(WIDE, 1.6, 0.08), position, day.arena.open_panel)
	board.rotation = rotation
	var wood := MeshKit.shader_mat("res://shaders/wood.gdshader")
	for x in [-0.5, 0.5]:
		MeshKit.box(self, Vector3(0.05, 1.62, 0.05), wood, Vector3(x, 0.81, 0.03))
	MeshKit.box(self, Vector3(WIDE, HIGH, 0.025), MeshKit.mat(Color(0.93, 0.9, 0.82), 0.8), Vector3(0, 1.2, 0))
	_title = _write(self, "", 0.0, 1.54, 50.0, RED)
	add_child(_paper)
	day.changed.connect(_fill)
	_fill()


## A line of text whose left edge (or middle, at 0) is `x` metres from the left edge of the paper.
func _write(on: Node3D, text: String, x: float, y: float, high: float, color := INK) -> Label3D:
	var l := MeshKit.label(on, text, Vector3(WIDE / 2 - x if x > 0.0 else 0.0, y, -0.014), high, color, Vector3(0, 180, 0))
	if x > 0.0:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	return l


func _fill() -> void:
	for c in _paper.get_children():
		c.queue_free()
	var y := 1.45
	if day.phase == "open":
		for i in BotPlans.CLASSES.size():
			var c: Dictionary = Tournament.CLASSES[i]
			_write(_paper, "%s   $%d to enter, $%d and a cup to win" % [BotPlans.CLASSES[i].name, roundi(c.fee), roundi(c.pays[0])], 0.06, y, 36.0, RED)
			_write(_paper, ", ".join(day.fields[i]) + (", " + day.robot if day.uid and day.which == i else ""), 0.06, y - 0.055, 34.0)
			y -= 0.15
		_write(_paper, "Everybody against everybody. Four minutes between fights.", 0.06, y, 30.0)
	elif day.names:
		for t in [["Fights", 0.62], ["Score", 0.78], ["Referee", 0.92]]:
			_write(_paper, t[0], t[1], y, 26.0)
		_write(_paper, BotPlans.CLASSES[day.which].name, 0.06, y, 36.0, RED)
		var at := 0
		for r in day.table():
			at += 1
			y -= 0.058
			for t in [["%d   %s" % [at, day.called(r.who)], 0.06], [str(r.fought), 0.65], [str(r.score), 0.81], ["%+d" % roundi(r.points), 0.96]]:
				_write(_paper, t[0], t[1], y, 38.0, RED if r.who == 0 else INK)
		y -= 0.03
		for f in day.fights:
			y -= 0.045
			_write(_paper, "%s : %s" % [day.called(f.a), day.called(f.b)], 0.06, y, 29.0, INK if f.round == day.round_ and day.phase == "on" else Color(0.4, 0.4, 0.42))
			_write(_paper, TournamentBox.result(day, f), 0.62, y, 29.0, Color(0.4, 0.4, 0.42))
	elif day.winners[0]:
		_write(_paper, "The last cups went to", 0.06, y, 34.0)
		for i in 3:
			y -= 0.07
			_write(_paper, "%s   %s" % [BotPlans.CLASSES[i].name, day.winners[i]], 0.06, y, 42.0)
	else:
		for t in ["Four robots in each class,", "everybody against everybody.", "Money and a cup for the two best."]:
			_write(_paper, t, 0.06, y, 42.0)
			y -= 0.07
	_in = 0.0


func _process(delta: float) -> void:
	_in -= delta
	if _in > 0.0:
		return
	_in = 1.0
	var t := "TOURNAMENT, ROUND %d" % mini(day.round_ + 1, 3)
	if day.phase == "open":
		t = "TOURNAMENT TODAY, IN %s" % ("%d MIN" % ceili(day.left / 60.0) if day.left > 60.0 else "A MOMENT")
	elif day.phase == "quiet":
		t = "NEXT TOURNAMENT IN %d MIN" % ceili(day.left / 60.0)
	if _title.text != t:
		_title.text = t
