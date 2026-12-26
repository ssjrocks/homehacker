class_name Printer3D
extends Furniture
## The 3D printer. It works through its job whether somebody is looking or not, a minute of a real printer in
## each second, and carries on when a print has gone wrong, as the real ones do.
##
## A job has: name, mesh (see Prints.keep), role, start and values of the shape, holes in mm, down, spots (where
## each copy stands on the bed, in mm), infill, supports, brim. The printer adds: done (0 to 1), bands, used (grams),
## paused, and `fail` with `why` and the height `at` which it happened.

signal finished
signal said(text: String)

const ROOM := Vector3(220, 220, 250)  ## what fits on it, in mm
const FASTER := 60.0
const WATTS := 120.0
const SLACK := 0.12  ## mm that the bed may be off at a part before the first layer goes wrong
const KNOB := 0.05  ## mm, one click
const CORNERS := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]  ## front left, front right, back left, back right
const WHY := {
	"high": ["The first layer didn't stick", "The nozzle was too far above the bed there, so the plastic was only laid down instead of pressed on. Level the bed: turn the knobs until paper is just gripped in all four corners."],
	"low": ["Nothing came out for the first layer", "The nozzle scraped over the bed there. Level it: turn the knobs until paper is just gripped in all four corners."],
	"loose": ["It came off the bed", "It got too tall for the little that held it. Lay it on a larger side, or give it a rim."],
	"air": ["It printed into thin air", "Nothing was below it there. Turn the part over, or switch on supports."],
}

const BED_Y := 0.079
const NOZZLE_Z := 0.0

var main: Node
var spool := {}  ## goods and grams
var knobs := [0.0, 0.0, 0.0, 0.0]  ## how far the nozzle is from the right height at each corner, in mm
var job := {}
var corner := -1  ## where the player is levelling the bed

var _plan := {}
var _times := PackedFloat32Array()  ## the share of the time after which each layer is finished
var _bed: Node3D
var _beam: Node3D
var _head: Node3D
var _reel: Node3D
var _text: Label3D
var _shown: Array[MeshInstance3D] = []  ## the copies on the bed
var _stuff: ShaderMaterial  ## what they are made of
var _props: MeshInstance3D
var _mess: MeshInstance3D  ## where it went wrong
var _along := 0.0
var _layer := -1
var _copy := 0
var _turned := 0.0
var _hum := AudioStreamPlayer3D.new()

static var _sound: AudioStreamWAV


func _init() -> void:
	super(Prints.PRINTER)
	title = "3D printer"
	spool = {"goods": "pla_orange", "grams": Prints.SAMPLE}
	while knobs.filter(func(k): return absf(k) > SLACK).size() < 2:
		knobs = CORNERS.map(func(_c): return snappedf(randf_range(-0.3, 0.3), KNOB))


func _ready() -> void:
	super()
	_bed = find_child("bed", true, false)
	_beam = find_child("beam", true, false)
	_head = find_child("head", true, false)
	_reel = find_child("reel", true, false)
	_text = find_child("text", true, false)
	_wind()
	if _sound == null:
		_sound = Sounds._it._make(1.0, func(t, n): return n * 0.12 + signf(sin(t * TAU * 220.0)) * 0.1 * (0.6 + 0.4 * sin(t * TAU * 8.0)) + sin(t * TAU * 660.0) * 0.06, 0.7)
		_sound.loop_mode = AudioStreamWAV.LOOP_FORWARD
		_sound.loop_begin = 100
		_sound.loop_end = _sound.data.size() / 2
	_hum.stream = _sound
	_hum.volume_db = -26.0
	_hum.max_distance = 12.0
	_hum.unit_size = 1.5
	_hum.position = Vector3(0, 0.2, 0)
	add_child(_hum)
	if job:
		_take_up()
	_pose(1.0)


