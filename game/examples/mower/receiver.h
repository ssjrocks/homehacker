// Reads all channels of the receiver over one wire. That is called iBUS: a message of 32 bytes comes
// about 140 times a second. It begins with 0x20 0x40, then there are 14 numbers from 1000 to 2000,
// each in two bytes, and at the end a sum to check that everything arrived.
//
//   receiverBegin(pin)   once
//   readReceiver()       often. Then you know stickRight and stickAhead, each from -1 to 1, and
//                        switchLearn and switchGo, which are true or false
//
// When the transmitter is off, the sticks rest, and switchGo stays as it was: the mower goes on alone.

#pragma once
#include <Arduino.h>

float stickRight, stickAhead;
bool switchLearn = false, switchGo = false;

void receiverBegin(int pin) {
  Serial0.begin(115200, SERIAL_8N1, pin, -1);     // the RTK receiver is on Serial1
}

void readReceiver() {
  static uint8_t m[32];
  static int got = 0;
  static unsigned long heard = 0;
  while (Serial0.available()) {
    m[got] = Serial0.read();
    if (m[0] != 0x20) continue;             // not the beginning of a message
    if (++got < 32) continue;
    got = 0;
    uint16_t sum = 0xFFFF;
    for (int i = 0; i < 30; i++) sum -= m[i];
    if (sum != (m[30] | m[31] << 8)) continue;
    auto channel = [](int n) { return ((m[n * 2] | m[n * 2 + 1] << 8) - 1500) / 500.0f; };
    stickRight = channel(1);
    stickAhead = channel(2);
    switchLearn = channel(5) > 0;
    switchGo = channel(6) > 0;
    heard = millis();
  }
  if (millis() - heard > 500) {
    stickRight = stickAhead = 0;
  }
}
