// The parts of version 0.2.2 with the libraries most people use for them, exactly as downloaded:
// OneWire, DallasTemperature, Adafruit ST7735 (with GFX and BusIO), AccelStepper, SD.
#include <SPI.h>
#include <SD.h>
#ifndef CONFIG_IDF_TARGET_ESP32C6 // OneWire 2.3.8 doesn't compile for this chip
#include <OneWire.h>
#include <DallasTemperature.h>
#define THERMOMETERS
#endif
#include <Adafruit_GFX.h>
#include <Adafruit_ST7735.h>
#include <AccelStepper.h>

#if defined(CONFIG_IDF_TARGET_ESP32C3) || defined(CONFIG_IDF_TARGET_ESP32C6) || defined(CONFIG_IDF_TARGET_ESP32S3)
const int WIRE = 0, CLK = 4, IN = 5, OUT = 6, DISPLAY_CS = 7, DC = 3, CARD = 1, STEP = 20, DIR = 9;
const int COILS[] = {2, 8, 10, 21};
#elif defined(ESP32)
const int WIRE = 27, CLK = 18, IN = 19, OUT = 23, DISPLAY_CS = 5, DC = 4, CARD = 14, STEP = 26, DIR = 25;
const int COILS[] = {32, 33, 13, 22};
#else
const int WIRE = 2, CLK = 13, IN = 12, OUT = 11, DISPLAY_CS = 10, DC = 9, CARD = 7, STEP = 5, DIR = 4;
const int COILS[] = {A0, A1, A2, A3};
#endif

#ifdef THERMOMETERS
OneWire wire(WIRE);
DallasTemperature thermometers(&wire);
#endif
Adafruit_ST7735 screen(DISPLAY_CS, DC, -1);
AccelStepper big(AccelStepper::DRIVER, STEP, DIR);
AccelStepper little(AccelStepper::FULL4WIRE, COILS[0], COILS[2], COILS[1], COILS[3]);

void setup() {
  Serial.begin(115200);
  delay(100);
#ifdef ESP32
  SPI.begin(CLK, IN, OUT);
#endif
  pinMode(CARD, OUTPUT);
  digitalWrite(CARD, HIGH);

#ifdef THERMOMETERS
  thermometers.begin();
  Serial.print(F("found "));
  Serial.println(thermometers.getDeviceCount());
  thermometers.requestTemperatures();
  for (int i = 0; i < 2; i++) {
    DeviceAddress a;
    Serial.print(F("ds "));
    Serial.print(thermometers.getAddress(a, i) && thermometers.validAddress(a));
    Serial.print(' ');
    Serial.println(thermometers.getTempCByIndex(i));
  }
#endif

  screen.initR(INITR_BLACKTAB);
  screen.fillScreen(ST77XX_BLUE);
  screen.fillRect(10, 20, 30, 5, ST77XX_RED);
  screen.setCursor(4, 60);
  screen.setTextSize(2);
  screen.setTextColor(ST77XX_WHITE);
  screen.print(F("Hi"));
  screen.drawLine(0, 159, 127, 159, ST77XX_GREEN);

  Serial.print(F("card "));
  Serial.println(SD.begin(CARD));
  SD.mkdir("/LOGS");
  File f = SD.open("/LOGS/FLIGHT.CSV", FILE_WRITE);
  for (int i = 0; i < 100; i++) {
    f.print(i);
    f.print(',');
    f.println((long)i * i);
  }
  f.close();
  f = SD.open("/LOGS/FLIGHT.CSV");
  int lines = 0;
  while (f.available()) lines += f.read() == '\n';
  Serial.print(F("lines "));
  Serial.print(lines);
  Serial.print(' ');
  Serial.println((long)f.size());
  f.close();
  Serial.print(F("exists "));
  Serial.print(SD.exists("/LOGS/FLIGHT.CSV"));
  Serial.println(SD.exists("/NOTHING.TXT"));

  big.setMaxSpeed(800);
  big.setAcceleration(4000);
  big.runToNewPosition(400);
  big.runToNewPosition(300);
  little.setMaxSpeed(300);
  little.setAcceleration(1000);
  little.runToNewPosition(200);
  Serial.println(F("done"));
}

void loop() {
  delay(10);
}
