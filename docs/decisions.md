# Decisions

**2026-12-24, engine: Godot 4.7.** First-person 3D with good physics, light builds, and a clean way to bind native code.

**2026-12-24, simulation in Rust, outside the engine.** It is tested without graphics and could move to another engine.

**2026-12-24, run real firmware instead of imitating Arduino.** An interpreter for "Arduino-like" code would be quicker to
build and wrong in a hundred small ways. With emulated chips, libraries, timers, flash and Wi-Fi come along by themselves.
The price is that players need arduino-cli, and each ESP32 is a separate process.

**2026-12-24, first playable: "Bench to rocket".** One thread through everything that matters (circuit, code, cable, physics,
wireless, data) instead of a little of each feature.

**2026-12-24, public and GPL-3.0-or-later.** simavr is GPL-3 and is linked into the game, so the game has to be too.

**2026-12-24, invented names for shops, sites and coins; real ones for parts.** A sketch needs to know it is talking to a
BMP280. Nobody needs a real shop's name.

**2026-12-24, updates from GitHub releases, no error reporting.** The game asks GitHub for the newest release at start and
sends nothing else.

**2026-12-24, a self-check in the release.** `--self-check` compiles, flashes and watches a blinking LED, so a packed or
installed copy is proven by what it does.

**2026-12-24, stock is counted by the board editor, not by the board.** Boards can be laid out freely by saves, tests and
ready-made plans. Only the player's own hands take from the drawers.

**2026-12-24, a video earns by what the webcam really saw.** It checks what is in the picture (a flying rocket, a lit LED, a
moving servo, smoke, the player), so pointing it well matters. Repeating a subject pays less each time.

**2026-12-25, spare SPI selects are pads that no board brings out.** The emulator delivers an SPI transfer only when exactly
one claimed select is active, so a bus with one part, or a part whose select is tied to ground, needs a second one to claim.
On a dev board every pad has a hole and counts as wired. Each chip has a few pads that its boards leave out; `esp.rs` lists
the ones that were tried.

**2026-12-25, shorter steps for a chip with a one-wire sensor.** The emulator runs on while an answer is on its way. When a
whole reset pulse fell into one 1 ms step, a busy computer sometimes answered too late and the first reading was missing.
With steps of 250 microseconds it was never late in 69 starts.

**2026-12-25, libraries go into a folder of the game's own.** The player's own Arduino folder is used as well, but the game
never changes it. The compiler gets both.

**2026-12-25, a radio around the emulator, not in it.** esp-emu is closed and gives each chip a private access point. Changing
the answers of the Wi-Fi driver through the debugger port, and the connections through a system call filter, works with any
unmodified sketch and leaves the emulator as Espressif ships it.

**2026-12-25, signal strength is worked out in the game, not in the simulation.** The game knows where the walls are. The
simulation only gets a list of who hears whom, so its tests need no world.

**2026-12-25, Bluetooth between firmware and controller.** An ESP32's firmware has a complete Bluetooth host and talks to its
controller in standard packets. The game plays the controller, so every Bluetooth library works as it is. What has no
firmware (the laptop, an HC-05) gets a small host of the game's own.

**2026-12-25, an update over Wi-Fi goes through the sketch.** The upload speaks to the ArduinoOTA code in the running sketch,
the chip writes its own flash and restarts. If a sketch doesn't allow updates, there are none, as on a real board.

**2026-12-25, the server in the garage is a box, not a computer.** It speaks MQTT 3.1.1 and has a page. Boards use any MQTT
library with it. Running programs of one's own on it can come with the computers of 0.8.

**2026-12-25, hobby motors are earned, not bought.** A rocket club hands out badges for flights that came back on a
parachute, much as real clubs certify their members, and the shop sells each class of motor to those who have the badge.

**2026-12-25, the library stays loaded until the game ends.** Godot unloads it at exit while a network thread can still be
running in it, which crashed. It is linked with `-z nodelete`.

**2026-12-25, circuit boards in three releases.** 0.4.0 takes a circuit from the protoboard to a board that flies. 0.4.1
brings small parts, solder paste and hot air, connectors, and schematics drawn from nothing. 0.4.3 brings bare chips with
the circuit they need, a serial adapter to program them, and Gerber files. Each one is something to play with by itself.

**2026-12-25, a delivered board is its copper, not its schematic.** What touches is joined, what doesn't isn't, whatever the
design meant. That way every mistake behaves as it would on a real board, without a rule for each.

**2026-12-25, a schematic with names instead of lines.** Each pin shows the name of its connection, as real schematics with
modules mostly do. Lines between boxes with thirty pins would need as much tidying as the board itself.

**2026-12-25, the game can route.** Drawing tracks is fun for ten of them. The router leaves what the player drew alone, so
the important ones can be drawn by hand.

**2026-12-25, small parts are packages, not parts.** A resistor in size 0805 is a resistor with another body. Sketches, faults
and tips keep working without knowing about it, and a design can swap one for the other at any time.

**2026-12-25, hot air can do harm, paste runs out for nobody.** The skill is when to take the air away, so that is what the
game asks for. Counting syringes of paste would be a chore.

**2026-12-25, no bare MPU-6050.** Its pads are 0.5 mm apart. The router works on a grid of a third of a millimetre, which gets
between pads down to 0.65 mm, and most cheap board makers want the same room. The module stays.

