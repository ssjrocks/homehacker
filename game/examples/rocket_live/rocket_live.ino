// ROCKET LIVE
// Shows the height of the rocket on your laptop while it flies.
//
// Use the wiring of the rocket logger. Upload this, put the board in the rocket, and open the
// Browser on the laptop: the rocket is under Devices. The page loads itself again every second.
//
// Does the signal break off on the way up? Put an outdoor access point in the field.

#include <MakerParts.h>
#include <MakerUpdates.h>
#include <WebServer.h>
#include <WiFi.h>

// ---------- SETTINGS ----------
const char* WIFI_NAME     = "garage";
const char* WIFI_PASSWORD = "solderfumes";

int HATCH_CLOSED = 20;      // where the parachute servo stands, in degrees
int HATCH_OPEN   = 160;

// ---------- WIRING ----------
int SERVO_PIN = 4;          // parachute servo
int SDA_PIN   = 6;          // height and motion sensors
int SCL_PIN   = 7;

WebServer server(80);
bool flying = false;
float height = 0;           // metres
float highest = 0;          // of this flight, or the last one
float hardest = 0;          // the hardest push, in g

void setup() {
  Serial.begin(115200);
  Wire.begin(SDA_PIN, SCL_PIN);
  moveServo(HATCH_CLOSED);

  WiFi.begin(WIFI_NAME, WIFI_PASSWORD);   // it joins by itself, and again after it was out of reach
  allowUpdates();                         // from now on Sketchbook can upload over Wi-Fi
  server.on("/", showPage);
  server.begin();
}

void loop() {
  height  = heightMeters();
  hardest = max(hardest, pushG());

  if (!flying && height > 5) {            // off it goes
    flying = true;
    highest = 0;
  }
  if (flying) {
    highest = max(highest, height);
    if (height < highest - 1) moveServo(HATCH_OPEN);      // it was up, and now it falls
    if (height < 2) {                     // back on the ground, ready for the next launch
      flying = false;
      moveServo(HATCH_CLOSED);
    }
  }

  server.handleClient();    // answers when the laptop asks for the page
  delay(10);
}

void showPage() {
  String page = "<meta http-equiv='refresh' content='1'>";    // "load me again in 1 second"
  page += "<h1>Height " + String(height, 1) + " m</h1>";
  page += "<p>Highest: <b>" + String(highest, 1) + " m</b></p>";
  page += "<p>Hardest push: <b>" + String(hardest, 1) + " g</b></p>";
  page += "<p>Signal: " + String(WiFi.RSSI()) + " dBm</p>";
  server.send(200, "text/html", page);
}

// A servo reads its angle from the length of a pulse: 0.5 ms is 0 degrees, 2.4 ms is 180.
void moveServo(int degrees) {
  static bool started = false;
  if (!started) ledcAttach(SERVO_PIN, 50, 14);         // 50 pulses a second
  started = true;
  int microseconds = map(degrees, 0, 180, 544, 2400);
  ledcWrite(SERVO_PIN, microseconds * 16384L / 20000);
}
