# How Homehacker works

## The idea

A garage, a bench and a field. You build things that would work outside the game too: the circuit follows Ohm's law,
the code is real Arduino code, and the rocket only flies straight if its weight is ahead of its fins. The game never
scores a build. It simulates it, and you see what happens.

Three rules decide most questions:

1. **Real where a maker would notice.** Real chips, real toolchain, real pin names, real addresses. A sketch that works
   here should work on a real board, and a wiring mistake should fail for the same reason.
2. **Shortened where reality is only waiting.** A GPS finds itself in 8 seconds, not 30.
3. **Things carry on without you.** A board on a shelf keeps running and serving its web page.

## The pieces

```
Godot 4.7 (game/)                        Rust (native/)
  world, player, laptop, bench   <-->      hh-gdext   BoardSim, RocketSim
  apps: Sketchbook, Browser, Data          hh-sim     circuit, board, sensors, rocket
          |                                   |                    |
     arduino-cli                       simavr (in-process)   esp-emu (one process per chip)
     compiles sketches                 ATmega328P            ESP32, C3, C6, S3
```

`hh-sim` knows nothing about Godot, so everything in it is tested without a window. Each board runs on its own thread.

### Circuits (`circuit.rs`, `board.rs`)

Holes and wires become nodes, and parts become resistors, sources, diodes and capacitors. Each simulated millisecond:

1. the chips run for 1 ms with the pin voltages of the last step;
2. their pins become sources behind a real output resistance, or high impedance, or a pull-up;
3. the node voltages are solved (nodal analysis; Newton iteration for LEDs and diodes; implicit Euler for capacitors);
4. voltages go back to the pins, analog inputs and sensors, and parts that got too much current or voltage burn out.

Supplies are modelled down to what makes a build fail: a lithium cell sags with charge and load, a DevKit's regulator
needs over 4.4 V, a chip browns out and restarts.

### Circuit boards (`copper.rs`, `pcb.gd`, `circuit_board.gd`)

A design holds parts, the net each pin belongs to, tracks and vias, in millimetres. `copper.rs` works on its geometry alone:
it finds the connections still open, reports copper that touches or comes too close, finds ways for tracks on a grid, and says
which pieces of copper really hang together. A delivered board is simulated from that last answer, not from the nets, so a
crossing is a short and a forgotten track is an open connection. Every group of joined copper becomes one node, as a strip of
the protoboard does. A pin only joins its pad once it is soldered, and a cut splits a track in two before the copper is worked
out again.

The names of the nets come from the pins on the protoboard: power first, then what a module calls the pin, then the chip's GPIO.

A small version of a part is only another package (`pack`) of the same kind: it has pads, a model, a mass and a drawer of its
own, and the simulation never learns of it. Pads that belong together inside a part, like a regulator's tab and its output, are
`twins`. Solder paste is a list of pads; hot air warms the parts near it, and paste under a part becomes solder once that is
hot enough. A connector isn't simulated either: it offers a second hole above each of its pads, which is the pad's copper as
soon as that pin is soldered. What is plugged in sits in those holes like a part on a protoboard. The USB socket is a supply
that gives up to 0.9 A while a cable is in it.

A chip that is `bare` runs only while its own circuit lets it: the reset pin is read from the solved voltages, the boot pin
decides at that moment whether the loader or the sketch starts, and the ATmega wants a crystal between the right two nodes.
Too little capacitance at the supply makes it restart, by a rule and not by the solver, which is far too slow for such dips.
A serial adapter or USB socket is a port. It looks for a chip at the other end of its two lines, and says why it finds none
(`trouble` in what the simulation reports). Uploads go by the port: the adapter calls for ten seconds, with a pulse on DTR
now and then, and the chip answers if it is in its loader by then.

`Pcb.lacks` lists what a bare chip still needs, each with the function that adds it. `gerber.gd` writes the layers from the
same pads, tracks and silkscreen that the pictures are drawn from. Clearances in the ground fill are drawn as clear shapes on
top of it.

### Chips (`avr.rs`, `esp.rs`)

The game never interprets sketches. arduino-cli compiles them for the exact board, and the binary is written to the
chip's flash.

