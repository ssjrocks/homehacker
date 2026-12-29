// MQTT GARAGE
// The garage listens to the home server: its light, its door and its blind.
//
// You need a home server from the Parts Bin (under Network). Upload this and open http://server/ in
// the Browser. Send off to garage/light, or shut to garage/door, or down to garage/blind.
// When somebody rings at the front door, garage/bell says so. Any other board can listen to that.

#include <MakerMqtt.h>
#include <WiFi.h>

// ---------- SETTINGS ----------
const char* WIFI_NAME     = "garage";
const char* WIFI_PASSWORD = "solderfumes";

// ---------- WIRING ----------
int LIGHT_PIN = 4;      // home box, LIGHT
int DOOR_PIN  = 3;      // home box, DOOR
int BLIND_PIN = 1;      // home box, BLIND
int BELL_PIN  = 0;      // home box, BELL

bool ringing = false;

void setup() {
  Serial.begin(115200);
  pinMode(LIGHT_PIN, OUTPUT);
  pinMode(DOOR_PIN, OUTPUT);
  pinMode(BLIND_PIN, OUTPUT);
  pinMode(BELL_PIN, INPUT);
  digitalWrite(LIGHT_PIN, HIGH);

  WiFi.begin(WIFI_NAME, WIFI_PASSWORD);
  mqttBegin();                       // connects to the server, as soon as there is Wi-Fi
  mqttFollow("garage/light");        // what this board wants to hear about
  mqttFollow("garage/door");
  mqttFollow("garage/blind");
}

void loop() {
  String text;
  if (mqttNews("garage/light", text)) digitalWrite(LIGHT_PIN, text == "on");
  if (mqttNews("garage/door", text))  digitalWrite(DOOR_PIN,  text == "shut");
  if (mqttNews("garage/blind", text)) digitalWrite(BLIND_PIN, text == "down");

  bool bell = digitalRead(BELL_PIN);
  if (bell != ringing) {
    ringing = bell;
    if (ringing) mqttSend("garage/bell", "rings");
    else         mqttSend("garage/bell", "quiet");
  }
  delay(10);
}
