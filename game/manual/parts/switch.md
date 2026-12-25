## How to wire it

| C | GPIO 4 |
| 1 or 3 | GND |

The third pin stays free. A slide switch can also sit in the plus wire of a battery, as an on-off switch.

## A first sketch

```
void setup() {
  pinMode(4, INPUT_PULLUP);
  pinMode(LED_BUILTIN, OUTPUT);
}

void loop() {
  digitalWrite(LED_BUILTIN, digitalRead(4));
}
```
