## How to wire it

| B | through 1 k to a pin of the chip |
| C | minus of the motor or lamp |
| E | GND |

Plus of the motor goes to the supply. When the pin is HIGH, the motor runs. Put a [diode](part:diode) across a motor, its ring at plus: a motor that is switched off kicks back.

## A first sketch

```
void setup() {
  pinMode(4, OUTPUT);
}

void loop() {
  digitalWrite(4, HIGH);  // on
  delay(1000);
  digitalWrite(4, LOW);   // off
  delay(1000);
}
```
