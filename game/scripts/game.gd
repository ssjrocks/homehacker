class_name Game
## Facts shared by everything: the house Wi-Fi, the weather, the clock.

const WIFI_SSID := "garage"
const WIFI_PASSWORD := "solderfumes"

static var temperature := 19.0
static var clock := 13.0 * 3600.0  ## seconds since midnight
static var wind := Vector3(1.2, 0, 0.5)
## Inside of the garage, for whether a GPS can see the sky.
static var indoors := AABB(Vector3(-3.6, -0.1, -3.1), Vector3(7.2, 3.2, 6.2))


static func open_sky(p: Vector3) -> bool:
	return not indoors.has_point(p)
