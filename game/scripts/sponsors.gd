class_name Sponsors
extends RefCounted
## Made-up companies that like what a channel shows. One writes a letter, sends parts when the player says
## yes, and pays extra for the next video that shows what it cares about.

const OPEN := 2  ## deals at the same time, at most
## `likes` is what has to be in `after` videos before it writes, `wants` what the next one has to show.
const LIST := {
	"Altimo Sensors": {"likes": "onboard", "after": 1, "gift": {"bmp280": 1, "mpu6050": 1}, "wants": "onboard", "pays": 8.0,
		"letter": "We watched your rocket film with the whole office. How high was that, exactly? We make height sensors and motion sensors, and yours should carry one of each."},
	"Fizzwell Lemonade": {"likes": "launch", "after": 2, "gift": {"bottle_1": 2, "bottle_15": 1}, "wants": "launch", "pays": 5.0,
		"letter": "Somebody told us what people do with our bottles, and we can't stop laughing. Here are a few empty ones. Please send them up."},
	"Featherfall Parachutes": {"likes": "parachute", "after": 2, "gift": {"chute_100": 1}, "wants": "parachute", "pays": 5.0,
		"letter": "A soft landing is a beautiful thing. We would like you to try a real one, made of nylon and a metre wide."},
	"Thumbcam": {"likes": "onboard", "after": 3, "gift": {"cam_action": 1}, "wants": "crash", "pays": 10.0,
		"letter": "You strap cameras to rockets, we build cameras that survive it. Take another one and be as rough as you like. We would love to see it come down hard."},
	"Ember Motors": {"likes": "motor", "after": 2, "gift": {"motor_c6": 1}, "wants": "motor", "pays": 8.0,
		"letter": "Nice flying! You handle our motors with care, so here are more of them."},
	"Grindle and Daughters Steel": {"likes": "fight", "after": 1, "gift": {"disc_90": 1, "plate_steel": 1}, "wants": "fight", "pays": 8.0,
		"letter": "We cut steel all day, and nobody ever films it. Then we saw your robots. Here are a disc and a plate from our workshop. Please bend them for us."},
	"The Spare Chip Fund": {"likes": "smoke", "after": 1, "gift": {"esp32c3": 1}, "wants": "board", "pays": 2.0,
		"letter": "We saw the smoke, and we are sorry for your loss. Please accept this replacement, and show us that it lives."},
	"Small Screens": {"likes": "display", "after": 1, "gift": {"oled": 1, "tft": 1}, "wants": "display", "pays": 4.0,
		"letter": "Your display made our day. We have a small one and a colourful one for you. What will you show on them?"},
	"Blink Brothers": {"likes": "lights", "after": 2, "gift": {"ws2812": 1, "rgbled": 1}, "wants": "lights", "pays": 4.0,
		"letter": "One LED is nice, but have you tried all the colours? Have some of ours, and let them shine."},
	"Servo Sam": {"likes": "motion", "after": 1, "gift": {"servo": 2}, "wants": "motion", "pays": 4.0,
		"letter": "Things that move are the best things. I had two of these lying around, and they are yours."},
}

var main: Node
var deals := {}  ## what became of each company: "asked", "yes", "no" or "done"


## The company that waits for an answer, or "".
func asking() -> String:
	var k: Variant = deals.find_key("asked")
	return k if k else ""


## Those that wait for a video.
func waiting() -> Array:
	return deals.keys().filter(func(k): return deals[k] == "yes" and LIST.has(k))


func answer(yes: bool) -> void:
	var who := asking()
	if who == "":
		return
	deals[who] = "yes" if yes else "no"
	if yes:
		main.bank.orders.append({"goods": LIST[who].gift.duplicate(), "left": Bank.DELIVERY})
	main.bank.changed.emit()


## What a gift is, in words.
static func gift(who: String) -> String:
	var out := []
	for g in LIST[who].gift:
		var n: int = LIST[who].gift[g]
		out.append(("%d × " % n if n > 1 else "") + Goods.title(g))
	return ", ".join(out)


## A video has gone online: whoever waited for it pays, and somebody new may write.
func online(v: Dictionary) -> void:
	for who in waiting():
		if v.seen.has(LIST[who].wants):
			deals[who] = "done"
			v.why.append(["from " + who, LIST[who].pays])
			v.earned += LIST[who].pays
			main.bank.earn(LIST[who].pays, who)
	if asking() or waiting().size() >= OPEN:
		return
	for who in LIST:
		var s: Dictionary = LIST[who]
		if not deals.has(who) and v.seen.has(s.likes) and main.bank.videos.filter(func(o): return o.earned > 0.0 and o.seen.has(s.likes)).size() >= s.after:
			deals[who] = "asked"
			main.toast("%s has written to your channel. The letter is on TinkerTube." % who, 8.0)
			main.bank.changed.emit()
			return
