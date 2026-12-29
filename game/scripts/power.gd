class_name Power
extends Addon
## Electricity for the machines that mine, the 3D printer and the scooter: the meter on the garage's west wall, the bill that comes from
## it, the fan in the wall that a switch box can run, and what the neighbours hear of it all.

const EVERY := 300.0  ## seconds with something running between two bills
const SMALL := 20.0  ## dollars a bill may always grow to
const FAN_WATTS := 90.0
const FAN_LEAVES := 0.42  ## of the heat stays in the garage while the fan runs
const REACH := 10.0  ## metres that a cord gets out of the garage
## How loud a machine is one metre away, in dB. A laptop or a stick is nothing one could hear outside.
const LOUD := {"desktop": 46.0, "monitor": 48.0, "workstation": 54.0, "miner_box": 70.0, "miner_rig": 66.0}
const FANS_UP := 8.0  ## dB more when it is hot and their fans run flat out
const WALL := 8.0  ## dB that stay in the garage
const BEARS := {"mo": 36.0}  ## dB at the window before somebody complains. Mo sleeps by day.
const BEARS_ALL := 41.0
const PATIENCE := 60.0  ## seconds
const AT := Vector3(-3.5, 0, 2.0)  ## the place on the wall

var used := 0.0  ## dollars on the meter since the last bill
var left := EVERY
var owed := 0.0  ## a bill there wasn't the money for: until it is paid nothing mines
var told := false
var clock := PowerPrice.START  ## seconds since the first day of prices began
var smart: SmartMeter
var others := 0.0  ## watts that the 3D printer and the scooter's charger draw just now
var _more := 0.0
var fan := false
var keeper: ProtoBoard  ## the board whose switch box runs the fan
var _angry := {}  ## seconds that it has been too loud for somebody, and below 0 the time until they say so again
var _quiet := {}
var _tick := 0.0
var _spin := 0.0
var _show: Label3D
var _rate: Label3D  ## what power costs just now
var _lamp: StandardMaterial3D
var _blades := Node3D.new()
var _hum: AudioStreamPlayer3D
var _cords := Node3D.new()
var _corded := []


static func of(main_: Node) -> Power:
	for a in main_.addons:
		if a is Power:
			return a
	return null


func key() -> String:
	return "power"


func to_save() -> Variant:
	return {"used": used, "left": left, "owed": owed, "told": told, "clock": clock, "stopped": smart.stopped}


func from_save(d: Variant) -> void:
	used = d.get("used", 0.0)
	left = d.get("left", EVERY)
	owed = d.get("owed", 0.0)
	told = d.get("told", false)
	clock = d.get("clock", PowerPrice.START)
	smart.stopped = d.get("stopped", []).map(func(i): return int(i))


func start() -> void:
	_build()


# ---- the bill

## A machine has a cord, or a battery.
func reaches(m: Node3D) -> bool:
	return m is Laptop and Mint.spec(m).form == "laptop" or Game.rooms[0].grow(REACH).has_point(m.global_position) or Shed.around(m.global_position) != null


## Why nothing can be switched on just now, or nothing.
func refuses(m: Node3D) -> String:
	if owed > 0.0:
		return "The power for mining is off until the last bill is paid: %s. Sell some coins in the Miner program, and it pays itself." % Bank.dollars(owed)
	if not reaches(m):
		return "No socket out here. A cord gets %.0f metres out of the garage. A shed has sockets of its own." % REACH
	return ""


## Dollars a second for each watt, just now.
func price() -> float:
	return Mint.POWER * PowerPrice.factor(clock)


## Whatever else hangs on a socket of the garage says in each frame how many watts it draws.
func draw(watts: float) -> void:
	_more += watts


## The machines that mine draw so much, and the others what they have said. It all goes on the meter.
func use(watts: float, delta: float) -> void:
	others = _more
	_more = 0.0
	watts += others
	if watts <= 0.0:
		return
	if not told and watts > others:
		told = true
		main.toast("The meter next to the garage door is running. After every five minutes with something running it makes a power bill. The Miner program shows how much it is so far.", 9.0)
	used += (watts + FAN_WATTS * float(fan)) * price() * delta
	left -= delta
	# A big one comes early, so that it never grows beyond what the player could pay.
	if left <= 0.0 or used > maxf(SMALL, main.bank.money + main.mint.brings() - 1.0):
		bill()


func bill() -> void:
	var sum := snappedf(used, 0.01)
	used = 0.0
	left = EVERY
	if sum < 0.01:
		return
	if main.bank.spend(sum, "electricity"):
		main.toast("Power bill: %s, paid." % Bank.dollars(sum))
		return
	owed += sum  # the printer and the scooter still run when an old one is open
	for m in main.mint.machines():
		m.mining = false
	main.bank.changed.emit()
	main.toast("The power bill is %s, and you have %s. Until it is paid, the power for mining is off. Nothing else happens. Sell some coins in the Miner program, and it pays itself." % [Bank.dollars(owed), Bank.dollars(main.bank.money)], 10.0)