- **ATmega328P** runs in [simavr](https://github.com/buserror/simavr), linked into the library.
- **ESP32, ESP32-C3, ESP32-C6 and ESP32-S3** run in Espressif's [esp-emu](https://github.com/espressif/esp-emulator). The game holds the
  chip's clock over its co-simulation socket, so a chip only gets the time the game grants it. Pins, PWM, analog values,
  I2C, SPI and serial cross that socket. Pin directions and pull-ups aren't in the protocol; the game reads them from the
  chip's registers through the debugger port. Flash is a file, so what a sketch saved survives a dead battery.
- **Wi-Fi**: see below. Nothing leaves the computer.

Two quirks of esp-emu 1.6.0 are worked around in `esp.rs`: it connects a serial device only when both directions are
routed, so a listen-only sketch gets an unused pin for the other one; and it never delivers bytes to the ESP32's third
serial port, which the game says in the serial monitor.

### Radio and networks (`air.rs`, `wifi.rs`, `sandbox.rs`, `network.gd`)

The emulator gives each chip one access point of its own that is always there. The game puts a shared radio on top, without
changing the firmware:

- **What a chip hears.** `network.gd` works out five times a second how strong every access point is at every chip and
  computer: sender power, antenna gains, free space, the ground's reflection, the shape in which an upright rod sends, and
  what each wall on the way takes. `wifi.rs` then answers for the Wi-Fi driver. It stops the chip through the debugger port
  where the firmware calls functions such as `esp_wifi_connect` or `esp_wifi_scan_get_ap_records` (their addresses come from
  the ELF file at upload) and puts the game's networks into the results. A sketch sees real names, wrong passwords, falling
  `WiFi.RSSI()` and reason 200 when the signal is gone.
- **Who reaches whom.** The emulator runs under a system call filter that hands every `connect`, `bind` and `sendto` to the
  game. `air.rs` decides: the same network and a good enough signal, or nothing. A weak signal slows a transfer down. The
  internet and the real local network are out of reach.
- **ESP-NOW** goes from chip to chip through the game, and reaches further than Wi-Fi, as it does in reality.
- **Cables** join access points and switches into one network. An access point takes over the name of the router it is
  plugged into, so a chip changes between them by itself.

- **Uploads over Wi-Fi** (`ota.rs`) talk to the ArduinoOTA code in the sketch. The chip writes its own flash and restarts, and
  the game then looks up in the flash which program runs now.
- **The home server** (`mqtt.rs`) is an MQTT broker inside the library. A chip's connection to it is accepted like any other.

- **Pictures on a page** (`page_pictures.gd`): the Browser shows `<img>`, as a JPEG or PNG file or as a stream
  (`multipart/x-mixed-replace`), which is how camera boards show live pictures. It closes the line while nobody looks. A line that broke is
  tried again every two seconds, and `sendPictures()` on the board lets go of a visitor who doesn't take a whole picture: the
  driver waits up to ten seconds for each one that is gone.

What differs from reality: a chip sees its router as the sender of what other chips send; only the usual ports are open
(TCP 23, 80, 81, 5000, 8080; UDP 4210, 5005, 8888); UDP broadcast isn't carried; all networks share one channel.

### Bluetooth and radio modules (`bt/`, `devices/radio.rs`, `devices/hc05.rs`)

- **Bluetooth** starts where the emulator stops: it hands over what the firmware's Bluetooth host says to its controller, and
  `bt/hci.rs` plays that controller for all chips. `bt/host.rs` is a small host for things without firmware: the laptop and
  the HC-05. Links between any two of them carry the same packets.
- **nRF24L01+ and SX1276** are models of the chips' registers, in one shared ether: a message arrives when frequency, rate and
  address fit and the signal is strong enough, with some luck near the limit.
- `network.gd` hands over what gets lost between any two of them, at 2.4 GHz or 868 MHz.
- A serial line may pass through a resistor. Two of them bring a Nano's 5 V down for an HC-05, and if too little is left
  nothing arrives.

### Sensors (`devices/`)

The BMP280, MPU-6050 and SSD1306 are models of the chips' registers, so drivers have to do what they do on real ones:
wake the MPU-6050, use the BMP280's calibration words, clear the display's random memory. The GPS sends NMEA text. SPI parts (the SD card with its FAT files, the ST7735 display) and one-wire parts are models of the same kind. All
of them read one shared description of the place they are in: pressure, temperature, acceleration, rotation, position.

### Rocket (`rocket.rs`)

Compressed air expands adiabatically and pushes the water, then itself, out of the neck. Drag, fins, wind and the
changing centre of mass act on a rigid body at 1 kHz. The stability figure in the panel is the distance between the
centre of pressure and the centre of mass, in bottle diameters. Liquids differ in weight and in how they leave the neck,
a narrower nozzle lets the same push out over a longer time,
stages push and drop off one after another, and hobby motors follow a measured thrust curve. The parachute opens when the servo in the nose turns
past 120 degrees, so releasing it is up to your code.

### Things that drive (`craft.rs`, `strain.rs`, `drive.rs`, `framing.gd`, `frame.gd`)

**A frame is a list of pieces and a list of joints.** `framing.gd` is the catalogue: every piece says how big and heavy it is and
where its holes are, `{"at", "out", "wide", "deep"}` in metres around its own middle. Holes that meet face to face are screwed
together by themselves; an axle (`"shaft"`) takes what has a `"bore"`; and what has `strap` is tied on anywhere. `frame.gd` keeps
the two lists, draws them and saves them, `frame_editor.gd` changes them, and `ready_made.gd` has the vehicles of the kits as
plain data.

**To put something of your own on frames** (a cutter, a gripper) add a piece that brings its catalogue entry
along: `frame.add_piece({"kind": "print", "at": Transform3D, "info": {"name", "mass", "size", "holes", "model": Callable}})`. With `"wheel": {"r", "w",
"tyre"}` in it, it rolls. A `Callable` isn't saved, so whoever adds such pieces gives them their model again after loading.
`frame.holes()` returns every hole of the whole frame in its own space. `Vehicles.of(main).frames` are all there are.

**The physics is ours, not Godot's.** `Craft` (`craft.rs`) is one rigid body with its wheels, at 1 kHz, on the thread of the board that
rides on it: each millisecond first moves the body, then feeds the sensors of the board, then runs circuit and chip. So a control
loop in a sketch sees the motion it causes without waiting for a frame of the game. Godot tells it every few frames what
is solid nearby (`frame.gd`, `_look_around`), and shows it 25 ms late, evenly.

A wheel's grip follows its slip: it rises, peaks and falls again, forwards and sideways out of the same budget, so a car that
brakes hard doesn't steer. Every ground has its own grip and rolling resistance, one number per ground in the tyre of a wheel (`"grip"`, `"roll"` in
`framing.gd`: concrete, grass, gravel, wood, slippery). What is not grass is a zone for the simulator: rectangles (`Frame.PAVED`)
and the oval of the gravel track (`track.gd`). Both rear wheels sit on one axle without a
differential, which is why the car needs more gas in a tight turn.

**Joints break** (`strain.rs`). For every joint the simulation works out what has to go through it to move everything behind it along:
pull, shear and bending. What is too much for the kind of joint breaks it, and whatever then hangs on nothing falls off as a
frame of its own. It remembers where it belongs, so **Repair it** can put it back.

**Motors and batteries belong to the circuit** (`drive.rs`): a motor is a coil with the voltage it makes itself when it turns, so it draws
most when it is held. A speed controller reads the length of the pulses at SIG like a real one, and only starts after half a second of
"stop". Packs, strong motors and controllers have plugs of their own that never touch the board (`DriveParts.plugs`). Their bodies lie beside the board, or
where they are mounted when the board rides on a frame (`ProtoBoard.bodies`).

**Frames hit each other** (`clash.rs`, `meet.rs`). Every piece is a box, a wheel is a round tyre that gives way. `clash.rs` finds
where the boxes of two frames touch and works out one push for both, with the weight of both, so what one loses the other gets:
`tests/clash.rs` checks momentum, its turning and energy in 2000 random crashes. A blade that turns fast (`BladeDef`) goes through its
millisecond in steps of 3 mm and *strikes*: it gives away speed, and its own frame takes the push back. A slow one pushes like
any other piece. A servo that lifts something has only the strength of `Framing.PUSH`.

For that, frames that are close have to go through each millisecond together, though every board has a thread of its own. `Vehicles`
sorts all loose frames into groups every four ticks (`CraftSim.gather`). In a group (`meet.rs`) each board waits until the others have
come as far, the last one works out the pushes for all, and they go on. A board that is 40 ms late is left out and catches up; its
frame goes along with its motors off. Nothing here may wait on the main thread, and a lock is always taken in the
order group, then frame. Two cars that push each other cost 11 µs for each millisecond.

### Marble runs and catapults (`contraptions/`, `marbles.rs`)

**The pieces** (`run_parts.gd`) are pieces of the frame editor like all others. `"rails"` lists what a marble rolls on: bars, bent bars, bowls
and boxes. The model on the screen is made from that same list, so one sees what the marble feels. Every rail goes down by 10 mm from
its start to its end, and the ends meet with two screws. `RunPlans.chain` lays rails one after the other, `RunPlans.post` puts posts below.

**The marbles on a frame belong to its simulator** (`marbles.rs`, part of `Craft`), at 1 kHz with everything else on it: what a gate does in a
sketch moves the marble in the same millisecond. A marble is a ball with a spin. It touches rails as exact shapes, not as triangles, which is
why it neither jumps at seams nor falls through. Pushes and friction of all marbles that touch are worked out together (twelve rounds,
starting from those of the last millisecond), and what a marble pushes against feels it: the frame, a belt with its motor, the arm of a
catapult. What touches must not make energy. When a tangle comes out faster than it went in, that millisecond is worked out again without bounce.

**Everywhere else a marble is a thing of the garage** (`marble.gd`), in Godot's hands. `contraptions.gd` hands it over: within 5 cm of a frame's box
to the simulator, and back beyond 14 cm. On a frame that is carried or worked on, marbles keep their places.