## The model, standing on y = 0 with its front towards +z. Returns its solid boxes.
static func model_of(n: Node3D) -> Array:
	var dark := MeshKit.mat(Color(0.09, 0.095, 0.105), 0.45, 0.3)
	var metal := MeshKit.mat(Color(0.6, 0.62, 0.65), 0.3, 0.9)
	var accent := MeshKit.mat(Color(1.0, 0.5, 0.08), 0.45)
	MeshKit.slab(n, Vector3(0.40, 0.045, 0.40), 0.012, dark, Vector3(0, 0.012, 0))
	for x in [-1, 1]:
		for z in [-1, 1]:
			MeshKit.cyl(n, 0.014, 0.012, MeshKit.mat(Color(0.03, 0.03, 0.03), 0.9), Vector3(x * 0.17, 0.006, z * 0.17))
		MeshKit.box(n, Vector3(0.024, 0.40, 0.03), dark, Vector3(x * 0.208, 0.215, -0.035))
		MeshKit.cyl(n, 0.004, 0.37, metal, Vector3(x * 0.186, 0.235, -0.035))
		MeshKit.box(n, Vector3(0.012, 0.012, 0.42), metal, Vector3(x * 0.05, 0.062, 0))
	MeshKit.box(n, Vector3(0.44, 0.024, 0.03), dark, Vector3(0, 0.427, -0.035))
	# Spool on top.
	for x in [-1, 1]:
		MeshKit.box(n, Vector3(0.006, 0.12, 0.03), dark, Vector3(x * 0.04, 0.485, -0.035))
	MeshKit.cyl(n, 0.012, 0.09, metal, Vector3(0, 0.54, -0.035), Vector3(0, 0, 90))
	var reel := Node3D.new()
	reel.name = "reel"
	reel.position = Vector3(0, 0.54, -0.035)
	n.add_child(reel)
	# The bed slides to the front and back.
	var bed := Node3D.new()
	bed.name = "bed"
	bed.position = Vector3(0, BED_Y, 0)
	n.add_child(bed)
	MeshKit.slab(bed, Vector3(0.238, 0.004, 0.238), 0.004, MeshKit.mat(Color(0.16, 0.16, 0.17), 0.85), Vector3(0, -0.004, 0))
	MeshKit.box(bed, Vector3(0.222, 0.0006, 0.222), MeshKit.mat(Color(0.23, 0.215, 0.18), 0.75), Vector3(0, -0.0001, 0))
	for c in CORNERS:
		MeshKit.cyl(bed, 0.013, 0.008, accent, Vector3(c.x * 0.1, -0.013, -c.y * 0.1), Vector3.ZERO, -1.0, 12)
	# The beam goes up, the head along it.
	var beam := Node3D.new()
	beam.name = "beam"
	n.add_child(beam)
	MeshKit.box(beam, Vector3(0.40, 0.02, 0.016), metal, Vector3(0, 0.055, -0.035))
	MeshKit.box(beam, Vector3(0.03, 0.05, 0.04), dark, Vector3(-0.19, 0.055, -0.035))
	MeshKit.box(beam, Vector3(0.03, 0.05, 0.04), dark, Vector3(0.19, 0.055, -0.035))
	var head := Node3D.new()
	head.name = "head"
	beam.add_child(head)
	MeshKit.slab(head, Vector3(0.05, 0.05, 0.042), 0.006, dark, Vector3(0, 0.024, 0))
	MeshKit.cyl(head, 0.013, 0.003, accent, Vector3(0, 0.05, 0.022), Vector3(90, 0, 0))
	MeshKit.box(head, Vector3(0.018, 0.012, 0.016), metal, Vector3(0, 0.017, 0))
	MeshKit.cyl(head, 0.004, 0.011, MeshKit.mat(Color(0.8, 0.6, 0.25), 0.3, 0.9), Vector3(0, 0.0055, 0), Vector3.ZERO, 0.0008)
	# The display.
	var panel := Node3D.new()
	panel.position = Vector3(0.142, 0.052, 0.208)
	panel.rotation_degrees = Vector3(-35, 0, 0)
	n.add_child(panel)
	MeshKit.slab(panel, Vector3(0.09, 0.05, 0.016), 0.005, dark, Vector3(0, -0.02, 0))
	MeshKit.box(panel, Vector3(0.076, 0.036, 0.001), MeshKit.mat(Color(0.02, 0.05, 0.09), 0.2), Vector3(0, 0.005, 0.0085))
	var text := MeshKit.label(panel, "ready", Vector3(0, 0.005, 0.0094), 9.0, Color(0.55, 0.85, 1.0), Vector3.ZERO)
	text.name = "text"
	return [[Vector3(0.40, 0.06, 0.40), Vector3(0, 0.03, 0)], [Vector3(0.24, 0.02, 0.24), Vector3(0, 0.069, 0)],
		[Vector3(0.03, 0.42, 0.04), Vector3(-0.208, 0.22, -0.035)], [Vector3(0.03, 0.42, 0.04), Vector3(0.208, 0.22, -0.035)], [Vector3(0.44, 0.03, 0.05), Vector3(0, 0.427, -0.035)],
		[Vector3(0.07, 0.17, 0.17), Vector3(0, 0.54, -0.035)]]


