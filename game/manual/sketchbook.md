---
title: Sketches and libraries
chapter: Sketches
order: 10
find: program code editor library makerparts example folder serial monitor plotter install
---
[Sketchbook](app:Sketchbook) is where you write, check and upload your programs.

- **Verify** only checks the sketch, **Upload** also sends it to the board in the list
- **Serial monitor** shows what the board prints, and sends it what you type. **Plotter** draws the numbers as a curve
- Sketches are real files in a real folder. **Open folder** shows them, so any editor works

## Libraries

**MakerParts** is always there and has a short function for most parts, like `distanceCm()` or `lcdPrint()`:

```
#include <MakerParts.h>
```

For more, press **Libraries** in Sketchbook and search for a part or a name. Installed libraries bring examples, which open as sketches of your own.

## What the chips call their pins

On an ESP32 the number on the board is the number in the sketch: pin 4 is `4`. On a Nano or Uno, D4 is `4` and A0 is `A0`. The [XIAO](part:xiao_c3) boards use names: `D0`, `D1` and so on.
