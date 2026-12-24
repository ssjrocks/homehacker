// SECOND HAND
// Turns a small stepper motor like the second hand of a clock: one turn a minute.
//
// Try it: change SECONDS_PER_TURN to 10 for a clock in a hurry.

#include <MakerParts.h>

// ---------- SETTINGS ----------
int SECONDS_PER_TURN = 60;

// ---------- WIRING ----------
int MOTOR_PINS[4] = {5, 6, 7, 10};    // IN1, IN2, IN3, IN4

long stepsDone = 0;

void setup() {
  Serial.begin(115200);
}

void loop() {
  // Where should the hand be now? One turn is 2048 steps.
  long seconds = millis() / 1000;
  long stepsWanted = seconds * 2048 / SECONDS_PER_TURN;

  // Go there. It remembers what it did, so small errors never add up.
  turnStepper(MOTOR_PINS, stepsWanted - stepsDone);
  stepsDone = stepsWanted;

  Serial.println("second:" + String(seconds % 60));
  delay(1000 - millis() % 1000);        // until the next full second
}
