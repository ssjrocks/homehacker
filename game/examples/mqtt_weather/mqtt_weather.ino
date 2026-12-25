// MQTT WEATHER
// The weather station again, but now it tells the garage's server what it measures.
//
// You need a home server from the Parts Bin (under Network). Upload this to the weather station
// and open http://server/ in the Browser: warmth and humidity are there, with curves.
//
// It works the other way round too. Send a text to garage/note from that page, and it shows up on
// the LCD. Send on or off to garage/lamp, and the small LED on the board follows.

#include <MakerMqtt.h>
#include <MakerParts.h>
#include <WiFi.h>

// ---------- SETTINGS ----------
const char* WIFI_NAME     = "garage";
const char* WIFI_PASSWORD = "solderfumes";

// ---------- WIRING ----------
int CLIMATE_PIN = 10;   // DHT22, DATA pin
int SDA_PIN     = 6;    // LCD
int SCL_PIN     = 7;

unsigned long lastTime = 0;   // when it last measured

void setup() {
  Serial.begin(115200);
  pinMode(LED_BUILTIN, OUTPUT);
  digitalWrite(LED_BUILTIN, HIGH);   // this LED is on when its pin is LOW
  Wire.begin(SDA_PIN, SCL_PIN);
  lcdBegin();
  lcdPrint(0, "Weather station");

  WiFi.begin(WIFI_NAME, WIFI_PASSWORD);
  mqttBegin();                       // connects to the server, as soon as there is Wi-Fi
  mqttFollow("garage/note");         // what this board wants to hear about
  mqttFollow("garage/lamp");
}

void loop() {
  if (millis() - lastTime > 2000) {  // the sensor needs 2 seconds between two questions
    lastTime = millis();
    measure();
  }

  String text;
  if (mqttNews("garage/note", text)) {
    lcdPrint(1, text);
  }
  if (mqttNews("garage/lamp", text)) {
    if (text == "on") digitalWrite(LED_BUILTIN, LOW);
    else              digitalWrite(LED_BUILTIN, HIGH);
  }
  delay(10);
}

void measure() {
  float temperature, humidity;
  if (!readDHT22(CLIMATE_PIN, temperature, humidity)) return;   // no answer: try again next time

  lcdPrint(0, "Warmth   " + String(temperature, 1) + " C");
  mqttSend("garage/warmth", temperature, 1);                    // with 1 digit after the point
  mqttSend("garage/humidity", humidity, 0);
}