**2026-12-25, nozzles come free with the bottles.** An open neck is empty in a tenth of a second, as in reality, which makes
stages hard to tell apart. A bottle cap with a hole of 9 or 7 mm is how many builders make the push longer, and it costs
nothing, so it isn't for sale either.

**2026-12-25, a bare chip explains itself.** It could just stay dark, as a real one does, and leave the player to guess among
six causes. It says which one it is: no crystal, held in reset, waiting for a sketch. Finding out is the game, but only when
there is something to find it out with.

**2026-12-25, ports are wires.** An adapter knows its chip by following its two lines, so crossed, missing and half-connected
lines fail as they do on a real bench. The price is that uploads name a port and not a chip.

**2026-12-25, Gerber files straight from the design.** No plotting library: the format is a page of text for each layer. A
reader that shares no code with the game compares what the files join with what the game simulates, and KiCad's files for the
same boards went through the same reader once, with equal copper.

**2026-12-25, roofs without grip.** A bottle that lies on a roof is lost: there is no ladder, and climbing would be a game of its
own. So roofs are solid but have no friction, and whatever lands there slides off to where it can be fetched.

**2026-12-25, lights are seen by an eye.** The brightness of LEDs and digits is averaged over 20 ms before it is drawn. Digits
that take turns, as on every real clock, look steady that way and don't flicker with the frame rate. The current in the
circuit isn't touched by it.

**2026-12-25, shift registers for the altitude display.** Four digits on eight pins alone, by turning pins into inputs
(charlieplexing), showed shadows: the ESP emulator reports pin levels at once, but whether a pin is an input only every
400 ms. Two 74HC595 change all their outputs at the same moment, need three pins, and cost a dollar each.

**2026-12-25, digits get a task of their own.** Sending a web page takes longer than one digit may stay lit. So the digits run
next to the main program and before it, and the sketch only says what they should show.

**2026-12-25, zoom while you hold it.** Shift and the right mouse button, up to 24 times: enough to see a bottle rocket at
250 m. The mouse slows down as much as the picture grows.

**2026-12-25, jobs are offers, never duties.** Nobody waits, nothing runs out, and giving a job back costs nothing. A lawn
takes two or three minutes and brings about as much as a decent video, and it needs a while to grow again, so it is
something to do between two builds and not a way to get rich.

**2026-12-25, a mishap costs, but can be made good.** Mown roses cost money and goodwill at once and stay in the neighbour's
memory. Doing the job well the next time, or a bunch of flowers, settles it. A grudge for good would only make people load an
old save.

**2026-12-25, a push mower that wants a walk.** Running bends the grass instead of cutting it. Otherwise everybody would run,
and mowing would be a race over the lawn instead of steering around flower beds.

**2026-12-25, shapes start from something.** A beginner who meets an empty sheet has to learn drawing before the first fin. So
a design starts from a shape near to the goal, and a few numbers get one there. Drawing comes on top, with only outlines and
depths: no constraints, no assemblies, no roundings along edges.

**2026-12-25, Godot's own solid modelling.** CSG is in the engine, needs no download, and gives closed skins (every shape to start
from is tested in small and large for that). It knows nothing of curves, only of triangles, which is what a printer gets anyway.

**2026-12-25, a file with holes in its skin is refused.** Real slicers guess what was meant. Here every weight and every layer
comes from the skin, so the program says what is wrong instead.

**2026-12-25, films are really recorded.** A video could be a picture and a number. But fetching a camera from the field and
seeing what it saw on the way up is the reward, so every film is there to watch. Small pictures, 12 a second, are enough for
that and keep the game smooth.

**2026-12-25, a card survives what breaks its camera.** Losing the film of the crash that broke the phone would punish the best
footage there is. The lens breaks, a new one costs 40 % of the price, and the film is safe.

**2026-12-25, films copy themselves.** A camera within a cable's reach of a computer is plugged in, charges and copies. A
file manager with a card reader would be true to life and a chore each time.

**2026-12-25, one camera for walls and rockets, one key.** E straps a camera to what the player looks at, if it moves or stands
upright, and puts it down on anything flat. No straps, mounts or tape to buy.

**2026-12-26, a frame is data, not Godot bodies.** Joints between dozens of rigid bodies wobble in any game engine, and its clock is far
too slow for a flight controller. So a frame is one rigid body of our own at 1 kHz, and the load on each joint is calculated. It
also makes building simple: pieces and holes in a list, which printed parts and robots can use as well.

**2026-12-26, screws put themselves in.** Whatever holes meet are screwed together, and screws, glue and straps cost nothing. Setting
forty screws by hand would be work, not fun; where to put a piece so that many holes meet is the interesting part.

**2026-12-26, a crash can be repaired with one button.** What broke off lies about and has to be near, then everything goes back
where it was. Rebuilding a car by hand after each crash would make people drive carefully, and that is the opposite of the plan.

**2026-12-26, the RC car needs no chip.** Its receiver talks straight to the servo and the speed controller, as in a real one. It drives
out of the box, and taking the receiver out and putting an ESP32 in its place is the next step.

**2026-12-26, the driver stands still and looks after the car.** The keys that walk move the sticks. The head turns by itself, because
nobody can steer a car and turn their head with the same mouse; C flies the camera along behind it.

