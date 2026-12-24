// RUNNING LIGHTS
// Eight LEDs, but only three pins: a 74HC595 shift register remembers which ones are on.
//
// Try it: make a pattern of your own in showLights, with a 1 for each LED that is on.

// ---------- SETTINGS ----------
int SPEED = 80;       // milliseconds for each step

// ---------- WIRING ----------
int SER_PIN   = 4;    // the bits go in here, one after the other
int SRCLK_PIN = 3;    // a pulse here takes in one bit
int RCLK_PIN  = 2;    // a pulse here shows all eight at once

void setup() {
  pinMode(SER_PIN, OUTPUT);
  pinMode(SRCLK_PIN, OUTPUT);
  pinMode(RCLK_PIN, OUTPUT);
}

void loop() {
  // One light runs from the first LED to the last...
  for (int led = 0; led < 8; led++) {
    showLights(1 << led);        // a 1, moved up to the place of this LED
    delay(SPEED);
  }
  // ...and back.
  for (int led = 6; led > 0; led--) {
    showLights(1 << led);
    delay(SPEED);
  }
  // Then every other one, three times.
  for (int i = 0; i < 3; i++) {
    showLights(0b01010101);
    delay(SPEED * 2);
    showLights(0b10101010);
    delay(SPEED * 2);
  }
}

void showLights(int lights) {
  digitalWrite(RCLK_PIN, LOW);
  shiftOut(SER_PIN, SRCLK_PIN, MSBFIRST, lights);
  digitalWrite(RCLK_PIN, HIGH);
}
