// GROUND LORA
// Shows the height that a rocket with the sketch rocket_lora sends down, from kilometres away.
// Take it out to the launch pad: it runs on its own battery.

#include <MakerParts.h>
#include <MakerLora.h>

// ---------- WIRING ----------
int SDA_PIN = 6;            // LCD
int SCL_PIN = 7;
int CS_PIN   = 5;           // LoRa radio
int RST_PIN  = 10;
int SCK_PIN  = 1;
int MISO_PIN = 0;
int MOSI_PIN = 3;

float highest = 0;          // metres
unsigned long lastTime = 0; // when the last message came

void setup() {
  Serial.begin(115200);
  Wire.begin(SDA_PIN, SCL_PIN);
  lcdBegin();
  lcdPrint(0, "Waiting for");
  lcdPrint(1, "the rocket...");
  SPI.begin(SCK_PIN, MISO_PIN, MOSI_PIN);
  if (!loraBegin(CS_PIN, RST_PIN)) lcdPrint(1, "No radio?");
}

void loop() {
  String text;
  bool news = false;
  if (loraReceive(text)) {
    float height = text.toFloat();
    highest = max(highest, height);
    lastTime = millis();
    news = true;
  }

  if (news) {
    lcdPrint(0, "Height " + text + " m");
    lcdPrint(1, "Top " + String(highest, 0) + " m " + String(loraSignal()) + "dBm");
    Serial.println("height:" + text + ",signal:" + String(loraSignal()));
  }
  else if (lastTime > 0 && millis() - lastTime > 2000) {
    lcdPrint(0, "No signal  " + String((millis() - lastTime) / 1000) + " s");
  }
  delay(20);
}
