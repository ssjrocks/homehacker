## How to wire it

| VCC | 3V3 |
| GND | GND |
| VRX | GPIO 0 |
| VRY | GPIO 1 |
| SW | GPIO 4 |

## A first sketch

```
void setup() {
  pinMode(4, INPUT_PULLUP);  // LOW while you press it
  Serial.begin(115200);
}

void loop() {
  Serial.print(analogRead(0));
  Serial.print(" ");
  Serial.println(analogRead(1));
  delay(200);
}
```
