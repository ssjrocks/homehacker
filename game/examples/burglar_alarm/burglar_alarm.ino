// BURGLAR ALARM
// Sounds a siren when somebody moves near it.
//
// Try it: hold the mouse on the motion sensor to wave at it, or walk past the board.

// ---------- SETTINGS ----------
int ALARM_SECONDS = 3;

// ---------- WIRING ----------
int MOTION_PIN = 1;     // motion sensor, OUT pin
int BUZZER_PIN = 3;
int LED_PIN    = 4;     // through a 220 ohm resistor to the LED

void setup() {
  Serial.begin(115200);
  pinMode(MOTION_PIN, INPUT);
  pinMode(LED_PIN, OUTPUT);
}

void loop() {
  if (digitalRead(MOTION_PIN) == HIGH) {
    Serial.println("Somebody is here!");
    for (int i = 0; i < ALARM_SECONDS; i++) {
      siren();                          // one siren lasts one second
    }
  }
  delay(50);
}

void siren() {
  digitalWrite(LED_PIN, HIGH);
  tone(BUZZER_PIN, 1800);
  delay(500);
  digitalWrite(LED_PIN, LOW);
  tone(BUZZER_PIN, 1200);
  delay(500);
  noTone(BUZZER_PIN);
}
