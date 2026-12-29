// MARBLE SORTER
// A lift carries marbles up. A gate holds each one until its colour is known, and lets it go.
// Marbles of one colour roll into the tray, and all others go round again.
//
// Try it: pour some marbles into the funnel, and open the serial monitor.

#include "servo.h"
#include "color.h"

// ---------- SETTINGS ----------
String KEEP       = "red";    // this colour goes into the tray: red, blue, green or yellow
int    LIFT_SPEED = 180;      // 0 to 255

// ---------- WIRING ----------
int LIFT_PIN   = 3;           // motor driver, IN1
int GATE_PIN   = 5;           // servo of the gate
int POINTS_PIN = 6;           // servo of the points
int QUEUE_PIN  = 4;           // light barrier in front of the gate, OUT
int SDA_PIN    = 0;           // colour sensor
int SCL_PIN    = 1;

// ---------- ANGLES OF THE SERVOS ----------
int HOLD = 50, LET_GO = 130;  // the gate
int LEFT = 50, RIGHT  = 130;  // the points: round again, or into the tray

int marbles = 0;              // how many have come by
int kept    = 0;              // and how many of them are in the tray
unsigned long lastRolling = 0;

void setup() {
  Serial.begin(115200);
  pinMode(LIFT_PIN, OUTPUT);
  pinMode(QUEUE_PIN, INPUT);
  servoBegin(GATE_PIN);
  servoBegin(POINTS_PIN);
  servoTurn(GATE_PIN, HOLD);
  servoTurn(POINTS_PIN, LEFT);
  colorBegin(SDA_PIN, SCL_PIN);
}

void loop() {
  runLift();

  String color = marbleColor();
  if (color == "none") return;               // nothing at the gate yet

  marbles = marbles + 1;
  if (color == KEEP) {
    servoTurn(POINTS_PIN, RIGHT);
    kept = kept + 1;
  } else {
    servoTurn(POINTS_PIN, LEFT);
  }
  Serial.println("Marble " + String(marbles) + " is " + color + ", " + String(kept) + " in the tray");

  pause(200);                                // the points take a moment to turn
  servoTurn(GATE_PIN, LET_GO);
  pause(300);
  servoTurn(GATE_PIN, HOLD);                 // the next one rolls up to the gate
  pause(400);                                // and this one leaves the points
}

// Like delay(), but the lift is looked after in the meantime.
void pause(int milliseconds) {
  unsigned long start = millis();
  while (millis() - start < milliseconds) {
    runLift();
    delay(5);
  }
}

// The lift waits while too many marbles stand in line. The light barrier sees when they do:
// a marble that rolls by is gone in a moment, one that stands there is not.
void runLift() {
  if (digitalRead(QUEUE_PIN) == LOW) {
    lastRolling = millis();
  }
  if (millis() - lastRolling > 300) {
    analogWrite(LIFT_PIN, 0);
  } else {
    analogWrite(LIFT_PIN, LIFT_SPEED);
  }
}
