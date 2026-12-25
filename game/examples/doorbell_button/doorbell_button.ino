// DOORBELL, THE BUTTON
// Press the button and a bell rings at another board, with nRF24 radios. No network needed.
//
// Lay out "Radio doorbell, button" and "Radio doorbell, bell" on two protoboards. This sketch goes
// into the first one, and doorbell_bell into the second.

#include <MakerNrf.h>

// ---------- WIRING ----------
int BUTTON_PIN = 4;     // the button's other leg goes to GND
int CE_PIN     = 10;    // nRF24 radio
int CSN_PIN    = 5;
int SCK_PIN    = 1;
int MISO_PIN   = 0;
int MOSI_PIN   = 3;

void setup() {
  Serial.begin(115200);
  pinMode(BUTTON_PIN, INPUT_PULLUP);    // reads HIGH until the button joins it to GND
  pinMode(LED_BUILTIN, OUTPUT);
  digitalWrite(LED_BUILTIN, HIGH);      // this LED is on when its pin is LOW

  SPI.begin(SCK_PIN, MISO_PIN, MOSI_PIN);
  if (nrfBegin(CE_PIN, CSN_PIN)) Serial.println("Radio ready");
  else                           Serial.println("No radio? Check the wires");
}

void loop() {
  if (digitalRead(BUTTON_PIN) == LOW) {
    bool heard = nrfSend("ring");       // true when the bell got it
    if (heard) {
      Serial.println("The bell rings");
      digitalWrite(LED_BUILTIN, LOW);
    } else {
      Serial.println("Nobody hears it");
    }
    delay(200);
    digitalWrite(LED_BUILTIN, HIGH);
  }
  delay(10);
}
