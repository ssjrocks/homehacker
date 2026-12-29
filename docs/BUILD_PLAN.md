# Build plan

The numbers in this plan name its steps, not releases: the steps are built side by side. Release 0.6.0 holds steps 0.5 to 0.7, nearly all
of 0.8, 0.9 but for contraptions, and part of 1.0. What is ticked beyond that is in `main` and comes with the next release.

Every step ends in a release that is fun by itself and is tested the way 0.1 is: real sketches on emulated chips, and the
game played by script. The order puts what other steps need first. It can change; nothing here has a date.

| Version | Name | You can |
|---|---|---|
| **0.1** | **Bench to rocket** (done) | wire, solder, code, flash, launch, recover, read telemetry |
| 0.2 | Shop and parts bin | earn and spend money, order parts, own what you use |
| **0.3** | **Networks** (done) | set up routers and access points, plug in ethernet, talk between boards |
| **0.4** | **Real PCBs** (done) | turn a protoboard into a circuit board and order it |
| **0.5** | **3D printing** (done) | design and print parts that fit your build |
| **0.6** | **Things that drive and fly** (done) | buy, build and modify RC cars, planes and drones |
| **0.7** | **Cameras and the channel** (done) | film, upload, earn views |
| **0.8** | **Second-hand and scrap** (done) | buy old electronics, repair them or strip them for parts |
| **0.9** | **Neighbours, mining, battle bots and contraptions** (done) | jobs, crypto, robot fights |
| 1.0 | The whole garage | everything together, polished |

## 0.1 Bench to rocket (done)

- [x] Garage, bench and field in first person; E picks up and puts down, F uses
- [x] Protoboard: place, drag, rotate, wire, solder, delete, multimeter
- [x] ESP32, ESP32-C3 and Arduino Nano running real, unmodified firmware
- [x] LED, resistor, capacitor, button, potentiometer, buzzer, servo, barometer, motion sensor, GPS, OLED, two batteries
- [x] Laptop with an editor, compiler, serial monitor, plotter, browser and data viewer; USB cable to the board
- [x] Water bottle rocket with fins, nose cone, parachute, pump and launcher
- [x] Telemetry over Wi-Fi or USB
- [x] Save game, updates from GitHub releases

## 0.2 Shop and parts bin

**You can** order parts in the laptop's browser, wait for the parcel and put them in the drawers. Parts are counted: a
burnt one is gone.

- [x] Money, prices, a made-up web shop, delivery to the door, drawers as the inventory. A sandbox switch keeps parts free.
- [x] 28 more parts: DHT22, SHT31, HC-SR04, PIR, light and gas sensors, relay, transistor and MOSFET, diode, motor, WS2812
  strip, 7-segment and character displays, keypad, rotary encoder, real-time clock, joystick and others
- [x] More boards: Uno, ESP32-S3, ESP32-C6 and the two XIAO boards
- [x] From later versions, in a first form: webcam videos and an upload page (0.7), more computers (0.8), mining (0.9)
- [x] Furniture for the yard and the garage: tables, benches, chairs, shelves, a parasol, a work light
- [x] DS18B20, voltage regulators, stepper motors with drivers, colour TFT, shift register, SD card
- Nano Every, and Raspberry Pi Pico if a good emulator exists. (None found that runs unmodified firmware well enough.)
- [x] Library manager in Sketchbook, using arduino-cli
- [x] Unmodified examples of the popular libraries, run for each new part
- [x] Several protoboards joined by ribbon cables; three sizes; undo
- [x] Bench power supply, and an oscilloscope that shows the real pin edges

**Done when** an unmodified library example for each new part runs, and a new game can earn its first order.
**Watch out for** parts with tight timing (WS2812, DHT22): the emulator passes pin edges, and that must hold at speed.

## 0.3 Networks (done)

**You can** open an ESP32's web page from the laptop anywhere the signal reaches, and stretch that reach.

- [x] Radio range from distance, walls and antennas: signal strength in the laptop and in `WiFi.RSSI()`
- [x] Routers, access points, repeaters and switches to buy and place, each with its own settings; ethernet cables you plug in
- [x] ESP32 as its own access point; board to board over Wi-Fi and ESP-NOW
- [x] Live telemetry on a page, and by radio to a ground station or to a display that passes it on to a page
- [x] MQTT, with a small server in the garage and a page that shows every topic
- [x] LoRa and nRF24 modules for telemetry from beyond Wi-Fi; Bluetooth: the ESP32s' own, HC-05 modules, and a program on
  the laptop
- [x] Uploads over Wi-Fi, to a board in a rocket for instance
- [x] From 0.6: a rocket workbench with bottles, liquids, nozzles and up to three stages; a rocket club that leads to hobby motors

