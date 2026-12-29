---
title: A garage that does as it is told
chapter: Sketches
order: 45
find: home automation light door blind bell parcel home box smart garage switch wifi mqtt server window dark
---
The [home box](part:homebox) connects a board with the garage. A sketch of yours switches the light, shuts the door, lets the blind down, and hears the bell at the front door.

- **LIGHT** HIGH: the light is on
- **DOOR** HIGH: the garage door shuts. LOW: it opens. It takes nine seconds, and goes back up when somebody stands below it
- **BLIND** HIGH: the blind of the window comes down
- **BELL** is an output. It is HIGH for three seconds when a parcel comes

The board has to be in the garage, and the box needs power at VCC and GND. **Without it everything is as always:** light on, door open, blind up. The button beside the door, inside and outside, opens it by hand.

## Try it

Pick **Smart garage** from the [ready-made boards](board:Smart garage). It fits three sketches:

- [bell_light](sketch:bell_light) blinks the light when a parcel comes. The shortest one, and a good one to change
- [smart_garage](sketch:smart_garage) makes a web page with switches. Open the Browser on the laptop, and your board is under Devices
- [mqtt_garage](sketch:mqtt_garage) listens to the [home server](page:server), where every board can hear and say something

## Ideas

- A [light sensor](part:ldr) that turns the light on when it gets dark
- A [motion sensor](part:pir) that turns it off when nobody is there
- A [cat watcher](board:Cat watcher) that shuts the door
