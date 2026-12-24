#include "MakerParts.h"

// ---------- helpers for the parts on SDA and SCL ----------

static bool send(uint8_t chip, const uint8_t *bytes, int n) {
  Wire.beginTransmission(chip);
  Wire.write(bytes, n);
  return Wire.endTransmission() == 0;
}

static bool send(uint8_t chip, uint8_t a) {
  return send(chip, &a, 1);
}

static bool send(uint8_t chip, uint8_t a, uint8_t b) {
  uint8_t bytes[] = {a, b};
  return send(chip, bytes, 2);
}

static bool take(uint8_t chip, uint8_t *to, int n) {
  if (Wire.requestFrom((int)chip, n) != n) return false;
  for (int i = 0; i < n; i++) to[i] = Wire.read();
  return true;
}

static bool takeFrom(uint8_t chip, uint8_t reg, uint8_t *to, int n) {
  Wire.beginTransmission(chip);
  Wire.write(reg);
  return Wire.endTransmission(false) == 0 && take(chip, to, n);
}


// ---------- distance: HC-SR04 ----------

float distanceCm(int trigPin, int echoPin) {
  pinMode(trigPin, OUTPUT);
  pinMode(echoPin, INPUT);
  digitalWrite(trigPin, LOW);
  delayMicroseconds(4);
  digitalWrite(trigPin, HIGH);  // "make a ping"
  delayMicroseconds(10);
  digitalWrite(trigPin, LOW);
  unsigned long us = pulseIn(echoPin, HIGH, 60000);
  if (us == 0 || us > 30000) return NAN;  // no echo: too far away
  return us * 0.0343 / 2;                 // sound flies 0.0343 cm in a microsecond, there and back
}


// ---------- temperature and humidity: DHT22, SHT31 ----------

bool readDHT22(int pin, float &temperature, float &humidity) {
  uint8_t b[5] = {0, 0, 0, 0, 0};
  pinMode(pin, OUTPUT);
  digitalWrite(pin, LOW);  // "are you there?"
  delay(2);
  pinMode(pin, INPUT_PULLUP);
  if (pulseIn(pin, HIGH, 2000) == 0) return false;  // its "yes"
  for (int i = 0; i < 40; i++) {
    unsigned long us = pulseIn(pin, HIGH, 2000);
    if (us == 0) return false;
    b[i / 8] = b[i / 8] << 1 | (us > 45);  // a long pulse is a 1, a short one a 0
  }
  if ((uint8_t)(b[0] + b[1] + b[2] + b[3]) != b[4]) return false;
  humidity = (b[0] << 8 | b[1]) / 10.0;
  temperature = ((b[2] & 0x7F) << 8 | b[3]) / 10.0;
  if (b[2] & 0x80) temperature = -temperature;
  return true;
}

bool readSHT31(float &temperature, float &humidity) {
  uint8_t d[6];
  if (!send(0x44, 0x24, 0x00)) return false;
  delay(16);
  if (!take(0x44, d, 6)) return false;
  temperature = -45 + 175.0 * ((uint16_t)d[0] << 8 | d[1]) / 65535.0;
  humidity = 100.0 * ((uint16_t)d[3] << 8 | d[4]) / 65535.0;
  return true;
}


// ---------- light: BH1750 ----------

float lightLux() {
  static bool on = false;
  uint8_t d[2];
  if (!on) {
    if (!send(0x23, 0x10)) return NAN;
    on = true;
    delay(180);
  }
  if (!take(0x23, d, 2)) {
    on = false;
    return NAN;
  }
  return ((uint16_t)d[0] << 8 | d[1]) / 1.2;
}


// ---------- compass: HMC5883L ----------

float compassDegrees() {
  uint8_t d[6];
  if (!send(0x1E, 0x02, 0x00)) return NAN;  // keep measuring
  delay(7);
  if (!takeFrom(0x1E, 0x03, d, 6)) return NAN;
  float x = (int16_t)(d[0] << 8 | d[1]);
  float y = (int16_t)(d[4] << 8 | d[5]);
  float a = atan2(-y, x) * 180 / PI;
  return a < 0 ? a + 360 : a;
}


// ---------- thermometer that doesn't touch: MLX90614 ----------

