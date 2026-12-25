// ROCKET LORA
// Radios the height of the rocket down with a LoRa module. That reaches for kilometres, so it still
// works where Wi-Fi and the small radios have long gone silent.
//
// Lay out "Rocket logger with LoRa". The other board is "Ground station with LoRa", and runs the
// sketch ground_lora.

#include <MakerParts.h>
#include <MakerLora.h>

// ---------- SETTINGS ----------
int HATCH_CLOSED = 20;      // where the parachute servo stands, in degrees
int HATCH_OPEN   = 160;

// ---------- WIRING ----------
int SERVO_PIN = 4;          // parachute servo
int SDA_PIN   = 6;          // height and motion sensors
int SCL_PIN   = 7;
int CS_PIN    = 5;          // LoRa radio
int RST_PIN   = 10;
int SCK_PIN   = 1;
int MISO_PIN  = 0;
int MOSI_PIN  = 3;

bool flying = false;
float highest = 0;          // metres

void setup() {
  Serial.begin(115200);
  Wire.begin(SDA_PIN, SCL_PIN);
  moveServo(HATCH_CLOSED);
  SPI.begin(SCK_PIN, MISO_PIN, MOSI_PIN);
  if (loraBegin(CS_PIN, RST_PIN)) Serial.println("Radio ready");
  else                            Serial.println("No radio? Check the wires");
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

  // The radio is slow, and the parachute can't wait for it. So it only sends 3 times a second.
  static unsigned long lastTime = 0;
  if (millis() - lastTime > 300) {
    lastTime = millis();
    loraSend(String(height, 1));        // for example "23.4"
  }
  delay(20);
}

// A servo reads its angle from the length of a pulse: 0.5 ms is 0 degrees, 2.4 ms is 180.
void moveServo(int degrees) {
  static bool started = false;
  if (!started) ledcAttach(SERVO_PIN, 50, 14);         // 50 pulses a second
  started = true;
  int microseconds = map(degrees, 0, 180, 544, 2400);
  ledcWrite(SERVO_PIN, microseconds * 16384L / 20000);
}
