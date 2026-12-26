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
Find the rocket and carry it back to where the garage's Wi-Fi reaches. The logger has a page of its own: open the Browser, press Devices, and download flight.csv. Or plug in USB and send [b]d[/b] in the serial monitor, then Save as CSV.
When the rocket lies still, the flight is saved to the chip's flash, where it survives a flat battery. Then it is ready for the next launch.
The parachute opens at the top. To open it later, change CHUTE_DELAY at the start of the sketch: 2 is two seconds after the top.

[font_size=20][b]5.  Build your own rockets[/b][/font_size]
The Parts Bin sells a [b]rocket workbench[/b]. Press F at it, and the rocket nearby stands on its peg. The forecast on the left follows everything you change.
     [b]Bottles:[/b] narrow ones hold more pressure, and light ones burst sooner. The 2 l bottle is always free
     [b]Liquids:[/b] foam pushes gently, salt water and syrup weigh more. Cola with mints, or vinegar with baking soda, make their own pressure on the pad: stand back and watch the gauge
     [b]Nozzles:[/b] an open neck empties a bottle in a tenth of a second. A cap with a 9 or 7 mm hole pushes softer and much longer. Leave the lowest bottle open, so that it starts fast, and put caps on the ones above
     [b]Stages:[/b] a coupler joins a second bottle on top. It starts when the lower one is empty. Pack up the lower stage where it fell and you have its parts back
     [b]Stability[/b] must be 1 or more, for the whole rocket and for each part that flies on. Larger fins and clay in the nose raise it
[b]Real motors[/b] are for members of the [b]Rocket Club[/b], a page in the Browser. Its first badge takes a bottle rocket that reaches 40 m and floats back on its parachute. Then the shop sells you a cardboard tube, a launch rail and the first motors. Two more badges open larger ones.
A motor opens the parachute itself, some seconds after it has burnt out. Pick the delay that comes closest to the top; the bench tells you how fast the rocket still is then.

[font_size=20][b]6.  A circuit board of your own[/b][/font_size]
When a circuit works on the protoboard, give it a real board: lighter, tidier, and nothing shakes loose. Open the protoboard and press [b]Make a circuit board of it[/b]. The [b]Circuits[/b] program opens with the design.
     [b]Schematic[/b] shows what is joined to what. Pins with the same name are connected: point at one to see where it goes
     [b]Board[/b] is where you lay it out. Drag the parts close together, R turns them. Thin yellow lines are connections that need a track. Pick [b]Draw tracks[/b], click a pad, the corners, and the pad at the other end. V goes on at the other side of the board, through a small hole
     Tracks on the same side must not cross. The back is all ground, so GND pins need no tracks. In a hurry, [b]Route the rest[/b] finds the way for you
     [b]Fit the board to the parts[/b] makes it small. Small is cheap, and light for a rocket. Nothing over 86 by 54 mm fits in the rocket's nose
     [b]Order[/b] sends the design away, and the boards arrive as you drew them, with every mistake. The list next to the board says what is wrong: read it first
Press F at the stack for one board. Click each empty place to put its part in, then sweep the soldering iron over all the pins: a pin without solder has no contact. A missing connection is mended with a wire, and a wrong one is cut with the Delete tool.

[font_size=20][b]7.  Smaller still[/b][/font_size]
Most parts also come in a tiny version without legs, a grain of rice that lies flat on the board. In the [b]Circuits[/b] program, click a part and pick its small one, or press [b]Small parts wherever possible[/b]. They do the same as the large ones. To solder them you need the [b]hot air station[/b] from the Parts Bin, which comes with solder paste:
     [b]Paste[/b] first: sweep over the small pads. If you ordered a [b]stencil[/b] with the boards, one button does all of them
     Then set the parts down in the paste
     [b]Hot air[/b]: hold the mouse over a part. At 217 degrees the paste turns into shiny solder. Take the air away then, for above 330 degrees chips and LEDs die
An iron does it too, except for parts with their pads underneath, like the bare BMP280.
[b]Connectors[/b] save you from soldering a battery to the board. Click the battery in the schematic and give it a [b]JST socket[/b]: at the bench you plug the cell in, and it can't go in the wrong way round. A [b]screw terminal[/b] holds any two wires, a [b]pin header[/b] takes a servo or a stepper motor, but a hard launch shakes them off again. A [b]micro USB socket[/b] brings 5 V from the computer.
[b]From nothing:[/b] press [b]New design[/b], add parts from the list, click one pin and then another to join them. X takes a pin off again. Nobody has tested such a circuit yet, so try new ideas on the protoboard first.