**A catapult** is an arm on a pivot with rubber bands: a spring of 90 N/m each, 60 mm long when loose, that keeps 15 % of what is put into it. The arm has
its own weight, so a light marble doesn't get everything. It is pulled back with 3 N·m at most, and a latch holds it: by hand, or a servo,
whose angle opens it (`p.link`, as with steering).

**What a board does with marbles** (`lift_parts.gd`). `"swings"` lists what of a piece turns with a servo: the fingers of a gate, the rail of
points. They are tracks with an `arm`, so a servo that pushes a marble feels it. `"belt"` is a loop with bars across it that runs with a motor's
shaft, by the same `press` joint that holds a wheel (`Form::Belt`, and `LiftParts.pose_belt` shows it with the same sum). `"beam"` and
`"eye"` belong to sensors, which are parts of the board with a body on the frame: every millisecond the simulator tells the board's light barrier whether a marble
is in its beam, and the colour sensor what light the nearest marble throws back (`Drive::sees`). The sensor itself is modelled at its registers (`color.rs`).

**On film.** Every camera that records asks `Contraptions.on_film` what it sees. It compares where marbles and catapults are with where they were a fifth of
a second ago, so only what moves counts. "A machine that runs by itself" needs a belt that a motor turns and two marbles that roll.

To try a run in the simulator alone, start `contraptions:run` with `HH_DUMP=FILE`: it writes down the frame as the simulator gets it.

### The garage as a home (`contraptions/home.gd`)

The part `homebox` is a switch box with three inputs and one output. Its inputs are the three bits of its level, as with `switchbox`, and the
addon `Home` reads them from `looks`, four parts in one: strip lights, garage door, blind, bell. `main.rang` tells of the bell, and `set_input` puts it on
the pin. The door is five panels that run round a corner, and one solid box behind them that grows as it comes down. Before it moves down it
looks for bodies under its edge. `Game.strip_light`, `door_open` and `blind_up` go into `Game.light`, so light sensors notice all three.

### Robot fights (`bots/`)

**Pieces** (`bot_parts.gd`): `Framing` and `DriveParts` take them in like their own. `"tough"` says how much better screws hold in a
piece than in plywood, and a joint is as good as the weaker side. A piece with `"blade"` is a weapon when it sits on a motor's shaft:
`frame.gd` tells the simulator its boxes, its reach and how hard it is to turn, and `clash.rs` does the rest. A fork is an ordinary piece behind
a hinge that a strong servo moves. `CraftSim.blades()` has the angle of each blade.

**Robots** (`bot_plans.gd`, `rivals.gd`): all of them, the shop's kits too, are written down in the form that `ReadyMade` builds.
Their boards are soldered, for a blow shakes out what is only plugged in.
The class follows from `Frame.all_mass()`. An opponent is a frame with `club` set to its name: it can't be taken, repaired or saved.

**The one who drives** (`bot_pilot.gd`) sees both robots as they were a moment ago (`slow`), aims as well as it can (`sure`), has a
temper (`way`), and moves the sticks of a receiver. It gets no other help. `HH_PART=duel HH_DUEL="Crumb|Pushpin"` with `tests/bots.gd` lets
two of them fight without a player, which is the quickest way to see what a change to a weapon does.

**Robots that nobody drives.** `Arena.alone(f)` is one with a chip and without a receiver. The referee switches its battery on at the bell and off
afterwards (`Arena._power`), and nothing else helps it: `examples/battle_bot_alone` gets its numbers from the distance sensor and from two infrared eyes
(`ireye`, `BotParts.look`: a ray of 25 cm for each). The three opponents with `alone` in `Rivals.LIST` don't run a real sketch. `BotPilot._by_sketch` drives them
and uses only what such sensors would tell: whether something is straight ahead and near, and whether the floor ends. `HH_PART=solo HH_DUEL=Doorstop
HH_ROUNDS=3` with `tests/bots.gd` lets the kit with its sketch fight and says why each fight ended; `HH_LOUD=all` adds where both were, ten times
a second. Fights differ a lot, so measure eight or more before you believe that a change to the sketch helps.

**The referee** (`fight.gd`) counts ten seconds for whoever stands still, looks who is in the pit or out of the ring, gives points, and
parts two that hold each other. `arena.gd` knows who may fight whom, brings the opponent, lends the transmitter, pays, and puts lost
pieces into `Frame.bag`: piece to whether it is bent. A piece whose joint got more than 2.5 times what it bears is bent.
`Vehicles.repair` takes good ones out of the bag, and new ones from the drawers for the rest.

**A tournament** (`tournament.gd`, `tournament_box.gd`, `tournament_board.gd`, `trophy.gd`) is an addon of its own that uses the arena. It goes from
"quiet" to "open" (one can enter) to "on", by seconds of play. `fights` has all six fights from the start, and everything else follows from it: `table()`, whose turn
it is (`next`), the boards. The player is number 0 in `names`, and `uid` says which robot is theirs. A fight of the others is played in the ring
(`Arena.let_fight`, with a second `BotPilot` in `Fight.first`) when the player stands near, and otherwise decided by lot, weighted by what
beating them pays (`strength`). A fight that goes on isn't in the save file and starts anew after loading. Guests are in `Rivals.LIST` with `guest`.

**Spectators** (`spectators.gd`) are the drivers who have nothing to do: five in a fight, nine on tournament day. `_melt` builds a `Person`, turns everything that
moves together into one mesh with the colours in its corners, and throws the person away: four meshes and five draws each, about 3500 triangles, and
nine of them think for 0.03 ms a frame. They see what the referee sees, his points, and `Frame.bumped`, and call `feel(who, much)`. Their voices
are worked out once on another thread: a few tones with the overtones of an "eh" or an "oh". Fetch what such a task made, or Godot aborts when the game closes.

**The ring** (`robot_ring.gd`) is a group of solids like the rest of the world. For robots its floor is one shape with a hole, whose `from` is the
middle of its top, not of the block. Hands reach over its walls (`Arena._aim`). The shader
of the grass knows where it stands. A fight against five motors with three chips running takes 2 ms of each round of physics.

### The robot mower (`robot_mowers.gd`, `mow_parts.gd`, `base_station.gd`, `devices/rtk.rs`, `examples/mower`)

Nothing in the game steers it. The sketch does, from what its RTK receiver and its compass say, and the game only answers two
questions for the mowing deck, once every physics step:

- **What do the blades cut?** `robot_mowers.gd` gives every lawn the way from where the deck was to where it is now, 3 cm at a time and
  only while the blades are fast enough. `robot()` of `job_mow.gd` cuts that, and says how many litres of grass it was. The deck
  (`drive.rs`) feels them as a load on its motor, so high grass costs power, and too much of it slows the blades until they don't cut.
- **Does something push the bumper?** Walls, things, shoes and the cat do, and so does lifting it. The deck then stops its blades and
  lets go of STOP. What the wheels do is up to the sketch.

An **RTK receiver** (`rtk.rs`) works like the cheap GPS until it hears a base station: a metre off, wandering. With one in reach it needs ten seconds, and is
then right to a centimetre in relation to that station. Where the station stands is off by up to 0.9 m, a new throw of the dice for every
place it is put down in. So a taught lawn fits as long as the station stays, and is shifted when it is moved, as with real ones.
`BoardSim.rtk_tell` hands the stations over to the simulator. The lines are real NMEA, with 4, 5 or 1 as the quality in GGA.