**2026-12-26, a repair is right when the gadget works.** The game knows which fault it put in, but doesn't check for it. The
neighbour tries the gadget, and the simulator decides. So a detour with another wire counts, and so does a better circuit.

**2026-12-26, a hint after the first failed try.** Finding the fault with the multimeter is the fun of it, being stuck isn't.
After one try that didn't work the neighbour has a guess, and the guess is right. It costs nothing.

**2026-12-26, a switch box instead of bare mains wires.** A relay module would do in real life, with 230 V on open screws next to
a beginner's fingers. The box has the dangerous half inside, and three plain inputs outside.

**2026-12-26, a greenhouse in minutes, not days.** The sun goes round in under two minutes, and the earth dries as fast. One can
stand there and see the own sketch switch the fan on, and two minutes are enough to judge it.

**2026-12-26, dead things are dead for a reason.** Each appliance is a real circuit with a real fault in it. A list of
symptoms would have been quicker to make, but then measuring would be a guessing game with extra steps.

**2026-12-26, used parts stay out of the drawers.** The drawers count parts because one new resistor is like the next. No two
used ones are alike, so they are kept one by one in a crate of their own, and nothing in the drawers changes for anybody who
never buys anything old.

**2026-12-26, the game doesn't say which part is bad.** It shows what the multimeter reads and what a good part would give.
Deciding is up to the player, who can write "good" or "bad" on it, right or wrong.

**2026-12-26, large parts in small devices.** Real phones and laptops are full of parts that no hand can take off. These have
the parts of the workbench on their boards, so that what comes out is of use, and one big chip that stays.

**2026-12-26, a first radio for nothing.** Every garage has an old radio on the television, with the plug of its loudspeaker
out. One sees the fault without measuring, and learns to open things without spending money.

**2026-12-26, the first steps check the garage, not the clicks.** A tour that waits for one certain click breaks as soon as somebody
does the right thing in another order. Looking at the circuit, the chip and the rocket allows any way, and can say what is wrong.

**2026-12-26, the first rocket gets 100 g of clay.** With 0.6 l of water and the fins it has, the bottle needs that much for a
stability of 1. Larger fins do it too, but weight in front is easier to understand. It flies 47 m high.

**2026-12-26, a card in the corner instead of a voice or a locked screen.** Everything stays usable while it is there. At the
laptop the view steps back a little, so that the card covers nothing of the screen.

**2026-12-26, a second is a minute.** Three fins take a minute, a nose cone two. Long enough to do something else meanwhile, and to
be glad of a small part, but nobody waits an evening as with a real printer. The Print page shows the real time as well.

**2026-12-26, a print fails for reasons, never by chance.** No dice: the same part on the same bed always comes out the same. The Print
page marks in red what hangs in the air and says how small the foot is, but it doesn't forbid anything: a pile of spaghetti teaches
more than a grey button, and costs a few cents.

**2026-12-26, no temperatures, no speeds, no drying.** A real slicer has two hundred settings. Four stay: which side is down, how solid,
supports, rim. Those are the ones that change what one builds.

**2026-12-26, a printed part is what its shape is.** Lift, drag, weight and strength come from the mesh and the way it was printed. No hidden
bonus for printed parts: a pointed printed nose brings about 10 m because it makes less wind, thin fins with round edges 6 m, and the bay
costs 7 m because it weighs 85 g. Whoever prints a brick gets a brick.

**2026-12-26, fins fail by speed, and the game says the number beforehand.** "Steady up to 55 m/s" stands on the Print page and at the workbench, and
the workbench warns when the forecast is faster. Taking the risk stays possible, because a fin that tears off is half the fun.

**2026-12-26, printed parts are counted even with free parts on.** They are made, not bought: the printer is the way to get them.

**2026-12-26, a part that was just taken out isn't put back by itself.** An empty place takes a new part from the drawers first,
and a used one when the player has picked it in the list. The first version took whatever was shown, which was the broken part
that had just come out.

**2026-12-26, buyers try before they pay.** Selling a dead radio as a working one would be the easy way to money, and the
sellers in the ads already show what that is like from the other side.

**2026-12-26, screws and lids go back with one click.** Taking a thing apart is where one discovers it. Six screws a second time
are only work.

**2026-12-26, cutting never destroys anything.** A video only remembers which moments of which film it shows, so "Start over"
always works and a beginner can press every button. "Keep the best part" does it all in one click, and cutting by hand is
there for those who like it. Nobody has to cut: a video as it was filmed earns nearly as much as before.

**2026-12-26, the game says what a video would earn, and why.** Guessing what an audience likes is realistic and no fun. The list of
reasons teaches what to film next: something new, something higher, less waiting.

**2026-12-26, the ads still pay at once, when a video is online.** Views that trickle in over days would need a calendar, and
the player wants to order parts now. What takes time is the upload, and that depends on the Wi-Fi they built.

**2026-12-26, sponsors ask once.** One letter at a time, two deals at most, no deadline, and "No, thank you" is final. Their gifts
point at the next thing to build: a rocket film brings a barometer, the first smoke brings a new chip.

**2026-12-26, a PC is its case, and screens are bought apart.** Turning a finished PC into one of the shop's computers would have
been simpler, but then nobody could open it again. This way it can get a stronger card next month, and a second screen.

