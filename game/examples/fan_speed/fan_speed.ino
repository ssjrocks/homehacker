// FAN
// A knob sets how fast a motor turns.
//
// A pin is far too weak for a motor. So the pin works a MOSFET, and the MOSFET switches the motor.
// The diode catches the kick a motor gives when it is switched off.

// ---------- WIRING ----------
int KNOB_PIN  = 1;      // middle pin of the potentiometer
int MOTOR_PIN = 4;      // MOSFET, G pin

void setup() {
  Serial.begin(115200);
}

void loop() {
  int knob  = analogRead(KNOB_PIN);     // 0 to 4095
  int speed = knob / 16;                // 0 to 255
  analogWrite(MOTOR_PIN, speed);        // switches on and off very fast: 255 is always on

  Serial.print("speed:");
  Serial.println(speed);
  delay(50);
}
