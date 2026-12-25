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


// ---------- height: BMP280, worked out as its datasheet says ----------

static int16_t bmpScale[12];  // each sensor is measured in the factory and carries these 12 numbers

static float bmpPressure() {
  uint8_t d[6];
  if (!takeFrom(0x76, 0xF7, d, 6)) return NAN;
  float rawP = (uint32_t)d[0] << 12 | (uint32_t)d[1] << 4 | d[2] >> 4;
  float rawT = (uint32_t)d[3] << 12 | (uint32_t)d[4] << 4 | d[5] >> 4;
  const int16_t *t = bmpScale, *p = bmpScale + 3;
  float a = (rawT / 16384 - (uint16_t)t[0] / 1024.0f) * t[1];
  float b = rawT / 131072 - (uint16_t)t[0] / 8192.0f;
  float v1 = (a + b * b * t[2]) / 2 - 64000;
  float v2 = v1 * v1 * p[5] / 32768 + v1 * p[4] * 2;
  v2 = v2 / 4 + p[3] * 65536.0f;
  v1 = (p[2] * v1 * v1 / 524288 + p[1] * v1) / 524288;
  v1 = (1 + v1 / 32768) * (uint16_t)p[0];
  if (v1 == 0) return NAN;
  float now = (1048576 - rawP - v2 / 4096) * 6250 / v1;
  return now + (p[8] * now * now / 2147483648.0f + now * p[7] / 32768 + p[6]) / 16;
}

float heightMeters() {
  static float ground = NAN;
  if (isnan(ground)) {
    uint8_t d[24];
    if (!takeFrom(0x76, 0x88, d, 24)) return NAN;
    for (int i = 0; i < 12; i++) bmpScale[i] = d[2 * i] | d[2 * i + 1] << 8;
    send(0x76, 0xF5, 0x04);  // light filtering, shortest pause
    send(0x76, 0xF4, 0x2F);  // keep measuring
    delay(100);
    float sum = 0;
    for (int i = 0; i < 20; i++) {
      sum += bmpPressure();
      delay(10);
    }
    ground = sum / 20;
  }
  return 44330 * (1 - pow(bmpPressure() / ground, 0.1903f));
}


// ---------- motion: MPU-6050 ----------

