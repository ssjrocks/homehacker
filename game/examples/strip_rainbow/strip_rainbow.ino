// RAINBOW STRIP
// Eight color LEDs. Turn the knob to change the color.
//
// Try it: click the rotary encoder, then use its buttons on the right.

#include <MakerParts.h>

// ---------- SETTINGS ----------
int BRIGHTNESS = 120;   // 0 is off, 255 is as bright as it goes

// ---------- WIRING ----------
int STRIP_PIN = 4;      // strip, DIN pin
int CLK_PIN   = 6;      // knob
int DT_PIN    = 7;

uint32_t leds[8];       // the color of each LED
int start = 0;          // where in the rainbow the first LED is

void setup() {
  knobBegin(CLK_PIN, DT_PIN);
  showRainbow();
}

void loop() {
  int turned = knobTurned(CLK_PIN, DT_PIN);    // 1, -1, or 0 when nobody touches it
  if (turned != 0) {
    start = start + turned * 16;
    showRainbow();
  }
  delay(1);
}

void showRainbow() {
  for (int i = 0; i < 8; i++) {
    leds[i] = rainbow(start + i * 24);
  }
  showStrip(STRIP_PIN, leds, 8);
}

// A color of the rainbow. 0 is red, 85 is green, 170 is blue, and 255 is almost red again.
uint32_t rainbow(int place) {
  place = place & 255;                  // after 255 it starts again at 0
  int up   = (place % 85) * 3 * BRIGHTNESS / 255;
  int down = BRIGHTNESS - up;
  if (place < 85)  return color(down, up, 0);
  if (place < 170) return color(0, down, up);
  return color(up, 0, down);
}
