// COLOR THERMOMETER
// Shows the temperature in big numbers, and the last two minutes as a curve.
//
// Try it: hold the mouse on the thermometer to warm it with a finger.

#include <MakerParts.h>

// ---------- SETTINGS ----------
float COLD = 10;      // the bottom of the curve, in degrees
float WARM = 35;      // the top of it

// ---------- WIRING ----------
int THERMOMETER_PIN = 3;    // DS18B20, DATA pin
int SCK_PIN = 5;            // the display
int SDA_PIN = 6;
int RES_PIN = 7;
int DC_PIN  = 10;
int CS_PIN  = 4;            // BL goes to 3V3

int x = 0;                  // where the curve is

void setup() {
  Serial.begin(115200);
  SPI.begin(SCK_PIN, -1, SDA_PIN);
  tftBegin(CS_PIN, DC_PIN, RES_PIN);
  tftFill(color(0, 0, 0));
  tftPrint(10, 8, "Temperature", color(150, 150, 150));
}

void loop() {
  float temperature = readDS18B20(THERMOMETER_PIN);
  Serial.println("temperature:" + String(temperature));

  tftBox(0, 24, 128, 32, color(0, 0, 0));    // wipe the old number away

  if (isnan(temperature)) {
    tftPrint(10, 36, "No sensor?", color(255, 0, 0));
  } else {
    // How warm it is, from 0 (cold) to 1 (warm). It chooses the color: blue, then red.
    float heat = constrain((temperature - COLD) / (WARM - COLD), 0.0, 1.0);
    uint32_t paint = color(255 * heat, 60, 255 * (1 - heat));

    tftPrint(10, 24, String(temperature, 1), paint, 4);

    // One line of the curve, and an empty one that runs ahead of it.
    int height = 5 + heat * 85;
    tftBox(x, 70, 1, 90, color(0, 0, 0));
    tftBox(x, 160 - height, 1, height, paint);
    x = (x + 1) % 128;
    tftBox(x, 70, 1, 90, color(80, 80, 80));
  }
  delay(1000);
}
