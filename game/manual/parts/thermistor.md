## How to wire it

| one leg | 3V3 |
| other leg | GPIO 1 |
| a 10 k resistor | from GPIO 1 to GND |

It is the circuit of the [Night light](board:Night light), with warmth in place of light.

## A first sketch

```
void setup() {
  Serial.begin(115200);
}

void loop() {
  Serial.println(analogRead(1));  // higher is warmer
  delay(500);
}
```