**Done when** a rocket sends live telemetry to a page on the laptop until it flies out of range, and moving an access point
into the field changes where that is. (Both are checked by `game/tests/telemetry.gd`.)

## 0.4 Real PCBs (done)

**You can** press "make a PCB" on a working protoboard, tidy the layout, order it, and solder the board that arrives.
It comes in three releases:

**0.4.0, from protoboard to PCB.** A board you know works becomes one of your own, with the same parts on it.

- [x] Schematic made from the protoboard's connections, in a program on the laptop
- [x] Board editor with two layers, footprints, tracks, vias, a ground fill and a rule check; it can route the rest for you
- [x] Order by post with a price by size and quantity; boards arrive with your mistakes in them
- [x] Soldering pin by pin; a knife and a wire mend what went wrong

**0.4.1, small parts.** Boards get smaller than any module, and get proper sockets.

- [x] Surface-mount parts, solder paste and hot air
- [x] Pin headers, screw terminals, JST and USB connectors
- [x] Add parts and change connections in the schematic, or start one from nothing

**0.4.3, bare chips.** No ready-made board under your own any more.

- [x] ESP32 modules and an ATmega with the circuit they need around them, programmed over a serial adapter
- [x] Export as Gerber files, so a design can be made for real

**Done when** the rocket logger flies on a PCB designed in the game, at half the weight. (Checked by `game/tests/pcb.gd`,
part `logger`.)

## 0.5 3D printing (done)

**You can** draw a part, print it and bolt it on.

- [x] Simple solid modelling on the laptop: eight shapes to start from (fin, nose cone, electronics bay, box, bracket and others) that change
  with a few numbers; boxes, rounds and outlines drawn on any side to add or cut; holes that fit real screws, plugs, a servo, a display.
  STL in and out.
- [x] A printer that takes time, filament and power, and can fail for reasons you can fix: a bed that isn't level, a part that hangs
  in the air or stands on too little, an empty spool. Seven filaments of three kinds. What is printed can be carried, put down and
  kept in the drawers.
- [x] Printed parts have true weight, strength and drag: nose cones, fins and electronics bays on rockets, cases for boards. Wheels,
  propellers, brackets and own shapes work on the vehicles of 0.6.

**Done when** a rocket with printed fins and a printed electronics bay beats the stock one, and a badly designed fin snaps off. Both are
checked by `printed:contest`: 61 to 63 m against 53 to 56 m with the same bottle, water and pressure.

## 0.6 Things that drive and fly (done)

**You can** buy an RC car, plane or drone, open it, and put your own board in; or build one from nothing.

- [x] A building system for frames: tubes, plates, screws, hinges, glue. Joints break under load. Printed parts fit on by their holes and break where they are weak.
- [x] Motors, speed controllers, wheels and flight batteries, driven by real PWM signals: an RC car, a robot and a self-driving car,
  from a kit or from nothing, and a transmitter to drive with
- [x] An RC transmitter and receivers that a sketch reads as it would real ones: pulses on each channel, or all of them over one
  wire (iBUS)
- [x] Propellers with real aerodynamics, brushless motors and their controllers, a flow sensor, and a drone that holds its height
  and its place in the wind by a sketch
- [x] Wings and control surfaces: a plane to fly by hand, and one with an autopilot by a sketch
- [x] Tyres that behave differently on grass and gravel, and a gravel track in the field
- [x] A scooter to fetch rockets that came down far away: from the Parts Bin, charged in the garage, with a rack for the rocket
  and the stages it dropped. Its display points to a rocket that sends its position.

**Done when** a drone built from parts hovers on a flight controller sketch written in the game. (Checked by `drone:hover`, and by
`printed_frames:hover` with four printed propellers.)
**Watch out for** control loops: sensors must reach the chip within a millisecond of physics. The simulator already steps at 1 ms.

## 0.7 Cameras and the channel (done)

**You can** strap an old phone or a webcam to anything, film it, cut the video and upload it to a made-up video site.

- [x] Cameras from the shop strap to anything and record what they really see, on their own storage and battery; a player for
  the films in the Camera program
- [x] A board with a camera (XIAO ESP32-S3 Sense, not the ESP32-CAM, see the decisions) streams to a page.
- [x] A simple editor on the laptop. Uploads take time over your internet connection.
- [x] Views and income follow what is in the film: height, speed, crashes, a first success, something nobody has shown yet.
  Repeating the same video earns less.
- [x] Sponsors send parts to channels that fit them.

**Done when** recovered on-board footage of a launch earns enough for the next build.

## 0.8 Second-hand and scrap (done)

**You can** buy a dead laptop cheaply and either fix it or strip it.

