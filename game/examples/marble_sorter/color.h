// The TCS34725 colour sensor. You only need these two:
//
//   colorBegin(sda, scl)   once in setup()
//   marbleColor()          "red", "blue", "green" or "yellow", or "none" when there is no marble
//
// The sensor lights up what is in front of it and counts how much red, green and blue comes back.

#pragma once
#include <Arduino.h>
#include <Wire.h>

const int COLOR_SENSOR = 0x29;              // its address

void tellSensor(int what, int value) {
  Wire.beginTransmission(COLOR_SENSOR);
  Wire.write(0x80 | what);
  Wire.write(value);
  Wire.endTransmission();
}

void colorBegin(int sda, int scl) {
  Wire.begin(sda, scl);
  tellSensor(0x01, 0xF6);                   // it collects light for 24 milliseconds each time
  tellSensor(0x0F, 1);                      // and makes the numbers four times as large
  tellSensor(0x00, 1);                      // on
  delay(3);
  tellSensor(0x00, 3);                      // and measuring
}

String marbleColor() {
  delay(50);                                // long enough for a new answer
  Wire.beginTransmission(COLOR_SENSOR);
  Wire.write(0xA0 | 0x14);                  // from here on it has four numbers of two bytes each
  Wire.endTransmission();
  Wire.requestFrom(COLOR_SENSOR, 8);
  float n[4];                               // all light, red, green, blue
  for (int i = 0; i < 4; i++) {
    int low = Wire.read();
    n[i] = low + Wire.read() * 256;
  }
  float sum = n[1] + n[2] + n[3];
  if (n[0] < 900) return "none";            // too dark for a marble
  float red = n[1] / sum, green = n[2] / sum, blue = n[3] / sum;

  if (blue > 0.5) return "blue";
  if (red > 0.5 && green > 0.3) return "yellow";
  if (red > 0.5) return "red";
  if (green > 0.5) return "green";
  return "none";
}
