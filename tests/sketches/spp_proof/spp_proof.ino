// Arduino's own Bluetooth serial port. An "m" makes it connect to a module by itself.
#include <BluetoothSerial.h>
BluetoothSerial bt;

void setup() {
  Serial.begin(115200);
  delay(300);
  bool master = Serial.read() == 'm';
  bt.begin("esp proof", master);
  if (master) bt.setPin("1234", 4);
  Serial.println(master ? "looks" : "ready");
  while (master && !bt.connect("HC-05")) Serial.println("again");
  if (master) {
    Serial.println("found it");
    bt.println("hello from the esp");
  }
}

void loop() {
  while (Serial.available()) bt.write(Serial.read());
  while (bt.available()) Serial.write(bt.read());
  delay(2);
}
