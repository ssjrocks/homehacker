// Exercises what the game relies on: GPIO, ADC, PWM, I2C, flash storage and Wi-Fi.
#include <WiFi.h>
#include <WebServer.h>
#include <Wire.h>
#include <LittleFS.h>

#if CONFIG_IDF_TARGET_ESP32C3
const int LED = 2, POT = 0, BTN = 3, PWM = 4, SDA_PIN = 8, SCL_PIN = 9, GPS = 10;
#define GpsSerial Serial1
#elif CONFIG_IDF_TARGET_ESP32C6 || CONFIG_IDF_TARGET_ESP32S3
const int LED = 2, POT = 1, BTN = 3, PWM = 4, SDA_PIN = 6, SCL_PIN = 7, GPS = 10;
#define GpsSerial Serial1
#else
const int LED = 2, POT = 34, BTN = 4, PWM = 18, SDA_PIN = 21, SCL_PIN = 22, GPS = 16;
#define GpsSerial Serial1
#endif

WebServer server(80);
bool served = false;

void setup() {
  Serial.begin(115200);
  GpsSerial.begin(9600, SERIAL_8N1, GPS);  // listens only: no transmit pin
  pinMode(LED, OUTPUT);
  pinMode(BTN, INPUT_PULLUP);
  ledcAttach(PWM, 50, 14);
  ledcWrite(PWM, 1229);  // 1.5 ms at 50 Hz
  Wire.begin(SDA_PIN, SCL_PIN);
  Wire.beginTransmission(0x76);
  Wire.write(0xD0);
  int err = Wire.endTransmission(false);
  Wire.requestFrom(0x76, 1);
  Serial.printf("i2c err=%d id=0x%02x\n", err, Wire.available() ? Wire.read() : 0);
  Serial.printf("fs=%d\n", LittleFS.begin(true));
  File f = LittleFS.open("/boots.txt", "a");
  f.println("boot");
  f.close();
  Serial.printf("boots.txt size=%u\n", (unsigned)LittleFS.open("/boots.txt").size());
  WiFi.begin("garage", "solderfumes");
}

void loop() {
  static uint32_t last = 0;
  static bool up = false;
  if (!up && WiFi.status() == WL_CONNECTED) {
    up = true;
    Serial.printf("wifi ip=%s at %lu ms\n", WiFi.localIP().toString().c_str(), millis());
    server.on("/", []() { server.send(200, "text/html", "<h1>hello from the bench</h1>"); });
    server.begin();
  }
  if (up) server.handleClient();
  if (GpsSerial.available()) Serial.println("heard " + GpsSerial.readStringUntil('\n'));
  if (millis() - last >= 500) {
    last += 500;
    digitalWrite(LED, !digitalRead(LED));
    Serial.printf("t=%lu adc=%d btn=%d\n", millis(), analogReadMilliVolts(POT), digitalRead(BTN));
  }
  delay(1);
}