# ---- using it

func use_hint() -> String:
	return "see what it is doing" if job else "use it"


func use(main_: Node) -> void:
	main_.addons.filter(func(a): return a is Printing)[0].open_panel(self)


func can_carry() -> bool:
	return job.is_empty()


## Carrying it shakes the bed out of level a little.
func put_down(at: Vector3, yaw: float) -> void:
	super(at, yaw)
	for i in 4:
		knobs[i] = clampf(snappedf(knobs[i] + [-KNOB, 0.0, KNOB].pick_random(), KNOB), -0.5, 0.5)


func turn_knob(corner: int, clicks: int) -> void:
	knobs[corner] = clampf(snappedf(knobs[corner] + clicks * KNOB, KNOB), -0.5, 0.5)
	Sounds.play("click", global_position, -14.0, 1.0 + clicks * 0.15)


## What a sheet of paper between nozzle and bed does at a corner.
static func paper(gap: float) -> String:
	if gap > 0.27:
		return "slides about freely"
	if gap > 0.03:
		return "slides, hardly touched"
	if gap < -0.27:
		return "won't go in at all"
	if gap < -0.03:
		return "is stuck"
	return "is just gripped"


## How far the nozzle is off at a point of the bed, in mm.
func gap_at(x: float, y: float) -> float:
	var u := clampf(x / 200.0 + 0.5, 0.0, 1.0)
	var v := clampf(y / 200.0 + 0.5, 0.0, 1.0)
	return lerpf(lerpf(knobs[0], knobs[1], u), lerpf(knobs[2], knobs[3], u), v)


## Finished parts that are still on the bed.
func on_bed() -> Array:
	return get_tree().get_nodes_in_group("carryable").filter(func(c): return c is PrintedPart and not c.held and not c.is_queued_for_deletion() and _bed.to_local(c.global_position).abs() < Vector3(0.12, 0.02, 0.12) and AABB(Vector3(-0.12, -0.01, -0.12), Vector3(0.24, 0.03, 0.24)).has_point(_bed.to_local(c.global_position)))


## Puts filament on it, out of the drawers, and what was on it back into them.
func load_spool(goods: String) -> void:
	unload()
	var bank: Bank = main.bank
	var grams := int(Prints.SPOOL) if bank.free_parts else mini(bank.count(goods), int(Prints.SPOOL))
	if grams <= 0:
		return
	bank.take(goods, grams)
	spool = {"goods": goods, "grams": float(grams)}
	if job and not job.has("fail"):
		var up := height()
		if job.bands[-1][1] != color():
			job.bands.append([up if up > 0.3 else 0.0, color()])
			Prints.paint(_stuff, job.bands)
	if job:
		job.paused = false
	_wind()
	Sounds.play("click", global_position)


func unload() -> void:
	if spool and spool.grams >= 1.0:
		main.bank.give(spool.goods, int(spool.grams))
	spool = {}
	_wind()


func color() -> String:
	return Prints.FILAMENT[spool.goods].color.to_html(false)


func _wind() -> void:
	if _reel == null:
		return
	for c in _reel.get_children():
		c.queue_free()
	if spool:
		Prints.spool(_reel, spool.goods, spool.grams)


# ---- the job

## Why it can't start now, or "".
func busy() -> String:
	if held:
		return "Put the printer down first."
	if job:
		return "It is still busy." if not job.has("fail") else "Clear the bed first: the last print went wrong."
	if on_bed():
		return "Take the finished part off the bed first."
	return "There is no filament on it." if spool.is_empty() else ""


func send(j: Dictionary) -> void:
	job = j
	job.merge({"done": 0.0, "used": 0.0, "paused": false, "bands": [[0.0, color()]]})
	job.stuff = Prints.FILAMENT[spool.goods].stuff
	_take_up()
	Sounds.play("bell", global_position, -24.0, 1.6)


## Where a copy stands on the bed, in the printer's space. A third number of 1 means a quarter turn.
static func spot(s: Array) -> Transform3D:
	return Transform3D(Basis(Vector3(0, 0, 1), PI / 2 if s.size() > 2 and s[2] else 0.0), Vector3(s[0], s[1], 0))


