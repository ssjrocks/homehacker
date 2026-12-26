## Good to know

- Pins 1 to 10 measure voltages
- For sensors with SDA and SCL, write `Wire.begin(8, 9);` and use pins 8 and 9
- The board's own LED takes any color: `rgbLedWrite(RGB_BUILTIN, 255, 0, 0);` makes it red

[Blink](sketch:blink) works on it as it is: the LED goes to pin 4.
