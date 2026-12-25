// Messages over kilometres with a LoRa module (SX1276). Works on every board, the Nano too.
// It is slow: 20 letters take a twentieth of a second. Send a few messages a second at most.
//
// Start the SPI bus first:  SPI.begin();                  on a Nano or Uno
//                           SPI.begin(SCK, MISO, MOSI);   on an ESP32

#pragma once
#include <Arduino.h>
#include <SPI.h>

static int loraCs, loraLastSignal;

static byte loraTalk(byte setting, byte value) {
  SPI.beginTransaction(SPISettings(8000000, MSBFIRST, SPI_MODE0));
  digitalWrite(loraCs, LOW);
  SPI.transfer(setting);
  byte back = SPI.transfer(value);
  digitalWrite(loraCs, HIGH);
  SPI.endTransaction();
  return back;
}

static byte loraGet(byte setting) {
  return loraTalk(setting, 0);
}

static void loraSet(byte setting, byte value) {
  loraTalk(setting | 0x80, value);
}

// Switches the module on. Call it once, in setup(). Gives false when there is no module.
// Boards hear each other on the same frequency, in MHz.
inline bool loraBegin(int csPin, int rstPin, float megahertz = 868.0) {
  loraCs = csPin;
  pinMode(loraCs, OUTPUT);
  digitalWrite(loraCs, HIGH);
  pinMode(rstPin, OUTPUT);
  digitalWrite(rstPin, LOW);
  delay(10);
  digitalWrite(rstPin, HIGH);
  delay(10);
  if (loraGet(0x42) != 0x12) return false;
  loraSet(0x01, 0x80);         // LoRa can only be chosen while it sleeps
  unsigned long steps = megahertz * 16384;      // of 61 Hz each
  loraSet(0x06, steps >> 16);
  loraSet(0x07, steps >> 8);
  loraSet(0x08, steps);
  loraSet(0x0E, 0);            // messages start at 0 in its memory
  loraSet(0x0F, 0);
  loraSet(0x0C, 0x23);         // listen as well as it can
  loraSet(0x26, 0x04);
  loraSet(0x1E, 0x74);         // with checksums
  loraSet(0x09, 0x8F);         // send with 17 dBm
  loraSet(0x01, 0x85);         // listen
  return true;
}

// Sends a text of up to 200 letters to every board in reach. Nobody answers.
inline void loraSend(const String &text) {
  int count = text.length() < 200 ? text.length() : 200;
  loraSet(0x01, 0x81);
  loraSet(0x0D, 0);
  for (int i = 0; i < count; i++) loraSet(0x00, text[i]);
  loraSet(0x22, count);
  loraSet(0x01, 0x83);         // send
  unsigned long start = millis();
  while (!(loraGet(0x12) & 0x08) && millis() - start < 1000) delay(1);
  loraSet(0x12, 0xFF);
  loraSet(0x01, 0x85);         // and listen again
}

// Fills in the message that came in last. Gives false when there is no new one.
inline bool loraReceive(String &text) {
  byte news = loraGet(0x12);
  if (!(news & 0x40)) return false;
  loraSet(0x12, 0xFF);
  if (news & 0x20) return false;       // it got damaged on the way
  loraLastSignal = loraGet(0x1A) - 157;
  int count = loraGet(0x13);
  loraSet(0x0D, loraGet(0x10));
  text = "";
  for (int i = 0; i < count; i++) text += (char)loraGet(0x00);
  return true;
}

// How strong the last message was, in dBm: -60 is close, -120 is nearly out of reach.
inline int loraSignal() {
  return loraLastSignal;
}
