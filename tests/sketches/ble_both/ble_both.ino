// One of two boards with this sketch looks for the other's value over Bluetooth, and writes to it.
#include <BLEDevice.h>
#include <BLEServer.h>
#include <BLEUtils.h>
const char *SERVICE = "4fafc201-1fb5-459e-8fcc-c5c9c331914b", *VALUE = "beb5483e-36e1-4688-b7f5-ea07361b26a8";
BLECharacteristic *value;

struct Told : BLECharacteristicCallbacks {
  void onWrite(BLECharacteristic *c) override { Serial.println("written " + String(c->getValue().c_str())); }
};

void look() {
  BLEDevice::init("");
  BLEScan *scan = BLEDevice::getScan();
  scan->setActiveScan(true);
  BLEScanResults *all = scan->start(2, false);
  Serial.printf("sees %d\n", all->getCount());
  for (int i = 0; i < all->getCount(); i++) {
    BLEAdvertisedDevice d = all->getDevice(i);
    Serial.printf("device %s at %d\n", d.getName().c_str(), d.getRSSI());
    if (d.getName() != "the value") continue;
    BLEClient *client = BLEDevice::createClient();
    if (!client->connect(&d)) return Serial.println("no connection"), void();
    BLERemoteService *s = client->getService(SERVICE);
    BLERemoteCharacteristic *c = s ? s->getCharacteristic(VALUE) : nullptr;
    if (!c) return Serial.println("no value"), void();
    Serial.println("read " + String(c->readValue().c_str()));
    c->writeValue("hi there", true);
    Serial.println("wrote it");
  }
}

void setup() {
  Serial.begin(115200);
  delay(300);
  if (Serial.read() == 'l') return look();
  BLEDevice::init("the value");
  BLEServer *server = BLEDevice::createServer();
  BLEService *s = server->createService(SERVICE);
  value = s->createCharacteristic(VALUE, BLECharacteristic::PROPERTY_READ | BLECharacteristic::PROPERTY_WRITE);
  value->setValue("42");
  value->setCallbacks(new Told());
  s->start();
  BLEAdvertising *a = BLEDevice::getAdvertising();
  a->addServiceUUID(SERVICE);
  a->setScanResponse(true);
  BLEDevice::startAdvertising();
  Serial.println("ready");
}

void loop() { delay(10); }
