---
title: The first sensor
chapter: First steps
order: 40
find: light dark night ldr analog measure
---
A sensor turns something in the world into a voltage, and the chip can measure that.

![](board:Night light)

[Lead me through it](start:2)

- A [light resistor](part:ldr) lets more current through when it is bright. The [Parts Bin](app:Browser) sells three for less than a dollar
- Put it between **3V3** and pin **1**
- Put a resistor of **10 k** from pin 1 to **GND**. Together they divide the 3.3 volts: high when it is bright, low when it is dark
- Upload [night_light](sketch:night_light). It switches the LED on when pin 1 measures less than `DARK`
- At the bench, pick **1 Select** and hold the mouse on the light resistor, as if your hand covered it

Many other sensors work the same way at the bench: hold the mouse on them to warm them, wave at them or breathe on them.
