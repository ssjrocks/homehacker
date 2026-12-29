// CAT CAMERA
// Shows live what the camera sees, on the little screen by Priya's door. She wants to see her cat Ohm eat.
// It needs a XIAO ESP32-S3 Sense and a battery, and no wires: the ready-made board "Live camera".
//
// Stand it near Ohm's bowl, so that it looks at him, and check the picture on her screen.
// Her Wi-Fi is only on when you have said yes to that job.

#include <MakerCamera.h>
#include <WebServer.h>
#include <WiFi.h>

// ---------- SETTINGS ----------
const char* WIFI_NAME     = "priya";
const char* WIFI_PASSWORD = "ohm12345";

WebServer server(80);

void setup() {
  startCamera();
  WiFi.begin(WIFI_NAME, WIFI_PASSWORD);
  server.on("/", showPage);             // the page that her screen opens
  server.on("/camera", showCamera);     // the picture in it
  server.begin();
}

void loop() {
  server.handleClient();                // answers when somebody opens the page
  sendPictures();                       // the next picture for everybody who watches
  delay(1);
}

void showPage() {
  server.send(200, "text/html", "<h1>Ohm's bowl</h1><img src='/camera'>");
}

void showCamera() {
  addViewer(server);
}