**2026-12-26, a graphics card can be too much for its supply.** No rule says which fits which. The card draws its amps, the supply
gives what it can, and the multimeter shows 12 V going down. It is the first thing anybody learns who builds a real one.

**2026-12-26, collection day and flea market come by minutes played.** Real days would mean waiting, and a game that wants to be
opened on a Tuesday. The page with the small ads says what comes next, and when.

**2026-12-26, a power bill instead of a running drain.** Before, money for electricity trickled away by the second, and at zero
everything went off. A bill every five minutes is something one can see coming and plan for. It comes early when it gets large,
so it can always be paid by selling coins, and there is no interest: mining may be a bad deal, but it never ruins anybody.

**2026-12-26, the fan in the wall has no switch.** With one, nobody would build a thermostat. It hangs there from the start, says
what it waits for, and in a garage with three rigs a board for $17 brings about $15 a minute.

**2026-12-26, much sold at once is worth less.** With a price that didn't care, a few rigs made every job and every video
pointless. Now ten coins cost the price 3 %, and 200 about half of it, for a few minutes.

**2026-12-26, noise costs a little goodwill, nothing more.** Two boxes and a few sticks are fine, three hot rigs are not. The
neighbour says so once, and forgets it after a quiet minute.

**2026-12-26, the manual writes the pages of parts itself.** Wiring that stands in a text goes wrong the first time a ready-made
board changes. So the table on a part's page is read from the boards that use it, and only what the game can't know is written by
hand.

**2026-12-26, pages are Markdown files, not code.** Anybody can add one or mend one without knowing the game's code, and several
people can at the same time. Only a small part of Markdown is understood, and a test says when a link leads nowhere.

**2026-12-26, Priya has a server of her own.** A message needs somebody who receives it. The home server from the shop would do,
but it costs more than the job pays, and the garage's Wi-Fi hardly gets to her house. So she lends hers, and the player meets a
second network with another name and password.

**2026-12-26, a cat instead of a timer.** The sensor sees a cat that really walks there, and the player who stands too close as
well. That is the lesson of the job: a motion sensor doesn't know who moves.

**2026-12-26, the scooter's display hears only what is sent.** An arrow to every rocket would make GPS, radio and buzzer
pointless, and no help at all leaves one searching a field of a square kilometre. So the display is a compass that fits the
message after the landing, and has a receiver for the flight computer. That one now also sends metres from the launch pad, as
two short whole numbers, because a message holds 32 letters. Older altitude displays skip them.

**2026-12-26, that receiver never answers.** An nRF24 tells the sender whether anybody got the message, and all boards share one
address. A scooter that answered would make the doorbell button report a bell that is switched off. Without an answer the
flight computer asked its module so often that the emulated chip ran late and its GPS had no position at the launch.
`MakerNrf.h` now pauses for a millisecond between two questions.

**2026-12-26, a scooter that can't leave anybody stranded.** 3 km at full speed is there and back to the farthest place a rocket
can land, twice over. With an empty battery one pushes with a foot, at walking-to-running speed. It charges in 2.5 minutes and
without a plug to handle, since plugging in is no fun the tenth time.

**2026-12-26, the rack takes rockets and stages only.** Boards, laptops and boxes are refused. They are small enough to carry,
and every other thing would need a place of its own on the rack.

**2026-12-26, all trees are solid.** Before, only the five near the house were, and one would have ridden through the rest.

**2026-12-26, a XIAO ESP32-S3 Sense instead of an ESP32-CAM.** The ESP32 reads a camera through its I2S block, and the emulator
says that it doesn't model that mode, so an ESP32-CAM would have needed a faked driver. The ESP32-S3 has a camera port of its own,
which the emulator does model: there the unmodified driver finds the sensor, sets it up and gets every byte of the pictures.
The Sense is a real board of the same size as the XIAO the game already had, and light enough for a rocket.

**2026-12-26, live pictures are small.** The example takes 320 by 240 points, as most real sketches for these boards do. Larger
ones work, up to what the sensor can do, but the game draws at most 800 by 600 and enlarges the rest.

**2026-12-26, the camera of a board has a slider for its tilt.** A real one hangs on a ribbon and is bent by hand. Without that a board on the bench would
film the ceiling, and one in a rocket's nose the sky. It bends past straight up and back over its own board, because that is what looks
outwards and down from a nose.

**2026-12-26, a board camera in a rocket looks through a hole in the clear nose.** Its picture starts just outside the wall. Drawn through the plastic,
every view towards the sun was covered in fine dots, which is the sun's shadow on a wall three centimetres from the lens.

**2026-12-26, closing the game waits for pictures that are still being packed.** Without that the engine hung or crashed when somebody closed the game
while a camera recorded (found by starting and quitting it dozens of times). It takes a few hundredths of a second.

**2026-12-26, a shared file with one thing wrong isn't opened at all.** Leaving out what isn't understood would be friendlier, but
then nobody knows what they got. The message says what is wrong, and a file from a newer game says that an update helps.

**2026-12-26, a shared build brings no parts.** It is a plan: the parts come out of the player's drawers, or the page says what is
missing and puts it into the basket. Otherwise a file would be worth money.

**2026-12-26, circuit boards and rockets are shared as designs, protoboards as they are.** Somebody who gets a circuit board has it
made, like the one who drew it. Tracks that were cut and wires added later aren't in the design, and the window says so.

