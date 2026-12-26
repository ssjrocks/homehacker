// Four motors with a speed controller each. They listen to the length of a pulse: 1000 microseconds
// is off, 2000 is everything. Here it comes 250 times a second.
//
//   motorsBegin(pin, pin, pin, pin)   once
//   motor(pin, percent)               0 to 100
//   motorsOff()

#pragma once
#include <Arduino.h>

int motorPins[4];

void pulse(int pin, float us) {
  ledcWrite(pin, us * 16384 / 4000);     // of the 4000 microseconds from pulse to pulse
}

void motor(int pin, float percent) {
  pulse(pin, 1000 + constrain(percent, 12, 100) * 10);   // never quite off in the air
}

void motorsOff() {
  for (int pin : motorPins) pulse(pin, 1000);
}

void motorsBegin(int a, int b, int c, int d) {
  int pins[] = {a, b, c, d};
  for (int i = 0; i < 4; i++) {
    motorPins[i] = pins[i];
    ledcAttach(pins[i], 250, 14);
  }
  motorsOff();
}
