// LIVE CAMERA
// Shows what the camera sees on a web page. It needs a XIAO ESP32-S3 Sense, and no wires.
//
// Upload it, wait a few seconds, and open the Browser: your board is under Devices.
// With a battery on 5V and GND it works anywhere in reach of the Wi-Fi, also on a rocket.

#include <MakerCamera.h>
#include <MakerUpdates.h>
#include <WebServer.h>
#include <WiFi.h>

// ---------- SETTINGS ----------
const char* WIFI_NAME     = "garage";
const char* WIFI_PASSWORD = "solderfumes";

WebServer server(80);

void setup() {
  Serial.begin(115200);
  if (!startCamera()) Serial.println("No camera answers. Is this the board with the camera?");

  WiFi.begin(WIFI_NAME, WIFI_PASSWORD);
  while (WiFi.status() != WL_CONNECTED) delay(100);
  Serial.print("Open http://");
  Serial.println(WiFi.localIP());
  allowUpdates();       // from now on Sketchbook can upload over Wi-Fi, without the cable

  // Which address calls which function:
  server.on("/",       showPage);
  server.on("/camera", showCamera);
  server.begin();
}

void loop() {
  server.handleClient();                // answers when somebody opens a page
  sendPictures();                       // the next picture for everybody who watches
  delay(1);
}

void showPage() {
  server.send(200, "text/html", "<h1>My camera</h1><img src='/camera' width=640>");
}

void showCamera() {
  addViewer(server);
}
