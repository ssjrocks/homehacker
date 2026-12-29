## How to wire it

| VCC | 3V3 |
| GND | GND |
| OUT | GPIO 1 |

One of its two bulbs shines with infrared light, the other one looks whether something throws it back. OUT is LOW while something is within 25 cm, and HIGH when there is nothing. It doesn't say how far away it is. On the bench you can hold a finger in front of it.

Two of them look at the floor ahead of the [robot that fights alone](page:robot_alone). Where the floor ends, no light comes back.

## A first sketch

```
void setup() {
  pinMode(1, INPUT_PULLDOWN);
  Serial.begin(115200);
}

void loop() {
  if (digitalRead(1) == HIGH) {
    Serial.println("Nothing there");
  } else {
    Serial.println("Something is close");
  }
  delay(200);
}
```
