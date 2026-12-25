// New sketches over Wi-Fi, without the USB cable. For ESP32 boards.
//
//   #include <MakerUpdates.h>        at the top
//   allowUpdates();                  in setup(), after WiFi.begin(...)
//
// When the board has joined the network, Sketchbook lists it as "over Wi-Fi" next to the Upload
// button. Put the same line into every sketch you send that way: a sketch without it does run, but
// the one after that needs the cable again.
//
// allowUpdates("secret") makes Sketchbook ask for that password first.

#pragma once
#include <Arduino.h>
#include <ArduinoOTA.h>
#include <WiFi.h>

// Runs next to your own loop() and looks 20 times a second whether a new sketch is there.
inline void updatesTask(void *) {
  while (WiFi.status() != WL_CONNECTED && !(WiFi.getMode() & WIFI_AP)) delay(200);
  ArduinoOTA.begin();
  while (true) {
    ArduinoOTA.handle();
    delay(50);
  }
}

inline void allowUpdates(const char *password = "") {
  if (password[0]) ArduinoOTA.setPassword(password);
  ArduinoOTA.onStart([]() { Serial.println("A new sketch is coming in over Wi-Fi"); });
  ArduinoOTA.onError([](ota_error_t) { Serial.println("The new sketch didn't arrive, so this one goes on"); });
  xTaskCreate(updatesTask, "updates", 8192, NULL, 1, NULL);
}
