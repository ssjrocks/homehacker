class_name Game
## Facts shared by everything: the house Wi-Fi, the weather, the clock, who is walking where.

const WIFI_SSID := "garage"
const WIFI_PASSWORD := "solderfumes"

static var temperature := 19.0
static var clock := 13.0 * 3600.0  ## seconds since midnight
static var wind := Vector3(1.2, 0, 0.5)  ## at the height of the windsock; it turns and comes and goes
## Insides, for whether a GPS can see the sky and how light it is. The garage comes first.
static var rooms: Array[AABB] = [AABB(Vector3(-3.6, -0.1, -3.1), Vector3(7.2, 3.2, 6.2))]
## Degrees the garage is warmer than outside, from machines that run hot.
static var garage_heat := 0.0
static var walker := Vector3.INF  ## where the player's feet are
static var walk_speed := 0.0
static var strip_light := 1.0  ## the garage's, 0 when it is off. A home box runs all three, see contraptions/home.gd
static var door_open := 1.0
static var blind_up := 1.0
static var lamps: Array[Node3D] = []  ## work lights that are on

static var _smoke: Array = []  ## of [where, parts per million, when]


## The wind changes within minutes: mostly a breeze from the west, now and then nearly calm or quite
## fresh. `t` is in seconds.
static func blow(t: float) -> void:
	var speed := 1.4 + 0.7 * sin(t / 47.0) + 0.45 * sin(t / 19.0 + 1.0) + 0.25 * sin(t / 7.3 + 2.0)
	var way := 0.4 + 0.7 * sin(t / 83.0 + 0.5) + 0.3 * sin(t / 23.0)
	wind = Vector3(cos(way), 0, sin(way)) * maxf(speed, 0.15)


static func open_sky(p: Vector3) -> bool:
	return not rooms.any(func(r): return r.has_point(p))


## Places with an air of their own, such as a greenhouse: nodes with has_point(p), and warm, damp and soil.
static var climates: Array[Node3D] = []


static func climate(p: Vector3) -> Node3D:
	for c in climates:
		if c.has_point(p):
			return c
	return null


## Whatever else runs about: nodes with a `speed` in metres a second.
static var creatures: Array[Node3D] = []


## Whether something small and warm moves close by. A motion sensor sees it from four metres.
static func prowls(p: Vector3) -> bool:
	return creatures.any(func(c): return c.speed > 0.2 and c.global_position.distance_to(p) < 4.0)


## Warmth of the air at a place.
static func air(p: Vector3) -> float:
	var c := climate(p)
	if c:
		return c.warm
	return temperature + (garage_heat if rooms[0].has_point(p) else 0.0)


## Light at a place in lux: a sunny field, or a garage with its door open.
static func light(p: Vector3) -> float:
	var lux := 0.0
	for l in lamps:
		var way := p - (l.global_position + l.global_basis.y * 1.5)
		lux += 6000.0 * maxf(way.normalized().dot(l.global_basis.z), 0.0) / (0.4 + way.length_squared())
	if open_sky(p):
		return 30000.0 + lux
	var shed := Shed.around(p)
	if shed:
		return shed.light(p) + lux
	return 290.0 * strip_light + 60.0 * blind_up + 2500.0 * door_open * exp(-maxf(rooms[0].end.z - p.z, 0.0) / 0.9) + lux


static func puff(at: Vector3, ppm: float) -> void:
	_smoke.append([at, ppm, Time.get_ticks_msec() / 1000.0])


## Smoke in the air at a place, in parts per million. It spreads and is gone after a minute or so.
static func smoke(at: Vector3) -> float:
	var now := Time.get_ticks_msec() / 1000.0
	_smoke = _smoke.filter(func(s): return now - s[2] < 90.0)
	var sum := 0.0
	for s in _smoke:
		sum += s[1] * exp(-(now - s[2]) / 18.0) / (1.0 + at.distance_squared_to(s[0]) * 1.5)
	return sum
