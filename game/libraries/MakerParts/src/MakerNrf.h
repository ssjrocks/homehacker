// Messages from board to board with an nRF24L01 module. Works on every board, the Nano too.
// Up to 32 letters at a time. A message is answered, so you know whether somebody got it.
//
// Start the SPI bus first:  SPI.begin();                  on a Nano or Uno
//                           SPI.begin(SCK, MISO, MOSI);   on an ESP32

#pragma once
#include <Arduino.h>
#include <SPI.h>

static int nrfCe, nrfCsn;

// Sends a command with some bytes, and puts what comes back in their place. Gives the status.
static byte nrfTalk(byte command, byte *data = nullptr, int count = 0) {
  SPI.beginTransaction(SPISettings(4000000, MSBFIRST, SPI_MODE0));
  digitalWrite(nrfCsn, LOW);
  byte status = SPI.transfer(command);
  for (int i = 0; i < count; i++) data[i] = SPI.transfer(data[i]);
  digitalWrite(nrfCsn, HIGH);
  SPI.endTransaction();
  return status;
}

static void nrfSet(byte setting, byte value) {
  nrfTalk(0x20 | setting, &value, 1);
}

// Switches the module on. Call it once, in setup(). Gives false when there is no module.
// Boards hear each other on the same channel, 0 to 125.
inline bool nrfBegin(int cePin, int csnPin, int channel = 76) {
  nrfCe = cePin;
  nrfCsn = csnPin;
  pinMode(nrfCe, OUTPUT);
  pinMode(nrfCsn, OUTPUT);
  digitalWrite(nrfCe, LOW);
  digitalWrite(nrfCsn, HIGH);
  delay(100);
  nrfSet(0x00, 0x0C);          // checksums of 2 bytes
  nrfSet(0x02, 0x01);          // one address, the same for all boards
  nrfSet(0x04, 0x5F);          // try 15 times, 1.5 ms apart
  nrfSet(0x05, channel);
  nrfSet(0x06, 0x26);          // slow, which reaches furthest, at full power
  nrfSet(0x1D, 0x04);          // messages of any length
  nrfSet(0x1C, 0x3F);
  nrfSet(0x07, 0x70);
  nrfTalk(0xE1);               // forget old messages
  nrfTalk(0xE2);
  byte check = 0;
  nrfTalk(0x00, &check, 1);
  nrfSet(0x00, 0x0F);          // on, and listening
  delay(5);
  digitalWrite(nrfCe, HIGH);
  return check == 0x0C;
}

// Sends a text of up to 32 letters. Gives true when another board got it.
inline bool nrfSend(const String &text) {
  byte data[32];
  int count = text.length() < 32 ? text.length() : 32;
  if (count == 0) return false;
  for (int i = 0; i < count; i++) data[i] = text[i];
  digitalWrite(nrfCe, LOW);
  nrfSet(0x00, 0x0E);          // send
  nrfSet(0x07, 0x30);
  nrfTalk(0xA0, data, count);
  digitalWrite(nrfCe, HIGH);
  byte status = 0;
  unsigned long start = millis();
  while (!(status & 0x30) && millis() - start < 100) {
    delay(1);                  // it tries again by itself, and the board can do something else
    status = nrfTalk(0xFF);
  }
  digitalWrite(nrfCe, LOW);
  nrfSet(0x07, 0x30);
  nrfTalk(0xE1);
  nrfSet(0x00, 0x0F);          // and listen again
  digitalWrite(nrfCe, HIGH);
  return status & 0x20;
}

// Fills in the next message. Gives false when there is none.
inline bool nrfReceive(String &text) {
  if ((nrfTalk(0xFF) & 0x0E) == 0x0E) return false;
  byte count = 0, data[32];
  nrfTalk(0x60, &count, 1);
  if (count > 32) {
    nrfTalk(0xE2);
    return false;
  }
  nrfTalk(0x61, data, count);
  nrfSet(0x07, 0x40);
  text = "";
  for (int i = 0; i < count; i++) text += (char)data[i];
  return true;
}
