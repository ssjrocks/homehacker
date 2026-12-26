// The two sensors of a plane, and what it makes of them.
//
//   sensorsBegin(SDA, SCL)   once. Hold still for two seconds, it finds out what "at rest" looks like
//   waitForNextRound()       makes every round of loop() equally long
//   readSensors()            once in each round. Then you know:
//
//     leanRight, noseUp                angles in degrees
//     spinRight, spinNose, spinLeft    how fast they change, in degrees a second
//     height, climb                    metres above the ground, and metres a second
//
//   thisIsTheGround()        while it stands somewhere: the height counts from here
//
// A gyroscope is quick, but its angle drifts away over minutes. An accelerometer knows where down is,
// but every shake upsets it. So it follows the gyroscope and lets the other one correct it slowly. The
// height works the same way: the accelerometer is quick, the barometer is right in the long run.
//
// In a turn the accelerometer is fooled: the plane is pushed towards the middle of its circle, and that
// feels as if it flew level. Speed times turning says how hard that push is, so it can be taken off. What
// is left should be its weight, exactly 1 g. If it isn't, the plane is speeding up or has hit something,
// and the gyroscope has to do alone for a moment.

#pragma once
#include <Wire.h>

const float ROUND = 0.004;   // seconds
const float AIRSPEED = 11;   // how fast it usually flies, in metres a second

float leanRight, noseUp, spinRight, spinNose, spinLeft, height, climb;

const int BMP = 0x76, MPU = 0x68;   // their addresses on the two wires
float restX, restY, restZ, restPressure, nowPressure;

void put(int chip, int reg, int value) {
  Wire.beginTransmission(chip);
  Wire.write(reg);
  Wire.write(value);
  Wire.endTransmission();
}

bool get(int chip, int reg, uint8_t* to, int bytes) {
  Wire.beginTransmission(chip);
  Wire.write(reg);
  if (Wire.endTransmission(false) != 0 || Wire.requestFrom(chip, bytes) != bytes) return false;
  for (int i = 0; i < bytes; i++) to[i] = Wire.read();
  return true;
}

// ---------- BMP280: air pressure, worked out as its datasheet says ----------

uint16_t T1, P1;
int16_t T2, T3, P2, P3, P4, P5, P6, P7, P8, P9;

void startBarometer() {
  uint8_t c[24];
  get(BMP, 0x88, c, 24);
  auto u = [&](int i) { return (uint16_t)(c[i] | c[i + 1] << 8); };
  T1 = u(0); T2 = u(2); T3 = u(4);
  P1 = u(6); P2 = u(8); P3 = u(10); P4 = u(12); P5 = u(14); P6 = u(16); P7 = u(18); P8 = u(20); P9 = u(22);
  put(BMP, 0xF5, 0x04);  // light filtering, shortest pause
  put(BMP, 0xF4, 0x2F);  // temperature x1, pressure x4, keep measuring
}

float pressure() {
  uint8_t d[6];
  if (!get(BMP, 0xF7, d, 6)) return nowPressure;
  float rawP = (d[0] << 12) | (d[1] << 4) | (d[2] >> 4);
  float rawT = (d[3] << 12) | (d[4] << 4) | (d[5] >> 4);
  float a = (rawT / 16384 - T1 / 1024.0f) * T2;
  float b = rawT / 131072 - T1 / 8192.0f;
  double fine = a + b * b * T3;
  double v1 = fine / 2 - 64000;
  double v2 = v1 * v1 * P6 / 32768 + v1 * P5 * 2;
  v2 = v2 / 4 + P4 * 65536.0;
  v1 = (P3 * v1 * v1 / 524288 + P2 * v1) / 524288;
  v1 = (1 + v1 / 32768) * P1;
  if (v1 == 0) return nowPressure;
  double p = (1048576 - rawP - v2 / 4096) * 6250 / v1;
  return p + (P9 * p * p / 2147483648.0 + p * P8 / 32768 + P7) / 16;
}

// ---------- MPU-6050: turning and pushing ----------

float pushX, pushY, pushZ, turnX, turnY, turnZ;   // in g and in degrees a second

void readMotion() {
  uint8_t d[14];
  if (!get(MPU, 0x3B, d, 14)) return;
  auto number = [&](int i) { return (int16_t)(d[i] << 8 | d[i + 1]); };
  pushX = number(0) / 4096.0f;
  pushY = number(2) / 4096.0f;
  pushZ = number(4) / 4096.0f;
  turnX = number(8) / 65.5f - restX;
  turnY = number(10) / 65.5f - restY;
  turnZ = number(12) / 65.5f - restZ;
}

void sensorsBegin(int sda, int scl) {
  Wire.begin(sda, scl);
  Wire.setClock(400000);
  put(MPU, 0x6B, 0x00);   // it starts asleep
  put(MPU, 0x1A, 0x02);   // smooth away what is faster than 94 Hz
  put(MPU, 0x1B, 0x08);   // up to 500 degrees a second
  put(MPU, 0x1C, 0x10);   // up to 8 g
  startBarometer();
  delay(500);
  float x = 0, y = 0, z = 0, p = 0;
  for (int i = 0; i < 300; i++) {
    readMotion();
    x += turnX / 300; y += turnY / 300; z += turnZ / 300;
    p += pressure() / 300;
    delay(5);
  }
  restX = x; restY = y; restZ = z; restPressure = nowPressure = p;
}

void thisIsTheGround() {
  restPressure += (nowPressure - restPressure) * 0.01f;
  height = climb = 0;
}

void waitForNextRound() {
  static unsigned long next = micros();
  next += ROUND * 1000000;
  if ((long)(micros() - next) > 20000) next = micros();   // far too late: start counting again
  while ((long)(next - micros()) > 1500) delay(1);         // rest
  while ((long)(next - micros()) > 0) {}                   // and be there on the dot
}

void readSensors() {
  readMotion();
  spinNose = turnX; spinRight = turnY; spinLeft = turnZ;

  // When it leans, pulling the nose also turns it, and turning also moves the nose.
  float lean = leanRight * DEG_TO_RAD;
  leanRight += spinRight * ROUND;
  noseUp    += (spinNose * cosf(lean) + spinLeft * sinf(lean)) * ROUND;
  float x = -pushX - AIRSPEED * spinLeft * DEG_TO_RAD / 9.81f;
  float z =  pushZ - AIRSPEED * spinNose * DEG_TO_RAD / 9.81f;
  if (fabsf(sqrtf(x * x + pushY * pushY + z * z) - 1) < 0.05f) {
    leanRight += (atan2f(x, z) * RAD_TO_DEG - leanRight) * 0.001f;
    noseUp    += (atan2f(pushY, hypotf(x, z)) * RAD_TO_DEG - noseUp) * 0.001f;
  }

  // What pushes it up, without its weight.
  float r = leanRight * DEG_TO_RAD, n = noseUp * DEG_TO_RAD;
  float up = (-pushX * sinf(r) + pushY * sinf(n) + pushZ * cosf(r) * cosf(n) - 1) * 9.81f;
  climb  += up * ROUND;
  height += climb * ROUND;
  static int round = 0;
  static float off = 0;
  if (++round % 8 == 0) {
    nowPressure = pressure();
    off = (1 - powf(nowPressure / restPressure, 0.1903f)) * 44330 - height;
  }
  height += off * 1.6f * ROUND;
  climb  += off * 0.8f * ROUND;
}
