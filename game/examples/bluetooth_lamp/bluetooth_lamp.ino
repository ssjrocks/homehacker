// BLUETOOTH LAMP
// Turns an LED on and off from the laptop, over Bluetooth. Use the same wiring as blink.
//
// Upload it and open Bluetooth on the laptop. Connect to "Lamp", then type on or off.
// ESP32 boards have Bluetooth built in. For a Nano, see bluetooth_module.

#include <MakerBluetooth.h>

int LED_PIN = 4;        // through a 220 ohm resistor to the LED

void setup() {
  Serial.begin(115200);
  pinMode(LED_PIN, OUTPUT);
  bluetoothBegin("Lamp");               // the name that others see
}

void loop() {
  String text;
  if (bluetoothReceive(text)) {         // a line of text came in
    Serial.println("Got: " + text);
    if (text == "on") {
      digitalWrite(LED_PIN, HIGH);
      bluetoothSend("The lamp is on");
    } else if (text == "off") {
      digitalWrite(LED_PIN, LOW);
      bluetoothSend("The lamp is off");
    } else {
      bluetoothSend("Type on or off");
    }
  }
  delay(10);
}
