class_name Oscilloscope
extends Furniture
## An oscilloscope for the bench. Its two probes hook into holes of a protoboard, and it draws what
## happens there on its own screen and in the board editor.

const REACH := 1.3  ## metres its leads reach
const TIMES := [1e-6, 2e-6, 5e-6, 1e-5, 2e-5, 5e-5, 1e-4, 2e-4, 5e-4, 1e-3, 2e-3, 5e-3, 1e-2, 2e-2, 5e-2, 0.1, 0.2, 0.5]
const VOLTS := [0.1, 0.2, 0.5, 1.0, 2.0, 5.0, 10.0]
const COLORS := [Color(1.0, 0.85, 0.2), Color(0.3, 0.85, 1.0)]
const NO_HOLE := Vector2i(-1, -1)

signal changed  ## probes or settings

var board: ProtoBoard
var probes: Array[Vector2i] = [NO_HOLE, NO_HOLE]
var time := 9  ## of TIMES, for one square
var volts := 3  ## of VOLTS
var rising := true
var wait := false
var hold := false
var picture := {}  ## as BoardSim.poll gives it

var _sent := []
var _view := SubViewport.new()
var _leads := Node3D.new()
var _drawn := []  ## where the leads ended when they were last drawn
var _fit := 0.0  ## seconds until the settings that suit the signal are known


func _init() -> void:
	super("scope")


func _ready() -> void:
	super()
	_view.size = Vector2i(560, 400)
	_view.disable_3d = true
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_view)
	var s := ScopeScreen.new()
	s.scope = self
	s.size = _view.size
	_view.add_child(s)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = _view.get_texture()
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	(find_child("glass", true, false) as MeshInstance3D).material_override = m
	_leads.top_level = true
	add_child(_leads)


func use_hint() -> String:
	return "" if board == null else "let it run on" if hold else "hold the picture"


func use(_main: Node) -> void:
	if board:
		set_hold(not hold)
		Sounds.play("click", global_position)


## Hooks a probe into a hole, or takes out the one that is there.
func clip(b: ProtoBoard, h: Vector2i) -> void:
	if board != b:
		take_off()
		board = b
	if h in probes:
		probes[probes.find(h)] = NO_HOLE
	else:
		probes[0 if probes[0] == NO_HOLE else 1] = h
	if probes == [NO_HOLE, NO_HOLE]:
		take_off()
		return
	hold = false
	fit()


func take_off() -> void:
	board = null
	probes = [NO_HOLE, NO_HOLE]
	picture = {}
	_fit = 0.0
	changed.emit()


## The probe the picture is lined up on.
func source() -> int:
	return 0 if probes[0] != NO_HOLE else 1


## Finds settings that show the signal well: first looks at it for a moment.
func fit() -> void:
	time = TIMES.find(1e-2)
	wait = false
	hold = false
	_fit = 0.45
	changed.emit()


func set_hold(on: bool) -> void:
	hold = on
	changed.emit()


func step_time(by: int) -> void:
	_fit = 0.0
	time = clampi(time + by, 0, TIMES.size() - 1)
	changed.emit()


func step_volts(by: int) -> void:
	volts = clampi(volts + by, 0, VOLTS.size() - 1)
	changed.emit()


## Squares from the bottom of the screen to where a probe's 0 V is drawn.
func zero(probe: int) -> float:
	if probes[0] != NO_HOLE and probes[1] != NO_HOLE:
		return 4.5 if probe == 0 else 0.5
	return 1.0


func stats(probe: int) -> PackedFloat64Array:
	return picture.stats[probe] if picture.has("stats") else PackedFloat64Array()


func _process(delta: float) -> void:
	if board and (not is_instance_valid(board) or board.fed_by_rocket or board.rig == null
			or board.global_position.distance_to(global_position) > REACH + 0.15):
		take_off()
	var want := []
	if board:
		var r := board.rig
		var at := probes.map(func(h): return -1 if h == NO_HOLE else r.hole(board, h))
		want = [r.sim, at[0], at[1], -1, TIMES[time] * 10.0, source(), rising, wait, hold]
	if want != _sent:
		if not _sent.is_empty() and (want.is_empty() or want[0] != _sent[0]):
			_sent[0].scope(-1, -1, -1, 1.0, 0, true, false, false)
		if not want.is_empty():
			want[0].callv("scope", want.slice(1))
		_sent = want
	if board:
		picture = board.rig.picture
	if _fit > 0.0:
		_fit -= delta
		if _fit <= 0.0:
			_settle()
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE if board else SubViewport.UPDATE_ONCE if _drawn else SubViewport.UPDATE_DISABLED
	_draw_leads()


