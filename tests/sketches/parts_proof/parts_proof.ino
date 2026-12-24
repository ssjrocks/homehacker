// Reads and writes every part that talks to a chip, through the library the game ships.
#include <MakerParts.h>

#if CONFIG_IDF_TARGET_ESP32S3
const int TRIG = 4, ECHO = 5, DHT = 6, STRIP = 7, SDA_PIN = 8, SCL_PIN = 9, CLK = 10, DT = 11;
#elif CONFIG_IDF_TARGET_ESP32C6
const int TRIG = 4, ECHO = 5, DHT = 6, STRIP = 7, SDA_PIN = 0, SCL_PIN = 1, CLK = 10, DT = 11;
#elif CONFIG_IDF_TARGET_ESP32C3
const int TRIG = 4, ECHO = 3, DHT = 2, STRIP = 1, SDA_PIN = 8, SCL_PIN = 9, CLK = 6, DT = 7;
#elif defined(ESP32)
const int TRIG = 13, ECHO = 14, DHT = 27, STRIP = 26, SDA_PIN = 21, SCL_PIN = 22, CLK = 18, DT = 19;
#else
const int TRIG = 2, ECHO = 3, DHT = 4, STRIP = 5, CLK = 6, DT = 7;
#endif

uint32_t leds[8];
int knob = 0;

void setup() {
  Serial.begin(115200);
#ifdef ESP32
  Wire.begin(SDA_PIN, SCL_PIN);
#else
  Wire.begin();
#endif
  knobBegin(CLK, DT);
  for (int i = 0; i < 8; i++) leds[i] = color(i * 30, 255 - i * 30, i);
  showStrip(STRIP, leds, 8);
#ifdef RGB_BUILTIN
  digitalWrite(LED_BUILTIN, HIGH);
#endif
  lcdBegin();
  lcdPrint(0, "Hello bench");
  delay(300);
  float t = 0, h = 0;
  bool ok = readDHT22(DHT, t, h);
  Serial.print("dht "); Serial.print(ok); Serial.print(' '); Serial.print(t); Serial.print(' '); Serial.println(h);
  ok = readSHT31(t, h);
  Serial.print("sht "); Serial.print(ok); Serial.print(' '); Serial.print(t); Serial.print(' '); Serial.println(h);
  Serial.print("cm "); Serial.println(distanceCm(TRIG, ECHO));
  Serial.print("lux "); Serial.println(lightLux());
  Serial.print("north "); Serial.println(compassDegrees());
  Serial.print("object "); Serial.println(objectTemperature());
  Serial.print("adc "); Serial.println(adcVolts(2), 3);
  Serial.print("amps "); Serial.print(milliAmps()); Serial.print(' '); Serial.println(busVolts());
  ClockTime c = readClock();
  Serial.print("clock "); Serial.print(c.year); Serial.print(' '); Serial.print(c.hour); Serial.print(' '); Serial.println(c.minute);
  Serial.println("done");
}

void loop() {
  int d = knobTurned(CLK, DT);
  if (d) {
    knob += d;
    Serial.print("knob "); Serial.println(knob);
  }
}
