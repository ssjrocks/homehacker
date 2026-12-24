// Says what a pin with a pull-up and one with a pull-down read, for wires that come and go.
void setup() {
  Serial.begin(115200);
  pinMode(4, INPUT_PULLUP);
  pinMode(5, INPUT_PULLDOWN);
}

void loop() {
  Serial.println(digitalRead(4) * 10 + digitalRead(5));
  delay(20);
}