float pushG() {
  static bool on = false;
  uint8_t d[6];
  if (!on) {
    if (!send(0x68, 0x6B, 0x00)) return NAN;  // it starts asleep
    send(0x68, 0x1C, 0x18);                   // widest range, 16 g
    on = true;
    delay(50);
  }
  if (!takeFrom(0x68, 0x3B, d, 6)) {
    on = false;
    return NAN;
  }
  float x = (int16_t)(d[0] << 8 | d[1]), y = (int16_t)(d[2] << 8 | d[3]), z = (int16_t)(d[4] << 8 | d[5]);
  return sqrt(x * x + y * y + z * z) / 2048;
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


// ---------- thermometer on one wire: DS18B20 ----------

// Every bit is a short pulse of its own, in a slot of about 70 microseconds.

#ifdef ESP32
// pinMode() is too slow here. An open drain pin lets go of the wire when it is HIGH.
static void wireBegin(int pin) {
  digitalWrite(pin, HIGH);
  pinMode(pin, INPUT | OUTPUT_OPEN_DRAIN);
}
static void wireLow(int pin) { digitalWrite(pin, LOW); }
static void wireFree(int pin) { digitalWrite(pin, HIGH); }
#else
static void wireBegin(int pin) {
  pinMode(pin, INPUT);
  digitalWrite(pin, LOW);
}
static void wireLow(int pin) { pinMode(pin, OUTPUT); }
static void wireFree(int pin) { pinMode(pin, INPUT); }
#endif

static void wireWrite(int pin, uint8_t value) {
  for (int i = 0; i < 8; i++) {
    bool one = value >> i & 1;
    noInterrupts();
    wireLow(pin);
    delayMicroseconds(one ? 6 : 60);
    wireFree(pin);
    interrupts();
    delayMicroseconds(one ? 64 : 10);
  }
}

static uint8_t wireRead(int pin) {
  uint8_t value = 0;
  for (int i = 0; i < 8; i++) {
    noInterrupts();
    wireLow(pin);
    delayMicroseconds(2);
    wireFree(pin);
    delayMicroseconds(9);
    if (digitalRead(pin)) value |= 1 << i;
    interrupts();
    delayMicroseconds(55);
  }
  return value;
}

// Wakes up the sensor. False when nobody answers.
static bool wireReset(int pin) {
  wireBegin(pin);
  wireLow(pin);
  delayMicroseconds(500);
  noInterrupts();
  wireFree(pin);
  delayMicroseconds(70);
  bool here = !digitalRead(pin);
  interrupts();
  delayMicroseconds(430);
  return here;
}

static bool wireMeasure(int pin) {
  if (!wireReset(pin)) return false;
  wireWrite(pin, 0xCC);
  wireWrite(pin, 0x44);
  return true;
}

float readDS18B20(int pin) {
  struct Sensor {
    int8_t pin;
    unsigned long since;  // when its measurement began
    float last;
  };
  static Sensor sensors[4];
  static uint8_t count = 0;
  Sensor *s = nullptr;
  for (int i = 0; i < count; i++) {
    if (sensors[i].pin == pin) s = &sensors[i];
  }
  if (!s) {
    if (!wireMeasure(pin)) return NAN;
    s = &sensors[count < 4 ? count++ : 3];
    s->pin = pin;
    s->since = millis();
    delay(770);
  }
  if (millis() - s->since < 760) return s->last;  // still busy with the next one
  uint8_t data[9];
  uint8_t sum = 0;
  wireReset(pin);
  wireWrite(pin, 0xCC);  // "all of you"
  wireWrite(pin, 0xBE);  // "what did you measure?"
  for (int i = 0; i < 9; i++) {
    data[i] = wireRead(pin);
    uint8_t b = data[i];
    for (int k = 0; k < 8; k++, b >>= 1) sum = sum >> 1 ^ ((sum ^ b) & 1 ? 0x8C : 0);
  }
  bool good = sum == 0 && data[4] != 0;  // the last byte is a checksum of the others
  s->last = good ? (int16_t)(data[1] << 8 | data[0]) / 16.0 : NAN;
  wireMeasure(pin);
  s->since = millis();
  return s->last;
}


// ---------- colour display: ST7735 ----------

static const byte FONT[95][5] PROGMEM = {
  {0x00,0x00,0x00,0x00,0x00},{0x00,0x00,0x5F,0x00,0x00},{0x00,0x07,0x00,0x07,0x00},{0x14,0x7F,0x14,0x7F,0x14},
  {0x24,0x2A,0x7F,0x2A,0x12},{0x23,0x13,0x08,0x64,0x62},{0x36,0x49,0x55,0x22,0x50},{0x00,0x05,0x03,0x00,0x00},
  {0x00,0x1C,0x22,0x41,0x00},{0x00,0x41,0x22,0x1C,0x00},{0x14,0x08,0x3E,0x08,0x14},{0x08,0x08,0x3E,0x08,0x08},
  {0x00,0x50,0x30,0x00,0x00},{0x08,0x08,0x08,0x08,0x08},{0x00,0x60,0x60,0x00,0x00},{0x20,0x10,0x08,0x04,0x02},
  {0x3E,0x51,0x49,0x45,0x3E},{0x00,0x42,0x7F,0x40,0x00},{0x42,0x61,0x51,0x49,0x46},{0x21,0x41,0x45,0x4B,0x31},
  {0x18,0x14,0x12,0x7F,0x10},{0x27,0x45,0x45,0x45,0x39},{0x3C,0x4A,0x49,0x49,0x30},{0x01,0x71,0x09,0x05,0x03},
  {0x36,0x49,0x49,0x49,0x36},{0x06,0x49,0x49,0x29,0x1E},{0x00,0x36,0x36,0x00,0x00},{0x00,0x56,0x36,0x00,0x00},
  {0x08,0x14,0x22,0x41,0x00},{0x14,0x14,0x14,0x14,0x14},{0x00,0x41,0x22,0x14,0x08},{0x02,0x01,0x51,0x09,0x06},
  {0x32,0x49,0x79,0x41,0x3E},{0x7E,0x11,0x11,0x11,0x7E},{0x7F,0x49,0x49,0x49,0x36},{0x3E,0x41,0x41,0x41,0x22},
  {0x7F,0x41,0x41,0x22,0x1C},{0x7F,0x49,0x49,0x49,0x41},{0x7F,0x09,0x09,0x09,0x01},{0x3E,0x41,0x49,0x49,0x7A},
  {0x7F,0x08,0x08,0x08,0x7F},{0x00,0x41,0x7F,0x41,0x00},{0x20,0x40,0x41,0x3F,0x01},{0x7F,0x08,0x14,0x22,0x41},
  {0x7F,0x40,0x40,0x40,0x40},{0x7F,0x02,0x0C,0x02,0x7F},{0x7F,0x04,0x08,0x10,0x7F},{0x3E,0x41,0x41,0x41,0x3E},
  {0x7F,0x09,0x09,0x09,0x06},{0x3E,0x41,0x51,0x21,0x5E},{0x7F,0x09,0x19,0x29,0x46},{0x46,0x49,0x49,0x49,0x31},
  {0x01,0x01,0x7F,0x01,0x01},{0x3F,0x40,0x40,0x40,0x3F},{0x1F,0x20,0x40,0x20,0x1F},{0x3F,0x40,0x38,0x40,0x3F},
  {0x63,0x14,0x08,0x14,0x63},{0x07,0x08,0x70,0x08,0x07},{0x61,0x51,0x49,0x45,0x43},{0x00,0x7F,0x41,0x41,0x00},
  {0x02,0x04,0x08,0x10,0x20},{0x00,0x41,0x41,0x7F,0x00},{0x04,0x02,0x01,0x02,0x04},{0x40,0x40,0x40,0x40,0x40},
  {0x00,0x01,0x02,0x04,0x00},{0x20,0x54,0x54,0x54,0x78},{0x7F,0x48,0x44,0x44,0x38},{0x38,0x44,0x44,0x44,0x20},
  {0x38,0x44,0x44,0x48,0x7F},{0x38,0x54,0x54,0x54,0x18},{0x08,0x7E,0x09,0x01,0x02},{0x0C,0x52,0x52,0x52,0x3E},
  {0x7F,0x08,0x04,0x04,0x78},{0x00,0x44,0x7D,0x40,0x00},{0x20,0x40,0x44,0x3D,0x00},{0x7F,0x10,0x28,0x44,0x00},
  {0x00,0x41,0x7F,0x40,0x00},{0x7C,0x04,0x18,0x04,0x78},{0x7C,0x08,0x04,0x04,0x78},{0x38,0x44,0x44,0x44,0x38},
  {0x7C,0x14,0x14,0x14,0x08},{0x08,0x14,0x14,0x18,0x7C},{0x7C,0x08,0x04,0x04,0x08},{0x48,0x54,0x54,0x54,0x20},
  {0x04,0x3F,0x44,0x40,0x20},{0x3C,0x40,0x40,0x20,0x7C},{0x1C,0x20,0x40,0x20,0x1C},{0x3C,0x40,0x30,0x40,0x3C},
  {0x44,0x28,0x10,0x28,0x44},{0x0C,0x50,0x50,0x50,0x3C},{0x44,0x64,0x54,0x4C,0x44},{0x00,0x08,0x36,0x41,0x00},
  {0x00,0x00,0x7F,0x00,0x00},{0x00,0x41,0x36,0x08,0x00},{0x08,0x04,0x08,0x10,0x08},
};

static int tftCs, tftDc;

static void tftCommand(byte command, const byte *data = nullptr, int count = 0) {
  digitalWrite(tftDc, LOW);
  SPI.transfer(command);
  digitalWrite(tftDc, HIGH);
  while (count-- > 0) SPI.transfer(*data++);
}

static void tftStart() {
  SPI.beginTransaction(SPISettings(20000000, MSBFIRST, SPI_MODE0));
  digitalWrite(tftCs, LOW);
}

static void tftEnd() {
  digitalWrite(tftCs, HIGH);
  SPI.endTransaction();
}

// The next dots fill this box, line by line.
static void tftWindow(int x, int y, int width, int height) {
  byte columns[4] = {0, (byte)x, 0, (byte)(x + width - 1)};
  byte rows[4] = {0, (byte)y, 0, (byte)(y + height - 1)};
  tftCommand(0x2A, columns, 4);
  tftCommand(0x2B, rows, 4);
  tftCommand(0x2C);
}

static uint16_t tftColor(uint32_t c) {
  return (c >> 8 & 0xF800) | (c >> 5 & 0x07E0) | (c >> 3 & 0x001F);
}

void tftBegin(int csPin, int dcPin, int resPin) {
  tftCs = csPin;
  tftDc = dcPin;
  pinMode(csPin, OUTPUT);
  pinMode(dcPin, OUTPUT);
  pinMode(resPin, OUTPUT);
  digitalWrite(csPin, HIGH);
  digitalWrite(resPin, LOW);
  delay(10);
  digitalWrite(resPin, HIGH);
  delay(120);
  byte wholeDots = 0x05;  // two bytes for each dot
  byte upright = 0xC0;
  tftStart();
  tftCommand(0x11);  // wake up
  tftEnd();
  delay(120);
  tftStart();
  tftCommand(0x3A, &wholeDots, 1);
  tftCommand(0x36, &upright, 1);
  tftEnd();
  tftFill(0);
  tftStart();
  tftCommand(0x29);  // show the picture
  tftEnd();
}

void tftBox(int x, int y, int width, int height, uint32_t c) {
  if (x < 0) { width += x; x = 0; }
  if (y < 0) { height += y; y = 0; }
  if (x + width > 128) width = 128 - x;
  if (y + height > 160) height = 160 - y;
  if (width <= 0 || height <= 0) return;
  uint16_t dot = tftColor(c);
  byte line[32];
  for (int i = 0; i < 32; i += 2) {
    line[i] = dot >> 8;
    line[i + 1] = dot;
  }
  tftStart();
  tftWindow(x, y, width, height);
  for (long left = (long)width * height * 2; left > 0; left -= 32) {
    byte copy[32];  // transfer() overwrites what it sends
    memcpy(copy, line, 32);
    SPI.transfer(copy, left < 32 ? left : 32);
  }
  tftEnd();
}

void tftFill(uint32_t c) {
  tftBox(0, 0, 128, 160, c);
}

void tftPrint(int x, int y, const String &text, uint32_t c, int size) {
  for (unsigned int i = 0; i < text.length(); i++, x += 6 * size) {
    byte letter = text[i] - 32;
    if (letter > 94) letter = '?' - 32;
    for (int column = 0; column < 5; column++) {
      byte dots = pgm_read_byte(&FONT[letter][column]);
      for (int row = 0; row < 7; row++) {
        // Dots above each other go in one box.
        int first = row;
        while (row < 7 && dots >> row & 1) row++;
        if (row > first) tftBox(x + column * size, y + first * size, size, (row - first) * size, c);
      }
    }
  }
}


// ---------- stepper motor: 28BYJ-48 with a ULN2003 ----------

void turnStepper(const int pins[4], long steps) {
  static const byte COILS[4] = {0b0011, 0b0110, 0b1100, 0b1001};
  static int at = 0;
  for (int i = 0; i < 4; i++) pinMode(pins[i], OUTPUT);
  int way = steps < 0 ? -1 : 1;
  for (long n = steps * way; n > 0; n--) {
    at = (at + way) & 3;
    for (int i = 0; i < 4; i++) digitalWrite(pins[i], COILS[at] >> i & 1);
    delay(2);
  }
  for (int i = 0; i < 4; i++) digitalWrite(pins[i], LOW);  // no current while it stands still
}
