class_name TournamentBox
extends VBoxContainer
## The tournament on the club's board: when the next one is, how to enter, and then the table and the next fight.

var day: Tournament

var _when: Label
var _mine: Label
var _go: Button


func _init(day_: Tournament) -> void:
	day = day_
	add_theme_constant_override("separation", 5)


func _ready() -> void:
	_when = Ui.label(self, "", 17, Color(1.0, 0.72, 0.3))
	match day.phase:
		"quiet":
			if day.names:
				_table()
		"open":
			for i in BotPlans.CLASSES.size():
				var c: Dictionary = Tournament.CLASSES[i]
				Ui.label(self, "%s: %s.   Fee $%d, prizes $%d and $%d, and a cup" % [BotPlans.CLASSES[i].name, ", ".join(day.fields[i]), roundi(c.fee), roundi(c.pays[0]), roundi(c.pays[1])], 14, Ui.INK if day.uid == 0 or day.which == i else Ui.DIM)
			Ui.wrapped(self, "Four robots, everybody against everybody. A win counts 3, a draw 1. Before each fight you have four minutes to repair and to charge.", ArenaPanel.WIDE, 13)
			var row := _row()
			if day.uid == 0:
				_go = Ui.button(row, "Enter", func():
					day.enter())
		"on":
			_table()
			var row := _row()
			_go = Ui.button(row, "Fight %s" % day.names[day.next(true).b] if day.next(true) else "Fight", func():
				day.arena.close_panel()
				day.fight())
			Ui.button(row, "Go home", _leave, "Every fight that is left is lost then.")
	var line := HSeparator.new()
	add_child(line)
	_process(0.0)


func _row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	add_child(row)
	_mine = Ui.label(row, "", 15)
	_mine.size_flags_horizontal = SIZE_EXPAND_FILL
	return row


func _leave() -> void:
	day.arena.close_panel()
	day.withdraw()


## Who has how many points, and beside it every fight so far.
func _table() -> void:
	var both := HBoxContainer.new()
	both.add_theme_constant_override("separation", 40)
	add_child(both)
	var g := GridContainer.new()
	g.columns = 5
	g.add_theme_constant_override("h_separation", 22)
	g.add_theme_constant_override("v_separation", 1)
	both.add_child(g)
	for t in ["", BotPlans.CLASSES[day.which].name, "Fights", "Score", "Referee"]:
		Ui.label(g, t, 13, Ui.DIM)
	var at := 0
	for r in day.table():
		at += 1
		var c := Color(1.0, 0.86, 0.45) if r.who == 0 else Ui.INK
		for t in [str(at), day.called(r.who), str(r.fought), str(r.score), "%+d" % roundi(r.points)]:
			Ui.label(g, t, 15, c)
	var f := GridContainer.new()
	f.columns = 2
	f.add_theme_constant_override("h_separation", 14)
	f.add_theme_constant_override("v_separation", 1)
	both.add_child(f)
	for x in day.fights:
		Ui.label(f, "%s : %s" % [day.called(x.a), day.called(x.b)], 13, Ui.INK if x.round == day.round_ else Ui.DIM)
		Ui.label(f, result(day, x), 13, Ui.DIM)


static func result(d: Tournament, x: Dictionary) -> String:
	return "" if x.won == -2 else "a draw" if x.won == -1 else "%s wins" % d.called(x.won)


func _process(_delta: float) -> void:
	var t := Tournament.time(day.left)
	match day.phase:
		"quiet":
			_when.text = "The next tournament is in %s.%s" % [Ui.count(ceili(day.left / 60.0), "minute"), "" if day.names or day.winners[0] == "" else "   The last cups went to %s, %s and %s." % day.winners]
		"open":
			_when.text = "Tournament day! It starts in %s" % t
			if day.uid:
				_mine.text = "Your %s is in. Good luck!" % day.robot
				return
			var f := day.mine()
			var no := day.why_not_enter(f)
			_mine.text = no if f == null else "Your %s, %d g%s" % [f.title, roundi(f.all_mass() * 1000), ": " + no if no else ", fights as %s for $%d." % [BotPlans.CLASSES[Tournament.class_of(f)].name, roundi(Tournament.CLASSES[Tournament.class_of(f)].fee)]]
			_go.disabled = no != ""
			_go.tooltip_text = no
		"on":
			_when.text = "Tournament, round %d of 3.   %s until the next fight has to begin" % [mini(day.round_ + 1, 3), t]
			var no := day.why_not_fight(day.mine())
			_mine.text = no if no else "Your %s is here." % day.robot
			_go.disabled = no != ""
			_go.tooltip_text = no
