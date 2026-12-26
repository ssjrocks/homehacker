---
title: When nothing happens
chapter: First steps
order: 70
find: help problem broken doesn't work burnt smoke dark dead error reset
---
Something does nothing? **Click it.** The panel on the right says what is missing.

## The LED stays dark

- Is the chip powered? A cable to the laptop, or a [battery](page:battery)
- Is the LED the right way round? The long leg goes to the pin, the short one to GND
- Do two legs of a part sit in the same column? Then the current goes past it
- Does the sketch use the pin that you wired up?

## The sketch doesn't go up

- "It didn't compile": look at the line it names, and at the one above
- "not connected": plug the board in with **5 Cables**, and pick it in the list next to Upload
- A [bare chip](page:bare_chips) needs its BOOT button

## A part has let its smoke out

Too much voltage, or plus and minus mixed up. Click it to fit a new one. While you try things out, a [bench power supply](part:psu) set to 20 mA keeps everything alive.

## The rocket tumbles

Its stability is below 1. Put clay in the nose, or take larger fins.
