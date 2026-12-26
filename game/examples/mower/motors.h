// Two motors on a DRV8833 driver. You only need these:
//
//   motorsBegin(left1, left2, right1, right2)    once in setup(), with the pins at IN1 to IN4
//   drive(left, right)                           the speed of each wheel: -255 full back, 0 stop, 255 full ahead

#pragma once
#include <Arduino.h>

const int WEAKEST = 60;                       // with less power than this a wheel doesn't turn on grass

int motorPins[4];

// One pin gets the power and the other stays LOW. Swapping them turns the motor round.
void turnMotor(int pin1, int pin2, int speed) {
  int power = map(min(abs(speed), 255), 0, 255, WEAKEST, 255);
  if (abs(speed) < 5) power = 0;
  analogWrite(pin1, speed > 0 ? power : 0);
  analogWrite(pin2, speed < 0 ? power : 0);
}

void drive(int left, int right) {
  turnMotor(motorPins[0], motorPins[1], left);
  turnMotor(motorPins[2], motorPins[3], right);
}

void motorsBegin(int left1, int left2, int right1, int right2) {
  int pins[] = {left1, left2, right1, right2};
  for (int i = 0; i < 4; i++) {
    motorPins[i] = pins[i];
    pinMode(pins[i], OUTPUT);
  }
  drive(0, 0);
}
