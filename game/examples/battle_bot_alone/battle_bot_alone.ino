// BATTLE BOT THAT FIGHTS ALONE
// Nobody drives this robot. It turns until the other one comes into view, drives at it, and backs off
// where the floor ends.
//
// Put it into the ring and start a fight at the board. The referee switches it on at the bell.

#include <MakerParts.h>
#include "wheels.h"

// ---------- SETTINGS ----------
int SEARCH = 22;      // how fast it turns while it looks around, 0 to 100
int COME   = 45;      // how fast it drives at the other one. Too fast, and it can't stop at the pit
int PUSH   = 100;     // and how hard it pushes, once it is there
int TOUCH  = 15;      // closer than this, in centimetres, it is there
int JUMP   = 15;      // a wall gets nearer slowly while the robot turns. The other robot is there all
                      // at once: that many centimetres nearer than what was there before
int PATIENCE = 2500;  // how long it goes on before it looks around again, in milliseconds

// ---------- WIRING ----------
int LEFT_PIN  = 4;    // speed controller of the left wheel, SIG
int RIGHT_PIN = 3;    // speed controller of the right wheel, SIG
int TRIG_PIN  = 6;    // distance sensor, TRIG
int ECHO_PIN  = 7;    // distance sensor, ECHO
int LEFT_EYE  = 1;    // infrared eye on the left, OUT: HIGH where it sees no floor
int RIGHT_EYE = 0;    // infrared eye on the right, OUT

float before = 400;   // how far away things were the last time, in centimetres

void setup() {
  Serial.begin(115200);
  wheelsBegin(LEFT_PIN, RIGHT_PIN);
  pinMode(LEFT_EYE, INPUT_PULLDOWN);     // PULLDOWN: LOW, should its wire get torn off
  pinMode(RIGHT_EYE, INPUT_PULLDOWN);
}

void loop() {
  float distance = look();
  bool appeared = distance < before - JUMP;
  before = distance;

  if (floorEnds()) {
    backOff();
  } else if (appeared) {
    attack();
  } else if (distance < TOUCH) {         // a wall, or the other one doesn't give way
    backOff();
  } else {
    drive(SEARCH, -SEARCH);              // turn to the right on the spot
  }
}

float look() {
  float cm = distanceCm(TRIG_PIN, ECHO_PIN);
  if (isnan(cm)) {
    cm = before;                         // no echo came back, so nothing new
  }
  Serial.print("cm:");
  Serial.println(cm);
  return cm;
}

bool floorEnds() {
  return digitalRead(LEFT_EYE) == HIGH || digitalRead(RIGHT_EYE) == HIGH;
}

// Drives on for as long as the other robot is in front.
void attack() {
  unsigned long start = millis();
  while (millis() - start < PATIENCE && !floorEnds()) {
    float distance = look();
    if (distance > before + JUMP) {      // it got away
      return;
    }
    before = distance;
    if (distance < TOUCH) {
      drive(PUSH, PUSH);
    } else {
      drive(COME, COME);
    }
  }
}

// Back, and then away from the side on which the floor is missing.
void backOff() {
  bool left = digitalRead(LEFT_EYE) == HIGH;
  drive(-80, -80);
  delay(200);
  if (left) {
    drive(60, -60);
  } else {
    drive(-60, 60);
  }
  delay(250);
}
