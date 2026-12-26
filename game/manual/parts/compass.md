## How to wire it

| VCC | 3V3 |
| GND | GND |
| SCL | GPIO 7 |
| SDA | GPIO 6 |

On a Nano or Uno, SDA goes to A4 and SCL to A5. Several sensors can share these two wires, as long as each has its own address.

## A first sketch

```
#include <Wire.h>
#include <MakerParts.h>

void setup() {
  Serial.begin(115200);
  Wire.begin(6, 7);  // SDA, SCL. On a Nano: Wire.begin();
}

void loop() {
  Serial.println(compassDegrees());  // 0 is north, 90 is east
  delay(1000);
}
```
