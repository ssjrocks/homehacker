// BLUETOOTH MODULE
// Gives an Arduino Nano Bluetooth, with an HC-05 module. Lay out "Nano with Bluetooth".
//
// Upload it and open Bluetooth on the laptop. Connect to "HC-05" with the PIN 1234, then type
// on or off: the LED on the Nano follows.
//
// The Nano's pins give 5 V, but the module's RXD pin only takes 3.3 V. That is why two resistors
// stand between them: they share the voltage.

#include <SoftwareSerial.h>

// ---------- WIRING ----------
int FROM_MODULE = 4;    // to TXD of the module
int TO_MODULE   = 5;    // through 1 kilohm to RXD, and from there 2.2 kilohm to GND

SoftwareSerial bluetooth(FROM_MODULE, TO_MODULE);   // a second serial port, on any two pins

void setup() {
  pinMode(LED_BUILTIN, OUTPUT);
  bluetooth.begin(9600);
}

void loop() {
  if (bluetooth.available()) {
    String text = bluetooth.readStringUntil('\n');
    text.trim();                        // without spaces and line ends
    if (text == "on") {
      digitalWrite(LED_BUILTIN, HIGH);
      bluetooth.println("The LED is on");
    } else if (text == "off") {
      digitalWrite(LED_BUILTIN, LOW);
      bluetooth.println("The LED is off");
    } else {
      bluetooth.println("Type on or off");
    }
  }
  delay(1);
}
