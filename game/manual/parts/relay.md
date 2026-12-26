## How to wire it

| VCC | 5V |
| GND | GND |
| IN | GPIO 4 |
| COM | plus of a supply |
| NO | plus of what you want to switch |

NC is joined to COM as long as the relay is off. The switch has nothing to do with the chip's own circuit, so it can handle 12 V or more.

## A first sketch

```
void setup() {
  pinMode(4, OUTPUT);
}

void loop() {
  digitalWrite(4, HIGH);  // click: on
  delay(2000);
  digitalWrite(4, LOW);   // click: off
  delay(2000);
}
```
