// CODE LOCK
// Type the secret code on the keypad and the servo opens the lock for 5 seconds.
// The star (*) starts again.

#include <MakerParts.h>

// ---------- SETTINGS ----------
String CODE = "1234";

int LOCKED = 0;         // where the servo stands, in degrees
int OPEN   = 90;

// ---------- WIRING ----------
int KEYPAD_PINS[8] = {0, 1, 2, 3, 5, 6, 7, 10};    // R1 R2 R3 R4, then C1 C2 C3 C4
int SERVO_PIN = 4;

String typed = "";      // what has been typed so far

void setup() {
  Serial.begin(115200);
  keypadBegin(KEYPAD_PINS);
  moveServo(LOCKED);
}

void loop() {
  char key = keypadRead(KEYPAD_PINS);   // the key that is down, or 0

  if (key != 0) {
    if (key == '*') typed = "";
    else            typed = typed + key;
    Serial.println("typed: " + typed);

    while (keypadRead(KEYPAD_PINS) != 0) delay(10);    // wait until the key is let go

    if (typed == CODE) {
      Serial.println("open!");
      moveServo(OPEN);
      delay(5000);
      moveServo(LOCKED);
      typed = "";
    } else if (typed.length() >= CODE.length()) {
      Serial.println("wrong code");
      typed = "";
    }
  }
  delay(10);
}

// A servo reads its angle from the length of a pulse: 0.5 ms is 0 degrees, 2.4 ms is 180.
void moveServo(int degrees) {
  static bool started = false;
  if (!started) ledcAttach(SERVO_PIN, 50, 14);         // 50 pulses a second
  started = true;
  int microseconds = map(degrees, 0, 180, 544, 2400);
  ledcWrite(SERVO_PIN, microseconds * 16384L / 20000);
}
