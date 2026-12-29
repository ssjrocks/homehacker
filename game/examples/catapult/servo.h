// Turns servos. You only need these two:
//
//   servoBegin(pin)            once in setup(), for each servo
//   servoTurn(pin, degrees)    0 to 180
//
// A servo reads its angle from the length of a pulse that comes 50 times a second:
// about half a millisecond is 0 degrees, and 2.4 milliseconds are 180.

#pragma once
#include <Arduino.h>

void servoBegin(int pin) {
  ledcAttach(pin, 50, 14);                  // 50 pulses a second, their length in 16384 steps
}

void servoTurn(int pin, int degrees) {
  int us = map(degrees, 0, 180, 544, 2400);
  ledcWrite(pin, us * 16384L / 20000);      // of the 20000 microseconds from pulse to pulse
}
