class_name Mint
extends Node
## Mining: machines turn electricity into garagecoins, and the coin's price goes up and down.
## Coins and prices are invented; nothing here has to do with real money.

const PER_HASH := 0.02 / 60.0  ## coins a second for each megahash a second
const POWER := 0.0018 / 60.0  ## dollars a second for each watt
const FAIR := 5.0  ## the price the coin keeps coming back to
const STEP := 4.0  ## seconds between two prices
const HOT := 42.0  ## degrees in the garage at which machines slow down to save themselves

var main: Node
var price := FAIR
var history := PackedFloat64Array()
var _tick := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	for i in 90:
		_move()


func _move() -> void:
	price *= exp(_rng.randfn() * 0.035 + (log(FAIR) - log(price)) * 0.02)
	price = clampf(price, FAIR * 0.3, FAIR * 3.5)
	history.append(price)
	if history.size() > 180:
		history = history.slice(history.size() - 180)


## Every machine in the world that can mine.
func machines() -> Array:
	return main.computers + main.miners


static func spec(m: Node) -> Dictionary:
	return Scrap.it.pcs.spec(m) if m.model == "monitor" else Goods.MACHINES[m.model]


func toggle(m: Node) -> void:
	if not m.mining and main.bank.money <= 0.0:
		main.toast("You can't pay the electricity. Sell some coins or upload a video first.")
		return
	m.mining = not m.mining
	main.bank.changed.emit()


func too_hot() -> bool:
	return Game.temperature + Game.garage_heat > HOT


## Megahashes a second and watts of everything that is on.
func totals() -> Vector2:
	var t := Vector2.ZERO
	for m in machines():
		if m.mining:
			t += Vector2(spec(m).hash * (0.5 if too_hot() else 1.0), spec(m).watts)
	return t


func _process(delta: float) -> void:
	var t := totals()
	var bank: Bank = main.bank
	if t.y > 0.0:
		bank.coins += t.x * PER_HASH * delta
		bank.money -= t.y * POWER * delta
		if bank.money <= 0.0:
			bank.money = 0.0
			for m in machines():
				m.mining = false
			main.toast("Your money is gone, so the power for mining is off. Your coins are safe: sell some in the Miner program.", 8.0)
			bank.changed.emit()
	# Whatever a machine draws ends up as heat in the garage, and leaves through the open door.
	var hot := 0.0
	for m in machines():
		if m.mining and Game.rooms[0].has_point(m.global_position):
			hot += spec(m).watts * 0.0085
	Game.garage_heat = lerpf(Game.garage_heat, hot, 1.0 - exp(-delta / 45.0))
	_tick += delta
	if _tick > STEP:
		_tick -= STEP
		_move()
		if too_hot():
			for m in machines():
				if m.mining and spec(m).watts > 300:
					Game.puff(m.global_position + Vector3(0, 0.3, 0), 400.0)  # a smoke sensor notices


func sell() -> float:
	var bank: Bank = main.bank
	var sum := snappedf(bank.coins * price, 0.01)
	if sum < 0.01:
		return 0.0
	bank.coins = 0.0
	bank.earn(sum, "garagecoins")
	return sum