func _settle() -> void:
	if owed > 0.0 and main.bank.money >= owed and main.bank.spend(owed, "electricity"):
		main.toast("Power bill: %s, paid. The power is back on." % Bank.dollars(owed))
		owed = 0.0


# ---- wind

## Degrees that the player's own motors take off a machine they blow at.
func breeze(m: Node3D) -> float:
	var blow := 0.0
	for b: ProtoBoard in main.boards:
		if b.global_position.distance_to(m.global_position) < 0.8:
			for d in b.parts:
				if d.kind == "motor":
					blow += clampf(absf(b.looks.get(d.id, {}).get("level", 0.0)) / 8.0, 0.0, 1.0) * 6.0
	return minf(blow, 12.0)


# ---- noise

## dB one metre from a machine that mines.
func loud(m: Node3D) -> float:
	return LOUD.get(m.model, 0.0) + FANS_UP * main.mint.sweat(m)


## dB at somebody's window.
func heard(who: String) -> float:
	var sum := 0.0
	var window: Vector3 = Neighbourhood.PEOPLE[who].at
	for m: Node3D in main.mint.machines():
		if m.mining and LOUD.has(m.model):
			var db := loud(m) - 20.0 * log(maxf(window.distance_to(m.global_position), 1.0)) / log(10.0)
			var shed := Shed.around(m.global_position)
			sum += pow(10.0, (db - (shed.hush() if shed else WALL if Game.rooms[0].has_point(m.global_position) else 0.0)) / 10.0)
	return maxf(10.0 * log(sum) / log(10.0), 0.0) if sum > 0.0 else 0.0


static func bears(who: String) -> float:
	return BEARS.get(who, BEARS_ALL)


func _listen(delta: float) -> void:
	var hood: Neighbourhood = Neighbourhood.of(main)
	if hood == null:
		return
	for who: String in Neighbourhood.PEOPLE:
		if heard(who) > bears(who):
			_quiet[who] = 0.0
			_angry[who] = _angry.get(who, 0.0) + delta
			if _angry[who] > PATIENCE:
				_angry[who] = -600.0
				hood.remember(who, "noise", true, "Your machines hum all the way to my window.")
				if hood.mood[who] > 0.3:
					hood.feel(who, -0.08)
				hood.say(who, "Something hums over at your garage, and I %s. Could you keep it down? Cool machines are quiet ones." % ("sleep by day" if who == "mo" else "can hear it in my garden"))
		else:
			_angry[who] = minf(_angry.get(who, 0.0), 0.0)
			_quiet[who] = _quiet.get(who, 0.0) + delta
			if _quiet[who] > PATIENCE and hood.grudge(who, "noise"):
				hood.mend(who, "noise", "Then it got quiet again.")
				hood.feel(who, 0.08)
				_angry[who] = 0.0


# ---- every moment

func _process(delta: float) -> void:
	clock += delta
	_spin = lerpf(_spin, 26.0 if fan else 0.0, 1.0 - exp(-delta * 1.5))
	_blades.rotate_object_local(Vector3.BACK, delta * _spin)
	if fan != _hum.playing:
		_hum.playing = fan
	_tick += delta
	if _tick < 0.25:
		return
	_settle()
	_listen(_tick)
	_tick = 0.0
	var got := SwitchBox.in_room(main.boards, Game.rooms[0].has_point)
	keeper = got[0]
	var on: bool = got[1] & SwitchBox.FAN
	if on != fan:
		fan = on
		Sounds.play("click", _blades.global_position)
	for m in main.mint.machines():
		if m.mining and not reaches(m):
			m.mining = false
			main.toast(refuses(m))
	var t: Vector2 = main.mint.totals() + Vector2(0, others)
	var cents := PowerPrice.cents(clock)
	_rate.text = "%d ct" % cents
	_rate.modulate = PowerPrice.color(cents)
	_show.text = "%.0f W\n%s" % [t.y, "%s to pay" % Bank.dollars(owed) if owed > 0.0 else "%s so far" % Bank.dollars(used)]
	_lamp.emission = Color(1.0, 0.15, 0.05) if owed > 0.0 else Color(0.2, 1.0, 0.3)
	_lamp.emission_energy_multiplier = 2.5 if owed > 0.0 or t.y > 0.0 else 0.0
	_draw_cord()


# ---- looks