[font_size=20][b]8.  Without a board: bare chips[/b][/font_size]
An Arduino or an ESP32 board is a chip with the few parts it can't do without. Put those on your own board and you need nobody else's. Try it first: pick [b]Bare chip[/b] from the ready-made boards, plug the cable into the [b]USB serial adapter[/b], and upload [b]blink[/b]. What each part is for:
     [b]A capacitor[/b] at the supply pin, close to it: 100 nF for the ATmega, 10 uF for an ESP32. The chip draws its current in gulps, and without one it restarts now and then
     [b]10 k from RESET to plus[/b] keeps the chip awake. On an ESP32 the pin is called EN, and 1 uF from there to GND holds it back until the supply is steady
     [b]A crystal[/b] is the clock of an ATmega, with 22 pF from each leg to GND. An ESP32 module has its own inside
     [b]The serial adapter[/b] brings the sketch. Its TXD goes to the chip's RXD and the other way round: one talks, the other listens. DTR through 100 nF to RESET restarts an ATmega at the right moment
     [b]BOOT:[/b] an ESP32 takes a sketch when IO0 is on GND while it starts. At the bench, click that button and switch on [b]Keep it pressed[/b], press the one at EN, let go of the first, upload, and press the one at EN again. An ESP32-C3 has USB inside: with a USB socket on IO18 and IO19 it needs no adapter and no buttons
On a circuit board there are also the [b]ESP32 modules[/b] and a flat ATmega. Add one in the [b]Circuits[/b] program, click it, and [b]Add what it needs[/b] puts all of this around it. Leave a module's antenna sticking out over the edge: copper under it swallows the radio waves.
[b]For real:[/b] on the Order page, [b]Save the files for a real factory[/b] writes your design as Gerber files, which circuit board makers take as they are. The game has checked what is joined, not whether every part you buy fits its pads. Print the board on paper at full size and lay your parts on it before you spend real money.

[font_size=20][b]9.  Parts in your own shape[/b][/font_size]
Open [b]Shapes[/b] and pick something near to what you need: a fin, a nose cone, a box for a board, a bracket. Its numbers are on the right. Pull a slider and watch.
     [b]Draw on it:[/b] pick Box, Round or Outline above the picture, choose [b]Add[/b] or [b]Cut[/b], and draw. New pieces stand on the surface you drew on, cuts go all the way through. Front and Side let you draw on the other faces
     [b]Holes that fit:[/b] [b]Hole for[/b] knows how wide a hole has to be for an M3 screw, a USB plug, a servo or a display, with the bit of room a printed hole needs
     [b]Change your mind:[/b] click a step to pick it, drag it, pull its corners, or type its numbers. Ctrl+Z takes back
     [b]STL files:[/b] what other people have drawn goes into the folder "stl", and appears on the page for new designs. [b]Save as STL file[/b] writes yours, for a real printer too

[font_size=20][b]10.  Print it[/b][/font_size]
The Parts Bin sells a [b]3D printer[/b], with a sample of filament on it. Stand it on a table and press F at it.
     [b]Level the bed first.[/b] The knobs under it are out of line when it is new, and after a move. In each corner the paper should be just gripped
     [b]Send something:[/b] in Shapes, press [b]Print[/b]. Click the side that should lie on the bed: flat and wide holds best. Then pick how solid it gets inside. A second here is a minute on a real printer
     [b]Red spots[/b] have nothing below them. Turn the part over, or switch on [b]Supports[/b]: thin walls that get broken off afterwards
     [b]Tall and thin?[/b] The nozzle pushes it over. A [b]rim[/b] around the foot holds it down
     [b]Out of filament?[/b] The printer waits until you put on another spool. A second colour looks good, too
