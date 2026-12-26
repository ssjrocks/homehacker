---
title: The garage's Wi-Fi
chapter: Networks and radio
order: 10
find: router network signal password mast access point repeater cable range softap
---
It comes from the router on the shelf above the bench. The network is called **{WIFI}**, and its password is **{PASSWORD}**. F at the router changes both; the sketches need the new ones then.

![](shop:router)

Walls, distance and the ground weaken it, and the bars on the taskbar show how much. Click them for the list of networks, and carry the laptop around to see how far they reach.

## Reach further

- Order an [outdoor access point](shop:ap_mast) and a [60 m cable](shop:cable_60). Stand the mast in the field, press F at the router and plug the cable in. Keep it 20 m or more away from the pad: an antenna sends all around, but hardly straight up
- **No cable?** A [repeater](shop:repeater) sends on what it hears. Put it where it still hears the router well
- **Which one does it use?** A board stays with the access point it joined first, even when a stronger one is near. After a sketch upload in the garage, switch the board off and on again at the launch pad, so that it picks the mast

A board can also make a network of its own, with `WiFi.softAP` in its sketch. It shows up in the laptop's list, and the board is at http://192.168.4.1/ there.
