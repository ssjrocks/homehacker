## How to wire it

| VCC | 3V3 |
| OUT | GPIO 1 |
| GND | GND |

## A first sketch

```
void setup() {
  Serial.begin(115200);
}

void loop() {
  float volts = analogReadMilliVolts(1) / 1000.0;
  Serial.println((volts - 0.5) * 100);  // degrees
  delay(500);
}
```

`analogReadMilliVolts` is there on an ESP32. On a Nano: `analogRead(A0) * 5.0 / 1023`, with VCC at 5V.
