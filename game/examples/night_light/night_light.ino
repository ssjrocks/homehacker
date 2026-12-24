// NIGHT LIGHT
// Turns an LED on when it gets dark.
//
// Try it: hold the mouse on the light resistor to cover it with your hand.
// Open the plotter to see the light change.

// ---------- SETTINGS ----------
int DARK = 2000;      // a smaller number: it has to get darker before the LED goes on

// ---------- WIRING ----------
int LED_PIN   = 4;    // through a 220 ohm resistor to the LED
int LIGHT_PIN = 1;    // between the light resistor and the 10 k resistor

void setup() {
  Serial.begin(115200);
  pinMode(LED_PIN, OUTPUT);
}

void loop() {
  int light = analogRead(LIGHT_PIN);    // 0 is pitch dark, 4095 is very bright

  if (light < DARK) {
    digitalWrite(LED_PIN, HIGH);
  } else {
    digitalWrite(LED_PIN, LOW);
  }

  Serial.print("light:");
  Serial.println(light);
  delay(100);
}