**2026-12-26, the drone has an eye that looks down.** With a motion sensor and a barometer alone a drone keeps level and holds its
height, and the wind of this yard carries it 24 m away in 12 seconds. GPS is too coarse and too slow for hovering. A flow
sensor is what real small drones use, and it is one more part whose sketch one can read. Without it the sketch still flies: the
sticks then tell how far to lean, not how fast to fly.

**2026-12-26, the sticks of the drone command speeds, not angles.** With keys instead of sticks nobody can hold an angle against the
wind. Letting go means "stay here", and that is the most forgiving thing it can mean.

**2026-12-26, when the transmitter goes off, the drone lands.** Falling would be honest, but walking away from it to look
something up on the laptop happens all the time.

**2026-12-26, the first joint that gives way takes the blow off the others.** Before, a crash broke every joint that was over its
limit in the same millisecond, and a drone burst into all its pieces. Now those over their limit only follow when they carry three
times of what breaks them. A crash costs propellers and perhaps a motor.

**2026-12-26, frames no longer weigh their motors and batteries twice.** They were counted as pieces and again as parts of the board:
the RC car weighed 1087 g instead of 562 g. It is quicker now, and straps hold more, or it would lose its battery at every kerb.

**2026-12-26, an example brings along whatever lies in its folder.** There was a list of extra files by hand, and it was forgotten for
three sketches.

**2026-12-26, the plane flies without a chip.** A receiver, three servos and a motor are enough, as with a real one, and it is the
quickest way into the air. The one with an ESP32-C3 is the same plane, so the sketch is all that is different.

**2026-12-26, a plane's power stays where it was left.** The left stick of a real transmitter has no spring on that axis either. Keys
that fall back to zero would mean holding W for the whole flight.

**2026-12-26, the plane's autopilot circles, it doesn't come back.** It knows its height and its angles, not its place, so the wind
carries the circles away. Coming home needs GPS, and that is a good thing for the player to add.

**2026-12-26, the gravel is an oval.** A plane needs a straight runway, a car a way round. One track serves both, behind the
launch pad, where nothing else stands. It has no fence and no lap timer: that is a job for a sketch and a light barrier.

**2026-12-26, the frame editor tells whether a plane is balanced.** With the weight 3 cm too far back it can't be flown, and nobody could
see why. Real builders lift the plane at its wing tips with two fingers. A line of text does the same.

