// Runs the parts on the SPI bus and those that count pulses, and prints what they said.
#include <MakerParts.h>
#ifdef ESP32
#include <SD.h>
#endif

#if defined(CONFIG_IDF_TARGET_ESP32C3)
const int WIRE = 0, CLK = 4, IN = 5, OUT = 6, DISPLAY_CS = 7, DC = 3, RES = 10, CARD = 1, LATCH = 21, MOTOR = 20;
#elif defined(CONFIG_IDF_TARGET_ESP32C6) || defined(CONFIG_IDF_TARGET_ESP32S3)
const int WIRE = 0, CLK = 4, IN = 5, OUT = 6, DISPLAY_CS = 7, DC = 3, RES = 10, CARD = 1, LATCH = 21, MOTOR = 2;
#elif defined(ESP32)
const int WIRE = 27, CLK = 18, IN = 19, OUT = 23, DISPLAY_CS = 5, DC = 4, RES = 13, CARD = 14, LATCH = 25, MOTOR = 26;
#else
const int WIRE = 2, CLK = 13, IN = 12, OUT = 11, DISPLAY_CS = 10, DC = 9, RES = 8, CARD = 7, LATCH = 6, MOTOR = 5;
#endif

#ifdef ESP32
void card() {
  bool ok = SD.begin(CARD);
  Serial.printf("card %d %d %llu\n", ok, SD.cardType(), SD.cardSize() >> 20);
  File f = SD.open("/log.csv", FILE_APPEND);
  if (f.size() == 0) f.println("n,square");
  for (int i = 0; i < 300; i++) f.printf("%d,%d\n", i, i * i);
  f.close();
  SD.mkdir("/a folder");
  f = SD.open("/a folder/A longer name.txt", FILE_WRITE);
  f.print("hello");
  f.close();
  f = SD.open("/log.csv");
  long lines = 0;
  while (f.available()) lines += f.read() == '\n';
  Serial.printf("lines %ld of %u bytes\n", lines, (unsigned)f.size());
  f.close();
}
#else
// The Nano's own SD library isn't part of its core, so this speaks to the card directly.
byte order(byte n, uint32_t arg, byte sum) {
  SPI.transfer(0xFF);
  SPI.transfer(0x40 | n);
  for (int s = 24; s >= 0; s -= 8) SPI.transfer(arg >> s);
  SPI.transfer(sum);
  for (int i = 0; i < 10; i++) {
    byte r = SPI.transfer(0xFF);
    if (!(r & 0x80)) return r;
  }
  return 0xFF;
}

void card() {
  pinMode(CARD, OUTPUT);
  digitalWrite(CARD, HIGH);
  for (int i = 0; i < 10; i++) SPI.transfer(0xFF);
  digitalWrite(CARD, LOW);
  byte a = order(0, 0, 0x95), b = order(8, 0x1AA, 0x87);
  for (int i = 0; i < 4; i++) SPI.transfer(0xFF);
  order(55, 0, 1);
  byte c = order(41, 0x40000000, 1);
  byte w = order(24, 5000, 1);
  SPI.transfer(0xFF);
  SPI.transfer(0xFE);
  for (int i = 0; i < 514; i++) SPI.transfer(i * 7);
  byte got = SPI.transfer(0xFF) & 0x1F;
  while (SPI.transfer(0xFF) != 0xFF) {}
  byte r = order(17, 5000, 1);
  while (SPI.transfer(0xFF) != 0xFE) {}
  int good = 0;
  for (int i = 0; i < 512; i++) good += SPI.transfer(0xFF) == (byte)(i * 7);
  digitalWrite(CARD, HIGH);
  Serial.print("card ");
  int said[] = {a, b, c, w, got, r};
  for (int v : said) { Serial.print(v); Serial.print(' '); }
  Serial.println(good);
}
#endif

void setup() {
  Serial.begin(115200);
  delay(100);
  int outs[] = {CARD, LATCH, MOTOR};
  for (int p : outs) { pinMode(p, OUTPUT); digitalWrite(p, p == CARD); }
  Serial.print("ds ");
  Serial.println(readDS18B20(WIRE));
  // The shift registers bit by bit first, then on the SPI bus.
  pinMode(CLK, OUTPUT);
  pinMode(OUT, OUTPUT);
  shiftOut(OUT, CLK, MSBFIRST, 0xA5);
  shiftOut(OUT, CLK, MSBFIRST, 0x3C);
  digitalWrite(LATCH, HIGH);
  digitalWrite(LATCH, LOW);
  Serial.println("shifted");
  delay(100);
#ifdef ESP32
  SPI.begin(CLK, IN, OUT);
#else
  SPI.begin();
#endif
  tftBegin(DISPLAY_CS, DC, RES);
  tftFill(color(0, 0, 255));
  tftBox(10, 20, 30, 5, color(255, 0, 0));
  tftPrint(4, 60, "Hi", color(255, 255, 255), 2);
  card();
  digitalWrite(LATCH, LOW);
  SPI.transfer(0x81);
  SPI.transfer(0x7E);
  digitalWrite(LATCH, HIGH);
  Serial.println("spi shifted");
  Serial.print("ds ");
  Serial.println(readDS18B20(WIRE));
  // 700 steps at a thousand a second.
  for (int i = 0; i < 700; i++) {
    digitalWrite(MOTOR, HIGH);
    delayMicroseconds(3);
    digitalWrite(MOTOR, LOW);
    delayMicroseconds(997);
  }
  Serial.println("done");
}

void loop() {
  delay(10);
}
