class_name Cameras
extends Addon
## The cameras one can strap to things: where they are, what E, F, R and the wheel do with them, and
## how their films get onto a computer.

const NEAR := 0.9  ## metres from a computer's USB socket, as far as the cable reaches
const COPY := 12.0  ## seconds of film that go through the cable in one second
const CHARGE := 45.0  ## seconds from flat to full

var cams: Array[FilmCam] = []
var uploads := Uploads.new()
var sponsors := Sponsors.new()
var on_boards := BoardCams.new()

var _wait := 0.0
var _cables := {}  ## of the cameras that are plugged in
var _copied := {}  ## seconds that are already across, of the film each camera is copying


static func of(main_: Node) -> Cameras:
	for a in main_.addons:
		if a is Cameras:
			return a
	return null


func key() -> String:
	return "cameras"


func _ready() -> void:
	uploads.main = main
	add_child(uploads)
	sponsors.main = main
	on_boards.main = main
	add_child(on_boards)
	uploads.online.connect(func(v):
		sponsors.online(v)
		tidy())
	main.child_entered_tree.connect(func(n: Node):
		if n is RocketNode:
			n.landed.connect(func(_at): cams.map(func(c): c.came_down(n)))
			n.dropped.connect(func(old): cams.map(func(c): c.dropped(n, old))))


func add_cam(model: String) -> FilmCam:
	var c := FilmCam.new(model)
	c.main = main
	main.add_child(c)
	cams.append(c)
	return c


func unpack(goods: String) -> Carryable:
	if not Goods.CAMERAS.has(goods):
		return null
	var c := add_cam(goods)
	main.toast.call_deferred("%s: F records. %s" % [Goods.title(goods), "Look at a rocket, a board or a table and press E to strap it on. E at the ground puts it down." if c.facts().strap else "E puts it down, the wheel tilts it."], 9.0)
	return c


func things() -> Array:
	return cams


## Cameras that ride on a thing, or on the board inside it.
func on(thing: Node3D) -> Array:
	return cams.filter(func(c): return c.host == thing or thing is RocketNode and thing.board and c.host == thing.board)


# ---- the player's hands

## What a camera in hand would be strapped to if the player pressed E now: the ray's hit, or nothing.
func _place(c: FilmCam) -> Dictionary:
	var eye: Camera3D = main.player.cam
	var from := eye.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - eye.global_basis.z * Player.REACH, 3, [main.player.get_rid()])
	var hit: Dictionary = main.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or not c.facts().strap or hit.collider is FilmCam:
		return {}
	if hit.collider is Scooter.Grip:
		return hit.merged({"thing": hit.collider, "name": "scooter"})
	var flat: bool = hit.normal.y > 0.7
	if hit.collider is Furniture and not flat or hit.collider is Carryable and not hit.collider is Furniture:
		return hit.merged({"thing": hit.collider, "name": hit.collider.title})
	return {} if flat or hit.normal.y < -0.7 or hit.collider is Furniture else hit.merged({"thing": main.world, "name": "wall"})


func grab(held: Carryable, _at: Node3D) -> bool:
	if not held is FilmCam:
		return false
	var p := _place(held)
	if p.is_empty():
		return false
	main.player.held = null
	held.strap(p.thing, p.position, p.normal, -main.player.cam.global_basis.z)
	Sounds.play("rip", held.global_position, -16.0, 1.8)
	return true


func interact(held: Carryable, _at: Node3D) -> bool:
	if held is FilmCam:
		held.use(main)
	return held is FilmCam


func prompt(held: Carryable, at: Node3D, text: String) -> String:
	if held is FilmCam:
		var p := _place(held)
		return "E  %s      F  %s      mouse wheel  tilt it      R  %s" % ["strap it to the " + p.name if p else "put down the " + held.title, held.use_hint(), "look ahead" if held._yaw else "film yourself"]
	if held == null and at is FilmCam and at.can_carry():
		return "%s (%s):   E  %s      F  %s      R  turn it      mouse wheel  tilt it" % [at.title, at.state(), "take it off" if at.fixed else "pick up", at.use_hint()]
	return text


func _unhandled_input(e: InputEvent) -> void:
	if main.mode != "walk" or not e.is_pressed() or main.player.zooming:
		return
	var c: Node = main.player.held if main.player.held else main.player.target
	if not c is FilmCam:
		return
	if e is InputEventKey and e.physical_keycode == KEY_R and not e.echo:
		c.turn()
	elif e is InputEventMouseButton and e.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		c.nod(1.0 if e.button_index == MOUSE_BUTTON_WHEEL_UP else -1.0)


func _exit_tree() -> void:
	Film.settle()


# ---- at the computer

func _process(delta: float) -> void:
	_wait -= delta
	if _wait < 0.0:
		_wait = 0.25
		for c in cams:
			_plug(c)
	for c in cams:
		if c.plugged:
			c.battery = minf(c.battery + delta / CHARGE, 1.0)
			_copy(c, delta)
		elif c.fed:
			c.battery = minf(c.battery + delta / CHARGE, 1.0)


