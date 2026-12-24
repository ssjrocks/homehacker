class_name AppNotes
extends VBoxContainer
## The maker's own notes: what to build first, and how the garage works.

const TEXT := """[font_size=30][b]Bench to rocket[/b][/font_size]

[font_size=20][b]1.  Make an LED blink[/b][/font_size]
Leave the laptop with Esc and open the protoboard with F. Place an [b]ESP32-C3 SuperMini[/b] across the middle gap. Run GPIO 4 through a [b]220 ohm resistor[/b] to an LED's long leg, and its short leg to GND. Or pick [b]Blink[/b] under Ready-made boards.
Use the [b]USB cable[/b] tool on the chip. Back here, open Sketchbook, choose [b]blink[/b] and press Upload.

[font_size=20][b]Running on a battery[/b][/font_size]
Place a [b]LiPo cell[/b]: first click plus, on the [b]5V[/b] pin's strip, then minus, on the [b]GND[/b] pin's strip. Both are needed, or no current flows. The sketch you uploaded stays on the chip and starts by itself. Click the battery to switch it on and off.
Point at any hole to see what it is connected to. The wrong way round kills the chip; click a burnt part to fit a new one. An ESP32 DevKit or a Nano needs the [b]9 V battery[/b], on VIN.

[font_size=20][b]2.  Build the flight logger[/b][/font_size]
On a board of its own (there is a stack by the drawers): ESP32-C3, [b]BMP280[/b], [b]MPU-6050[/b] and a [b]LiPo cell[/b].
     SDA of both sensors to GPIO 6, SCL to GPIO 7
     VCC to 3V3, GND to GND, the BMP280's CSB to 3V3 and SDO to GND
     LiPo plus to the 5V pin, minus to GND
Upload [b]rocket_logger[/b] and watch the serial monitor: it says which sensors it found.
[b]Solder everything.[/b] A launch pushes with 50 g or more, and loose parts fall out.

[font_size=20][b]3.  Launch[/b][/font_size]
Unplug the USB cable. Carry the board to the rocket and press F to put it in the nose. Set water, fins and parachute in the rocket's panel: a third full flies highest, and stability must be above 1.
Pick the rocket up with E and carry it out to the round pad in the field: a sign shows the way while you hold it. Look at the pad and press E to clamp the rocket on.
Follow the hose to the pump, hold F to about 5 bar, then press F at the orange box to launch.

[font_size=20][b]4.  Read the flight[/b][/font_size]
Find the rocket. On the garage Wi-Fi the logger has a page of its own: open the Browser, press Devices, and download flight.csv. Or plug in USB and send [b]d[/b] in the serial monitor, then Save as CSV.
When the rocket lies still, the flight is saved to the chip's flash, where it survives a flat battery. Then it is ready for the next launch.
The parachute opens at the top. To open it later, change CHUTE_DELAY at the start of the sketch: 2 is two seconds after the top.

[font_size=20][b]Money[/b][/font_size]
You start with $100 and a few parts in the drawers. The [b]Parts Bin[/b] in the Browser sells everything else. An order arrives at the front door of the house, next to the garage, in under a minute. Press F at the parcel: the parts go to your drawers, a computer or a miner stands where the box stood.
[b]Videos:[/b] open Camera, press Record, and show the webcam what you made. It goes on recording when you walk away. A running board earns more than an empty garage, and a rocket launch the most. In the Browser, [b]TinkerTube[/b] has one button that uploads everything new, and the ads pay at once.
[b]Mining:[/b] the Miner program turns electricity into garagecoins. The price moves, so pick your moment to sell. Miners from the shop earn more than this old laptop, and heat up the garage.
[b]Furniture:[/b] tables, benches, chairs, shelves, a parasol and a work light go anywhere, indoors or in the yard. F at the parcel puts the piece in your hands, R or the mouse wheel turns it, E puts it down. What stands on a table comes along when you move it. F at a seat sits you down.
Want to build without buying? Switch on [b]Free parts[/b] in the Esc menu.

[font_size=20][b]Measuring[/b][/font_size]
The [b]multimeter[/b] shows a steady voltage. For anything faster there is the [b]oscilloscope[/b]: stand it on the bench next to the board, open the board, pick [b]Scope[/b] and click a hole. It finds good settings by itself. Hook the second probe in to compare two places.
     On a servo's signal pin you see one short pulse every 20 ms, and its width sets the angle
     On SDA and SCL you see the chip talk to its sensors
The [b]bench power supply[/b] gives any voltage up to 30 V. Set its limit to 20 mA while you try things out: a wrong wire then harms nothing.

[font_size=20][b]More to build[/b][/font_size]
Each of these is a ready-made board with a sketch of its own:
     [b]Data logger[/b] writes to an SD card. Click the card to copy its files to the laptop, where Data draws them
     [b]Color thermometer[/b] shows a DS18B20 on a color display. Point at the sensor and your hand warms it
     [b]Running lights[/b] gets eight LEDs out of three pins, with a 74HC595
     [b]Second hand[/b] and [b]Strong motor[/b] turn stepper motors by exact steps
     [b]Blink on 9 volts[/b] uses a regulator. What it takes away becomes heat; a buck converter wastes much less
Something does nothing? Click it: the panel says what is missing.

[font_size=20][b]Libraries[/b][/font_size]
[b]MakerParts[/b] is always there and has a short function for most parts. For more, press [b]Libraries[/b] in Sketchbook and search for a part or a name. Installed libraries bring examples, which open as sketches of your own.

[font_size=20][b]More room[/b][/font_size]
Boards come in three sizes. A [b]ribbon cable[/b] joins two of them: place a socket on each, then click both with the Cables tool. Ctrl+Z undoes a mistake on the board.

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
