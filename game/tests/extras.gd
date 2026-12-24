extends "res://tests/kit.gd"
## The other parts: button, knob and buzzer with the beeper example and the plotter; a screen driven
## over I2C by a sketch without any library; a table saved from the serial monitor.

const SCREEN := """
#include <Wire.h>
void cmd(std::initializer_list<uint8_t> c) {
  Wire.beginTransmission(0x3C); Wire.write(0x00);
  for (uint8_t b : c) Wire.write(b);
  Wire.endTransmission();
}
void setup() {
  Serial.begin(115200);
  Wire.begin(6, 7);
  cmd({0xAE, 0x20, 0x00, 0x21, 0, 127, 0x22, 0, 7, 0x8D, 0x14, 0xA1, 0xC8, 0xAF});
  for (int i = 0; i < 1024; i += 16) {       // a bar on the left half of every row
    Wire.beginTransmission(0x3C); Wire.write(0x40);
    for (int k = 0; k < 16; k++) Wire.write((i + k) % 128 < 64 ? 0xFF : 0x00);
    Wire.endTransmission();
  }
  delay(1500);
  Serial.println("t_s,height_m");
  for (int i = 0; i < 20; i++) Serial.printf("%.1f,%d\\n", i * 0.1, i * i);
}
void loop() { delay(100); }
"""


func upload(b: ProtoBoard, sketch: String) -> int:
	var ide: AppIde = main.laptop.desk.ide
	var chip: int = b.chips()[0].id
	b.plug(chip, main.laptop)
	ide.refresh_ports()
	ide.open(sketch)
	ide.choose(chip)
	ide.compile(true)
	await until(func(): return not ide.busy, 90)
	await need(ide._out.get_parsed_text().contains("Uploaded"), sketch + " compiles and uploads")
	return chip


func one(b: ProtoBoard, kind: String) -> int:
	return b.parts.filter(func(p): return p.kind == kind)[0].id


func steps() -> void:
	var ide: AppIde = main.laptop.desk.ide
	var b: ProtoBoard = main.boards[0]
	Builds.lay(b, "Button and buzzer")
	var chip := await upload(b, "beeper")
	main.open_laptop()
	main.laptop.desk.show_app("Sketchbook")
	ide._tabs.current_tab = 2
	var buzzer := one(b, "buzzer")
	await until(func(): return "hz:0" in str(b.logs[chip]), 8)
	check(b.looks[buzzer].level == 0.0, "quiet until the button is pressed")
	b.set_input(one(b, "button"), 1.0)
	check(await until(func(): return b.looks[buzzer].level > 0.0, 5), "the button beeps")
	await wait(0.6)
	var middle: float = b.looks[buzzer].level
	b.set_input(one(b, "pot"), 0.9)
	await wait(0.6)
	var high: float = b.looks[buzzer].level
	check(absf(middle - 1424.0) < 120.0 and high > middle + 600.0, "the knob sets the pitch: %d Hz, then %d Hz" % [middle, high])
	await wait(0.5)
	check("knob_mV" in ide._plot.names and "hz" in ide._plot.names, "the plotter draws " + ", ".join(ide._plot.names))
	await shot("extras_1_plotter")
	b.set_input(one(b, "button"), 0.0)
	check(await until(func(): return b.looks[buzzer].level == 0.0, 5), "and it stops")

	var s: ProtoBoard = main.add_board()
	s.global_position = b.global_position + Vector3(0.0, 0.0, 0.12)
	s.add_part({"kind": "esp32c3", "c": 0, "y": 6, "rot": 0})
	s.add_part({"kind": "oled", "c": 12, "y": 5, "rot": 0})
	for w in [[1, 4, 1, 1], [2, 4, 2, 0], [12, 4, 12, 1], [13, 4, 13, 0], [14, 4, 2, 13], [15, 4, 1, 13]]:
		await need(s.add_wire(Vector2i(w[0], w[1]), Vector2i(w[2], w[3]), "red") >= 0, "wire %s" % [w])
	DirAccess.make_dir_recursive_absolute(Paths.sketches().path_join("screen"))
	ide._write(Paths.sketches().path_join("screen/screen.ino"), SCREEN)
	chip = await upload(s, "screen")
	var oled := one(s, "oled")
	var half := func() -> bool:
		var f: PackedByteArray = s.looks[oled].get("frame", PackedByteArray())
		if f.size() != 1024:
			return false
		for i in 1024:
			if f[i] != (0xFF if i % 128 < 64 else 0):
				return false
		return true
	check(await until(half, 8), "the sketch's picture is on the screen, every pixel")
	await until(func(): return "1.9,361" in str(s.logs[chip]), 8)
	ide.save_log()
	var data: AppData = main.laptop.desk.data
	check(data.names == PackedStringArray(["t_s", "height_m"]) and data.columns[1].size() == 20 and data.columns[1][19] == 361.0,
		"the printed table is saved and opened: %s, %d rows" % [", ".join(data.names), data.columns[0].size() if data.columns else 0])
	main.close_laptop()
	main.open_bench(s)
	await wait(1.0)
	await shot("extras_2_screen")
