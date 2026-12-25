extends "res://tests/kit.gd"
## Uploading from the sketchbook, first through the cable and then over Wi-Fi: the list of boards, a
## sketch that asks for a password, one that takes no more updates, and a board out of reach.


func steps() -> void:
	var l: Laptop = main.laptop
	var ide: AppIde = l.desk.ide
	var b: ProtoBoard = main.boards[0]
	Builds.lay(b, "Rocket logger")  # it has a battery
	var chip: int = b.chips()[0].id
	b.plug(chip, l)
	await need(await until(func(): return l.wifi.on.get("ssid", "") == "garage", 5), "the laptop is on the garage's Wi-Fi")
	ide.open("web_switch")
	ide.refresh_ports()
	ide.choose(chip)
	await upload(ide)
	check(ide._out.get_parsed_text().contains("Uploaded in"), "through the cable: " + last(ide))
	b.unplug(chip)
	ide.refresh_ports()
	main.open_laptop(l)
	l.desk.show_app("Sketchbook")
	await need(await until(func(): return not ide.on_the_net().is_empty(), 25), "without the cable it is on the network")
	await wait(1.3)
	var t: Dictionary = ide.target()
	check(t.air != "" and t.id == chip, "and chosen for the next upload: " + ide._ports.get_item_text(ide._ports.selected))

	# Over Wi-Fi, a sketch of the player's own that wants a password from then on.
	ide.new_sketch()
	ide._code.text = """#include <MakerUpdates.h>
#include <WiFi.h>

void setup() {
  Serial.begin(115200);
  WiFi.begin("garage", "solderfumes");
  allowUpdates("secret");
  Serial.println("my own");
}

void loop() {
  delay(10);
}
"""
	var seen := [0.0]
	var watch := func(): seen[0] = maxf(seen[0], b.sending.get(chip, 0.0))
	process_frame.connect(watch)
	await upload(ide)
	process_frame.disconnect(watch)
	check(ide._out.get_parsed_text().contains("Uploaded in"), "over Wi-Fi: " + last(ide))
	check(seen[0] > 0.5, "the laptop showed how far it was: %d %%" % roundi(seen[0] * 100))
	await shot("updates_1_done")
	check(await until(func(): return ide.on_the_net().size() == 1, 25), "the new sketch is on the network")
	ide.refresh_ports()
	ide.open("blink")
	await upload(ide)
	check(ide._out.get_parsed_text().contains("asks for its password") and ide._password.visible, "it wants its password: " + last(ide))
	await shot("updates_2_password")
	ide._password.text = "secret"
	await upload(ide)
	check(ide._out.get_parsed_text().contains("Uploaded in") and ide._out.get_parsed_text().contains("needs the USB cable"), "with it, blink goes in: " + last(ide))
	await until(func(): return ide.on_the_net().is_empty(), 5)
	await wait(1.5)
	check(ide.on_the_net().is_empty(), "blink has no Wi-Fi, so the board is gone from the list")
	check(ide.target().air == "", "another line is chosen: " + ide._ports.get_item_text(ide._ports.selected))

	# The cable always works. Then the board goes too far away in the middle of it.
	b.plug(chip, l)
	ide.refresh_ports()
	ide.choose(chip)
	ide.open("web_switch")
	await upload(ide)
	b.unplug(chip)
	await need(await until(func(): return not ide.on_the_net().is_empty(), 25), "back on the network")
	ide.refresh_ports()
	ide.open("blink")
	ide.compile(true)
	await until(func(): return b.sending.get(chip, 0.0) > 0.2, 60)
	var back := b.global_position
	b.global_position += Vector3(0, 0, 400)
	await until(func(): return not ide.busy, 60)
	check(ide._out.get_parsed_text().contains("still has its old sketch"), "out of reach: " + last(ide))
	b.global_position = back
	check(await until(func(): return not ide.on_the_net().is_empty(), 40), "and there it is again, with the old one")
	main.close_laptop()


func upload(ide: AppIde) -> void:
	ide.compile(true)
	await until(func(): return not ide.busy, 120)


func last(ide: AppIde) -> String:
	return ide._out.get_parsed_text().strip_edges().get_slice("\n", ide._out.get_parsed_text().strip_edges().get_slice_count("\n") - 1)
