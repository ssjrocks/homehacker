## How to wire it

| VCC | 3.3 or 5 V |
| GND | GND |
| SCK, MISO, MOSI, CS | four free pins of the chip |

It has to look down, so strap it under the frame. It sees nothing closer than 8 cm and not much from higher than 30 m.

What it says is an angle: how far the ground moved in the picture. How many metres that is depends on the height. The file flow.h of the sketch [drone](sketch:drone) works it out.

## A first sketch

```
#include <SPI.h>
int CS_PIN = 9;

int eye(int what) {
  SPI.beginTransaction(SPISettings(2000000, MSBFIRST, SPI_MODE3));
  digitalWrite(CS_PIN, LOW);
  SPI.transfer(what);
  delayMicroseconds(50);
  int answer = SPI.transfer(0);
  digitalWrite(CS_PIN, HIGH);
  SPI.endTransaction();
  return answer;
}

void setup() {
  Serial.begin(115200);
  pinMode(CS_PIN, OUTPUT);
  digitalWrite(CS_PIN, HIGH);
  SPI.begin(20, 5, 21);              // SCK, MISO, MOSI
}

void loop() {
  int right = (int8_t)eye(0x03);     // steps since the last time
  int ahead = (int8_t)eye(0x04);
  Serial.printf("%d %d\n", right, ahead);
  delay(100);
}
```
