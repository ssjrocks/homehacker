---
title: Mining
chapter: The garage
order: 30
find: miner coin garagecoin smart meter cents cheap dear tariff evening night electricity power bill meter heat hot fan thermostat noise loud price sell
---
The [Miner](app:Miner) program turns electricity into garagecoins. They only exist in this game.

![](shop:miner_box)

The price moves, so pick your moment to sell. Many coins at once push it down, and after a few minutes it has recovered. Miners from the shop earn more than this old laptop.

## The power bill

The meter on the garage wall counts what your machines draw, and also the 3D printer and the scooter's charger. After every five minutes with something running there is a bill. The Miner program shows how much it is so far. If you can't pay, mining stops until you can. Nothing else happens.

## Cheap and dear hours

Electricity doesn't always cost the same. Usually it is about 30 cents, little at night and at noon, and a lot in the evening when everybody cooks. A whole day of prices goes by in eight minutes. The meter shows the price of the moment, and the Miner program the next 24 hours.

When the coin is low, a hungry machine costs more in the evening than it makes. A board can take care of that:

- The meter is on the Wi-Fi. Its page is **http://meter/** in the [Browser](app:Browser)
- Upload [cheap_power](sketch:cheap_power) to any ESP32 with Wi-Fi. It needs no wires, only a cable or a battery
- Switch your machines on. From now on the meter stops them when the board says so, and starts the same ones again

In your own sketches it works as with a [home server](page:server): the meter says what power costs under power/price, and listens to "on" and "off" under power/mining.

## Heat and noise

All that electricity ends up as heat. From 33 degrees on machines get slower and louder, and Mo next door sleeps by day.

- The fan in the wall blows the heat out. It has no switch: a board with a [switch box](part:switchbox) has to run it, anywhere in the garage. [Thermostat](board:Thermostat) does so when it gets warm, with the sketch [thermostat](sketch:thermostat)
- A [motor](part:motor) with its propeller close to a machine cools it a little
- In the yard machines stay cool, but the neighbours hear them better. A cord reaches ten metres
- In a [shed](page:shed) they no longer warm the garage, and with its door shut hardly anybody hears them
