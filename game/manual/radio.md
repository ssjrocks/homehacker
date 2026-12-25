---
title: Radio without Wi-Fi
chapter: Networks and radio
order: 30
find: nrf24 lora bluetooth hc05 wireless doorbell pin range
---
The Radio shelf of the Parts Bin has three modules. They need no network, and two of them work the same on a Nano.

![](board:Radio doorbell, button)

- [nRF24](part:nrf24) sends short messages some 500 metres, and knows whether they arrived. Lay out both halves of the doorbell, the [button](board:Radio doorbell, button) and the [bell](board:Radio doorbell, bell), upload [doorbell_button](sketch:doorbell_button) and [doorbell_bell](sketch:doorbell_bell), and press the button
- [LoRa](part:lora) is slow but reaches kilometres. [rocket_lora](sketch:rocket_lora) and [ground_lora](sketch:ground_lora) keep a rocket in touch where Wi-Fi has long gone silent, even one with a hobby motor
- **Bluetooth** is in every ESP32 already. Upload [bluetooth_lamp](sketch:bluetooth_lamp) to the Blink board, open [Bluetooth](app:Bluetooth) on the laptop, connect to Lamp and type `on`
- [HC-05](part:hc05) gives a Nano Bluetooth: [Nano with Bluetooth](board:Nano with Bluetooth) with [bluetooth_module](sketch:bluetooth_module), and the PIN 1234. Its RXD pin takes 3.3 V, so the Nano's 5 V go through two resistors

Bluetooth reaches some 20 metres. The other two hear further when they are high up and nothing is in the way.