func _build() -> void:
	var here := Node3D.new()
	here.position = AT
	here.rotation.y = PI / 2  # its front looks into the garage
	main.world.add_child(here)
	var frame := MeshKit.mat(Color(0.82, 0.82, 0.79), 0.5)
	var dark := MeshKit.mat(Color(0.13, 0.14, 0.15), 0.5, 0.3)
	var steel := MeshKit.mat(Color(0.7, 0.71, 0.73), 0.35, 0.8)
	# The fan, high up, and its flaps outside.
	var up := Vector3(-0.35, 2.2, 0.025)
	MeshKit.box(here, Vector3(0.5, 0.5, 0.05), frame, up)
	MeshKit.cyl(here, 0.22, 0.03, dark, up + Vector3(0, 0, 0.02), Vector3(90, 0, 0), -1, 32)
	_blades.position = up + Vector3(0, 0, 0.055)
	here.add_child(_blades)
	for k in 5:
		var arm := Node3D.new()
		arm.rotation.z = TAU * k / 5
		_blades.add_child(arm)
		MeshKit.box(arm, Vector3(0.09, 0.175, 0.004), steel, Vector3(0, 0.11, 0), Vector3(0, 28, 0))
	MeshKit.cyl(_blades, 0.032, 0.04, dark, Vector3.ZERO, Vector3(90, 0, 0))
	for k in 6:
		MeshKit.box(here, Vector3(0.48, 0.07, 0.01), frame, up + Vector3(0, 0.2 - k * 0.08, -0.33), Vector3(-25, 0, 0))
	_hum = AudioStreamPlayer3D.new()
	_hum.stream = Sounds.fan()
	_hum.volume_db = -20.0
	_hum.unit_size = 1.6
	_hum.max_distance = 16.0
	_blades.add_child(_hum)
	# Its socket, and the meter.
	var socket := Vector3(-0.35, 1.45, 0.02)
	MeshKit.slab(here, Vector3(0.11, 0.11, 0.035), 0.008, frame, socket - Vector3(0, 0.055, 0))
	MeshKit.cyl(here, 0.024, 0.004, dark, socket + Vector3(0, 0, 0.018), Vector3(90, 0, 0))
	MeshKit.label(here, "FAN", socket + Vector3(0, -0.085, 0.0), 24.0, Color(0.92, 0.92, 0.88), Vector3.ZERO)
	MeshKit.add(here, MeshKit.tube(PackedVector3Array([socket + Vector3(0, 0.05, -0.01), up - Vector3(0, 0.24, 0.02)]), 0.007), frame)
	var box := Vector3(0.3, 1.5, 0.05)
	MeshKit.box(here, Vector3(0.24, 0.34, 0.1), MeshKit.mat(Color(0.42, 0.45, 0.48), 0.45, 0.2), box)
	MeshKit.box(here, Vector3(0.19, 0.13, 0.004), MeshKit.mat(Color(0.03, 0.06, 0.04), 0.25), box + Vector3(0, 0.07, 0.051))
	_show = MeshKit.label(here, "0 W", box + Vector3(0, 0.046, 0.054), 23.0, Color(0.5, 1.0, 0.6), Vector3.ZERO)
	_rate = MeshKit.label(here, "", box + Vector3(0, 0.11, 0.054), 34.0, Color.WHITE, Vector3.ZERO)
	smart = SmartMeter.new(self)
	here.add_child(smart)
	MeshKit.label(here, "POWER METER", box + Vector3(0, -0.02, 0.052), 15.0, Color(0.85, 0.85, 0.85), Vector3.ZERO)
	_lamp = MeshKit.mat(Color(0.1, 0.12, 0.1), 0.3).duplicate()
	_lamp.emission_enabled = true
	MeshKit.cyl(here, 0.008, 0.006, _lamp, box + Vector3(0, -0.09, 0.052), Vector3(90, 0, 0))
	main.world.add_child(_cords)
	Usable.make(here, "power meter", "read it", Vector3(0.26, 0.36, 0.14), box, func():
		main.toast(_reading(), 9.0))
	Usable.make(here, "fan in the wall", "how does it run?", Vector3(0.5, 0.95, 0.12), Vector3(-0.35, 1.95, 0.05), func():
		main.toast("It blows the heat out, and waits for something to switch it. Put a board with a switch box anywhere in the garage: FAN HIGH runs it. The ready-made board \"Thermostat\" with the sketch \"thermostat\" does so when it gets warm.", 11.0))


func _reading() -> String:
	if owed > 0.0:
		return refuses(main.laptop)
	var t: Vector2 = main.mint.totals() + Vector2(0, others)
	return "%.0f W just now. That is %s a minute, and %s since the last bill. Power costs %s" % [t.y, Bank.dollars(t.y * price() * 60.0), Bank.dollars(used), PowerPrice.words(clock)]


func _draw_cord() -> void:
	var now := [keeper.global_transform, keeper.held] if keeper else []
	if now == _corded:
		return
	_corded = now
	for c in _cords.get_children():
		c.queue_free()
	if keeper and not keeper.held:
		SwitchBox.cord(_cords, keeper.global_position + Vector3(0, 0.02, 0), AT + Vector3(0.04, 1.45, 0.35), Color(0.1, 0.1, 0.11))
