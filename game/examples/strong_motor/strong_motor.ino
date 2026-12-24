// STRONG MOTOR
// A knob sets how fast a big stepper motor turns, and which way.
// In the middle it stands still.
//
// Try it: switch on the 12 V supply first, then click the knob and turn it.

// ---------- SETTINGS ----------
int FASTEST = 1;      // milliseconds for a step at full speed
int SLOWEST = 25;     // and when the knob is almost in the middle

// ---------- WIRING ----------
int STEP_PIN = 6;     // A4988: each pulse is one step, and 200 steps are one turn
int DIR_PIN  = 7;     // A4988: which way
int KNOB_PIN = 1;     // the middle pin of the knob

void setup() {
  pinMode(STEP_PIN, OUTPUT);
  pinMode(DIR_PIN, OUTPUT);
}

void loop() {
  // The knob gives 0 to 3300 millivolts, so 1650 is the middle.
  int knob = analogReadMilliVolts(KNOB_PIN) - 1650;    // below 0 is left, above 0 is right
  int howFar = constrain(abs(knob), 0, 1000);

  if (howFar < 200) {
    delay(20);                      // near the middle: stand still
    return;
  }

  digitalWrite(DIR_PIN, knob > 0 ? HIGH : LOW);
  digitalWrite(STEP_PIN, HIGH);
  delayMicroseconds(5);
  digitalWrite(STEP_PIN, LOW);
  delay(map(howFar, 200, 1000, SLOWEST, FASTEST));
}
