## How to wire it

| SIG | CH1 or CH2 of a [receiver](part:rc_rx), or a pin of the chip |
| GND | GND |
| 5V | gives 5 V to the receiver, the chip and the servo. With several controllers, connect only one |

The battery and the motor have thick wires with plugs. Click the controller and choose them there.

It listens to the length of a pulse, 50 times a second: 1000 microseconds is full back, 1500 is stop, 2000 is full ahead. At stop it brakes the motor.

## Good to know

One for each side makes a robot that turns on the spot. The transmitter mixes its stick for that by itself: CH1 is the left side, CH2 the right one.
