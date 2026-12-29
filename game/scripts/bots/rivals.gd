class_name Rivals
## The others in the club: who they are, what they drive, and how they fight. Their robots are built from the same
## parts as the player's, by BotPlans, and pilot.gd moves the sticks of a transmitter for them.
##
## "slow" is how many seconds they take to see what happens, "sure" how well they hit what they aim at, from 0 to 1.
## "way" is their temper: "shy" runs off after every push, "bully" goes on and on, "patient" waits until something
## stands in the right place, and "wild" always comes with everything it has. A "sketch" only knows what is right in
## front of its robot, up to "sees" metres away, and turns until something is.

const LIST := {
	"Crumb": {
		"who": "Tess, who is eleven", "built": {"small": true, "front": "wedge", "base": "plate_100"}, "way": "shy", "slow": 0.45, "sure": 0.35, "pays": 15.0,
		"about": "A plywood floor and a wedge. Tess doesn't like it when others touch it.",
	},
	"Pushpin": {
		"who": "Tess's uncle Bram", "built": {"small": true, "front": "wedge", "wheel": "wheel_rc"}, "way": "bully", "slow": 0.28, "sure": 0.7, "pays": 25.0,
		"about": "The same wedge on aluminium. Once it has got under something it doesn't stop.",
	},
	"Doorstop": {
		"who": "Olga from the bakery", "built": {"front": "wedge", "roof": "base_160"}, "way": "bully", "slow": 0.35, "sure": 0.5, "pays": 30.0,
		"about": "A wedge with a lid. Turn it over, and it drives on.",
	},
	"Pancake Day": {
		"who": "Femi, a cook", "built": {"front": "lifter", "roof": "lid_160"}, "way": "patient", "slow": 0.3, "sure": 0.65, "pays": 40.0,
		"about": "A fork and a strong servo. It wants you upside down.",
	},
	"Ceiling Fan": {
		"who": "Mr. Osei, retired", "built": {"front": "bar", "wheel": "wheel_bot"}, "way": "wild", "slow": 0.3, "sure": 0.6, "pays": 55.0,
		"about": "A steel bar that sweeps around the whole robot. Whatever sticks out comes off.",
	},
	"Tin Opener": {
		"who": "Ruth, a welder", "built": {"front": "disc", "base": "plate_steel", "roof": "base_160", "wheel": "wheel_bot"}, "way": "patient", "slow": 0.22, "sure": 0.85, "pays": 70.0,
		"about": "A disc with two teeth that throws others into the air. Ruth always keeps it pointed at you.",
	},
	"Woodpecker": {
		"who": "the twins Ivo and Ada", "built": {"front": "hammer", "base": "plate_steel", "roof": "plate_steel"}, "way": "bully", "slow": 0.28, "sure": 0.7, "pays": 85.0,
		"about": "Four motors, two plates of steel, and a hammer that hits until time is up.",
	},
	"Last Orders": {
		"who": "Hanneke, champion for six years", "built": {"front": "disc", "base": "plate_steel", "roof": "plate_steel", "wheel": "wheel_bot"}, "way": "wild", "slow": 0.18, "sure": 0.9, "pays": 120.0,
		"about": "Steel above, steel below, and a disc in front. Hanneke has never had to collect pieces of it.",
	},
	# Robots that nobody drives, for the class in which only sketches count.
	"Dust Bunny": {
		"who": "Tess again", "built": {"small": true, "front": "wedge", "base": "plate_100"}, "way": "sketch", "slow": 0.2, "sure": 0.35, "sees": 0.7, "gas": 0.55, "pays": 20.0, "alone": true,
		"about": "Her first sketch, eleven lines long. It mostly finds what it is looking for.",
	},
	"Loose Cannon": {
		"who": "Ivo, without Ada", "built": {"front": "lifter", "roof": "lid_160"}, "way": "sketch", "slow": 0.12, "sure": 0.8, "sees": 1.2, "gas": 0.65, "pays": 35.0, "alone": true,
		"about": "A fork, and a sketch that sees far. Ada says it needs a comment or two.",
	},
	"Night Owl": {
		"who": "Sanne, a train driver", "built": {"front": "wedge", "roof": "lid_160"}, "way": "sketch", "slow": 0.15, "sure": 0.6, "sees": 0.9, "gas": 0.6, "pays": 50.0, "alone": true,
		"about": "Written on night trains. It turns slowly, and then it comes.",
	},
	# Guests from other clubs, who only come for a tournament.
	"Bottle Cap": {
		"who": "Noor from the chess club", "built": {"small": true, "front": "wedge", "base": "plate_100", "wheel": "wheel_rc"}, "way": "patient", "slow": 0.35, "sure": 0.55, "pays": 20.0, "guest": true,
		"about": "Waits for a mistake.",
	},
	"Small Change": {
		"who": "Kofi, a bus driver", "built": {"small": true, "front": "wedge", "base": "plate_100", "wheel": "wheel_bot"}, "way": "wild", "slow": 0.32, "sure": 0.5, "pays": 20.0, "guest": true,
		"about": "Always in a hurry.",
	},
	"Paper Round": {
		"who": "Jun, a student", "built": {"front": "wedge", "base": "plate_steel", "roof": "lid_160"}, "way": "wild", "slow": 0.3, "sure": 0.55, "pays": 35.0, "guest": true,
		"about": "A wedge on steel that comes with everything it has.",
	},
	"Second Opinion": {
		"who": "Dr. Petrova, a dentist", "built": {"front": "bar", "base": "plate_steel", "wheel": "wheel_rc"}, "way": "patient", "slow": 0.28, "sure": 0.7, "pays": 60.0, "guest": true,
		"about": "A bar on a steel floor, driven with a steady hand.",
	},
	"Night Shift": {
		"who": "Tomasz, a nurse", "built": {"front": "hammer", "roof": "base_160"}, "way": "bully", "slow": 0.32, "sure": 0.6, "pays": 50.0, "guest": true,
		"about": "A hammer that is light enough for a beetle.",
	},
	"Rolling Pin": {
		"who": "Mei, who builds stages", "built": {"front": "hammer", "base": "plate_steel", "roof": "base_160"}, "way": "bully", "slow": 0.3, "sure": 0.6, "pays": 75.0, "guest": true,
		"about": "A hammer on steel, with a thin lid.",
	},
	"Dry Dock": {
		"who": "Lars, a crane driver", "built": {"front": "disc", "base": "plate_steel", "roof": "plate_steel", "wheel": "wheel_rc"}, "way": "patient", "slow": 0.24, "sure": 0.75, "pays": 95.0, "guest": true,
		"about": "A disc between two plates of steel. Lars lets others come to him.",
	},
	# With a chip of its own, on which an example of Sketchbook runs: nobody drives this one, not even the game.
	"Glass House": {
		"who": "the club's own", "built": {"front": "alone"}, "sketch": "glass_house", "pays": 45.0, "alone": true,
		"about": "The same kit as yours. Its sketch is the example glass_house in Sketchbook: read it, and beat it.",
	},
}


