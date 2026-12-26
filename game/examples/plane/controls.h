// Three servos and the speed controller of the motor. You only need these:
//
//   controlsBegin(motorPin, rollPin, nosePin, rudderPin)   once
//   motor(percent)     0 to 100
//   roll(percent)      -100 leans it to the left, 100 to the right: the flaps on the wing
//   nose(percent)      -100 pushes the nose down, 100 pulls it up: the flap on the tail
//   rudder(percent)    -100 left, 100 right: the fin, and the front wheel on the ground
//
// All four listen to the length of a pulse that comes 50 times a second, from 1 to 2 milliseconds.

#pragma once
#include <Arduino.h>

int motorPin, rollPin, nosePin, rudderPin;

void sendPulse(int pin, float percent) {
  float us = 1500 + constrain(percent, -100, 100) * 5;
  ledcWrite(pin, us * 16384 / 20000);     // of the 20000 microseconds from pulse to pulse
}

void motor(float percent)  { sendPulse(motorPin, percent * 2 - 100); }
void roll(float percent)   { sendPulse(rollPin, percent); }
void nose(float percent)   { sendPulse(nosePin, -percent); }
void rudder(float percent) { sendPulse(rudderPin, percent); }

void controlsBegin(int m, int r, int n, int f) {
  motorPin = m; rollPin = r; nosePin = n; rudderPin = f;
  for (int pin : {m, r, n, f}) ledcAttach(pin, 50, 14);
  motor(0); roll(0); nose(0); rudder(0);
}