- [x] A small-ads site with honest and dishonest sellers, and those who don't know themselves
- [x] Laptops, phones, PCs, printers, toys and radios that open up, with boards, motors, screens and batteries inside
- [x] Desoldering, testing and sorting; harvested parts have an age and may be faulty, and work in every circuit
- [x] Repairing: measuring inside an opened device, fitting other parts, using or selling what runs again
- [x] Flea market; bins on collection day
- [x] PCs built from parts, which then really are your computers: more screens, faster compiling, mining
- [x] A robot entirely from scrap: cases sawn up into plates, wheels, rails and skids, gear motors out of toys, and a toy that comes with
  its remote control and a receiver to drive it with

**Done when** a robot can be built entirely from scrap. (It can: `scraprobot:build` takes a toy apart, builds the robot and drives it.)

## 0.9 Neighbours, mining and battle bots

- **Jobs** for the neighbours: mow lawns by hand, by RC, or with a mower you programmed to follow GPS; fix gadgets, watch
  a cat with a camera, automate a greenhouse. They pay by result, and remember a flower bed.
  - [x] Three neighbours with moods and memories, their page in the Browser, and lawns to mow by hand
  - [x] A robot mower: a kit with an RTK receiver, a base station and a mowing deck. Its sketch learns a lawn by being driven
    around it, and mows it by itself for the usual pay
  - [x] Four gadgets to mend, with thirteen different faults, and a greenhouse to automate with a board and a sketch
  - [x] A cat to watch: a motion sensor by his bowl and a message over Wi-Fi, and then with a camera, live or on a film
- **Crypto mining** with the computers you own: heat, noise, power bills and a price that moves. It is a game economy
  with an invented coin and no link to real money.
  - [x] A meter and power bills, heat that slows machines down, noise the neighbours hear, a market that gives way when much
    is sold, and a fan in the garage wall for the player's own thermostat
  - [x] Electricity with cheap and dear hours, and a meter on the Wi-Fi that a sketch can ask, and that switches the miners for it
- **Battle bots**: weight classes, an arena, opponents with their own designs, prize money, and damage that you repair on
  the bench afterwards.
  - [x] Three classes, a ring in the field, eight opponents built from the same parts as the player's, wedges, forks, discs, bars
    and hammers, prizes, repairs with new parts for what is bent, and a sketch that helps to fight
  - [x] A tournament day: a fee, four robots of a class, a table, breaks to repair and to charge, seven guests, and cups for the shelf
  - [x] A sketch that fights alone: a kit with a distance sensor and two infrared eyes, an example, a manual page, and a class for robots without a transmitter
  - [x] A robot of the club with a chip of its own, whose sketch is one of the examples: the same kit as the player's, so the better sketch wins
  - [x] Spectators around the ring, who have a favourite and cheer or groan
- **Contraptions**: conveyor belts, catapults, marble runs, home automation, whatever the parts allow.
  - [x] Marbles that roll in step with the board, rails, bends, a funnel, posts and a tray to build runs from, and a catapult with
    rubber bands that a servo can hold and let go
  - [x] A neighbour who asks for one: Mo's rolls, one at a time
  - [x] A loop, with a ramp that is high enough
  - [x] A flat conveyor belt for cups, marbles and boards, with a sketch that stops it when something arrives
  - [x] A marble run that a board runs: a belt lift, a gate, points, a light barrier and a colour sensor, and a sketch that sorts
  - [x] Home automation: a board switches the garage light, moves the door and the blind, and hears the front door's bell, by wire,
    from a web page or over the home server
  - [x] The cameras notice marbles that roll, a machine that runs by itself and a catapult that shoots, and TinkerTube pays for them

**Done when** a GPS mower earns money while you are at a tournament. (It does: in `mower:whole` the player goes to the robot ring while it mows.)

## 1.0 The whole garage

- **Done:** a gentle start for people who have never seen an LED's long leg.
- **Done:** a manual on the laptop, in short pages with pictures and a search.
- Workshop upgrades:
  - [x] A shed for the yard: a second workshop with a door, a window, a lamp, sockets on the garage's meter, and air of its own
  - [x] A long bench for electronics with blank boards and a lamp, and a rack for finished rockets and boards
  - [x] More land: a strip of the farmer's field with a mown runway, distance signs, a shelter, and a landing contest for planes and drones
  - [x] Power at the airfield: a solar panel that charges scooters and cameras
- **Done:** sharing builds and sketches as files: a protoboard or a circuit board with its sketch, or a rocket.
- **Done:** controller support, from walking to writing a small sketch.
- Windows version. Translations.

## Open questions

- **Classic ESP32's `Serial2`** doesn't reach parts in the emulator (esp-emu 1.6.0). Worth reporting to its developers.
- **Speed**: each ESP32 is a process of its own. Twelve, half of them on Wi-Fi, run at full speed on a computer with 24
  threads. On a modest one it still has to be measured.
- **Phones as computers** in the game: what can you usefully do on them?
