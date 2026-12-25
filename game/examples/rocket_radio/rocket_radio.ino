// ROCKET RADIO
// Radios the height of the rocket straight to a second board, the ground station.
// It needs no Wi-Fi network, so it works anywhere.
//
// Use the wiring of the rocket logger. The other board is "Ground station" under Ready-made
// boards, and runs the sketch ground_station.

#include <MakerParts.h>
#include <MakerRadio.h>

// ---------- SETTINGS ----------
int HATCH_CLOSED = 20;      // where the parachute servo stands, in degrees
int HATCH_OPEN   = 160;

// ---------- WIRING ----------
int SERVO_PIN = 4;          // parachute servo
int SDA_PIN   = 6;          // height and motion sensors
int SCL_PIN   = 7;

bool flying = false;
float highest = 0;          // metres

void setup() {
  Serial.begin(115200);
  Wire.begin(SDA_PIN, SCL_PIN);
  moveServo(HATCH_CLOSED);
  radioBegin();
}

void loop() {
  float height = heightMeters();

  if (!flying && height > 5) {            // off it goes
    flying = true;
    highest = 0;
  }
  if (flying) {
    highest = max(highest, height);
    if (height < highest - 1) moveServo(HATCH_OPEN);      // it was up, and now it falls
    if (height < 2) {                     // back on the ground, ready for the next launch
      flying = false;
      moveServo(HATCH_CLOSED);
    }
  }

  radioSend(String(height, 1));     // for example "23.4"
  delay(100);
}

// A servo reads its angle from the length of a pulse: 0.5 ms is 0 degrees, 2.4 ms is 180.
void moveServo(int degrees) {
  static bool started = false;
  if (!started) ledcAttach(SERVO_PIN, 50, 14);         // 50 pulses a second
  started = true;
  int microseconds = map(degrees, 0, 180, 544, 2400);
  ledcWrite(SERVO_PIN, microseconds * 16384L / 20000);
}