When a print goes wrong, the printer says why. The parts you like go into your drawers with F.
     [b]On a rocket:[/b] fins, a nose cone and an electronics bay from your drawers show up at the rocket's workbench. Thin fins are light, but from some speed on they flutter like a flag and tear off. The Print page says from which. Their edges matter, too: round or sharp ones make less wind
     [b]Around a board:[/b] with the board in your hands, press E at a printed box. It comes along when you carry the box
     [b]Something of your own:[/b] draw it from a plate or a block, or bring an STL file, and pick [b]Use it as[/b] in Shapes: a fin, a nose, a bay or a box

[font_size=20][b]Money[/b][/font_size]
You start with $100 and a few parts in the drawers. The [b]Parts Bin[/b] in the Browser sells everything else. An order arrives at the front door of the house, next to the garage, in under a minute. Press F at the parcel: the parts go to your drawers, a computer or a miner stands where the box stood.
[b]Videos:[/b] open Camera, press Record, and show the webcam what you made. It goes on recording when you walk away. A running board earns more than an empty garage, and a rocket launch the most. In the Browser, [b]TinkerTube[/b] has one button that uploads everything new. That takes a moment, less with good Wi-Fi, and then the ads pay.
[b]Cutting:[/b] click a video in Camera. [b]Keep the best part[/b] leaves out the waiting in one click, or cut it yourself. It says what the video would earn, and why. What your channel has never shown counts most, the tenth launch much less. Sooner or later a sponsor writes to you on TinkerTube.
[b]Cameras[/b] from the Parts Bin go anywhere: hold one, look at a rocket, a board, a table or a wall, and press E to strap it on. F records, R turns it, the mouse wheel tilts it. Put it down next to a computer and its films come across by themselves. Film from a flying rocket earns the most of all, and more the higher it goes. A hard landing can break a camera, but its card survives.
[b]Old things:[/b] in the Browser, [b]Attic[/b] has small ads for dead laptops, toys, printers and radios. Ask the seller before you buy: some are honest, some have no idea, and some lie. Press F at what arrives, take the screws out and lift the lid. Pull plugs by hand, and take soldered parts off with the iron. What you get goes into the [b]crate of used parts[/b] next to the old television, where a multimeter shows how each one is doing. At the workbench, used parts are at the top of the list. A first radio waits on the television: something in it has come unplugged.
[b]Mending:[/b] switch the thing on while it is open and follow the volts with the [b]multimeter[/b], from the battery on, until they stop. Take the bad part off and click its empty place: a new one from your drawers goes in, or the used one you have picked on the left. A mended laptop can be your second computer. Everything else can go into the small ads, under [b]Sell[/b]: buyers try it before they pay.
[b]Mining:[/b] the Miner program turns electricity into garagecoins. The price moves, so pick your moment to sell. Miners from the shop earn more than this old laptop, and heat up the garage.
[b]Furniture:[/b] tables, benches, chairs, shelves, a parasol and a work light go anywhere, indoors or in the yard. F at the parcel puts the piece in your hands, R or the mouse wheel turns it, E puts it down. What stands on a table comes along when you move it. F at a seat sits you down.
Want to build without buying? Switch on [b]Free parts[/b] in the Esc menu.

[font_size=20][b]Measuring[/b][/font_size]
The [b]multimeter[/b] shows a steady voltage. For anything faster there is the [b]oscilloscope[/b]: stand it on the bench next to the board, open the board, pick [b]Scope[/b] and click a hole. It finds good settings by itself. Hook the second probe in to compare two places.
     On a servo's signal pin you see one short pulse every 20 ms, and its width sets the angle
     On SDA and SCL you see the chip talk to its sensors
The [b]bench power supply[/b] gives any voltage up to 30 V. Set its limit to 20 mA while you try things out: a wrong wire then harms nothing.

