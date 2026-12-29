## How to wire it

| VCC | 3V3 |
| GND | GND |
| OUT | GPIO 4 |

Screw it under the block of a [rail](page:marble_runs), and marbles roll through between its arms. On the bench you can put a finger in between.

## A first sketch

```
int marbles = 0;

void setup() {
  pinMode(4, INPUT);
  Serial.begin(115200);
}

void loop() {
  if (digitalRead(4) == HIGH) {         // something is in between
    marbles = marbles + 1;
    Serial.println(marbles);
    while (digitalRead(4) == HIGH) {}   // wait until it is gone
  }
}
```