The sketch keeps the edges it was shown as lists of places in the chip's flash (`lawn_map.h`), draws them on squared paper with squares
as wide as a lane (`paper.h`), and always drives to the nearest lane that still has grass, around whatever is not free.

The machine stands on two wheels and **one** caster, with the battery in front of the axle. With two casters both stood on bumps now and then,
and the wheels turned in the air.

An ESP chip can have a part on each of its serial lines (here the transmitter's receiver and the RTK receiver): each line has a connection of
its own to the emulator. On an ATmega only the first one is wired. A compass on a frame gets the Earth's field from `Craft`, turned
with the body in the same millisecond.


### Things that fly (`craft.rs`, `devices/flow.rs`, `examples/drone`)

**A propeller** is a piece with `"prop": {"d", "pitch", "hand"}` on a motor's shaft. Thrust and torque come from its size, its
pitch and how fast it turns and moves through the air (`blow`). Near the ground it lifts a little more, and flown sideways it drags.
The torque turns the frame the other way, so a drone needs two of each hand, and a spinning propeller resists being tilted. One that
touches something with fast tips comes off (`Happened::Strike`, `SNAPS` in `frame.gd`).

**The sketch does all the flying.** Nothing in the game helps it: `examples/drone` reads an MPU-6050, a BMP280, a flow sensor and the
receiver, and sends pulses to four controllers, 250 times a second. Its sensors feel the frame at the place where the board
sits, with its shaking and its own weight not quite in the middle. The sticks command a speed over the ground, so without a key it stays
where it is. When the receiver says that the transmitter is gone, it sinks and stops.

**A wing** is a piece with `"wings"`: strips (`_half` in `framing.gd`), each with its place at a quarter of its depth, its span, and
the share of it that is a flap. For every strip `wing()` in `craft.rs` takes the air that meets it there, with the wind, the turning
of the whole and the stream behind a propeller, and works out lift and drag from the angle. Above 14 degrees the flow tears
off and it stalls. A wing that is bent up in the middle levels itself, a tail behind it keeps the nose where it is, and nothing says so
anywhere: it comes from the strips. That is also why the weight has to be in the right place. `Frame.balance()` tells the editor how far off it is.

**A plane's sketch** (`examples/plane`) has two things to know that a drone's hasn't, both in its `sensors.h`: in a turn the
accelerometer feels level, and speeding up feels like a raised nose. It flies angles, not places: stick to lean, stick to nose.

**The flow sensor** (`devices/flow.rs`, an ADNS-3080 on SPI) counts how the picture of the ground moves, by the frame's speed, its height
and its turning. It can't tell the one from the other, as in reality: the sketch takes the turning off with the gyroscope and
multiplies the rest by the height from the barometer.

**Two kinds of receivers.** `rc_rx` gives each channel a pin with servo pulses, for cars without a chip, and for `pulseIn` (see
`examples/remote_lamp`). `rc_ibus` sends all channels over one wire, which leaves a small chip enough pins.

**Speed.** An emulated chip has to keep up with real time while it flies. So a sketch must rest between its rounds (`delay(1)`), and
the emulator only opens network ports for programs that have Wi-Fi in them (`uses_wifi` in `esp.rs`): serving five ports that
nobody used cost a fifth of a core. A flying drone runs at 1.00 of real time here, with room to spare.

### The scooter (`scooter*.gd`)

`scooters.gd` is the addon: parcel, charger, radio, saving. `scooter.gd` rides by a simple model of its own, not by forces on
wheels: a motor that pulls up to a set speed, bends no tighter than 5.5 m/s2 to the side, and a low lying capsule that slides
along what it hits. The battery holds 110 Wh and pays for rolling (0.05 of the weight on grass, 0.02 on concrete), the wind
and every start. While `Player.ride` is set the player's own steps are off, and the scooter moves the player and the camera.
It draws itself in between two steps of the physics, so the picture runs smoothly at any frame rate.

`scooter_rack.gd` holds a rocket and two stages. They stay the same things as before, just not solid, and whoever picks one up
takes it off. `scooter_dash.gd` is the display. Its receiver is a real one: `BoardSim.radio_listen` puts an nRF24 without a
board into the ether, set like `MakerNrf.h`. It never answers, so a sketch can't take it for the board it is looking for. The
flight computer's sketch sends metres from the launch pad after the height, and that is all the scooter knows.

### Neighbours and their jobs (`jobs/`)

`neighbourhood.gd` is an addon: three people, each with a mood from 0 to 1 and a short memory of what the player did to them.
A bad memory lowers what they pay and changes what they say, until it is made good: by doing the same job well, or with
flowers. A lawn (`lawn.gd`) keeps the height of its grass for every ten centimetres in a small picture, which the shader of
the blades reads. The mower tells where its blades went between two physics steps, and exactly those cells are cut. It has
nothing to do with who pushes: `Lawn.cut` takes any path, and the robot mower uses the same call.

A gadget to mend (`job_repair.gd`) is an ordinary protoboard with its circuit, in which one thing was changed: a part turned
round, a wire missing, a wrong value, an empty battery, two parts swapped. Nothing looks for that change afterwards. Its owner
switches it on and looks at what the simulator says, in light and in the dark, so any repair that works is right.

The greenhouse (`greenhouse.gd`) has warmth, damp air and earth of its own, with a sun that comes and goes in 110 seconds.
`Game.climates` tells the sensors of every board in there about it. The board on its bench that has a switch box is its keeper:
what FAN, HEAT and PUMP say is what the machines do. Every five seconds it notes whether the plants were well, and the last two
minutes of those notes are the result that is paid for. The simulator knows a `soil` sensor (2.5 V dry, 1 V in water) and a
`switchbox` (three inputs that pull in at 2 V and let go below 1); both are ordinary parts that work anywhere.

Ohm (`cat.gd`) walks from his flap to his bowl and back. `Game.creatures` lists whatever runs about, and a motion sensor sees it
from four metres. While the player has that job (`job_cat.gd`), Priya's own router and MQTT server are on. They are ordinary
network boxes that stand in her house, listed in `Network.theirs`, so nobody can carry or save them. Her phone is whatever
arrives there under "cat", from any sketch. A visit counts when a message came between his first step and four seconds after
his last one, and any other message is a false alarm.

Every other time she wants to see him (`job_cat.gd`, `pictures()`). The little screen by her door (`cat_screen.gd`) is a computer on her
Wi-Fi: `Network.guests` gives it a place on the air, it asks every board there for its page, and shows the first `<img>` it finds, with the
same `PagePictures` as the Browser. While Ohm eats, the job asks five times a second which cameras have him in the picture: the eye of the
board whose page is on her screen, and every camera that records (`FilmEye.fills`: how much of the picture's height he takes, 0 when
something stands in front). A meal is worth the share of these looks that showed him larger than a dot. What a film shows counts once the
film is finished, and only while it still exists.

### Mining (`mint.gd`, `power.gd`)

`mint.gd` has the coins and their price, `power.gd` what it costs. Each machine that mines has a speed from 40 to 100 %, which
follows from the air around it: full speed up to 33 degrees, a crawl from 50. A slower machine draws less. What all of them in
the garage draw warms it, by 8.5 degrees for each kilowatt, or 3.6 while the fan in the wall runs. The fan is on when a board in
the garage has a switch box whose FAN is high, and nothing else can switch it. A motor with a propeller within 80 cm of a machine
takes up to 6 degrees off it.

The meter adds up dollars. After 300 seconds with something running, or when the sum gets near to what the player could pay with
all money and coins, it becomes a bill. If there isn't enough money, nothing is taken, mining stops, and the bill pays itself as
soon as there is. It never grows. A garage saved before there were bills starts with an empty meter.

**What electricity costs** follows a day of 24 prices that takes eight minutes (`power_price.gd`): cheap at night and at noon, dear in the
evening. Each hour differs by up to 12 % from day to day, and the number of the hour decides how, so the next day is known ahead. The mean of
the table is exactly 1, so whoever never looks at it pays what `Mint.POWER` says. `Power.clock` runs whether something is on or not.

Whatever else hangs on a socket calls `Power.draw(watts)` in each frame, as the 3D printer and the scooter's charger do. `Power.use` puts it on
the same meter and bill. While a bill is unpaid only mining stops, so what the others use comes on top of the debt.

The meter is on the garage's Wi-Fi (`smart_meter.gd`). It is a `NetGear` server like the ones from the shop, with a name of its own
(`called`), in `Network.theirs` like Priya's. So `mqttBegin("meter")` finds it, and its page with the curve is the one of the home server. It
says the price under `power/price`. "off" under `power/mining` stops all machines that mine, and "on" starts those it has stopped, but
never one that the player had switched off.

Noise is worked out in dB at each neighbour's window, from distance, the garage wall and how hard the fans of the machines work.
After a minute above what somebody bears they say so, and it is one of their memories like any other. A quiet minute mends it.

### The shed (`shed.gd`, `sheds.gd`)

A shed is `Furniture`, so buying, unpacking, carrying, turning and saving it need no code of their own. In the hands it is its own preview, in full
size, 3 to 9 metres away. `Shed._trouble` says why it can't stand somewhere: the yard ends at the fences (`YARD`), the drive, the way to the front
door and the flea market's patch stay free (`FREE`), nothing solid may be in it, and the door has to open. It turns by quarters, because rooms and
the walls that take a radio signal are boxes along the axes.

While it stands (`stand_there`, `_leave`), it is in five lists: `Shed.all`, `Game.rooms` (no GPS, no wind), `Game.climates` (its warmth is what
every sensor and machine in it feels), `Network.walls`, and the plots where no grass grows. `Shed.around(p)` gives the one a place is in. `power.gd`
asks it whether there is a socket and how many dB stay inside, `Game.light` how bright it is, `Network.way` for the way through its door.
A kilowatt warms it by 15 degrees with the door shut and by 7 with it open; the garage takes 8.5. A shut door keeps 14 dB in, an open one 6, the garage 8.

Its walls belong to the body of the furniture; doors, roof and switches are bodies of their own. Vehicles remember every `StaticBody3D` they have met,
so these carry the mark `moves`. The sign beside the door takes it down, when nothing is in it. `sheds.gd` keeps which doors were open and packs a
shed up again.

The long bench (`long_bench.gd`) has the piles of blank protoboards that only the garage had (`blanks.gd` lays out both). Everything else was already
within reach everywhere, because the drawers are the player's and not the bench's. The rack (`rack.gd`) knows its places by what is put in: `Rack.places`
gives those still free for a rocket or a board, and E takes the nearest to where one looks (`racks.gd`). What is in it stays an ordinary thing in the world.

### The airfield (`airfield.gd`, `airstrip.gd`, `turf.gdshader`)
Beyond the gravel track the farmer lets a strip of 110 x 10 m, along x with its middle at (0, 0, 78). `Airstrip` is what stands there: the
board, the shelter, the tractor, and once it is rented the runway with its signs and a second windsock. The tractor follows one line of points
(`_find_way`): along the board, up and down the three lanes, and back in a wide turn. How far it is gives `done`, the number of mown lanes, and
the two shaders (`turf`, `blades`) cut the grass by the same rule. It stops while the player stands in front of it. When it is back,
`Airstrip.ready_` adds the strip to `Frame`'s zones, with the numbers of gravel: mown and rolled ground is about as firm.

`Airfield` is the addon: rent, prizes, the board's text, and what is saved. It watches every plane and drone of the player's own from the moment
it is half a metre up. After 6 s in the air and 4 m of height the next touch of the ground is a landing. Its place and how fast it sank just
before count, and it is judged when the craft lies still. Whoever is in the air again for a second has only touched the runway. Points: 100,
less 3 for each metre from the line (a drone: 30 for each metre from the middle of the ring), less 25 for each m/s above 0.6. Nothing for what
broke, landed beside the strip or lies on its back. A medal pays what is still missing to its prize, so gold is worth the same whether bronze
came first or not.

### Shapes (`shape.gd`, `shape_kit.gd`, `solid.gd`, `shape.rs`)

A design is a shape to start from with its numbers, and a list of steps: an outline seen from above, the front or the side, pulled
through a depth and added or cut. The solid is worked out from that list each time something changes, by the solid modelling that
comes with Godot (CSG), in a few milliseconds. From there on a shape is only its triangles, in millimetres with z up, as in an STL
file; `shape.rs` measures them: volume, centre of mass, whether the skin is closed, slices through it. Everything that needs to know
a shape asks for one of those and not for how it was drawn, so an STL file from elsewhere is as good as a design of the game's.

### The 3D printer (`print.rs`, `prints.gd`, `printer_3d.gd`, `print_page.gd`, `printer_panel.gd`)

`print.rs` slices a shape as it lies on the bed: for each layer the plastic it takes (walls, floors, the pattern inside, supports,
rim), a path for the nozzle, and what it stands on. It works on a grid of squares of 0.4 mm or more and at most 170 layers, which
takes under 60 ms for all shapes of the game. Every square remembers how far it hangs over: it starts with its distance to
the nearest plastic below, and each further layer straight above takes a little of that away. A gentle slope never builds
anything up, a steep one adds to it layer by layer until it sags. Bridges of up to 20 mm between two sides hold, and a piece that
starts in the air never does. How tall a part may get before the nozzle knocks it off follows from the area and the width of its foot.

A second in the game is a minute of a real printer (`FASTER`). The printer (`printer_3d.gd`) works through its job by itself and
decides at each height whether something goes wrong: the bed's four corners at the first layer, then the grip, then the
overhang. It goes on after that, as real ones do, and makes spaghetti until it is stopped. Its panel gives the reason. The growing
part is the finished mesh cut off at the height of the nozzle by a shader (`printed.gdshader`), which also draws the pattern inside
on the cut and the lines between the layers.

A finished part is a kind of goods called `print:` and a hash, with its entry in `Prints.made`: name, plastic, weight, colours, holes,
the design's numbers, and the name of an STL file in `prints/` that has its shape. Changing or deleting the design doesn't change
parts that are printed. Kinds that are nowhere any more are forgotten when a garage is loaded.

### Printed parts on rockets (`printed.rs`, `rocket_prints.gd`)

What a part is worth is worked out from its mesh, never from the design's numbers, so an STL file from elsewhere counts as well.

- **Fins** are cut into 40 strips from root to tip. That gives span, area, sweep and centre of pressure for the lift; thickness and edges for
  the drag; and the speed at which it starts to flutter, after the rule from NACA TN 4197 that hobby rocketeers use. Thickness counts
  most. Plastic with a pattern inside is counted as a sandwich: stiff skins, a soft middle. A fin is lost when it has fluttered for 30 ms, or
  when lift bends its root harder than the plastic holds; printed upright, the layers lie across the bend and hold about half.
  Each fin differs by up to 4 % so that they don't all go at once.
- **Noses and bays** stand on a seam 25 mm above their lower end. What is below slides over the bottle or into the tube and has to fit; what is
  above makes the length, the drag (how blunt it is), and the room for a board, found by cutting the shape every few millimetres.
- A stage has `fin_part` (goods, or "" for foam board) and `lost`, a design `nose_part` and `bay_part`. `Rocketry.flight` turns them into the
  `fin` and `front` of the flight model. Without them everything is computed as before.
- Rockets are loaded before the add-ons, so `main._load` hands `Prints.made` over first.

A printed box is hollow for the player as well: its collision shape is the mesh, except while it falls. Boards in it are found by where they
lie, and come along when it is carried.

### Printed parts on frames (`wheel.rs`, `blade.rs`, `snap.rs`, `frame_prints.gd`)

On a frame a printed part is a piece whose kind is its goods, `{"kind": "print:...", "at": ...}`. `Framing.of` asks `FramePrints.of` for its
catalogue entry, which is worked out from the mesh, the plastic and the way it was printed, once for each kind. So nothing about it is
saved with the frame, and nothing can be out of date.

- **What it is** follows from its hole. One of 5.05 to 5.65 mm goes on an axle; then it is a propeller if its role says so or it has blades
  that push air, and a wheel otherwise. Holes of 2.9 to 4.6 mm take the M3 screws. A wide hole lets the axle sit to one side of it.
- **Wheels** (`wheel.rs`): how far flat ground is from the axle at 120 angles (the hull's support, so gaps in the tread are bridged), half the width, how
  soft the plastic is and how much of the surface is tread. From that come the five numbers of grip and of rolling. `Craft` rolls a
  wheel that isn't round by its shape: the ground pushes at the point that touches, not below the axle, so an egg climbs over its
  long side and comes to rest on its flat one.
- **Propellers** (`blade.rs`): cut at 30 radii, which gives each blade's width, angle and camber there. Blade elements with the wind they draw in
  give thrust and torque, and the same sum for a bought propeller of the same size gives the two factors `lift` and `brake` that `craft.rs`
  multiplies its formulas with. A copy of a bought one comes out at 0.996 and 0.995. The pull of the turning blade and the push of
  the air at the weakest radius give the speed that it flies apart at; soft plastic twists flat before that.
- **Balance**: the middle of mass off the shaft is a force that goes round with it (`HeavyDef`). The body shakes, and with it what the
  motion sensor reads.
- **Strength** (`snap.rs`): up to ten cuts across each axis, the weakest in its stretch, with what each takes in pull, shear and bending. Every
  millisecond `Craft` adds up what acts beyond each cut: joints, ground, its own weight. The layers' direction, the filling and a factor of 1.5
  for notches count. Screws hold no more than the plastic round their hole.
- **What breaks** becomes two pieces of the same kind, each with the plane it broke along (`"cut"`). Their shape, weight, holes and flight are
  worked out anew, joints go with the side they are on. `FramePrints.why` puts the reason into words. A repair takes a new part from the drawers.

`FramePrints.tell` adds all that to the end of `Frame.definition()`. In `craft.rs` it is `CraftDef.made`, and a frame without printed parts
computes as before.

### Cameras, films and the channel (`film*.gd`, `cameras.gd`, `channel.gd`, `uploads.gd`, `sponsors.gd`)

The laptop's webcam and the cameras from the shop share one eye (`film_eye.gd`). It draws the world a second time from where
the lens is, into a picture of 480 by 270, 12 times a second, and only while it records or somebody looks at its screen. Two
cameras never draw in the same frame of the game. One picture takes 2 to 3 ms on an RTX 5080, about half of what the screen
takes, and 1 to 2 ms on the processor (`tools/test_game.sh cameras:cost`). The finished picture comes back from the graphics
card without waiting for it, and is packed as a JPEG on another thread.

Five times a second the eye also notes what there is to see: a rocket in the picture and flying, a lit LED, the player, a
motor turning, and for a camera that rides on something its height and speed. Something counts when it is in the picture, near
enough, and nothing solid stands in front of it. This works without graphics as well, which is how the tests run.

A film (`film.gd`) is one file with the pictures one after another, and a log of what was seen when, with height and speed
every quarter of a second. A minute takes about 9 MB. All films together get 250 MB: after that the pictures of the oldest
ones that are already online go, then of the oldest that wait. The log and one picture stay, so a film can still be uploaded.

A video is a list of pieces: which film, from when to when (`Channel.pieces`). Cutting changes only that list, so everything can
be undone, and a video can have pieces of several films. After every cut the logs of its films say again what is in it. "Keep
the best part" takes the moments that are worth most, with a second before and after.

What a video earns (`Channel.appraise`) is a list of reasons, which the player sees before and after uploading: every
topic it shows, the height and speed of an on-board camera, a sharp picture, and up to 40 % for having no boring moments. A
topic the channel has never shown counts half as much again, then less each time, down to a quarter. Height and speed keep their
full value when they are the channel's best so far.

Uploading (`uploads.gd`) sends 0.15 MB for a second of film at 0.08 to 0.6 MB/s, depending on the computer's Wi-Fi bars. It
stops while the network has no internet and goes on by itself, also after loading. The ads pay when a video is online.

**A camera on a board** (`camera.rs`, `board_cams.gd`, `board_eye.gd`) is the part `xiao_sense`. The emulator models the camera port of the
ESP32-S3 and takes whole pictures over its co-simulation socket; `camera.rs` is the OV2640 on the other end, with the registers
the driver looks for and writes to. From them the simulator knows the size and format the sketch wants (`Wish`), and `poll` hands
that to the game while pictures are being taken. The game draws the world from the lens ten times a second, packs it as a JPEG file and gives it
back with `show_camera`. The sketch uses Espressif's own `esp_camera.h`; `MakerCamera.h` only knows the pins and how to keep
a web page's line open.

Sponsors (`sponsors.gd`) are a table: what a company likes, how many videos of it make it write, what it sends, and what the next
video has to show for a bonus. A new one is one more entry there.

A camera strapped to something isn't its child: it follows by itself after the other has moved, and the save remembers what
it sat on. For a rocket it is a load (`Load` in `rocket.rs`): its mass moves the centre of mass, also sideways, and the wind
pushes on it, so a phone on one side makes a bottle rocket lean and takes half its height. Each camera has a hardest blow it
survives. A rocket's landing speed becomes a push in g over 6 cm of give, which breaks a phone at 13 m/s and an action camera
at 47 m/s.

### Second-hand things (`scrap.gd`, `gadget*.gd`, `repair.gd`, `own_pcs.gd`, `ads.gd`, `street.gd`, `used_*.gd`, `wear.gd`, `worn.rs`)

An old appliance is a circuit like one on a protoboard. `gadgets.gd` has a table for each model: which parts are in it, where
they sit, what holds them, and to which nets their pins go. `Trial` (`worn.rs`) solves that circuit once, for a second of
simulated time, when somebody switches the thing on or asks its seller a question. A radio is silent because its capacitor is
shorted, not because a flag says so, and the same capacitor shorts a board of the player's.

A used part is the same kind of part to the simulator as a new one. It may bring a fault along: `dead` (open inside), `short`,
`weak` with an amount, or `stuck`. `board.rs` honours these in the part's own equations, so a weak motor draws less and turns
slower, and a weak cell sags under load. `wear.gd` decides what years do to a part, and which readings a multimeter gives of
it; those readings are solved as well. The game never says that a part is faulty. It shows the reading next to what a good
part gives, and the player marks it.

The drawers count new parts by kind. Used ones never go in there: each is one item in the crate (`used_box.gd`), with where it
comes from, its age and the player's verdict. The workbench lists them above the drawers. On a board such a part has a `used`
with the same facts, and taking it off, clearing the board and undo bring it back into the crate.

An ad (`ads.gd`) holds the finished thing, with all its faults, before anybody buys it. Eight sellers each have a character:
some have tried it, one measures, some don't know, some lie. Their answers come from switching that very thing on.

Repairing (`repair.gd`) uses the same circuit. The multimeter reads the nets from it, volts with the power on and ohms with it
off. An empty place takes a used part from the crate, or a new one from the drawers; capacitors, resistors and cells of another
size fit within limits, and the circuit then has that value. While a device is on, each change solves it again, so it comes
to life at the moment the last fault is gone. A mended laptop with its lid on can become one of the player's computers. Anything
else runs where it stands or goes into the ads: a buyer tries it first, and how long that takes depends on the price against
what it is worth (`Ads.wait_for`).

A PC of the player's own (`own_pcs.gd`) is the case itself, with its lid on or off. A screen is a computer without a case: it is
lit while a PC that runs stands within 2.5 m, and its programs are its own, so two screens show two things. The number of cores
sets `--jobs` for arduino-cli up to what all other computers use. Two cores get half of
that, which took 15 s instead of 13 s for a sketch with Wi-Fi, and 6 s instead of 5 s for blink (five pairs of runs on 24 threads).
Twice as many jobs didn't help. So a PC with 6 cores or more compiles ahead instead (`compile_ahead.gd`): when the player pauses for
1.5 s, a copy of the sketch is built at a low priority, and Verify or Upload finds it done. The graphics card sets what the first
screen mines. The card is a load on the 12 V line. One that draws more than its supply can give pulls the line down, and the PC goes off.

Outside (`street.gd`) a quiet stretch, collection day, another quiet stretch and the flea market follow one another, by minutes of
play, since the clock in the game has no days. What there is comes from the number of the day, so a save only keeps that number and
what has been taken.

**Frames take used parts too** (`scrap_parts.gd`). An empty case can be sawn up: `ScrapParts.CASES` says what each model gives, and
`ScrapParts.pieces()` adds those pieces to the catalogue of `framing.gd`, with holes, weight and strength like any other, but without a
price. The frame editor lists what lies in the crate above the drawers (`_count_used`). A piece on a frame that came from there has a
`used`, just like a part on a board; a motor or a battery has the same one on the board, so its wear counts there. Taking the piece off,
taking everything apart and undo put it back into the crate by its `uid`, and `UsedBox.add` never takes the same one twice. A lost one
can't be bought: `Vehicles.repair` looks for another of its kind in the crate.

A toy's receiver (`toy_rx` in `drive.rs`) is a radio and two motor drivers on one board. It knows full speed, slower and off, and turns
on the spot. `ToyRemote` is a transmitter that only finds such receivers. The motors in the toy cars are the same gear motors
the shop sells. A worn one has more resistance and less grip on its gears, so it is slower under load.

Builds with cut pieces or a toy's receiver can't be shared, since nobody could order the parts.

A new model is an entry in `MODELS`, with its case in `gadget_look.gd` and in `ScrapParts.CASES`. `tools/test_game.sh scrap:models` checks that it
works when whole, that each fault in `culprits` stops it, and that nothing in it overlaps.

### The laptop

A real screen in the world: a viewport drawn on the lid, with the mouse mapped through the glass. **E** picks it up and
puts it down anywhere, **F** opens it. Sketches are normal files in a normal folder, so any editor works. The library
manager is arduino-cli's, with a folder of the game's own.

### First steps (`first_steps.gd`, `lessons.gd`, `wiring.gd`)

`lessons.gd` has the steps as a list: what the card says, a function that tells whether it is done, one that says what is wrong, and
one that names what to point at. None of them asks for a certain click. They look at the garage: whether a current could go round
from pin 4 through a resistor and an LED (`wiring.gd`), whether the LED was seen to change, which sketch is in the chip. So a step
that is done already is skipped, and every way there counts. `first_steps.gd` shows the card, asks these functions eight times a
second, and waits 1.4 s before it calls something wrong, because half a wire is no mistake. A new garage asks first (`fresh()` of an
addon). One that was saved before is never asked, but the manual can start the steps, on a protoboard that is still empty.

### The manual (`manual.gd`, `app_manual.gd`, `game/manual/`)

**To add a page**, put one Markdown file into `game/manual/`. Nothing else has to know about it:

```
---
title: Sails
chapter: Vehicles
order: 30
find: wind boat cloth
---
What it is, in a sentence or two.

![A ready-made board](board:Blink)

- One thing to do in each line, with **the words on its button**
- Links look like this: [the first LED](page:first_led), [an LED](part:led), [blink](sketch:blink)
```

A new `chapter` makes a new chapter, `order` sorts within it, and `find` has words that somebody might search for but that aren't
in the text. A link with nothing else on its line becomes a button when it starts something (`shop:led`, `start:0`). Pictures are
taken by the game when the page is opened, by `photo.gd`: `part:`, `shop:`, `board:`, `pcb:` (that board as a circuit board),
`rocket:`, or `strips:half` for how a protoboard is joined.

Every part on the shelves and every ready-made board has a page without anybody writing it: what it does, a table of its wiring
worked out from the ready-made boards that use it, their sketches, and its price. `game/manual/parts/<kind>.md` adds to a part's
page what the game can't know, such as a first sketch. `manual:pages` checks that every link and picture leads somewhere, and
`manual:code` compiles every sketch in the pages.

### Playing with a controller (`gamepad.gd`, `pad_*.gd`)

`Gamepad` is an addon that hears the controller in `_input`, before anybody else, and keeps what it says to itself. An open list has a window of
its own that gets everything first, so it listens there too, and Godot's own actions for controllers are taken out. Most buttons become key events (`Gamepad._means` has the list,
for each `where`: walk, ride, pilot, point), so the rest of the game doesn't know about them. A new key for the player needs a line there and one in `PadWords.KEYS`. Only what a key can't say is asked
for: `Gamepad.walk()` in `player.gd` gives how far the stick is pushed. `Gamepad.is_mine` tells the events it makes from real ones. Everything else that
is pressed, or a mouse that moves, means that the player went back to the keyboard (`Gamepad.on`).

`Gamepad.sticks()` are the two sticks of a transmitter: roll or steering, pitch, power, rudder. `Transmitter._by_thumbs` takes them as they are,
where keys are smoothed because they jump from nothing to everything. Each direction has a dead zone of its own there, so that a push ahead that
is a little off doesn't steer. A plane's power stays where it was left; the stick springs back and only moves it. Once a trigger is
pulled, a car or a robot is driven with the triggers and the left stick, until a stick gives gas again. On the scooter (`Gamepad.ride()`) the
trigger says how fast to go.

The hints keep the names of the keys in their texts. `PadWords` is a `Translation` that is only registered while the controller is in use: Godot
asks it about every text it draws, and it puts "Y" where "E" means the key. A single letter counts as a key only in places where it can be
nothing else, such as "E  pick up" and "press E", so "C to E" of a transistor stays.

Buttons are meant by their place, as Godot does it. What is printed on them comes from the name of the controller (`Gamepad.style`).

Where there is something to click, `PadPointer` moves an arrow of its own and sends the events of a mouse, so every editor and the laptop
work as they are. The right stick drags with the mouse button that turns a view there (`_turn`), and turns the wheel everywhere else. A new
view that can be turned belongs in `PadPointer._view`. The D-pad (`jump`) looks through everything on the screen that can be clicked, on the
laptop too, and takes what is nearest in that direction; what is hidden in a scrolled list comes into view first.
`PadKeyboard` is drawn, not made of buttons, and takes its clicks before the laptop gets them. It types with key events. Those need device 0,
because Godot's own actions (Enter, Backspace) ignore others, so they carry a mark instead (`Gamepad.is_mine`).

`PadPage` is the controller's page of the menu. Its settings are plain variables of `Gamepad` and saved with the garage. It vibrates when what the
player moves (themselves, the scooter, the vehicle they steer) loses more speed from one step to the next than braking could take.

A controller that disappears, or a window that loses the focus, lets go of everything. Tests pretend to have controller 77 (`HH_PAD` in
`tools/test_game.sh`), and then no other one counts.

### Sharing builds (`shared.gd`, `sharing.gd`, `shared_page.gd`)

A shared build is one `.homehack` file: JSON with `homehacker` (the version of the format), `what` (`board`, `pcb`, `rocket` or `frame`),
`name`, `note`, the build itself, and the sketches as text. `Shared` makes and reads it, `Sharing` is the window for giving one away
and takes files dropped on the game, and `SharedPage` shows one in the Data program.

**The file is somebody else's**, so `Shared.read` takes nothing over that it hasn't checked: it builds a new dictionary out of known
keys, kinds, colors and values, with numbers in their limits, and lays the build out on a board of its own to see whether it fits.
A file with anything odd in it isn't opened at all, and says why. `save` reads its own file back, so the game never makes one that
others can't open. **A new setting of a part has to be added to `_settings`**, or it stays behind.

- Names of sketches and their files are letters, digits, `_` and `-`, because they become folders and end up in the command line of
  the compiler's build steps. Only `.ino`, `.h` and `.cpp` come along: the ESP32 core takes `build_opt.h` as options for the
  compiler, and with those it can be made to start any program.
- Sketches run on emulated chips that have no way out of the game (`sandbox.rs`), but a real compiler reads them. `_harmless` refuses
  what makes it read other files: includes with a path that leads away or that is hidden in a macro, `#embed`, assembler, names of
  sections. That is a hurdle and not a wall: what a cleverer sketch could get at would still only reach the emulated chip.
- What refers to another part does so by its place in the file's list (`LEADS`: what a speed controller drives), because parts
  have other numbers on another board.
- Of what is printed on a rocket or a vehicle the design goes along (`shared_prints.gd`), as `prints` with names `print1`, `print2`: the
  start, its values and the steps, checked like everything else, and the STL file when the shape began as one. The game that opens it builds
  the mesh itself, so nobody can send a fin that weighs nothing. The part becomes known to `Prints` without a file and without one in the
  drawers. "Keep" puts the design among the player's shapes, and whoever prints it gets goods with the same mesh.
- Two prints of one design are different goods, in another color for a start. `Prints.like` finds what is in the drawers of the same shape. Rocket
  designs, shared vehicles and repairs take that.
- A frame is written as its pieces and those joints that were glued or strapped. Screws and axles follow from the holes. Whether it holds
  together is tried on a frame that nobody sees. One with a circuit board of the player's own can't be shared yet.
- A sketch can still keep the compiler busy for a long time, or use a lot of memory. Nothing limits that yet.
- Nothing is overwritten: a sketch, design or file whose name is taken gets a number, unless it is the same to the letter.

`share:bad` in `game/tests/share.gd` has a list of files that must not open. Whoever extends the format adds to it.

## Files

| | |
|---|---|
| `game/scripts/` | the game: `main.gd` ties it together, `proto_board.gd` and `board_editor.gd` are the bench, `pcb*.gd`, `layout_view.gd` and `circuit_board.gd` the player's own circuit boards, `shape*.gd` and `solid.gd` the player's own parts, `print*.gd` the printer and what comes out of it, `app_*.gd` the laptop's programs |
| `game/scripts/parts.gd` | the part catalogue: pins, sizes, limits, looks |
| `native/hh-sim/` | the simulation; `native/hh-gdext/` binds it to Godot |
| `game/manual/` | the pages of the manual on the laptop |
| `game/tests/`, `tools/test_game.sh` | the game, played by script |
| `tools/check_gerber.py` | reads factory files without the game's help; `tests/bare.gd` runs it on every ready-made board |
| `third_party/` | the emulator's protocol file and one register header |

The garage is saved in `~/.local/share/godot/app_userdata/Homehacker`: `save.json`, `sketches/`, `downloads/` (with shared builds, `*.homehack`), and one
flash image per chip in `chips/`. Circuit board designs are JSON files in `circuits/`, shapes in `shapes/`, with STL files in `shapes/stl/`.

## Adding a feature

A script that extends `Addon` (`addon.gd`) and one line in `ADDONS` of `main.gd`. It starts with the garage, keeps its own data in the
save under its own key, can hand programs to the laptop and pages to the Browser (`sites`), unpack goods of its own (`unpack` for what one carries, `set_up` for what is too large), put radio modules on the air (`antennas`), and what the player carries of it is back in their hands after loading.

## Adding a job

A script in `jobs/` that extends `Job` (`job.gd` describes every method) and one line in `KINDS` of `neighbourhood.gd`. It says who has such
work, what they say, when they need it, what to put into the world, and how good the result is. Offers, the page in the
Browser, talking at the door, pay, moods, memories and saving are done for it. `job_mow.gd` is a complete example.

## Adding a part

1. `parts.gd`: name, size, pins, description, looks.
2. `board.rs`: what it is electrically, what it reads or shows, and what kills it.
3. An I2C chip also gets a register model in `devices/`.
4. A test in `native/hh-sim/tests/board.rs` that runs a real sketch against it.