func _down() -> Vector3:
	return Vector3(job.down[0], job.down[1], job.down[2])


## Grams of plastic for all of it.
func grams() -> float:
	return (_plan.part + _plan.extra) / 1000.0 * Prints.STUFF[job.stuff].dense * job.spots.size()


## Seconds that the whole job takes in the game.
func seconds() -> float:
	return maxf(time_of(_plan, job.spots.size()) / FASTER, 6.0)


## Seconds a real printer takes for so many of a kind side by side.
static func time_of(plan: Dictionary, copies: int) -> float:
	return plan.melting * copies + plan.moving * (1.0 + 0.3 * (copies - 1))


## How high it has got, in mm.
func height() -> float:
	if job.is_empty() or _times.is_empty():
		return 0.0
	var i := mini(_times.bsearch(job.done), _times.size() - 1)
	var before := _times[i - 1] if i > 0 else 0.0
	var low: float = _plan.tops[i - 1] if i > 0 else 0.0
	return lerpf(low, _plan.tops[i], clampf((job.done - before) / maxf(_times[i] - before, 1e-6), 0.0, 1.0))


## Works out the layers and puts what is there already onto the bed.
func _take_up() -> void:
	var turn := Prints.lay(_down())
	var laid := Transform3D(turn, Vector3.ZERO) * Prints.faces(job.mesh)
	var m := Triangles.measure(laid)
	var mid := Vector3((m.low.x + m.high.x) / 2, (m.low.y + m.high.y) / 2, m.low.z)
	_plan = Slicer.plan(Solid.moved(laid, -mid), {"infill": job.infill, "supports": job.supports, "brim": job.brim})
	_times = PackedFloat32Array()
	var all := time_of(_plan, job.spots.size())
	var moving: float = time_of(_plan, job.spots.size()) - _plan.melting * job.spots.size()
	for i in _plan.tops.size():
		_times.append((_plan.used[i] * _plan.melting * job.spots.size() + _plan.tops[i] / _plan.tops[-1] * moving) / all)
	_clear()
	_stuff = Prints.plastic(job.bands, _down(), m.low.z, job.infill, 0.0)
	for s in job.spots:
		var b := MeshInstance3D.new()
		b.mesh = Prints.mesh(job.mesh)
		b.material_override = _stuff
		b.transform = Transform3D(Prints.to_world(), Vector3.ZERO) * spot(s) * Transform3D(turn, -mid)
		_bed.add_child(b)
		_shown.append(b)
	_props = MeshInstance3D.new()
	_props.mesh = support_mesh(_plan, job.spots, job.brim)
	_props.material_override = Prints.plastic(job.bands, Vector3(0, 0, -1), 0.0, 1.0, 0.0)
	_props.basis = Prints.to_world()
	_bed.add_child(_props)
	_layer = -1


## Thin walls for the supports, and a flat ring for the rim.
static func support_mesh(plan: Dictionary, spots: Array, brim: float) -> ArrayMesh:
	var all := PackedVector3Array()
	for s in spots:
		var from := all.size()
		for p: Vector4 in plan.pillars:
			var flat := (roundi(p.x / 4.0) + roundi(p.y / 4.0)) % 2 == 0
			all.append_array(Solid.prism(Solid.rect(4.0 if flat else 0.6, 0.6 if flat else 4.0, 0.0, Vector2(p.x, p.y)), p.z, p.w))
		if brim > 0.0:
			var foot := PackedVector2Array()
			for i in range(plan.start[0], plan.start[1] if plan.start.size() > 1 else plan.path.size()):
				foot.append(plan.path[i])
			for line in Geometry2D.offset_polygon(Geometry2D.convex_hull(foot), brim, Geometry2D.JOIN_ROUND):
				line = Solid.tidy(line)
				all.append_array(Solid.prism(line, 0.0, 0.2))
		if s.size() > 2 and s[2] or s[0] or s[1]:
			all = all.slice(0, from) + spot(s) * all.slice(from)
	return Solid.mesh(all, Triangles.shade(all, 20.0)) if all else ArrayMesh.new()


func _clear() -> void:
	for n in _shown + [_props, _mess]:
		if n:
			n.queue_free()
	_shown.clear()
	_props = null
	_mess = null


## Takes what is there off the bed and throws it away.
func clear_bed() -> void:
	job = {}
	_clear()
	Sounds.play("rip", global_position, -10.0)


