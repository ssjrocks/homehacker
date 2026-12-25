// ROCKET TOOLS: the hard parts of the ROCKET LOGGER. You can leave this file alone.
//
// What it gives the main program:
//   startEverything()    starts the sensors, the servo, the storage and the Wi-Fi
//   readSensors()        waits for the next reading (100 a second) and fills in these three:
//     height               metres above the place where it was switched on, or above the launch pad
//     highest              the highest it has been in this flight
//     secondsSinceTop      seconds since it was there
//   launched()           true when it shoots up
//   lyingStill()         true when it hasn't moved for 1.5 seconds
//   moveServo(degrees)   turns the parachute servo
//   startRecording(), parachuteIsOut(), saveRecording()    look after the flight recording
//
// The recording survives losing power. Read it over Wi-Fi at the address it prints, or over
// USB in the serial monitor: send d for the data, s for the status.

#pragma once
#include <LittleFS.h>
#include <MakerUpdates.h>
#include <WebServer.h>
#include <WiFi.h>
#include <Wire.h>

const char* WIFI_NAME = "garage";
const char* WIFI_PASSWORD = "solderfumes";

// One reading of the sensors: the time, the height, and the push it feels in three directions.
// A push of 1 g is what you feel standing still.
struct Reading {
  uint32_t ms;
  float height, x, y, z;
};

float height = 0, highest = 0, secondsSinceTop = 0;

Reading now;                        // the newest reading
const int BEFORE = 150;             // readings kept from before the launch: 1.5 seconds
const int MOST = BEFORE + 2500;     // room for a flight of 25 seconds
Reading readings[MOST];
int count = 0;                      // how many readings are in there
bool recording = false, saved = false;

float ground = 0;                   // air pressure at height zero
uint32_t launchMs = 0, highestMs = 0, chuteMs = 0;
char place[32] = "";                // where the GPS says it is
WebServer server(80);


// ---------- talking to the sensors ----------

const int BMP = 0x76, MPU = 0x68;  // their addresses on the two wires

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


// ---------- BMP280: air pressure, worked out as its datasheet says ----------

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


// ---------- MPU-6050: motion ----------

bool startMotion() {
  uint8_t id = 0;
  if (!get(MPU, 0x75, &id, 1)) return false;
  put(MPU, 0x6B, 0x00);  // it starts asleep
  put(MPU, 0x1C, 0x18);  // widest range, 16 g
  return true;
}

void readMotion(Reading& r) {
  uint8_t d[6] = {0};
  get(MPU, 0x3B, d, 6);
  r.x = (int16_t)(d[0] << 8 | d[1]) / 2048.0;
  r.y = (int16_t)(d[2] << 8 | d[3]) / 2048.0;
  r.z = (int16_t)(d[4] << 8 | d[5]) / 2048.0;
}


// ---------- servo ----------

void moveServo(int degrees) {
  int us = map(degrees, 0, 180, 544, 2400);  // a servo reads its angle from the length of a pulse
  ledcWrite(SERVO_PIN, us * 16384L / 20000);
}


// ---------- GPS: finds the place in the lines of text it sends ----------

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
        snprintf(place, sizeof(place), "%.6f, %.6f", lat, lon);
      }
    }
    line = "";
  }
}


// ---------- is it lying still? ----------

Reading rest;              // how it was when it last stopped moving
uint32_t restSince = 0;
int different = 0;

void watchForMovement() {
  bool pushed = fabs(now.x - rest.x) + fabs(now.y - rest.y) + fabs(now.z - rest.z) > 0.3;
  bool rose = fabs(now.height - rest.height) > 1.0;
  different = pushed || rose ? different + 1 : 0;
  if (different >= 5) {    // five in a row, so one bad reading doesn't count
    rest = now;
    restSince = now.ms;
    different = 0;
  }
  rest.height += (now.height - rest.height) * 0.001;  // the weather changes the air pressure slowly
}

bool lyingStill() {
  return now.ms - restSince >= 1500;
}


// ---------- the recording ----------

// Climbing 5 metres within 1.5 seconds is a launch. Carrying or bumping the rocket can't do that.
bool launched() {
  static int climbing = 0;
  if (count < BEFORE) return false;
  climbing = now.height > readings[count % BEFORE].height + 5.0 ? climbing + 1 : 0;
  if (climbing < 3) return false;
  climbing = 0;
  return true;
}

float pushOf(const Reading& r) {
  return sqrt(r.x * r.x + r.y * r.y + r.z * r.z);
}

void startRecording() {
  // Until now the newest reading replaced the oldest. Put them in order.
  static Reading sorted[BEFORE];
  for (int i = 0; i < BEFORE; i++) sorted[i] = readings[(count + i) % BEFORE];
  float pad = 0;
  for (int i = 0; i < 20; i++) pad += sorted[i].height / 20;
  launchMs = 0;
  for (int i = 0; i < BEFORE; i++) {
    sorted[i].height -= pad;  // count heights from the launch pad
    readings[i] = sorted[i];
    if (launchMs == 0 && pushOf(sorted[i]) > 4.0) launchMs = sorted[i].ms;
  }
  if (launchMs == 0) launchMs = now.ms;
  ground *= pow(1.0 - pad / 44330.0, 5.255);
  height = highest = now.height - pad;
  highestMs = now.ms;
  secondsSinceTop = 0;
  chuteMs = 0;
  count = BEFORE;
  recording = true;
  Serial.println("launch!");
}

