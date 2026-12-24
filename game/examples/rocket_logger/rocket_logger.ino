// Rocket flight logger for an ESP32-C3 SuperMini.
//
// Wiring   BMP280 and MPU-6050: SDA -> GPIO 6, SCL -> GPIO 7, VCC -> 3V3, GND -> GND
//          Optional: parachute servo signal -> GPIO 4, GPS TX -> GPIO 3
// Power    LiPo cell + -> 5V, - -> GND
//
// It records 100 times a second. When it shoots up it keeps the flight, opens the parachute
// CHUTE_DELAY_MS after the highest point, and saves the flight to its own flash memory, where
// it survives losing power. After that it is ready for the next launch, which replaces the
// saved flight. Read it out either way:
//   over USB:   serial monitor, send d for the data, s for the status
//   over Wi-Fi: open the address it prints in the browser

#include <LittleFS.h>
#include <WebServer.h>
#include <WiFi.h>
#include <Wire.h>

const char* WIFI_NAME = "garage";
const char* WIFI_PASSWORD = "solderfumes";

const int SDA_PIN = 6, SCL_PIN = 7, SERVO_PIN = 4, GPS_PIN = 3;
const int BMP = 0x76, MPU = 0x68;
const uint32_t CHUTE_DELAY_MS = 0;  // from the highest point to the parachute; 0 opens it at the top
const int CLOSED = 20, OPEN = 160;  // parachute servo, in degrees
const float LAUNCH_M = 5.0;         // climbing this much within the kept samples is a launch.
                                    // Bumps and carrying it about can push hard, but not lift it that far.
const uint32_t RECORD_MS = 25000;

struct Sample {
  uint32_t ms;
  float height, ax, ay, az;
};
const int BEFORE = 150;             // the last 1.5 s are always kept, so the start isn't missed
const int MOST = BEFORE + RECORD_MS / 10;
static Sample samples[MOST];

bool flying = false, saved = false, chute = false;
int count = 0, ring = 0, climbing = 0;
uint32_t launchMs = 0, highestMs = 0, chuteMs = 0;
float ground = 0, height = 0, highest = 0, hardest = 0;
String fix = "";
WebServer server(80);

// ---- I2C

void put(int chip, int reg, int value) {
  Wire.beginTransmission(chip);
  Wire.write(reg);
  Wire.write(value);
  Wire.endTransmission();
}

bool get(int chip, int reg, uint8_t* to, int n) {
  Wire.beginTransmission(chip);
  Wire.write(reg);
  if (Wire.endTransmission(false) != 0) return false;
  if (Wire.requestFrom(chip, n) != n) return false;
  for (int i = 0; i < n; i++) to[i] = Wire.read();
  return true;
}

// ---- BMP280: pressure in pascals, using the chip's own calibration (from its datasheet)

uint16_t T1, P1;
int16_t T2, T3, P2, P3, P4, P5, P6, P7, P8, P9;

bool startBarometer() {
  uint8_t c[24], id = 0;
  if (!get(BMP, 0xD0, &id, 1) || id != 0x58 || !get(BMP, 0x88, c, 24)) return false;
  auto u = [&](int i) { return (uint16_t)(c[i] | c[i + 1] << 8); };
  T1 = u(0); T2 = u(2); T3 = u(4);
  P1 = u(6); P2 = u(8); P3 = u(10); P4 = u(12); P5 = u(14); P6 = u(16); P7 = u(18); P8 = u(20); P9 = u(22);
  put(BMP, 0xF5, 0x04);  // light filtering, shortest pause
  put(BMP, 0xF4, 0x2F);  // temperature x1, pressure x4, keep measuring
  delay(50);
  return true;
}

float pressure() {
  uint8_t d[6];
  if (!get(BMP, 0xF7, d, 6)) return NAN;
  double rawP = (d[0] << 12) | (d[1] << 4) | (d[2] >> 4);
  double rawT = (d[3] << 12) | (d[4] << 4) | (d[5] >> 4);
  double a = (rawT / 16384.0 - T1 / 1024.0) * T2;
  double b = rawT / 131072.0 - T1 / 8192.0;
  double fine = a + b * b * T3;
  double v1 = fine / 2.0 - 64000.0;
  double v2 = v1 * v1 * P6 / 32768.0 + v1 * P5 * 2.0;
  v2 = v2 / 4.0 + P4 * 65536.0;
  v1 = (P3 * v1 * v1 / 524288.0 + P2 * v1) / 524288.0;
  v1 = (1.0 + v1 / 32768.0) * P1;
  if (v1 == 0) return NAN;
  double p = (1048576.0 - rawP - v2 / 4096.0) * 6250.0 / v1;
  return p + (P9 * p * p / 2147483648.0 + p * P8 / 32768.0 + P7) / 16.0;
}

