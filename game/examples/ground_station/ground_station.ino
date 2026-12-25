// GROUND STATION
// Shows the height that a rocket with the sketch rocket_radio sends down.
// Take it out to the launch pad: it runs on its own battery.

#include <MakerParts.h>
#include <MakerRadio.h>

// ---------- WIRING ----------
int SDA_PIN = 6;            // LCD
int SCL_PIN = 7;

float highest = 0;          // metres
unsigned long lastTime = 0; // when the last message came

void setup() {
  Serial.begin(115200);
  Wire.begin(SDA_PIN, SCL_PIN);
  lcdBegin();
  lcdPrint(0, "Waiting for");
  lcdPrint(1, "the rocket...");
  radioBegin();
}

void loop() {
  String text;
  bool news = false;
  while (radioReceive(text)) {      // take all messages that came in, and keep the newest
    float height = text.toFloat();
    highest = max(highest, height);
    lastTime = millis();
    news = true;
  }

  if (news) {
    lcdPrint(0, "Height " + text + " m");
    lcdPrint(1, "Top " + String(highest, 0) + " m " + String(radioSignal()) + "dBm");
    Serial.println("height:" + text + ",signal:" + String(radioSignal()));
  }
  else if (lastTime > 0 && millis() - lastTime > 2000) {
    lcdPrint(0, "No signal  " + String((millis() - lastTime) / 1000) + " s");
  }
  delay(100);
}
