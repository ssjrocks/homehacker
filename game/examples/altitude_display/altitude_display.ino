// ALTITUDE DISPLAY
// Shows live how high the rocket is, on four 7-segment digits and on a web page.
//
// The rocket sends its height by radio. It flies with the board "Flight computer" from the
// Ready-made boards, which runs the sketch flight_computer.
//
// What the digits show, in metres:
//   ----              no message from the rocket yet
//   a number          how high it is now. On the launch pad that is about 0.0
//   it blinks         the highest it got: it has landed, or its radio went silent
//
// The web page: open the Browser on the laptop, this board is under Devices. The rocket itself
// soon flies out of the Wi-Fi's reach. Its radio reaches much further, and this board passes on
// what it hears.
//
// The part that lights the digits is in digits.h, in the same folder.

#include <MakerNrf.h>
#include <MakerUpdates.h>
#include <WebServer.h>
#include <WiFi.h>

// ---------- SETTINGS ----------
const char* WIFI_NAME     = "garage";
const char* WIFI_PASSWORD = "solderfumes";

// ---------- WIRING ----------
int SER_PIN   = 4;      // the two 74HC595 chips that light the digits
int SRCLK_PIN = 6;
int RCLK_PIN  = 2;
int CE_PIN    = 10;     // nRF24 radio
int CSN_PIN   = 5;
int SCK_PIN   = 1;
int MISO_PIN  = 0;
int MOSI_PIN  = 3;

#include "digits.h"

WebServer server(80);
char news[16] = "";             // what the rocket is doing: ready, up, down, parachute, landed
float height = 0;               // metres
float highest = 0;
unsigned long lastTime = 0;     // when the last message came. 0: there was none yet
bool silent = true;             // no message for 2 seconds

void setup() {
  Serial.begin(115200);
  startDigits();
  SPI.begin(SCK_PIN, MISO_PIN, MOSI_PIN);
  if (nrfBegin(CE_PIN, CSN_PIN)) Serial.println("Radio ready");
  else                           Serial.println("No radio? Check the wires");

  WiFi.begin(WIFI_NAME, WIFI_PASSWORD);   // it joins by itself. Without Wi-Fi the digits still work
  allowUpdates();                         // from now on Sketchbook can upload over Wi-Fi
  server.on("/", showPage);
  server.begin();
}

void loop() {
  listen();
  lightUp();
  server.handleClient();    // answers when the laptop asks for the page
  delay(5);
}

// Takes the messages that came in. One looks like this:  up 123.4 123.9
void listen() {
  String text;
  while (nrfReceive(text)) {
    sscanf(text.c_str(), "%15s %f %f", news, &height, &highest);    // takes it apart
    lastTime = millis();
    Serial.println("height:" + String(height, 1));                  // for the plotter
  }
  silent = lastTime == 0 || millis() - lastTime > 2000;
}

// Chooses what the digits show.
void lightUp() {
  bool landed = String(news) == "landed";

  if (lastTime == 0) showDashes();
  else if (landed || silent) {
    if (millis() % 1000 < 700) showNumber(highest);     // on for 0.7 seconds, off for 0.3
    else                       showNothing();
  }
  else showNumber(height);
}

void showPage() {
  String page = "<meta http-equiv='refresh' content='1'>";    // "load me again in 1 second"
  page += "<title>Rocket</title>";
  if (lastTime == 0) {
    page += "<h1>Waiting for the rocket</h1>";
    page += "<p>No message yet. Is its red light on?</p>";
  }
  else {
    page += "<h1>Height " + String(height, 1) + " m</h1>";
    page += "<p>Highest: <b>" + String(highest, 1) + " m</b></p>";
    page += "<p>The rocket says: <b>" + String(news) + "</b></p>";
    page += "<p>Last message: " + String((millis() - lastTime) / 1000.0, 1) + " s ago";
    if (silent) page += " <b>No signal!</b>";
    page += "</p>";
  }
  server.send(200, "text/html", page);
}
