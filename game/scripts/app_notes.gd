class_name AppNotes
extends VBoxContainer
## The maker's own notes: what to build first, and how the garage works.

const TEXT := """[font_size=30][b]Bench to rocket[/b][/font_size]

[font_size=20][b]1.  Make an LED blink[/b][/font_size]
Leave the laptop with Esc and open the protoboard with F. Place an [b]ESP32-C3 SuperMini[/b] across the middle gap. Run GPIO 4 through a [b]220 ohm resistor[/b] to an LED's long leg, and its short leg to GND. Or pick [b]Blink[/b] under Ready-made boards.
Use the [b]USB cable[/b] tool on the chip. Back here, open Sketchbook, choose [b]blink[/b] and press Upload.

[font_size=20][b]2.  Build the flight logger[/b][/font_size]
On a board of its own (there is a stack by the drawers): ESP32-C3, [b]BMP280[/b], [b]MPU-6050[/b] and a [b]LiPo cell[/b].
     SDA of both sensors to GPIO 6, SCL to GPIO 7
     VCC to 3V3, GND to GND, the BMP280's CSB to 3V3 and SDO to GND
     LiPo plus to the 5V pin, minus to GND
Upload [b]rocket_logger[/b] and watch the serial monitor: it says which sensors it found.
[b]Solder everything.[/b] A launch pushes with 50 g or more, and loose parts fall out.

[font_size=20][b]3.  Launch[/b][/font_size]
Unplug the USB cable. Carry the board to the rocket and press F to put it in the nose. Set water, fins and parachute in the rocket's panel: a third full flies highest, and stability must be above 1.
Stand the rocket on the pad in the field. Pump it up at the orange box, stand back, and launch.

[font_size=20][b]4.  Read the flight[/b][/font_size]
Find the rocket. On the garage Wi-Fi the logger has a page of its own: open the Browser, press Devices, and download flight.csv. Or plug in USB and send [b]d[/b] in the serial monitor, then Save as CSV.
The recording takes 25 seconds, then it is saved to the chip's flash, where it survives a flat battery.

[font_size=20][b]Good to know[/b][/font_size]
The laptop goes anywhere: E picks it up and puts it down, F opens it.
Sketches are real files in a real folder. Open folder shows them, so any editor works.
The Wi-Fi is [b]%s[/b], password [b]%s[/b].
A GPS needs open sky. It finds nothing in the garage.
""" % [Game.WIFI_SSID, Game.WIFI_PASSWORD]

var desk: Desk


func _ready() -> void:
	var t := RichTextLabel.new()
	t.bbcode_enabled = true
	t.text = TEXT
	t.size_flags_vertical = SIZE_EXPAND_FILL
	t.add_theme_stylebox_override("normal", Ui.box(Color(0.97, 0.95, 0.88), 4, Color.TRANSPARENT, Vector2(60, 34)))
	t.add_theme_color_override("default_color", Color(0.16, 0.15, 0.14))
	t.add_theme_font_size_override("normal_font_size", 17)
	t.add_theme_font_size_override("bold_font_size", 17)
	t.add_theme_constant_override("line_separation", 3)
	add_child(t)
