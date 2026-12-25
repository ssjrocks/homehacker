// DIGITS: four 7-segment digits on three pins. You can leave this file alone.
//
// What it gives the main program:
//   showNumber(number)    from 0.0 to 999.9, and above that without the decimal
//   showDashes()          ----
//   showNothing()         dark
// The digits keep showing it until you choose something else.
//
// The trick: only one digit is lit at a time, for 2 thousandths of a second. Then it is the next
// one's turn. That is too fast for your eyes: they see all four.
//
// Two 74HC595 chips do it, one behind the other. Each of them turns 8 bits into 8 outputs.
//   Chip 1: which segments are lit.  QA to QG go to the segments A to G, and QH to the point,
//           through a 330 ohm resistor each. All four digits share these eight wires.
//   Chip 2: which digit is lit.      QA to QD go to the COM pins of digits 1 to 4.
//           The one that is LOW is lit.

#pragma once

// The segments of 0 to 9, one bit each. From right to left: A, B, C, D, E, F, G.
//
//      A
//    F   B
//      G
//    E   C
//      D
const byte SHAPES[10] = {
  0b0111111,  // 0
  0b0000110,  // 1
  0b1011011,  // 2
  0b1001111,  // 3
  0b1100110,  // 4
  0b1101101,  // 5
  0b1111101,  // 6
  0b0000111,  // 7
  0b1111111,  // 8
  0b1101111,  // 9
};
const byte DASH  = 0b01000000;
const byte POINT = 0b10000000;

volatile byte shown[4];      // what each digit shows, from left to right. One bit for each segment

// Lights one digit for 2 milliseconds.
void lightDigit(int digit) {
  byte others = ~(1 << digit);                              // a 1 for each digit that stays dark
  digitalWrite(RCLK_PIN, LOW);
  shiftOut(SER_PIN, SRCLK_PIN, MSBFIRST, others);           // the first byte moves on to chip 2...
  shiftOut(SER_PIN, SRCLK_PIN, MSBFIRST, shown[digit]);     // ...when the second one comes in
  digitalWrite(RCLK_PIN, HIGH);                             // now both show their byte
  delay(2);
}

// The digits have a task of their own: a second loop() that runs next to the first. So they
// don't flicker while the main program is busy, for example with sending the web page.
void digitsLoop(void*) {
  while (true) {
    for (int digit = 0; digit < 4; digit++) lightDigit(digit);
  }
}

void startDigits() {
  pinMode(SER_PIN, OUTPUT);
  pinMode(SRCLK_PIN, OUTPUT);
  pinMode(RCLK_PIN, OUTPUT);
  xTaskCreate(digitsLoop, "digits", 2048, NULL, 2, NULL);   // 2: it goes before the main program
}

void showNothing() {
  for (int digit = 0; digit < 4; digit++) shown[digit] = 0;
}

void showDashes() {
  for (int digit = 0; digit < 4; digit++) shown[digit] = DASH;
}

void showNumber(float number) {
  number = constrain(number, 0, 9999);
  bool decimal = number < 999.95;                           // is there room for one?
  int n = decimal ? round(number * 10) : round(number);     // 123.4 becomes 1234
  int least = decimal ? 10 : 1;                             // 0.4 needs its zero

  for (int digit = 3; digit >= 0; digit--) {                // from the right to the left
    byte segments = n > 0 || least > 0 ? SHAPES[n % 10] : 0;
    if (decimal && digit == 2) segments |= POINT;
    shown[digit] = segments;
    n /= 10;
    least /= 10;
  }
}
