class_name PowerPrice
extends RefCounted
## What electricity costs just now. Like the real thing it follows from who needs it: little at night, everybody in the
## evening, and at noon there is sun on the roofs. A day of prices goes by in eight minutes. On average it costs
## exactly what it always did (Mint.POWER).

const HOUR := 20.0  ## seconds that one of the 24 prices lasts
const NORMAL := 30.0  ## cents: the average, for which Mint.POWER stands
const HOURS := [0.4, 0.35, 0.35, 0.35, 0.4, 0.6, 1.0, 1.5, 1.5, 1.1, 0.9, 0.7, 0.5, 0.5, 0.6, 0.9, 1.3, 2.4, 2.8, 2.4, 1.5, 0.9, 0.6, 0.45]
const START := 9.5 * HOUR  ## a new garage begins in the morning, at a usual price
const CHEAP := 24  ## cents: green up to here
const DEAR := 40  ## and red from here


## Cents at a moment, in seconds since the first day began. No two days are quite the same.
static func cents(at: float) -> int:
	var hour := int(at / HOUR)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(hour)
	return roundi(NORMAL * HOURS[hour % 24] * rng.randf_range(0.88, 1.12))


## How many times the usual price that is.
static func factor(at: float) -> float:
	return cents(at) / NORMAL


## The prices of the next hours, the running one first. They are fixed a day ahead, as in reality.
static func ahead(at: float, hours := 24) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in hours:
		out.append(cents(at + i * HOUR))
	return out


## Seconds until the cheapest of the next 24 hours begins, and what it costs then.
static func cheapest(at: float) -> Vector2:
	var all := ahead(at)
	var best := 0
	for i in all.size():
		if all[i] < all[best]:
			best = i
	return Vector2(maxf(best * HOUR - fmod(at, HOUR), 0.0), all[best])


static func color(price: int) -> Color:
	return Color(0.35, 0.78, 0.42) if price <= CHEAP else Color(0.95, 0.42, 0.25) if price >= DEAR else Color(0.85, 0.75, 0.35)


## For a line of text: "31 cents just now, about the usual. Cheapest in 2:20, at 10 cents."
static func words(at: float) -> String:
	var now := cents(at)
	var low := cheapest(at)
	return "%d cents just now, %s. %s" % [now, "cheap" if now <= CHEAP else "dear" if now >= DEAR else "about the usual",
		"It won't get cheaper today." if low.x == 0.0 else "Cheapest in %d:%02d, at %d cents." % [int(low.x) / 60, int(low.x) % 60, low.y]]
