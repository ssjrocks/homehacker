## How to wire it

| 5V | 5 V, from a speed controller for example |
| GND | GND |
| IBUS | any free pin of the chip |

It sends all channels over one wire: a message of 32 bytes, 140 times a second, at 115200 baud. The file receiver.h of the sketch [drone](sketch:drone) reads them.

## A first sketch

```
int RECEIVER_PIN = 10;  // IBUS

void setup() {
  Serial.begin(115200);
  Serial1.begin(115200, SERIAL_8N1, RECEIVER_PIN, -1);
}

void loop() {
  if (Serial1.available() < 32) return;
  if (Serial1.read() != 0x20) return;       // not the beginning of a message
  uint8_t m[31];
  Serial1.readBytes(m, 31);
  int channel1 = m[1] | m[2] << 8;          // 1000 to 2000, 1500 in the middle
  Serial.println(channel1);
}
```

Switch the transmitter on with F, and the number follows its stick.
