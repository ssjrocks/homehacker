// SELF-DRIVING CAR
// Drives ahead, and backs out of the way when something comes close.
//
// It is quick: give it room, and try it outside first.

#include <MakerParts.h>
#include "car.h"

// ---------- SETTINGS ----------
int GAS      = 22;    // how fast it goes, 0 to 100
int TOO_NEAR = 90;    // it brakes when something is closer than this, in centimetres

// ---------- WIRING ----------
int GAS_PIN   = 4;    // speed controller, SIG
int STEER_PIN = 3;    // servo, SIG
int TRIG_PIN  = 6;    // distance sensor, TRIG
int ECHO_PIN  = 7;    // distance sensor, ECHO

void setup() {
  Serial.begin(115200);
  carBegin(GAS_PIN, STEER_PIN);
  delay(1000);                // the speed controller wants to see "stop" first
}

void loop() {
  float distance = distanceCm(TRIG_PIN, ECHO_PIN);
  Serial.print("cm:");
  Serial.println(distance);

  if (distance < TOO_NEAR) {
    steer(-100);              // -100 is all the way to the left, 100 to the right
    gas(-GAS);                // back
    delay(1200);
    steer(100);
    gas(GAS);                 // and ahead, the other way round
    delay(600);
  } else {
    steer(0);
    gas(GAS);
  }
  delay(30);
}
