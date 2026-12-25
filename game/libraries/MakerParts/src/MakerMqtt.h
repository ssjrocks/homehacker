// Messages through the garage's server, for ESP32 boards. The usual way to do this is called MQTT.
//
// Every message has a topic, a name you make up, like garage/warmth. One board sends it to the
// server, and everybody who follows that topic gets it: other boards, and the server's page on the
// laptop at http://server/. The boards don't need to know each other.
//
//   mqttBegin();                           in setup(), after WiFi.begin(...)
//   mqttSend("garage/warmth", 21.5);       tells everybody
//   mqttFollow("garage/lamp");             in setup(): "I want to hear about this"
//   if (mqttText("garage/lamp") == "on")   the last thing that was said about it
//
//   String text;
//   if (mqttNews("garage/lamp", text))     true once for each new message, with its text
//
// It connects by itself, and again when the signal was gone.

#pragma once
#include <Arduino.h>
#include <map>
#include <mqtt_client.h>

struct MqttTopic {
  String text;
  bool news = false;
};

static esp_mqtt_client_handle_t mqttClient = NULL;
static std::map<String, MqttTopic> mqttTopics;      // the ones this board follows
static SemaphoreHandle_t mqttLock = xSemaphoreCreateMutex();
static volatile bool mqttIsOn = false;

// True while the board is in touch with the server.
inline bool mqttConnected() {
  return mqttIsOn;
}

// Called from the MQTT library's own task when something happens.
inline void mqttEvent(void *, esp_event_base_t, int32_t what, void *data) {
  esp_mqtt_event_handle_t event = (esp_mqtt_event_handle_t)data;
  xSemaphoreTake(mqttLock, portMAX_DELAY);
  if (what == MQTT_EVENT_CONNECTED) {
    mqttIsOn = true;
    for (auto &t : mqttTopics) esp_mqtt_client_subscribe_single(mqttClient, t.first.c_str(), 1);
  }
  if (what == MQTT_EVENT_DISCONNECTED) mqttIsOn = false;
  if (what == MQTT_EVENT_DATA && event->topic_len > 0) {
    auto t = mqttTopics.find(String(event->topic, event->topic_len));
    if (t != mqttTopics.end()) {
      t->second.text = String(event->data, event->data_len);
      t->second.news = true;
    }
  }
  xSemaphoreGive(mqttLock);
}

// Connects to a server. The one in the garage is called "server".
inline void mqttBegin(const char *server = "server") {
  static String address, name;
  address = String("mqtt://") + server;
  name = "board-" + String((uint32_t)(ESP.getEfuseMac() >> 24), HEX);   // no two boards have the same
  esp_mqtt_client_config_t settings = {};
  settings.broker.address.uri = address.c_str();
  settings.credentials.client_id = name.c_str();
  settings.session.keepalive = 15;
  settings.network.reconnect_timeout_ms = 2000;
  mqttClient = esp_mqtt_client_init(&settings);
  esp_mqtt_client_register_event(mqttClient, MQTT_EVENT_ANY, mqttEvent, NULL);
  esp_mqtt_client_start(mqttClient);
}

// Sends a text. The server keeps the last one of each topic for those who come later.
// Gives false when the board isn't connected; then the message is lost.
inline bool mqttSend(const char *topic, const String &text) {
  return mqttIsOn && esp_mqtt_client_publish(mqttClient, topic, text.c_str(), text.length(), 0, true) >= 0;
}

inline bool mqttSend(const char *topic, const char *text) {
  return mqttSend(topic, String(text));
}

// The same for a number: a whole one, or one with a point and so many digits behind it.
template <typename Number>
inline bool mqttSend(const char *topic, Number number, int digits = 2) {
  if (std::is_integral<Number>::value) return mqttSend(topic, String((long)number));
  return mqttSend(topic, String((double)number, digits));
}

inline void mqttFollow(const char *topic) {
  xSemaphoreTake(mqttLock, portMAX_DELAY);
  mqttTopics[topic];
  xSemaphoreGive(mqttLock);
  if (mqttIsOn) esp_mqtt_client_subscribe_single(mqttClient, topic, 1);
}

// The last text of a topic that this board follows, empty when nothing came yet.
inline String mqttText(const char *topic) {
  xSemaphoreTake(mqttLock, portMAX_DELAY);
  auto t = mqttTopics.find(topic);
  String text = t == mqttTopics.end() ? "" : t->second.text;
  xSemaphoreGive(mqttLock);
  return text;
}

inline bool mqttNews(const char *topic, String &text) {
  xSemaphoreTake(mqttLock, portMAX_DELAY);
  auto t = mqttTopics.find(topic);
  bool news = t != mqttTopics.end() && t->second.news;
  if (news) {
    text = t->second.text;
    t->second.news = false;
  }
  xSemaphoreGive(mqttLock);
  return news;
}
