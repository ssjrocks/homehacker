// Updates itself over Wi-Fi. Built in two versions, of which the second is laid out differently.
#include <ArduinoOTA.h>
#include <WiFi.h>

#ifndef VERSION
#define VERSION 1
#endif

#if VERSION == 2
#include <WebServer.h>
WebServer server(80);
int more[2000];
#endif

bool was = false;

void setup() {
  Serial.begin(115200);
  delay(300);
  Serial.printf("version %d\n", VERSION);
  WiFi.begin("shed", "sawdust99");
#if VERSION == 2
  server.on("/", []() { server.send(200, "text/plain", "I am version 2"); });
  ArduinoOTA.setPassword("sesame");
#endif
  ArduinoOTA.onStart([]() { Serial.println("update starts"); });
  ArduinoOTA.onError([](ota_error_t e) { Serial.printf("update error %d\n", e); });
}

void loop() {
  bool on = WiFi.status() == WL_CONNECTED;
  if (on && !was) {
    ArduinoOTA.begin();
#if VERSION == 2
    server.begin();
    more[millis() % 2000]++;
#endif
    Serial.printf("on the net %d dBm\n", (int)WiFi.RSSI());
  }
  was = on;
  if (on) ArduinoOTA.handle();
#if VERSION == 2
  if (on) server.handleClient();
#endif
  delay(2);
}
