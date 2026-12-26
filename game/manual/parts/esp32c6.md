## Good to know

- Pins 0 to 6 measure voltages
- For sensors with SDA and SCL, write `Wire.begin(6, 7);` and use pins 6 and 7
- The board's own LED takes any color: `rgbLedWrite(RGB_BUILTIN, 255, 0, 0);` makes it red

[Blink](sketch:blink) works on it as it is: the LED goes to pin 4.
