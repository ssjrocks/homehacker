#include <Wire.h>
void setup() {
  Serial.begin(115200);
  pinMode(13, OUTPUT);
  pinMode(2, INPUT_PULLUP);
  // 50 Hz, 1.5 ms servo pulse on D9 from Timer1.
  pinMode(9, OUTPUT);
  TCCR1A = _BV(COM1A1) | _BV(WGM11);
  TCCR1B = _BV(WGM13) | _BV(WGM12) | _BV(CS11);
  ICR1 = 39999;
  OCR1A = 3000;
  analogWrite(5, 64);
  Wire.begin();
  Wire.beginTransmission(0x76);
  Wire.write(0xD0);
  int err = Wire.endTransmission(false);
  Wire.requestFrom(0x76, 1);
  Serial.print("i2c err="); Serial.print(err);
  Serial.print(" id=0x"); Serial.println(Wire.available() ? Wire.read() : 0, HEX);
}
void loop() {
  digitalWrite(13, !digitalRead(13));
  Serial.print("t="); Serial.print(millis());
  Serial.print(" adc="); Serial.print(analogRead(A0));
  Serial.print(" btn="); Serial.println(digitalRead(2));
  delay(500);
}
