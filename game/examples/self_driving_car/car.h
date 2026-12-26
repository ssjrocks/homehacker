// A steering servo and a speed controller. You only need these:
//
//   carBegin(gasPin, steerPin)    once in setup()
//   gas(percent)                  -100 full back, 0 stop, 100 full ahead
//   steer(percent)                -100 left, 0 straight on, 100 right
//
// Both listen to the length of a pulse that comes 50 times a second: 1.5 milliseconds is the
// middle, 1 and 2 milliseconds are the ends.

#pragma once
#include <Arduino.h>

int gasPin, steerPin;

void sendPulse(int pin, int percent) {
  int us = 1500 + constrain(percent, -100, 100) * 5;    // 1000 to 2000 microseconds
  ledcWrite(pin, us * 16384L / 20000);                  // of the 20000 from pulse to pulse
}

void gas(int percent)   { sendPulse(gasPin, percent); }
void steer(int percent) { sendPulse(steerPin, percent); }

void carBegin(int gasTo, int steerTo) {
  gasPin = gasTo;
  steerPin = steerTo;
  ledcAttach(gasPin, 50, 14);      // 50 pulses a second, their length in 16384 steps
  ledcAttach(steerPin, 50, 14);
  gas(0);
  steer(0);
}
