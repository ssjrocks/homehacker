---
title: Build the flight logger
chapter: Rockets
order: 10
find: rocket_logger bmp280 mpu6050 height record parachute servo gps solder nose
---
A board that rides in the rocket's nose and writes down the whole flight.

![](board:Rocket logger)

Take a board of its own from the pile by the drawers. Pick [Rocket logger](board:Rocket logger) under Ready-made boards, or build it yourself:

- An [ESP32-C3](part:esp32c3), a [BMP280](part:bmp280), an [MPU-6050](part:mpu6050) and a [LiPo cell](part:lipo)
- SDA of both sensors to GPIO 6, SCL to GPIO 7
- VCC to 3V3, GND to GND, the BMP280's CSB to 3V3 and SDO to GND
- LiPo plus to the 5V pin, minus to GND

Upload [rocket_logger](sketch:rocket_logger) and watch the serial monitor: it says which sensors it found.

**Solder everything.** A launch pushes with 50 g or more, and loose parts fall out.

## With a parachute

[Rocket logger, parachute and GPS](board:Rocket logger, parachute and GPS) adds a [servo](part:servo) that lets the parachute out at the top, and a GPS and a buzzer to find the rocket by. To open it later, change `CHUTE_DELAY` at the start of the sketch: 2 is two seconds after the top.
