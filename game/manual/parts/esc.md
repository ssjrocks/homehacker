## How to wire it

| SIG | a pin of the chip |
| GND | GND |
| 5V | gives 5 V to the chip. With several controllers, connect only one |

The battery and the motor have thick wires with plugs. Click the controller and choose them there.

It listens to the length of a pulse: 1000 microseconds is off, 2000 is everything. After it gets power it waits until it hears 1000.

## A first sketch

```
int MOTOR_PIN = 4;  // SIG

void pulse(int us) {
  ledcWrite(MOTOR_PIN, us * 16384L / 20000);
}

void setup() {
  ledcAttach(MOTOR_PIN, 50, 14);  // 50 pulses a second
  pulse(1000);                    // off
  delay(2000);
}

void loop() {
  pulse(1200);                    // slowly
  delay(2000);
  pulse(1000);
  delay(2000);
}
```

This is for an ESP32. Try it without a propeller first. The sketch [drone](sketch:drone) drives four of them.
