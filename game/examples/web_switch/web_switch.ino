// WEB SWITCH
// Turns an LED on and off from a web page. Use the same wiring as blink.
//
// Upload it, wait a few seconds, and open the Browser: your board is under Devices.

#include <MakerUpdates.h>
#include <WebServer.h>
#include <WiFi.h>

// ---------- SETTINGS ----------
const char* WIFI_NAME     = "garage";
const char* WIFI_PASSWORD = "solderfumes";

// ---------- WIRING ----------
int LED_PIN = 4;        // through a 220 ohm resistor to the LED

WebServer server(80);
bool on = false;

void setup() {
  Serial.begin(115200);
  pinMode(LED_PIN, OUTPUT);

  WiFi.begin(WIFI_NAME, WIFI_PASSWORD);
  while (WiFi.status() != WL_CONNECTED) delay(100);
  Serial.print("Open http://");
  Serial.println(WiFi.localIP());
  allowUpdates();       // from now on Sketchbook can upload over Wi-Fi, without the cable

  // Which page calls which function:
  server.on("/",    showPage);
  server.on("/on",  turnOn);
  server.on("/off", turnOff);
  server.begin();
}

void loop() {
  server.handleClient();                // answers when somebody opens a page
  delay(1);
}

void turnOn() {
  on = true;
  digitalWrite(LED_PIN, HIGH);
  showPage();
}

void turnOff() {
  on = false;
  digitalWrite(LED_PIN, LOW);
  showPage();
}

void showPage() {
  String page = "<h1>My LED</h1>";
  if (on) page += "<p>It is on. <a href='/off'>Turn it off</a></p>";
  else    page += "<p>It is off. <a href='/on'>Turn it on</a></p>";
  server.send(200, "text/html", page);
}