float objectTemperature() {
  uint8_t d[3];
  if (!takeFrom(0x5A, 0x07, d, 3)) return NAN;
  return ((uint16_t)d[1] << 8 | d[0]) * 0.02 - 273.15;
}


// ---------- clock: DS3231, which counts in tens and ones ----------

static int fromTens(uint8_t b) { return (b >> 4) * 10 + (b & 15); }
static uint8_t toTens(int n) { return n / 10 << 4 | n % 10; }

ClockTime readClock() {
  uint8_t d[7];
  ClockTime t = {0, 0, 0, 0, 0, 0};
  if (!takeFrom(0x68, 0, d, 7)) return t;
  t.second = fromTens(d[0]);
  t.minute = fromTens(d[1]);
  t.hour = fromTens(d[2] & 0x3F);
  t.day = fromTens(d[4]);
  t.month = fromTens(d[5] & 0x1F);
  t.year = 2000 + fromTens(d[6]);
  return t;
}

void setClock(const ClockTime &t) {
  uint8_t b[] = {0, toTens(t.second), toTens(t.minute), toTens(t.hour), 1,
                 toTens(t.day), toTens(t.month), toTens(t.year % 100)};
  send(0x68, b, 8);
}


// ---------- extra analog inputs: ADS1115 ----------

float adcVolts(int input) {
  uint8_t d[2];
  uint8_t ask[] = {1, (uint8_t)(0xC3 | input << 4), 0x83};  // measure this input once, up to 4 V
  if (!send(0x48, ask, 3)) return NAN;
  delay(9);
  if (!takeFrom(0x48, 0, d, 2)) return NAN;
  return (int16_t)(d[0] << 8 | d[1]) * 4.096 / 32768;
}


// ---------- current meter: INA219 ----------

float milliAmps() {
  uint8_t d[2];
  if (!takeFrom(0x40, 1, d, 2)) return NAN;
  return (int16_t)(d[0] << 8 | d[1]) * 0.1;  // 0.01 mV a step, over a 0.1 ohm resistor
}

float busVolts() {
  uint8_t d[2];
  if (!takeFrom(0x40, 2, d, 2)) return NAN;
  return (((uint16_t)d[0] << 8 | d[1]) >> 3) * 0.004;
}


// ---------- LCD, through its I2C backpack ----------

static uint8_t lcdBack = 8;  // the light's wire

static void lcdHalf(uint8_t b) {
  uint8_t three[] = {(uint8_t)(b | lcdBack), (uint8_t)(b | lcdBack | 4), (uint8_t)(b | lcdBack)};
  send(0x27, three, 3);
}

static void lcdSend(uint8_t b, uint8_t letter) {
  lcdHalf((b & 0xF0) | letter);
  lcdHalf(b << 4 | letter);
}

void lcdBegin() {
  delay(50);
  for (int i = 0; i < 3; i++) {
    lcdHalf(0x30);
    delay(5);
  }
  lcdHalf(0x20);
  lcdSend(0x28, 0);  // two lines
  lcdSend(0x0C, 0);  // on
  lcdSend(0x06, 0);
  lcdClear();
}

void lcdClear() {
  lcdSend(0x01, 0);
  delay(2);
}

void lcdPrint(int line, const String &text) {
  lcdSend(line ? 0xC0 : 0x80, 0);
  for (int i = 0; i < 16; i++) lcdSend(i < (int)text.length() ? text[i] : ' ', 1);
}

void lcdLight(bool on) {
  lcdBack = on ? 8 : 0;
  send(0x27, lcdBack);
}


// ---------- colour LEDs: WS2812 ----------

uint32_t color(int red, int green, int blue) {
  return (uint32_t)red << 16 | (uint32_t)green << 8 | (uint32_t)blue;
}

#ifdef ESP32

