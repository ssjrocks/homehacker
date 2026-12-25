// TELEMETRY: the radio of the FLIGHT COMPUTER. You can leave this file alone.
//
// What it gives the main program:
//   startRadio()    starts the radio. From then on it sends three things, ten times a second:
//                     news      a word that the main program chooses, like "up" or "landed"
//                     height    metres above the launch pad
//                     highest   the highest it has been in this flight
//                   So a message looks like this:  up 123.4 123.9
//   heard           true while another board gets the messages. The red light shows it too.

#pragma once
#include <MakerNrf.h>

const char* volatile news = "ready";
volatile bool heard = false;

// The radio has a task of its own: a second loop() that runs next to the first. When nobody
// answers, it tries again and again for a moment, and the parachute must not wait for that.
void radioLoop(void*) {
  while (true) {
    heard = nrfSend(String(news) + " " + String(height, 1) + " " + String(highest, 1));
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
