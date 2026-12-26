## Good to know

- It needs 5 V on VIN: from USB, or a [9 V battery](part:batt9v). One lithium cell isn't enough
- For sensors with SDA and SCL, write `Wire.begin(21, 22);` and use pins 21 and 22
- Pins 34, 35, VP and VN can only listen
- Pins 32 to 39 measure voltages. The others in that row don't while Wi-Fi is on

[Blink](sketch:blink) works on it as it is: the LED goes to pin 4.
