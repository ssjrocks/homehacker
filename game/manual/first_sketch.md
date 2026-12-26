---
title: The first sketch
chapter: First steps
order: 30
find: program code upload blink compile arduino delay
---
A sketch is a program for a chip. What stands in `setup` happens once, what stands in `loop` again and again.

![](part:esp32c3)

[Lead me through it](start:1)

- Open [Sketchbook](app:Sketchbook) and click [blink](sketch:blink) in the list on the left
- Press **Upload**. The laptop translates the sketch for the chip and sends it through the cable
- Look at your board: the LED blinks

Now make it yours. `delay(500)` waits for 500 thousandths of a second. Write `delay(100)` in both places and press Upload again.

```
digitalWrite(LED, HIGH);   // on
delay(100);                // wait
digitalWrite(LED, LOW);    // off
delay(100);
```

When the laptop doesn't understand something, it names the line. Often a `;` is missing there, or one line above. Ctrl+Z takes back what you typed.
