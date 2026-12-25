## How to wire it

| VCC | 3V3 |
| GND | GND |
| SIG | GPIO 4 |

## A first sketch

```
void setup() {
  pinMode(4, INPUT);
  Serial.begin(115200);
}

void loop() {
  if (digitalRead(4) == HIGH) {
    Serial.println("a finger!");
  }
  delay(200);
}
```
