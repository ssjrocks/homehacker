// GREENHOUSE
// Keeps plants warm but not hot, and waters them when the earth gets dry.
//
// Try it: hold the mouse on the climate sensor to breathe on it, or on the soil sensor to
// dip it in water. The lights on the switch box show what is on.

#include <MakerParts.h>

// ---------- SETTINGS ----------
float TOO_WARM = 28;     // degrees: above this the fan runs
float TOO_COLD = 25;     // degrees: below this the heater runs
int   TOO_DRY  = 50;     // percent: below this the pump runs

// ---------- WIRING ----------
int CLIMATE_PIN = 10;    // DHT22, DATA pin
int SOIL_PIN    = 1;     // soil sensor, AO pin
int FAN_PIN     = 5;     // switch box
int HEATER_PIN  = 6;
int PUMP_PIN    = 7;

void setup() {
  Serial.begin(115200);
  pinMode(FAN_PIN, OUTPUT);
  pinMode(HEATER_PIN, OUTPUT);
  pinMode(PUMP_PIN, OUTPUT);
}

void loop() {
  delay(2000);           // the climate sensor needs 2 seconds between two questions

  float temperature, humidity;
  if (readDHT22(CLIMATE_PIN, temperature, humidity)) {
    digitalWrite(FAN_PIN, temperature > TOO_WARM);
    digitalWrite(HEATER_PIN, temperature < TOO_COLD);
  }

  // Dry earth gives a high number, wet earth a low one.
  int soil = map(analogRead(SOIL_PIN), 3660, 1460, 0, 100);
  digitalWrite(PUMP_PIN, soil < TOO_DRY);

  Serial.println("temperature:" + String(temperature) + ",soil:" + String(soil));
}
