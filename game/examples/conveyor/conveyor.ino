// CONVEYOR BELT
// The belt runs until something arrives at its end. There it waits until you have taken it away.
//
// Try it: put a few paper cups on the belt, one behind the other.

// ---------- SETTINGS ----------
int SPEED  = 200;     // how fast it runs, 0 to 255
int CLEAR  = 700;     // so long, in milliseconds, the end must be free before it runs on

// ---------- WIRING ----------
int BELT_PIN = 3;     // motor driver, IN1
int EYE_PIN  = 4;     // infrared eye, OUT: LOW while it sees something

int count = 0;        // how many things have arrived

void setup() {
  Serial.begin(115200);
  pinMode(BELT_PIN, OUTPUT);
  pinMode(EYE_PIN, INPUT_PULLUP);
}

void loop() {
  analogWrite(BELT_PIN, SPEED);

  if (digitalRead(EYE_PIN) == LOW) {
    analogWrite(BELT_PIN, 0);
    count = count + 1;
    Serial.print("Arrived: ");
    Serial.println(count);
    waitUntilTaken();
  }
}

void waitUntilTaken() {
  unsigned long lastSeen = millis();
  while (millis() - lastSeen < CLEAR) {
    if (digitalRead(EYE_PIN) == LOW) {
      lastSeen = millis();
    }
    delay(5);
  }
}
