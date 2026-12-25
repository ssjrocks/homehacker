// Sends what comes from the computer to an HC-05 module, and the other way round.
#ifdef ESP32
#if CONFIG_IDF_TARGET_ESP32
const int RX_PIN = 27, TX_PIN = 26;
#else
const int RX_PIN = 4, TX_PIN = 5;
#endif
#define module Serial1
#else
#include <SoftwareSerial.h>
SoftwareSerial module(4, 5);
#endif

void setup() {
  Serial.begin(115200);
#ifdef ESP32
  module.begin(9600, SERIAL_8N1, RX_PIN, TX_PIN);
#else
  module.begin(9600);
#endif
  Serial.println("ready");
}

void loop() {
  while (Serial.available()) module.write(Serial.read());
  while (module.available()) Serial.write(module.read());
}