float heightNow() {
  return 44330.0 * (1.0 - pow(pressure() / ground, 0.1903));
}

// ---- MPU-6050

bool startMotion() {
  uint8_t id = 0;
  if (!get(MPU, 0x75, &id, 1)) return false;
  put(MPU, 0x6B, 0x00);  // it starts asleep
  put(MPU, 0x1C, 0x18);  // widest range, 16 g
  return true;
}

void readMotion(Sample& s) {
  uint8_t d[6] = {0};
  get(MPU, 0x3B, d, 6);
  s.ax = (int16_t)(d[0] << 8 | d[1]) / 2048.0;
  s.ay = (int16_t)(d[2] << 8 | d[3]) / 2048.0;
  s.az = (int16_t)(d[4] << 8 | d[5]) / 2048.0;
}

// ---- parachute servo

void servo(int degrees) {
  int us = map(degrees, 0, 180, 544, 2400);
  ledcWrite(SERVO_PIN, us * 16384L / 20000);
}

// ---- GPS: keeps the last known position from its text lines

void readGps() {
  static String line;
  while (Serial1.available()) {
    char c = Serial1.read();
    if (c != '\n') {
      if (line.length() < 100) line += c;
      continue;
    }
    // $GPGGA,time,lat,N,lon,E,fix,satellites,...
    if (line.substring(3, 6) == "GGA") {
      int at[8], n = 0;
      for (int i = 0; i < (int)line.length() && n < 8; i++)
        if (line[i] == ',') at[n++] = i;
      if (n == 8 && line[at[5] + 1] != '0') {
        auto angle = [&](int k, int digits) {
          String f = line.substring(at[k] + 1, at[k + 1]);
          return f.substring(0, digits).toInt() + f.substring(digits).toDouble() / 60.0;
        };
        double lat = angle(1, 2), lon = angle(3, 3);
        if (line[at[2] + 1] == 'S') lat = -lat;
        if (line[at[4] + 1] == 'W') lon = -lon;
        fix = String(lat, 6) + ", " + String(lon, 6);
      }
    }
    line = "";
  }
}

// ---- storage

void saveFlight() {
  File f = LittleFS.open("/flight.csv", "w");
  f.println("time_s,height_m,ax_g,ay_g,az_g");
  for (int i = 0; i < count; i++) {
    const Sample& s = samples[i];
    f.printf("%.2f,%.2f,%.2f,%.2f,%.2f\n", ((int32_t)(s.ms - launchMs)) / 1000.0, s.height, s.ax, s.ay, s.az);
  }
  f.close();
  File g = LittleFS.open("/summary.txt", "w");
  g.printf("Highest %.1f m, hardest push %.1f g, ", highest, hardest);
  if (chute) g.printf("parachute %.1f s after the top", (chuteMs - highestMs) / 1000.0);
  else g.print("parachute not opened");
  g.close();
}

String summary() {
  File f = LittleFS.open("/summary.txt");
  return f ? f.readString() : String("No flight saved yet");
}

const char* stateName() {
  return flying ? "recording" : saved ? "flight saved, ready for the next launch" : "ready, waiting for launch";
}

void page() {
  String h = "<h1>Rocket logger</h1><p>State: <b>" + String(stateName()) + "</b></p>";
  h += "<p>" + summary() + "</p>";
  h += "<p>Height now: " + String(height, 1) + " m</p>";
  h += "<p>Position: " + (fix == "" ? String("no GPS fix") : fix) + "</p>";
  h += "<p><a href='/flight.csv'>Download flight.csv</a></p>";
  server.send(200, "text/html", h);
}

// ---- the flight

float pushOf(const Sample& s) {
  return sqrt(s.ax * s.ax + s.ay * s.ay + s.az * s.az);
}

