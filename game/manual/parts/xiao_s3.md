## Good to know

- Use the names on the board in your sketch: `D4`, not 4
- D0 to D5 and D8 to D10 measure voltages
- For sensors with SDA and SCL, write `Wire.begin();` and use D4 for SDA and D5 for SCL

For [blink](sketch:blink), change the line at the top to `const int LED = D4;`.
