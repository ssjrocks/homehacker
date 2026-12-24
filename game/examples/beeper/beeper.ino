// Beeps while the button is held; the knob sets the pitch.
// Wiring: button GPIO 4 to GND, potentiometer middle pin to GPIO 1, buzzer GPIO 3 to GND.
// Open the plotter to watch the knob and the button.

const int BUTTON = 4, KNOB = 1, BUZZER = 3;

void setup() {
  Serial.begin(115200);
  pinMode(BUTTON, INPUT_PULLUP);
  pinMode(LED_BUILTIN, OUTPUT);
}

void loop() {
  int mv = analogReadMilliVolts(KNOB);
  int hz = map(mv, 0, 3100, 200, 2500);
  bool pressed = digitalRead(BUTTON) == LOW;
  if (pressed) tone(BUZZER, hz);
  else noTone(BUZZER);
  digitalWrite(LED_BUILTIN, pressed ? LOW : HIGH);
  Serial.printf("knob_mV:%d,hz:%d\n", mv, pressed ? hz : 0);
  delay(50);
}
