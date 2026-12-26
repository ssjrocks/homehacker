## How to wire it

| VCC | 3V3 |
| GND | GND |
| SCL | GPIO 7 |
| SDA | GPIO 6 |

On a Nano or Uno, SDA goes to A4 and SCL to A5.

## A first sketch

It needs a library: press **Libraries** in [Sketchbook](app:Sketchbook) and install **Adafruit SSD1306**. Its examples draw text and pictures. Give `display.begin` the address 0x3C, and on an ESP32 write `Wire.begin(6, 7);` before it.
