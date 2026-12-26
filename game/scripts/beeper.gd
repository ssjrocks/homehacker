class_name Beeper
extends AudioStreamPlayer3D
## What buzzers beep with and motors hum with: one square wave that goes round and round, faster for a
## higher note. It falls silent when nobody asks for a note any more.
##
## Don't use an AudioStreamGenerator for this: Godot 4.7 still asks one for its speed after it was
## freed, and what it finds there can hang the sound of the whole game, so that it doesn't even close
## (https://github.com/godotengine/godot/pull/124816, mended in 4.8).

const RATE := 44100
const TURN := 256  ## samples in one turn of the wave
const LOWEST := 1.0  ## hertz
const HIGHEST := 20000.0  ## nobody hears more

static var _wave: AudioStreamWAV
var _unasked := 0  ## frames since somebody asked for a note


func _init() -> void:
	if _wave == null:
		_wave = _square()
	stream = _wave
	set_process(false)


## Sounds at that pitch from now on; 0 is silence. To be called every frame.
func note(hz: float) -> void:
	_unasked = 0
	if not (hz >= LOWEST and hz <= HIGHEST):
		_hush()
		return
	pitch_scale = hz * TURN / RATE
	if not playing:
		play()
		set_process(true)


func _process(_delta: float) -> void:
	_unasked += 1
	if _unasked > 4:
		_hush()


func _hush() -> void:
	if playing:
		stop()
	set_process(false)


static func _square() -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize((TURN + 1) * 2)  # one more, like the first: Godot 4.7 plays the sample after the last one, too
	for i in TURN + 1:
		data.encode_s16(i * 2, 16384 if i % TURN < TURN / 2 else -16384)
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = TURN
	return w
