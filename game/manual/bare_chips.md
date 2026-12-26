---
title: Without a board: bare chips
chapter: Electronics
order: 30
find: atmega crystal capacitor reset boot serial adapter module antenna
---
An Arduino or an ESP32 board is a chip with the few parts it can't do without. Put those on your own board and you need nobody else's.

![](board:Bare chip)

Try it first: pick [Bare chip](board:Bare chip) from the ready-made boards, plug the cable into the [USB serial adapter](part:serial), and upload [blink](sketch:blink).

## What each part is for

- **A capacitor** at the supply pin, close to it: 100 nF for the [ATmega](part:atmega), 10 uF for an ESP32. The chip draws its current in gulps, and without one it restarts now and then
- **10 k from RESET to plus** keeps the chip awake. On an ESP32 the pin is called EN, and 1 uF from there to GND holds it back until the supply is steady
- **A crystal** is the clock of an ATmega, with 22 pF from each leg to GND. An ESP32 module has its own inside
- **The serial adapter** brings the sketch. Its TXD goes to the chip's RXD and the other way round: one talks, the other listens. DTR through 100 nF to RESET restarts an ATmega at the right moment

## The BOOT button

An ESP32 takes a sketch when IO0 is on GND while it starts. At the bench, click that button and switch on **Keep it pressed**, press the one at EN, let go of the first, upload, and press the one at EN again.

An ESP32-C3 has USB inside: with a USB socket on IO18 and IO19 it needs no adapter and no buttons.

## On a circuit board

There are also the [ESP32 module](part:wroom32), the [ESP32-C3 module](part:c3wroom) and a flat ATmega. Add one in the [Circuits](app:Circuits) program, click it, and **Add what it needs** puts all of this around it. Leave a module's antenna sticking out over the edge: copper under it swallows the radio waves.
