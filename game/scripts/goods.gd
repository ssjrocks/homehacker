class_name Goods
## Everything the shop sells: the parts of Parts.SHELVES, and the machines listed here.

## hash is in megahashes a second, lens is how good its webcam is (ads pay that many times as much).
const MACHINES := {
	"laptop": {
		"name": "Your old laptop", "form": "laptop", "wide": 0.345, "shell": Color(0.16, 0.17, 0.19), "hash": 1.2, "watts": 40, "lens": 1.0, "mass": 1.6,
	},
	"laptop_silver": {
		"name": "Cirrus 14 laptop", "price": 240.0, "form": "laptop", "wide": 0.375, "shell": Color(0.62, 0.64, 0.67), "hash": 7.0, "watts": 80, "lens": 1.5, "mass": 1.4,
		"about": "A second laptop: leave one at the launch pad. Its sharper webcam makes better videos, which earn half as much again.",
	},
	"desktop": {
		"name": "Brick desktop PC", "price": 320.0, "form": "desktop", "wide": 0.56, "shell": Color(0.09, 0.095, 0.105), "hash": 26.0, "watts": 330, "lens": 1.5, "mass": 9.0,
		"about": "A big screen for the bench, and a graphics card that can mine coins while you solder.",
	},
	"workstation": {
		"name": "Anvil workstation", "price": 950.0, "form": "desktop", "wide": 0.68, "shell": Color(0.75, 0.33, 0.08), "hash": 150.0, "watts": 800, "lens": 2.0, "mass": 16.0,
		"about": "Two graphics cards, a huge screen and the best webcam there is: videos earn twice as much.",
	},
	"miner_stick": {
		"name": "USB miner stick", "price": 35.0, "form": "stick", "hash": 11.0, "watts": 12, "mass": 0.12,
		"about": "The cheapest way to start mining. Put it down anywhere and switch it on.",
	},
	"miner_box": {
		"name": "Hashbox S1", "price": 180.0, "form": "box", "hash": 52.0, "watts": 420, "mass": 5.0,
		"about": "Does one thing, and does it loudly: mining coins. It also keeps the garage warm.",
	},
	"miner_rig": {
		"name": "Mining rig, six cards", "price": 640.0, "form": "rig", "hash": 195.0, "watts": 1250, "mass": 14.0,
		"about": "Six graphics cards in an open frame. Watch the electricity bill, and the thermometer.",
	},
}
const SHELVES := {
	"Computers": ["laptop_silver", "desktop", "workstation"],
	"Mining": ["miner_stick", "miner_box", "miner_rig"],
}


static func known(goods: String) -> bool:
	return Parts.INFO.has(goods) or MACHINES.has(goods)


static func is_machine(goods: String) -> bool:
	return MACHINES.has(goods)


static func title(goods: String) -> String:
	return MACHINES[goods].name if MACHINES.has(goods) else Parts.INFO[goods].name


static func about(goods: String) -> String:
	return MACHINES[goods].get("about", "") if MACHINES.has(goods) else Parts.INFO[goods].about


## Dollars for one pack.
static func price(goods: String) -> float:
	return MACHINES[goods].get("price", 0.0) if MACHINES.has(goods) else Parts.pack(goods)[0]


## How many there are in a pack.
static func pack(goods: String) -> int:
	return 1 if MACHINES.has(goods) else Parts.pack(goods)[1]


## The shop's shelves in order: name to goods.
static func shelves() -> Dictionary:
	var out := {}
	for s in Parts.SHELVES:
		out[s] = Parts.SHELVES[s].keys()
	out.merge(SHELVES)
	return out


## "2 x LED, 1 x BMP280 barometer"
static func list(goods: Dictionary) -> String:
	return ", ".join(goods.keys().map(func(g): return "%d x %s" % [goods[g], title(g)]))
