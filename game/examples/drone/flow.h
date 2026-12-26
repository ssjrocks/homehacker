// The eye that looks down: an ADNS-3080, the sensor of an optical mouse behind a lens. It sees how the
// ground moves by, and from that comes how fast the drone flies. Without it the wind carries it away.
//
//   flowBegin(SCK, MISO, MOSI, CS)   once
//   readFlow()                       once in each round, after readSensors(). Then you know:
//
//     speedRight, speedForward       metres a second over the ground
//     seesGround                     false when it is too high up, too dark, or not there at all

#pragma once
#include <SPI.h>
#include "sensors.h"

const float COUNTS = 650;        // that many steps for each radian the picture moves
const float EYE_HEIGHT = 0.05;   // metres, when the drone stands on the ground

float speedRight, speedForward;
bool seesGround = false;
int eyePin;

// Asks the eye for one of its numbers, or tells it one.
int eye(int what, int value = 0) {
  SPI.beginTransaction(SPISettings(2000000, MSBFIRST, SPI_MODE3));
  digitalWrite(eyePin, LOW);
  SPI.transfer(what);
  delayMicroseconds(50);
  int answer = SPI.transfer(value);
  digitalWrite(eyePin, HIGH);
  SPI.endTransaction();
  return answer;
}

void flowBegin(int sck, int miso, int mosi, int cs) {
  eyePin = cs;
  pinMode(cs, OUTPUT);
  digitalWrite(cs, HIGH);
  SPI.begin(sck, miso, mosi);
  delay(10);
  eye(0x80 | 0x0A, 0x10);        // the finest steps
  if (eye(0x00) != 0x17) Serial.println("The eye that looks down doesn't answer. Check its wires.");
}

void readFlow() {
  // Leaning makes it faster: that is known at once...
  speedRight   += 9.81f * (pushX + leanRight * DEG_TO_RAD) * ROUND;
  speedForward += 9.81f * (pushY - noseUp * DEG_TO_RAD) * ROUND;

  // ...and every fourth round the eye corrects it.
  static int rounds = 0;
  static float turnedRight = 0, turnedNose = 0;
  turnedRight += spinRight * ROUND * DEG_TO_RAD;
  turnedNose  += spinNose * ROUND * DEG_TO_RAD;
  if (++rounds < 4) return;

  seesGround = eye(0x00) == 0x17 && eye(0x05) > 20;
  float x = (int8_t)eye(0x03) / COUNTS + turnedRight;   // the picture also moves when it only turns
  float y = (int8_t)eye(0x04) / COUNTS - turnedNose;
  float far = max(height, 0.0f) + EYE_HEIGHT;
  if (seesGround) {
    speedRight   += (x * far / (rounds * ROUND) - speedRight) * 0.06f;
    speedForward += (y * far / (rounds * ROUND) - speedForward) * 0.06f;
  } else {
    speedRight = speedForward = 0;
  }
  rounds = 0;
  turnedRight = turnedNose = 0;
}