func _process(delta: float) -> void:
	var works: bool = not job.is_empty() and not job.paused and job.done < 1.0 and not held
	if works:
		_work(delta)
	if works != _hum.playing:
		_hum.playing = works
	_text.text = _display()
	_pose(1.0 - exp(-delta * 14.0))


func _display() -> String:
	if job.is_empty():
		return "ready" if spool else "no filament"
	if job.paused:
		return "no filament"
	if job.done >= 1.0:
		return "clear bed"
	return "%d %%\n%s left" % [int(job.done * 100), clock(seconds() * (1.0 - job.done))]


static func clock(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]


func _work(delta: float) -> void:
	main.bank.money -= WATTS * Mint.POWER * delta
	var before := _share(job.done)
	job.done = minf(job.done + delta / seconds(), 1.0)
	var up := height()
	var need := (_share(job.done) - before) * grams()
	if spool.grams < need and not main.bank.free_parts:
		spool = {}
		_wind()
		job.paused = true
		Sounds.play("wrong", global_position, -6.0)
		said.emit("The printer has run out of filament. It waits for you to load more.")
		return
	spool.grams = maxf(spool.grams - need, 1.0 if main.bank.free_parts else 0.0)
	job.used += need
	_turned += need * 0.9
	if not job.has("fail"):
		var why := fault(up)
		if why:
			job.fail = {"why": why, "at": up}
			_spoil()
	if job.done >= 1.0:
		if job.has("fail"):
			said.emit("The printer has stopped, but that is no %s. It says what went wrong." % job.name)
		else:
			_finish()


## The share of all plastic that is used up at a share of the time.
func _share(t: float) -> float:
	var i := mini(_times.bsearch(t), _times.size() - 1)
	var a := _times[i - 1] if i > 0 else 0.0
	var low: float = _plan.used[i - 1] if i > 0 else 0.0
	return lerpf(low, _plan.used[i], clampf((t - a) / maxf(_times[i] - a, 1e-6), 0.0, 1.0))


## What goes wrong at this height, or "".
func fault(up: float) -> String:
	var worst := 0.0
	for s in job.spots:
		for c in CORNERS + [Vector2.ZERO]:
			var at := spot(s) * Vector3(c.x * job.size[0] / 2, c.y * job.size[1] / 2, 0)
			var gap := gap_at(at.x, at.y)
			worst = gap if absf(gap) > absf(worst) else worst
	if absf(worst) > SLACK + 0.001 and up < 2.0:
		return ("high" if worst > 0.0 else "low") if up >= minf(0.2, _plan.tops[-1] * 0.5) else ""
	if up > _plan.hold * (0.6 if absf(worst) > KNOB + 0.001 else 1.0):
		return "loose"
	return "air" if _plan.air >= 0.0 and up > _plan.air else ""


## From now on it only makes spaghetti.
func _spoil() -> void:
	_mess = MeshInstance3D.new()
	var r := RandomNumberGenerator.new()
	r.seed = hash(job.mesh)
	var all := ArrayMesh.new()
	if job.fail.why != "low":  # there nothing comes out at all
		for i in 16:
			var s: Array = job.spots[i % job.spots.size()]
			var at := Vector3(s[0], s[1], maxf(job.fail.at, 1.0)) + Vector3(r.randfn() * job.size[0] / 5, r.randfn() * job.size[1] / 5, 0)
			var way := Vector2.from_angle(r.randf() * TAU)
			var line := PackedVector3Array()
			for k in 44:
				line.append(at)
				way = way.rotated(r.randfn() * 0.75)
				at += Vector3(way.x, way.y, 0) * 3.4 + Vector3(0, 0, r.randf_range(-1.3, 1.7))
				at.z = maxf(at.z, 0.5)
				at.x = clampf(at.x, s[0] - job.size[0] / 2 - 18, s[0] + job.size[0] / 2 + 18)
				at.y = clampf(at.y, s[1] - job.size[1] / 2 - 18, s[1] + job.size[1] / 2 + 18)
			all.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, MeshKit.tube(line, 0.9, 5).surface_get_arrays(0))
	_mess.mesh = all
	_mess.basis = Prints.to_world()
	_mess.set_meta("from", job.done)
	_bed.add_child(_mess)
	if job.fail.why == "loose":
		for b in _shown:  # it lies where the nozzle has pushed it
			b.transform = Transform3D(Basis(Vector3(0.3, 0, 1).normalized(), 0.35), Vector3(0.012, 0, 0.004)) * b.transform


