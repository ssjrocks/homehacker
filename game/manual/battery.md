---
title: Running on a battery
chapter: Electronics
order: 10
find: lipo power 9 volt supply plus minus portable
---
The sketch you uploaded stays on the chip and starts by itself. So a battery is all it takes to carry your board around.

![](board:Blink on a battery)

- Pick a [LiPo cell](part:lipo). Click first where plus goes, the column of the **5V** pin, then where minus goes, the column of **GND**. Both are needed, or no current flows
- Click the battery to switch it on and off
- It charges while the board next to it is on USB

The wrong way round kills the chip. Click a burnt part to fit a new one.

An [ESP32 DevKit](part:esp32) or a [Nano](part:nano) needs more than one cell gives: a [9 V battery](part:batt9v), on **VIN**. [Blink on 9 volts](board:Blink on 9 volts) uses a regulator instead. What that takes away becomes heat; a [buck converter](part:buck) wastes much less.
