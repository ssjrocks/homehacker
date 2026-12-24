// WEATHER STATION
// Shows the temperature and the humidity on an LCD.
//
// Try it: hold the mouse on the climate sensor to breathe on it.

#include <MakerParts.h>

// ---------- WIRING ----------
int CLIMATE_PIN = 10;   // DHT22, DATA pin
int SDA_PIN     = 6;    // LCD
int SCL_PIN     = 7;

void setup() {
  Serial.begin(115200);
  Wire.begin(SDA_PIN, SCL_PIN);
  lcdBegin();
  lcdPrint(0, "Weather station");
}

void loop() {
  delay(2000);          // the sensor needs 2 seconds between two questions

  float temperature, humidity;
  if (readDHT22(CLIMATE_PIN, temperature, humidity)) {
    lcdPrint(0, "Warmth   " + String(temperature, 1) + " C");
    lcdPrint(1, "Humidity " + String(humidity, 0) + " %");
    Serial.println("temperature:" + String(temperature) + ",humidity:" + String(humidity));
  } else {
    lcdPrint(1, "No sensor?");
  }
}
