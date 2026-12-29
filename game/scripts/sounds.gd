class_name Sounds
extends Node
## Every sound is made from arithmetic when the game starts; there are no audio files.

const RATE := 44100
static var _it: Sounds
var _clips := {}


func _ready() -> void:
	_it = self
	_clips.tap = _make(0.09, func(t, n): return (sin(t * 1100.0) * 0.6 + n * 0.4) * exp(-t * 70.0))
	_clips.step = _make(0.14, func(t, n): return (n * 0.8 + sin(t * 420.0) * 0.4) * exp(-t * 40.0) * minf(1.0, t * 250.0), 0.8)
	_clips.click = _make(0.03, func(t, n): return (n * 0.5 + sin(t * 9000.0) * 0.5) * exp(-t * 260.0))
	_clips.pop = _make(0.08, func(t, n): return sin(t * 2200.0 * (1.0 - t * 3.0)) * exp(-t * 60.0) + n * 0.2 * exp(-t * 200.0))
	_clips.sizzle = _make(0.45, func(t, n): return n * 0.35 * exp(-t * 6.0) * (0.6 + 0.4 * sin(t * 180.0)))
	_clips.pump = _make(0.35, func(t, n): return n * 0.6 * sin(clampf(t / 0.35, 0, 1) * PI) + sin(t * 300.0) * 0.12 * exp(-t * 12.0), 0.6)
	_clips.bang = _make(0.5, func(t, n): return (n * exp(-t * 14.0) + sin(t * 380.0) * exp(-t * 20.0)) * 0.9)
	# A water rocket: a wet roar for a tenth of a second, then a sharp hiss of air.
	_clips.whoosh = _make(1.4, func(t, n): return clampf((n * 1.6 * exp(-t * 3.5) + sin(t * 260.0 + n) * 0.6 * exp(-t * 18.0)), -1.0, 1.0), 0.45)
	_clips.thud = _make(0.4, func(t, n): return (sin(t * 330.0 * exp(-t * 4.0)) * 0.9 + n * 0.35) * exp(-t * 14.0), 0.7)
	# Steel on something hard, which rings for a moment, and two frames that bump into each other.
	_clips.clang = _make(0.5, func(t, n): return (n * exp(-t * 90.0) + (sin(t * 11800.0) * 0.4 + sin(t * 18700.0) * 0.3 + sin(t * 27100.0) * 0.2) * exp(-t * 13.0)) * 0.9)
	_clips.clack = _make(0.12, func(t, n): return (n * 0.7 + sin(t * 2900.0) * 0.4 + sin(t * 5300.0) * 0.2) * exp(-t * 55.0), 0.3)
	_clips.wrong = _make(0.18, func(t, _n): return sin(t * 900.0) * 0.4 * exp(-t * 8.0))
	_clips.bell = _make(1.5, func(t, _n):
		var u: float = t if t < 0.55 else t - 0.55
		var hz := 4100.0 if t < 0.55 else 3250.0
		return (sin(u * hz) * 0.6 + sin(u * hz * 2.0) * 0.18) * exp(-u * 3.2))
	_clips.coin = _make(0.35, func(t, _n): return (sin(t * (6200.0 if t < 0.07 else 8300.0))) * 0.4 * exp(-t * 9.0))
	_clips.rip = _make(0.4, func(t, n): return n * 0.55 * exp(-t * 5.0) * (0.55 + 0.45 * sin(t * 260.0)))
	_clips.fizz = _make(0.9, func(t, n): return n * exp(-t * 5.0) * (1.0 if fmod(t * 37.0, 1.0) < 0.4 else 0.3))


## `fn` gets the time and a noise value; `soft` low-passes the noise.
func _make(seconds: float, fn: Callable, soft := 0.0) -> AudioStreamWAV:
	var count := int(seconds * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var n := 0.0
	for i in count:
		n = lerpf(rng.randf_range(-1.0, 1.0), n, soft)
		var t := float(i) / RATE
		data.encode_s16(i * 2, int(clampf(fn.call(t, n) * minf(1.0, t * 2000.0), -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	return w


## One that somebody else has worked out, for `play`.
static func add(clip: String, sound: AudioStreamWAV) -> void:
	_it._clips[clip] = sound


static func play(clip: String, at: Vector3, db := -8.0, pitch := 1.0, reach := 40.0) -> void:
	if _it == null:
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = _it._clips[clip]
	p.volume_db = db
	p.pitch_scale = pitch
	p.max_distance = reach
	p.unit_size = 4.0
	p.finished.connect(p.queue_free)
	_it.add_child(p)
	p.global_position = at
	p.play()


## A fan, going round and round for ever.
static func fan() -> AudioStreamWAV:
	if not _it._clips.has("fan"):
		var w := _it._make(1.5, func(t, n): return n * 0.55 + sin(t * TAU * 120.0) * 0.12 + sin(t * TAU * 240.0) * 0.05, 0.8)
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_end = w.data.size() / 2
		_it._clips.fan = w
	return _it._clips.fan


## A rocket motor, for as long as it burns.
static func burn() -> AudioStreamWAV:
	if not _it._clips.has("burn"):
		var w := _it._make(1.2, func(t, n): return clampf(n * 1.5 + sin(t * TAU * 95.0 + n * 2.0) * 0.18, -1.0, 1.0), 0.55)
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = int(RATE * 0.05)
		w.loop_end = w.data.size() / 2
		_it._clips.burn = w
	return _it._clips.burn


## Water and air that keep streaming out of a narrow nozzle, for as long as it is played.
static func jet() -> AudioStreamWAV:
	if not _it._clips.has("jet"):
		var w := _it._make(1.2, func(t, n): return clampf(n * 1.3 * (0.85 + 0.15 * sin(t * TAU * 35.0)), -1.0, 1.0), 0.35)
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = int(RATE * 0.05)
		w.loop_end = w.data.size() / 2
		_it._clips.jet = w
	return _it._clips.jet


## A sound that is heard the same wherever the player is.
static func tell(clip: String, db := -12.0) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = _it._clips[clip]
	p.volume_db = db
	_it.add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
