// Does with Wi-Fi what it is told over the serial port, and says what the chip's own functions see.
// Used by the tests of the game's radio (native/hh-sim/tests/air.rs).
#include <WebServer.h>
#include <WiFi.h>
#include <WiFiUdp.h>
#include <esp_now.h>

WebServer server(80);
WiFiUDP udp;
unsigned long told = 0;

void onHeard(const esp_now_recv_info_t *info, const uint8_t *data, int len) {
  Serial.printf("heard '%.*s' from %02x at %d\n", len, (const char *)data, info->src_addr[5], info->rx_ctrl->rssi);
}

void onSent(const esp_now_send_info_t *, esp_now_send_status_t status) {
  Serial.printf("sent %s\n", status == ESP_NOW_SEND_SUCCESS ? "ok" : "failed");
}

void sendTo(const uint8_t *mac, const String &text) {
  if (!esp_now_is_peer_exist(mac)) {
    esp_now_peer_info_t peer = {};
    memcpy(peer.peer_addr, mac, 6);
    esp_now_add_peer(&peer);
  }
  esp_now_send(mac, (const uint8_t *)text.c_str(), text.length());
}

// A word of a line, counted from 0.
String word(const String &line, int n) {
  int from = 0;
  while (n-- > 0) {
    from = line.indexOf(' ', from) + 1;
    if (from == 0) return "";
  }
  int to = line.indexOf(' ', from);
  return to < 0 ? line.substring(from) : line.substring(from, to);
}

void obey(const String &line) {
  String what = word(line, 0), a = word(line, 1), b = word(line, 2);
  if (what == "join") WiFi.begin(a.c_str(), b.c_str());
  if (what == "make") Serial.printf("made %d %s\n", WiFi.softAP(a.c_str(), b.length() ? b.c_str() : NULL), WiFi.softAPIP().toString().c_str());
  if (what == "scan") {
    int n = WiFi.scanNetworks();
    Serial.printf("scan %d:", n);
    for (int i = 0; i < n; i++) Serial.printf(" %s %d%s", WiFi.SSID(i).c_str(), (int)WiFi.RSSI(i), WiFi.encryptionType(i) == WIFI_AUTH_OPEN ? " open" : "");
    Serial.println(" end");
  }
  if (what == "get") {
    NetworkClient c;
    IPAddress ip;
    ip.fromString(a);
    if (!c.connect(ip, b.length() ? b.toInt() : 80, 2500)) {
      Serial.println("got nothing");
      return;
    }
    c.print("GET / HTTP/1.0\r\n\r\n");
    String all;
    for (unsigned long end = millis() + 3000; millis() < end && (c.connected() || c.available()); delay(1)) {
      while (c.available()) all += (char)c.read();
    }
    Serial.printf("got %s\n", all.substring(all.lastIndexOf('\n') + 1).c_str());
  }
  if (what == "name") {
    IPAddress ip;
    Serial.printf("name %d %s\n", WiFi.hostByName(a.c_str(), ip), ip.toString().c_str());
  }
  if (what == "udp") {
    IPAddress ip;
    ip.fromString(a);
    udp.beginPacket(ip, 4210);
    udp.print(b);
    udp.endPacket();
  }
  if (what == "ask") {
    int sum = 0;
    for (int i = 0; i < 500; i++) sum += WiFi.RSSI();
    Serial.printf("asked %d\n", sum / 500);
  }
  if (what == "say") {
    uint8_t all[6] = {0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF};
    sendTo(all, a);
  }
  if (what == "tell") {  // the last three bytes of an address, then the text
    uint32_t n = strtoul(a.c_str(), NULL, 16);
    uint8_t mac[6] = {0x24, 0x0A, 0xC4, (uint8_t)(n >> 16), (uint8_t)(n >> 8), (uint8_t)n};
    sendTo(mac, b);
  }
}

// A second loop, as busy with delay() as the first. The game has it call onHeard() too, so it needs room for a printf.
void besides(void *) {
  while (true) delay(1);
}

void setup() {
  Serial.begin(115200);
  xTaskCreate(besides, "besides", 4096, NULL, 1, NULL);
  xTaskCreate(besides, "besides", 4096, NULL, 1, NULL);
  WiFi.mode(WIFI_STA);
  WiFi.onEvent([](WiFiEvent_t, WiFiEventInfo_t info) {
    Serial.printf("lost %d\n", info.wifi_sta_disconnected.reason);
  }, ARDUINO_EVENT_WIFI_STA_DISCONNECTED);
  esp_now_init();
  esp_now_register_recv_cb(onHeard);
  esp_now_register_send_cb(onSent);
  server.on("/", []() { server.send(200, "text/plain", "hello from " + WiFi.macAddress()); });
  server.begin();
  udp.begin(4210);
  Serial.println("ready " + WiFi.macAddress());
}

void loop() {
  if (Serial.available()) {
    String line = Serial.readStringUntil('\n');
    line.trim();
    obey(line);
  }
  server.handleClient();
  if (int n = udp.parsePacket()) {
    Serial.printf("udp '%s'\n", udp.readString().c_str());
    udp.beginPacket(udp.remoteIP(), udp.remotePort());
    udp.print("back");
    udp.endPacket();
  }
  if (millis() - told > 500) {
    told = millis();
    Serial.printf("st %d %d '%s' %s\n", WiFi.status(), (int)WiFi.RSSI(), WiFi.SSID().c_str(), WiFi.localIP().toString().c_str());
  }
  delay(2);
}
