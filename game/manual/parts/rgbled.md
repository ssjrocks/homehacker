## How to wire it

| R | through 220 ohm to GPIO 4 |
| G | through 220 ohm to GPIO 3 |
| B | through 220 ohm to GPIO 1 |
| K | GND |

## A first sketch

```
void setup() {
  pinMode(4, OUTPUT);
  pinMode(3, OUTPUT);
  pinMode(1, OUTPUT);
}

void loop() {
  analogWrite(4, 255);  // red, from 0 to 255
  analogWrite(3, 80);   // green
  analogWrite(1, 0);    // blue
}
```
