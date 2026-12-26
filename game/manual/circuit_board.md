---
title: A circuit board of your own
chapter: Circuit boards
order: 10
find: pcb design schematic track route order circuits
---
When a circuit works on the protoboard, give it a real board: lighter, tidier, and nothing shakes loose.

![](pcb:Rocket logger)

Open the protoboard and press **Make a circuit board of it**. The [Circuits](app:Circuits) program opens with the design.

- **Schematic** shows what is joined to what. Pins with the same name are connected: point at one to see where it goes
- **Board** is where you lay it out. Drag the parts close together, R turns them. Thin yellow lines are connections that need a track. Pick **Draw tracks**, click a pad, the corners, and the pad at the other end. V goes on at the other side of the board, through a small hole
- Tracks on the same side must not cross. The back is all ground, so GND pins need no tracks. In a hurry, **Route the rest** finds the way for you
- **Fit the board to the parts** makes it small. Small is cheap, and light for a rocket. Nothing over 86 by 54 mm fits in the rocket's nose
- **Order** sends the design away, and the boards arrive as you drew them, with every mistake. The list next to the board says what is wrong: read it first

## Putting it together

Press F at the stack for one board. Click each empty place to put its part in, then sweep the soldering iron over all the pins: a pin without solder has no contact. A missing connection is mended with a wire, and a wrong one is cut with the Delete tool.

## From nothing

Press **New design**, add parts from the list, click one pin and then another to join them. X takes a pin off again. Nobody has tested such a circuit yet, so try new ideas on the protoboard first.
