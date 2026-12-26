---
title: Drones
chapter: Vehicles
order: 15
find: drone quadcopter fly hover flight controller propeller brushless multicopter wind altitude
---
A drone has no wings: four propellers hold it up, and a sketch keeps it level, 250 times a second. That sketch is yours to change.

![](shop:kit_drone)

## The first flight

- Press F on the box to unpack it, and put the drone down flat, close to the laptop: a USB cable reaches 1.8 m
- Plug the cable in, upload the sketch [drone](sketch:drone), and leave it alone for a few seconds. It finds out what "not turning" looks like
- Pull the cable, carry the drone outside and put it down with E
- Take the transmitter and press F. **Space** starts the motors, W lets it rise
- The arrows fly it ahead, back and to the sides, A and D turn it, S brings it down. Space again stops the motors
- C looks from behind the drone. When you switch the transmitter off, it comes down by itself

Let go of the keys and it stays where it is, even in the wind.

## Why it doesn't fall over

| Motion sensor | which way is down, and how fast it turns |
| Barometer | how high it is |
| Flow sensor | how the ground moves by under it |

From these the sketch works out how hard each motor has to push. When it leans to the left without being told to, the two motors on the left push harder.

Two propellers turn left and two turn right. If all turned the same way, the drone would turn the other way.

## Build your own

- Put four 200 mm tubes on a **drone plate**. The holes in its corners stand at 45 degrees, so they go out like an X
- A board on top, and on it an ESP32-C3, an [MPU-6050](part:mpu6050), a [BMP280](part:bmp280), a [receiver](part:rc_ibus) and a [flow sensor](part:flow)
- On each tube a [motor](part:motor2212) and its [speed controller](part:esc), and a [battery](part:lipo3s) under the plate
- Front left and back right: propellers that turn right, and **Swap two wires** for their motors. The other two turn left
- The front of the board is the side with the higher letters: the a row. The motors' pins are at the top of the sketch

**Build one...** in the frame editor puts all of that together from your drawers.

## When it doesn't fly well

| It tips over at the start | a motor is in the wrong place, or turns the wrong way |
| It trembles | make LEAN_FIX and SPIN_FIX smaller |
| It sways slowly | make them larger |
| It drifts away | the flow sensor isn't wired, or you are over 30 m up |

A propeller that touches something at full speed comes off. **Repair it** in the frame editor puts it back.
