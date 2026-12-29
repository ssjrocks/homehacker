# Homehacker

A first-person maker's sandbox. Wire up a protoboard, write real Arduino code on the laptop in the garage, flash
it over a USB cable, bolt the board into a water bottle rocket, launch it, find it again and read the telemetry.

The chips are not pretend. Your sketch is compiled by the real Arduino toolchain and the resulting firmware runs,
unmodified, on emulated ESP32, ESP32-C3, ESP32-C6, ESP32-S3 and ATmega328P chips. Their pins, I2C, serial, PWM, analog inputs, flash
storage and Wi-Fi connect to a simulated circuit and a simulated world.

![The bench](docs/images/bench.jpg)

| | |
|---|---|
| ![A protoboard with an ESP32-C3 and sensors](docs/images/protoboard.jpg) | ![Writing a sketch on the in-game laptop](docs/images/sketchbook.jpg) |
| ![A bottle rocket under its parachute](docs/images/parachute.jpg) | ![Height and acceleration recorded by the logger](docs/images/telemetry.jpg) |
| ![The web shop on the in-game laptop](docs/images/shop.jpg) | ![A picnic table, a parasol and a bench in the yard](docs/images/yard.jpg) |
| ![An oscilloscope on a motor's control pin](docs/images/scope.jpg) | ![Eight LEDs on a shift register](docs/images/running_lights.jpg) |
| ![Building a rocket at the workbench](docs/images/rocket_bench.jpg) | ![The home server's page with curves of what the boards measured](docs/images/server.jpg) |
| ![The router's settings: name, password, cables and who is connected](docs/images/router.jpg) | ![A mast with an access point next to the launch pad](docs/images/mast.jpg) |
| ![Laying out a circuit board on the in-game laptop](docs/images/circuit_design.jpg) | ![The finished rocket logger on its own circuit board](docs/images/circuit_board.jpg) |

**Status: 0.6.** From the bench to a rocket flight, with money, a shop, videos, mining, rockets of your own design, radio
that has a range, circuit boards you lay out yourself, a 3D printer, cars, robots, drones and planes, robot fights, cameras,
neighbours with jobs, a mower that does one of them for you, and old electronics to mend or take apart. The plan is in
[docs/BUILD_PLAN.md](docs/BUILD_PLAN.md), and how it all works is in [docs/DESIGN.md](docs/DESIGN.md).

## Play

Linux, x86-64, with a Vulkan graphics card and glibc 2.39 or newer (Ubuntu 24.04, Fedora 40 and later).

1. Download `homehacker-<version>-linux-x86_64.tar.gz` from the
   [releases](https://github.com/ssjrocks/homehacker/releases), unpack it and run `./install.sh`. It installs for your
   user only (`~/.local/opt/homehacker`) and adds an app-menu entry and a desktop shortcut. You can also just run
   `./homehacker.x86_64`.
2. To compile sketches the game uses [arduino-cli](https://arduino.github.io/arduino-cli/) and these board packages:

   ```bash
   arduino-cli core install arduino:avr
   ```

   ```bash
   arduino-cli core install esp32:esp32 --additional-urls https://espressif.github.io/arduino-esp32/package_esp32_index.json
   ```

`./homehacker.x86_64 --headless -- --self-check` builds, compiles, flashes and runs a blinking LED, and says what is
missing if it can't.

### Controls

| Key | |
|---|---|
| WASD, Shift, Space | walk, run, jump |
| Shift + right mouse button | zoom in while you hold it. The wheel goes closer or further, up to 24 times |
| E | pick up, put down |
| F | use: open the laptop, the protoboard, the rocket, the launch box; unpack a parcel; sit down |
| F with a jar of marbles | let one roll out where you look, or more while you hold it. On a marble: gather them |
| F at the arm of a catapult | pull it back, let go |
| F with paper cups in hand | stack them up where you look |
| R or mouse wheel | turn the furniture you carry; turn and tilt a camera |
| C | fly along with the rocket |
| WASD or arrows, Shift, Tab | with the transmitter switched on (F): steer, full power, the next receiver. C looks from behind. For a drone and a plane the keys stand at the bottom of the screen |
| R, T, G, Del | building a frame: turn the piece, use another of its holes, glue instead of screws, take it off |
| on the scooter: W, Shift, S | ride, ride faster, brake and then go backwards |
| on the scooter: A and D, F | steer, get off. The mouse looks around without steering |
| Esc | leave, menu |
| 1 to 9, R, Del | on a board: tools, rotate, remove |
| Ctrl+Z, Ctrl+Y | on the protoboard: undo and redo |

Or with a controller. Use it, and the hints on the screen name its buttons; touch a key, and they name keys again. The letters are those of
an Xbox controller; for one by Sony or Nintendo the hints use what is printed on it.

| Controller | |
|---|---|
| left stick | walk, slowly when you push it a little. Press it, or hold LB, to run |
| right stick, LT | look around, zoom in while you hold it |
| A | jump, get up from a chair |
| Y | pick up, put down |
| X | use; hold it to pump |
| B | leave, let go of what you carry |
| RB, D-pad | turn furniture and cameras; tilt a camera; zoom closer or further |
| View, Menu | fly along with the rocket; the menu |
| with the transmitter switched on (X) | its two sticks, one to one: power and rudder on the left, steering or roll and pitch on the right. For cars and robots also RT, LT and the left stick. RB: weapon, motors, autopilot. LB: mowing. Y: the next receiver. View: from behind. B: switch off |
| on the scooter | RT rides, further is faster; LT brakes and then goes back; the left stick steers, the right one looks around; X gets off |
| where there is something to click | the left stick moves a pointer, slower over what can be clicked. A clicks, or drags while you hold it. X is the right mouse button. The D-pad jumps to the next thing to click and goes through lists |
| on boards, frames, shapes and plans | the right stick turns the view, or moves it while you press it. RT and LT: closer and further. RB turns the piece, Y takes it off, LB and View undo and redo. Everywhere else the right stick scrolls |
| text | click it, and a keyboard comes up. The D-pad goes from key to key, A types, X takes back, Y is a space, LT Shift, RT Enter, LB and RB move the cursor, B puts it away. Menu brings it up for shortcuts. The real keyboard works at any time |

**Controller** in the menu shows the sticks as they arrive, and sets the dead zone, how fast you look around, up and down the other way round,
the sticks swapped, mode 1 or 2 for the transmitter, the names of the buttons, and vibration.

A new garage offers you its first steps: a small card leads you from an LED to your first launch, checks what you did, and says
in plain words what is wrong. You can skip steps or leave at any time. The Manual on the laptop starts them again, and has
the rest in short pages with pictures and a search: the flight logger, circuit boards, radio, earning money. Every part has a page
of its own there, with what it does, how to wire it and which example uses it.

What you built fits into a file: **Share** saves a board with its sketch, a rocket or a whole vehicle, together
with the design of its printed parts. Somebody else drops the file on their game, sees what is in it and what it takes, and builds the same thing.

### Money

You start with $100 and a few parts in the drawers. The Parts Bin, a web shop on the laptop, sells the rest, and brings it
to the front door. You earn by recording with the laptop's webcam and uploading it to TinkerTube: the ads pay more for a
board that runs, and more for a rocket launch. Three cameras from the shop (an old phone, an action camera, a webcam on a
stick) go anywhere: strap one to a rocket, a board, a table or a wall. They film what they really see, on their own card and
battery, and film from a flying rocket earns the most. The camera has to come back first: a hard landing breaks an old phone,
but its card survives. In the Camera program you cut out what is boring, and it tells you what a video would earn and why:
new things, more height, less waiting. Uploads take a moment, less with good Wi-Fi. Companies that like your channel write to
you and send parts. A switch in the menu makes all parts free.

Computers and miners turn electricity into garagecoins, which only exist in this game. Their price moves, and it falls when you
sell many at once. A meter on the garage wall counts what they draw, together with the 3D printer and the scooter's charger, and sends a bill.
Everything they draw ends up as heat: in a hot garage they get slower and louder, until Mo next door can't sleep. There is a fan
in the wall that only needs something to switch it on, such as a thermostat you build yourself. Electricity has cheap and dear hours, and
the meter tells them over Wi-Fi: a board with a sketch of 30 lines mines at night and rests in the evening.

### Cars and robots

The Parts Bin sells an RC car that is ready to drive, a robot on two wheels and a self-driving car. Or start from nothing: F at
the crate of frame parts next to the bench opens an empty stand, and plates, tubes, brackets, wheels, motors and batteries snap
together hole by hole. A board from the bench goes on it with F, and its motors and servos hang on that board, driven by the
pulses your sketch or a receiver sends. Crash it hard enough and pieces break off. Look at it, press F, and **Repair it** puts them back.

A drone comes ready to fly, too, or as single parts: four brushless motors with propellers, speed controllers, a motion
sensor, a barometer, a sensor that watches the ground, and a receiver. Its flight controller is a sketch you can read and
change. It holds its height and its place in the wind, and lands by itself when the transmitter goes off.

The plane takes off from the gravel track in the field, or from a mown runway that the farmer behind it lets, where a landing
contest pays prizes. It has a foam wing of 1.2 m and real aerodynamics: too slow, and it stalls. Fly it by hand, or take the
one with an ESP32-C3 on board, whose sketch keeps it level and circles by itself. Build your own, and the frame editor tells
you whether it is balanced. Cars go round that track, too, with the right tyres: smooth ones slide on grass and gravel,
off-road ones dig in.

Wheels, propellers, motor mounts and brackets can also come out of your 3D printer. Draw them with a few sliders, or from
nothing. How they grip, push and break comes from their shape, the plastic and how they were printed.

Or build a robot from what others throw away. An old remote-controlled toy has two gear motors, a receiver and its own remote
control in it, and its case saws up into plates, wheels and a skid. If one of the motors has become weak, the robot pulls to that side.

### Marble runs and catapults

Rails, bends, U-turns, a funnel and posts from the shop screw together on a base board, and a jar of marbles pours in at the top. Every
marble really rolls. A board can run it all: a lift with a belt brings the marbles back up, a gate lets them through one at a time, a colour
sensor looks at each, and points send it where your sketch wants it. A catapult throws them with rubber bands: pull it back with F and let go with F, or let a servo hold it, and a
sketch decides when.

### A garage that does as it is told

A home box on a board switches the garage light, moves the door and the blind, and hears when a parcel rings at the front door. Your
sketch decides what happens: from a web page, over the home server, or from any sensor you like.

### Robot fights

The Bent Axle, a club of robot builders, has a ring in the field. Buy a kit, or build a robot of your own with a wedge, a fork,
a disc, a bar or a hammer, and take on eleven opponents in four classes for prize money. Robots push, lift and throw each other by
their weight and speed, and what breaks off is really off: the referee hands you the pieces, and you repair the rest at home.
Every half an hour or so there is a tournament: four robots, everybody against everybody, a few minutes to repair and charge between
fights, and a cup for your shelf. People from the club stand around the ring and cheer or groan. One class is for robots that nobody drives: there your sketch fights alone, with a distance sensor
and two infrared eyes that notice the edge of the pit.

The shop also has furniture for the yard and the garage: tables, benches, chairs, shelves, a parasol and a work light. Work
on them, sit at them, and move a table with everything on it. A garden shed makes a second workshop, with a
door, a lamp and sockets. Put it up where you like in the yard, let the miners hum in there instead of in the garage, and furnish it with an
electronics bench and a rack for finished rockets and boards.

### The scooter

A rocket with a motor can come down 500 metres away. The Parts Bin sells an electric scooter, up to 45 km/h fast. Point at it
with the rocket or a stage it dropped in your hands, and F or E straps it on the rack: one rocket on top, a stage on either
side. One charge is good for about 3 km. Park it in the garage and it charges by itself, in two and a half minutes. If the
battery runs out you push with one foot. The display on the handlebar is a compass, and it listens to rockets: when a flight
computer sends its GPS position, an arrow points there, and when it only hears the radio it shows how strong the signal is.
A camera strapped to the scooter films the ride.

### Neighbours

Three people live around the garage, and their page in the laptop's Browser says what they would pay somebody for. Greta and Mo
have lawns: take the push mower next to the door and walk, and the grass is cut exactly where you went. They pay by how well
it is done. Mow down the roses, and Greta remembers it, until you do better or send flowers.

A robot mower does it for you. Drive it once around the lawn and once around every flower bed, press G, and its sketch mows the
lawn lane by lane while you do something else. A satellite receiver with a base station tells it its place to a centimetre. What
the sketch says is what happens: it drives over a bed that nobody showed it.

Both also have a gadget now and then that has stopped working: a reading lamp, a night light, a pocket fan, a cellar light. Take
it to the bench, find the one thing that is wrong with it, and bring it back. Priya grows chillies in a greenhouse that is an oven
in the sun and cold under a cloud. A board of yours with a climate sensor, a soil sensor and a switch box can run its fan, heater
and pump. She watches it for two minutes, pays by how much of that time was right, and shares the harvest while it keeps working.
She also wonders how often her cat Ohm really eats: stand a board with a motion sensor next to his bowl, and it sends her a message
over her own Wi-Fi whenever he comes. Then she wants to see him, too: a board with a camera sends its picture to the little screen by her
door, or you film him with any camera, and she pays for what is really in the picture.

### Networks

The garage's Wi-Fi comes from a router on a shelf, and it fades with distance, walls and the ground. A rocket can show its
height on the laptop while it flies, until it is out of reach. Stand an outdoor access point in the field, run a cable to the
router, and it gets further; or use a repeater, or let two boards talk directly over ESP-NOW. Two ready-made boards go
together: a flight computer that sends its height by radio, and a display that shows it live on four digits and passes it on
to a web page. nRF24 and LoRa modules reach further, Bluetooth connects a board to the laptop, and
a small home server collects what boards tell it over MQTT. An ESP32 takes its next sketch over Wi-Fi, if the one in it allows
that. `WiFi.RSSI()`, scans, wrong
passwords and lost connections behave in a sketch as they do on a real board.

### Rockets

The workbench in the yard builds rockets from bottles of different sizes and strengths, with fins, nose cones and up to three
stages, and fills them with water, salt water, foam, syrup, oil or something fizzy. A cap with a narrow hole turns the short kick of
an open bottle into a longer, softer push. The rocket club gives badges for good flights, and
each badge opens up larger hobby motors, from an A8 to a G80 that goes half a kilometre up.

### Circuit boards

When a circuit works on the protoboard, one button turns it into a design. Lay it out on the laptop, on two layers, with a
check that lists what is still open or too close and a router for the tracks you don't want to draw. Order it, and the boards
arrive as you drew them, mistakes included. Solder the parts in pin by pin; a knife and a wire mend the rest. The flight logger
weighs half as much on a board of its own.

Or start from an empty page: add parts to the schematic and join their pins. Many parts also come in a version of two or three
millimetres, for solder paste and hot air. Batteries, motors and servos plug into sockets, and a USB socket feeds the board.

You can leave out the ready-made dev board as well. An ATmega328P, an ESP32 or an ESP32-C3 module runs on your own board if
it has what it needs around it: a capacitor at its supply, a resistor at its reset pin, a crystal, a BOOT button. The game
says what is missing and can add it. Sketches get in through a USB serial adapter, or through the C3's own USB. The finished
design can be saved as Gerber and drill files, which real factories take. They were checked against what KiCad writes for the
same boards; no board has been made from them yet.

### What is on the bench

- **Dev boards:** ESP32-C3 SuperMini, XIAO ESP32-C3, ESP32 DevKit V1, ESP32-C6 DevKitC-1, ESP32-S3 DevKitC-1, XIAO
  ESP32-S3, XIAO ESP32-S3 Sense with a camera that streams to a web page, Arduino Nano, Arduino Uno
- **Sensors:** BMP280, MPU-6050, DHT22, SHT31, DS18B20, BH1750, QMC5883L, MLX90614, HC-SR04, PIR, MQ-2, soil moisture, TMP36, light
  resistor, thermistor, NEO-6M GPS, an RTK receiver with a base station
- **Input:** push button, slide switch, touch button, potentiometer, joystick, rotary encoder, 4x4 keypad
- **Output:** LEDs, RGB LED, WS2812 strip, 7-segment digit, 16x2 LCD, SSD1306 OLED, ST7735 color display, piezo buzzer,
  servo, motor, 28BYJ-48 and NEMA 17 stepper motors, A4988 driver, relay, a switch box for mains machines
- **Power:** a LiPo cell, a 9 V battery, 7805 and 3.3 V regulators, a buck converter, a bench power supply
- **The rest:** resistors, capacitors, diodes, transistor, MOSFET, 74HC595 shift register, SD card, DS3231 clock, ADS1115,
  INA219
- **Radio:** nRF24L01+, LoRa at 868 MHz, HC-05 Bluetooth
- **To measure:** a multimeter, and an oscilloscope with two probes that shows the real pin edges
- **Boards:** three sizes of protoboard, joined by ribbon cables, and circuit boards of your own design
- **Bare chips:** ATmega328P with a crystal, ESP32-WROOM-32 and ESP32-C3-WROOM-02 modules, CP2102 USB serial adapter
- **For circuit boards:** resistors, capacitors and LEDs in size 0805, diode, transistor, MOSFET, two 3.3 V regulators, 74HC595,
  ATmega328P and BMP280 as bare surface-mount parts; pin headers, screw terminals, JST and micro USB sockets; a hot air station

Sketchbook has a library manager: it finds Arduino libraries by name or by part, installs them and opens their examples.

Overload a part and it burns out. Leave it unsoldered and a launch shakes it off.

### Known limits

- On the ESP32 DevKit a part can't talk to `Serial2` (the emulator doesn't deliver it). Use `Serial1` with the same
  pins; the serial monitor says so when it happens.
- A pin that a sketch sets is seen by another pin 2 to 3 ms later. Keypad libraries that read at once miss keys; the
  `MakerParts` library in the game waits long enough.
- The usual libraries for the parts (Adafruit's, OneWire, DallasTemperature, AccelStepper, SD and others) are tested unmodified.
  For the radio modules only the game's own `MakerNrf.h` and `MakerLora.h` are. OneWire 2.3.8 doesn't compile for the ESP32-C6.
- One part with a serial port (GPS, HC-05) per ESP32.
- A board stays with the access point it joined first, as a real one does. Switch it off and on to make it choose again.
- The home server has no passwords and forgets who followed what when a board drops out; libraries follow anew by themselves.
- The laptop's Bluetooth can't pair with Low Energy devices that ask for a passkey.
- Between boards only the usual ports are open (TCP 23, 80, 81, 5000, 8080 and UDP 4210, 5005, 8888), and UDP broadcast
  isn't carried. ESP-NOW is.
- The tracks of a circuit board carry any current without getting warm.
- A USB socket on a circuit board brings sketches to an ESP32-C3 module only. The serial adapter has no RTS pin, so an ESP32
  module takes a sketch with its two buttons. The ATmega comes with the Arduino bootloader; its AREF pin does nothing.
- A board that was programmed with version 0.2 hears the garage's network but no other until you upload its sketch again.
- The oscilloscope doesn't show the serial data a chip sends, only what sensors and I2C or SPI parts say.

## What it sends over the network

Once at start, a request to GitHub for the latest release of this game. It sends nothing else by itself: no error reports,
no statistics. Set `HH_NO_UPDATE=1` to switch that off. When you use the library manager, arduino-cli fetches the list of
libraries and the ones you install from Arduino's servers. Updates are installed only when you agree, and only if the
download matches its published checksum. The Wi-Fi in the game stays inside your computer.

## Build it

You need [Godot 4.7](https://godotengine.org), [Rust](https://rustup.rs), a C compiler, arduino-cli and git.

```bash
tools/fetch_deps.sh
```

```bash
tools/build_native.sh
```

```bash
godot --path game
```

Tests: `tools/build_test_sketches.sh`, then `cargo test` in `native/`. `tools/test_game.sh` plays the game by script:
it wires a board with the mouse, types a sketch, flies the rocket and compares the recorded flight with the real one.
`tools/check_gerber.py` reads factory files back and compares what they join with the design.
`tools/release.sh` packs a release and runs the self-check on the packed copy; `tools/publish.sh` publishes and installs it.

## Licence

GPL-3.0-or-later, because [simavr](https://github.com/buserror/simavr), the ATmega emulator inside it, is GPL-3.
The ESP32 emulator is Espressif's [esp-emu](https://github.com/espressif/esp-emulator) (Apache-2.0). Releases list
everything else in `THIRD_PARTY.txt`. Product names belong to their owners and only say what a part is compatible with;
this project has no connection with them.
