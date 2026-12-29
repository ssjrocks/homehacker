// SMART GARAGE
// A web page with switches for the light, the door and the blind of the garage.
// It also counts how often somebody rang at the front door.
//
// Upload it, wait a few seconds, and open the Browser: your board is under Devices.

#include <MakerUpdates.h>
#include <WebServer.h>
#include <WiFi.h>

// ---------- SETTINGS ----------
const char* WIFI_NAME     = "garage";
const char* WIFI_PASSWORD = "solderfumes";

// ---------- WIRING ----------
int LIGHT_PIN = 4;      // home box, LIGHT
int DOOR_PIN  = 3;      // home box, DOOR
int BLIND_PIN = 1;      // home box, BLIND
int BELL_PIN  = 0;      // home box, BELL

WebServer server(80);
bool lightOn   = true;
bool doorShut  = false;
bool blindDown = false;
bool ringing   = false;
int  rings     = 0;

void setup() {
  Serial.begin(115200);
  pinMode(LIGHT_PIN, OUTPUT);
  pinMode(DOOR_PIN, OUTPUT);
  pinMode(BLIND_PIN, OUTPUT);
  pinMode(BELL_PIN, INPUT);
  setPins();

  WiFi.begin(WIFI_NAME, WIFI_PASSWORD);
  while (WiFi.status() != WL_CONNECTED) delay(100);
  Serial.print("Open http://");
  Serial.println(WiFi.localIP());
  allowUpdates();       // from now on Sketchbook can upload over Wi-Fi, without the cable

  // Which page calls which function:
  server.on("/",      showPage);
  server.on("/light", switchLight);
  server.on("/door",  moveDoor);
  server.on("/blind", moveBlind);
  server.begin();
}

void loop() {
  server.handleClient();                // answers when somebody opens a page

  bool bell = digitalRead(BELL_PIN);
  if (bell && !ringing) {               // it only just started to ring
    rings = rings + 1;
    Serial.println("Somebody is at the door!");
  }
  ringing = bell;
  delay(1);
}

void switchLight() { lightOn   = !lightOn;   setPins(); showPage(); }
void moveDoor()    { doorShut  = !doorShut;  setPins(); showPage(); }
void moveBlind()   { blindDown = !blindDown; setPins(); showPage(); }

void setPins() {
  digitalWrite(LIGHT_PIN, lightOn);
  digitalWrite(DOOR_PIN,  doorShut);
  digitalWrite(BLIND_PIN, blindDown);
}

void showPage() {
  String page = "<h1>My garage</h1>";
  if (lightOn)   page += "<p>The light is on. <a href='/light'>Turn it off</a></p>";
  else           page += "<p>The light is off. <a href='/light'>Turn it on</a></p>";
  if (doorShut)  page += "<p>The door is shut. <a href='/door'>Open it</a></p>";
  else           page += "<p>The door is open. <a href='/door'>Shut it</a></p>";
  if (blindDown) page += "<p>The blind is down. <a href='/blind'>Pull it up</a></p>";
  else           page += "<p>The blind is up. <a href='/blind'>Let it down</a></p>";
  page += "<p>The bell rang " + String(rings) + " times.</p>";
  server.send(200, "text/html", page);
}
