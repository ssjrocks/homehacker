class_name Tunes
## What old appliances sound like when they run. Made from arithmetic like all sounds, at the few
## thousand samples a second that a small loudspeaker is good for.

const RATE := 11025
## Notes as half tones above A at 220 Hz, one each eighth; -99 is a rest.
const RADIO := [3, 7, 10, 15, 14, 10, 7, 10, 5, 8, 12, 17, 15, 12, 8, 12, 3, 7, 10, 15, 19, 15, 10, 7, 5, 8, 12, 10, 8, 7, 5, -99]
const BASS := [-9, -9, -4, -4, -9, -9, -2, -9]
const PHONE := [22, 20, 12, 14, 19, 17, 8, 10, 17, 15, 7, 10, 15, -99, -99, -99]

static var _made := {}


static func of(model: String) -> AudioStream:
	if not model in ["radio", "phone"]:
		return Sounds.fan()
	if not _made.has(model):
		_made[model] = _radio() if model == "radio" else _phone()
	return _made[model]


static func _hz(note: int) -> float:
	return 220.0 * pow(2.0, note / 12.0)


static func _loop(data: PackedByteArray) -> AudioStreamWAV:
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = data
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = data.size() / 2
	return w


## A little dance band, through a loudspeaker the size of a biscuit.
static func _radio() -> AudioStreamWAV:
	var each := int(RATE * 0.21)
	var data := PackedByteArray()
	data.resize(RADIO.size() * each * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in RADIO.size():
		var tune := _hz(RADIO[i]) * TAU / RATE
		var low := _hz(BASS[i / 4]) * TAU / RATE
		for k in each:
			var t := float(k) / RATE
			var v := 0.0 if RADIO[i] < -50 else (sin(k * tune) + 0.4 * sin(k * tune * 2.0) + 0.2 * sin(k * tune * 3.0)) * exp(-t * 6.0) * 0.32
			v += sin((k + (i % 2) * each) * low) * exp(-(t + (i % 2) * 0.21) * 4.0) * 0.3
			v += rng.randf_range(-1.0, 1.0) * (0.16 * exp(-t * 45.0) if i % 2 else 0.0) + rng.randf_range(-0.012, 0.012)
			data.encode_s16((i * each + k) * 2, int(clampf(v * minf(1.0, t * 400.0), -1.0, 1.0) * 26000.0))
	return _loop(data)


static func _phone() -> AudioStreamWAV:
	var each := int(RATE * 0.13)
	var data := PackedByteArray()
	data.resize((PHONE.size() + 14) * each * 2)
	for i in PHONE.size():
		if PHONE[i] < -50:
			continue
		var tune := _hz(PHONE[i]) / RATE
		for k in each:
			data.encode_s16((i * each + k) * 2, 5200 if fmod(k * tune, 1.0) < 0.5 and k < each * 0.9 else 0)
	return _loop(data)