void showStrip(int pin, const uint32_t *colors, int count) {
  static rmt_data_t *bits = NULL;
  static int room = 0;
  if (count > room) {
    bits = (rmt_data_t *)realloc(bits, count * 24 * sizeof(rmt_data_t));
    room = count;
  }
  if (!bits) return;
  int n = 0;
  for (int i = 0; i < count; i++) {
    uint32_t c = colors[i];
    uint32_t grb = (c >> 8 & 0xFF) << 16 | (c >> 16 & 0xFF) << 8 | (c & 0xFF);
    for (int b = 23; b >= 0; b--) {
      bool one = grb >> b & 1;
      bits[n].level0 = 1;
      bits[n].duration0 = one ? 8 : 4;  // tenths of a microsecond
      bits[n].level1 = 0;
      bits[n].duration1 = one ? 4 : 8;
      n++;
    }
  }
  rmtInit(pin, RMT_TX_MODE, RMT_MEM_NUM_BLOCKS_1, 10000000);
  rmtWrite(pin, bits, n, RMT_WAIT_FOR_EVER);
  delayMicroseconds(60);  // the pause that ends a picture
}

#else

// 16 MHz: one bit takes 20 steps of the chip. High for 6 of them is a 0, for 13 a 1.
static void sendBytes(volatile uint8_t *port, uint8_t mask, const uint8_t *data, uint16_t n) {
  uint8_t high = *port | mask, low = *port & ~mask, b = 0, bit = 0;
  asm volatile(
    "1: ld %[b], %a[data]+     \n"
    "   ldi %[bit], 8          \n"
    "2: st %a[port], %[high]   \n"
    "   nop\n nop\n nop        \n"
    "   sbrs %[b], 7           \n"
    "   st %a[port], %[low]    \n"
    "   lsl %[b]               \n"
    "   nop\n nop\n nop\n nop\n nop \n"
    "   st %a[port], %[low]    \n"
    "   nop\n nop              \n"
    "   dec %[bit]             \n"
    "   brne 2b                \n"
    "   sbiw %[n], 1           \n"
    "   brne 1b                \n"
    : [b] "+r"(b), [bit] "+d"(bit), [n] "+w"(n), [data] "+z"(data)
    : [port] "x"(port), [high] "r"(high), [low] "r"(low));
}

void showStrip(int pin, const uint32_t *colors, int count) {
  volatile uint8_t *port = portOutputRegister(digitalPinToPort(pin));
  uint8_t mask = digitalPinToBitMask(pin);
  pinMode(pin, OUTPUT);
  digitalWrite(pin, LOW);
  delayMicroseconds(60);
  noInterrupts();
  for (int i = 0; i < count; i++) {
    uint8_t grb[] = {(uint8_t)(colors[i] >> 8), (uint8_t)(colors[i] >> 16), (uint8_t)colors[i]};
    sendBytes(port, mask, grb, 3);
  }
  interrupts();
}

#endif


// ---------- 7-segment digit, keypad, knob ----------

void showDigit(const int pins[7], int digit) {
  // Which of A to G are lit for 0 to 9.
  static const char *lit[] = {"ABCDEF", "BC", "ABGED", "ABGCD", "FGBC", "AFGCD", "AFGEDC", "ABC", "ABCDEFG", "ABCDFG"};
  for (int i = 0; i < 7; i++) {
    pinMode(pins[i], OUTPUT);
    bool on = digit >= 0 && digit <= 9 && strchr(lit[digit], 'A' + i);
    digitalWrite(pins[i], on ? HIGH : LOW);
  }
}

void keypadBegin(const int pins[8]) {
  for (int i = 0; i < 4; i++) pinMode(pins[i], INPUT);
  for (int i = 4; i < 8; i++) pinMode(pins[i], INPUT_PULLUP);
  delay(5);  // the columns need a moment to rise
}

char keypadRead(const int pins[8]) {
  static const char keys[] = "123A456B789C*0#D";
  char found = 0;
  for (int row = 0; row < 4; row++) {
    pinMode(pins[row], OUTPUT);
    digitalWrite(pins[row], LOW);  // pull one row low; a pressed key pulls its column low too
    delay(4);
    for (int col = 0; col < 4; col++)
      if (digitalRead(pins[4 + col]) == LOW) found = keys[row * 4 + col];
    pinMode(pins[row], INPUT);
  }
  return found;
}

void knobBegin(int clkPin, int dtPin) {
  pinMode(clkPin, INPUT_PULLUP);
  pinMode(dtPin, INPUT_PULLUP);
}

int knobTurned(int clkPin, int dtPin) {
  static int before = HIGH;
  int now = digitalRead(clkPin);
  int turned = 0;
  if (before == HIGH && now == LOW) turned = digitalRead(dtPin) == HIGH ? 1 : -1;
  before = now;
  return turned;
}
