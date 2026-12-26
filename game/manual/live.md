---
title: Live from the rocket
chapter: Networks and radio
order: 20
find: telemetry ground station radio altitude display esp-now watch climb
---
![](board:Altitude display)

- **Over Wi-Fi:** upload [rocket_live](sketch:rocket_live) to the flight logger and watch its page on the laptop during the launch. Near the top the signal breaks off
- **Without any network:** with [rocket_radio](sketch:rocket_radio) on the rocket and [ground_station](sketch:ground_station) on a second board, the two talk directly. The board is [Ground station](board:Ground station)
- **Watch it climb:** lay out [Flight computer](board:Flight computer) for the rocket and [Altitude display](board:Altitude display) for the bench, each with the sketch of the same name. The digits follow the rocket live, far beyond the reach of the Wi-Fi. The display also passes everything on to a page of its own: open it in the [Browser](app:Browser), under Devices
- **For kilometres:** [LoRa](part:lora), with [rocket_lora](sketch:rocket_lora) and [ground_lora](sketch:ground_lora)
- **With pictures:** a [board with a camera](page:live_camera) in the nose shows the flight on a page
