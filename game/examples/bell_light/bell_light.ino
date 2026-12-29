// BELL LIGHT
// Blinks the light in the garage when somebody rings at the front door.
// For everybody who solders with music on.
//
// Try it: order something in the Parts Bin and wait for the van.

// ---------- WIRING ----------
int LIGHT_PIN = 4;      // home box, LIGHT
int BELL_PIN  = 0;      // home box, BELL

void setup() {
  pinMode(LIGHT_PIN, OUTPUT);
  pinMode(BELL_PIN, INPUT);
  digitalWrite(LIGHT_PIN, HIGH);        // the light is on
}

void loop() {
  if (digitalRead(BELL_PIN) == HIGH) {
    blinkLight();
  }
  delay(20);
}

void blinkLight() {
  for (int i = 0; i < 5; i++) {
    digitalWrite(LIGHT_PIN, LOW);
    delay(300);
    digitalWrite(LIGHT_PIN, HIGH);
    delay(300);
  }
}
