// ROBOT
// Drives ahead by itself. When something is in its way, it backs off and turns.
//
// Try it: put it down in the garage and step in front of it.

#include <MakerParts.h>
#include "motors.h"

// ---------- SETTINGS ----------
int SPEED    = 180;   // 0 to 255
int TOO_NEAR = 35;    // it turns when something is closer than this, in centimetres

// ---------- WIRING ----------
int LEFT_1   = 4;     // motor driver, IN1
int LEFT_2   = 3;     // motor driver, IN2
int RIGHT_1  = 1;     // motor driver, IN3
int RIGHT_2  = 0;     // motor driver, IN4
int TRIG_PIN = 6;     // distance sensor, TRIG
int ECHO_PIN = 7;     // distance sensor, ECHO

void setup() {
  Serial.begin(115200);
  motorsBegin(LEFT_1, LEFT_2, RIGHT_1, RIGHT_2);
}

void loop() {
  float distance = distanceCm(TRIG_PIN, ECHO_PIN);
  Serial.print("cm:");
  Serial.println(distance);

  if (distance < TOO_NEAR) {
    drive(-SPEED, -SPEED);    // back
    delay(500);
    drive(SPEED, -SPEED);     // turn to the right on the spot
    delay(400);
  } else {
    drive(SPEED, SPEED);      // left wheel, right wheel
  }
  delay(30);
}
