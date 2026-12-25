// Messages straight from board to board, without a router or a Wi-Fi network (ESP-NOW).
// For ESP32 boards. Everybody in reach hears them, and nobody tells you whether they arrived.

#pragma once
#include <WiFi.h>
#include <esp_now.h>

struct RadioMessage {
  int signal;
  int length;
  char text[240];
};
static QueueHandle_t radioInbox = xQueueCreate(8, sizeof(RadioMessage));
static int radioLastSignal = 0;

static void radioArrived(const esp_now_recv_info_t *info, const uint8_t *data, int length) {
  RadioMessage m;
  m.signal = info->rx_ctrl->rssi;
  m.length = length < 240 ? length : 240;
  memcpy(m.text, data, m.length);
  xQueueSend(radioInbox, &m, 0);
}

// Switches the radio on. Call it once, in setup().
inline void radioBegin() {
  WiFi.mode(WIFI_STA);
  esp_now_init();
  esp_now_register_recv_cb(radioArrived);
  esp_now_peer_info_t everybody = {};
  memset(everybody.peer_addr, 0xFF, 6);
  esp_now_add_peer(&everybody);
}

// Sends a text of up to 240 letters to every board in reach.
inline void radioSend(const String &text) {
  const uint8_t everybody[6] = {0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF};
  esp_now_send(everybody, (const uint8_t *)text.c_str(), text.length() < 240 ? text.length() : 240);
}

// Fills in the next message. Gives false when there is none.
inline bool radioReceive(String &text) {
  RadioMessage m;
  if (!xQueueReceive(radioInbox, &m, 0)) return false;
  radioLastSignal = m.signal;
  text = "";
  for (int i = 0; i < m.length; i++) text += m.text[i];
  return true;
}

// How strong the last message was, in dBm: -40 is very close, -90 is nearly out of reach.
inline int radioSignal() {
  return radioLastSignal;
}