## What the drivers look like, see Person.
static func looks(which: String) -> Dictionary:
	var shirts := [Color(0.72, 0.2, 0.16), Color(0.16, 0.34, 0.55), Color(0.85, 0.82, 0.75), Color(0.9, 0.88, 0.86), Color(0.33, 0.4, 0.27), Color(0.2, 0.2, 0.23), Color(0.86, 0.6, 0.16), Color(0.36, 0.14, 0.3)]
	var skins := [Color(0.88, 0.7, 0.6), Color(0.84, 0.64, 0.52), Color(0.86, 0.68, 0.58), Color(0.42, 0.28, 0.2), Color(0.36, 0.24, 0.18), Color(0.8, 0.6, 0.48), Color(0.76, 0.56, 0.43), Color(0.88, 0.7, 0.6)]
	var hairs := [Color(0.62, 0.42, 0.2), Color(0.3, 0.18, 0.1), Color(0.8, 0.66, 0.42), Color(0.04, 0.03, 0.03), Color(0.75, 0.75, 0.76), Color(0.5, 0.16, 0.08), Color(0.1, 0.07, 0.05), Color(0.82, 0.82, 0.83)]
	var i := LIST.keys().find(which)
	var k := i / 8 * 3 + i  # guests borrow a shirt, a face and hair from three different ones
	var out := {"top": shirts[(k + 4 * (i / 8)) % 8], "legs": Color(0.17, 0.19, 0.26), "skin": skins[(k + i / 8) % 8], "hair": hairs[k % 8], "style": ["long", "beard", "bun", "short", "beard", "bun", "long", "bun"][k % 8]}
	if which == "Pancake Day" or which == "Doorstop":
		out.apron = Color(0.93, 0.92, 0.88)
	if which == "Ceiling Fan" or which == "Last Orders":
		out.glasses = true
	return out


## Those that nobody drives, the ones with a chip of their own too.
static func alone(chips := true) -> Array:
	return LIST.keys().filter(func(k): return LIST[k].has("alone") and (chips or not LIST[k].has("sketch")))


## Kilograms that one of them weighs.
static func weight(which: String) -> float:
	var p := BotPlans.build(LIST[which].built)
	var sum: float = ProtoBoard.SIZES[p.size].mass + p.wires.size() * 0.0003
	for q in p.pieces:
		if not Framing.KINDS[q[0]].get("part", false):
			sum += Framing.KINDS[q[0]].mass
	for d in p.parts:
		sum += Parts.INFO[d.kind].mass
	return sum


## Who fights in a class, by the number of it in BotPlans.CLASSES, the easiest first. Guests only come for tournaments.
static func in_class(n: int, guests := false) -> Array:
	return LIST.keys().filter(func(k): return not LIST[k].has("alone") and (guests or not LIST[k].has("guest")) and BotPlans.CLASSES.find(BotPlans.class_of(weight(k))) == n)
