## How to wire it

| VCC | 5 V or 3V3 |
| GND | GND |
| TX | a pin that your sketch listens to |
| RX | stays free |

It talks like the [NEO-6M](part:gps), in lines of text called NMEA, but ten times a second and with 115200 baud. They begin with GN instead of GP, as with most newer receivers.

## How exact is it?

The lines that begin with GNGGA tell. The number after the position says how it was found:

| 1 | satellites only: a metre off |
| 5 | it hears a [base station](shop:base_station), and still counts |
| 4 | right to a centimetre |

The blue lamp shows the same: it blinks slowly, fast, or stays on.

## A first sketch

```
void setup() {
  Serial.begin(115200);
  Serial1.begin(115200, SERIAL_8N1, 5, -1);  // its TX goes to GPIO 5
}

void loop() {
  if (Serial1.available()) {
    String line = Serial1.readStringUntil('\n');
    if (line.startsWith("$GNGGA")) Serial.println(line);
  }
}
```

What the numbers mean for a machine that drives is in the file position.h of [mower](sketch:mower).
