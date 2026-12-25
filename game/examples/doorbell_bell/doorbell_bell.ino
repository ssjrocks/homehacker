// DOORBELL, THE BELL
// Rings when somebody presses the button on the other board, which runs doorbell_button.

#include <MakerNrf.h>

// ---------- WIRING ----------
int BUZZER_PIN = 4;
int CE_PIN     = 10;    // nRF24 radio
int CSN_PIN    = 5;
int SCK_PIN    = 1;
int MISO_PIN   = 0;
int MOSI_PIN   = 3;

void setup() {
  Serial.begin(115200);
  SPI.begin(SCK_PIN, MISO_PIN, MOSI_PIN);
  if (nrfBegin(CE_PIN, CSN_PIN)) Serial.println("Radio ready");
  else                           Serial.println("No radio? Check the wires");
}

void loop() {
  String text;
  if (nrfReceive(text) && text == "ring") {
    Serial.println("Ding dong");
    tone(BUZZER_PIN, 880, 300);         // ding: 880 Hz for 300 ms
    delay(300);
    tone(BUZZER_PIN, 660, 500);         // dong
    delay(500);
  }
  delay(10);
}
