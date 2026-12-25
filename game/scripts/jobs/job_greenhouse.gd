extends Job
## Priya's greenhouse, looked after by a board that the player built and programmed. She pays for how much of two
## minutes was good for the plants, and a little now and then as long as the board stays.

const AT := Vector3(9.4, 0, 1.2)  ## from the middle of her house
const KEEP := 600.0  ## seconds of good air for each of those small payments
const TIP := 3.0

var house: Greenhouse
var kept := 0.0


static func people() -> Array:
	return ["priya"]


func key() -> String:
	return "greenhouse"


func title() -> String:
	return "Look after the greenhouse"


func pays() -> float:
	return 60.0 if done == 0 else 25.0


func ask() -> String:
	return "Under glass it's an oven when the sun is out and chilly when a cloud comes, and I'm at work all day. My chillies want %d to %d degrees and damp earth. Could one of your little boards see to it? Fan, heater and pump are there." % [Greenhouse.WARM.x, Greenhouse.WARM.y]


func how() -> String:
	if house.keeper == null:
		return "Lay out the ready-made board \"Greenhouse keeper\" or build your own: a climate sensor, a soil sensor, and a switch box for fan, heater and pump. Put the sketch \"greenhouse\" on it, and stand it with a battery on the bench at the back of the greenhouse."
	var state := "%.0f degrees, and the earth is %.0f %% wet." % [house.warm, house.soil * 100.0]
	if house.record.size() < Greenhouse.LONG:
		return "Your board is at work: %s Priya will have a look after two minutes, and %d seconds are over." % [state, house.record.size() * int(Greenhouse.LOOK)]
	return "Your board is at work: %s In the last two minutes it was right for %d %% of the time. Tell Priya at her door." % [state, roundi(house.share() * 100.0)]


func build() -> void:
	house = Greenhouse.new()
	house.main = hood.main
	house.position = AT
	add_child(house)
	Lawn.keep_clear(hood.main.world, house.global_transform, Vector2(Greenhouse.SIZE.x, Greenhouse.SIZE.z))


func offered() -> bool:
	return super() and house.keeper == null


func judge() -> Dictionary:
	if house.keeper == null:
		return {"wait": "There is no board at work in the greenhouse yet. It needs a switch box, and power."}
	if house.record.size() < Greenhouse.LONG:
		return {"wait": "It's running! Let me watch it for two minutes. %d seconds so far." % (house.record.size() * int(Greenhouse.LOOK))}
	var good := house.share()
	if house.health < 0.12:
		return {"share": 0.0, "mood": -0.25, "bad": ["plants", "Your board let my chillies wither."], "says": "My chillies! They are all brown."}
	var r := {"share": clampf(good * 1.1, 0.0, 1.0)}
	if good < 0.4:
		return {"wait": "It isn't right in there for most of the time: %d %%. Too warm, too cold, or too dry?" % roundi(good * 100.0)}
	if good < 0.85:
		r.says = "Better than I manage by hand. Now and then it's still not right, but the chillies will live."
		r.sure = "It was right for %d %% of the time. Shall I pay you for that, or will you make it better first?" % roundi(good * 100.0)
	else:
		r.says = "Look at them! Leave your board there if you can spare it, and I'll share the harvest with you."
		r.good = ["plants", "Your board looks after my chillies."]
	return r


func end() -> void:
	rest = 600.0
	kept = 0.0
	hood.mend(who, "plants", "But now they grow again.") if house.health > 0.5 else null


## A board that stays after the job was paid earns a share of the harvest.
func _process(delta: float) -> void:
	if on or done == 0 or house.keeper == null:
		return
	if house.fine():
		kept += delta
	if kept > KEEP:
		kept = 0.0
		hood.main.bank.earn(TIP, "Priya's harvest")
		hood.feel(who, 0.02)


func to_save() -> Variant:
	var d := house.to_save()
	d.kept = kept
	return d


func from_save(d: Variant) -> void:
	house.from_save(d)
	kept = d.get("kept", 0.0)
