---
title: The robot mower
chapter: Vehicles
order: 15
find: mow lawn grass gps rtk satellite navigation autonomous robot mower deck blade base station lane garden
---
It mows a lawn by itself, lane by lane, and leaves the flower beds alone. You show it once where the lawn ends.

![](shop:kit_mower)

## Get it ready

- Press F on the box. The mower is in your hand, and the transmitter and the **base station** stand next to you
- Put the mower down, plug in a USB cable, open [mower](sketch:mower), upload it, and pull the cable
- Put the base station on the ground **next to** the lawn with E, and switch it on with F. After 12 seconds its lamp is green
- Put the mower on the lawn. A long beep means: it knows its place to a centimetre

## Show it the lawn

- Take the transmitter and switch it on with F. W, S, A and D drive
- Drive to the edge of the lawn, press Space, drive once around, and press Space again. Two beeps: it has learned it
- Do the same around every flower bed. Keep its bumper off the flowers
- Press G, and it mows. F switches the transmitter off, and it goes on alone

Five short beeps mean that this was no way around anything. The lawn has to come first, and the beds after it. It still knows them tomorrow. To teach it another lawn, just drive around that one.

## Two kinds of satellite receiver

| [NEO-6M](part:gps) | wanders by a metre or two. Good enough to find a rocket, but not to miss a rose |
| [RTK receiver](part:rtk) | right to a centimetre, while a base station is switched on within 500 m |

The base station stands still, so it can tell how wrong the satellites are at the moment, and says so by radio. **Leave it where it is.** When you move it, it measures its own place anew and is off by up to a metre from before, and so is every edge that you taught the mower. Then show it the lawn again.

## When it stops

- Its **bumper** touches something, or you lift it: the blades stop at once. It backs off and goes around that place
- The base station is off, or the sky is hidden: it stands still and waits until it knows its place again
- The blades are too slow for the grass: it drives over it, but the grass stays. Make SPEED in the sketch smaller
- The battery is empty. One charge is enough for a lawn or two

The game doesn't help it: what the sketch says is what happens. If a bed was never shown to it, the roses are gone, and Greta has seen it. See [Neighbours](page:neighbours).

## Build your own

**Robot mower** is also in the list of ready-made vehicles in the frame editor, see [Frames](page:frames). For one of your own you need a [mowing deck](part:deck), two driven wheels, a chip, a [compass](part:compass) and an [RTK receiver](part:rtk). Give it one caster, not two: when both stand on a bump, the wheels hang in the air.
