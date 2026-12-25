// Blinks an LED on GPIO 4 (D4 on an Arduino), and the small one on the board itself.
// Wiring: GPIO 4 -> 220 ohm resistor -> LED long leg, LED short leg -> GND.

const int LED = 4;

void setup() {
  pinMode(LED, OUTPUT);
  pinMode(LED_BUILTIN, OUTPUT);
  Serial.begin(115200);
}

void loop() {
  static int count = 0;
  digitalWrite(LED, HIGH);
  digitalWrite(LED_BUILTIN, LOW);  // the SuperMini's own LED lights when its pin is LOW
  delay(500);
  digitalWrite(LED, LOW);
  digitalWrite(LED_BUILTIN, HIGH);
  delay(500);
  Serial.print("blink ");
  Serial.println(++count);
}
