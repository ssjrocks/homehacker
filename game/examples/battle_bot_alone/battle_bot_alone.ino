// BATTLE BOT THAT FIGHTS ALONE
// Nobody drives this robot. It turns on the spot until something is near, drives at it and pushes, and
// backs off where the floor ends.
//
// Put it into the ring and start a fight at the board. The referee switches it on at the bell.

#include <MakerParts.h>
#include "wheels.h"

// ---------- SETTINGS ----------
int SEARCH = 25;      // how fast it turns while it looks around, 0 to 100
int COME   = 40;      // how fast it drives at the other one. Too fast, and it can't stop at the pit
int PUSH   = 100;     // how hard it pushes
int NEAR   = 50;      // whatever is closer than this, in centimetres, is the other robot: in the middle
                      // of the ring the walls are further away
int TOUCH  = 15;      // closer than this, it pushes
int PATIENCE = 1000;  // how long it pushes, in milliseconds. After that it was a wall
int BACK   = 500;     // how long it backs off, in milliseconds. That brings it back to the middle

// ---------- WIRING ----------
int LEFT_PIN  = 4;    // speed controller of the left wheel, SIG
int RIGHT_PIN = 3;    // speed controller of the right wheel, SIG
int TRIG_PIN  = 6;    // distance sensor, TRIG
int ECHO_PIN  = 7;    // distance sensor, ECHO
int LEFT_EYE  = 1;    // infrared eye on the left, OUT: HIGH where it sees no floor
int RIGHT_EYE = 0;    // infrared eye on the right, OUT

void setup() {
  Serial.begin(115200);
  wheelsBegin(LEFT_PIN, RIGHT_PIN);
  pinMode(LEFT_EYE, INPUT_PULLDOWN);     // PULLDOWN: LOW, should its wire get torn off
  pinMode(RIGHT_EYE, INPUT_PULLDOWN);
}

void loop() {
  float distance = distanceCm(TRIG_PIN, ECHO_PIN);
  Serial.print("cm:");
  Serial.println(distance);

  if (floorEnds()) {
    backOff();
  } else if (distance < TOUCH) {
    push();
  } else if (distance < NEAR) {
    drive(COME, COME);
  } else {
    drive(SEARCH, -SEARCH);              // turn to the right on the spot
  }
}

bool floorEnds() {
  return digitalRead(LEFT_EYE) == HIGH || digitalRead(RIGHT_EYE) == HIGH;
}

// Pushes until the other robot is gone, the floor ends, or its patience does.
void push() {
  unsigned long start = millis();
  drive(PUSH, PUSH);
  while (millis() - start < PATIENCE && !floorEnds()) {
    if (distanceCm(TRIG_PIN, ECHO_PIN) > NEAR) {
      return;
    }
  }
  backOff();
}

void backOff() {
  drive(-60, -60);
  delay(BACK);
}
