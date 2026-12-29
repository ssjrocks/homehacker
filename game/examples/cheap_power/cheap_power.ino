// CHEAP POWER
// Mines only while electricity is cheap. The power meter in the garage tells its price over
// Wi-Fi, and switches your miners off and on when a board asks it to.
//
// It needs an ESP32 and nothing else. Switch your miners on yourself the first time: the meter
// only starts again what it has stopped. The page http://meter/ shows what the two say.

#include <MakerMqtt.h>
#include <WiFi.h>

// ---------- SETTINGS ----------
const char* WIFI_NAME     = "garage";
const char* WIFI_PASSWORD = "solderfumes";
int CHEAP = 30;          // cents: mine when power costs this or less
int DEAR  = 45;          // cents: stop from here on. In between it goes on as it was

void setup() {
  Serial.begin(115200);
  WiFi.begin(WIFI_NAME, WIFI_PASSWORD);
  mqttBegin("meter");            // the meter speaks like the home server does
  mqttFollow("power/price");
}

void loop() {
  String text;
  if (mqttNews("power/price", text)) {     // every 20 seconds there is a new price
    int price = text.toInt();
    Serial.println("price:" + text);

    if (price <= CHEAP) mqttSend("power/mining", "on");
    if (price >= DEAR)  mqttSend("power/mining", "off");
  }
  delay(10);
}
