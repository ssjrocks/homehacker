---
title: Marble runs and catapults
chapter: Vehicles
order: 30
find: marble rail bend loop funnel tray post jar roll run catapult throw rubber band servo latch contraption lift belt gate points sort colour sensor light barrier count conveyor transport
---
Rails, bends and a funnel for glass marbles, and a catapult that throws them. The shelf **Marble runs** of the shop has everything, and you build it like any other [frame](page:frames).

![](shop:funnel)

## A first run

- F at the crate with FRAMES on it, and put a [base board](shop:board_300) down. Everything stands on it
- A **post** goes on the board, and a rail on the post: the block below each end of a rail has holes to the sides and down
- **Every rail starts at one end and is 10 mm lower at the other.** The next one screws on there. Posts have holes every 10 mm, so each rail finds its height
- A **funnel** at the top, a **tray** at the bottom

A run that is narrow and tall falls over. Turn back with U-turns, so that it stays above its board.

## Marbles

- Take the **jar of marbles** in your hand. F lets one roll out where you look, and more while you hold F
- F on a marble that lies around gathers all of them there
- E takes a single one

A run can be carried around with marbles in it. They stay where they are.

## Once round, standing up

The **[loop](shop:loop)** has a steep ramp and stands on its own legs. Marbles come in 21 cm above the ground, from a rail or straight from a funnel, and leave low and fast, beside where they came in. There is room on a base board for a U-turn behind it, and a tray beside the ramp. Now and then one is too fast for the U-turn and flies off.

A marble gets round only when it starts high enough: 2.8 times as high as it is from the ring's middle to the marble. Without spin it would be 2.5 times, but a ball that rolls keeps some of its energy in turning. The ramp has twice that, because a marble loses a good part of it on the way. One that starts half way up the ramp comes back and stays at the bottom of the ring: take it out. And leave gaps, by hand or with a [gate](shop:gate): marbles that touch slow each other down, and get stuck there too.

## A run that a board runs

**Marble sorter**, in the list of ready-made ones in the frame editor, does it all: it lifts marbles, looks at each one, and rolls one colour into a tray. All others go round again. It wants the sketch [marble_sorter](sketch:marble_sorter). Pour some marbles into its funnel and open the serial monitor.

What it is made of also works by itself:

- A **[lift](shop:lift)** carries marbles up by 17 cm on a belt with bars. A [gear motor](part:gearmotor) on its lower axle turns it, on either side. Behind a [DRV8833](part:drv8833) a sketch sets how fast. If it turns the wrong way, swap the motor's wires
- A **[gate](shop:gate)** has two fingers above the rail and wants a servo. At 50 degrees it holds a marble. At 130 it lets it go and holds back the next one. There and back again lets **exactly one** through
- **[Points](shop:points)** send a marble to the left with their servo at 50 degrees, and to the right at 130
- A **[light barrier](part:slot)** goes under the block of a rail. Its OUT is HIGH while a marble is in the beam: good for counting, and for seeing that a line stands still
- A **[colour sensor](part:tcs34725)** goes under a block too, and says how much red, green and blue comes back from the marble in front of it

Both sensors are parts of the board: put them on it, wire them, and then mount them on the frame like a servo.

## The catapult

- Look at its arm and press F: it is pulled back and stays there. F again lets go
- Lay a marble into the cup while it is back
- Click it in the frame editor to choose between 1 and 4 **rubber bands**. More bands store more, and throw further
- F at its floor opens the frame editor
- **[Paper cups](shop:paper_cups)** are something to shoot at: with the pack in hand, F stacks them up where you look, again and again

## A servo that lets go

- Mount a [servo](part:servo) on the same frame, click the catapult, and choose **Servo 1 is its latch**
- Below 60 degrees the servo holds the arm. Above, it lets go
- **Catapult with a servo** is in the list of ready-made ones in the frame editor. It wants the sketch [catapult](sketch:catapult), and has a button

An arm that doesn't stay back means that the servo isn't below 60 degrees: no sketch, no power, or the wrong pin.

## A belt for everything else

A **[conveyor belt](shop:conveyor)** is flat, 8 cm wide and 30 cm long. It takes along whatever stands on it: [paper cups](shop:paper_cups), marbles, a small board. A [gear motor](part:gearmotor) goes under one of its ears, with its shaft on the axle there. The ears at the other end hold a sensor.

**Conveyor belt**, in the list of ready-made ones, has all of it. Its sketch [conveyor](sketch:conveyor) runs the belt until the [infrared eye](part:ireye) at the end sees something, and waits there until you have taken it away.

- The eye looks across the belt and 20 cm further. A wall that close beside the belt stops it for good
- The belt pulls gently. Something that is stuck slides on it
