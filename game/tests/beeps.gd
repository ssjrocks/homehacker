extends "res://tests/kit.gd"
## Listens to beeps: their pitch, a tune a sketch plays with tone(), silence, and that taking apart
## what beeps leaves the sound of the game running (docs/decisions.md, 2026-12-26, one wave).

const TUNE := """
int BUZZER = 3;
int NOTES[] = {523, 659, 784, 1047, 262};

void setup() {
  Serial.begin(115200);
}

void loop() {
  for (int hz : NOTES) {
    tone(BUZZER, hz, 300);
    delay(500);
  }
  delay(700);
}
"""

var _cap := AudioEffectCapture.new()
var _board: ProtoBoard
var _piezo := Node3D.new()
var _over := false


func steps() -> void:
	_cap.buffer_length = 2.0
	AudioServer.add_bus_effect(0, _cap)
	main.player.set_process(false)
	main.player.set_physics_process(false)
	_board = main.add_board()
	_board.put_down(Vector3(0, 0, 30), 0.0)
	_board.set_process(false)
	_board.add_child(_piezo)
	main.player.global_position = Vector3(0, 0, 32)
	var part := OS.get_environment("HH_PART")
	for p in ["notes", "freed", "tune"]:
		if part in ["", p]:
			await call(p)


## Single notes, high and low.
func notes() -> void:
	for hz in [31.0, 95.0, 440.0, 2800.0, 9000.0]:
		await keep(hz, 0.3)
		_cap.clear_buffer()
		await keep(hz, 0.8)
		var got := pitch(_cap.get_buffer(_cap.get_frames_available()))
		check(absf(got / hz - 1.0) < 0.015, "%d Hz sounds like %.1f Hz" % [hz, got])
	for hz in [0.0, 40000.0, NAN]:
		await keep(600.0, 0.2)
		await keep(hz, 0.2)
		_cap.clear_buffer()
		await keep(hz, 0.2)
		check(loud(_cap.get_buffer(_cap.get_frames_available())) < 0.0001, "silence at %s Hz" % hz)
	await keep(600.0, 0.2)
	await wait(0.3)
	_cap.clear_buffer()
	await wait(0.2)
	check(loud(_cap.get_buffer(_cap.get_frames_available())) < 0.0001, "silence when nobody asks for a beep any more")


func keep(hz: float, seconds: float) -> void:
	var end := Time.get_ticks_msec() + seconds * 1000.0
	while Time.get_ticks_msec() < end:
		_board._buzz(999, _piezo, hz)
		await process_frame


## Takes away many beeping things and fills the memory they leave with numbers that would be nonsense
## as a speed. The sound thread must not look there.
func freed() -> void:
	var guard := Thread.new()  # a hanging sound thread stops the whole game at its next sound
	guard.start(_guard)
	var filled := []
	var count := 0
	for round_ in 40:
		var spots := range(12).map(func(_i): return Node3D.new())
		for s in spots:
			_board.add_child(s)
		var end := Time.get_ticks_msec() + 70
		while Time.get_ticks_msec() < end:
			for i in spots.size():
				_board._buzz(1000 + i, spots[i], 300.0 + 40.0 * i)
			await process_frame
		for s in spots:
			count += s.find_children("*", "AudioStreamPlayer3D", true, false).filter(func(p): return p.playing).size()
			s.free()
		filled.clear()
		for size in range(60, 260, 2):
			for k in 12:
				var f := PackedFloat32Array()
				f.resize(size)
				f.fill(-1000.0)
				filled.append(f)
		await wait(0.03)
	await wait(0.5)
	var ago := AudioServer.get_time_since_last_mix()
	check(count > 400, "%d beeping parts taken away" % count)
	check(ago < 0.3, "and the sound goes on, last heard of %.2f s ago" % ago)
	if ago >= 0.3:  # the game would never close
		print("STOPPED, %d failures" % failures)
		OS.kill(OS.get_process_id())
	_over = true
	guard.wait_to_finish()