[font_size=20][b]Networks[/b][/font_size]
The garage's Wi-Fi comes from the router on the shelf above the bench. Walls, distance and the ground weaken it, and the bars on the taskbar show how much. Click them for the list of networks, and carry the laptop around to see how far they reach.
     [b]Live from the rocket:[/b] upload [b]rocket_live[/b] to the flight logger and watch its page on the laptop during the launch. Near the top the signal breaks off
     [b]Reach further:[/b] order an [b]outdoor access point[/b] and a [b]60 m cable[/b] in the Parts Bin. Stand the mast in the field, press F at the router and plug the cable in. Keep it 20 m or more away from the pad: an antenna sends all around, but hardly straight up
     [b]No cable?[/b] A [b]repeater[/b] sends on what it hears. Put it where it still hears the router well
     [b]Which one does it use?[/b] A board stays with the access point it joined first, even when a stronger one is near. After a sketch upload in the garage, switch the board off and on again at the launch pad, so that it picks the mast
     [b]Without any network:[/b] with [b]rocket_radio[/b] on the rocket and [b]ground_station[/b] on a second board, the two talk directly. Pick Ground station under Ready-made boards
     [b]Watch it climb:[/b] lay out [b]Flight computer[/b] for the rocket and [b]Altitude display[/b] for the bench, each with the sketch of the same name. The digits follow the rocket live, far beyond the reach of the Wi-Fi. The display also passes everything on to a page of its own: open it in the [b]Browser[/b], under Devices
A board can also make a network of its own, with WiFi.softAP in its sketch. It shows up in the laptop's list, and the board is at http://192.168.4.1/ there.

[font_size=20][b]Radio without Wi-Fi[/b][/font_size]
The Radio shelf of the Parts Bin has three modules. They need no network, and two of them work the same on a Nano:
     [b]nRF24[/b] sends short messages some 500 metres, and knows whether they arrived. Lay out both halves of the [b]Radio doorbell[/b], upload [b]doorbell_button[/b] and [b]doorbell_bell[/b], and press the button
     [b]LoRa[/b] is slow but reaches kilometres. [b]rocket_lora[/b] and [b]ground_lora[/b] keep a rocket in touch where Wi-Fi has long gone silent, even one with a hobby motor.
     [b]Bluetooth[/b] is in every ESP32 already. Upload [b]bluetooth_lamp[/b] to the Blink board, open [b]Bluetooth[/b] on the laptop, connect to Lamp and type on
     [b]HC-05[/b] gives a Nano Bluetooth: [b]Nano with Bluetooth[/b] with [b]bluetooth_module[/b], and the PIN 1234. Its RXD pin takes 3.3 V, so the Nano's 5 V go through two resistors
Bluetooth reaches some 20 metres. The other two hear further when they are high up and nothing is in the way.

[font_size=20][b]A server for all your boards[/b][/font_size]
With a [b]home server[/b] from the Parts Bin, boards no longer need a page of their own. They send it what they measure, under a name like garage/warmth, and whoever follows that name hears about it. The usual word for this is MQTT.
     Put the server anywhere in the garage. It joins the Wi-Fi, or takes a cable to the router
     Upload [b]mqtt_weather[/b] to a weather station and open [b]http://server/[/b] in the Browser: every name gets a card, numbers get a curve
     Send a text to garage/note at the bottom of that page, and the station's LCD shows it. Whatever is "on" or "off" gets a button
In your own sketches, [b]MakerMqtt.h[/b] does it with mqttBegin(), mqttSend() and mqttFollow(). Two boards can talk to each other this way as well.

[font_size=20][b]Uploading without the cable[/b][/font_size]
An ESP32 can get its next sketch over Wi-Fi, even inside the rocket out on the pad. The sketch that is in it has to allow that:
     Put [b]#include <MakerUpdates.h>[/b] at the top, and [b]allowUpdates();[/b] in setup(), after WiFi.begin(...). The examples web_switch, rocket_live and rocket_logger have it already
     Upload it once through the USB cable, then unplug the board and give it a battery
     Soon the list next to Upload has the board a second time, "over Wi-Fi". Pick that and press Upload
Keep that line in every sketch you send, or the next one needs the cable again. When something goes wrong on the way, the board keeps its old sketch. allowUpdates("secret") makes Sketchbook ask for that password. A Nano or Uno has no Wi-Fi and always needs the cable.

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
The Wi-Fi is [b]%s[/b], password [b]%s[/b]. F at the router changes both; the sketches need the new ones then.
A GPS needs open sky. It finds nothing in the garage.
""" % [Game.WIFI_SSID, Game.WIFI_PASSWORD]

var desk: Desk


func _ready() -> void:
	for a in desk.main.addons:
		if a is FirstSteps:
			var row := HBoxContainer.new()
			add_child(row)
			Ui.button(row, "Show me the first steps", a.begin)
			Ui.label(row, "From an LED to your first launch, one small thing at a time.", 14, Ui.DIM)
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