void parachuteIsOut() {
  chuteMs = now.ms;
  Serial.println("parachute!");
}

String summary() {
  File f = LittleFS.open("/summary.txt");
  return f ? f.readString() : String("No flight saved yet");
}

void saveRecording() {
  float hardest = 0;
  File f = LittleFS.open("/flight.csv", "w");
  f.println("time_s,height_m,ax_g,ay_g,az_g");
  for (int i = 0; i < count; i++) {
    const Reading& r = readings[i];
    hardest = max(hardest, pushOf(r));
    f.printf("%.2f,%.2f,%.2f,%.2f,%.2f\n", (int32_t)(r.ms - launchMs) / 1000.0, r.height, r.x, r.y, r.z);
  }
  f.close();
  File g = LittleFS.open("/summary.txt", "w");
  g.printf("Highest %.1f m, hardest push %.1f g, parachute %.1f s after the top", highest, hardest, (chuteMs - highestMs) / 1000.0);
  g.close();
  recording = false;
  saved = true;
  count = 0;
  Serial.println(summary());
}


// ---------- the web page and the serial monitor ----------

const char* status() {
  return recording ? "flying" : saved ? "flight saved, ready for the next launch" : "ready, waiting for launch";
}

void page() {
  String h = "<meta http-equiv='refresh' content='1'>";    // "load me again in 1 second"
  h += "<h1>Rocket logger</h1><p>State: <b>" + String(status()) + "</b></p>";
  h += "<p>Height now: <b>" + String(height, 1) + " m</b></p>";
  if (recording) h += "<p>Highest so far: <b>" + String(highest, 1) + " m</b></p>";
  else h += "<p>Last flight: " + summary() + "</p>";
  h += "<p>Position: " + String(place[0] ? place : "no GPS fix") + "</p>";
  if (!recording) h += "<p><a href='/flight.csv'>Download flight.csv</a></p>";
  server.send(200, "text/html", h);
}

void sendRecording() {
  File f;
  if (!recording) f = LittleFS.open("/flight.csv");
  if (f) server.streamFile(f, "text/csv");
  else server.send(404, "text/plain", recording ? "It is still flying" : "No flight saved yet");
}

// The page has a task of its own: a second loop() that runs next to the first. So it also answers
// during a flight, and when the signal is bad only the page has to wait, never the parachute.
void webLoop(void*) {
  while (WiFi.status() != WL_CONNECTED) delay(50);
  server.begin();
  Serial.printf("open http://%s/ in the browser\n", WiFi.localIP().toString().c_str());
  while (true) {
    server.handleClient();
    delay(5);
  }
}

void answerSerial() {
  while (Serial.available()) {
    char c = Serial.read();
    if (c == 's') Serial.printf("%s. %s. Height %.1f m\n", status(), summary().c_str(), height);
    if (c == 'd') {
      File f = LittleFS.open("/flight.csv");
      while (f && f.available()) Serial.println(f.readStringUntil('\n'));
    }
  }
}


// ---------- start, and one reading ----------

void startEverything() {
  Serial.begin(115200);
  Serial1.begin(9600, SERIAL_8N1, GPS_PIN, -1);
  pinMode(LED_BUILTIN, OUTPUT);
  ledcAttach(SERVO_PIN, 50, 14);
  Wire.begin(SDA_PIN, SCL_PIN, 400000);
  bool barometer = startBarometer(), motion = startMotion();
  Serial.printf("barometer %s, motion sensor %s\n", barometer ? "ok" : "MISSING", motion ? "ok" : "MISSING");
  if (!LittleFS.begin(true)) Serial.println("no flash storage");
  Serial.println(summary());
  for (int i = 0; i < 20; i++) {
    ground += pressure() / 20;
    delay(10);
  }
  WiFi.begin(WIFI_NAME, WIFI_PASSWORD);
  allowUpdates();  // from now on new sketches can come over Wi-Fi
  server.on("/", page);
  server.on("/flight.csv", sendRecording);
  xTaskCreate(webLoop, "web", 8192, NULL, 1, NULL);
  Serial.println("ready");
}

void readSensors() {
  static uint32_t next = millis();
  readGps();
  if (!recording) answerSerial();
  while ((int32_t)(millis() - next) < 0) delay(1);
  next += 10;
  if ((int32_t)(millis() - next) > 100) next = millis();  // it was busy saving or sending: don't rush to catch up

  now.ms = millis();
  now.height = height = 44330.0 * (1.0 - pow(pressure() / ground, 0.1903));
  readMotion(now);
  watchForMovement();
  if (recording) {
    if (count < MOST) readings[count++] = now;
    if (height > highest) {
      highest = height;
      highestMs = now.ms;
    }
    secondsSinceTop = (now.ms - highestMs) / 1000.0;
  } else {
    readings[count++ % BEFORE] = now;
    if (count >= 2 * BEFORE) count -= BEFORE;  // keeps its place in the ring, and stays small
  }
  // The blue light: on while recording, quick blinks when a flight is saved, slow ones while waiting.
  digitalWrite(LED_BUILTIN, recording || (now.ms / 100) % (saved ? 4 : 20) == 0 ? LOW : HIGH);
}
