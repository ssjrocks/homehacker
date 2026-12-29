// Two speed controllers for robots, one for each side. You only need these:
//
//   wheelsBegin(left, right)    once in setup(), with the pins at SIG
//   drive(left, right)          the speed of each side: -100 full back, 0 stop, 100 full ahead
//
// A speed controller works with the length of a pulse that comes 50 times a second: 1.5 milliseconds
// is stop, 2 milliseconds are full ahead, and 1 millisecond is full back.

#pragma once
#include <Arduino.h>

int leftWheel, rightWheel;

void turnWheel(int pin, int percent) {
  int us = 1500 + constrain(percent, -100, 100) * 5;    // 1000 to 2000 microseconds
  ledcWrite(pin, us * 16384L / 20000);                  // of the 20000 from pulse to pulse
}

void drive(int left, int right) {
  turnWheel(leftWheel, left);
  turnWheel(rightWheel, right);
}

void wheelsBegin(int left, int right) {
  leftWheel = left;
  rightWheel = right;
  ledcAttach(leftWheel, 50, 14);      // 50 pulses a second, their length in 16384 steps
  ledcAttach(rightWheel, 50, 14);
  drive(0, 0);
}
