---
title: The first LED
chapter: First steps
order: 20
find: light lamp circuit current blink
---
An LED is a small light. It needs three things: something that pushes current through it, something that holds the current back, and a way home.

![](board:Blink)

[Lead me through it](start:0)

- Look at the board on the workbench and press F
- Place an [ESP32-C3 SuperMini](part:esp32c3) at the left end, across the middle. It is a tiny computer that can switch its pins on and off
- Put a [resistor](part:resistor) of 220 ohm from pin 4 to an empty column. Without it too much current flows, and the LED burns out
- Put an [LED](part:led) where the resistor ends: **the long leg there**, the short one in the next column. Current only goes in at the long leg
- Lead a wire from the short leg back to **GND**. Now the circle is closed
- Pick **5 Cables** and click the chip board: that plugs it into the laptop, and gives it power

It stays dark. The chip has no program yet: that is [the first sketch](page:first_sketch).

In a hurry? **Ready-made boards** at the bottom left lays out [Blink](board:Blink) for you.
