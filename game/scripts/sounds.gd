class_name Sounds
extends Node
## Every sound is made from arithmetic when the game starts; there are no audio files.

const RATE := 44100
static var _it: Sounds
var _clips := {}


func _ready() -> void:
	_it = self
	_clips.tap = _make(0.09, func(t, n): return (sin(t * 1100.0) * 0.6 + n * 0.4) * exp(-t * 70.0))
	_clips.step = _make(0.12, func(t, n): return (n * 0.7 + sin(t * 420.0) * 0.5) * exp(-t * 45.0))
	_clips.click = _make(0.03, func(t, n): return (n * 0.5 + sin(t * 9000.0) * 0.5) * exp(-t * 260.0))
	_clips.pop = _make(0.08, func(t, n): return sin(t * 2200.0 * (1.0 - t * 3.0)) * exp(-t * 60.0) + n * 0.2 * exp(-t * 200.0))
	_clips.sizzle = _make(0.45, func(t, n): return n * 0.35 * exp(-t * 6.0) * (0.6 + 0.4 * sin(t * 180.0)))
	_clips.pump = _make(0.35, func(t, n): return n * 0.5 * sin(clampf(t / 0.35, 0, 1) * PI) + sin(t * 300.0) * 0.12 * exp(-t * 12.0))
	_clips.bang = _make(0.5, func(t, n): return (n * exp(-t * 14.0) + sin(t * 380.0) * exp(-t * 20.0)) * 0.9)
	# A water rocket: a wet roar for a tenth of a second, then a sharp hiss of air.
	_clips.whoosh = _make(1.4, func(t, n): return clampf((n * 1.6 * exp(-t * 3.5) + sin(t * 260.0 + n) * 0.6 * exp(-t * 18.0)), -1.0, 1.0), 0.45)
	_clips.thud = _make(0.4, func(t, n): return (sin(t * 330.0 * exp(-t * 4.0)) * 0.9 + n * 0.35) * exp(-t * 14.0), 0.7)
	_clips.wrong = _make(0.18, func(t, _n): return sin(t * 900.0) * 0.4 * exp(-t * 8.0))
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