func _settle() -> void:
	var s := stats(source())
	if s.is_empty():
		_fit = 0.1  # nothing to see yet, perhaps because the board is just starting: look again
		return
	# Three waves across the screen. What takes longer than a tenth of a second rolls by.
	var square: float = 0.3 / s[3] if s[3] > 0.0 and s[1] - s[0] > 0.2 else 0.2
	time = TIMES.find_custom(func(t): return t >= square * 0.999)
	var most := 0.5
	var both := not NO_HOLE in probes
	for i in 2:
		var of := stats(i)
		if not of.is_empty():
			most = maxf(most, of[1])
	volts = maxi(VOLTS.find_custom(func(v): return v * (3.3 if both else 6.6) >= most), 0)
	changed.emit()


func _draw_leads() -> void:
	var now := []
	if board:
		for i in 2:
			if probes[i] != NO_HOLE:
				now.append_array([global_transform * Vector3(-0.045 + i * 0.04, 0.022, 0.075), board.global_transform * board.hole_pos(probes[i].x, probes[i].y), i])
	if now == _drawn:
		return
	_drawn = now
	for c in _leads.get_children():
		c.queue_free()
	_leads.global_transform = Transform3D.IDENTITY
	for k in now.size() / 3:
		var a: Vector3 = now[k * 3]
		var b: Vector3 = now[k * 3 + 1]
		var i: int = now[k * 3 + 2]
		# The probe leans towards the scope, its hook in the hole.
		var lean := (Vector3(a.x - b.x, 0, a.z - b.z).normalized() * 0.55 + Vector3.UP).normalized()
		var grip := b + lean * 0.05
		var body := Node3D.new()
		_leads.add_child(body)
		body.transform = Transform3D(Basis(Quaternion(Vector3.UP, lean)), b)
		MeshKit.cyl(body, 0.0003, 0.014, MeshKit.mat(Color(0.85, 0.85, 0.87), 0.2, 0.9), Vector3(0, 0.007, 0), Vector3.ZERO, 0.0006, 8)
		MeshKit.cyl(body, 0.0018, 0.036, MeshKit.mat(Color(0.1, 0.1, 0.11), 0.4), Vector3(0, 0.032, 0), Vector3.ZERO, 0.0028, 14)
		MeshKit.cyl(body, 0.0031, 0.004, MeshKit.mat(COLORS[i], 0.4), Vector3(0, 0.044, 0), Vector3.ZERO, 0.0031, 14)
		var pts := PackedVector3Array()
		var far := a.distance_to(b)
		for s in 25:
			pts.append(grip.bezier_interpolate(grip + lean * far * 0.35, a + global_basis.z * far * 0.35, a, s / 24.0))
		MeshKit.add(_leads, MeshKit.tube(pts, 0.0014, 8), MeshKit.mat(Color(0.09, 0.09, 0.1), 0.5))


func _exit_tree() -> void:
	super()
	if not _sent.is_empty():
		_sent[0].scope(-1, -1, -1, 1.0, 0, true, false, false)
		_sent = []


func to_save(boards: Array) -> Dictionary:
	return {"board": boards.find(board) if board else -1, "probes": probes.map(func(h): return [h.x, h.y]),
		"time": time, "volts": volts, "rising": rising, "wait": wait}


func from_save(s: Dictionary, boards: Array) -> void:
	time = clampi(int(s.time), 0, TIMES.size() - 1)
	volts = clampi(int(s.volts), 0, VOLTS.size() - 1)
	rising = s.rising
	wait = s.wait
	if s.board >= 0 and s.board < boards.size():
		board = boards[int(s.board)]
		for i in 2:
			var h := Vector2i(int(s.probes[i][0]), int(s.probes[i][1]))
			probes[i] = h if board.has_hole(h.x, h.y) else NO_HOLE
	changed.emit()