**2026-12-26, beeps and motor hums are one looped wave, not a sound made sample by sample.** Godot 4.7.2 still asks an `AudioStreamGenerator`
for its speed after it was freed (godot#124816, mended in 4.8). When other numbers have taken its place, the sound thread runs in circles for years and the game
freezes at its next sound. Every change to a board with a buzzer or a motor on it was such a chance. `Beeper` plays one square wave faster or
slower, and falls silent when nobody asks for a note. The test `beeps:freed` hangs at once with the old way.

**2026-12-26, a buzzer sounds only while its pin goes up and down.** When a `tone()` with a length ends, the ESP32 leaves its PWM running with
nothing in it. The simulated buzzer looked only at how fast it runs, so the parking sensor's short beep and the doorbell never ended.

**2026-12-26, what a printed part is on a frame follows from its hole.** There is no list to choose from: a disc with a 5.2 mm hole is a wheel, one with
blades is a propeller. That is how it is in a workshop, and it makes cogs, eggs and bars with a hole work without anybody having thought of them.

**2026-12-26, printed propellers are measured against bought ones.** The formulas of `craft.rs` fit real measurements, blade elements alone are
off by a tenth or two. So the same sum is done for both, and only the ratio is used: a good copy flies exactly like the original, and
sketches need no new numbers.

**2026-12-26, a broken part is one shape and a list of planes.** Two new meshes for every break would fill the garage with files that
nobody asked for. A plane is five numbers, and the halves are cut again when they are needed.

**2026-12-26, printed parts that broke in two can't be repaired, only printed again.** Everything else goes back together with a click, for
screws can be turned in again. With plastic that would make the reason it broke not matter.

**2026-12-26, holes for the 5 mm axle are 5.2 mm.** A printed hole comes out tighter than it was drawn. Below 5.05 mm it doesn't go on, above
5.65 mm it falls off, and in between it sits off its middle by half of what is left, which makes a wheel hop a little.

**2026-12-26, flexible filament is a spool of its own.** Without it every printed wheel would slide, and there would be nothing to find out. It holds twice
as well as PLA, still less than the rubber of bought wheels on concrete, and it is useless for anything that has to stay stiff.

**2026-12-26, brackets get their holes 10 mm apart.** They were spread out over each side and met no hole of any plate. Designs from
before keep theirs.

**2026-12-26, two frames that touch share one push, worked out in one place.** Before, each saw the other as a moving wall: both pushed, nobody
lost anything, and a light car could shove a heavy one for free. Handing pushes from thread to thread, some milliseconds late, would
have been simpler, but then energy comes from nowhere, and a spinning weapon is where one would notice. So frames that are close
wait for each other every millisecond. It costs little, because a chip's millisecond is shorter than a real one.

**2026-12-26, frames in each other are moved apart without a push.** Springs that push them out give them speed they never had. In 2000 random
crashes this is the one thing that changes what they turn with, by a few millimetres of lever. Everything else stays to nine digits.

**2026-12-26, tyres are soft for other frames too.** As hard as steel they passed on a blow within a millisecond, and a car that was hit at
walking pace lost its wheels. Pressed flat, the rim takes the rest.

**2026-12-26, a servo has a limit when it lifts something.** 0.18 Nm for the small blue one. What it steers or trims (wheels, flaps) moves as before:
that is light work, and a limit there would only cost time to work out.

**2026-12-27, printed parts are shared as designs, not as things.** A mesh in a file would have to be trusted, for weight and strength follow from it.
A design is a few numbers that can be checked, it is small, and whoever gets it can change it. They need a printer and plastic of their
own, as with real files off the internet.

**2026-12-27, the same shape in another color will do.** A design asks for a print by its goods, and those have color and plastic in them. Taken to the
letter nobody could build a shared rocket, or mend an orange wheel with a white one.

**2026-12-27, the robot mower gets a receiver of its own, not a better NEO-6M.** The cheap one wanders by more than a metre, and with that nobody
misses a rose. Real robot mowers use RTK with a base station, so that is what the shop sells, for a price.

**2026-12-27, a lawn is taught by driving around it.** Typing corners needs a map and numbers in the sketch. Driving once around with the
transmitter needs one key, and whoever does it sees at once what the machine will know.

**2026-12-27, the mower stands on three points.** The first plan had a caster in front and one behind. On the lawn both sat on bumps
now and then, and the wheels hung in the air. Springs would do too, but one caster less is simpler.

**2026-12-27, the bumper stops the blades in the deck, not in the sketch.** A mistake in a sketch must not cut toes. STOP tells the chip as well,
because what to do next (back off, go around, wait) is the interesting part.

**2026-12-27, G stays switched on when the transmitter is off.** A real transmitter's switch would, and it is what lets the mower work while the
player is somewhere else.

**2026-12-27, `compassDegrees()` turned the wrong way.** It said 270 when it looked east. Its page always said 90, and now it is.

**2026-12-27, a lawn doesn't grow while its job is on.** It grows a thousand times too fast, so that there is work again after a quarter of an hour. What the
robot had mown first was high again before it was done, and it got no more than two thirds. By hand, in three minutes, nobody had noticed.

**2026-12-27, the opponents are frames like the player's.** Same parts, same battery, same receiver, and a pilot who sees late and aims badly. Numbers
for "attack" and "armour" would have been a day's work instead of a week's, but then nothing that a player builds would matter.

**2026-12-27, fights have the classes of the real sport, but not its steel.** Ant, beetle and mantis are real classes: 454 g, 1361 g, 2722 g. Heavier ones
need machines that the shop doesn't have, and a room with thicker walls than a garage field.

**2026-12-27, the ring is 2 m wide and stands in the field.** It is smaller than real ones. At 2.6 m the robots were hard to see from where the
driver stands, and nobody would have carried one to a hall that is only a menu.

**2026-12-27, what is bent needs a new one.** Pieces that just came off go back on. Otherwise a fight would cost nothing, and the prize would be a
present. Losing pays $5, about a wheel, but only the first time to each opponent, and every further win pays half of the last. Otherwise giving
up again and again would be a job.

**2026-12-27, fighting robots come soldered.** At first they stood still after a few seconds, with nothing broken: blows shook plugs out of their
breadboards, just as launches do with rockets. That is right, and real builders solder. Making breadboards hold better would have been the
wrong end to change.

**2026-12-27, the controllers for robots brake at stop, and those for discs start softly.** Both do so in reality. Without the brake a robot turned on for
half a round after the key was up. Without the limit a disc turned its own robot over when it started.

**2026-12-27, the referee parts two that hold each other.** After six seconds, as in real fights. Two wedges can get stuck in each other for good, and
then nobody has lost.

**2026-12-29, a controller's buttons are keys.** The game reads keys in some thirty places. Godot's input actions would have been the textbook way, and
a change in every one of them. Now the buttons send key events, and only what is better with a stick is asked for separately.

**2026-12-29, the hints are translated for the controller.** The alternative was a function around every text that names a key, about a hundred of them, and
someone would forget it in the next one. The price: a new way of writing about a key needs a look at `PadWords`.

**2026-12-29, Y picks up and X uses.** A jumps, as in most games one walks about in, and B always leads out. The two things one does all the time are
next to each other under the thumb.

**2026-12-29, a stick pushed all the way is full power.** With the keys there is Shift for it, and 55 or 60 % without. A thumb has everything in between, so a
second limit would only be in the way.

**2026-12-29, a pointer for the controller, and no menus of its own.** Moving the focus from button to button is what consoles do, but boards, circuits and
shapes are places to point at, and they are most of the game. The D-pad still goes from button to button, by moving the pointer.

**2026-12-29, the keyboard on the screen has words of a sketch.** Twelve keys such as `digitalWrite(` make a small sketch bearable with a controller. Nobody will
write a long one that way, so the real keyboard types at any time, without switching anything.

**2026-12-29, one toy is enough for a robot.** The plan said "old things", but the first robot shouldn't wait for luck at three ads. The Mud Weasel
has two motors, a receiver, a remote control and a battery, and its case gives the floor and the wheels. Everything else makes it better.

**2026-12-29, the receiver of a toy starts softly.** Its transistors gave the motors everything at once, and a robot of 150 g with its battery over the
axle flipped onto its back. Good toys ramp up as well. Building it with the axle under the battery still tips it over, and the manual says so.

**2026-12-29, sawing up a case is one button.** Marking, sawing and drilling by hand would be a game of its own, for flat plates that all look alike.
What counts is which case gives what, and that it only works once the thing is empty.

**2026-12-29, scrap has no price and can't be shared.** A wheel out of a toy isn't in any shop, so a lost one is replaced from the crate or not at all.

**2026-12-29, a controller has mode 2 at first.** The power on the left stick is how most transmitters are sold, and who learned the other way changes it
in the menu. For everybody else the car settles it: gas on the left, steering on the right.

**2026-12-29, the controller vibrates only for hits.** Motors that hum all the time would be tiring, and a hit should mean something.

**2026-12-29, marbles have a physics of their own.** Godot's would have been free. But a gate, a light barrier and the marble between them have to agree on the
millisecond, and small balls on thin bars are what general engines are worst at: they hop at every seam, or fall through.

**2026-12-29, rails always go down 10 mm.** With a free slope every joint between two rails would need its own angle. Like this everything meets on a grid
of 10 mm, and posts with holes every 10 mm fit everywhere.

**2026-12-29, the hole of the funnel is 40 mm wide, for marbles of 16.** With 32 mm four marbles hold each other in a ring, as in reality. What mattered
more was the slope below it: on a gentle one two marbles side by side got stuck in 19 of 20 tries, on a steep one in none of 90.

**2026-12-29, F pulls the catapult back, and on its floor F opens the frame.** Both are "use". What one looks at decides, as with the board on a frame.

**2026-12-29, the marbles wait at the lift where a bar lies level when it comes up under them.** Lower down it comes up at a slant and throws them
back, again and again. So the rails run through slots in the bars, close to the belt.

**2026-12-29, a gate has two fingers on one servo.** With one finger the time it is open decides how many get through. With two, one is always down,
so each turn there and back lets exactly one through, however fast the sketch is.

**2026-12-29, the colour sensor sees marbles only.** What it says comes from the simulator of the frame, which knows its marbles but nothing else in the
garage. On a board without a frame it looks into the dark.

**2026-12-29, Priya's jobs with the cat take turns.** First a message, then pictures, then a message again. A choice between the two would be a
menu, and the cheaper parts would always win.

**2026-12-29, her screen hangs outside, by the door.** It belongs indoors. But then nobody could see whether the camera looks at the bowl, except by
walking back to a laptop that isn't on her Wi-Fi.

**2026-12-29, a sketch of its own for her Wi-Fi.** `cat_camera` is `live_camera` with another name and password. Changing two lines would have taught
something, but whoever has just learnt to upload shouldn't fail at a password.

**2026-12-29, cats earn money on the channel.** $2 for the first one, about as much as a crash. It is the internet.

**2026-12-29, without a home box the garage is as it always was.** Light on, door open, blind up, also when the battery runs out. So no sketch and no
empty battery can lock anybody in, and old garages load as they were. A button at the door opens it by hand as well.

**2026-12-29, HIGH shuts the door.** A real opener has one button that does everything in turn. For a first sketch it is easier when a pin means a
state: HIGH is shut, LOW is open.

**2026-12-29, a day of prices takes eight minutes.** The clock of the garage runs as slowly as a real one, and a price that follows it would hardly move
while somebody plays. Two minutes of evening are long enough to notice, and short enough to wait for.

**2026-12-29, the average price stays what it was.** Whoever ignores all this pays as much as before. A good rig still makes more than it costs even
in the evening. Stopping pays off for hungry machines, when the coin is low, and when the garage is hot.

**2026-12-29, the meter speaks MQTT, like the home server.** A web address with a number in it would have needed a new way of asking. So everything was
there: the library, a page with curves, and the button for on and off.

**2026-12-29, the meter only starts what it has stopped.** Otherwise a machine that was switched off because it was too loud would come back by itself
in the night.

**2026-12-29, an unpaid bill stops only the miners.** The printer and the scooter go on. Without money, a printed part or a trip to a job may be just what
brings some in.

**2026-12-29, a torn-off fin comes back whole.** It costs a walk through the grass, which is enough. A drawer full of broken fins would be good for nothing.

**2026-12-29, the shed is furniture.** What one carries shows in green or red where it would stand, and that is just what a shed needs as well. So there is no
building mode, and nothing new to learn.

**2026-12-29, a shed stands straight to the garage.** At an angle, everything that asks "is this in the room" and "is there a wall in between" would have to
calculate with turned boxes. Quarter turns look right next to a garage, and cost nothing.

**2026-12-29, a small shed gets hotter than the garage.** With the door shut it is quiet and hot, with the door open cooler and louder. So where the miners stand is
a choice, and not simply an upgrade.

**2026-12-29, only the yard has power.** A line hangs from the garage to the shed. Out in the field a shed would need a generator, which would be a thing of its own.

**2026-12-29, one bench and one rack, not five benches.** The shop had enough tables. Missing were two things: blank boards anywhere but in the garage, and a place for
finished rockets, which are too tall for the steel shelf.

**2026-12-29, the rack puts things in their place by itself.** Boards lean towards the player, so that their displays can be read. Nobody could lay them down like
that by hand.

**2026-12-29, what makes people build contraptions is the channel.** A neighbour's wish would be one job that is done once. On TinkerTube a machine
that runs by itself earns $3 for being in the picture, marbles that roll $1.50 and a catapult that shoots $2, and more when it is new.

**2026-12-29, more land is a runway.** A launch site for big rockets would have needed a second pad, and the one there is stands in 21 places of the code. A hill
would have needed ground that isn't flat, for walking, driving and the scooter. The gravel track is short for a plane and has bends at both ends, so a real
runway is what was missing.

**2026-12-29, the strip is rented once.** $180, and never a bill again. Rent that comes back each week would only punish whoever does something else for a while.

**2026-12-29, the first touch counts in the landing contest.** Not where the plane comes to rest: that would reward braking with the nose. And gentleness counts,
because a hard landing on the line is no good landing.

**2026-12-29, a tournament is a table of four.** A knockout with eight sends half of those who paid home after one fight, and with eight in a table it would
take an hour. With four everybody gets three fights, and the third is always against the best of the others.

**2026-12-29, the clock of a tournament stands still while the others fight in the ring.** Watching would otherwise cost the time to repair. Nobody has
to watch: F skips to the end, and whoever stands somewhere else finds the result on the board.

**2026-12-29, fights that nobody sees are decided by lot.** Working them out with the real physics would take as long as the fights. The better robot
wins more often, by what the club pays for beating it.

**2026-12-29, a tournament pays no prizes for single fights.** The fee makes it a risk, and first place pays about as much as
three first wins, but every time anew. Second place brings a little more than the fee, the others nothing.

**2026-12-29, a fight in a tournament starts anew after loading.** Somebody could leave a fight that goes badly. But robots keep their damage, and
losing a tournament to a power cut is worse.

**2026-12-29, the sketch that fights alone has one idea: in the middle of the ring everything near is the other robot.** The first one looked for
something that is suddenly nearer than what was there before. That is also what a corner of the ring looks like to a robot that turns, so it fought the walls.
Now it only has to stay in the middle, and backing off does that. It is shorter as well. Measured, it won 6 of 14 fights against Doorstop, the
weakest that somebody drives in its class, 5 of 6 against Dust Bunny, 6 of 6 against Loose Cannon and 3 of 6 against Night Owl.

**2026-12-29, its robot is heavy and simple.** Two steel plates bring it close to the limit of its class. A sketch can't aim well, but it can push, and
grip comes from weight. A weapon would need a sketch that decides when to use it, which is the next step for whoever wants one.

**2026-12-29, nobody with a receiver gets into the class for sketches, but sketches may fight everybody.** Otherwise somebody could steer against
opponents that can't. The other way around it is brave, and allowed.

**2026-12-29, the referee has the switch.** A robot without a transmitter would drive off as soon as its sketch is uploaded, on the bench too. So its battery
is off when it comes out of the box, and in the ring it starts at the bell like everybody else.

**2026-12-29, the spectators are the other drivers.** They have faces and names already, and whoever watches you today may stand across the ring from you
tomorrow. They have no names over their heads and nothing to say: they are there to be heard while you look at your robot.

**2026-12-29, everybody around the ring has a favourite.** When all cheer for the player it sounds like a machine. So some groan at a good blow of yours, and
cheer when you fly into the pit.

**2026-12-30, a mended computer opens in the hands.** F at a computer sits you down at it, so there was no key left to open one again. In the hands F does
nothing else, and boxes open that way already. What is inside stays with the computer (`Laptop.inside`). The ones that were mended before that get
what such a laptop usually has.

**2026-12-30, the catapult has paper cups to shoot at.** A marble weighs 5 g, so what it hits must weigh as little. One pack holds ten and is all there is to
handle: F with it in hand fetches them from wherever they lie and stacks them up, because nobody wants to gather ten cups after each shot.

**2026-12-30, marbles don't stand on each other.** Poured on one spot they sometimes made a perfect tower, which falls asleep and stands for ever. One that comes
out on top of another gets a small push to the side now. Before, about one pour in nine did it, and none of 27 since.

**2026-12-30, the shed has a fan of its own, and it is no extra to buy.** It works as the one in the garage does: it waits for a board with a switch box in the
same room. Shut door and fan together are nearly as cool as an open door, and let 3 dB more out than without it. Both fans are `wall_fan.gd` now.

**2026-12-30, Glass House: an opponent whose sketch really runs on a chip.** It is the same kit as the player's, so only the sketch makes the difference, and that
is an example anybody can read. The game doesn't bring it compiled: a finished ESP32 program contains Espressif's libraries, whose licence asks for more than a
source file next to it. The player's own arduino-cli compiles it when a robot without a receiver is in the ring and somebody opens the club's board. Whoever has such a
robot has compiled a sketch before. It doesn't come to tournaments, where the others would have to wait for its upload.

**2026-12-30, the conveyor belt.** The frame's simulator turns its shaft, as with the marble lift. Marbles feel it there too (a belt without bars). Everything else is a body
of Godot's, so the belt has a second body on top that stands still and whose surface runs. What rides on it doesn't weigh on the motor: a cup of 6 g wouldn't be noticed.
The infrared eye and the ultrasonic sensor now also see marbles and paper cups, which lie on a layer of their own.