void waitForLaunch(const Sample& s) {
  samples[ring++ % BEFORE] = s;
  if (ring < BEFORE) return;
  const Sample& oldest = samples[ring % BEFORE];
  climbing = s.height > oldest.height + LAUNCH_M ? climbing + 1 : 0;
  if (climbing < 3) return;  // three in a row, so one bad reading isn't a launch

  // Put the kept samples in order, with heights counted from the launch pad.
  static Sample sorted[BEFORE];
  float pad = 0;
  for (int i = 0; i < BEFORE; i++) sorted[i] = samples[(ring + i) % BEFORE];
  for (int i = 0; i < 20; i++) pad += sorted[i].height / 20;
  launchMs = 0;
  highest = hardest = 0;
  for (int i = 0; i < BEFORE; i++) {
    sorted[i].height -= pad;
    float push = pushOf(sorted[i]);
    if (push > 4.0 && launchMs == 0) launchMs = sorted[i].ms;
    hardest = max(hardest, push);
  }
  if (launchMs == 0) launchMs = s.ms;
  memcpy(samples, sorted, sizeof(sorted));
  ground *= pow(1.0 - pad / 44330.0, 5.255);  // the pad is the new zero
  count = BEFORE;
  highestMs = s.ms;
  chute = false;
  flying = true;
  Serial.println("launch!");
}

void fly(const Sample& s) {
  samples[count++] = s;
  hardest = max(hardest, pushOf(s));
  if (s.height > highest) {
    highest = s.height;
    highestMs = s.ms;
  }
  // Falling for sure (a metre below the top), and long enough since the top.
  if (!chute && s.height < highest - 1.0 && s.ms - highestMs >= CHUTE_DELAY_MS) {
    chute = true;
    chuteMs = s.ms;
    servo(OPEN);
    Serial.println("parachute!");
  }
  if (count < MOST) return;
  saveFlight();
  servo(CLOSED);  // or the next parachute would be out before the launch
  flying = false;
  saved = true;
  ring = climbing = 0;
  Serial.println(summary());
}

// ----

void setup() {
  Serial.begin(115200);
  Serial1.begin(9600, SERIAL_8N1, GPS_PIN, -1);
  pinMode(LED_BUILTIN, OUTPUT);
  ledcAttach(SERVO_PIN, 50, 14);
  Wire.begin(SDA_PIN, SCL_PIN, 400000);
  bool baro = startBarometer(), motion = startMotion();
  Serial.printf("barometer %s, motion sensor %s\n", baro ? "ok" : "MISSING", motion ? "ok" : "MISSING");
  if (!LittleFS.begin(true)) Serial.println("no flash storage");
  Serial.println(summary());
  servo(CLOSED);
  for (int i = 0; i < 20; i++) {
    ground += pressure() / 20;
    delay(10);
  }
  WiFi.begin(WIFI_NAME, WIFI_PASSWORD);
  server.on("/", page);
  server.on("/flight.csv", []() {
    File f = LittleFS.open("/flight.csv");
    if (!f) return server.send(404, "text/plain", "No flight saved yet");
    server.streamFile(f, "text/csv");
  });
  Serial.println("ready");
}

void loop() {
  static uint32_t next = millis();
  static bool online = false;
  if (!online && WiFi.status() == WL_CONNECTED) {
    online = true;
    server.begin();
    Serial.printf("open http://%s/ in the browser\n", WiFi.localIP().toString().c_str());
  }
  if (online && !flying) server.handleClient();
  readGps();

  while (Serial.available()) {
    char c = Serial.read();
    if (c == 's') Serial.printf("%s. %s. Height %.1f m\n", stateName(), summary().c_str(), height);
    if (c == 'd') {
      File f = LittleFS.open("/flight.csv");
      while (f && f.available()) Serial.println(f.readStringUntil('\n'));
    }
  }

  if ((int32_t)(millis() - next) < 0) {
    delay(1);
    return;
  }
  next += 10;
  Sample s;
  s.ms = millis();
  s.height = height = heightNow();
  readMotion(s);
  if (flying) fly(s);
  else waitForLaunch(s);
  digitalWrite(LED_BUILTIN, flying || (s.ms / 100) % (saved ? 4 : 20) == 0 ? LOW : HIGH);
}
