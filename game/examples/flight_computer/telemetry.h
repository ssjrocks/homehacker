// TELEMETRY: the radio of the FLIGHT COMPUTER. You can leave this file alone.
//
// What it gives the main program:
//   startRadio()    starts the radio. From then on it sends three things, ten times a second:
//                     news      a word that the main program chooses, like "up" or "landed"
//                     height    metres above the launch pad
//                     highest   the highest it has been in this flight
//                   So a message looks like this:  up 123.4 123.9
//                   As soon as the GPS knows where it is, two more numbers follow: how many metres
//                   north and east of the launch pad:  landed 0.2 123.9 210 -35
//                   That is 210 m north and 35 m west. The display of the scooter points there.
//   heard           true while another board gets the messages. The red light shows it too.

#pragma once
#include <MakerNrf.h>

const char* volatile news = "ready";
volatile bool heard = false;

// How far it is from the launch pad, like " 210 -35". Nothing while the GPS doesn't know.
String wayFromPad() {
  static double padLat = 0, padLon = 0;
  double lat, lon;
  if (sscanf(place, "%lf, %lf", &lat, &lon) != 2) return "";
  if (String(news) == "ready") {            // it hasn't flown yet, so this is the launch pad
    padLat = lat;
    padLon = lon;
  }
  if (padLat == 0) return "";               // it took off before the GPS was ready
  int north = round((lat - padLat) * 111320);                       // one degree is 111 km
  int east  = round((lon - padLon) * 111320 * cos(radians(lat)));   // and less near the poles
  return " " + String(north) + " " + String(east);
}

// The radio has a task of its own: a second loop() that runs next to the first. When nobody
// answers, it tries again and again for a moment, and the parachute must not wait for that.
void radioLoop(void*) {
  while (true) {
    heard = nrfSend(String(news) + " " + String(height, 1) + " " + String(highest, 1) + wayFromPad());
    digitalWrite(LED_PIN, heard ? HIGH : LOW);
    delay(100);
  }
}

void startRadio() {
  pinMode(LED_PIN, OUTPUT);
  SPI.begin(SCK_PIN, MISO_PIN, MOSI_PIN);
  if (!nrfBegin(CE_PIN, CSN_PIN)) {
    Serial.println("No radio? Check the wires");
    return;
  }
  Serial.println("radio ok");
  xTaskCreate(radioLoop, "radio", 4096, NULL, 1, NULL);
}
