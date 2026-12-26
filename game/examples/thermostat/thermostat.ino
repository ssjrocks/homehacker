// THERMOSTAT
// Runs a fan when it gets too warm, and stops it when it is cool again.
//
// Try it: hold the mouse on the climate sensor to breathe on it. In the garage the switch box
// runs the fan in the wall, which keeps the machines cool, fast and quiet.

#include <MakerParts.h>

// ---------- SETTINGS ----------
float TOO_WARM = 28;     // degrees: here the fan starts
float COOL     = 25;     // degrees: here it stops. The gap keeps it from going on and off all the time

// ---------- WIRING ----------
int CLIMATE_PIN = 10;    // DHT22, DATA pin
int FAN_PIN     = 5;     // switch box, FAN

void setup() {
  Serial.begin(115200);
  pinMode(FAN_PIN, OUTPUT);
}

void loop() {
  delay(2000);           // the climate sensor needs 2 seconds between two questions

  float temperature, humidity;
  if (readDHT22(CLIMATE_PIN, temperature, humidity)) {
    if (temperature > TOO_WARM) digitalWrite(FAN_PIN, HIGH);
    if (temperature < COOL)     digitalWrite(FAN_PIN, LOW);
    Serial.println("temperature:" + String(temperature));
  }
}
