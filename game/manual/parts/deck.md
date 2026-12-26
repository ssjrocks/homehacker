## How to wire it

| GND | GND |
| 5V | 5 V for your chip, up to 1 A |
| VBAT | the voltage of the battery, for a motor driver |
| BLADE | any pin. HIGH turns the blades |
| STOP | any pin with INPUT_PULLUP |

Choose its battery in the panel on the right. In a frame it is a piece of its own, with holes on top for plates and spacers.

It cuts 30 cm wide, as long as the blades make more than 1300 turns a minute. High grass slows them down: then drive slower.

## STOP

While all is well, STOP is joined to GND, so your pin reads LOW. It goes HIGH when something pushes the bumper, when somebody lifts the deck, and also when the wire falls off. The deck stops the blades by itself then. Your sketch has to stop the wheels.

## A first sketch

```
int BLADE_PIN = 2;
int STOP_PIN = 20;

void setup() {
  Serial.begin(115200);
  pinMode(BLADE_PIN, OUTPUT);
  pinMode(STOP_PIN, INPUT_PULLUP);
}

void loop() {
  bool fine = digitalRead(STOP_PIN) == LOW;
  digitalWrite(BLADE_PIN, fine);
  Serial.println(fine ? "mowing" : "something is in the way");
  delay(200);
}
```

The whole machine, with a map of the lawn, is in [mower](sketch:mower). See [The robot mower](page:robot_mower).