## A camera that lies close to a computer is on its cable. On the flying club's table it charges, too.
func _plug(c: FilmCam) -> void:
	var pc: Laptop = main.nearest_computer(c.global_position)
	var ride := c._ridden()
	var lies: bool = not c.held and c.can_carry() and not (ride is Carryable and ride.held)
	var there: bool = lies and not pc.held and pc.usb_point().distance_to(c.global_position) < NEAR
	var fed: bool = lies and not there and Airstrip.on_table(c.global_position)
	if there != (c.plugged != null) or there and c.plugged != pc or fed != c.fed:
		c.plugged = pc if there else null
		c.fed = fed
		Sounds.play("click", c.global_position, -8.0, 1.2 if there or fed else 0.9)
	if not there and not fed:
		if _cables.has(c):
			_cables[c].mesh.queue_free()
			_cables.erase(c)
			_copied.erase(c)
		return
	var ends := [c.global_position + Vector3(0, 0.01, 0), _socket(pc, c) if there else Airstrip.MID + Airstrip.TABLE_AT + Vector3(0.05, 0.02, 0)]
	if _cables.has(c) and _cables[c].ends[0].is_equal_approx(ends[0]) and _cables[c].ends[1].is_equal_approx(ends[1]):
		return
	if not _cables.has(c):
		var m := MeshInstance3D.new()
		m.material_override = MeshKit.mat(Color(0.08, 0.08, 0.09), 0.5)
		add_child(m)
		_cables[c] = {"mesh": m}
	_cables[c].ends = ends
	_cables[c].mesh.mesh = MeshKit.tube(MeshKit.arch(ends[0], ends[1], 0.07), 0.0018, 6)


## A laptop has a socket on either side, so that no cable hangs across its screen.
func _socket(pc: Laptop, c: FilmCam) -> Vector3:
	var at := pc.to_local(pc.usb_point())
	if Goods.MACHINES[pc.model].form == "laptop" and pc.to_local(c.global_position).x * at.x < 0.0:
		at.x = -at.x
	return pc.to_global(at)


func _copy(c: FilmCam, delta: float) -> void:
	if c.films.is_empty() or c.eye.recording:
		return
	var f := Film.find(c.films[0])
	_copied[c] = _copied.get(c, 0.0) + delta * COPY
	if f and (_copied[c] < f.seconds or not f.ready()):
		return
	_copied[c] = 0.0
	c.films.remove_at(0)
	if f:
		var v := Channel.add_video(main.bank, f, c.facts().lens)
		Sounds.play("pop", c.global_position, -14.0, 1.5)
		if not c.plugged.in_use:
			main.toast("\"%s\" is on the computer. Look at it in the Camera program, or upload it on TinkerTube." % v.title, 7.0)
		tidy()


## How far a camera's film is across, from 0 to 1, or -1 when there is nothing to copy.
func copying(c: FilmCam) -> float:
	var f := Film.find(c.films[0]) if c.plugged and c.films and not c.eye.recording else null
	return clampf(_copied.get(c, 0.0) / maxf(f.seconds, 0.1), 0.0, 1.0) if f else -1.0


## Keeps the films from filling the player's disk: those that are online already go first.
func tidy() -> void:
	var online := Channel.films(main.bank.videos.filter(func(v): return v.earned > 0.0))
	var waiting := Channel.films(main.bank.videos.filter(func(v): return v.earned <= 0.0)).filter(func(id): return not online.has(id))
	var lost := Film.make_room(online + waiting.slice(0, -1))
	if lost and Film.make_room(online) == 0 and waiting.any(func(id): return Film.find(id) and Film.find(id).pictures() == 0):
		main.toast("The disk for films was full, so the oldest ones can't be played any more. They can still be uploaded.", 8.0)


# ---- saving

## Everything a camera can be strapped to, by a name that is still right after loading.
func _hosts() -> Dictionary:
	var out := {"world": main.world}
	var rockets: Array = [main.rocket] + main.rockets.filter(func(r): return r != main.rocket)
	var lists := {"rocket": rockets, "board": main.boards, "furniture": main.furniture, "computer": main.computers, "miner": main.miners, "parcel": main.parcels, "stack": main.stacks, "spent": main.spent}
	for a in main.addons:
		if a != self:
			lists[a.key()] = a.things()
	for kind in lists:
		for i in lists[kind].size():
			out["%s:%d" % [kind, i]] = lists[kind][i]
	return out


func to_save() -> Variant:
	var names := _hosts()
	return {"sponsors": sponsors.deals, "cams": cams.map(func(c):
		var d: Dictionary = c.to_save()
		if c.eye.recording:  # up to here it is safe
			c.eye.film.seconds = c.eye.seconds
			c.eye.film.write_log()
			d.films.append(c.eye.film.id)
		d.at = main._xf(c)
		d.on = names.find_key(c.host) if c.fixed and is_instance_valid(c.host) else null
		return d)}


func from_save(d: Variant) -> void:
	sponsors.deals = d.get("sponsors", {})
	for s in d.get("cams", []):
		if Goods.CAMERAS.has(s.model):
			var c := add_cam(s.model)
			c.global_transform = main._to_xf(s.at)
			_finish.call_deferred(c, s)
	_sweep.call_deferred()


## Once every other part of the garage is there as well.
func _finish(c: FilmCam, s: Dictionary) -> void:
	c.from_save(s, _hosts().get(s.on) if s.get("on") else null)


func _sweep() -> void:
	var wanted := {}
	for id in Channel.films(main.bank.videos):
		wanted[id] = true
	for c in cams:
		for id in c.films:
			wanted[id] = true
	Film.sweep(wanted)
