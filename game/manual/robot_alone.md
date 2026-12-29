---
title: A robot that fights alone
chapter: Vehicles
order: 13
find: glass house club battle bot alone autonomous sketch only own no transmitter receiver infrared eye edge pit floor distance sensor search push robot fight sumo
---
Nobody drives this one. It looks for the other robot, pushes it, and stays out of the pit, all by itself. Everything it does is in a sketch of about sixty lines.

![](shop:kit_bot_alone)

## Get it ready

- Unpack the **battle bot on its own** from the shelf Battle bots, and put it down with E
- Plug in a USB cable, open [battle_bot_alone](sketch:battle_bot_alone), upload it, and pull the cable
- Put it into the ring. F at the board, and choose somebody below **Sketches only**
- At the bell the referee switches its battery on, and off again when it is over. Until then it lies still

You can also try it on the floor: click its battery on the bench to switch it on. It drives off at once.

## What it can see

| [Distance sensor](part:hcsr04) | how far it is to whatever is in front, in centimetres |
| Two [infrared eyes](part:ireye) | whether there is still floor to the left and right of the wedge, a hand ahead |

It doesn't know where it is, and the distance sensor can't tell a robot from a wall. But in the middle of the ring all walls are more than half a metre away. So what is nearer than that has to be the other robot.

## What the sketch does

Again and again it asks four questions, and the first yes counts:

- **Does the floor end?** Back off
- **Is something closer than TOUCH?** Push, but not for longer than PATIENCE. Whatever hasn't moved by then is a wall. Back off
- **Is something closer than NEAR?** Drive at it
- **Nothing?** Turn on the spot and look around

Backing off takes it half a metre away from the wall or the pit, and so back to the middle. That is the whole trick.

## Make it better

It beats beginners about every other time, and that leaves room for you. Change one thing, and then watch several fights: one alone says little.

- **COME** faster, and it hits harder. But it needs a longer way to stop. When does it start falling into the pit?
- **SEARCH** faster, and it finds the other one sooner. Too fast, and it looks past it
- **NEAR** larger, and it sees further. Then it also takes the wall for a robot more often
- It always turns to the right. Could it turn to the side on which it saw the other one last?
- When it backs off, it doesn't look behind it. A third eye would

The numbers it measures are in the plotter of the Sketch program while the cable is plugged in. Hold the robot in your hand and turn around with it.

## Sketches only

Here fight robots of up to 1361 g with a chip and without a receiver. Three of the others have no driver either, and they make mistakes: some fall into the pit without your help. On [tournament day](page:battle_bots) there is a cup for this class too.

**Glass House** belongs to the club. It is the same kit as yours, with a chip on which a sketch really runs, and that sketch is no secret: [glass_house](sketch:glass_house). At the top it says where it is weak. The first time you stand at the board with a robot that fights alone, your laptop compiles it, which takes a while. For tournaments it stays at home.

You may also send it against robots that somebody drives, in the class it weighs in at. The other way around it doesn't work: nobody with a transmitter gets into this class.
