#include <MakerBluetooth.h>

void setup() {
  Serial.begin(115200);
  bluetoothBegin("proof");
  Serial.println("ready");
}

void loop() {
  static bool was = false;
  if (bluetoothConnected() != was) {
    was = !was;
    Serial.println(was ? "connected" : "gone");
  }
  String text;
  if (bluetoothReceive(text)) {
    Serial.println("got " + text);
    bluetoothSend("you said " + text + ", which is " + String(text.length()) + " letters");
  }
  delay(2);
}
