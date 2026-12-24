// PARKING SENSOR
// Beeps faster when something comes closer, like the one in a car.
//
// Try it: hold the mouse on the distance sensor to put your hand in front of it.

#include <MakerParts.h>

// ---------- SETTINGS ----------
int FAR   = 100;      // no beeps when it is further away than this, in centimetres
int PITCH = 2000;     // a bigger number is a higher beep

// ---------- WIRING ----------
int TRIG_PIN   = 5;   // distance sensor, TRIG
int ECHO_PIN   = 6;   // distance sensor, ECHO
int BUZZER_PIN = 3;

void setup() {
  Serial.begin(115200);
}

void loop() {
  float distance = distanceCm(TRIG_PIN, ECHO_PIN);
  Serial.print("cm:");
  Serial.println(distance);

  if (distance < FAR) {
    tone(BUZZER_PIN, PITCH, 40);        // a short beep
    delay(50 + distance * 5);           // closer by: a shorter wait
  } else {
    delay(200);
  }
}
