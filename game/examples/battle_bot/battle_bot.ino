// BATTLE BOT
// You drive, and this sketch lifts the fork: as soon as something is close enough in front of the
// distance sensor, up it goes. It is quicker than your finger. Space lifts it too.
//
// The wheels are not in here. The receiver talks to their speed controllers directly.
// Try it: put the robot on the floor and hold your foot in front of it.

#include <MakerParts.h>
#include "fork.h"

// ---------- SETTINGS ----------
int NEAR_ENOUGH = 12;    // the fork goes up when something is closer than this, in centimetres.
                         // Its tips are 13 cm in front of the sensor
int STAY_UP     = 500;   // how long it stays up, in milliseconds
int WAIT_AFTER  = 700;   // and how long it stays down before it may go up again

// ---------- WIRING ----------
int FORK_PIN  = 5;       // the strong servo, SIG
int TRIG_PIN  = 6;       // distance sensor, TRIG
int ECHO_PIN  = 7;       // distance sensor, ECHO
int SPACE_PIN = 4;       // receiver, CH6: that is the Space key

void setup() {
  Serial.begin(115200);
  forkBegin(FORK_PIN);
}

void loop() {
  float distance = distanceCm(TRIG_PIN, ECHO_PIN);
  Serial.print("cm:");
  Serial.println(distance);

  if (distance < NEAR_ENOUGH || keyIsDown(SPACE_PIN)) {
    fork(100);             // all the way up
    delay(STAY_UP);
    fork(0);               // and down to the floor
    delay(WAIT_AFTER);
  }
}
