// Short functions for the parts you can buy in the shop.
//
// Parts with SDA and SCL pins share two wires. Start those once, in setup():
//   Wire.begin();            on a Nano or Uno: SDA is A4, SCL is A5
//   Wire.begin(SDA, SCL);    on an ESP32: any two pins you like
//
// A sensor that doesn't answer gives NAN ("not a number"). Check it with isnan(value).

#pragma once
#include <Arduino.h>
#include <SPI.h>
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

// BMP280 barometer. Gives how many metres higher it is now than when you first asked.
float heightMeters();

// MPU-6050 motion sensor. Gives how hard it is pushed, in g: 1 when it lies still, 0 when it falls.
float pushG();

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

// DS18B20 thermometer, one on a pin. Gives degrees. The first call takes 0.75 seconds; after that
// it gives the newest measurement at once.
float readDS18B20(int pin);

// Colour display with 128 x 160 dots (ST7735). It is on the SPI bus. Start that first, in setup():
//   SPI.begin();              on a Nano or Uno: SCK is D13, SDA is D11
//   SPI.begin(SCK, -1, SDA);  on an ESP32: any two pins you like
// x counts from the left and y from the top. Colours come from color(red, green, blue).
void tftBegin(int csPin, int dcPin, int resPin);
void tftFill(uint32_t c);
void tftBox(int x, int y, int width, int height, uint32_t c);
// size 1 gives letters of 6 x 8 dots, size 2 letters twice as big.
void tftPrint(int x, int y, const String &text, uint32_t c, int size = 1);

// Small stepper motor on its driver board. The pins of IN1, IN2, IN3 and IN4.
// 2048 steps are one turn; a minus sign turns it the other way. Waits until it is there.
void turnStepper(const int pins[4], long steps);
