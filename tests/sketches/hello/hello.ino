// Says hello, and blinks a pin that every board has.
#ifdef D3
const int LED = D3;
#else
const int LED = 4;
#endif
int n = 0;
void setup() {
  Serial.begin(115200);
  pinMode(LED, OUTPUT);
}
void loop() {
  digitalWrite(LED, n % 2);
  Serial.print("hello ");
  Serial.println(n++);
  delay(200);
}
