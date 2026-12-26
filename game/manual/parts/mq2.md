## How to wire it

| VCC | 5V |
| GND | GND |
| AO | through 10 k to GPIO 1, and from there 10 k to GND |
| DO | leave it free |

The module runs on 5 V, and an ESP32 pin takes 3.3. The two resistors cut the voltage in half. On a Nano, AO goes straight to A0.

## A first sketch

```
void setup() {
  Serial.begin(115200);
}

void loop() {
  Serial.println(analogRead(1));  // higher is more smoke
  delay(500);
}
```