## "20 us", "5 ms", "0.2 s"
static func seconds(t: float) -> String:
	if t < 0.9995e-3:
		return "%s us" % String.num(t * 1e6, 1 if t < 1e-4 else 0)
	return "%s ms" % String.num(t * 1e3, 1 if t < 1e-2 else 0) if t < 0.0995 else "%s s" % String.num(t, 2)


static func hertz(f: float) -> String:
	if f >= 1e6:
		return "%.2f MHz" % (f / 1e6)
	return "%.1f kHz" % (f / 1e3) if f >= 1e4 else "%.0f Hz" % f if f >= 100.0 else "%.1f Hz" % f


## What it measured at a probe, in words.
func words(probe: int) -> String:
	var s := stats(probe)
	if s.is_empty():
		return "nothing yet"
	if s[1] - s[0] < 0.05:
		return "steady at %.2f V" % s[2]
	var out := "%.2f to %.2f V, %.2f on average" % [s[0], s[1], s[2]]
	if s[3] > 0.0:
		out = "%s, high %d %% of the time (%s)\n%s" % [hertz(s[3]), roundi(s[4] * 100.0), seconds(s[4] / s[3]), out]
	return out


static func model_of(n: Node3D) -> Array:
	var shell := MeshKit.mat(Color(0.82, 0.83, 0.80), 0.55)
	var dark := MeshKit.mat(Color(0.12, 0.13, 0.15), 0.5)
	var size := Vector3(0.31, 0.15, 0.13)
	MeshKit.slab(n, Vector3(size.x, size.z, size.y), 0.012, shell, Vector3(0, size.y / 2 + 0.006, -size.z / 2)).rotation_degrees.x = 90
	MeshKit.box(n, Vector3(0.286, 0.128, 0.004), dark, Vector3(0, size.y / 2 + 0.006, size.z / 2))
	var glass := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.154, 0.11)
	glass.mesh = q
	glass.name = "glass"
	glass.material_override = MeshKit.mat(Color(0.01, 0.03, 0.03), 0.15)
	n.add_child(glass)
	glass.position = Vector3(-0.058, 0.088, size.z / 2 + 0.0025)
	for x in 3:
		for y in 2:
			MeshKit.cyl(n, 0.0085 if y else 0.006, 0.012, MeshKit.mat(Color(0.28, 0.3, 0.33), 0.4), Vector3(0.048 + x * 0.034, 0.116 - y * 0.032, size.z / 2 + 0.007), Vector3(90, 0, 0), 0.0075 if y else 0.0052, 24)
	for i in 2:
		var at := Vector3(-0.045 + i * 0.04, 0.022, size.z / 2)
		MeshKit.cyl(n, 0.0062, 0.012, MeshKit.mat(Color(0.75, 0.75, 0.78), 0.25, 0.95), at + Vector3(0, 0, 0.006), Vector3(90, 0, 0), 0.0062, 20)
		MeshKit.cyl(n, 0.009, 0.002, MeshKit.mat(COLORS[i], 0.4), at + Vector3(0, 0, 0.003), Vector3(90, 0, 0), 0.009, 24)
	for i in 4:
		MeshKit.box(n, Vector3(0.016, 0.008, 0.005), MeshKit.mat(Color(0.35, 0.37, 0.4) if i else Color(0.15, 0.55, 0.3), 0.4), Vector3(0.042 + i * 0.024, 0.045, size.z / 2 + 0.003))
	MeshKit.label(n, "SAWTOOTH 2-100", Vector3(0.082, 0.022, size.z / 2 + 0.0025), 7.0, Color(0.85, 0.87, 0.9), Vector3.ZERO)
	for x in [-1, 1]:
		for z in [-1, 1]:
			MeshKit.cyl(n, 0.008, 0.008, dark, Vector3(x * 0.13, 0.004, z * 0.045))
	return [[Vector3(size.x, size.y + 0.006, size.z), Vector3(0, (size.y + 0.006) / 2, 0)]]
