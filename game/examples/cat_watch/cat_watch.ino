// CAT WATCH
// Sends a message when something moves near the board. Made for Priya, who wants to know
// when her cat Ohm is at his bowl.
//
// Stand the board next to the bowl and walk away: the sensor sees you as well. Priya's Wi-Fi
// is only on when you have said yes to that job.

#include <MakerMqtt.h>
#include <WiFi.h>

// ---------- SETTINGS ----------
const char* WIFI_NAME     = "priya";
const char* WIFI_PASSWORD = "ohm12345";
int PAUSE_SECONDS = 10;  // a cat that stays for a while is one message, not twenty

// ---------- WIRING ----------
int MOTION_PIN = 1;      // motion sensor, OUT pin

void setup() {
  Serial.begin(115200);
  pinMode(MOTION_PIN, INPUT);
  WiFi.begin(WIFI_NAME, WIFI_PASSWORD);
  mqttBegin();           // connects to the server, as soon as there is Wi-Fi
}

void loop() {
  if (digitalRead(MOTION_PIN) == HIGH) {
    Serial.println("Something moves!");
    mqttSend("cat", "Something moves at the bowl");
    delay(PAUSE_SECONDS * 1000);
  }
  delay(50);
}
