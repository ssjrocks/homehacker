// Talks to the garage's server the way beginners' sketches do (native/hh-sim/tests/mqtt.rs).
#include <MakerMqtt.h>
#include <WiFi.h>

void setup() {
  Serial.begin(115200);
  WiFi.begin("garage", "solderfumes");
  mqttBegin();
  mqttFollow("garage/lamp");
}

void loop() {
  static bool was = false;
  static int count = 0;
  static unsigned long next = 0;
  if (mqttConnected() != was) {
    was = !was;
    Serial.println(was ? "in touch" : "lost it");
  }
  if (millis() >= next) {
    next = millis() + 500;
    if (mqttSend("board/count", count)) count++;
    mqttSend("board/warmth", 20 + count / 10.0, 1);
  }
  String text;
  if (mqttNews("garage/lamp", text)) {
    Serial.println("lamp " + text + ", " + mqttText("garage/lamp"));
    mqttSend("board/lamp", text);
  }
  delay(5);
}
