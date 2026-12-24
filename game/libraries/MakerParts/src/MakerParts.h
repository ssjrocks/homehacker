// Short functions for the parts you can buy in the shop.
//
// Parts with SDA and SCL pins share two wires. Start those once, in setup():
//   Wire.begin();            on a Nano or Uno: SDA is A4, SCL is A5
//   Wire.begin(SDA, SCL);    on an ESP32: any two pins you like
//
// A sensor that doesn't answer gives NAN ("not a number"). Check it with isnan(value).

#pragma once
#include <Arduino.h>
#include <Wire.h>

// HC-SR04 distance sensor. Gives centimetres.
float distanceCm(int trigPin, int echoPin);

// DHT22 temperature and humidity. Ask it once every 2 seconds at most.
// Fills in both numbers. Gives false when the sensor didn't answer.
bool readDHT22(int pin, float &temperature, float &humidity);

// SHT31 temperature and humidity, more exact than a DHT22.
bool readSHT31(float &temperature, float &humidity);

// BH1750 light sensor. Gives lux: 0 is dark, 500 a bright room, 50000 sunshine.
float lightLux();

// Compass (HMC5883L). Gives 0 for north, 90 for east. Hold the board level.
float compassDegrees();

// MLX90614 thermometer. Gives the temperature of what it points at, without touching it.
float objectTemperature();

// DS3231 clock. It keeps going when the power is off.
struct ClockTime {
  int year, month, day, hour, minute, second;
};
ClockTime readClock();
void setClock(const ClockTime &t);

// ADS1115: four extra analog inputs, 0 to 3. Gives volts.
float adcVolts(int input);

// INA219 current meter. Put it in the plus wire of what you want to measure.
float milliAmps();
float busVolts();

// LCD with 2 lines of 16 letters. Line 0 is the top one.
void lcdBegin();
void lcdPrint(int line, const String &text);
void lcdClear();
void lcdLight(bool on);

// Strip or ring of colour LEDs (WS2812). Give each LED a colour, then send them all.
//   uint32_t leds[8];
//   leds[0] = color(255, 0, 0);
//   showStrip(PIN, leds, 8);
uint32_t color(int red, int green, int blue);
void showStrip(int pin, const uint32_t *colors, int count);

// 7-segment digit. The pins of segments A, B, C, D, E, F, G, then the digit to show (0 to 9).
void showDigit(const int pins[7], int digit);

// 4x4 keypad. The pins of its 4 rows, then its 4 columns. Gives the key, or 0 when none is down.
void keypadBegin(const int pins[8]);
char keypadRead(const int pins[8]);

// A knob that turns for ever (rotary encoder). Call this often. Gives +1, -1 or 0.
void knobBegin(int clkPin, int dtPin);
int knobTurned(int clkPin, int dtPin);
