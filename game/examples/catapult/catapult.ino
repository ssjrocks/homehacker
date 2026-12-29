// CATAPULT
// Throws a marble when you press the button.
//
// Try it: look at the catapult and press F to pull it back. The servo holds the arm.
// Lay a marble in its cup, and press the button on the board.

#include "servo.h"

// ---------- SETTINGS ----------
int HOLD       = 20;     // where the servo holds the arm, in degrees
int LET_GO     = 100;    // and where it lets go of it
int COUNT_FROM = 3;      // seconds to get out of the way

// ---------- WIRING ----------
int SERVO_PIN  = 5;
int BUTTON_PIN = 4;      // the other side of the button goes to GND

int shots = 0;

void setup() {
  Serial.begin(115200);
  pinMode(BUTTON_PIN, INPUT_PULLUP);
  servoBegin(SERVO_PIN);
  servoTurn(SERVO_PIN, HOLD);
  delay(500);                                // it takes a moment to get there
}

void loop() {
  if (digitalRead(BUTTON_PIN) == LOW) {      // LOW means that it is pressed
    for (int i = COUNT_FROM; i > 0; i--) {
      Serial.println(i);
      delay(1000);
    }
    servoTurn(SERVO_PIN, LET_GO);
    shots = shots + 1;
    Serial.print("Shot ");
    Serial.println(shots);
    delay(1000);
    servoTurn(SERVO_PIN, HOLD);              // ready for the next one
  }
}
