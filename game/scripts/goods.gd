class_name Goods
## Everything the shop sells: the parts of Parts.SHELVES, and the machines, furniture, cables and
## cameras listed here.

## hash is in megahashes a second, lens is how good its webcam is (ads pay that many times as much).
const MACHINES := {
	"laptop": {
		"name": "Your old laptop", "form": "laptop", "wide": 0.345, "shell": Color(0.16, 0.17, 0.19), "hash": 1.2, "watts": 40, "lens": 1.0, "mass": 1.6,
	},
	"laptop_silver": {
		"name": "Cirrus 14 laptop", "price": 240.0, "form": "laptop", "wide": 0.375, "shell": Color(0.62, 0.64, 0.67), "hash": 7.0, "watts": 80, "lens": 1.5, "mass": 1.4,
		"about": "A second laptop: leave one at the launch pad. Its sharper webcam makes better videos, which earn half as much again.",
	},
	"laptop_slate": {
		"name": "Norvik Slate 14, mended by you", "form": "laptop", "wide": 0.355, "shell": Color(0.17, 0.19, 0.22), "hash": 4.0, "watts": 60, "lens": 1.2, "mass": 2.1,
	},
	"desktop": {
		"name": "Brick desktop PC", "price": 320.0, "form": "desktop", "wide": 0.56, "shell": Color(0.09, 0.095, 0.105), "hash": 26.0, "watts": 330, "lens": 1.5, "mass": 9.0,
		"about": "A big screen for the bench, and a graphics card that can mine coins while you solder.",
	},
	"workstation": {
		"name": "Anvil workstation", "price": 950.0, "form": "desktop", "wide": 0.68, "shell": Color(0.75, 0.33, 0.08), "hash": 150.0, "watts": 800, "lens": 2.0, "mass": 16.0,
		"about": "Two graphics cards, a huge screen and the best webcam there is: videos earn twice as much.",
	},
	"monitor": {
		"name": "Flat screen with keyboard", "price": 55.0, "form": "monitor", "wide": 0.50, "shell": Color(0.09, 0.095, 0.105), "hash": 0.0, "watts": 25, "lens": 1.0, "mass": 3.4,
		"about": "For a PC that you have put together from parts: it plugs itself into one that runs and stands close by. A PC can have several.",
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
## tall is the height of the top, box the size of the flat pack it comes in.
const FURNITURE := {
	"table_fold": {
		"name": "Folding table", "price": 25.0, "mass": 7.0, "box": Vector3(0.66, 0.1, 0.64),
		"about": "Light, quick to put up, and just right as a field desk next to the launch pad.",
	},
	"bench_work": {
		"name": "Pine workbench", "price": 75.0, "mass": 32.0, "box": Vector3(1.0, 0.16, 0.5),
		"about": "As high as the bench in the garage, with a shelf below. Build outside when the sun is out.",
	},
	"bench_steel": {
		"name": "Steel workbench with drawers", "price": 180.0, "mass": 58.0, "box": Vector3(1.05, 0.22, 0.55),
		"about": "Two metres of steel frame, a thick top, a pegboard at the back and four drawers.",
	},
	"bench_long": {
		"name": "Electronics bench", "price": 140.0, "mass": 74.0, "box": Vector3(1.35, 0.24, 0.55),
		"about": "2.6 metres with ten drawers, a mat, a lamp and piles of blank protoboards, like the bench in the garage. Makes a shed a place to solder in.",
	},
	"rack": {
		"name": "Rack for rockets and boards", "price": 65.0, "mass": 36.0, "box": Vector3(1.0, 0.18, 0.46),
		"about": "Four rockets stand in it, and ten boards lean on tilted shelves where you can see their displays. E puts one in, and takes it out again.",
	},
	"table_picnic": {
		"name": "Picnic table", "price": 60.0, "mass": 38.0, "box": Vector3(1.0, 0.2, 0.5),
		"about": "A table with a bench on either side. Sit down with your laptop and code in the garden.",
	},
	"bench_garden": {
		"name": "Garden bench", "price": 35.0, "mass": 18.0, "box": Vector3(0.9, 0.14, 0.45),
		"about": "Oak slats and iron sides. The best seat for watching a parachute come down.",
	},
	"stool": {
		"name": "Shop stool", "price": 12.0, "mass": 4.0, "box": Vector3(0.38, 0.16, 0.38),
		"about": "A round seat at the right height for a workbench.",
	},
	"chair_camp": {
		"name": "Camping chair", "price": 15.0, "mass": 3.0, "box": Vector3(0.6, 0.14, 0.16),
		"about": "Folds up small. Has no cup holder, but it does have a view.",
	},
	"shelf_steel": {
		"name": "Steel shelf", "price": 40.0, "mass": 15.0, "box": Vector3(0.95, 0.12, 0.44),
		"about": "Four boards for parcels, projects and mining gear.",
	},
	"parasol": {
		"name": "Parasol", "price": 30.0, "mass": 14.0, "box": Vector3(1.0, 0.16, 0.2),
		"about": "Shade, so you can read the screen outside.",
	},
	"light_work": {
		"name": "Work light on a tripod", "price": 28.0, "mass": 4.0, "box": Vector3(0.7, 0.18, 0.24),
		"about": "Bright light wherever you need it. F switches it on and off.",
	},
	"bench_rocket": {
		"name": "Rocket workbench", "price": 25.0, "mass": 28.0, "box": Vector3(0.9, 0.16, 0.5),
		"about": "Build rockets from all kinds of bottles, liquids and stages, later with motors, and see how high they will fly.",
	},
	"shed": {
		"name": "Garden shed", "price": 260.0, "mass": 380.0, "box": Vector3(1.3, 0.3, 0.6),
		"about": "3.6 by 4.4 metres of red boards for your yard: a second workshop with a double door, a window, a lamp, a fan, and sockets on the garage's meter. What runs in it doesn't heat the garage, and with the door shut the neighbours hear little of it.",
	},
	"scope": {
		"name": "Two-channel oscilloscope", "price": 85.0, "mass": 2.4, "box": Vector3(0.4, 0.22, 0.24),
		"about": "Draws voltage over time: watch PWM, serial buses and capacitors at work, down to a millionth of a second. Stand it next to a protoboard and hook its probes in with the Scope tool.",
	},
	"printer": {
		"name": "3D printer", "price": 130.0, "mass": 7.5, "box": Vector3(0.52, 0.24, 0.5),
		"about": "Prints what you draw in Shapes, up to 22 x 22 x 25 cm, layer by layer. A sample of orange PLA is on the spool. Level the bed first: that is what makes the first layer stick.",
	},
	"router": {
		"name": "Wi-Fi router", "price": 30.0, "mass": 0.4, "box": Vector3(0.28, 0.08, 0.2),
		"about": "A second network of your own, for wherever the garage's doesn't reach. Four sockets for cables.",
	},
	"ap_mast": {
		"name": "Outdoor access point", "price": 55.0, "mass": 6.0, "box": Vector3(1.0, 0.14, 0.3),
		"about": "Strong antennas on a tall mast. A cable to the router brings it power and the garage's network.",
	},
	"repeater": {
		"name": "Wi-Fi repeater", "price": 18.0, "mass": 0.2, "box": Vector3(0.16, 0.08, 0.12),
		"about": "Sends out again what it hears, with no cable at all. Put it halfway to where the signal gets weak. A battery is built in.",
	},
	"switch": {
		"name": "Eight-port switch", "price": 14.0, "mass": 0.5, "box": Vector3(0.28, 0.07, 0.2),
		"about": "For when a router's four sockets are full.",
	},
	"server": {
		"name": "Home server", "price": 45.0, "mass": 0.7, "box": Vector3(0.24, 0.09, 0.22),
		"about": "Your boards send their readings here and hear from each other (MQTT). Its page on the laptop shows it all as numbers and curves, and has the buttons. By cable or Wi-Fi.",
	},
}
## Things that an addon brings to life when their parcel is opened, see Addon.unpack().
const VEHICLES := {
	"scooter": {
		"name": "Electric scooter", "price": 120.0, "box": Vector3(1.24, 0.24, 0.5),
		"about": "45 km/h, and a rack for the rocket and the stages it dropped. Its display points to a rocket that radios where it is. Comes with a charger.",
	},
}
## They go into the drawers like parts do.
const CABLES := {
	"cable_10": {"name": "Network cable, 10 m", "price": 5.0, "metres": 10.0, "color": Color(0.15, 0.35, 0.75), "about": "Joins a router to an access point or a switch close by."},
	"cable_20": {"name": "Network cable, 20 m", "price": 9.0, "metres": 20.0, "color": Color(0.85, 0.45, 0.08), "about": "From the router in the garage out to the lawn."},
	"cable_60": {"name": "Network cable, 60 m", "price": 19.0, "metres": 60.0, "color": Color(0.12, 0.12, 0.13), "about": "Made for outdoors. Reaches far into the field behind the launch pad."},
}
## So do these, and stay there: the bench uses what is in the drawers.
const TOOLS := {
	"hotair": {
		"name": "Hot air station", "price": 24.0,
		"about": "Blows air of nearly 400 degrees, and comes with a syringe of solder paste. For the tiny parts that lie flat on a circuit board: paste on the pads, the part on top, and a few seconds of hot air.",
	},
}
## Cameras that go anywhere. film is the minutes that fit on its card, battery the minutes it runs, view the
## angle from the bottom of its picture to the top, takes the push in g that breaks it, size and middle its body.
const CAMERAS := {
	"cam_phone": {
		"name": "Old phone", "price": 15.0, "mass": 0.158, "film": 3.0, "battery": 25.0, "lens": 1.2, "view": 46.0, "takes": 150.0, "size": Vector3(0.144, 0.071, 0.009), "strap": true,
		"about": "The screen is cracked, the camera isn't. Tape it to anything, even a bottle rocket, though it weighs as much as the rocket. A hard landing breaks it.",
	},
	"cam_action": {
		"name": "Action camera", "price": 38.0, "mass": 0.027, "film": 5.0, "battery": 15.0, "lens": 1.6, "view": 82.0, "takes": 1900.0, "size": Vector3(0.024, 0.022, 0.054), "strap": true,
		"about": "As big as a thumb, with a wide view, and lighter than an egg. Made to be strapped to things that fly, and it survives most of what they do.",
	},
	"cam_stick": {
		"name": "Webcam on a stick", "price": 22.0, "mass": 1.4, "film": 8.0, "battery": 40.0, "lens": 1.3, "view": 58.0, "takes": 300.0, "size": Vector3(0.09, 0.05, 0.05), "strap": false,
		"about": "A webcam, a power bank and a broomstick on a foot. Stands wherever you put it, at the height of your chest, and films what you point it at.",
	},
}
const SHELVES := {
	"Cameras": ["cam_phone", "cam_action", "cam_stick"],
	"Network": ["router", "ap_mast", "repeater", "switch", "server", "cable_10", "cable_20", "cable_60"],
	"Vehicles": ["scooter"],
	"Computers": ["laptop_silver", "desktop", "workstation", "monitor"],
	"Mining": ["miner_stick", "miner_box", "miner_rig"],
	"Bench tools": ["scope", "hotair"],
	"3D printing": ["printer", "pla_orange", "pla_white", "pla_black", "pla_blue", "pla_green", "petg_grey", "foam_white", "flex_black"],
	"Furniture": ["shed", "table_fold", "table_picnic", "bench_work", "bench_steel", "bench_long", "rack", "bench_garden", "stool", "chair_camp", "shelf_steel", "parasol", "light_work"],
}


static func known(goods: String) -> bool:
	return Parts.INFO.has(goods) or not _own(goods).is_empty()


static func is_machine(goods: String) -> bool:
	return MACHINES.has(goods)


## True for what stands about in the world. Everything else goes into the drawers.
static func is_thing(goods: String) -> bool:
	return MACHINES.has(goods) or FURNITURE.has(goods) or CAMERAS.has(goods) or VEHICLES.has(goods) or Vehicles.info(goods).has("thing")


## True for circuit boards made of the player's design.
static func is_pcb(goods: String) -> bool:
	return goods.begins_with("pcb:")


## What this file says about it, empty for a part.
static func _own(goods: String) -> Dictionary:
	if Pcb.frozen.has(goods):
		return {"name": "%s, bare board" % Pcb.frozen[goods].name, "price": 0.0, "about": "A circuit board of your own."}
	return MACHINES.get(goods, FURNITURE.get(goods, CABLES.get(goods, TOOLS.get(goods, CAMERAS.get(goods, VEHICLES.get(goods, Prints.info(goods).merged(Vehicles.info(goods)).merged(Rocketry.info(goods))))))))


static func title(goods: String) -> String:
	return _own(goods).name if _own(goods) else Parts.INFO[goods].name


static func about(goods: String) -> String:
	return _own(goods).get("about", "") if _own(goods) else Parts.INFO[goods].about


## Dollars for one pack.
static func price(goods: String) -> float:
	return _own(goods).get("price", 0.0) if _own(goods) else Parts.pack(goods)[0]


## How many there are in a pack.
static func pack(goods: String) -> int:
	return _own(goods).get("pack", 1) if _own(goods) else Parts.pack(goods)[1]


## What the price is for: "for 3", "for 5 l", or nothing when it is one thing.
static func pack_text(goods: String) -> String:
	if Rocketry.LIQUIDS.has(goods):
		return " for %s l" % String.num(pack(goods) / 10.0, 1)
	if Prints.FILAMENT.has(goods):
		return " for %d g" % pack(goods)
	return " for %d" % pack(goods) if pack(goods) > 1 else ""


## "3 x LED", or "4.5 l of syrup"
static func amount(goods: String, n: int) -> String:
	if Rocketry.LIQUIDS.has(goods):
		return "%s l of %s" % [String.num(n / 10.0, 1), Rocketry.LIQUIDS[goods].short.to_lower()]
	if Prints.FILAMENT.has(goods):
		return "%d g of %s" % [n, title(goods)]
	return "%d x %s" % [n, title(goods)]


static func amounts(goods: Dictionary) -> String:
	return ", ".join(goods.keys().map(func(g): return amount(g, goods[g])))


## The shop's shelves in order: name to goods.
static func shelves() -> Dictionary:
	var out := {}
	for s in Parts.SHELVES:
		out[s] = Parts.SHELVES[s].keys()
	out.merge(Vehicles.shelves())
	out.merge(Rocketry.SHELVES)
	out.merge(SHELVES)
	return out


## "2 x LED, 1 x BMP280 barometer"
static func list(goods: Dictionary) -> String:
	return ", ".join(goods.keys().map(func(g): return "%d x %s" % [goods[g], title(g)]))
