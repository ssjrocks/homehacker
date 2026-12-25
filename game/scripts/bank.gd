class_name Bank
extends RefCounted
## What the player owns: money, the parts in the drawers, orders on their way, videos and coins.

signal changed
signal moved(amount: float, why: String)  ## money came in or went out

const START := 100.0
const DRAWERS := {"esp32c3": 1, "resistor": 20, "led": 10, "button": 2, "capacitor": 5, "pot": 1, "buzzer": 1}
const DELIVERY := 40.0  ## seconds from the order to the door
const BOARDS := 80.0  ## and for circuit boards, which have to be made first

var money := START
var stock := DRAWERS.duplicate()
var free_parts := false  ## the sandbox switch: every part, as many as you like
var basket := {}  ## goods to packs
var orders: Array = []  ## of {goods, left}
var videos: Array = []  ## of {id, title, subject, seconds, seen, lens, earned (0 until uploaded), views}
var coins := 0.0
var designs := {}  ## rockets the player has saved, by name
var flights: Array = []  ## the rocket club's log
var badges := 0  ## how many of Club.BADGES the player has


func earn(amount: float, why: String) -> void:
	money += amount
	moved.emit(amount, why)
	changed.emit()


func spend(amount: float, why: String) -> bool:
	if amount > money + 0.004:
		return false
	money = maxf(money - amount, 0.0)
	moved.emit(-amount, why)
	changed.emit()
	return true


static func dollars(v: float) -> String:
	return "%s$%.2f" % ["-" if v < -0.004 else "", absf(v)]


# ---- the drawers

func count(kind: String) -> int:
	return int(stock.get(kind, 0))


func has(kind: String, n := 1) -> bool:
	return free_parts or Rocketry.is_free(kind) or count(kind) >= n


func take(kind: String, n := 1) -> void:
	if not free_parts and not Rocketry.is_free(kind):
		stock[kind] = maxi(count(kind) - n, 0)
		changed.emit()


func give(kind: String, n := 1) -> void:
	if not free_parts and not Rocketry.is_free(kind):
		stock[kind] = count(kind) + n
		changed.emit()


## What is missing for a list of parts, as kind to number.
func missing(parts: Array) -> Dictionary:
	var need := {}
	for d in parts:
		need[Parts.drawer(d)] = need.get(Parts.drawer(d), 0) + 1
	var out := {}
	for k in need:
		if not has(k, need[k]):
			out[k] = need[k] - count(k)
	return out


## How many are missing, for needs given as kind to number.
func short_of(need: Dictionary) -> Dictionary:
	var out := {}
	for k in need:
		if need[k] > 0 and not has(k, need[k]):
			out[k] = need[k] - count(k)
	return out


# ---- the shop

func put_in_basket(goods: String, packs := 1) -> void:
	var n: int = basket.get(goods, 0) + packs
	if n > 0:
		basket[goods] = n
	else:
		basket.erase(goods)
	changed.emit()


## Puts enough packs in the basket for the parts that are missing.
func want(need: Dictionary) -> void:
	for k in need:
		put_in_basket(k, ceili(float(need[k]) / Goods.pack(k)))


func basket_total() -> float:
	var sum := 0.0
	for g in basket:
		sum += Goods.price(g) * basket[g]
	return sum


## Pays for the basket and sends it on its way. False when there isn't enough money.
func order() -> bool:
	if basket.is_empty() or not spend(basket_total(), "Parts Bin"):
		return false
	orders.append({"goods": basket, "left": DELIVERY})
	basket = {}
	changed.emit()
	return true


## Has boards made of a design, as it is now. They are paid for already.
func order_boards(design: Dictionary, count: int) -> void:
	orders.append({"goods": {Pcb.freeze(design): count}, "left": BOARDS})
	changed.emit()


## Orders that have arrived in the last `delta` seconds, each as goods to packs.
func arrivals(delta: float) -> Array:
	var out := []
	for o in orders:
		o.left -= delta
		if o.left <= 0.0:
			out.append(o.goods)
	if out:
		orders = orders.filter(func(o): return o.left > 0.0)
		changed.emit()
	return out


# ---- videos

## What the ads on a video bring in: a little for its length, more for what there is to see in it,
## less when the channel has shown the same thing before. On board a rocket, height counts as well.
func worth(v: Dictionary) -> float:
	var sum: float = 0.25 + 0.015 * v.seconds
	for what in v.seen:
		sum += v.seen[what]
	if v.seen.has("onboard"):
		sum += Channel.HEIGHT * sqrt(v.get("high", 0.0))
	var before := videos.filter(func(o): return o.earned > 0.0 and o.subject == v.subject).size()
	return maxf(snappedf(sum * v.lens * maxf(1.0 / (1.0 + 0.35 * before), 0.25), 0.01), 0.1)


func waiting() -> Array:
	return videos.filter(func(v): return v.earned <= 0.0)


## Uploads every video that isn't online yet, and pays for each. Returns what they brought in.
func upload_all() -> float:
	var sum := 0.0
	for v in waiting():
		v.earned = worth(v)
		v.views = roundi(v.earned * randf_range(260.0, 420.0))
		sum += v.earned
	if sum > 0.0:
		earn(sum, "TinkerTube")
	return sum


# ---- saving

func to_save() -> Dictionary:
	return {"money": money, "stock": stock, "free_parts": free_parts, "basket": basket, "orders": orders, "videos": videos, "coins": coins,
		"designs": designs, "flights": flights, "badges": badges, "circuits": Pcb.frozen}


func from_save(s: Dictionary) -> void:
	Pcb.frozen = s.get("circuits", {})
	money = s.get("money", START)
	free_parts = s.get("free_parts", false)
	coins = s.get("coins", 0.0)
	videos = s.get("videos", [])
	designs = s.get("designs", {})
	flights = s.get("flights", [])
	badges = int(s.get("badges", 0))
	stock = _whole(s.get("stock", DRAWERS))
	basket = _whole(s.get("basket", {}))
	orders = s.get("orders", [])
	for o in orders:
		o.goods = _whole(o.goods)
	changed.emit()


## JSON only knows floats, and a later version may not know every kind any more.
static func _whole(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		if Goods.known(k):
			out[k] = int(d[k])
	return out
