// Text over Bluetooth, to and from a laptop, a phone or another board. For ESP32 boards.
// A Nano or Uno needs an HC-05 module instead, see the sketch bluetooth_module.
//
// It works like a serial cable without the cable (Bluetooth Low Energy, "Nordic UART"). In reach
// of 10 or 20 metres.

#pragma once
#include <Arduino.h>
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
#include <BLE2902.h>

static QueueHandle_t bluetoothInbox;
static BLECharacteristic *bluetoothOut;
static bool bluetoothOn = false;

struct BluetoothConnections : BLEServerCallbacks {
  void onConnect(BLEServer *server) override {
    bluetoothOn = true;
  }
  void onDisconnect(BLEServer *server) override {
    bluetoothOn = false;
    server->startAdvertising();      // so that others can find it again
  }
};

struct BluetoothLetters : BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *in) override {
    String text = in->getValue();
    for (char c : text) xQueueSend(bluetoothInbox, &c, 0);
  }
};

// Switches Bluetooth on, with the name that others see. Call it once, in setup().
inline void bluetoothBegin(const String &name) {
  bluetoothInbox = xQueueCreate(512, 1);
  BLEDevice::init(name);
  BLEServer *server = BLEDevice::createServer();
  server->setCallbacks(new BluetoothConnections());
  BLEService *service = server->createService("6E400001-B5A3-F393-E0A9-E50E24DCCA9E");
  bluetoothOut = service->createCharacteristic("6E400003-B5A3-F393-E0A9-E50E24DCCA9E", BLECharacteristic::PROPERTY_NOTIFY);
  bluetoothOut->addDescriptor(new BLE2902());
  BLECharacteristic *in = service->createCharacteristic("6E400002-B5A3-F393-E0A9-E50E24DCCA9E",
    BLECharacteristic::PROPERTY_WRITE | BLECharacteristic::PROPERTY_WRITE_NR);
  in->setCallbacks(new BluetoothLetters());
  service->start();
  server->startAdvertising();
}

// Whether somebody is connected.
inline bool bluetoothConnected() {
  return bluetoothOn;
}

// Sends a line of text.
inline void bluetoothSend(const String &text) {
  if (!bluetoothOn) return;
  String line = text + "\n";
  for (unsigned int i = 0; i < line.length(); i += 20) {      // 20 letters fit in a message
    String part = line.substring(i, i + 20);
    bluetoothOut->setValue((uint8_t *)part.c_str(), part.length());
    bluetoothOut->notify();
    delay(5);
  }
}

// Fills in the next line that came in. Gives false when there is none.
inline bool bluetoothReceive(String &text) {
  static String line;
  char c;
  while (bluetoothInbox && xQueueReceive(bluetoothInbox, &c, 0)) {
    if (c == '\r') continue;
    if (c == '\n') {
      text = line;
      line = "";
      return true;
    }
    line += c;
  }
  return false;
}
