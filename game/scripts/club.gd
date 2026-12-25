class_name Club
## The rocket club: it keeps a log of flights and gives out badges, which open up its motors.

const NAME := "Skyward Rocket Club"
const SOFT := 9.0  ## metres a second: what counts as a soft landing
const BADGES := [
	{"name": "Bottle badge", "ask": "Send a bottle rocket up to 40 m and bring it back on its parachute.", "prize": 25.0, "opens": "Motors A8, B6 and C6, the 25 mm tube, and the launch rail"},
	{"name": "Motor badge", "ask": "Send a rocket with a motor up to 100 m and bring it back on its parachute.", "prize": 40.0, "opens": "Motors D12 and E12, and the 41 mm tube"},
	{"name": "High flyer badge", "ask": "Send a rocket of two or more stages up to 150 m and bring the top one back on its parachute.", "prize": 75.0, "opens": "Motors F15 and G80, and the 66 mm tube"},
]


## Does this flight earn the badge after the ones there are?
static func earns(badges: int, f: Dictionary) -> bool:
	if not f.chute or f.speed > SOFT:
		return false
	match badges:
		0: return f.height >= 40.0 and f.motors.is_empty()
		1: return f.height >= 100.0 and not f.motors.is_empty()
		2: return f.height >= 150.0 and f.stages > 1
	return false


## Writes a flight into the log. Returns what the club has to say about it, often nothing.
static func enter(bank: Bank, f: Dictionary) -> String:
	var best := highest(bank)
	bank.flights.append(f)
	if bank.flights.size() > 200:  # the log keeps the highest one for ever
		var drop := 0 if bank.flights[0].height < best else 1
		bank.flights.remove_at(drop)
	if earns(bank.badges, f):
		var b: Dictionary = BADGES[bank.badges]
		bank.badges += 1
		bank.earn(b.prize, NAME)
		return "The %s gives you the %s and %s. New in the Parts Bin: %s." % [NAME, b.name, Bank.dollars(b.prize), b.opens]
	if best > 0.0 and f.height > best:
		return "Your highest flight so far!"
	return ""


static func highest(bank: Bank) -> float:
	var top := 0.0
	for f in bank.flights:
		top = maxf(top, f.height)
	return top


## Why something isn't for sale yet; empty when it is.
static func locked(bank: Bank, goods: String) -> String:
	var need: int = Rocketry.info(goods).get("level", 0)
	return "" if bank.free_parts or bank.badges >= need else "Needs the %s" % BADGES[need - 1].name