func _guard() -> void:
	for i in 250:
		OS.delay_msec(100)
		if _over:
			return
	print("FAIL  taking away what beeps hangs the game")
	print("STOPPED, 1 failures")
	OS.kill(OS.get_process_id())


## What a sketch plays with tone().
func tune() -> void:
	var ide: AppIde = main.laptop.desk.ide
	var b: ProtoBoard = main.boards[0]
	Builds.lay(b, "Button and buzzer")
	var chip: int = b.chips()[0].id
	b.plug(chip, main.laptop)
	ide.refresh_ports()
	DirAccess.make_dir_recursive_absolute(Paths.sketches().path_join("tune"))
	ide._write(Paths.sketches().path_join("tune/tune.ino"), TUNE)
	ide.open("tune")
	ide.choose(chip)
	ide.compile(true)
	await until(func(): return not ide.busy, 90)
	await need(ide._out.get_parsed_text().contains("Uploaded"), "a sketch with a tune compiles and uploads")
	main.player.global_position = b.global_position + Vector3(0, -0.5, 1.5)
	var buzzer: int = b.parts.filter(func(p): return p.kind == "buzzer")[0].id
	await until(func(): return b.looks[buzzer].level > 0.0, 10)
	_cap.clear_buffer()
	var all := PackedVector2Array()
	for i in 65:  # six and a half seconds, which hold the five notes at least once from start to end
		await wait(0.1)
		all.append_array(_cap.get_buffer(_cap.get_frames_available()))
	# Cut where it gets loud or quiet, looked at in slices of 5 ms.
	var rate := AudioServer.get_mix_rate()
	var slice := int(rate * 0.005)
	var runs := []  # [loud, first slice, how many]
	for i in all.size() / slice:
		var on := loud(all.slice(i * slice, (i + 1) * slice)) > 0.05
		if runs.is_empty() or runs[-1][0] != on:
			runs.append([on, i, 0])
		runs[-1][2] += 1
	var hz := []
	var notes_ := []
	var gaps := []
	for r in runs.slice(1, -1):  # the first and the last may be cut off
		if r[0]:
			hz.append(roundi(pitch(all.slice((r[1] + 4) * slice, (r[1] + r[2]) * slice))))  # after it has faded in
			notes_.append(r[2] * 5)
		else:
			gaps.append(r[2] * 5)
	var want := [523, 659, 784, 1047, 262]
	var from := range(hz.size()).filter(func(i): return absi(hz[i] - 523) < 8)
	var five: Array = hz.slice(from[0], from[0] + 5) if from else []
	check(five.size() == 5 and range(5).all(func(i): return absf(five[i] / float(want[i]) - 1.0) < 0.015), "the tune is heard as written, %s: %s" % [want, hz])
	# Without a sound card the engine mixes 93 ms at a time, so a note can come out one of those longer or shorter.
	check(notes_.all(func(ms): return absi(ms - 300) < 120), "each note lasts 300 ms: %s" % [notes_])
	check(gaps.size() >= 5 and gaps.all(func(ms): return absi(ms - 200) < 120 or absi(ms - 900) < 120), "with silence between them, 200 ms and 900 ms after the last: %s" % [gaps])


## How often a second the wave comes round, counted where it crosses the middle upwards.
func pitch(f: PackedVector2Array) -> float:
	var top := 0.0
	for v in f:
		top = maxf(top, absf(v.x))
	var up := true  # half a turn at the start doesn't count
	var first := -1
	var last := -1
	var turns := 0
	for i in f.size():
		if up and f[i].x < -top * 0.3:
			up = false
		elif not up and f[i].x > top * 0.3:
			up = true
			if first < 0:
				first = i
			else:
				turns += 1
			last = i
	return turns * AudioServer.get_mix_rate() / maxf(1.0, last - first)


func loud(f: PackedVector2Array) -> float:
	var top := 0.0
	for v in f:
		top = maxf(top, maxf(absf(v.x), absf(v.y)))
	return top
