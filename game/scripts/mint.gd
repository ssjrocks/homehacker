class_name Mint
extends Node
## Mining: machines turn electricity into garagecoins, and the coin's price goes up and down.
## Coins and prices are invented; nothing here has to do with real money.

const PER_HASH := 0.02 / 60.0  ## coins a second for each megahash a second
const POWER := 0.0018 / 60.0  ## dollars a second for each watt
const FAIR := 5.0  ## the price the coin keeps coming back to
const STEP := 4.0  ## seconds between two prices
const WARM := 33.0  ## degrees around a machine up to which it runs at full speed
const HOT := 50.0  ## and from here on it only crawls, to save itself
const CRAWL := 0.4
const DEPTH := 300.0  ## coins sold at once that push the price down to a third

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
	var why: String = power().refuses(m)
	if not m.mining and why:
		main.toast(why, 8.0)
		main.bank.changed.emit()
		return
	m.mining = not m.mining
	main.bank.changed.emit()


func power() -> Power:
	return Power.of(main)


## How much a machine suffers from the heat around it, from 0 to 1.
func sweat(m: Node3D) -> float:
	return clampf((Game.air(m.global_position) - power().breeze(m) - WARM) / (HOT - WARM), 0.0, 1.0)


## How fast it mines, and what it draws: a slow one needs less.
func speed(m: Node3D) -> float:
	return lerpf(1.0, CRAWL, sweat(m))


func watts(m: Node3D) -> float:
	return spec(m).watts * (0.5 + 0.5 * speed(m))


## Megahashes a second and watts of everything that is on.
func totals() -> Vector2:
	var t := Vector2.ZERO
	for m in machines():
		if m.mining:
			t += Vector2(spec(m).hash * speed(m), watts(m))
	return t


func _process(delta: float) -> void:
	var t := totals()
	var bank: Bank = main.bank
	bank.coins += t.x * PER_HASH * delta
	power().use(t.y, delta)
	# Whatever a machine draws ends up as heat in the garage, and leaves through the open door and the fan.
	var hot := 0.0
	for m in machines():
		if m.mining and Game.rooms[0].has_point(m.global_position):
			hot += watts(m) * 0.0085
	var fan := power().fan.on
	Game.garage_heat = lerpf(Game.garage_heat, hot * (WallFan.LEAVES if fan else 1.0), 1.0 - exp(-delta / (25.0 if fan else 45.0)))
	_tick += delta
	if _tick > STEP:
		_tick -= STEP
		_move()
		for m in machines():
			if m.mining and spec(m).watts > 300 and sweat(m) > 0.5:
				Game.puff(m.global_position + Vector3(0, 0.3, 0), 400.0)  # a smoke sensor notices


## What so many coins bring, by default all there are: every coin that is sold makes the next one a little cheaper.
func brings(coins := -1.0) -> float:
	return price * DEPTH * (1.0 - exp(-(coins if coins >= 0.0 else main.bank.coins) / DEPTH))


func sell(coins := INF) -> float:
	var bank: Bank = main.bank
	coins = minf(coins, bank.coins)
	var sum := snappedf(brings(coins), 0.01)
	if sum < 0.01:
		return 0.0
	bank.coins -= coins
	price = maxf(price * exp(-coins / DEPTH), FAIR * 0.3)
	bank.earn(sum, "garagecoins")
	return sum
