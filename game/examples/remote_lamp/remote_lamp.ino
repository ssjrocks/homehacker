// REMOTE LAMP
// The transmitter's stick makes a lamp brighter. It shows how a sketch reads a receiver.
//
// A receiver sends a short pulse on each of its channels, 50 times a second. Its length says where
// the stick is: 1000 microseconds is one end, 1500 the middle, 2000 the other end.

// ---------- WIRING ----------
int STICK_PIN = 4;                 // the receiver's CH2: W and S
int LAMP_PIN  = 3;                 // an LED with a resistor of 220 ohms

void setup() {
  Serial.begin(115200);
  pinMode(STICK_PIN, INPUT);
  pinMode(LAMP_PIN, OUTPUT);
}

void loop() {
  long pulse = pulseIn(STICK_PIN, HIGH, 30000);   // waits for one, but not longer than 0.03 s

  if (pulse == 0) {
    Serial.println("No pulses. Is the transmitter on?");
    analogWrite(LAMP_PIN, 0);
    delay(500);
    return;
  }

  int percent = map(pulse, 1000, 2000, -100, 100);
  Serial.println(percent);
  analogWrite(LAMP_PIN, constrain(percent, 0, 100) * 255 / 100);
}
