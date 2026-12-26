// The servo of the fork, and one key of the transmitter. You only need these:
//
//   forkBegin(pin)      once in setup()
//   fork(percent)       0 lies on the floor, 100 is all the way up
//   keyIsDown(pin)      true while the key is held that belongs to this channel of the receiver
//
// Both work with the length of a pulse that comes 50 times a second: 1 millisecond is one end,
// 2 milliseconds are the other.

#pragma once
#include <Arduino.h>

int forkPin;

void fork(int percent) {
  int us = 1000 + constrain(percent, 0, 100) * 10;    // 1000 to 2000 microseconds
  ledcWrite(forkPin, us * 16384L / 20000);            // of the 20000 from pulse to pulse
}

void forkBegin(int pin) {
  forkPin = pin;
  ledcAttach(forkPin, 50, 14);      // 50 pulses a second, their length in 16384 steps
  fork(0);
}

bool keyIsDown(int pin) {
  pinMode(pin, INPUT);
  return pulseIn(pin, HIGH, 30000) > 1600;    // 0 when no pulse comes: the transmitter is off
}
