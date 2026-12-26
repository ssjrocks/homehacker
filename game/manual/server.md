---
title: A server for all your boards
chapter: Networks and radio
order: 40
find: mqtt home server readings topic smart home
---
With a [home server](shop:server) from the Parts Bin, boards no longer need a page of their own. They send it what they measure, under a name like garage/warmth, and whoever follows that name hears about it. The usual word for this is MQTT.

![](shop:server)

- Put the server anywhere in the garage. It joins the Wi-Fi, or takes a cable to the router
- Upload [mqtt_weather](sketch:mqtt_weather) to a [weather station](board:Weather station) and open **http://server/** in the Browser: every name gets a card, numbers get a curve
- Send a text to garage/note at the bottom of that page, and the station's LCD shows it. Whatever is "on" or "off" gets a button

In your own sketches, **MakerMqtt.h** does it with `mqttBegin()`, `mqttSend()` and `mqttFollow()`. Two boards can talk to each other this way as well.