func _finish() -> void:
	var r := {"name": job.name, "mesh": job.mesh, "role": job.role, "start": job.start, "values": job.values, "file": job.get("file", ""), "steps": job.get("steps", []), "holes": job.holes, "down": job.down, "infill": job.infill,
		"stuff": job.stuff, "bands": job.bands, "grams": snappedf(_plan.part / 1000.0 * Prints.STUFF[job.stuff].dense, 0.1)}
	var goods := Prints.add(r)
	var spots: Array = job.spots
	said.emit("Printed: %s. %s on the printer's bed." % [job.name, "It is" if spots.size() == 1 else "All %d are" % spots.size()])
	_clear()
	job = {}
	_pose(1.0)
	for s in spots:
		finished.emit(goods, _bed.global_transform * (Prints.to_world() * Vector3(s[0], s[1], 0)), global_rotation.y + (PI / 2 if s.size() > 2 and s[2] else 0.0))
	Sounds.play("bell", global_position, -10.0, 1.3)


## Moves bed, beam and head to where the nozzle is, and shows as much of the part as there is.
func _pose(k: float) -> void:
	var goal := Vector3(-105, 100, 40)  # out of the way: x, y and height in mm
	if corner >= 0:
		goal = Vector3(CORNERS[corner].x * 90, CORNERS[corner].y * 90, 0.3)
	if job and not _times.is_empty():
		var up := height()
		var i := mini(_times.bsearch(job.done), _times.size() - 1)
		if i != _layer:
			_layer = i
			_copy = (_copy + 1) % job.spots.size()
			_along = 0.0
		var from: int = _plan.start[i]
		var count: int = (_plan.start[i + 1] if i + 1 < _plan.start.size() else _plan.path.size()) - from
		if count > 0:
			_along = fmod(_along + get_process_delta_time() * 26.0, count)
			var p: Vector2 = _plan.path[from + int(_along)].lerp(_plan.path[from + (int(_along) + 1) % count], fmod(_along, 1.0))
			goal = spot(job.spots[_copy]) * Vector3(p.x, p.y, up)
		if job.paused:
			goal = Vector3(-105, 100, minf(up + 20.0, ROOM.z))
		var shown: float = job.fail.at if job.has("fail") else up
		_stuff.set_shader_parameter("cut", shown)
		_props.material_override.set_shader_parameter("cut", shown)
		if _mess and _mess.mesh.get_surface_count() > 0:
			var many: float = (job.done - _mess.get_meta("from")) / maxf(1.0 - _mess.get_meta("from"), 0.05) * 40.0 + 1.0
			for j in _mess.mesh.get_surface_count():
				_mess.set_surface_override_material(j, _hidden() if j > many else _strand())
	_bed.position.z = lerpf(_bed.position.z, NOZZLE_Z + goal.y / 1000.0, k)
	_beam.position.y = lerpf(_beam.position.y, BED_Y + goal.z / 1000.0, k)
	_head.position.x = lerpf(_head.position.x, goal.x / 1000.0, k)
	_reel.rotation.x = lerp_angle(_reel.rotation.x, _turned * 0.02, k)
	if _hum.playing:
		_hum.pitch_scale = clampf(0.8 + absf(_head.position.x - goal.x / 1000.0) * 20.0, 0.8, 1.5)


var _thread: StandardMaterial3D
static var _nothing: StandardMaterial3D


func _strand() -> Material:
	if _thread == null or _thread.albedo_color != Color(job.bands[-1][1]):
		_thread = MeshKit.mat(Color(job.bands[-1][1]), 0.5)
	return _thread


static func _hidden() -> Material:
	if _nothing == null:
		_nothing = StandardMaterial3D.new()
		_nothing.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_nothing.albedo_color = Color.TRANSPARENT
	return _nothing


# ---- saving

func to_save() -> Dictionary:
	return {"spool": spool, "knobs": knobs, "job": job}


func from_save(d: Dictionary) -> void:
	spool = d.get("spool", {})
	if spool and not Prints.FILAMENT.has(spool.goods):
		spool = {}
	knobs = d.get("knobs", knobs)
	job = d.get("job", {})
	if job and Prints.faces(job.mesh).is_empty():
		job = {}
	_wind()
	if job:
		_take_up()
		if job.has("fail"):
			_spoil()
	_pose(1.0)
