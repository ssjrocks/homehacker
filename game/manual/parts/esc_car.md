## How to wire it

| SIG | a pin of the chip, or CH2 of a receiver |
| GND | GND |
| 5V | gives 5 V to the chip, the receiver and the servo |

The battery and the motor have thick wires with plugs. Click the controller and choose them there.

It listens to the length of a pulse, 50 times a second: 1000 microseconds is full back, 1500 is stop, 2000 is full ahead. After it gets power it waits for half a second of stop.

## A first sketch

```
int GAS_PIN = 4;  // SIG

void pulse(int us) {
  ledcWrite(GAS_PIN, us * 16384L / 20000);
}

void setup() {
  ledcAttach(GAS_PIN, 50, 14);  // 50 pulses a second
  pulse(1500);                  // stop
  delay(1000);
}

void loop() {
  pulse(1600);                  // slowly ahead
  delay(2000);
  pulse(1500);
  delay(2000);
}
```

This is for an ESP32. The sketch [self_driving_car](sketch:self_driving_car) steers as well.
