class_name Channel
## What a film is about and what people make of it: the names of things worth seeing, the title a video
## gets, and what it earns.

## Dollars that seeing something adds to a video.
const POINTS := {
	"onboard": 6.0, "launch": 3.0, "crash": 2.5, "motor": 2.0, "stages": 2.0, "smoke": 1.5, "ride": 1.5, "parachute": 1.0, "display": 0.6, "lights": 0.5, "motion": 0.5, "mining": 0.4, "me": 0.4, "board": 0.3,
}
const TITLES := {
	"onboard": "On board a rocket", "launch": "Water rocket launch", "crash": "It came down hard", "motor": "Rocket motor launch", "stages": "One rocket on top of another", "smoke": "I let the magic smoke out",
	"ride": "Come along for a ride", "parachute": "It floated down", "display": "My own display works", "lights": "Blinking lights", "motion": "It moves", "mining": "My mining setup", "me": "Hello from my garage",
	"board": "This board runs my code", "garage": "My garage, uncut",
}
const HEIGHT := 1.1  ## dollars for the root of every metre a camera was carried up


## What is worth most of all that was seen.
static func subject(seen: Dictionary) -> String:
	var best := "garage"
	for what in seen:
		if POINTS.get(what, 0.0) > POINTS.get(best, 0.0):
			best = what
	return best


static func title(bank: Bank, about: String) -> String:
	var again := bank.videos.filter(func(v): return v.subject == about).size()
	return TITLES[about] + (", part %d" % (again + 1) if again else "")


## The second whose picture shows best what the film is about.
static func best_moment(f: Film) -> float:
	var about := subject(f.seen())
	if about == "onboard":
		return f.top_at()
	return minf(f.spans[about][0][0] + 0.3, f.seconds) if f.spans.has(about) else f.seconds / 2.0


## Makes a video of a whole film and puts it on the player's list.
static func add_video(bank: Bank, f: Film, lens: float) -> Dictionary:
	var seen := {}
	for what in f.seen():
		seen[what] = POINTS.get(what, 0.0)
	var about := subject(seen)
	var v := {"id": f.id, "title": title(bank, about), "subject": about, "seconds": snappedf(f.seconds, 0.1), "seen": seen, "lens": lens, "earned": 0.0, "views": 0,
		"high": snappedf(f.top_height(), 0.1), "fast": snappedf(f.top_speed(), 0.1)}
	bank.videos.append(v)
	bank.changed.emit()
	keep_picture(v, f)
	return v


## The picture that stands for a video stays when its film has to go.
static func keep_picture(v: Dictionary, f: Film) -> void:
	while not f.ready():
		await Engine.get_main_loop().process_frame
	var img := f.picture(f.number(best_moment(f)))
	if img:
		img.save_jpg(picture_file(v), 0.85)
		_pictures.erase(v.id)


static func picture_file(v: Dictionary) -> String:
	return Paths.videos().path_join(v.id + ".jpg")


static var _pictures := {}


## The picture that stands for a video, or null.
static func picture(v: Dictionary) -> Texture2D:
	if not _pictures.has(v.id):
		var file := picture_file(v)
		var img := Image.load_from_file(file) if FileAccess.file_exists(file) else null
		if img == null:
			return null  # it may still be on its way
		_pictures[v.id] = ImageTexture.create_from_image(img)
	return _pictures[v.id]
